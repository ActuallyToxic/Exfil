class_name Items
extends RefCounted
## Every item in the game.
##   type "loot"   : goes in the backpack, sold for "value"
##   type "med"    : medical supply; "time" seconds to apply, bought for "price"
##   type "ammo"   : rounds of one calibre; the stash counts rounds, a pickup gives "pickup" rounds
##   type "weapon" : a gun; "slot" is primary or secondary, "ammo" is the calibre it fires

const DB := {
	# ---- loot ----
	"scrap": {"name": "Scrap Metal", "type": "loot", "value": 20, "color": "#8a8f99"},
	"wires": {"name": "Copper Wire", "type": "loot", "value": 35, "color": "#c8743a"},
	"circuit": {"name": "Circuit Board", "type": "loot", "value": 60, "color": "#1f9a3a"},
	"battery": {"name": "Power Cell", "type": "loot", "value": 90, "color": "#3ac8c8"},
	"gold_watch": {"name": "Gold Watch", "type": "loot", "value": 150, "color": "#ffcc1a"},
	"intel": {"name": "Intel Drive", "type": "loot", "value": 300, "color": "#3366ff"},

	# ---- ammo (price is per round) ----
	"ammo_9mm": {"name": "9mm", "type": "ammo", "pickup": 30, "price": 2, "color": "#c8b030"},
	"ammo_357": {"name": ".357", "type": "ammo", "pickup": 12, "price": 5, "color": "#d09040"},
	"ammo_556": {"name": "5.56", "type": "ammo", "pickup": 30, "price": 4, "color": "#a0b040"},
	"ammo_12g": {"name": "12 gauge", "type": "ammo", "pickup": 12, "price": 4, "color": "#c04030"},
	"ammo_762": {"name": "7.62", "type": "ammo", "pickup": 10, "price": 8, "color": "#806030"},

	# ---- weapons ----
	"pistol": {"name": "P9 Pistol", "type": "weapon", "slot": "secondary", "price": 150, "color": "#26272b",
		"ammo": "ammo_9mm", "damage": 22.0, "delay": 0.16, "auto": false, "mag": 15, "reload": 1.4,
		"spread": 0.012, "pellets": 1, "range": 120.0, "length": 0.3},
	"revolver": {"name": "R6 Revolver", "type": "weapon", "slot": "secondary", "price": 450, "color": "#5a5d66",
		"ammo": "ammo_357", "damage": 55.0, "delay": 0.45, "auto": false, "mag": 6, "reload": 2.4,
		"spread": 0.008, "pellets": 1, "range": 150.0, "length": 0.36},
	"smg": {"name": "V9 SMG", "type": "weapon", "slot": "primary", "price": 600, "color": "#2e3a2e",
		"ammo": "ammo_9mm", "damage": 18.0, "delay": 0.075, "auto": true, "mag": 30, "reload": 2.0,
		"spread": 0.028, "pellets": 1, "range": 110.0, "length": 0.5},
	"shotgun": {"name": "M12 Shotgun", "type": "weapon", "slot": "primary", "price": 750, "color": "#4a3020",
		"ammo": "ammo_12g", "damage": 14.0, "delay": 0.8, "auto": false, "mag": 6, "reload": 3.0,
		"spread": 0.07, "pellets": 8, "range": 40.0, "length": 0.75},
	"rifle": {"name": "K4 Rifle", "type": "weapon", "slot": "primary", "price": 1400, "color": "#3a3326",
		"ammo": "ammo_556", "damage": 30.0, "delay": 0.1, "auto": true, "mag": 30, "reload": 2.4,
		"spread": 0.016, "pellets": 1, "range": 200.0, "length": 0.7},
	"dmr": {"name": "Longshot DMR", "type": "weapon", "slot": "primary", "price": 1800, "color": "#283040",
		"ammo": "ammo_762", "damage": 70.0, "delay": 0.5, "auto": false, "mag": 10, "reload": 2.8,
		"spread": 0.004, "pellets": 1, "range": 300.0, "length": 0.9},

	# ---- medical ----
	"bandage": {"name": "Bandage", "type": "med", "price": 15, "time": 3.0, "color": "#f0f0f0",
		"desc": "Closes one wound. Large wounds need two."},
	"tourniquet": {"name": "Tourniquet", "type": "med", "price": 40, "time": 2.0, "color": "#303030",
		"desc": "Stops all bleeding in a limb, but hurts. Use again to take it off (you keep it)."},
	"splint": {"name": "Splint", "type": "med", "price": 35, "time": 5.0, "color": "#b08850",
		"desc": "Stabilises a fracture: you can walk normally, but not sprint."},
	"morphine": {"name": "Morphine", "type": "med", "price": 50, "time": 2.0, "color": "#d040d0",
		"desc": "Blocks most pain for 3 minutes. More than 2 doses close together knocks you out."},
	"epinephrine": {"name": "Epinephrine", "type": "med", "price": 70, "time": 3.0, "color": "#ff4040",
		"desc": "Wakes an unconscious patient, if they have enough blood."},
	"blood_bag": {"name": "Blood Bag", "type": "med", "price": 90, "time": 6.0, "color": "#a01010",
		"desc": "Gives back 0.5 L of blood over about 8 seconds."},
	"surgical_kit": {"name": "Surgical Kit", "type": "med", "price": 120, "time": 8.0, "color": "#40a0ff",
		"desc": "Repairs 50 damage on a body part and heals a splinted fracture."},
}

const MED_ORDER: Array[String] = [
	"bandage", "tourniquet", "splint", "morphine", "epinephrine", "blood_bag", "surgical_kit"]
const WEAPON_ORDER: Array[String] = ["pistol", "revolver", "smg", "shotgun", "rifle", "dmr"]
const AMMO_ORDER: Array[String] = ["ammo_9mm", "ammo_357", "ammo_556", "ammo_12g", "ammo_762"]
const LOOT_ORDER: Array[String] = ["scrap", "wires", "circuit", "battery", "gold_watch", "intel"]

## Raid spawn weights: higher means more common.
const WEIGHTS := {
	"scrap": 26, "wires": 16, "circuit": 8, "battery": 5, "gold_watch": 3, "intel": 1,
	"ammo_9mm": 12, "ammo_556": 6, "ammo_12g": 5, "ammo_357": 3, "ammo_762": 2,
	"bandage": 10, "tourniquet": 4, "splint": 4, "morphine": 4, "epinephrine": 2,
	"blood_bag": 2, "surgical_kit": 1,
	"pistol": 2, "smg": 1, "shotgun": 1, "revolver": 1, "rifle": 1,
}


static func get_item(id: String) -> Dictionary:
	return DB.get(id, DB["scrap"])


static func item_name(id: String) -> String:
	return str(get_item(id)["name"])


static func type_of(id: String) -> String:
	return str(get_item(id)["type"])


static func is_med(id: String) -> bool:
	return DB.has(id) and type_of(id) == "med"


static func is_weapon(id: String) -> bool:
	return DB.has(id) and type_of(id) == "weapon"


## What the trader pays for one of this item (one round, for ammo).
static func sell_value(id: String) -> int:
	var it := get_item(id)
	if it.has("value"):
		return int(it["value"])
	if it["type"] == "ammo":
		return maxi(int(it["price"]) / 2, 1)
	return int(it.get("price", 0)) / 2


static func roll(rng: RandomNumberGenerator) -> String:
	var total := 0
	for k in WEIGHTS:
		total += WEIGHTS[k]
	var r := rng.randi_range(1, total)
	for k in WEIGHTS:
		r -= WEIGHTS[k]
		if r <= 0:
			return k
	return "scrap"
