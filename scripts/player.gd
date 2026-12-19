class_name Player
extends CharacterBody3D
## First-person player: movement, shooting, looting, healing.

signal died
signal changed
signal hurt
signal notify(text: String)

const WALK_SPEED := 4.5
const SPRINT_SPEED := 7.5
const JUMP_VELOCITY := 4.5
const MOUSE_SENS := 0.0025
const MAG_SIZE := 12
const RELOAD_TIME := 1.5
const FIRE_DELAY := 0.15
const DAMAGE := 25.0
const BACKPACK_SLOTS := 12
const REACH := 3.0

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var health := 100.0
var mag := MAG_SIZE
var reserve := 0
var bandages := 0
var backpack: Array[String] = []
var dead := false
var looking_at: Loot = null

var camera: Camera3D
var gun: MeshInstance3D
var _fire_cd := 0.0
var _reload_left := 0.0


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

	camera = Camera3D.new()
	camera.position.y = 1.6
	camera.fov = 80.0
	camera.current = true
	add_child(camera)

	gun = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 0.12, 0.45)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.13)
	box.material = mat
	gun.mesh = box
	gun.position = Vector3(0.25, -0.22, -0.45)
	camera.add_child(gun)


func is_reloading() -> bool:
	return _reload_left > 0.0


func backpack_value() -> int:
	var total := 0
	for id in backpack:
		total += int(Items.get_item(id)["value"])
	return total


func _unhandled_input(event: InputEvent) -> void:
	if dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENS)
		camera.rotate_x(-event.relative.y * MOUSE_SENS)
		camera.rotation.x = clampf(camera.rotation.x, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			shoot()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_R:
				start_reload()
			KEY_E:
				interact()
			KEY_H:
				heal()


func _physics_process(delta: float) -> void:
	if dead:
		return
	_fire_cd = maxf(_fire_cd - delta, 0.0)
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_finish_reload()

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = JUMP_VELOCITY

	var input := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	)
	var dir := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	var speed := SPRINT_SPEED if Input.is_physical_key_pressed(KEY_SHIFT) else WALK_SPEED
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	move_and_slide()

	# Recoil recovery.
	gun.position.z = lerpf(gun.position.z, -0.45, 10.0 * delta)

	var hit := _cast(REACH, true)
	looking_at = hit.collider if not hit.is_empty() and hit.collider is Loot else null


func _cast(length: float, include_areas: bool) -> Dictionary:
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * length
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	query.collide_with_areas = include_areas
	return get_world_3d().direct_space_state.intersect_ray(query)


func shoot() -> void:
	if _fire_cd > 0.0 or is_reloading():
		return
	if mag <= 0:
		start_reload()
		return
	mag -= 1
	_fire_cd = FIRE_DELAY
	gun.position.z = -0.33
	var hit := _cast(200.0, false)
	if not hit.is_empty():
		_spark(hit.position)
		if hit.collider.has_method("take_damage"):
			hit.collider.take_damage(DAMAGE)
	changed.emit()


func _spark(at: Vector3) -> void:
	var spark := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.06
	sphere.height = 0.12
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.4)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.7, 0.2)
	mat.emission_energy_multiplier = 3.0
	sphere.material = mat
	spark.mesh = sphere
	get_parent().add_child(spark)
	spark.global_position = at
	get_tree().create_timer(0.08).timeout.connect(spark.queue_free)


func start_reload() -> void:
	if is_reloading() or mag == MAG_SIZE:
		return
	if reserve <= 0:
		notify.emit("Out of ammo")
		return
	_reload_left = RELOAD_TIME
	changed.emit()


func _finish_reload() -> void:
	var take := mini(MAG_SIZE - mag, reserve)
	mag += take
	reserve -= take
	_reload_left = 0.0
	changed.emit()


func interact() -> void:
	if looking_at and is_instance_valid(looking_at):
		pick_up(looking_at)


func pick_up(loot: Loot) -> void:
	var info := Items.get_item(loot.item_id)
	if info.has("ammo"):
		reserve += int(info["ammo"])
	elif info.has("heal"):
		bandages += 1
	else:
		if backpack.size() >= BACKPACK_SLOTS:
			notify.emit("Backpack full")
			return
		backpack.append(loot.item_id)
	notify.emit("Picked up " + str(info["name"]))
	loot.queue_free()
	looking_at = null
	changed.emit()


func heal() -> void:
	if bandages <= 0:
		notify.emit("No bandages")
		return
	if health >= 100.0:
		return
	bandages -= 1
	health = minf(health + 35.0, 100.0)
	changed.emit()


func take_damage(amount: float) -> void:
	if dead:
		return
	health -= amount
	hurt.emit()
	changed.emit()
	if health <= 0.0:
		health = 0.0
		dead = true
		died.emit()
