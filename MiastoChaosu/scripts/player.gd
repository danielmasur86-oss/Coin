extends CharacterBody3D
## Postać gracza: chodzenie, bieg, skok. Kierunek ruchu zależy od kamery.

const Humanoid := preload("res://scripts/humanoid.gd")
const MeshLib := preload("res://scripts/mesh_lib.gd")

const WALK := 4.5
const RUN := 9.5
const JUMP := 5.5

var cam_rig: Node3D
var main
var model: Node3D
var _joints := {}
var _anim_t := 0.0
var fitness := 0.0             # premia do biegu z siłowni (0..0.3)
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


func _build_model() -> void:
	model = Node3D.new()
	add_child(model)
	_joints = Humanoid.build(model, Color(0.78, 0.32, 0.1), Color(0.13, 0.17, 0.3), Color(0.85, 0.66, 0.52), Color(0.12, 0.08, 0.05), 1.8, 1.0, "criminalMaleA")
	var sh := PlaneMesh.new()
	sh.size = Vector2(1.0, 1.0)
	var smi := MeshInstance3D.new()
	smi.mesh = sh
	smi.material_override = MeshLib.blob_shadow_material()
	smi.position.y = 0.02
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smi)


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
	var spd := RUN * (1.0 + fitness) if running else WALK
	var accel := 30.0 if is_on_floor() else 8.0
	velocity.x = move_toward(velocity.x, dir.x * spd, accel * delta)
	velocity.z = move_toward(velocity.z, dir.z * spd, accel * delta)
	move_and_slide()

	var hv := Vector2(velocity.x, velocity.z).length()
	if hv > 0.3:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(velocity.x, velocity.z), 12.0 * delta)
	_anim_t += delta * hv * 2.4
	Humanoid.animate(_joints, _anim_t, clampf(hv / RUN, 0.0, 1.0) if is_on_floor() else 0.4)
	if global_position.y < -10.0 and main and not main.indoors:
		main.respawn_player()
