class_name Raid
extends Node3D
## One raid, for the whole squad. Every peer builds the same map from a shared seed;
## the host spawns loot and raiders and settles pickups and hits on raiders.

const MAP_HALF := 50.0
const RAID_TIME := 600.0
const EXTRACT_TIME := 5.0
const LOOT_COUNT := 45
const BOT_COUNT := 8

var map_seed := 0
var rng := RandomNumberGenerator.new()    # map layout: identical on every peer
var srng := RandomNumberGenerator.new()   # host-only spawns

var corners: Array[Vector3] = [
	Vector3(-42, 0, -42), Vector3(42, 0, -42), Vector3(-42, 0, 42), Vector3(42, 0, 42)]
var corner_names: Array[String] = [
	"North-West Tunnel", "North-East Road", "South-West Bridge", "South-East Gate"]

var players := {}   # peer id -> Player
var local_player: Player
var hud: Hud
var extracts: Array[ExtractZone] = []
var buildings: Array[Dictionary] = []
var time_left := RAID_TIME
var extract_progress := 0.0
var local_done := false
var ready_done := false

var _pending := {}  # host: peer ids still in the raid
var _loot_id := 0
var _bot_id := 0
var _bot_sync := 0.0
var _ending := false


func _ready() -> void:
	rng.seed = map_seed
	srng.randomize()
	_build_environment()
	_build_map()
	var spawn := rng.randi_range(0, 3)
	_spawn_extracts(spawn)

	hud = Hud.new()
	add_child(hud)

	var ids := Net.sorted_ids()
	var me := multiplayer.get_unique_id()
	var base := corners[spawn]
	var side := Vector3(-base.z, 0, base.x).normalized()
	for i in ids.size():
		var id: int = ids[i]
		var p := Player.new()
		p.name = "P%d" % id
		p.peer_id = id
		p.display_name = str(Net.players.get(id, "Raider"))
		p.set_multiplayer_authority(id)
		p.position = base + side * (i - (ids.size() - 1) / 2.0) * 2.0 + Vector3(0, 1, 0)
		p.rotation.y = atan2(base.x, base.z)   # face the map centre
		if id == me:
			local_player = p
			p.hud = hud
			p.load_kit(Game.deploy())
			p.notify.connect(hud.show_message)
			p.hurt.connect(hud.flash_damage)
			p.finished.connect(_on_local_finished)
		players[id] = p
		add_child(p)
		if multiplayer.is_server():
			_pending[id] = true

	multiplayer.peer_disconnected.connect(_on_peer_disconnected)

	# Wait one physics frame so the map's colliders exist before placing things on them.
	await get_tree().physics_frame
	if multiplayer.is_server():
		_host_spawn_loot()
		_host_spawn_bots()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.show_message("Find loot. Reach an extract. Don't die.  [Tab] treatment", 4.0)
	ready_done = true


# ---------- map (same on every peer) ----------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = 0.008
	env.fog_light_color = Color(0.62, 0.66, 0.7)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)


func _build_map() -> void:
	var size := MAP_HALF * 2.0
	_box(Vector3(0, -0.5, 0), Vector3(size, 1, size), Color(0.33, 0.36, 0.25))
	var wall_col := Color(0.3, 0.3, 0.32)
	_box(Vector3(0, 2, -MAP_HALF), Vector3(size, 4, 1), wall_col)
	_box(Vector3(0, 2, MAP_HALF), Vector3(size, 4, 1), wall_col)
	_box(Vector3(-MAP_HALF, 2, 0), Vector3(1, 4, size), wall_col)
	_box(Vector3(MAP_HALF, 2, 0), Vector3(1, 4, size), wall_col)

	for gx in [-30.0, -10.0, 10.0, 30.0]:
		for gz in [-30.0, -10.0, 10.0, 30.0]:
			var c := Vector3(gx + rng.randf_range(-2, 2), 0, gz + rng.randf_range(-2, 2))
			if rng.randf() < 0.55:
				_building(c, rng.randf_range(7, 12), rng.randf_range(7, 12))
			else:
				for i in rng.randi_range(2, 5):
					var h := rng.randf_range(0.8, 2.4)
					var crate_size := Vector3(rng.randf_range(1, 3), h, rng.randf_range(1, 3))
					var p := c + Vector3(rng.randf_range(-6, 6), h / 2.0, rng.randf_range(-6, 6))
					_box(p, crate_size, Color(0.45, 0.35, 0.22))


func _box(pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	mesh_instance.mesh = mesh
	body.add_child(mesh_instance)
	add_child(body)
	return body


func _building(c: Vector3, w: float, d: float) -> void:
	var h := 3.5
	var t := 0.4
	var col := Color(0.55, 0.5, 0.45)
	var door := rng.randi_range(0, 3)
	_wall(Vector3(c.x, h / 2, c.z - d / 2), Vector3(w, h, t), door == 0, true, col)
	_wall(Vector3(c.x, h / 2, c.z + d / 2), Vector3(w, h, t), door == 1, true, col)
	_wall(Vector3(c.x - w / 2, h / 2, c.z), Vector3(t, h, d), door == 2, false, col)
	_wall(Vector3(c.x + w / 2, h / 2, c.z), Vector3(t, h, d), door == 3, false, col)
	_box(Vector3(c.x, h + 0.15, c.z), Vector3(w + t, 0.3, d + t), Color(0.35, 0.3, 0.28))
	buildings.append({"c": c, "w": w, "d": d})


func _wall(center: Vector3, size: Vector3, has_door: bool, along_x: bool, col: Color) -> void:
	if not has_door:
		_box(center, size, col)
		return
	var gap := 2.0
	if along_x:
		var seg := (size.x - gap) / 2.0
		var off := gap / 2.0 + seg / 2.0
		_box(center + Vector3(-off, 0, 0), Vector3(seg, size.y, size.z), col)
		_box(center + Vector3(off, 0, 0), Vector3(seg, size.y, size.z), col)
	else:
		var seg := (size.z - gap) / 2.0
		var off := gap / 2.0 + seg / 2.0
		_box(center + Vector3(0, 0, -off), Vector3(size.x, size.y, seg), col)
		_box(center + Vector3(0, 0, off), Vector3(size.x, size.y, seg), col)


func _spawn_extracts(spawn_corner: int) -> void:
	var options: Array[int] = []
	for i in corners.size():
		if i != spawn_corner:
			options.append(i)
	# Shuffle with the shared seed so every peer gets the same extracts.
	for i in range(options.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := options[i]
		options[i] = options[j]
		options[j] = tmp
	for i in options.slice(0, 2):
		var zone := ExtractZone.new()
		zone.zone_name = corner_names[i]
		zone.position = corners[i]
		add_child(zone)
		extracts.append(zone)


# ---------- host: spawning ----------

func _ground_at(x: float, z: float) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 3.2, z), Vector3(x, -2.0, z))
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else Vector3(x, 0, z)


func _random_spot() -> Vector3:
	if not buildings.is_empty() and srng.randf() < 0.65:
		var b: Dictionary = buildings[srng.randi_range(0, buildings.size() - 1)]
		var c: Vector3 = b["c"]
		var hw: float = b["w"] / 2.0 - 1.0
		var hd: float = b["d"] / 2.0 - 1.0
		return _ground_at(c.x + srng.randf_range(-hw, hw), c.z + srng.randf_range(-hd, hd))
	var lim := MAP_HALF - 4.0
	return _ground_at(srng.randf_range(-lim, lim), srng.randf_range(-lim, lim))


func _host_spawn_loot() -> void:
	var list: Array = []
	for i in LOOT_COUNT:
		list.append([_next_loot_name(), Items.roll(srng), _random_spot()])
	_spawn_loot.rpc(list)


func _next_loot_name() -> String:
	_loot_id += 1
	return "L%d" % _loot_id


func _host_spawn_bots() -> void:
	var list: Array = []
	var tries := 0
	while list.size() < BOT_COUNT and tries < 300:
		tries += 1
		var lim := MAP_HALF - 4.0
		var pos := _ground_at(srng.randf_range(-lim, lim), srng.randf_range(-lim, lim))
		var too_close := false
		for p in players.values():
			if pos.distance_to(p.global_position) < 45.0:
				too_close = true
		if too_close:
			continue
		_bot_id += 1
		list.append(["B%d" % _bot_id, pos + Vector3(0, 0.1, 0), Bot.BOT_WEAPONS[srng.randi_range(0, Bot.BOT_WEAPONS.size() - 1)]])
	_spawn_bots.rpc(list)


@rpc("authority", "call_local", "reliable")
func _spawn_loot(list: Array) -> void:
	for entry in list:
		var loot := Loot.new()
		loot.name = str(entry[0])
		loot.item_id = str(entry[1])
		loot.position = entry[2]
		add_child(loot)


@rpc("authority", "call_local", "reliable")
func _spawn_bots(list: Array) -> void:
	for entry in list:
		var bot := Bot.new()
		bot.name = str(entry[0])
		bot.position = entry[1]
		bot.weapon_id = str(entry[2])
		bot.raid = self
		add_child(bot)


func targetable_players() -> Array[Player]:
	var out: Array[Player] = []
	for p in players.values():
		if is_instance_valid(p) and not p.is_queued_for_deletion() and p.is_targetable():
			out.append(p)
	return out


# ---------- host: settling actions ----------

func _sender() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else multiplayer.get_unique_id()


@rpc("any_peer", "call_local", "reliable")
func request_pickup(loot_name: String) -> void:
	if not multiplayer.is_server():
		return
	var loot := get_node_or_null(loot_name) as Loot
	if loot == null or loot.is_queued_for_deletion():
		return
	var id := loot.item_id
	var who := _sender()
	_remove_loot.rpc(loot_name)
	var p: Player = players.get(who)
	if p and is_instance_valid(p):
		p.grant_item.rpc_id(who, id)


@rpc("authority", "call_local", "reliable")
func _remove_loot(loot_name: String) -> void:
	var loot := get_node_or_null(loot_name)
	if loot:
		loot.queue_free()


@rpc("any_peer", "call_local", "reliable")
func drop_items(pos: Vector3, ids: Array) -> void:
	if not multiplayer.is_server():
		return
	var list: Array = []
	for i in mini(ids.size(), 40):
		var offset := Vector3(srng.randf_range(-1.2, 1.2), 0.05, srng.randf_range(-1.2, 1.2))
		list.append([_next_loot_name(), str(ids[i]), _ground_at(pos.x + offset.x, pos.z + offset.z)])
	if not list.is_empty():
		_spawn_loot.rpc(list)


@rpc("any_peer", "call_local", "reliable")
func hit_bot(bot_name: String, part: String, amount: float) -> void:
	if not multiplayer.is_server():
		return
	var bot := get_node_or_null(bot_name) as Bot
	if bot and not bot.dead and part in Medical.PARTS:
		bot.take_damage(part, clampf(amount, 0.0, 150.0), _sender())


func on_bot_killed(bot: Bot, shooter: int) -> void:
	var pos := bot.global_position
	var drops: Array[String] = [Items.roll(srng)]
	if srng.randf() < 0.6:
		drops.append(str(Items.get_item(bot.weapon_id)["ammo"]))
	if srng.randf() < 0.2:
		drops.append(bot.weapon_id)
	_bot_died.rpc(str(bot.name), shooter)
	drop_items(pos, drops)


@rpc("authority", "call_local", "reliable")
func _bot_died(bot_name: String, shooter: int) -> void:
	var bot := get_node_or_null(bot_name)
	if bot:
		bot.queue_free()
	if shooter == multiplayer.get_unique_id() and local_player and not local_done:
		Game.kills += 1
		hud.show_message("Raider down", 1.5)


func bot_fired(bot: Bot, at: Vector3) -> void:
	_bot_fx.rpc(str(bot.name), at)


@rpc("authority", "call_remote", "unreliable")
func _bot_fx(bot_name: String, at: Vector3) -> void:
	var bot := get_node_or_null(bot_name) as Bot
	if bot:
		bot.muzzle_flash()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not ready_done:
		return
	_bot_sync -= delta
	if _bot_sync <= 0.0:
		_bot_sync = 0.05
		var data: Array = []
		for c in get_children():
			if c is Bot and not c.dead:
				data.append([str(c.name), c.global_position, c.rotation.y])
		if not data.is_empty():
			_bot_states.rpc(data)


@rpc("authority", "call_remote", "unreliable_ordered")
func _bot_states(data: Array) -> void:
	for entry in data:
		var bot := get_node_or_null(str(entry[0])) as Bot
		if bot:
			bot.net_update(entry[1], entry[2])


# ---------- raid flow ----------

func _process(delta: float) -> void:
	if not ready_done:
		return
	time_left -= delta
	if multiplayer.is_server() and time_left < -5.0 and not _ending:
		_finish_for_everyone()

	if local_player and not local_done and is_instance_valid(local_player):
		if time_left <= 0.0:
			local_player.time_out()
			return
		var zone: ExtractZone = null
		for z in extracts:
			if z.player_inside:
				zone = z
		if zone and local_player.is_conscious() and not local_player.done:
			extract_progress += delta
			if extract_progress >= EXTRACT_TIME:
				local_player.extract()
		else:
			extract_progress = 0.0
		hud.update_raid(self, local_player, zone)
	else:
		hud.update_spectator(self)


func _on_local_finished(result: String) -> void:
	if local_done:
		return
	local_done = true
	var lines: Array[String] = []
	if result == "EXTRACTED":
		lines = Game.bring_home(local_player.carried())
		local_player.vanish.rpc()
	else:
		Game.record_loss(result)
		if result == "MIA":
			local_player.vanish.rpc()
	_enter_spectator()
	hud.show_result(result, lines)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player_done.rpc_id(1, result)


func _enter_spectator() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(0, 70, 55)
	add_child(cam)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	cam.current = true


## The host was told this peer is out of the raid.
@rpc("any_peer", "call_local", "reliable")
func player_done(_result: String) -> void:
	if not multiplayer.is_server():
		return
	_pending.erase(_sender())
	_squad_left.rpc(_pending.size())
	if _pending.is_empty():
		_finish_for_everyone()


@rpc("authority", "call_local", "reliable")
func _squad_left(n: int) -> void:
	hud.squad_left = n


func _finish_for_everyone() -> void:
	if _ending:
		return
	_ending = true
	await get_tree().create_timer(4.0).timeout
	get_parent().rpc("back_to_hideout")


func _on_peer_disconnected(id: int) -> void:
	var p = players.get(id)
	if p and is_instance_valid(p):
		p.queue_free()
	players.erase(id)
	if multiplayer.is_server():
		_pending.erase(id)
		_squad_left.rpc(_pending.size())
		if _pending.is_empty():
			_finish_for_everyone()


## The session ended under us (host left). Anything carried is lost.
func abandon() -> void:
	if local_player and not local_done:
		local_done = true
		Game.record_loss("DISCONNECTED")
