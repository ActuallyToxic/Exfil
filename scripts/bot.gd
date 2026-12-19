class_name Bot
extends CharacterBody3D
## Hostile raider: wanders, spots the player by line of sight, chases and shoots.

signal killed(bot: Bot)

const SIGHT_RANGE := 40.0
const ENGAGE_RANGE := 14.0
const WANDER_SPEED := 2.0
const CHASE_SPEED := 3.5

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var health := 60.0
var target: Player
var dead := false

var _home := Vector3.ZERO
var _wander_to := Vector3.ZERO
var _shoot_cd := 12.0  # grace period at raid start so nobody gets shot at spawn
var _alert := 0.0
var _rng := RandomNumberGenerator.new()
var _body_mat: StandardMaterial3D


func _ready() -> void:
	_rng.randomize()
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

	# Visor so you can tell which way it faces.
	var visor := MeshInstance3D.new()
	var vmesh := BoxMesh.new()
	vmesh.size = Vector3(0.4, 0.12, 0.1)
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = Color(0.1, 0.1, 0.1)
	vmesh.material = vmat
	visor.mesh = vmesh
	visor.position = Vector3(0.0, 1.55, -0.32)
	add_child(visor)

	_home = global_position
	_pick_wander()


func _pick_wander() -> void:
	_wander_to = _home + Vector3(_rng.randf_range(-12.0, 12.0), 0.0, _rng.randf_range(-12.0, 12.0))


func _physics_process(delta: float) -> void:
	if dead:
		return
	if not is_on_floor():
		velocity.y -= gravity * delta
	_shoot_cd -= delta

	var sees := target != null and not target.dead and _can_see(target)
	if sees:
		_alert = 4.0
	else:
		_alert = maxf(_alert - delta, 0.0)

	var goal := _wander_to
	var speed := WANDER_SPEED
	if _alert > 0.0 and target and not target.dead:
		var flat := target.global_position - global_position
		flat.y = 0.0
		if flat.length() > 0.1:
			look_at(global_position + flat, Vector3.UP)
		if flat.length() > ENGAGE_RANGE or not sees:
			goal = target.global_position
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
	_shoot_cd = _rng.randf_range(0.7, 1.3)
	_muzzle_flash()
	var dist := global_position.distance_to(target.global_position)
	var chance := clampf(0.75 - dist / 60.0, 0.15, 0.75)
	if _rng.randf() < chance:
		target.take_damage(_rng.randf_range(8.0, 14.0))


func _muzzle_flash() -> void:
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.75, 0.3)
	flash.light_energy = 4.0
	flash.omni_range = 4.0
	flash.position = Vector3(0.25, 1.4, -0.6)
	add_child(flash)
	get_tree().create_timer(0.06).timeout.connect(flash.queue_free)


func take_damage(amount: float) -> void:
	if dead:
		return
	health -= amount
	_alert = 6.0
	_body_mat.albedo_color = Color(1.0, 0.6, 0.6)
	get_tree().create_timer(0.08).timeout.connect(_reset_color)
	if health <= 0.0:
		dead = true
		killed.emit(self)
		queue_free()


func _reset_color() -> void:
	if is_instance_valid(self) and _body_mat:
		_body_mat.albedo_color = Color(0.55, 0.15, 0.12)
