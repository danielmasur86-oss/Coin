extends Node3D
## Kamera z trzeciej osoby (mysz / prawa gałka / przeciąganie palcem).
## W aucie sama ustawia się za pojazdem.

var target: Node3D
var car_mode := false
var yaw := 0.0
var pitch := -0.25
var spring: SpringArm3D
var cam: Camera3D
var _idle := 10.0


func _ready() -> void:
	top_level = true
	spring = SpringArm3D.new()
	spring.spring_length = 4.5
	spring.collision_mask = 1
	spring.margin = 0.3
	var sh := SphereShape3D.new()
	sh.radius = 0.3
	spring.shape = sh
	add_child(spring)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 700.0
	spring.add_child(cam)
	cam.current = true


func rotate_view(delta_px: Vector2) -> void:
	yaw -= delta_px.x * 0.004
	pitch = clampf(pitch - delta_px.y * 0.003, -1.2, 0.35)
	_idle = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_view((event as InputEventMouseMotion).relative)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	var joy := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if joy.length() > 0.2:
		rotate_view(joy * 600.0 * delta)
	_idle += delta
	global_position = target.global_position + Vector3(0, 1.8 if car_mode else 1.6, 0)
	if car_mode and target is VehicleBody3D:
		var car := target as VehicleBody3D
		var spd := car.linear_velocity.length()
		spring.spring_length = lerpf(spring.spring_length, 7.0 + spd * 0.06, 3.0 * delta)
		cam.fov = lerpf(cam.fov, 70.0 + clampf(spd, 0.0, 40.0) * 0.45, 3.0 * delta)
		if _idle > 1.2:
			var f := car.global_basis.z
			if car.linear_velocity.dot(f) < -2.0:
				f = -f
			yaw = lerp_angle(yaw, atan2(-f.x, -f.z), 3.0 * delta)
			pitch = lerpf(pitch, -0.22, 2.0 * delta)
	else:
		spring.spring_length = lerpf(spring.spring_length, 4.5, 4.0 * delta)
		cam.fov = lerpf(cam.fov, 70.0, 4.0 * delta)
	rotation = Vector3(0, yaw, 0)
	spring.rotation.x = pitch
