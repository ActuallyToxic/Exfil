class_name Menu
extends Control
## Hideout between raids: squad and deploy, loadout, trader, stash.

signal deploy_requested

var _tabs: TabContainer
var _status: Label
var _money: Label
var _stats: Label
var _roster: Label
var _deploy: Button
var _name_edit: LineEdit
var _ip_edit: LineEdit
var _host_btn: Button
var _join_btn: Button
var _leave_btn: Button
var _loadout_box: VBoxContainer
var _trader_box: GridContainer
var _stash_box: GridContainer
var _sell_loot: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.1)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	var header := HBoxContainer.new()
	col.add_child(header)
	var title := Label.new()
	title.text = "EXFIL"
	title.add_theme_font_size_override("font_size", 48)
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_money = Label.new()
	_money.add_theme_font_size_override("font_size", 24)
	_money.modulate = Color(1, 0.85, 0.5)
	header.add_child(_money)

	_status = Label.new()
	_status.modulate = Color(1, 0.85, 0.5)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = Game.last_result
	col.add_child(_status)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_tabs)
	_build_squad_tab()
	_build_loadout_tab()
	_build_trader_tab()
	_build_stash_tab()

	Net.roster_changed.connect(_refresh_squad)
	Net.status.connect(set_status)
	refresh()


func set_status(text: String) -> void:
	if is_instance_valid(_status):
		_status.text = text


func _page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	return box


func _heading(parent: Node, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 22)
	parent.add_child(l)


func _button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


# ---------- squad / deploy ----------

func _build_squad_tab() -> void:
	var box := _page("Squad")
	_stats = Label.new()
	box.add_child(_stats)

	_deploy = _button(box, "DEPLOY TO RAID", func(): deploy_requested.emit())
	_deploy.custom_minimum_size.y = 48

	_heading(box, "Multiplayer (co-op)")
	var name_row := HBoxContainer.new()
	box.add_child(name_row)
	var nl := Label.new()
	nl.text = "Your name "
	name_row.add_child(nl)
	_name_edit = LineEdit.new()
	_name_edit.text = Game.player_name
	_name_edit.max_length = 20
	_name_edit.custom_minimum_size.x = 220
	_name_edit.text_submitted.connect(func(t): Net.rename(t))
	_name_edit.focus_exited.connect(func(): Net.rename(_name_edit.text))
	name_row.add_child(_name_edit)

	var net_row := HBoxContainer.new()
	net_row.add_theme_constant_override("separation", 8)
	box.add_child(net_row)
	_host_btn = _button(net_row, "Host a game", func():
		Net.rename(_name_edit.text)
		Net.host())
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "Host's IP address"
	_ip_edit.text = "127.0.0.1"
	_ip_edit.custom_minimum_size.x = 200
	net_row.add_child(_ip_edit)
	_join_btn = _button(net_row, "Join", func():
		Net.rename(_name_edit.text)
		Net.join(_ip_edit.text))
	_leave_btn = _button(net_row, "Leave / play solo", func():
		Net.leave()
		set_status("Playing solo."))

	_roster = Label.new()
	box.add_child(_roster)
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.modulate = Color(0.7, 0.7, 0.7)
	help.text = ("The host presses Host, friends type the host's IP and press Join, then the host deploys the squad. "
		+ "Port %d (UDP) must be reachable on the host: on the same Wi-Fi use the host's local IP; over the internet "
		+ "use port forwarding or a free VPN like Tailscale or Radmin VPN. Everyone keeps their own stash.") % Net.DEFAULT_PORT
	box.add_child(help)

	_heading(box, "Controls")
	var controls := Label.new()
	controls.text = ("WASD move · Shift sprint · Space jump · Mouse aim · Click shoot (hold for automatic)\n"
		+ "1 / 2 or mouse wheel switch weapon · R reload · E pick up · Tab treatment · Esc free mouse\n"
		+ "While unconscious: G give up")
	box.add_child(controls)


func _refresh_squad() -> void:
	if not is_instance_valid(_roster):
		return
	var names: Array[String] = []
	for id in Net.sorted_ids():
		names.append("%s%s" % [Net.players[id], "  (host)" if id == 1 else ""])
	if Net.is_online():
		_roster.text = "Squad (%d):  %s" % [names.size(), ",  ".join(names)]
	else:
		_roster.text = "Playing solo."
	var host := Net.is_host()
	_deploy.disabled = not host
	_deploy.text = "DEPLOY TO RAID" if host else "Waiting for the host to deploy..."
	_host_btn.disabled = Net.is_online()
	_join_btn.disabled = Net.is_online()
	_leave_btn.disabled = not Net.is_online()


# ---------- loadout ----------

func _build_loadout_tab() -> void:
	_loadout_box = _page("Loadout")


func _refresh_loadout() -> void:
	for c in _loadout_box.get_children():
		c.queue_free()
	var warn := Label.new()
	warn.text = "Everything here comes out of your stash when you deploy, and is lost if you die."
	warn.modulate = Color(1, 0.75, 0.6)
	_loadout_box.add_child(warn)

	for slot in ["primary", "secondary"]:
		_heading(_loadout_box, slot.capitalize() + " weapon")
		var opt := OptionButton.new()
		opt.add_item("(none)")
		opt.set_item_metadata(0, "")
		var ids: Array[String] = [""]
		for w in Items.WEAPON_ORDER:
			if Items.get_item(w)["slot"] == slot and Game.count(w) > 0:
				var info := Items.get_item(w)
				opt.add_item("%s   (%s, own %d)" % [Items.item_name(w), Items.item_name(str(info["ammo"])), Game.count(w)])
				ids.append(w)
		var current := str(Game.loadout.get(slot, ""))
		opt.selected = maxi(ids.find(current), 0)
		opt.item_selected.connect(func(i):
			Game.set_loadout_weapon(slot, ids[i])
			refresh())
		_loadout_box.add_child(opt)

	_heading(_loadout_box, "Ammo (rounds)")
	var any_ammo := false
	for a in Items.AMMO_ORDER:
		if Game.count(a) > 0:
			any_ammo = true
			_amount_row(_loadout_box, "ammo", a, Game.count(a), 10)
	if not any_ammo:
		_loadout_box.add_child(_dim("You have no ammo. Buy some from the trader."))

	_heading(_loadout_box, "Medical supplies")
	var any_med := false
	for m in Items.MED_ORDER:
		if Game.count(m) > 0:
			any_med = true
			_amount_row(_loadout_box, "meds", m, mini(Game.count(m), Game.MAX_MEDS_PER_TYPE), 1)
	if not any_med:
		_loadout_box.add_child(_dim("You have no medical supplies. Buy some from the trader."))


func _amount_row(parent: Node, key: String, id: String, max_n: int, step: int) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = Items.item_name(id)
	l.custom_minimum_size.x = 220
	row.add_child(l)
	var spin := SpinBox.new()
	spin.min_value = 0
	spin.max_value = max_n
	spin.step = step
	spin.allow_greater = false
	spin.value = int((Game.loadout.get(key, {}) as Dictionary).get(id, 0))
	spin.value_changed.connect(func(v): Game.set_loadout_amount(key, id, int(v)))
	row.add_child(spin)
	var own := Label.new()
	own.text = "   of %d" % Game.count(id)
	own.modulate = Color(0.7, 0.7, 0.7)
	row.add_child(own)


func _dim(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate = Color(0.65, 0.65, 0.65)
	return l


# ---------- trader ----------

func _build_trader_tab() -> void:
	var box := _page("Trader")
	_trader_box = GridContainer.new()
	_trader_box.columns = 5
	_trader_box.add_theme_constant_override("h_separation", 18)
	box.add_child(_trader_box)


func _refresh_trader() -> void:
	for c in _trader_box.get_children():
		c.queue_free()
	for h in ["Item", "Type", "Price", "You own", ""]:
		var l := Label.new()
		l.text = h
		l.modulate = Color(0.7, 0.7, 0.7)
		_trader_box.add_child(l)
	var order: Array[String] = []
	order.append_array(Items.WEAPON_ORDER)
	order.append_array(Items.AMMO_ORDER)
	order.append_array(Items.MED_ORDER)
	for id in order:
		var info := Items.get_item(id)
		var t := str(info["type"])
		var name_label := Label.new()
		name_label.text = Items.item_name(id) + ("  x%d" % int(info["pickup"]) if t == "ammo" else "")
		name_label.tooltip_text = _describe(id)
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		_trader_box.add_child(name_label)
		var type_label := Label.new()
		type_label.text = t.capitalize()
		_trader_box.add_child(type_label)
		var price := Label.new()
		price.text = "$%d" % Game.buy_price(id)
		_trader_box.add_child(price)
		var own := Label.new()
		own.text = str(Game.count(id))
		_trader_box.add_child(own)
		var b := Button.new()
		b.text = "Buy"
		b.disabled = Game.money < Game.buy_price(id)
		b.pressed.connect(func():
			if Game.buy(id):
				set_status("Bought " + Items.item_name(id))
			refresh())
		_trader_box.add_child(b)


func _describe(id: String) -> String:
	var info := Items.get_item(id)
	match str(info["type"]):
		"weapon":
			return "%s weapon · %s · %d damage%s · %d-round magazine%s" % [str(info["slot"]).capitalize(),
				Items.item_name(str(info["ammo"])), int(info["damage"]),
				(" x%d pellets" % int(info["pellets"])) if int(info["pellets"]) > 1 else "",
				int(info["mag"]), " · automatic" if info["auto"] else ""]
		"med":
			return str(info["desc"])
		"ammo":
			return "%d rounds per box" % int(info["pickup"])
	return ""


# ---------- stash ----------

func _build_stash_tab() -> void:
	var box := _page("Stash")
	_sell_loot = _button(box, "Sell all loot", func():
		var earned := Game.sell_all_loot()
		set_status("Sold loot for $%d." % earned)
		refresh())
	_stash_box = GridContainer.new()
	_stash_box.columns = 5
	_stash_box.add_theme_constant_override("h_separation", 18)
	box.add_child(_stash_box)


func _refresh_stash() -> void:
	for c in _stash_box.get_children():
		c.queue_free()
	for h in ["Item", "Count", "Sells for (each)", "", ""]:
		var l := Label.new()
		l.text = h
		l.modulate = Color(0.7, 0.7, 0.7)
		_stash_box.add_child(l)
	var order: Array[String] = []
	order.append_array(Items.WEAPON_ORDER)
	order.append_array(Items.AMMO_ORDER)
	order.append_array(Items.MED_ORDER)
	order.append_array(Items.LOOT_ORDER)
	for id in order:
		var n := Game.count(id)
		if n <= 0:
			continue
		var name_label := Label.new()
		name_label.text = Items.item_name(id)
		_stash_box.add_child(name_label)
		var c := Label.new()
		c.text = str(n)
		_stash_box.add_child(c)
		var v := Label.new()
		v.text = "$%d" % Items.sell_value(id)
		_stash_box.add_child(v)
		var step := int(Items.get_item(id).get("pickup", 1))
		var one := Button.new()
		one.text = "Sell %d" % mini(step, n)
		one.pressed.connect(func():
			Game.sell(id, step)
			refresh())
		_stash_box.add_child(one)
		var all := Button.new()
		all.text = "Sell all"
		all.pressed.connect(func():
			Game.sell(id, Game.count(id))
			refresh())
		_stash_box.add_child(all)
	var loot_value := Game.stash_loot_value()
	_sell_loot.text = "Sell all loot (+$%d)" % loot_value
	_sell_loot.disabled = loot_value <= 0


func refresh() -> void:
	_money.text = "$%d" % Game.money
	_stats.text = "Raids: %d    Extracted: %d    Raider kills: %d" % [Game.raids, Game.extracts, Game.kills]
	_refresh_squad()
	_refresh_loadout()
	_refresh_trader()
	_refresh_stash()
