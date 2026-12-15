extends Area3D
## Pieszy spacerujący dookoła kwartału. Potrącony przez auto – przewraca się (fizyka).

signal knocked_down

var ring: Array[Vector3] = []
var color := Color.WHITE
var dir_sign := 1
var speed := 1.4
var _idx := 0
var _t := 0.0
var _knocked := false
var model: Node3D


func setup(ring_points: Array[Vector3], shirt: Color, start_idx: int, clockwise: bool) -> void:
	ring = ring_points
	color = shirt
	_idx = start_idx
	dir_sign = 1 if clockwise else -1
	speed = randf_range(1.1, 1.8)


func _ready() -> void:
	collision_layer = 8
	collision_mask = 4
	monitoring = true
	monitorable = false
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	model = Node3D.new()
	add_child(model)
	var shirt := StandardMaterial3D.new()
	shirt.albedo_color = color
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(randf_range(0.35, 0.9), randf_range(0.25, 0.7), randf_range(0.2, 0.55))
	var pants := StandardMaterial3D.new()
	pants.albedo_color = Color(randf_range(0.05, 0.3), randf_range(0.05, 0.3), randf_range(0.1, 0.35))
	var legs := CapsuleMesh.new()
	legs.radius = 0.22
	legs.height = 0.9
	_mi(legs, pants, Vector3(0, 0.45, 0))
	var torso := CapsuleMesh.new()
	torso.radius = 0.28
	torso.height = 0.85
	_mi(torso, shirt, Vector3(0, 1.15, 0))
	var head := SphereMesh.new()
	head.radius = 0.19
	head.height = 0.38
	_mi(head, skin, Vector3(0, 1.72, 0))
	body_entered.connect(_on_body_entered)


func _mi(mesh: Mesh, m: Material, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	model.add_child(mi)


func _physics_process(delta: float) -> void:
	if _knocked or ring.is_empty():
		return
	var target := ring[_idx]
	var to := target - global_position
	to.y = 0.0
	if to.length() < 0.3:
		_idx = posmod(_idx + dir_sign, ring.size())
		return
	global_position += to.normalized() * minf(speed * delta, to.length())
	model.rotation.y = lerp_angle(model.rotation.y, atan2(to.x, to.z), 8.0 * delta)
	_t += delta * speed * 5.0
	model.position.y = absf(sin(_t)) * 0.05


func _on_body_entered(body: Node3D) -> void:
	if _knocked:
		return
	if body is VehicleBody3D and (body as VehicleBody3D).linear_velocity.length() > 3.0:
		_knocked = true
		call_deferred("_knock", body)


func _knock(car: VehicleBody3D) -> void:
	set_deferred("monitoring", false)
	var rb := RigidBody3D.new()
	rb.mass = 60.0
	rb.collision_layer = 0
	rb.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	rb.add_child(cs)
	get_parent().add_child(rb)
	rb.global_transform = global_transform
	model.reparent(rb, true)
	var v := car.linear_velocity
	rb.linear_velocity = v * 1.1 + Vector3.UP * (3.0 + v.length() * 0.15)
	rb.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-3, 3), randf_range(-6, 6))
	get_tree().create_timer(7.0).timeout.connect(rb.queue_free)
	if car.get("mode") == 1:  # Mode.PLAYER
		Game.add_wanted(1)
		Game.notify.emit("Potrąciłeś przechodnia!", Color(1, 0.5, 0.4))
	knocked_down.emit()
	queue_free()
