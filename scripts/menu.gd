class_name Menu
extends Control
## Hideout between raids: stash, trader and the button to deploy.

signal start_raid

var info: Label
var stash_label: Label
var status: Label
var ammo_button: Button
var bandage_button: Button
var sell_button: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.1)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size = Vector2(520, 0)
	center.add_child(box)

	var title := Label.new()
	title.text = "EXFIL"
	title.add_theme_font_size_override("font_size", 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	status = _text(box, 18)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.modulate = Color(1, 0.85, 0.5)
	info = _text(box, 18)
	stash_label = _text(box, 16)

	var start := _button(box, "DEPLOY TO RAID")
	start.custom_minimum_size.y = 48
	start.pressed.connect(func(): start_raid.emit())

	sell_button = _button(box, "")
	sell_button.pressed.connect(_on_sell)
	ammo_button = _button(box, "Buy %d rounds  ($%d)" % [Game.AMMO_PACK, Game.AMMO_PRICE])
	ammo_button.pressed.connect(_on_buy_ammo)
	bandage_button = _button(box, "Buy bandage  ($%d)" % Game.BANDAGE_PRICE)
	bandage_button.pressed.connect(_on_buy_bandage)
	_button(box, "Quit").pressed.connect(func(): get_tree().quit())

	var help := _text(box, 14)
	help.modulate = Color(0.7, 0.7, 0.7)
	help.text = "WASD move · Shift sprint · Space jump · Mouse aim · Click shoot\nR reload · E pick up · H bandage · Esc free mouse\nYour kit (ammo, bandages) goes with you. Die and you lose it and your backpack."
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	status.text = Game.last_result
	refresh()


func _text(parent: Node, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _button(parent: Node, text: String) -> Button:
	var b := Button.new()
	b.text = text
	parent.add_child(b)
	return b


func refresh() -> void:
	info.text = "Money: $%d\nKit for next raid: %d rounds, %d bandages\nRaids: %d   Extracted: %d" % [
		Game.money, Game.kit_ammo, Game.kit_bandages, Game.raids, Game.extracts]
	var counts := {}
	for id in Game.stash:
		counts[id] = int(counts.get(id, 0)) + 1
	var lines: Array[String] = []
	for id in counts:
		var item := Items.get_item(id)
		lines.append("  %dx %s  ($%d)" % [counts[id], item["name"], counts[id] * int(item["value"])])
	stash_label.text = "Stash:\n" + ("\n".join(lines) if not lines.is_empty() else "  (empty)")
	sell_button.text = "Sell all loot  (+$%d)" % Game.stash_value()
	sell_button.disabled = Game.stash.is_empty()
	ammo_button.disabled = Game.money < Game.AMMO_PRICE
	bandage_button.disabled = Game.money < Game.BANDAGE_PRICE


func _on_sell() -> void:
	var earned: int = Game.sell_all()
	status.text = "Sold loot for $%d." % earned
	refresh()


func _on_buy_ammo() -> void:
	if Game.buy_ammo():
		status.text = "Bought %d rounds." % Game.AMMO_PACK
	refresh()


func _on_buy_bandage() -> void:
	if Game.buy_bandage():
		status.text = "Bought a bandage."
	refresh()
