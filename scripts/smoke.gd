class_name Smoke
extends RefCounted
## Headless checks. Never touch the save file (Game.no_save is set for --smoke*).
##   Godot --headless --path . -- --smoke         solo raid + medical + guns + loot + extract
##   Godot --headless --path . -- --smoke-host    host a game, wait for one client, run a raid
##   Godot --headless --path . -- --smoke-join    join 127.0.0.1 and check the shared raid

static var fails := 0


static func check(ok: bool, what: String) -> void:
	print("SMOKE %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		fails += 1


static func finish(main, tag: String) -> void:
	print("SMOKE %s DONE  %d failure(s)" % [tag, fails])
	print("SMOKE: OK" if fails == 0 else "SMOKE: FAILED")
	main.get_tree().quit(0 if fails == 0 else 1)


static func count(raid: Raid, type: Variant) -> int:
	var n := 0
	for c in raid.get_children():
		if is_instance_of(c, type) and not c.is_queued_for_deletion():
			n += 1
	return n


static func medical_unit() -> void:
	var m := Medical.new()
	m.hit("l_leg", 26.0)
	check(m.is_bleeding(), "medical: leg hit bleeds")
	m.apply_treatment("bandage", "l_leg")
	check(m.is_bleeding(), "medical: one bandage only halves a large wound")
	m.apply_treatment("bandage", "l_leg")
	check(not m.is_bleeding(), "medical: second bandage closes it")
	m.fractured["l_leg"] = false   # the hit above may have broken it (30% chance)
	m.fractured["r_leg"] = true
	check(not m.can_sprint() and m.speed_multiplier() < 0.5, "medical: broken leg slows you and stops sprinting")
	check(Medical.check(m.to_view(), "splint", "r_leg") == "", "medical: splint allowed on a fracture")
	m.apply_treatment("splint", "r_leg")
	check(m.speed_multiplier() > 0.7 and not m.can_sprint(), "medical: splint restores walking, not sprinting")
	m.hit("r_arm", 20.0)
	m.apply_treatment("tourniquet", "r_arm")
	check(not m.is_bleeding(), "medical: tourniquet stops limb bleeding")
	m.apply_treatment("tourniquet", "r_arm")
	m.apply_treatment("bandage", "r_arm")
	m.blood = Medical.BLOOD_UNCONSCIOUS - 0.05
	m.tick(0.1)
	check(not m.conscious, "medical: low blood knocks you out")
	check(m.apply_treatment("epinephrine", "torso").begins_with("Epinephrine had no effect"), "medical: epinephrine needs blood")
	m.blood = 4.5
	m.apply_treatment("epinephrine", "torso")
	check(m.conscious, "medical: epinephrine wakes with enough blood")
	m.apply_treatment("morphine", "torso")
	m.apply_treatment("morphine", "torso")
	m.apply_treatment("morphine", "torso")
	check(not m.conscious, "medical: morphine overdose knocks you out")
	var h := Medical.new()
	h.hit("head", 40.0)
	check(h.dead, "medical: big head hit kills")
	var b := Medical.new()
	b.hit("torso", 30.0)
	b.tick(200.0)
	check(b.dead and b.cause == "Blood loss", "medical: untreated wound bleeds out")


static func solo(main) -> void:
	print("SMOKE solo start")
	medical_unit()
	main.show_menu()
	await main.get_tree().create_timer(0.3).timeout
	var smg_before := Game.count("smg")
	main.deploy(12345)
	var raid := main.current as Raid
	await main.get_tree().create_timer(1.0).timeout
	var p := raid.local_player
	check(p != null and p.current_weapon() == "smg", "raid: deployed with the SMG in hand")
	check(Game.count("smg") == smg_before - 1, "raid: SMG left the stash")
	check(int(p.mags.get("smg", 0)) == 30, "raid: SMG magazine loaded")
	check(count(raid, Loot) == Raid.LOOT_COUNT, "raid: loot spawned (%d)" % count(raid, Loot))
	check(count(raid, Bot) == Raid.BOT_COUNT, "raid: raiders spawned (%d)" % count(raid, Bot))
	check(raid.extracts.size() == 2, "raid: two extracts")

	# Guns
	p.switch_to("secondary")
	check(p.current_weapon() == "pistol", "guns: switched to pistol")
	p._fire_cd = 0.0
	p._try_fire()
	check(int(p.mags["pistol"]) == 14, "guns: firing uses a round")
	p.start_reload()
	p._finish_reload()
	check(int(p.mags["pistol"]) == 15, "guns: reload refills the magazine")

	# Kill a raider through the host's hit handler
	var bot: Bot = null
	for c in raid.get_children():
		if c is Bot:
			bot = c
			break
	var loot_before := count(raid, Loot)
	for i in 5:
		raid.hit_bot(str(bot.name), "head", 30.0)
	await main.get_tree().create_timer(0.2).timeout
	check(count(raid, Bot) == Raid.BOT_COUNT - 1, "raiders: headshots kill a raider")
	check(count(raid, Loot) > loot_before, "raiders: dead raider drops loot")
	check(Game.kills == 1, "raiders: kill counted")

	# Pick up loot through the host
	var loot := Loot.new()
	loot.name = "TestWatch"
	loot.item_id = "gold_watch"
	loot.position = p.global_position + Vector3(1, 0, 0)
	raid.add_child(loot)
	raid.request_pickup("TestWatch")
	await main.get_tree().create_timer(0.2).timeout
	check(p.backpack.has("gold_watch"), "loot: watch picked up into the backpack")

	# Treatment through the timed action
	p.med.hit("l_leg", 14.0)
	var bandages := int(p.med_items.get("bandage", 0))
	p.start_action("bandage", "l_leg", p)
	check(p.action == "bandage", "treatment: timed bandage started")
	p.action_left = 0.0
	p._update_action(0.016)
	check(not p.med.is_bleeding() and int(p.med_items["bandage"]) == bandages - 1, "treatment: bandage applied and used up")

	# Extract
	p.extract()
	await main.get_tree().create_timer(0.3).timeout
	check(raid.local_done, "extract: player is out")
	check(Game.count("gold_watch") >= 1, "extract: watch reached the stash")
	check(Game.count("smg") == smg_before, "extract: SMG came home")
	await main.get_tree().create_timer(4.5).timeout
	check(main.current is Menu, "flow: back in the hideout after the raid")
	finish(main, "solo")


static func host(main) -> void:
	print("SMOKE host start")
	Game.player_name = "Host"
	check(Net.host(Net.DEFAULT_PORT + 11) == OK, "net: hosting")
	main.show_menu()
	var waited := 0.0
	while Net.players.size() < 2 and waited < 20.0:
		await main.get_tree().create_timer(0.25).timeout
		waited += 0.25
	check(Net.players.size() == 2, "net: client registered (%s)" % str(Net.players.values()))
	main._on_deploy_requested()
	await main.get_tree().create_timer(1.0).timeout
	var raid := main.current as Raid
	check(raid != null and raid.players.size() == 2, "net: raid has both players")
	var client_id := 0
	for id in Net.players:
		if id != 1:
			client_id = id
	var puppet: Player = raid.players.get(client_id)
	var start := puppet.global_position
	var moved := 0.0
	var got_view := false
	# Sample while the client is still in the raid (it extracts after a few seconds).
	for i in 24:
		await main.get_tree().create_timer(0.25).timeout
		if not is_instance_valid(puppet):
			break
		moved = maxf(moved, puppet.global_position.distance_to(start))
		got_view = got_view or not puppet.view.is_empty()
	check(moved > 1.0, "net: host sees the client move (%.1f m)" % moved)
	check(got_view, "net: host gets the client's medical state")
	print("SMOKE host extracts: " + ", ".join(raid.extracts.map(func(z): return z.zone_name)))
	raid.local_player.extract()
	var waited2 := 0.0
	while not (main.current is Menu) and waited2 < 25.0:
		await main.get_tree().create_timer(0.25).timeout
		waited2 += 0.25
	check(main.current is Menu, "net: squad returned to the hideout once everyone was out")
	finish(main, "host")


static func join(main) -> void:
	print("SMOKE join start")
	Game.player_name = "Client"
	main.show_menu()
	check(Net.join("127.0.0.1", Net.DEFAULT_PORT + 11) == OK, "net: connecting")
	var waited := 0.0
	while not (main.current is Raid) and waited < 30.0:
		await main.get_tree().create_timer(0.25).timeout
		waited += 0.25
	var raid := main.current as Raid
	check(raid != null, "net: host deployed us into the raid")
	if raid == null:
		finish(main, "join")
		return
	await main.get_tree().create_timer(1.5).timeout
	check(raid.players.size() == 2, "net: both players in the raid")
	check(count(raid, Loot) >= Raid.LOOT_COUNT, "net: host's loot arrived (%d)" % count(raid, Loot))
	check(count(raid, Bot) == Raid.BOT_COUNT, "net: host's raiders arrived (%d)" % count(raid, Bot))
	print("SMOKE join extracts: " + ", ".join(raid.extracts.map(func(z): return z.zone_name)))

	var p := raid.local_player
	p.global_position += Vector3(3, 0, 0)   # host should see this

	# Pick up loot through the host
	var target: Loot = null
	for c in raid.get_children():
		if c is Loot and Items.type_of(c.item_id) == "loot":
			target = c
			break
	var before := p.backpack.size()
	raid.request_pickup.rpc_id(1, str(target.name))
	await main.get_tree().create_timer(1.0).timeout
	check(p.backpack.size() == before + 1, "net: pickup confirmed by the host")
	check(not is_instance_valid(target) or target.is_queued_for_deletion(), "net: picked-up loot removed")

	# Kill a raider through the host
	var bot: Bot = null
	for c in raid.get_children():
		if c is Bot:
			bot = c
			break
	var bot_name := str(bot.name)
	for i in 5:
		raid.hit_bot.rpc_id(1, bot_name, "head", 30.0)
	await main.get_tree().create_timer(1.0).timeout
	check(raid.get_node_or_null(bot_name) == null, "net: raider killed by the client disappears")
	check(Game.kills == 1, "net: client credited with the kill")

	p.extract()
	var waited2 := 0.0
	while not (main.current is Menu) and waited2 < 25.0:
		await main.get_tree().create_timer(0.25).timeout
		waited2 += 0.25
	check(main.current is Menu, "net: back in the hideout with the squad")
	finish(main, "join")
