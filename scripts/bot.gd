class_name Bot
extends CharacterBody3D
## Hostile raider. The host runs its AI; other players see a puppet that follows
## the host's updates. Wanders, spots players by line of sight, chases and shoots.

const SIGHT_RANGE := 40.0
const ENGAGE_RANGE := 14.0
const WANDER_SPEED := 2.0
const CHASE_SPEED := 3.5
const BOT_WEAPONS: Array[String] = ["smg", "smg", "rifle", "shotgun", "pistol"]
const PART_MULT := {"head": 2.5, "torso": 1.0}

var raid: Raid
var weapon_id := "smg"
var health := 100.0
var dead := false

var _server := true
var _target: Player
var _retarget := 0.0
var _home := Vector3.ZERO
var _wander_to := Vector3.ZERO
var _shoot_cd := 12.0   # grace period at raid start so nobody gets shot at spawn
var _alert := 0.0
var _net_pos := Vector3.ZERO
var _net_rot := 0.0
var _rng := RandomNumberGenerator.new()
var _body_mat: StandardMaterial3D
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	_rng.randomize()
	_server = multiplayer.is_server()
	_net_pos = position
	_net_rot = rotation.y

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.55, 0.15, 0.12)
	var body := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	mesh.height = 1.8
	mesh.material = _body_mat
	body.mesh = mesh
	body.position.y = 0.9
	add_child(body)

	var visor := MeshInstance3D.new()
	var vmesh := BoxMesh.new()
	vmesh.size = Vector3(0.4, 0.12, 0.1)
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = Color(0.1, 0.1, 0.1)
	vmesh.material = vmat
	visor.mesh = vmesh
	visor.position = Vector3(0.0, 1.55, -0.32)
	add_child(visor)

	var gun := MeshInstance3D.new()
	var gmesh := BoxMesh.new()
	gmesh.size = Vector3(0.08, 0.1, float(Items.get_item(weapon_id)["length"]))
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.12, 0.12, 0.13)
	gmesh.material = gmat
	gun.mesh = gmesh
	gun.position = Vector3(0.28, 1.3, -0.45)
	add_child(gun)

	_home = global_position
	_pick_wander()


func net_update(pos: Vector3, rot_y: float) -> void:
	_net_pos = pos
	_net_rot = rot_y


func _pick_wander() -> void:
	_wander_to = _home + Vector3(_rng.randf_range(-12.0, 12.0), 0.0, _rng.randf_range(-12.0, 12.0))


func _physics_process(delta: float) -> void:
	if dead:
		return
	if not _server:
		position = position.lerp(_net_pos, minf(1.0, delta * 12.0))
		rotation.y = lerp_angle(rotation.y, _net_rot, minf(1.0, delta * 12.0))
		return

	if not is_on_floor():
		velocity.y -= gravity * delta
	_shoot_cd -= delta
	_retarget -= delta
	if _retarget <= 0.0:
		_retarget = 0.4
		_target = _pick_target()

	var sees := _target != null and is_instance_valid(_target) and _target.is_targetable() and _can_see(_target)
	if sees:
		_alert = 4.0
	else:
		_alert = maxf(_alert - delta, 0.0)

	var goal := _wander_to
	var speed := WANDER_SPEED
	if _alert > 0.0 and is_instance_valid(_target) and _target.is_targetable():
		var flat := _target.global_position - global_position
		flat.y = 0.0
		if flat.length() > 0.1:
			look_at(global_position + flat, Vector3.UP)
		if flat.length() > ENGAGE_RANGE or not sees:
			goal = _target.global_position
			speed = CHASE_SPEED
		else:
			goal = global_position
		if sees and _shoot_cd <= 0.0:
			_shoot()
	elif global_position.distance_to(_wander_to) < 1.0 or is_on_wall():
		_pick_wander()

	var move := goal - global_position
	move.y = 0.0
	if move.length() > 0.5:
		move = move.normalized()
		velocity.x = move.x * speed
		velocity.z = move.z * speed
		if _alert <= 0.0:
			look_at(global_position + move, Vector3.UP)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	move_and_slide()


func _pick_target() -> Player:
	var best: Player = null
	var best_d := INF
	for p in raid.targetable_players():
		var d := global_position.distance_to(p.global_position)
		if d < best_d and d <= SIGHT_RANGE and (_alert > 0.0 or _can_see(p)):
			best = p
			best_d = d
	return best


func _can_see(p: Player) -> bool:
	var eye := global_position + Vector3(0.0, 1.6, 0.0)
	var aim := p.global_position + Vector3(0.0, 1.3, 0.0)
	if eye.distance_to(aim) > SIGHT_RANGE:
		return false
	if _alert <= 0.0:
		var forward := -global_transform.basis.z
		if forward.dot((aim - eye).normalized()) < 0.3:
			return false
	var query := PhysicsRayQueryParameters3D.create(eye, aim)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider == p


func _shoot() -> void:
	var info := Items.get_item(weapon_id)
	_shoot_cd = maxf(float(info["delay"]) * 4.0, 0.35) * _rng.randf_range(0.8, 1.4)
	var dist := global_position.distance_to(_target.global_position)
	var chance := clampf(0.7 - dist / 60.0, 0.12, 0.7)
	var pellets := mini(int(info["pellets"]), 4)
	var hits := 0
	for i in pellets:
		if _rng.randf() < chance:
			hits += 1
			var r := _rng.randf()
			var part := "torso"
			if r < 0.1:
				part = "head"
			elif r >= 0.55:
				part = ["l_arm", "r_arm", "l_leg", "r_leg"][_rng.randi_range(0, 3)]
			_target.receive_hit.rpc_id(_target.peer_id, part, float(info["damage"]) * 0.5)
	var aim := _target.global_position + Vector3(0, 1.2, 0)
	if hits == 0:
		aim += Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-0.5, 1.0), _rng.randf_range(-1.5, 1.5))
	muzzle_flash()
	raid.bot_fired(self, aim)


func muzzle_flash() -> void:
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.75, 0.3)
	flash.light_energy = 4.0
	flash.omni_range = 4.0
	flash.position = Vector3(0.25, 1.4, -0.7)
	add_child(flash)
	get_tree().create_timer(0.06).timeout.connect(flash.queue_free)


## Host only.
func take_damage(part: String, amount: float, shooter: int) -> void:
	if dead:
		return
	health -= amount * float(PART_MULT.get(part, 0.7))
	_alert = 6.0
	_body_mat.albedo_color = Color(1.0, 0.6, 0.6)
	get_tree().create_timer(0.08).timeout.connect(_reset_color)
	if health <= 0.0:
		dead = true
		raid.on_bot_killed(self, shooter)


func _reset_color() -> void:
	if _body_mat:
		_body_mat.albedo_color = Color(0.55, 0.15, 0.12)
