class_name Hud
extends CanvasLayer
## In-raid screen text: health, ammo, backpack, timer, extracts, prompts.

var stats: Label
var backpack: Label
var timer_label: Label
var extracts_label: Label
var prompt: Label
var message: Label
var crosshair: Label
var damage_flash: ColorRect
var _message_time := 0.0


func _ready() -> void:
	damage_flash = ColorRect.new()
	damage_flash.color = Color(0.8, 0.0, 0.0, 0.0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(damage_flash)
	damage_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	stats = _label(Control.PRESET_BOTTOM_LEFT, Vector2(20, -20), 20)
	stats.grow_vertical = Control.GROW_DIRECTION_BEGIN

	backpack = _label(Control.PRESET_BOTTOM_RIGHT, Vector2(-20, -20), 18, HORIZONTAL_ALIGNMENT_RIGHT)
	backpack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	backpack.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	timer_label = _label(Control.PRESET_CENTER_TOP, Vector2(0, 16), 28, HORIZONTAL_ALIGNMENT_CENTER)
	timer_label.grow_horizontal = Control.GROW_DIRECTION_BOTH

	extracts_label = _label(Control.PRESET_TOP_LEFT, Vector2(20, 16), 18)

	crosshair = _label(Control.PRESET_CENTER, Vector2.ZERO, 22, HORIZONTAL_ALIGNMENT_CENTER)
	crosshair.grow_horizontal = Control.GROW_DIRECTION_BOTH
	crosshair.grow_vertical = Control.GROW_DIRECTION_BOTH
	crosshair.text = "+"

	prompt = _label(Control.PRESET_CENTER, Vector2(0, 48), 20, HORIZONTAL_ALIGNMENT_CENTER)
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH

	message = _label(Control.PRESET_CENTER, Vector2(0, -90), 26, HORIZONTAL_ALIGNMENT_CENTER)
	message.grow_horizontal = Control.GROW_DIRECTION_BOTH


func _label(preset: Control.LayoutPreset, offset: Vector2, size: int,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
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
			message.text = ""
	damage_flash.color.a = move_toward(damage_flash.color.a, 0.0, delta * 1.5)


func show_message(text: String, seconds: float = 2.5) -> void:
	message.text = text
	_message_time = seconds


func flash_damage() -> void:
	damage_flash.color.a = 0.35


func update_player(p: Player) -> void:
	var reload := "  (reloading...)" if p.is_reloading() else ""
	stats.text = "HP  %d\nAmmo  %d / %d%s\nBandages  %d   [H] heal" % [
		ceili(p.health), p.mag, p.reserve, reload, p.bandages]
	backpack.text = "Backpack  %d / %d\nValue  $%d" % [
		p.backpack.size(), Player.BACKPACK_SLOTS, p.backpack_value()]
	if p.looking_at and is_instance_valid(p.looking_at):
		prompt.text = "[E] Take " + str(Items.get_item(p.looking_at.item_id)["name"])
	else:
		prompt.text = ""


func update_timer(seconds_left: float) -> void:
	var s := maxi(int(seconds_left), 0)
	timer_label.text = "%02d:%02d" % [s / 60, s % 60]
	timer_label.modulate = Color(1, 0.4, 0.4) if s < 60 else Color.WHITE
