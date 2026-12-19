class_name ExtractZone
extends Area3D
## Stand inside for a few seconds to leave the raid with your gear.
## Only tracks this computer's own player; everyone extracts for themselves.

const RADIUS := 3.0

var zone_name := "Extract"
var player_inside := false


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = RADIUS
	cyl.height = 4.0
	shape.shape = cyl
	shape.position.y = 2.0
	add_child(shape)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 1.0, 0.4, 0.18)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.2, 1.0, 0.4)
	mat.emission_energy_multiplier = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var ring := MeshInstance3D.new()
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = RADIUS
	ring_mesh.bottom_radius = RADIUS
	ring_mesh.height = 0.1
	ring_mesh.material = mat
	ring.mesh = ring_mesh
	ring.position.y = 0.05
	add_child(ring)

	var beam := MeshInstance3D.new()
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.3
	beam_mesh.bottom_radius = 0.3
	beam_mesh.height = 40.0
	beam_mesh.material = mat
	beam.mesh = beam_mesh
	beam.position.y = 20.0
	add_child(beam)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body is Player and (body as Player).is_local:
		player_inside = true


func _on_body_exited(body: Node3D) -> void:
	if body is Player and (body as Player).is_local:
		player_inside = false
