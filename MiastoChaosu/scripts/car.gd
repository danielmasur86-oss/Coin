extends VehicleBody3D
## Samochód: zaparkowany, prowadzony przez gracza, ruch uliczny (AI) albo radiowóz.
## Kilka typów nadwozia (sedan, hatchback, SUV, van, sportowe, taksówka, radiowóz)
## z własną masą, mocą i prędkością maksymalną.

enum Mode { PARKED, PLAYER, TRAFFIC, POLICE }

signal crashed(strength: float)

const MeshLib := preload("res://scripts/mesh_lib.gd")

const BRAKE_DECEL := 9.5      # pełne hamowanie ~9,5 m/s² (jak w prawdziwym aucie z ABS)
const DRAG := 0.42            # opór powietrza: ½·ρ·Cd·A
const TRAFFIC_SPEED := 11.0   # ~40 km/h
const POLICE_SPEED := 27.0
const STOP_DIST := 12.8       # odległość środka auta od środka skrzyżowania przy linii zatrzymania
## Prędkości (m/s), przy których skrzynia zmienia bieg – do dźwięku i wskaźnika.
const GEAR_TOP := [0.0, 11.0, 20.0, 30.0, 42.0, 56.0, 90.0]

## Parametry typów: masa (kg), przyspieszenie przy małej prędkości (m/s²), v_max (m/s).
const SPECS := {
	"sedan": {"mass": 1400.0, "accel": 5.0, "vmax": 52.0, "wz": 1.35, "track": 0.82},
	"hatch": {"mass": 1150.0, "accel": 4.6, "vmax": 48.0, "wz": 1.25, "track": 0.80},
	"suv": {"mass": 1900.0, "accel": 4.6, "vmax": 50.0, "wz": 1.45, "track": 0.90},
	"van": {"mass": 2300.0, "accel": 3.4, "vmax": 40.0, "wz": 1.70, "track": 0.90},
	"sports": {"mass": 1300.0, "accel": 8.0, "vmax": 72.0, "wz": 1.35, "track": 0.84},
	"kombi": {"mass": 1450.0, "accel": 4.8, "vmax": 50.0, "wz": 1.4, "track": 0.82},
	"compact": {"mass": 1000.0, "accel": 4.2, "vmax": 44.0, "wz": 1.15, "track": 0.78},
	"pickup": {"mass": 2100.0, "accel": 4.4, "vmax": 46.0, "wz": 1.6, "track": 0.9},
	"coupe": {"mass": 1350.0, "accel": 6.5, "vmax": 64.0, "wz": 1.3, "track": 0.84},
}

const CarModel := preload("res://scripts/car_model.gd")
const BODY_SHADER := preload("res://shaders/car_body.gdshader")

var mode: Mode = Mode.PARKED
var city
var main
var paint := Color(0.8, 0.1, 0.1)
var is_police := false
var is_taxi := false
var kind := "sedan"
var accel := 5.0
var vmax := 52.0
var gear := 1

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
var handbrake_on := false
var _throttle := 0.0
var _last_vel := Vector3.ZERO
var _wheels: Array[VehicleWheel3D] = []
var _rear: Array[VehicleWheel3D] = []
var _mat: ShaderMaterial
var model_file := "sedan"
var _ray: RayCast3D

# Uszkodzenia.
var damage := 0.0               # 0..100
var wrecked := false
var _hit_cool := 0.0
var _spawn_guard := 0.6
var _dent_meshes: Array[MeshInstance3D] = []
var _head_broken := false
var _smoke: CPUParticles3D
var _fire: CPUParticles3D
var _hood := Vector3.ZERO
var _half_w := 0.9
var _front := 2.3
var _rear_z := -2.3

# Światła i ślady opon (auto gracza).
var _beam: SpotLight3D
var _tire_smoke: CPUParticles3D
var _skid_last: Array = [null, null]
var _grip := 1.0


func setup(city_ref, main_ref, color: Color, police: bool = false, car_kind: String = "sedan") -> void:
	city = city_ref
	main = main_ref
	paint = color
	is_police = police
	kind = car_kind
	if police:
		kind = "sedan"
	elif car_kind == "taxi":
		kind = "sedan"
		is_taxi = true
		paint = Color(0.98, 0.78, 0.1)


func _ready() -> void:
	var spec: Dictionary = SPECS[kind]
	mass = spec["mass"]
	accel = spec["accel"] * (1.3 if is_police else 1.0)
	vmax = spec["vmax"] * (1.15 if is_police else 1.0)
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.12, 0)
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	add_to_group("cars")
	if is_police:
		add_to_group("police")
	_build()


func forward_speed() -> float:
	return linear_velocity.dot(global_basis.z)


## Obroty silnika 0..1 (do dźwięku) – liczone z prędkości i biegu.
func rpm() -> float:
	var v := absf(forward_speed())
	gear = 1
	while gear < GEAR_TOP.size() - 1 and v > GEAR_TOP[gear]:
		gear += 1
	var lo: float = GEAR_TOP[gear - 1] * 0.55 if gear > 1 else 0.0
	var hi: float = GEAR_TOP[gear]
	return clampf((v - lo) / maxf(1.0, hi - lo), 0.0, 1.0) * 0.8 + 0.12 + _throttle * 0.08


func throttle_amount() -> float:
	return absf(_throttle)


## Poślizg boczny (m/s) – do pisku opon.
func side_slip() -> float:
	return absf(linear_velocity.dot(global_basis.x))


func set_player_control() -> void:
	mode = Mode.PLAYER
	_ensure_player_fx()
	_ray.enabled = false
	_reverse_t = 0.0


func park() -> void:
	mode = Mode.PARKED
	if _beam:
		_beam.visible = false
	if _tire_smoke:
		_tire_smoke.emitting = false
	_skid_last = [null, null]
	engine_force = 0.0
	steering = 0.0
	_throttle = 0.0
	_ray.enabled = false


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
	_spawn_guard = 0.6
	_last_vel = Vector3.ZERO


func reset_upright() -> void:
	var f := global_basis.z
	f.y = 0.0
	if f.length() < 0.1:
		f = Vector3.FORWARD
	teleport(Transform3D(Basis.looking_at(f.normalized(), Vector3.UP, true), global_position + Vector3(0, 1.0, 0)))


# ---------- Wygląd ----------

func _model_file() -> String:
	if is_police:
		return "police"
	if is_taxi:
		return "taxi"
	match kind:
		"hatch":
			return "hatchback-sports"
		"suv":
			return "suv" if randf() < 0.6 else "suv-luxury"
		"van":
			return "van" if randf() < 0.65 else "delivery"
		"sports":
			return "sedan-sports"
		"kombi", "compact", "pickup", "coupe":
			return kind
	return "sedan"


func _mi(mesh: Mesh, m: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	# Drobne detale znikają z daleka i nie rzucają cieni (wydajność, zwłaszcza w przeglądarce).
	var big := mesh.get_aabb().get_longest_axis_size() > 0.9
	mi.visibility_range_end = 220.0 if big else 50.0
	if not big:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _box(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mi(bm, m, pos)


func _emissive(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func _build() -> void:
	model_file = _model_file()
	var model: Dictionary = CarModel.get_model(model_file)
	var bb: AABB = model["aabb"]
	var w := bb.size.x
	var front := bb.end.z
	var rear := bb.position.z
	var top := bb.end.y
	var bottom := 0.15

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w - 0.04, top - bottom - 0.05, front - rear - 0.04)
	cs.shape = box
	cs.position = Vector3(0, (top + bottom) / 2.0 + 0.02, (front + rear) / 2.0)
	add_child(cs)

	_mat = ShaderMaterial.new()
	_mat.shader = BODY_SHADER
	_mat.set_shader_parameter("colormap", CarModel.colormap())
	_mat.set_shader_parameter("paint", paint)
	_mat.set_shader_parameter("paint_luma", model["paint_luma"])
	_mat.set_shader_parameter("recolor", 1.0 if model["recolor"] and not is_police and not is_taxi else 0.0)
	if model.get("proc", false):
		_mat.set_shader_parameter("proc", 1.0)
		_mat.set_shader_parameter("recolor", 1.0)
		if is_police:
			_mat.set_shader_parameter("paint", Color(0.06, 0.1, 0.32))
			_mat.set_shader_parameter("paint2", Color(0.86, 0.88, 0.9))

	_half_w = w / 2.0
	_front = front
	_rear_z = rear
	_hood = Vector3(0, minf(top * 0.55, 1.0), front - 0.7)
	_dent_meshes.append(_mi(model["body"], _mat))

	# Cień pod autem (zastępuje okluzję otoczenia).
	var sh := PlaneMesh.new()
	sh.size = Vector2(w + 0.9, front - rear + 1.2)
	var shadow := _mi(sh, MeshLib.blob_shadow_material(), Vector3(0, -0.08, (front + rear) / 2.0))
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if is_police:
		for s in [-1.0, 1.0]:
			var lbl := Label3D.new()
			lbl.text = "POLICJA"
			lbl.font_size = 52
			lbl.pixel_size = 0.005
			lbl.modulate = Color(0.08, 0.12, 0.4)
			lbl.outline_size = 0
			lbl.position = Vector3(s * (w / 2.0 + 0.015), top * 0.42, -0.2)
			lbl.rotation.y = s * PI / 2.0
			add_child(lbl)

	if is_taxi and model.get("proc", false):
		for s in [-1.0, 1.0]:
			var tl := Label3D.new()
			tl.text = "TAXI"
			tl.font_size = 48
			tl.pixel_size = 0.004
			tl.modulate = Color(0.1, 0.1, 0.1)
			tl.outline_size = 0
			tl.position = Vector3(0, top - 0.08, -0.075 + s * 0.13)
			tl.rotation.y = 0.0 if s > 0.0 else PI
			add_child(tl)

	for wd: Dictionary in model["wheels"]:
		var is_front: bool = wd["front"]
		var p: Vector3 = wd["pos"]
		var wh := VehicleWheel3D.new()
		# Koła wysunięte prawie do krawędzi nadwozia – stabilniej i bardziej jak w prawdziwym aucie.
		var wx := maxf(absf(p.x), _half_w - (wd["half_w"] as float) - 0.07)
		# Fizycznie koła mają szerszy rozstaw (stabilność jak w prawdziwym aucie),
		# a model koła jest przesunięty pod nadkole.
		var track: float = SPECS[kind]["track"]
		var phys_x := maxf(wx, track)
		wh.position = Vector3(signf(p.x) * phys_x, 0.5, p.z)
		wh.wheel_radius = CarModel.WHEEL_RADIUS
		wh.wheel_rest_length = 0.3
		wh.suspension_travel = 0.28
		wh.suspension_stiffness = 30.0
		wh.suspension_max_force = 60000.0
		wh.damping_compression = 2.4
		wh.damping_relaxation = 2.9
		wh.wheel_friction_slip = 2.8
		wh.wheel_roll_influence = 0.06
		wh.use_as_steering = is_front
		wh.use_as_traction = not is_front
		add_child(wh)
		var wmi := MeshInstance3D.new()
		wmi.mesh = wd["mesh"]
		wmi.transform = Transform3D(Basis.IDENTITY, Vector3(signf(p.x) * (wx - phys_x), 0, 0)) * (wd["xf"] as Transform3D)
		if not wd.get("own_mat", false):
			wmi.material_override = _wheel_material()
		wh.add_child(wmi)
		_wheels.append(wh)
		if not is_front:
			_rear.append(wh)
	if _wheels.size() != 4:
		push_warning("Model %s ma %d kół" % [model_file, _wheels.size()])

	_ray = RayCast3D.new()
	_ray.position = Vector3(0, 0.8, front + 0.1)
	_ray.target_position = Vector3(0, 0, 10.0)
	_ray.collision_mask = 2 | 4 | 8     # gracz, auta i piesi na przejściu
	_ray.collide_with_areas = true
	_ray.enabled = false
	add_child(_ray)


static var _wheel_mat: StandardMaterial3D

static func _wheel_material() -> StandardMaterial3D:
	if _wheel_mat == null:
		_wheel_mat = StandardMaterial3D.new()
		_wheel_mat.albedo_texture = CarModel.colormap()
		_wheel_mat.roughness = 0.8
	return _wheel_mat


# ---------- Logika ----------

func _physics_process(delta: float) -> void:
	_ram_cooldown = maxf(0.0, _ram_cooldown - delta)
	_hit_cool = maxf(0.0, _hit_cool - delta)
	_spawn_guard = maxf(0.0, _spawn_guard - delta)
	# Mokra nawierzchnia = mniejsza przyczepność.
	_grip = 1.0 - 0.32 * Game.wetness
	if wrecked and mode != Mode.PARKED:
		_set_throttle(0.0)
	match mode:
		Mode.PLAYER:
			_drive_player(delta)
		Mode.TRAFFIC, Mode.POLICE:
			_drive_ai(delta)
		_:
			engine_force = 0.0
			_throttle = 0.0
			steering = move_toward(steering, 0.0, delta)
			_apply_brake(0.6)
	# Opór powietrza rośnie z kwadratem prędkości.
	var v := linear_velocity
	apply_central_force(-v * v.length() * DRAG)
	if is_police:
		_update_siren(delta)
	_check_flip(delta)
	_mat.set_shader_parameter("brake", 1.0 if _braking else 0.0)
	# Gwałtowna zmiana prędkości = zderzenie (dźwięk i uszkodzenia).
	var dvv := linear_velocity - _last_vel
	dvv.y *= 0.3
	var dv := dvv.length()
	if dv > 4.0 and _spawn_guard <= 0.0:
		if mode == Mode.PLAYER:
			crashed.emit(dv)
		_take_hit(dvv, dv)
	_last_vel = linear_velocity
	if mode == Mode.PLAYER:
		_update_player_fx(delta)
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
			w.brake = mass * 7.0 * dt / 2.0
	_braking = amount > 0.2 or handbrake


## Siła napędowa maleje wraz z prędkością (jak w prawdziwym aucie przy wyższych biegach).
func _set_throttle(t: float) -> void:
	if wrecked:
		t = 0.0
	_throttle = t
	var v := absf(forward_speed())
	var falloff := 1.0 - pow(clampf(v / vmax, 0.0, 1.0), 1.6)
	# Uszkodzony silnik traci moc.
	var health := 1.0 - clampf((damage - 50.0) / 60.0, 0.0, 0.6)
	engine_force = t * mass * accel * maxf(0.0, falloff) * health / 2.0


func _drive_player(delta: float) -> void:
	var throttle := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	var steer_in := Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	var touch: Vector2 = main.touch_move
	if touch.length() > 0.1:
		throttle = clampf(throttle - touch.y, -1.0, 1.0)
		steer_in = clampf(steer_in - touch.x, -1.0, 1.0)
	var spd := forward_speed()
	var steer_max := lerpf(0.55, 0.12, clampf(absf(spd) / 40.0, 0.0, 1.0))
	steering = move_toward(steering, steer_in * steer_max, 2.2 * delta)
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
			eng = throttle * 0.45
	else:
		brk = 0.03
	_set_throttle(eng)
	var hand: bool = Input.is_action_pressed("jump") or main.touch_handbrake
	handbrake_on = hand and absf(spd) > 4.0
	_apply_brake(brk, hand)
	for w in _wheels:
		w.wheel_friction_slip = (1.3 if hand and w in _rear else 2.8) * _grip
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


## Ograniczenie prędkości przed czerwonym światłem (dla ruchu ulicznego).
func _light_limit(spd: float) -> float:
	var node_p: Vector3 = city.node_pos(_to)
	var d: Vector3 = (node_p - city.node_pos(_from)).normalized()
	var dist := (node_p - global_position).dot(d)
	if dist < STOP_DIST - 1.0 or dist > STOP_DIST + 30.0:
		return INF
	var state: int = city.light_state(absf(d.z) > 0.5)
	if state == 0:
		return INF
	var to_line := dist - STOP_DIST
	# Na żółtym jedzie dalej, jeśli nie zdąży bezpiecznie wyhamować.
	if state == 1 and to_line < spd * spd / (2.0 * 5.0):
		return INF
	return maxf(0.0, to_line * 0.8)


func _drive_ai(delta: float) -> void:
	var target: Vector3
	var cruise := TRAFFIC_SPEED
	var spd := forward_speed()
	if mode == Mode.POLICE and Game.wanted > 0:
		var tgt: Node3D = main.get_player_target()
		var tp := tgt.global_position
		var dist := _flat(tp - global_position).length()
		if dist < 75.0 and not main.indoors:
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
		cruise = (TRAFFIC_SPEED + (3.0 if is_police else 0.0)) * (1.0 - 0.15 * Game.wetness)
		cruise = minf(cruise, _light_limit(spd))

	var local := to_local(target)
	var ang := atan2(local.x, local.z)
	var want_steer := clampf(ang * 1.4, -0.6, 0.6)
	var desired := cruise * clampf(1.0 - absf(ang) / 1.3, 0.3, 1.0)
	if cruise < 0.5:
		desired = 0.0

	if mode == Mode.TRAFFIC and _ray.is_colliding():
		var d := _ray.global_position.distance_to(_ray.get_collision_point())
		desired = minf(desired, maxf(0.0, (d - 3.0) * 0.9))
		# Stanie w korku za innym autem (np. na czerwonym) to nie zablokowanie.
		var other := _ray.get_collider()
		_blocked_t += delta * (0.4 if other is Node and (other as Node).is_in_group("cars") else 1.0)
	else:
		_blocked_t = 0.0

	if _reverse_t > 0.0:
		_reverse_t -= delta
		steering = move_toward(steering, -want_steer, 4.0 * delta)
		_set_throttle(-0.6)
		_apply_brake(0.0)
		return

	steering = move_toward(steering, want_steer, 3.0 * delta)
	if spd < desired - 0.5:
		_set_throttle(clampf((desired - spd) / 4.0, 0.3, 1.0))
		_apply_brake(0.0)
	else:
		_set_throttle(0.0)
		_apply_brake(clampf((spd - desired) / 4.0, 0.05 if desired < 0.5 else 0.0, 1.0))

	if desired > 2.0 and absf(spd) < 1.0:
		_stuck_t += delta
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta)
	if _stuck_t > 2.5 or _blocked_t > 12.0:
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
	_mat.set_shader_parameter("siren_r", (9.0 if phase else 0.2) if active else 0.3)
	_mat.set_shader_parameter("siren_b", (0.2 if phase else 9.0) if active else 0.3)


func _on_body_entered(body: Node) -> void:
	if mode != Mode.PLAYER or _ram_cooldown > 0.0:
		return
	if body is VehicleBody3D and body.get("is_police") == true:
		var rel := (linear_velocity - (body as VehicleBody3D).linear_velocity).length()
		if rel > 6.0:
			_ram_cooldown = 4.0
			Game.add_wanted(1)
			Game.notify.emit("Staranowałeś radiowóz!", Color(1, 0.5, 0.4))


# ---------- Uszkodzenia ----------

func _take_hit(dvv: Vector3, dv: float) -> void:
	if _hit_cool > 0.0:
		return
	_hit_cool = 0.15
	var amount := (dv - 3.5) * 7.0
	damage = minf(100.0, damage + amount)
	# Kierunek od środka auta do miejsca uderzenia (w układzie auta).
	var ld: Vector3 = global_basis.inverse() * (-dvv.normalized())
	ld.y = 0.0
	if ld.length() < 0.1:
		return
	ld = ld.normalized()
	var hl := (_front - _rear_z) / 2.0
	var t := minf(_half_w / maxf(absf(ld.x), 0.001), hl / maxf(absf(ld.z), 0.001))
	var hit := ld * t + Vector3(0, 0.6, (_front + _rear_z) / 2.0)
	_dent(hit, ld, minf(0.32, amount * 0.007))
	if amount > 10.0 and ld.z > 0.55:
		_mat.set_shader_parameter("head_on", 0.0)
		_head_broken = true
	if amount > 10.0 and ld.z < -0.55:
		_mat.set_shader_parameter("tail_on", 0.0)
	if amount > 22.0:
		_spawn_debris(hit, ld)
	_update_damage_fx()


## Wgniecenie: wierzchołki blisko miejsca uderzenia przesuwają się do środka.
func _dent(hit: Vector3, ld: Vector3, push: float) -> void:
	if push < 0.01:
		return
	var radius := 1.1 + push * 2.0
	for mi in _dent_meshes:
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			continue
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var changed := false
		for i in verts.size():
			var v := verts[i]
			var d := Vector3(v.x - hit.x, (v.y - hit.y) * 0.7, v.z - hit.z).length()
			if d < radius:
				var f := 1.0 - d / radius
				f *= f
				var n := sin(v.x * 13.0 + v.z * 7.0) * 0.25 + 0.75   # nierówne zgniecenie
				verts[i] = v - ld * push * f * n + Vector3(0, -push * 0.25 * f, 0)
				changed = true
		if not changed:
			continue
		# Płaskie normalne na nowo (siatka nieindeksowana: po 3 wierzchołki na trójkąt).
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for t in range(0, verts.size() - 2, 3):
			var n := (verts[t + 2] - verts[t]).cross(verts[t + 1] - verts[t])
			if n.length_squared() < 1e-12:
				continue
			n = n.normalized()
			if n.dot(norms[t]) < -0.2:
				n = -n
			norms[t] = n
			norms[t + 1] = n
			norms[t + 2] = n
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mi.mesh = am


const DEBRIS := ["debris-bumper", "debris-plate-a", "debris-door", "debris-tire"]
static var _debris_count := 0


## Odpadające części (zderzak, blacha, drzwi, opona) przy mocnym uderzeniu.
func _spawn_debris(hit: Vector3, ld: Vector3) -> void:
	if _debris_count >= 24 or not is_inside_tree():
		return
	var name_: String = DEBRIS[randi() % (DEBRIS.size() if damage > 60.0 else 2)]
	var sc: Node3D = (load("res://assets/vehicles/%s.glb" % name_) as PackedScene).instantiate()
	var rb := RigidBody3D.new()
	rb.collision_layer = 0
	rb.collision_mask = 1
	rb.mass = 12.0
	var mi := sc.find_children("*", "MeshInstance3D", true, false)
	var size := Vector3(0.5, 0.2, 0.5)
	for m: MeshInstance3D in mi:
		var c := MeshInstance3D.new()
		c.mesh = m.mesh
		c.transform = Transform3D(Basis.from_scale(Vector3.ONE * 1.4), Vector3.ZERO) * m.transform
		c.material_override = _wheel_material()
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rb.add_child(c)
		size = (m.mesh.get_aabb().size * 1.4).max(Vector3.ONE * 0.12)
	sc.free()
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	rb.add_child(col)
	get_parent().add_child(rb)
	rb.global_position = to_global(hit + Vector3(0, 0.2, 0))
	rb.linear_velocity = linear_velocity * 0.6 + global_basis * (ld * 3.0) + Vector3(0, 3.5, 0)
	rb.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	_debris_count += 1
	get_tree().create_timer(30.0).timeout.connect(func() -> void:
		_debris_count -= 1
		rb.queue_free())


func _update_damage_fx() -> void:
	if damage >= 55.0 and _smoke == null:
		_smoke = _make_particles(Color(0.55, 0.55, 0.55, 0.45), 24, 1.6, Vector3(0, 1.2, 0), 0.5, 1.6)
		_smoke.position = _hood
	if _smoke:
		var heavy := clampf((damage - 55.0) / 45.0, 0.0, 1.0)
		(_smoke.mesh.material as StandardMaterial3D).albedo_color = Color(0.55, 0.55, 0.55, 0.45).lerp(Color(0.08, 0.08, 0.08, 0.7), heavy)
		_smoke.amount = 16 + int(heavy * 24.0)
	if damage >= 100.0 and not wrecked:
		wrecked = true
		_fire = _make_particles(Color(1.0, 0.45, 0.1, 0.85), 30, 0.6, Vector3(0, 2.5, 0), 0.25, 0.8, true)
		_fire.position = _hood + Vector3(0, 0.05, 0)
		var fl := OmniLight3D.new()
		fl.light_color = Color(1.0, 0.5, 0.15)
		fl.light_energy = 2.5
		fl.omni_range = 7.0
		fl.position = _hood + Vector3(0, 0.6, 0)
		add_child(fl)
		if mode == Mode.PLAYER:
			Game.notify.emit("Silnik zniszczony! Wysiądź i znajdź inne auto.", Color(1, 0.6, 0.3))
		elif mode == Mode.TRAFFIC or mode == Mode.POLICE:
			park()


func _make_particles(c: Color, amount: int, lifetime: float, vel: Vector3, size0: float, size1: float, glow: bool = false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = c
	m.albedo_texture = MeshLib.soft_puff()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if glow else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if glow:
		m.emission_enabled = true
		m.emission = Color(c.r, c.g, c.b)
		m.emission_energy_multiplier = 3.0
	q.material = m
	p.mesh = q
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.direction = vel.normalized()
	p.spread = 18.0
	p.initial_velocity_min = vel.length() * 0.6
	p.initial_velocity_max = vel.length()
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 0.5
	p.damping_max = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25
	var curve := Curve.new()
	curve.add_point(Vector2(0, size0))
	curve.add_point(Vector2(1, size1))
	p.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


# ---------- Reflektory, ślady opon i dym (auto gracza) ----------

func _ensure_player_fx() -> void:
	if _beam == null:
		_beam = SpotLight3D.new()
		_beam.light_color = Color(1.0, 0.95, 0.85)
		_beam.light_energy = 4.0
		_beam.spot_range = 45.0
		_beam.spot_angle = 30.0
		_beam.spot_attenuation = 0.8
		_beam.shadow_enabled = false
		_beam.position = Vector3(0, 0.7, _front + 0.1)
		_beam.rotation = Vector3(-0.06, PI, 0)    # światło świeci wzdłuż -Z, auto patrzy w +Z
		add_child(_beam)
	if _tire_smoke == null:
		_tire_smoke = _make_particles(Color(0.85, 0.85, 0.85, 0.35), 40, 1.4, Vector3(0, 0.8, 0), 0.6, 2.6)
		_tire_smoke.position = Vector3(0, 0.0, _rear_z + 0.9)
		_tire_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_tire_smoke.emission_box_extents = Vector3(_half_w, 0.1, 0.2)
		_tire_smoke.emitting = false


func _update_player_fx(_delta: float) -> void:
	if _beam:
		_beam.visible = (Game.night > 0.25 or Game.rain > 0.5) and not _head_broken
	var spd := absf(forward_speed())
	var slipping := side_slip() > 3.2 or handbrake_on or (_throttle > 0.9 and spd < 7.0 and kind == "sports")
	if _tire_smoke:
		_tire_smoke.emitting = slipping and spd > 2.0 and Game.wetness < 0.6
	var skids = main.get("skids")
	if skids == null:
		return
	for i in _rear.size():
		var w := _rear[i]
		if not slipping or not w.is_in_contact():
			_skid_last[i] = null
			continue
		var cp := w.get_contact_point() + Vector3(0, 0.03, 0)
		if _skid_last[i] == null:
			_skid_last[i] = cp
		elif (cp - (_skid_last[i] as Vector3)).length() > 0.35:
			skids.add_segment(_skid_last[i], cp, 0.55 if Game.wetness < 0.5 else 0.25)
			_skid_last[i] = cp


# ---------- Tryb zombie: ostrzał i wraki ----------

## Trafienie pociskiem: dziury (małe wgniecenia), dym, a po zniszczeniu wybuch.
func shot(dmg: float, at: Vector3) -> void:
	if wrecked:
		return
	damage = minf(100.0, damage + dmg * 0.22)
	var ld: Vector3 = global_basis.inverse() * (at - global_position)
	if ld.length() > 0.1:
		_dent(ld, Vector3(ld.x, 0, ld.z).normalized(), 0.015)
	_update_damage_fx()
	if wrecked:
		var zm = main.get("zmode") if main else null
		if zm:
			zm.explode(global_position + Vector3(0, 0.6, 0), 7.0, 200.0)
		apply_central_impulse(Vector3(randf_range(-1, 1), 6.0, randf_range(-1, 1)) * mass * 0.9)
		apply_torque_impulse(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * mass * 2.0)


## Spalony wrak na starcie gry (bez wybuchu): ciemny lakier, zgaszone światła.
func wreck_silently() -> void:
	damage = 100.0
	wrecked = true
	if _mat:
		_mat.set_shader_parameter("head_on", 0.0)
		_mat.set_shader_parameter("tail_on", 0.0)
		_mat.set_shader_parameter("burnt", 1.0)
	set_meta("burnt", true)
