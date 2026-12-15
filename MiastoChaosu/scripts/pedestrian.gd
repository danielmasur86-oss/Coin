extends Area3D
## Pieszy spacerujący dookoła kwartału. Potrącony przez auto – przewraca się (fizyka).

signal knocked_down

const Humanoid := preload("res://scripts/humanoid.gd")
const MeshLib := preload("res://scripts/mesh_lib.gd")

var ring: Array[Vector3] = []
var color := Color.WHITE
var dir_sign := 1
var speed := 1.4
var _idx := 0
var _t := 0.0
var _knocked := false
var model: Node3D
var _joints := {}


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
	var skins := [Color(0.96, 0.8, 0.68), Color(0.87, 0.67, 0.52), Color(0.68, 0.48, 0.34), Color(0.45, 0.3, 0.2), Color(0.3, 0.2, 0.14)]
	var hairs := [Color(0.08, 0.06, 0.05), Color(0.3, 0.18, 0.1), Color(0.6, 0.45, 0.25), Color(0.75, 0.72, 0.68), Color(0.15, 0.1, 0.06)]
	var pants := [Color(0.12, 0.15, 0.28), Color(0.1, 0.1, 0.11), Color(0.35, 0.3, 0.24), Color(0.25, 0.27, 0.3), Color(0.45, 0.4, 0.35)]
	_joints = Humanoid.build(model, color, pants[randi() % pants.size()], skins[randi() % skins.size()], hairs[randi() % hairs.size()], randf_range(1.58, 1.92), randf_range(0.92, 1.15))
	var sh := PlaneMesh.new()
	sh.size = Vector2(0.9, 0.9)
	var smi := MeshInstance3D.new()
	smi.mesh = sh
	smi.material_override = _shadow_mat()
	smi.position.y = 0.02
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(smi)
	body_entered.connect(_on_body_entered)


static var _shadow: StandardMaterial3D


static func _shadow_mat() -> StandardMaterial3D:
	if _shadow == null:
		_shadow = MeshLib.blob_shadow_material()
	return _shadow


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
	_t += delta * speed * 4.0
	Humanoid.animate(_joints, _t, speed / 9.0)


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
