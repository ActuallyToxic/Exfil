class_name Raid
extends Node3D
## One raid: builds a random map, spawns loot, raiders and extracts, and decides how it ends.

signal finished(result: String)

const MAP_HALF := 50.0
const RAID_TIME := 600.0
const EXTRACT_TIME := 5.0
const LOOT_COUNT := 40
const BOT_COUNT := 7

var corners: Array[Vector3] = [
	Vector3(-42, 0, -42), Vector3(42, 0, -42), Vector3(-42, 0, 42), Vector3(42, 0, 42)]
var corner_names: Array[String] = [
	"North-West Tunnel", "North-East Road", "South-West Bridge", "South-East Gate"]

var rng := RandomNumberGenerator.new()
var player: Player
var hud: Hud
var extracts: Array[ExtractZone] = []
var buildings: Array[Dictionary] = []
var time_left := RAID_TIME
var extract_progress := 0.0
var ended := false
var _ready_done := false


func _ready() -> void:
	rng.randomize()
	_build_environment()
	_build_map()

	hud = Hud.new()
	add_child(hud)

	var spawn := rng.randi_range(0, 3)
	player = Player.new()
	var spawn_pos := corners[spawn]
	player.position = spawn_pos + Vector3(0, 1, 0)
	player.rotation.y = atan2(spawn_pos.x, spawn_pos.z)  # face the map centre
	player.reserve = Game.kit_ammo
	player.bandages = Game.kit_bandages
	player.died.connect(_on_player_died)
	player.hurt.connect(hud.flash_damage)
	player.notify.connect(hud.show_message)
	add_child(player)

	# The kit is now in the raid: lose it if you don't make it out.
	Game.kit_ammo = 0
	Game.kit_bandages = 0
	Game.raids += 1
	Game.save_game()

	_spawn_extracts(spawn)

	# Wait one physics frame so the map's colliders exist before placing things on them.
	await get_tree().physics_frame
	_spawn_loot()
	_spawn_bots()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.show_message("Find loot. Reach an extract. Don't die.", 4.0)
	_ready_done = true


# ---------- map ----------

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

	# 4x4 grid of lots: some get a building, the rest get cover.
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


## Finds the floor under (x, z), starting just below building roofs.
func _ground_at(x: float, z: float) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 3.2, z), Vector3(x, -2.0, z))
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else Vector3(x, 0, z)


func _random_inside_building() -> Vector3:
	var b: Dictionary = buildings[rng.randi_range(0, buildings.size() - 1)]
	var c: Vector3 = b["c"]
	var hw: float = b["w"] / 2.0 - 1.0
	var hd: float = b["d"] / 2.0 - 1.0
	return _ground_at(c.x + rng.randf_range(-hw, hw), c.z + rng.randf_range(-hd, hd))


func _random_open_spot() -> Vector3:
	var lim := MAP_HALF - 4.0
	return _ground_at(rng.randf_range(-lim, lim), rng.randf_range(-lim, lim))


# ---------- spawning ----------

func _spawn_loot() -> void:
	for i in LOOT_COUNT:
		var pos := _random_inside_building() if not buildings.is_empty() and rng.randf() < 0.65 else _random_open_spot()
		_drop_loot(Items.roll(rng), pos)


func _drop_loot(id: String, pos: Vector3) -> void:
	var loot := Loot.new()
	loot.item_id = id
	loot.position = pos
	add_child(loot)


func _spawn_bots() -> void:
	var placed := 0
	var tries := 0
	while placed < BOT_COUNT and tries < 200:
		tries += 1
		var pos := _random_open_spot()
		if pos.distance_to(player.global_position) < 30.0:
			continue
		var bot := Bot.new()
		bot.position = pos + Vector3(0, 0.1, 0)
		bot.target = player
		bot.killed.connect(_on_bot_killed)
		add_child(bot)
		placed += 1


func _spawn_extracts(spawn_corner: int) -> void:
	var options: Array[int] = []
	for i in corners.size():
		if i != spawn_corner:
			options.append(i)
	options.shuffle()
	for i in options.slice(0, 2):
		var zone := ExtractZone.new()
		zone.zone_name = corner_names[i]
		zone.position = corners[i]
		add_child(zone)
		extracts.append(zone)


func _on_bot_killed(bot: Bot) -> void:
	var base := bot.global_position
	_drop_loot(Items.roll(rng), base + Vector3(0.5, 0.05, 0))
	if rng.randf() < 0.6:
		_drop_loot("ammo_box", base + Vector3(-0.5, 0.05, 0.3))
	hud.show_message("Raider down", 1.5)


# ---------- raid flow ----------

func _process(delta: float) -> void:
	if ended or not _ready_done:
		return
	time_left -= delta
	if time_left <= 0.0:
		_end("MIA")
		return

	var zone: ExtractZone = null
	for z in extracts:
		if z.player_inside:
			zone = z
	if zone and not player.dead:
		extract_progress += delta
		hud.prompt.text = "Extracting at %s...  %.1fs" % [zone.zone_name, EXTRACT_TIME - extract_progress]
		if extract_progress >= EXTRACT_TIME:
			_end("EXTRACTED")
			return
	else:
		extract_progress = 0.0

	hud.update_timer(time_left)
	if not zone:
		hud.update_player(player)
	else:
		var p_text := hud.prompt.text
		hud.update_player(player)
		hud.prompt.text = p_text
	hud.extracts_label.text = _extract_text()


func _extract_text() -> String:
	var lines: Array[String] = ["EXTRACTS"]
	for z in extracts:
		var rel := player.to_local(z.global_position)
		var angle := rad_to_deg(atan2(rel.x, -rel.z))
		var dir := "ahead"
		if absf(angle) > 135.0:
			dir = "behind"
		elif angle > 20.0:
			dir = "%d° right" % int(angle)
		elif angle < -20.0:
			dir = "%d° left" % int(-angle)
		var dist := player.global_position.distance_to(z.global_position)
		lines.append("%s   %dm   %s" % [z.zone_name, int(dist), dir])
	return "\n".join(lines)


func _on_player_died() -> void:
	hud.show_message("YOU DIED", 3.0)
	await get_tree().create_timer(2.5).timeout
	_end("KIA")


func _end(result: String) -> void:
	if ended:
		return
	ended = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var kept: Array = []
	if result == "EXTRACTED":
		kept = Array(player.backpack)
		Game.kit_ammo += player.reserve + player.mag
		Game.kit_bandages += player.bandages
	Game.record_raid(result, kept)
	finished.emit(result)
