extends Area3D
## Moneta do zebrania (pieszo albo autem). Po zebraniu pojawia się w innym miejscu.

const VALUE := 10

var city
var main
var _mesh: MeshInstance3D
var _t := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 | 4
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.3
	cs.shape = sh
	add_child(cs)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 0.12
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.8, 0.2)
	m.metallic = 0.9
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission = Color(1.0, 0.7, 0.1)
	m.emission_energy_multiplier = 1.2
	_mesh = MeshInstance3D.new()
	_mesh.mesh = cm
	_mesh.material_override = m
	_mesh.rotation.x = PI / 2.0
	add_child(_mesh)
	_t = randf() * TAU
	body_entered.connect(_on_body)


func _process(delta: float) -> void:
	_t += delta
	rotation.y = _t * 2.5
	_mesh.position.y = sin(_t * 2.0) * 0.15


func _on_body(body: Node3D) -> void:
	if main.is_player_body(body):
		Game.add_money(VALUE)
		call_deferred("relocate")


func relocate() -> void:
	var p: Vector3 = city.random_road_spot() if randf() < 0.7 else city.random_sidewalk_spot()
	global_position = p + Vector3(0, 1.0, 0)
