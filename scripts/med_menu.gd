class_name MedMenu
extends PanelContainer
## Treatment menu (Tab). Treats yourself, or the squadmate you're looking at.
## Pick a body part, then a supply. You can keep walking while it's open.

var medic: Player
var patient: Player
var selected := "torso"

var _title: Label
var _summary: Label
var _info: Label
var _part_buttons := {}
var _item_buttons := {}


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(760, 440)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.1, 0.92)
	style.set_content_margin_all(14)
	style.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", style)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 24)
	col.add_child(_title)
	_summary = Label.new()
	col.add_child(_summary)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(row)

	var parts := VBoxContainer.new()
	parts.custom_minimum_size = Vector2(450, 0)
	row.add_child(parts)
	var group := ButtonGroup.new()
	for part in Medical.PARTS:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): selected = part)
		parts.add_child(b)
		_part_buttons[part] = b

	var items := VBoxContainer.new()
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(items)
	for id in Items.MED_ORDER:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_use.bind(id))
		b.mouse_entered.connect(func(): _info.text = str(Items.get_item(id)["desc"]))
		items.add_child(b)
		_item_buttons[id] = b

	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(0, 44)
	col.add_child(_info)
	var hint := Label.new()
	hint.text = "[Tab] or [Esc] close"
	hint.modulate = Color(0.7, 0.7, 0.7)
	col.add_child(hint)


func open(by: Player, target: Player) -> void:
	medic = by
	patient = target
	visible = true
	_info.text = "Pick a body part on the left, then a supply on the right."
	(_part_buttons[selected] as Button).button_pressed = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()


func close() -> void:
	if not visible:
		return
	visible = false
	if medic and is_instance_valid(medic) and medic.is_conscious() and not medic.done:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _view() -> Dictionary:
	if not is_instance_valid(patient):
		return {}
	return patient.med.to_view() if patient == medic else patient.view


func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(medic) or not is_instance_valid(patient) or not medic.is_conscious():
		close()
		return
	if patient != medic and medic.global_position.distance_to(patient.global_position) > Player.REACH + 1.0:
		close()
		return
	_refresh()


func _refresh() -> void:
	var v := _view()
	if v.is_empty():
		return
	_title.text = "Treating: yourself" if patient == medic else "Treating: " + patient.display_name
	var state := "DEAD" if v["dead"] else ("conscious" if v["conscious"] else "UNCONSCIOUS")
	_summary.text = "Blood %.1f L     Pain %d%%     %s%s" % [float(v["blood"]), int(float(v["pain"]) * 100), state,
		"     on morphine" if v["morphine"] else ""]
	for part in _part_buttons:
		var pv: Dictionary = v["parts"][part]
		var bits: Array[String] = [str(Medical.PART_NAMES[part]), _severity(part, float(pv["dmg"]))]
		if int(pv["wounds"]) > 0:
			bits.append("%d wound%s" % [int(pv["wounds"]), "" if int(pv["wounds"]) == 1 else "s"])
		if pv["bleeding"]:
			bits.append("BLEEDING")
		if pv["tq"]:
			bits.append("TOURNIQUET")
		if pv["fracture"]:
			bits.append("FRACTURE (splinted)" if pv["splint"] else "FRACTURE")
		(_part_buttons[part] as Button).text = "   ".join(bits)
		(_part_buttons[part] as Button).modulate = Color(1, 0.6, 0.55) if pv["bleeding"] else Color.WHITE
	var tq_here := bool(v["parts"][selected]["tq"])
	for id in _item_buttons:
		var b: Button = _item_buttons[id]
		var n := int(medic.med_items.get(id, 0))
		b.text = "Remove tourniquet" if id == "tourniquet" and tq_here else "%s  (%d)" % [Items.item_name(id), n]
		b.disabled = n <= 0 and not (id == "tourniquet" and tq_here)


func _severity(part: String, dmg: float) -> String:
	var f := dmg / float(Medical.MAX_DAMAGE[part])
	if f <= 0.0:
		return "OK"
	if f < 0.33:
		return "light"
	if f < 0.66:
		return "moderate"
	return "severe"


func _use(id: String) -> void:
	var why := Medical.check(_view(), id, selected)
	if why != "":
		_info.text = why
		return
	medic.start_action(id, selected, patient)
	close()
