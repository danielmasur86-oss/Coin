extends CharacterBody3D
## Postać gracza: chodzenie, bieg, skok. Kierunek ruchu zależy od kamery.

const WALK := 5.0
const RUN := 9.5
const JUMP := 5.5

var cam_rig: Node3D
var main
var model: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _anim_t := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	_build_model()


func _part(mesh: Mesh, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c


func _build_model() -> void:
	model = Node3D.new()
	add_child(model)
	var jacket := Color(0.85, 0.35, 0.1)
	var jeans := Color(0.12, 0.16, 0.3)
	var skin := Color(0.85, 0.65, 0.5)
	_part(_capsule(0.3, 0.95), jacket, Vector3(0, 1.15, 0), model)
	var head := SphereMesh.new()
	head.radius = 0.2
	head.height = 0.4
	_part(head, skin, Vector3(0, 1.78, 0), model)
	var cap := SphereMesh.new()
	cap.radius = 0.21
	cap.height = 0.24
	_part(cap, Color(0.1, 0.1, 0.1), Vector3(0, 1.9, -0.02), model)
	var visor := BoxMesh.new()
	visor.size = Vector3(0.3, 0.04, 0.18)
	_part(visor, Color(0.1, 0.1, 0.1), Vector3(0, 1.88, 0.2), model)
	for side in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(0.14 * side, 0.82, 0)
		model.add_child(hip)
		_part(_capsule(0.12, 0.85), jeans, Vector3(0, -0.4, 0), hip)
		_legs.append(hip)
		var shoulder := Node3D.new()
		shoulder.position = Vector3(0.4 * side, 1.5, 0)
		model.add_child(shoulder)
		_part(_capsule(0.09, 0.7), jacket, Vector3(0, -0.33, 0), shoulder)
		_arms.append(shoulder)


func set_active(on: bool) -> void:
	visible = on
	set_physics_process(on)
	collision_layer = 2 if on else 0
	collision_mask = (1 | 4) if on else 0
	velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump") or (main and main.consume_touch_jump()):
		velocity.y = JUMP
	var inp := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if main:
		var t: Vector2 = main.touch_move
		if t.length() > 0.1:
			inp = t
	var b := cam_rig.global_basis if cam_rig else global_basis
	var dir := b.x * inp.x + b.z * inp.y
	dir.y = 0.0
	if dir.length() > 1.0:
		dir = dir.normalized()
	var running: bool = Input.is_action_pressed("sprint") or (main and main.touch_sprint)
	var spd := RUN if running else WALK
	var accel := 30.0 if is_on_floor() else 8.0
	velocity.x = move_toward(velocity.x, dir.x * spd, accel * delta)
	velocity.z = move_toward(velocity.z, dir.z * spd, accel * delta)
	move_and_slide()

	var hv := Vector2(velocity.x, velocity.z).length()
	if hv > 0.3:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(velocity.x, velocity.z), 12.0 * delta)
	_anim_t += delta * hv * 1.7
	var swing := sin(_anim_t) * clampf(hv / 6.0, 0.0, 1.0) * 0.8
	_legs[0].rotation.x = swing
	_legs[1].rotation.x = -swing
	_arms[0].rotation.x = -swing * 0.8
	_arms[1].rotation.x = swing * 0.8
	if global_position.y < -10.0 and main:
		main.respawn_player()
