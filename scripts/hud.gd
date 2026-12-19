class_name Hud
extends CanvasLayer
## In-raid screen: body status, blood, weapon, extracts, timer, prompts, effects.

var squad_left := 0
var med_menu: MedMenu

var _stats: Label
var _weapon: Label
var _timer: Label
var _extracts: Label
var _prompt: Label
var _message: Label
var _center: Label
var _crosshair: Label
var _bar: ProgressBar
var _bar_label: Label
var _flash: ColorRect
var _vision: ColorRect
var _blackout: ColorRect
var _blackout_text: Label
var _result: Label
var _body: BodyFigure
var _message_time := 0.0


func _ready() -> void:
	_vision = _rect(Color(0, 0, 0, 0))
	_flash = _rect(Color(0.8, 0, 0, 0))

	_body = BodyFigure.new()
	add_child(_body)
	_body.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_body.position += Vector2(20, -190)
	_body.custom_minimum_size = Vector2(90, 170)
	_body.size = Vector2(90, 170)

	_stats = _label(Control.PRESET_BOTTOM_LEFT, Vector2(120, -20), 18)
	_stats.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_weapon = _label(Control.PRESET_BOTTOM_RIGHT, Vector2(-20, -20), 20, HORIZONTAL_ALIGNMENT_RIGHT)
	_weapon.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_weapon.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_timer = _label(Control.PRESET_CENTER_TOP, Vector2(0, 14), 28, HORIZONTAL_ALIGNMENT_CENTER)
	_timer.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_extracts = _label(Control.PRESET_TOP_LEFT, Vector2(20, 16), 17)
	_crosshair = _label(Control.PRESET_CENTER, Vector2.ZERO, 22, HORIZONTAL_ALIGNMENT_CENTER)
	_crosshair.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_crosshair.grow_vertical = Control.GROW_DIRECTION_BOTH
	_crosshair.text = "+"
	_prompt = _label(Control.PRESET_CENTER, Vector2(0, 48), 19, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message = _label(Control.PRESET_CENTER, Vector2(0, -110), 24, HORIZONTAL_ALIGNMENT_CENTER)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center = _label(Control.PRESET_CENTER_BOTTOM, Vector2(0, -40), 18, HORIZONTAL_ALIGNMENT_CENTER)
	_center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center.grow_vertical = Control.GROW_DIRECTION_BEGIN

	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(360, 10)
	add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_bar.position += Vector2(-180, 120)
	_bar.size = Vector2(360, 10)
	_bar_label = _label(Control.PRESET_CENTER, Vector2(0, 92), 18, HORIZONTAL_ALIGNMENT_CENTER)
	_bar_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.visible = false

	_blackout = _rect(Color(0, 0, 0, 0.97))
	_blackout.visible = false
	_blackout_text = _label(Control.PRESET_CENTER, Vector2(0, -40), 22, HORIZONTAL_ALIGNMENT_CENTER)
	_blackout_text.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_blackout_text.grow_vertical = Control.GROW_DIRECTION_BOTH
	_blackout_text.visible = false

	_result = _label(Control.PRESET_CENTER_TOP, Vector2(0, 120), 22, HORIZONTAL_ALIGNMENT_CENTER)
	_result.grow_horizontal = Control.GROW_DIRECTION_BOTH

	med_menu = MedMenu.new()
	add_child(med_menu)


func _rect(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


func _label(preset: Control.LayoutPreset, offset: Vector2, font_size: int,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	l.set_anchors_and_offsets_preset(preset)
	l.position += offset
	return l


func _process(delta: float) -> void:
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			_message.text = ""
	_flash.color.a = move_toward(_flash.color.a, 0.0, delta * 1.5)


func show_message(text: String, seconds: float = 2.5) -> void:
	_message.text = text
	_message_time = seconds


func flash_damage() -> void:
	_flash.color.a = 0.35


func _time_text(seconds: float) -> String:
	var s := maxi(int(seconds), 0)
	return "%02d:%02d" % [s / 60, s % 60]


func update_raid(raid: Raid, p: Player, zone: ExtractZone) -> void:
	_timer.text = _time_text(raid.time_left)
	_timer.modulate = Color(1, 0.4, 0.4) if raid.time_left < 60.0 else Color.WHITE
	var v: Dictionary = p.med.to_view()
	_body.view = v
	_body.queue_redraw()

	var bleeding := false
	for part in v["parts"]:
		if v["parts"][part]["bleeding"]:
			bleeding = true
	var flags: Array[String] = []
	if bleeding:
		flags.append("BLEEDING")
	if v["morphine"]:
		flags.append("morphine")
	if v["transfusing"]:
		flags.append("transfusing")
	_stats.text = "Blood %.1f L\nPain: %s\n%s\n[Tab] treat" % [
		float(v["blood"]), _pain_word(float(v["pain"])), "  ".join(flags)]
	_stats.modulate = Color(1, 0.55, 0.5) if bleeding else Color.WHITE

	var w := p.current_weapon()
	var wtext := "No weapon"
	if w != "":
		var info := Items.get_item(w)
		var ammo := str(info["ammo"])
		wtext = "%s\n%d / %d %s%s" % [Items.item_name(w), int(p.mags.get(w, 0)), int(p.reserve.get(ammo, 0)),
			Items.item_name(ammo), "  (reloading)" if p.is_reloading() else ""]
	var other := "secondary" if p.current_slot == "primary" else "primary"
	var other_w := str(p.weapons.get(other, ""))
	_weapon.text = "%s\n%s\nBackpack %d / %d  ($%d)" % [wtext,
		("[%s] %s" % ["2" if other == "secondary" else "1", Items.item_name(other_w)]) if other_w != "" else "",
		p.backpack.size(), Player.BACKPACK_SLOTS, p.backpack_value()]

	_extracts.text = _extract_text(raid, p)

	var conscious := bool(v["conscious"])
	_blackout.visible = not conscious
	_blackout_text.visible = not conscious
	_crosshair.visible = conscious and not med_menu.visible
	if not conscious:
		_blackout_text.text = "UNCONSCIOUS\n\nBlood %.1f L\nA squadmate can bandage you and wake you with epinephrine.\nYou may come round on your own once the bleeding stops.\n\n[G] give up" % float(v["blood"])
	var loss := p.med.vision_loss()
	_vision.color.a = loss * 0.75

	# Progress bars: treatment, then extraction.
	var act := p.action_text()
	if act != "":
		_bar.visible = true
		_bar.value = 100.0 * (1.0 - p.action_left / maxf(p.action_total, 0.01))
		_bar_label.text = act
	elif zone and conscious:
		_bar.visible = true
		_bar.value = 100.0 * raid.extract_progress / Raid.EXTRACT_TIME
		_bar_label.text = "Extracting at %s...  %.1fs" % [zone.zone_name, Raid.EXTRACT_TIME - raid.extract_progress]
	else:
		_bar.visible = false
		_bar_label.text = ""

	_prompt.text = ""
	if conscious:
		var loot := p.looking_at as Loot
		var mate := p.looking_at as Player
		if loot and is_instance_valid(loot):
			_prompt.text = "[E] Take " + Items.item_name(loot.item_id)
		elif mate and is_instance_valid(mate):
			var down := not bool(mate.view.get("conscious", true))
			_prompt.text = "[Tab] Treat %s%s" % [mate.display_name, "  (UNCONSCIOUS)" if down else ""]


func _extract_text(raid: Raid, p: Player) -> String:
	var lines: Array[String] = ["EXTRACTS"]
	for z in raid.extracts:
		var rel := p.to_local(z.global_position)
		var angle := rad_to_deg(atan2(rel.x, -rel.z))
		var dir := "ahead"
		if absf(angle) > 135.0:
			dir = "behind"
		elif angle > 20.0:
			dir = "%d° right" % int(angle)
		elif angle < -20.0:
			dir = "%d° left" % int(-angle)
		lines.append("%s   %dm   %s" % [z.zone_name, int(p.global_position.distance_to(z.global_position)), dir])
	return "\n".join(lines)


func update_spectator(raid: Raid) -> void:
	_timer.text = _time_text(raid.time_left)
	for c in [_stats, _weapon, _extracts, _prompt, _crosshair, _bar, _bar_label, _blackout, _blackout_text, _body, _vision]:
		c.visible = false
	_center.text = ("Waiting for %d squadmate%s to finish the raid..." % [squad_left, "" if squad_left == 1 else "s"]) \
		if squad_left > 0 else "Raid over. Back to the hideout..."


func show_result(result: String, lines: Array[String]) -> void:
	var titles := {"EXTRACTED": "EXTRACTED", "KIA": "KILLED IN ACTION", "MIA": "MISSING IN ACTION"}
	var colors := {"EXTRACTED": Color(0.5, 1, 0.6), "KIA": Color(1, 0.35, 0.35), "MIA": Color(1, 0.7, 0.3)}
	var shown: Array[String] = lines.slice(0, 14)
	_result.text = str(titles.get(result, result)) + "\n\n" + "\n".join(shown)
	_result.modulate = colors.get(result, Color.WHITE)
	med_menu.close()


func _pain_word(p: float) -> String:
	if p < 0.1:
		return "none"
	if p < 0.35:
		return "mild"
	if p < 0.7:
		return "moderate"
	return "severe"


## Body diagram: each part coloured by damage, red outline when bleeding,
## F = fracture, S = splinted, T = tourniquet.
class BodyFigure extends Control:
	var view := {}
	const LAYOUT := {
		"head": Rect2(33, 0, 24, 24), "torso": Rect2(25, 28, 40, 60),
		"l_arm": Rect2(5, 28, 16, 58), "r_arm": Rect2(69, 28, 16, 58),
		"l_leg": Rect2(25, 92, 19, 72), "r_leg": Rect2(46, 92, 19, 72),
	}

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if view.is_empty():
			return
		var pulse := absf(sin(Time.get_ticks_msec() / 200.0))
		var font := get_theme_default_font()
		for part in LAYOUT:
			var r: Rect2 = LAYOUT[part]
			var pv: Dictionary = view["parts"][part]
			var f := float(pv["dmg"]) / float(Medical.MAX_DAMAGE[part])
			var col := Color(0.35, 0.8, 0.35)
			if f >= 0.66:
				col = Color(0.85, 0.2, 0.15)
			elif f >= 0.33:
				col = Color(0.95, 0.55, 0.15)
			elif f > 0.0:
				col = Color(0.9, 0.85, 0.3)
			col.a = 0.85
			draw_rect(r, col)
			if pv["bleeding"]:
				draw_rect(r.grow(2), Color(1, 0, 0, 0.5 + pulse * 0.5), false, 2.0)
			var tag := ""
			if pv["fracture"]:
				tag = "S" if pv["splint"] else "F"
			if pv["tq"]:
				tag += "T"
			if tag != "":
				draw_string(font, r.position + Vector2(3, r.size.y / 2 + 6), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.BLACK)
