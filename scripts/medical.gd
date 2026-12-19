class_name Medical
extends RefCounted
## Body-part medical simulation. Runs only on the peer that owns the player;
## everyone else sees the summary from to_view().
##
## Six body parts take damage and wounds. Wounds bleed until bandaged (or a
## tourniquet is on that limb). Losing blood fades your vision, then knocks you
## out, then kills you. Limb hits can fracture bones. Pain makes aiming harder.

signal changed
signal knocked_out
signal woke_up
signal died(cause: String)

const PARTS: Array[String] = ["head", "torso", "l_arm", "r_arm", "l_leg", "r_leg"]
const LIMBS: Array[String] = ["l_arm", "r_arm", "l_leg", "r_leg"]
const PART_NAMES := {
	"head": "Head", "torso": "Torso", "l_arm": "Left Arm",
	"r_arm": "Right Arm", "l_leg": "Left Leg", "r_leg": "Right Leg",
}
const MAX_DAMAGE := {
	"head": 60.0, "torso": 140.0, "l_arm": 80.0,
	"r_arm": 80.0, "l_leg": 80.0, "r_leg": 80.0,
}

const BLOOD_MAX := 6.0          # litres
const BLOOD_IMPAIRED := 5.0     # vision starts to fade, no sprinting
const BLOOD_UNCONSCIOUS := 3.6  # pass out
const BLOOD_DEAD := 3.0         # bleed out
const WAKE_AFTER := 20.0        # seconds before you can come round on your own
const TRANSFUSION_RATE := 0.06  # litres per second from a blood bag

var blood := BLOOD_MAX
var pain := 0.0
var damage := {}       # part -> float
var wounds := {}       # part -> Array of {"size": String, "bleed": float}
var fractured := {}    # limb -> bool
var splinted := {}     # limb -> bool
var tourniquet := {}   # limb -> bool
var morphine_time := 0.0
var morphine_load := 0.0
var transfusion := 0.0
var conscious := true
var dead := false
var cause := ""
var unconscious_time := 0.0
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.randomize()
	for p in PARTS:
		damage[p] = 0.0
		wounds[p] = []
	for l in LIMBS:
		fractured[l] = false
		splinted[l] = false
		tourniquet[l] = false


## Which body part a hit landed on, from the hit point in the body's local space
## (feet at y = 0, facing -Z, so the body's left side is -X).
static func part_from_local(p: Vector3) -> String:
	if p.y > 1.45:
		return "head"
	if p.y > 0.95:
		if p.x < -0.2:
			return "l_arm"
		if p.x > 0.2:
			return "r_arm"
		return "torso"
	return "l_leg" if p.x < 0.0 else "r_leg"


# ---------- taking damage ----------

func hit(part: String, amount: float) -> void:
	if dead or not (part in PARTS):
		return
	damage[part] = float(damage[part]) + amount
	var size := "minor"
	var bleed := 0.006
	if amount >= 25.0:
		size = "large"
		bleed = 0.03
	elif amount >= 12.0:
		size = "medium"
		bleed = 0.015
	if part == "torso":
		bleed *= 1.3
	elif part == "head":
		bleed *= 1.5
	(wounds[part] as Array).append({"size": size, "bleed": bleed})
	pain = minf(pain + amount / 70.0, 1.5)

	if part in LIMBS and amount >= 10.0 and not fractured[part] and rng.randf() < 0.3:
		fractured[part] = true
		splinted[part] = false

	if part == "head" and (amount >= 35.0 or float(damage["head"]) >= MAX_DAMAGE["head"]):
		_die("Head wound")
		return
	if float(damage["torso"]) >= MAX_DAMAGE["torso"] * 1.5:
		_die("Torso trauma")
		return
	if conscious and (float(damage["torso"]) >= MAX_DAMAGE["torso"] or (amount >= 30.0 and rng.randf() < 0.3)):
		_knock_out()
	changed.emit()


func bleed_rate() -> float:
	var total := 0.0
	for p in PARTS:
		if p in LIMBS and tourniquet[p]:
			continue
		for w in wounds[p]:
			total += float(w["bleed"])
	return total


func is_bleeding() -> bool:
	return bleed_rate() > 0.0


func effective_pain() -> float:
	return pain * (0.25 if morphine_time > 0.0 else 1.0)


# ---------- over time ----------

func tick(delta: float) -> void:
	if dead:
		return
	blood -= bleed_rate() * delta
	if transfusion > 0.0:
		var add := minf(transfusion, TRANSFUSION_RATE * delta)
		transfusion -= add
		blood = minf(blood + add, BLOOD_MAX)
	morphine_time = maxf(morphine_time - delta, 0.0)
	morphine_load = maxf(morphine_load - delta / 240.0, 0.0)

	# Pain fades slowly, but an unsplinted fracture or a tourniquet keeps it up.
	var pain_floor := 0.0
	for l in LIMBS:
		if fractured[l] and not splinted[l]:
			pain_floor = maxf(pain_floor, 0.45)
		if tourniquet[l]:
			pain_floor = maxf(pain_floor, 0.35)
	pain = maxf(pain - delta * 0.008, pain_floor)

	if blood <= BLOOD_DEAD:
		_die("Blood loss")
		return
	if conscious and blood <= BLOOD_UNCONSCIOUS:
		_knock_out()
	elif not conscious:
		unconscious_time += delta
		if unconscious_time >= WAKE_AFTER and blood > BLOOD_UNCONSCIOUS + 0.3 \
				and not is_bleeding() and effective_pain() < 0.9:
			_wake()


func give_up() -> void:
	_die("Gave up")


# ---------- effects on the player ----------

func speed_multiplier() -> float:
	var m := 1.0
	for l in ["l_leg", "r_leg"]:
		if fractured[l] and not splinted[l]:
			m = minf(m, 0.45)
		elif fractured[l]:
			m = minf(m, 0.8)
		elif float(damage[l]) >= 40.0:
			m = minf(m, 0.75)
	if blood < BLOOD_IMPAIRED:
		m *= 0.85
	return m


func can_sprint() -> bool:
	if fractured["l_leg"] or fractured["r_leg"]:
		return false
	return blood >= BLOOD_IMPAIRED and effective_pain() < 0.7


func can_jump() -> bool:
	return not (fractured["l_leg"] or fractured["r_leg"])


## 0 = steady aim; higher = more spread and weapon wobble.
func aim_sway() -> float:
	var s := effective_pain() * 0.5
	for a in ["l_arm", "r_arm"]:
		if fractured[a] and not splinted[a]:
			s += 0.6
		elif float(damage[a]) >= 40.0:
			s += 0.25
	return s


## 0 = clear vision, 1 = about to pass out.
func vision_loss() -> float:
	return clampf((BLOOD_IMPAIRED - blood) / (BLOOD_IMPAIRED - BLOOD_UNCONSCIOUS), 0.0, 1.0)


# ---------- treatment ----------

## Checks a treatment against a to_view() summary, so medics can check a squadmate
## from the synced view. Returns "" if allowed, otherwise the reason it isn't.
static func check(view: Dictionary, item: String, part: String) -> String:
	if view.is_empty() or not view.has("parts"):
		return "Can't see their condition yet"
	if view["dead"]:
		return "Too late"
	var pv: Dictionary = view["parts"][part]
	match item:
		"bandage":
			if int(pv["wounds"]) == 0:
				return "No open wounds on the " + str(PART_NAMES[part]).to_lower()
		"tourniquet":
			if not (part in LIMBS):
				return "Tourniquets only go on arms and legs"
		"splint":
			if not (part in LIMBS) or not pv["fracture"]:
				return "No fracture on the " + str(PART_NAMES[part]).to_lower()
			if pv["splint"]:
				return "Already splinted"
		"epinephrine":
			if view["conscious"]:
				return "Only works on someone who is unconscious"
		"surgical_kit":
			if float(pv["dmg"]) <= 0.0 and not (pv["fracture"] and pv["splint"]):
				return "Nothing to repair there"
	return ""


## Applies a treatment that has already passed check(). Returns a message to show.
func apply_treatment(item: String, part: String) -> String:
	if dead:
		return "Too late"
	var where := str(PART_NAMES.get(part, part)).to_lower()
	var msg := ""
	match item:
		"bandage":
			var list: Array = wounds[part]
			if list.is_empty():
				return "Nothing to bandage"
			var worst := 0
			for i in list.size():
				if float(list[i]["bleed"]) > float(list[worst]["bleed"]):
					worst = i
			if list[worst]["size"] == "large":
				list[worst] = {"size": "medium", "bleed": float(list[worst]["bleed"]) * 0.5}
				msg = "Bandaged the %s, but the wound needs another bandage" % where
			else:
				list.remove_at(worst)
				msg = "Bandaged the %s" % where
		"tourniquet":
			tourniquet[part] = not tourniquet[part]
			msg = ("Tourniquet on the %s" if tourniquet[part] else "Tourniquet off the %s") % where
		"splint":
			splinted[part] = true
			msg = "Splinted the %s" % where
		"morphine":
			morphine_time = 180.0
			morphine_load += 1.0
			msg = "Morphine is kicking in"
			if morphine_load > 2.5:
				msg = "Morphine overdose!"
				_knock_out()
		"epinephrine":
			if not conscious and blood > BLOOD_UNCONSCIOUS:
				_wake()
				msg = "Epinephrine worked"
			else:
				msg = "Epinephrine had no effect: they need blood first"
		"blood_bag":
			transfusion += 0.5
			msg = "Blood transfusion started"
		"surgical_kit":
			damage[part] = maxf(float(damage[part]) - 50.0, 0.0)
			if part in LIMBS and fractured[part] and splinted[part]:
				fractured[part] = false
				splinted[part] = false
			msg = "Repaired the %s" % where
		_:
			return "Unknown treatment"
	changed.emit()
	return msg


# ---------- state changes ----------

func _knock_out() -> void:
	if not conscious or dead:
		return
	conscious = false
	unconscious_time = 0.0
	knocked_out.emit()
	changed.emit()


func _wake() -> void:
	if conscious or dead:
		return
	conscious = true
	woke_up.emit()
	changed.emit()


func _die(why: String) -> void:
	if dead:
		return
	dead = true
	conscious = false
	cause = why
	died.emit(why)
	changed.emit()


## Small summary sent to other players and used by menus and the HUD.
func to_view() -> Dictionary:
	var parts := {}
	for p in PARTS:
		var list: Array = wounds[p]
		var blocked: bool = p in LIMBS and tourniquet[p]
		parts[p] = {
			"dmg": snappedf(float(damage[p]), 0.1),
			"wounds": list.size(),
			"bleeding": not list.is_empty() and not blocked,
			"fracture": bool(fractured.get(p, false)),
			"splint": bool(splinted.get(p, false)),
			"tq": bool(tourniquet.get(p, false)),
		}
	return {
		"blood": snappedf(blood, 0.01),
		"pain": snappedf(effective_pain(), 0.01),
		"morphine": morphine_time > 0.0,
		"transfusing": transfusion > 0.0,
		"conscious": conscious,
		"dead": dead,
		"parts": parts,
	}
