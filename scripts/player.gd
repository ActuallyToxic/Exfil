class_name Player
extends CharacterBody3D
## A squad member. The owning peer runs movement, guns and the medical simulation;
## everyone else sees a puppet that follows network updates.

signal finished(result: String)
signal notify(text: String)
signal hurt

const WALK_SPEED := 4.5
const SPRINT_SPEED := 7.0
const JUMP_VELOCITY := 4.5
const MOUSE_SENS := 0.0025
const BACKPACK_SLOTS := 12
const REACH := 3.0
const SLOTS: Array[String] = ["primary", "secondary"]

var peer_id := 1
var display_name := "Raider"
var is_local := false
var hud: Hud
var raid: Raid

var med: Medical          # only on the owning peer
var view := {}            # medical summary: own copy on the owner, synced copy elsewhere

var weapons := {"primary": "", "secondary": ""}
var current_slot := "primary"
var mags := {}            # weapon id -> rounds loaded
var reserve := {}         # ammo id -> rounds
var med_items := {}       # med id -> count
var backpack: Array[String] = []
var looking_at: Node = null
var done := false

var action := ""
var action_part := ""
var action_target: Player = null
var action_left := 0.0
var action_total := 0.0
var _action_removing := false

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var camera: Camera3D
var _gun: MeshInstance3D
var _gun_mat: StandardMaterial3D
var _fire_cd := 0.0
var _reload_left := 0.0
var _trigger_held := false
var _net_pos := Vector3.ZERO
var _net_rot := 0.0
var _net_weapon := ""
var _sync_t := 0.0
var _med_t := 0.0
var _body: Node3D
var _body_mat: StandardMaterial3D
var _label: Label3D
var _puppet_gun: MeshInstance3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	is_local = peer_id == multiplayer.get_unique_id()
	raid = get_parent() as Raid
	_net_pos = position
	_net_rot = rotation.y

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

	if is_local:
		med = Medical.new()
		med.knocked_out.connect(_on_knocked_out)
		med.woke_up.connect(_on_woke)
		med.died.connect(_on_died)
		view = med.to_view()
		camera = Camera3D.new()
		camera.position.y = 1.6
		camera.fov = 80.0
		camera.current = true
		add_child(camera)
		_gun = MeshInstance3D.new()
		var gun_mesh := BoxMesh.new()
		_gun_mat = StandardMaterial3D.new()
		gun_mesh.material = _gun_mat
		_gun.mesh = gun_mesh
		camera.add_child(_gun)
		_update_gun_model()
	else:
		_build_puppet()


func _build_puppet() -> void:
	_body = Node3D.new()
	add_child(_body)
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.2, 0.45, 0.65)
	var mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	capsule.material = _body_mat
	mesh.mesh = capsule
	mesh.position.y = 0.9
	_body.add_child(mesh)
	var visor := MeshInstance3D.new()
	var vmesh := BoxMesh.new()
	vmesh.size = Vector3(0.4, 0.12, 0.1)
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = Color(0.1, 0.1, 0.1)
	vmesh.material = vmat
	visor.mesh = vmesh
	visor.position = Vector3(0, 1.55, -0.32)
	_body.add_child(visor)
	_puppet_gun = MeshInstance3D.new()
	var pg_mesh := BoxMesh.new()
	pg_mesh.size = Vector3(0.08, 0.1, 0.6)
	var pg_mat := StandardMaterial3D.new()
	pg_mat.albedo_color = Color(0.12, 0.12, 0.13)
	pg_mesh.material = pg_mat
	_puppet_gun.mesh = pg_mesh
	_puppet_gun.position = Vector3(0.28, 1.3, -0.45)
	_body.add_child(_puppet_gun)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 40
	_label.pixel_size = 0.005
	_label.outline_size = 8
	_label.position.y = 2.15
	_label.text = display_name
	add_child(_label)


# ---------- kit ----------

func load_kit(kit: Dictionary) -> void:
	weapons = {"primary": str(kit["weapons"]["primary"]), "secondary": str(kit["weapons"]["secondary"])}
	reserve = (kit["ammo"] as Dictionary).duplicate()
	med_items = (kit["meds"] as Dictionary).duplicate()
	for slot in SLOTS:
		var w: String = weapons[slot]
		if w != "":
			var info := Items.get_item(w)
			var ammo := str(info["ammo"])
			var loaded := mini(int(info["mag"]), int(reserve.get(ammo, 0)))
			mags[w] = loaded
			reserve[ammo] = int(reserve.get(ammo, 0)) - loaded
	current_slot = "primary" if weapons["primary"] != "" else "secondary"
	if is_inside_tree() and is_local:
		_update_gun_model()


## Everything this player is carrying, for the stash or for dropping on death.
func carried() -> Dictionary:
	var ammo := reserve.duplicate()
	var guns: Array = []
	for slot in SLOTS:
		var w: String = weapons[slot]
		if w != "":
			guns.append(w)
			var a := str(Items.get_item(w)["ammo"])
			ammo[a] = int(ammo.get(a, 0)) + int(mags.get(w, 0))
	return {"weapons": guns, "ammo": ammo, "meds": med_items.duplicate(), "backpack": backpack.duplicate()}


func current_weapon() -> String:
	return str(weapons.get(current_slot, ""))


func backpack_value() -> int:
	var total := 0
	for id in backpack:
		total += Items.sell_value(id)
	return total


func is_reloading() -> bool:
	return _reload_left > 0.0


func is_targetable() -> bool:
	return not done and bool(view.get("conscious", true)) and not bool(view.get("dead", false))


func is_conscious() -> bool:
	return med != null and med.conscious and not med.dead


# ---------- input ----------

func _unhandled_input(event: InputEvent) -> void:
	if not is_local or done or med == null:
		return
	var menu_open := hud != null and hud.med_menu.visible
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_TAB:
				if menu_open:
					hud.med_menu.close()
				elif is_conscious():
					_open_med_menu()
				return
			KEY_G:
				if not med.conscious and not med.dead:
					med.give_up()
				return
			KEY_ESCAPE:
				if menu_open:
					hud.med_menu.close()
				else:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				return
	if not is_conscious() or menu_open:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENS)
		camera.rotate_x(-event.relative.y * MOUSE_SENS)
		camera.rotation.x = clampf(camera.rotation.x, -1.5, 1.5)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				return
			_trigger_held = event.pressed
			if event.pressed:
				_try_fire()
		elif event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			switch_to("secondary" if current_slot == "primary" else "primary")
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1:
				switch_to("primary")
			KEY_2:
				switch_to("secondary")
			KEY_R:
				start_reload()
			KEY_E:
				interact()


# ---------- per frame ----------

func _physics_process(delta: float) -> void:
	if not is_local:
		position = position.lerp(_net_pos, minf(1.0, delta * 15.0))
		rotation.y = lerp_angle(rotation.y, _net_rot, minf(1.0, delta * 15.0))
		return
	if done:
		return
	med.tick(delta)
	if med.dead:
		return
	var conscious := med.conscious

	_fire_cd = maxf(_fire_cd - delta, 0.0)
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_finish_reload()
	_update_action(delta)

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif conscious and Input.is_physical_key_pressed(KEY_SPACE) and med.can_jump() and action == "":
		velocity.y = JUMP_VELOCITY

	var input := Vector2.ZERO
	if conscious:
		input = Vector2(
			float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if input != Vector2.ZERO and action != "" and action_target == self:
		_cancel_action("Treatment cancelled: you moved")
	var dir := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	var sprint := Input.is_physical_key_pressed(KEY_SHIFT) and med.can_sprint() and action == ""
	var speed := (SPRINT_SPEED if sprint else WALK_SPEED) * med.speed_multiplier()
	if action != "":
		speed *= 0.4
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	move_and_slide()

	camera.position.y = lerpf(camera.position.y, 1.6 if conscious else 0.35, 6.0 * delta)
	_gun.visible = conscious and current_weapon() != "" and action == ""
	var sway := med.aim_sway()
	var t := Time.get_ticks_msec() / 1000.0
	_gun.position.x = lerpf(_gun.position.x, 0.25 + sin(t * 1.7) * sway * 0.03, 10.0 * delta)
	_gun.position.y = lerpf(_gun.position.y, -0.22 + sin(t * 2.3) * sway * 0.02 - (0.15 if is_reloading() else 0.0), 10.0 * delta)
	_gun.position.z = lerpf(_gun.position.z, -0.45, 10.0 * delta)

	if conscious and _trigger_held and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var w := current_weapon()
		if w != "" and bool(Items.get_item(w)["auto"]):
			_try_fire()

	looking_at = null
	if conscious:
		var hit := _cast(REACH, true)
		if not hit.is_empty() and (hit.collider is Loot or (hit.collider is Player and hit.collider != self)):
			looking_at = hit.collider

	_sync_t -= delta
	if _sync_t <= 0.0:
		_sync_t = 0.033
		_net_state.rpc(global_position, rotation.y, current_weapon() if conscious else "")
	_med_t -= delta
	if _med_t <= 0.0:
		_med_t = 0.25
		view = med.to_view()
		_med_sync.rpc(view)


func _cast(length: float, include_areas: bool, dir := Vector3.ZERO) -> Dictionary:
	var from := camera.global_position
	if dir == Vector3.ZERO:
		dir = -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * length)
	query.exclude = [get_rid()]
	query.collide_with_areas = include_areas
	return get_world_3d().direct_space_state.intersect_ray(query)


# ---------- guns ----------

func _update_gun_model() -> void:
	var w := current_weapon()
	if w == "" or _gun == null:
		return
	var info := Items.get_item(w)
	var length := float(info["length"])
	(_gun.mesh as BoxMesh).size = Vector3(0.08, 0.12, length)
	_gun_mat.albedo_color = Color.html(str(info["color"]))
	_gun.position = Vector3(0.25, -0.22, -0.45)


func switch_to(slot: String) -> void:
	if weapons[slot] == "" or slot == current_slot or is_reloading():
		return
	current_slot = slot
	_fire_cd = 0.35
	_update_gun_model()


func _try_fire() -> void:
	var w := current_weapon()
	if w == "" or _fire_cd > 0.0 or is_reloading() or action != "":
		return
	if int(mags.get(w, 0)) <= 0:
		start_reload()
		return
	var info := Items.get_item(w)
	mags[w] = int(mags[w]) - 1
	_fire_cd = float(info["delay"])
	_gun.position.z += 0.12
	camera.rotation.x = clampf(camera.rotation.x + float(info["damage"]) * 0.0006, -1.5, 1.5)

	var spread := float(info["spread"]) + med.aim_sway() * 0.04
	if not is_on_floor():
		spread += 0.03
	if Vector2(velocity.x, velocity.z).length() > WALK_SPEED + 0.5:
		spread += 0.02
	var forward := -camera.global_transform.basis.z
	var first_end := camera.global_position + forward * float(info["range"])
	for i in int(info["pellets"]):
		var dir := (forward + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * spread).normalized()
		var hit := _cast(float(info["range"]), false, dir)
		if hit.is_empty():
			continue
		if i == 0:
			first_end = hit.position
		_spark(hit.position)
		var c = hit.collider
		var dmg := float(info["damage"])
		if c is Player and c != self:
			c.receive_hit.rpc_id(c.peer_id, Medical.part_from_local(c.to_local(hit.position)), dmg)
		elif c is Bot:
			raid.hit_bot.rpc_id(1, str(c.name), Medical.part_from_local(c.to_local(hit.position)), dmg)
	_shot_fx.rpc(first_end)
	if int(mags[w]) <= 0 and int(reserve.get(str(info["ammo"]), 0)) > 0:
		start_reload()


func start_reload() -> void:
	var w := current_weapon()
	if w == "" or is_reloading() or action != "":
		return
	var info := Items.get_item(w)
	var ammo := str(info["ammo"])
	if int(mags.get(w, 0)) >= int(info["mag"]):
		return
	if int(reserve.get(ammo, 0)) <= 0:
		notify.emit("Out of %s ammo" % Items.item_name(ammo))
		return
	_reload_left = float(info["reload"])


func _finish_reload() -> void:
	_reload_left = 0.0
	var w := current_weapon()
	if w == "":
		return
	var info := Items.get_item(w)
	var ammo := str(info["ammo"])
	var take := mini(int(info["mag"]) - int(mags.get(w, 0)), int(reserve.get(ammo, 0)))
	mags[w] = int(mags.get(w, 0)) + take
	reserve[ammo] = int(reserve.get(ammo, 0)) - take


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


# ---------- looting ----------

func interact() -> void:
	var loot := looking_at as Loot
	if loot and is_instance_valid(loot):
		var id: String = loot.item_id
		var t := Items.type_of(id)
		var goes_in_backpack := t == "loot" or (t == "weapon" and _slot_for(id) == "")
		if goes_in_backpack and backpack.size() >= BACKPACK_SLOTS:
			notify.emit("Backpack full")
			return
		raid.request_pickup.rpc_id(1, str(loot.name))


## The empty weapon slot a picked-up gun would go into, or "".
func _slot_for(id: String) -> String:
	var slot := str(Items.get_item(id)["slot"])
	return slot if weapons.get(slot, "") == "" else ""


@rpc("any_peer", "call_local", "reliable")
func grant_item(id: String) -> void:
	if not is_local or multiplayer.get_remote_sender_id() not in [0, 1]:
		return
	var info := Items.get_item(id)
	match str(info["type"]):
		"ammo":
			reserve[id] = int(reserve.get(id, 0)) + int(info["pickup"])
		"med":
			med_items[id] = int(med_items.get(id, 0)) + 1
		"weapon":
			var slot := _slot_for(id)
			if slot != "":
				weapons[slot] = id
				mags[id] = 0
				if current_weapon() == "":
					current_slot = slot
				_update_gun_model()
			else:
				backpack.append(id)
		_:
			backpack.append(id)
	notify.emit("Picked up " + Items.item_name(id))


# ---------- treatment ----------

func _open_med_menu() -> void:
	var target: Player = self
	var other := looking_at as Player
	if other and is_instance_valid(other):
		target = other
	hud.med_menu.open(self, target)


func start_action(item: String, part: String, target: Player) -> void:
	if action != "" or not is_conscious() or not is_instance_valid(target):
		return
	var on_self := target == self
	var tview: Dictionary = med.to_view() if on_self else target.view
	var removing := item == "tourniquet" and not tview.is_empty() and bool(tview["parts"][part]["tq"])
	if not removing and int(med_items.get(item, 0)) <= 0:
		notify.emit("You have no " + Items.item_name(item))
		return
	var why := Medical.check(tview, item, part)
	if why != "":
		notify.emit(why)
		return
	if not on_self and global_position.distance_to(target.global_position) > REACH + 0.5:
		notify.emit("Get closer to treat them")
		return
	action = item
	action_part = part
	action_target = target
	_action_removing = removing
	action_total = float(Items.get_item(item)["time"]) * (0.6 if removing else 1.0)
	action_left = action_total


func _update_action(delta: float) -> void:
	if action == "":
		return
	if not is_instance_valid(action_target):
		_cancel_action("Treatment stopped")
		return
	if action_target != self and global_position.distance_to(action_target.global_position) > REACH + 1.0:
		_cancel_action("Treatment stopped: too far away")
		return
	action_left -= delta
	if action_left > 0.0:
		return
	var item := action
	var part := action_part
	var target := action_target
	action = ""
	if _action_removing:
		med_items[item] = int(med_items.get(item, 0)) + 1
	else:
		med_items[item] = maxi(int(med_items.get(item, 0)) - 1, 0)
	if target == self:
		notify.emit(med.apply_treatment(item, part))
	else:
		target.receive_treatment.rpc_id(target.peer_id, item, part, display_name)
		notify.emit("Used %s on %s" % [Items.item_name(item), target.display_name])


func _cancel_action(why: String) -> void:
	if action == "":
		return
	action = ""
	notify.emit(why)


func action_text() -> String:
	if action == "":
		return ""
	var who := "yourself" if action_target == self else (action_target.display_name if is_instance_valid(action_target) else "?")
	var verb := "Removing tourniquet" if _action_removing else Items.item_name(action)
	return "%s on %s (%s)  %.1fs" % [verb, who, str(Medical.PART_NAMES[action_part]).to_lower(), maxf(action_left, 0.0)]


# ---------- network ----------

@rpc("authority", "call_remote", "unreliable_ordered")
func _net_state(pos: Vector3, rot_y: float, weapon: String) -> void:
	_net_pos = pos
	_net_rot = rot_y
	if weapon != _net_weapon and _puppet_gun:
		_net_weapon = weapon
		_puppet_gun.visible = weapon != ""
		if weapon != "":
			var info := Items.get_item(weapon)
			(_puppet_gun.mesh as BoxMesh).size = Vector3(0.08, 0.1, float(info["length"]))


@rpc("authority", "call_remote", "reliable")
func _med_sync(v: Dictionary) -> void:
	view = v
	if _body == null:
		return
	var down := not bool(v.get("conscious", true))
	_body.rotation.x = -PI / 2.0 if down else 0.0
	_body.position.y = 0.3 if down else 0.0
	if bool(v.get("dead", false)):
		_body_mat.albedo_color = Color(0.3, 0.2, 0.2)
		_label.text = display_name + " (dead)"
	else:
		_body_mat.albedo_color = Color(0.2, 0.45, 0.65)
		_label.text = display_name + ("  [DOWN]" if down else "")


@rpc("authority", "call_remote", "unreliable")
func _shot_fx(to: Vector3) -> void:
	_spark(to)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.75, 0.3)
	flash.light_energy = 3.0
	flash.omni_range = 4.0
	flash.position = Vector3(0.3, 1.4, -0.7)
	add_child(flash)
	get_tree().create_timer(0.05).timeout.connect(flash.queue_free)


@rpc("any_peer", "call_local", "reliable")
func receive_hit(part: String, amount: float) -> void:
	if not is_local or med == null or med.dead or done:
		return
	if not (part in Medical.PARTS):
		return
	med.hit(part, clampf(amount, 0.0, 150.0))
	hurt.emit()
	if action != "":
		_cancel_action("Interrupted: you were hit")


@rpc("any_peer", "call_local", "reliable")
func receive_treatment(item: String, part: String, from_name: String) -> void:
	if not is_local or med == null or done or not Items.is_med(item) or not (part in Medical.PARTS):
		return
	med.apply_treatment(item, part)
	notify.emit("%s used %s on your %s" % [from_name, Items.item_name(item), str(Medical.PART_NAMES[part]).to_lower()])


@rpc("authority", "call_local", "reliable")
func vanish() -> void:
	queue_free()


# ---------- consciousness and death ----------

func _on_knocked_out() -> void:
	_trigger_held = false
	_reload_left = 0.0
	if action != "":
		_cancel_action("You passed out")
	if hud:
		hud.med_menu.close()
	view = med.to_view()
	_med_sync.rpc(view)
	notify.emit("You passed out")


func _on_woke() -> void:
	view = med.to_view()
	_med_sync.rpc(view)
	notify.emit("You came to")


func _on_died(cause: String) -> void:
	if done:
		return
	done = true
	view = med.to_view()
	_med_sync.rpc(view)
	notify.emit("KILLED: " + cause)
	# Everything carried drops for the squad (or the raiders) to loot.
	var c := carried()
	var drops: Array = []
	drops.append_array(c["weapons"])
	for ammo in c["ammo"]:
		var per := int(Items.get_item(ammo)["pickup"])
		for i in ceili(float(c["ammo"][ammo]) / per):
			drops.append(ammo)
	for id in c["meds"]:
		for i in int(c["meds"][id]):
			drops.append(id)
	drops.append_array(c["backpack"])
	raid.drop_items.rpc_id(1, global_position, drops)
	weapons = {"primary": "", "secondary": ""}
	reserve.clear()
	med_items.clear()
	backpack.clear()
	await get_tree().create_timer(2.5).timeout
	finished.emit("KIA")


func extract() -> void:
	if done or not is_conscious():
		return
	done = true
	finished.emit("EXTRACTED")


func time_out() -> void:
	if done:
		return
	done = true
	finished.emit("MIA")
