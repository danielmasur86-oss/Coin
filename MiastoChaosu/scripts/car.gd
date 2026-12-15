extends VehicleBody3D
## Samochód: zaparkowany, prowadzony przez gracza, ruch uliczny (AI) albo radiowóz.

enum Mode { PARKED, PLAYER, TRAFFIC, POLICE }

const MAX_SPEED := 42.0       # m/s (~150 km/h)
const ENGINE_ACCEL := 11.0    # docelowe przyspieszenie (m/s²) przy pełnym gazie
const BRAKE_DECEL := 26.0     # opóźnienie przy pełnym hamowaniu (m/s²)
const TRAFFIC_SPEED := 11.0
const POLICE_SPEED := 27.0

var mode: Mode = Mode.PARKED
var city
var main
var paint := Color(0.8, 0.1, 0.1)
var is_police := false

var _from := Vector2i.ZERO
var _to := Vector2i.ZERO
var _route: Array[Vector3] = []
var _repath_t := 0.0
var _stuck_t := 0.0
var _blocked_t := 0.0
var _reverse_t := 0.0
var _flip_t := 0.0
var _ram_cooldown := 0.0
var _siren_t := 0.0
var _braking := false
var _wheels: Array[VehicleWheel3D] = []
var _rear: Array[VehicleWheel3D] = []
var _tail_mat: StandardMaterial3D
var _siren_red: StandardMaterial3D
var _siren_blue: StandardMaterial3D
var _ray: RayCast3D


func setup(city_ref: Node, main_ref: Node, color: Color, police: bool = false) -> void:
	city = city_ref
	main = main_ref
	paint = color
	is_police = police


func _ready() -> void:
	mass = 1200.0
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.2, 0)
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	add_to_group("cars")
	if is_police:
		add_to_group("police")
	_build()


func forward_speed() -> float:
	return linear_velocity.dot(global_basis.z)


func set_player_control() -> void:
	mode = Mode.PLAYER
	_ray.enabled = false
	_reverse_t = 0.0


func park() -> void:
	mode = Mode.PARKED
	engine_force = 0.0
	steering = 0.0
	_ray.enabled = false


## Ruch uliczny. Jeśli nie podano odcinka, auto samo wybiera najbliższy przed sobą.
func start_traffic(from_node: Vector2i = Vector2i(-1, -1), to_node: Vector2i = Vector2i(-1, -1)) -> void:
	mode = Mode.TRAFFIC
	_ray.enabled = true
	if from_node.x >= 0:
		_from = from_node
		_to = to_node
		return
	var fwd := global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_to = city.nearest_node(global_position + fwd * 20.0)
	var best := _to
	var best_dot := -2.0
	var to_pos: Vector3 = city.node_pos(_to)
	for n: Vector2i in city.neighbors(_to):
		var npos: Vector3 = city.node_pos(n)
		var d := (npos - to_pos).normalized().dot(-fwd)
		if d > best_dot:
			best_dot = d
			best = n
	_from = best


func start_chase() -> void:
	mode = Mode.POLICE
	_ray.enabled = false
	_route.clear()
	_repath_t = 0.0


func teleport(t: Transform3D) -> void:
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, t)
	global_transform = t
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_flip_t = 0.0


func reset_upright() -> void:
	var f := global_basis.z
	f.y = 0.0
	if f.length() < 0.1:
		f = Vector3.FORWARD
	teleport(Transform3D(Basis.looking_at(f.normalized(), Vector3.UP, true), global_position + Vector3(0, 1.0, 0)))


# ---------- Wygląd ----------

func _box(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	add_child(mi)
	return mi


func _emissive(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func _build() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.1, 4.4)
	cs.shape = box
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.95, 0.95, 0.97) if is_police else paint
	body_mat.metallic = 0.45
	body_mat.roughness = 0.3
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.11, 0.16)
	glass.metallic = 0.8
	glass.roughness = 0.08
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.08, 0.09)

	_box(Vector3(1.9, 0.6, 4.4), Vector3(0, 0.65, 0), body_mat)
	_box(Vector3(1.7, 0.52, 2.2), Vector3(0, 1.2, -0.25), glass)
	_box(Vector3(1.72, 0.08, 2.0), Vector3(0, 1.48, -0.3), body_mat)
	_box(Vector3(1.96, 0.2, 0.16), Vector3(0, 0.42, 2.2), dark)
	_box(Vector3(1.96, 0.2, 0.16), Vector3(0, 0.42, -2.2), dark)
	if is_police:
		var blue := StandardMaterial3D.new()
		blue.albedo_color = Color(0.1, 0.2, 0.6)
		_box(Vector3(1.94, 0.18, 3.6), Vector3(0, 0.7, 0), blue)
		_box(Vector3(1.72, 0.08, 1.0), Vector3(0, 1.48, -0.3), dark)
		_box(Vector3(1.2, 0.1, 0.3), Vector3(0, 1.56, -0.3), dark)
		_siren_red = _emissive(Color(1, 0.1, 0.1), 0.3)
		_siren_blue = _emissive(Color(0.15, 0.3, 1), 0.3)
		_box(Vector3(0.55, 0.14, 0.28), Vector3(0.3, 1.66, -0.3), _siren_red)
		_box(Vector3(0.55, 0.14, 0.28), Vector3(-0.3, 1.66, -0.3), _siren_blue)

	var head := _emissive(Color(1.0, 0.95, 0.8), 3.0)
	_box(Vector3(0.4, 0.16, 0.05), Vector3(0.6, 0.68, 2.21), head)
	_box(Vector3(0.4, 0.16, 0.05), Vector3(-0.6, 0.68, 2.21), head)
	_tail_mat = _emissive(Color(1, 0.05, 0.05), 0.8)
	_box(Vector3(0.4, 0.14, 0.05), Vector3(0.6, 0.72, -2.21), _tail_mat)
	_box(Vector3(0.4, 0.14, 0.05), Vector3(-0.6, 0.72, -2.21), _tail_mat)

	var tire := StandardMaterial3D.new()
	tire.albedo_color = Color(0.05, 0.05, 0.05)
	tire.roughness = 0.9
	var rim := StandardMaterial3D.new()
	rim.albedo_color = Color(0.7, 0.7, 0.72)
	rim.metallic = 0.8
	for spec in [[0.85, 1.35, true], [-0.85, 1.35, true], [0.85, -1.35, false], [-0.85, -1.35, false]]:
		var w := VehicleWheel3D.new()
		w.position = Vector3(spec[0], 0.5, spec[1])
		w.wheel_radius = 0.38
		w.wheel_rest_length = 0.3
		w.suspension_travel = 0.25
		w.suspension_stiffness = 45.0
		w.suspension_max_force = 40000.0
		w.damping_compression = 3.0
		w.damping_relaxation = 3.5
		w.wheel_friction_slip = 3.2
		w.wheel_roll_influence = 0.05
		w.use_as_steering = spec[2]
		w.use_as_traction = not spec[2]
		add_child(w)
		var tm := CylinderMesh.new()
		tm.top_radius = 0.38
		tm.bottom_radius = 0.38
		tm.height = 0.28
		var tmi := MeshInstance3D.new()
		tmi.mesh = tm
		tmi.material_override = tire
		tmi.rotation.z = PI / 2.0
		w.add_child(tmi)
		var hm := CylinderMesh.new()
		hm.top_radius = 0.2
		hm.bottom_radius = 0.2
		hm.height = 0.3
		var hmi := MeshInstance3D.new()
		hmi.mesh = hm
		hmi.material_override = rim
		hmi.rotation.z = PI / 2.0
		w.add_child(hmi)
		_wheels.append(w)
		if not spec[2]:
			_rear.append(w)

	_ray = RayCast3D.new()
	_ray.position = Vector3(0, 0.9, 2.3)
	_ray.target_position = Vector3(0, 0, 10.0)
	_ray.collision_mask = 2 | 4
	_ray.enabled = false
	add_child(_ray)


# ---------- Logika ----------

func _physics_process(delta: float) -> void:
	_ram_cooldown = maxf(0.0, _ram_cooldown - delta)
	match mode:
		Mode.PLAYER:
			_drive_player(delta)
		Mode.TRAFFIC, Mode.POLICE:
			_drive_ai(delta)
		_:
			engine_force = 0.0
			steering = move_toward(steering, 0.0, delta)
			_apply_brake(0.6)
	if is_police:
		_update_siren(delta)
	_check_flip(delta)
	_tail_mat.emission_energy_multiplier = 5.0 if _braking else 0.8
	if global_position.y < -15.0:
		if mode == Mode.PLAYER:
			main.respawn_player_car(self)
		else:
			queue_free()


func _apply_brake(amount: float, handbrake: bool = false) -> void:
	var dt := get_physics_process_delta_time()
	var b := amount * mass * BRAKE_DECEL * dt / 4.0
	for w in _wheels:
		w.brake = b
	if handbrake:
		for w in _rear:
			w.brake = mass * 14.0 * dt / 2.0
	_braking = amount > 0.2 or handbrake


func _set_throttle(t: float) -> void:
	# Siła na każde z dwóch kół napędowych (tylny napęd).
	engine_force = t * mass * ENGINE_ACCEL / 2.0


func _drive_player(delta: float) -> void:
	var throttle := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	var steer_in := Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	var touch: Vector2 = main.touch_move
	if touch.length() > 0.1:
		throttle = clampf(throttle - touch.y, -1.0, 1.0)
		steer_in = clampf(steer_in - touch.x, -1.0, 1.0)
	var spd := forward_speed()
	var steer_max := lerpf(0.55, 0.16, clampf(absf(spd) / 38.0, 0.0, 1.0))
	steering = move_toward(steering, steer_in * steer_max, 3.0 * delta)
	var eng := 0.0
	var brk := 0.0
	if throttle > 0.05:
		if spd < -1.0:
			brk = 1.0
		else:
			eng = throttle
	elif throttle < -0.05:
		if spd > 1.0:
			brk = -throttle
		else:
			eng = throttle * 0.5
	else:
		brk = 0.04
	if absf(spd) > MAX_SPEED and signf(eng) == signf(spd):
		eng = 0.0
	_set_throttle(eng)
	var hand: bool = Input.is_action_pressed("jump") or main.touch_handbrake
	_apply_brake(brk, hand)
	for w in _rear:
		w.wheel_friction_slip = 1.4 if hand else 3.0
	if Input.is_action_just_pressed("reset_car"):
		reset_upright()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _advance_segment() -> void:
	var opts: Array[Vector2i] = []
	for n: Vector2i in city.neighbors(_to):
		if n != _from:
			opts.append(n)
	var nxt := _from if opts.is_empty() else opts[city.rng.randi() % opts.size()]
	_from = _to
	_to = nxt


func _build_route_to(p: Vector3) -> Array[Vector3]:
	var start: Vector2i = city.nearest_node(global_position + global_basis.z * 15.0)
	var goal: Vector2i = city.nearest_node(p)
	var out: Array[Vector3] = []
	for n: Vector2i in city.find_path(start, goal):
		out.append(city.node_pos(n))
	out.append(p)
	return out


func _drive_ai(delta: float) -> void:
	var target: Vector3
	var cruise := TRAFFIC_SPEED
	if mode == Mode.POLICE and Game.wanted > 0:
		var tgt: Node3D = main.get_player_target()
		var tp := tgt.global_position
		var dist := _flat(tp - global_position).length()
		if dist < 75.0:
			Game.police_sees_player()
		if dist < 30.0:
			var tv: Vector3 = main.get_target_velocity()
			target = tp + tv * 0.4
			cruise = POLICE_SPEED + 3.0
		else:
			_repath_t -= delta
			if _repath_t <= 0.0 or _route.is_empty():
				_repath_t = 1.2
				_route = _build_route_to(tp)
			while _route.size() > 1 and _flat(_route[0] - global_position).length() < 9.0:
				_route.pop_front()
			target = _route[0] if not _route.is_empty() else tp
			cruise = POLICE_SPEED
	else:
		if mode == Mode.POLICE:
			start_traffic()
		target = city.lane_point(_from, _to, 1.0)
		if _flat(target - global_position).length() < 8.0:
			_advance_segment()
			target = city.lane_point(_from, _to, 1.0)
		cruise = TRAFFIC_SPEED + (3.0 if is_police else 0.0)

	var local := to_local(target)
	var ang := atan2(local.x, local.z)
	var spd := forward_speed()
	var want_steer := clampf(ang * 1.4, -0.6, 0.6)
	var desired := cruise * clampf(1.0 - absf(ang) / 1.3, 0.3, 1.0)

	if mode == Mode.TRAFFIC and _ray.is_colliding():
		var d := _ray.global_position.distance_to(_ray.get_collision_point())
		desired = minf(desired, maxf(0.0, (d - 3.0) * 0.9))
		_blocked_t += delta
	else:
		_blocked_t = 0.0

	if _reverse_t > 0.0:
		_reverse_t -= delta
		steering = move_toward(steering, -want_steer, 4.0 * delta)
		_set_throttle(-0.45)
		_apply_brake(0.0)
		return

	steering = move_toward(steering, want_steer, 3.0 * delta)
	if spd < desired - 0.5:
		_set_throttle(clampf((desired - spd) / 5.0, 0.3, 1.0))
		_apply_brake(0.0)
	else:
		_set_throttle(0.0)
		_apply_brake(clampf((spd - desired) / 6.0, 0.0, 1.0))

	if desired > 2.0 and absf(spd) < 1.0:
		_stuck_t += delta
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta)
	if _stuck_t > 2.0 or _blocked_t > 6.0:
		_stuck_t = 0.0
		_blocked_t = 0.0
		_reverse_t = 1.4


func _check_flip(delta: float) -> void:
	if global_basis.y.y < 0.5 and linear_velocity.length() < 3.0:
		_flip_t += delta
		if _flip_t > (2.5 if mode != Mode.PLAYER else 4.0):
			reset_upright()
	else:
		_flip_t = 0.0


func _update_siren(delta: float) -> void:
	var active := mode == Mode.POLICE and Game.wanted > 0
	_siren_t += delta
	var phase := fmod(_siren_t, 0.5) < 0.25
	if active:
		_siren_red.emission_energy_multiplier = 8.0 if phase else 0.2
		_siren_blue.emission_energy_multiplier = 0.2 if phase else 8.0
	else:
		_siren_red.emission_energy_multiplier = 0.3
		_siren_blue.emission_energy_multiplier = 0.3


func _on_body_entered(body: Node) -> void:
	if mode != Mode.PLAYER or _ram_cooldown > 0.0:
		return
	if body is VehicleBody3D and body.get("is_police") == true:
		var rel := (linear_velocity - (body as VehicleBody3D).linear_velocity).length()
		if rel > 6.0:
			_ram_cooldown = 4.0
			Game.add_wanted(1)
			Game.notify.emit("Staranowałeś radiowóz!", Color(1, 0.5, 0.4))
