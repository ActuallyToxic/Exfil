class_name Loot
extends Area3D
## A pickup lying in the world. Look at it and press E.

var item_id := "scrap"
var _mesh: MeshInstance3D


func _ready() -> void:
	var info := Items.get_item(item_id)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(0.6, 0.6, 0.6)
	shape.shape = box_shape
	shape.position.y = 0.2
	add_child(shape)

	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.25, 0.35)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.html(str(info["color"]))
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 0.5
	box.material = mat
	_mesh.mesh = box
	_mesh.position.y = 0.2
	add_child(_mesh)


func _process(delta: float) -> void:
	_mesh.rotate_y(delta * 1.5)
