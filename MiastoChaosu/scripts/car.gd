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
}

static var _mesh_cache := {}
static var _head_shared: StandardMaterial3D
static var _broken_mat: StandardMaterial3D


## Wspólny materiał reflektorów – atmosfera rozjaśnia go nocą.
static func head_material() -> StandardMaterial3D:
	if _head_shared == null:
		_head_shared = StandardMaterial3D.new()
		_head_shared.albedo_color = Color(1.0, 0.96, 0.85)
		_head_shared.emission_enabled = true
		_head_shared.emission = Color(1.0, 0.96, 0.85)
		_head_shared.emission_energy_multiplier = 2.5
	return _head_shared


static func broken_material() -> StandardMaterial3D:
	if _broken_mat == null:
		_broken_mat = StandardMaterial3D.new()
		_broken_mat.albedo_color = Color(0.08, 0.08, 0.09)
		_broken_mat.roughness = 0.4
	return _broken_mat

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
var _tail_mat: StandardMaterial3D
var _siren_red: StandardMaterial3D
var _siren_blue: StandardMaterial3D
var _ray: RayCast3D

# Uszkodzenia.
var damage := 0.0               # 0..100
var wrecked := false
var _hit_cool := 0.0
var _spawn_guard := 0.6
var _dent_meshes: Array[MeshInstance3D] = []
var _head_boxes: Array[MeshInstance3D] = []
var _tail_boxes: Array[MeshInstance3D] = []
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
	center_of_mass = Vector3(0, 0.3, 0)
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

## Obrysy boczne nadwozia (z, y) w układzie auta; ziemia jest na y ≈ -0.1, środek kół na y ≈ 0.28.
static func _profiles(k: String) -> Dictionary:
	var a := MeshLib.arc
	match k:
		"hatch":
			var body := PackedVector2Array([Vector2(-2.02, 0.15), Vector2(-2.06, 0.55), Vector2(-2.0, 0.95), Vector2(0.85, 0.93), Vector2(1.65, 0.82), Vector2(2.0, 0.66), Vector2(2.06, 0.45), Vector2(2.02, 0.18), Vector2(1.72, 0.14)])
			body.append_array(a.call(Vector2(1.25, 0.28), 0.45, 0.0, PI, 8))
			body.append_array([Vector2(0.76, 0.14), Vector2(-0.76, 0.14)])
			body.append_array(a.call(Vector2(-1.25, 0.28), 0.45, 0.0, PI, 8))
			body.append(Vector2(-1.74, 0.14))
			return {"body": body, "w": 1.78, "taper": 0.06,
				"glass": PackedVector2Array([Vector2(-1.97, 0.93), Vector2(-1.76, 1.42), Vector2(0.2, 1.45), Vector2(0.86, 0.92)]), "gw": 1.66, "gt": 0.14,
				"roof": PackedVector2Array([Vector2(-1.79, 1.4), Vector2(0.22, 1.43), Vector2(0.17, 1.5), Vector2(-1.73, 1.48)]), "rw": 1.42,
				"front": 2.05, "rear": -2.06, "light_y": 0.7, "top": 1.5, "bottom": 0.14}
		"suv":
			var body := PackedVector2Array([Vector2(-2.32, 0.25), Vector2(-2.36, 0.65), Vector2(-2.3, 1.12), Vector2(1.05, 1.1), Vector2(2.05, 1.0), Vector2(2.36, 0.82), Vector2(2.38, 0.5), Vector2(2.32, 0.25), Vector2(1.97, 0.22)])
			body.append_array(a.call(Vector2(1.45, 0.28), 0.52, 0.0, PI, 8))
			body.append_array([Vector2(0.9, 0.22), Vector2(-0.9, 0.22)])
			body.append_array(a.call(Vector2(-1.45, 0.28), 0.52, 0.0, PI, 8))
			body.append(Vector2(-1.99, 0.22))
			return {"body": body, "w": 1.95, "taper": 0.06,
				"glass": PackedVector2Array([Vector2(-2.27, 1.1), Vector2(-2.18, 1.72), Vector2(0.4, 1.74), Vector2(1.06, 1.08)]), "gw": 1.86, "gt": 0.12,
				"roof": PackedVector2Array([Vector2(-2.22, 1.7), Vector2(0.42, 1.72), Vector2(0.37, 1.8), Vector2(-2.17, 1.78)]), "rw": 1.66,
				"front": 2.38, "rear": -2.36, "light_y": 0.86, "top": 1.8, "bottom": 0.22}
		"van":
			var body := PackedVector2Array([Vector2(-2.5, 0.22), Vector2(-2.52, 1.0), Vector2(-2.5, 2.1), Vector2(1.2, 2.12), Vector2(1.9, 1.35), Vector2(2.45, 1.0), Vector2(2.5, 0.6), Vector2(2.45, 0.22), Vector2(2.18, 0.18)])
			body.append_array(a.call(Vector2(1.7, 0.28), 0.48, 0.0, PI, 8))
			body.append_array([Vector2(1.2, 0.18), Vector2(-1.2, 0.18)])
			body.append_array(a.call(Vector2(-1.7, 0.28), 0.48, 0.0, PI, 8))
			body.append(Vector2(-2.2, 0.18))
			return {"body": body, "w": 2.0, "taper": 0.04,
				"glass": PackedVector2Array([Vector2(0.45, 1.3), Vector2(0.45, 1.95), Vector2(1.21, 2.02), Vector2(1.88, 1.36)]), "gw": 2.02, "gt": 0.04,
				"roof": PackedVector2Array(), "rw": 0.0,
				"front": 2.5, "rear": -2.52, "light_y": 0.8, "top": 2.12, "bottom": 0.18}
		"sports":
			var body := PackedVector2Array([Vector2(-2.18, 0.15), Vector2(-2.22, 0.5), Vector2(-2.1, 0.78), Vector2(-1.2, 0.82), Vector2(0.9, 0.8), Vector2(1.8, 0.62), Vector2(2.2, 0.45), Vector2(2.22, 0.25), Vector2(2.15, 0.15), Vector2(1.8, 0.13)])
			body.append_array(a.call(Vector2(1.35, 0.28), 0.44, 0.0, PI, 8))
			body.append_array([Vector2(0.9, 0.13), Vector2(-0.9, 0.13)])
			body.append_array(a.call(Vector2(-1.35, 0.28), 0.44, 0.0, PI, 8))
			body.append(Vector2(-1.8, 0.13))
			return {"body": body, "w": 1.9, "taper": 0.1,
				"glass": PackedVector2Array([Vector2(-1.4, 0.8), Vector2(-0.6, 1.15), Vector2(0.2, 1.17), Vector2(0.92, 0.78)]), "gw": 1.66, "gt": 0.2,
				"roof": PackedVector2Array([Vector2(-0.62, 1.13), Vector2(0.22, 1.15), Vector2(0.17, 1.2), Vector2(-0.57, 1.19)]), "rw": 1.28,
				"front": 2.22, "rear": -2.2, "light_y": 0.5, "top": 1.2, "bottom": 0.13}
		_:
			var body := PackedVector2Array([Vector2(-2.28, 0.15), Vector2(-2.33, 0.5), Vector2(-2.25, 0.86), Vector2(-2.0, 0.95), Vector2(-1.25, 0.98), Vector2(1.0, 0.95), Vector2(1.9, 0.86), Vector2(2.25, 0.72), Vector2(2.34, 0.5), Vector2(2.3, 0.18), Vector2(1.85, 0.14)])
			body.append_array(a.call(Vector2(1.35, 0.28), 0.45, 0.0, PI, 8))
			body.append_array([Vector2(0.86, 0.14), Vector2(-0.86, 0.14)])
			body.append_array(a.call(Vector2(-1.35, 0.28), 0.45, 0.0, PI, 8))
			body.append(Vector2(-1.85, 0.14))
			return {"body": body, "w": 1.84, "taper": 0.06,
				"glass": PackedVector2Array([Vector2(-1.25, 0.96), Vector2(-0.6, 1.4), Vector2(0.35, 1.42), Vector2(1.0, 0.94)]), "gw": 1.7, "gt": 0.14,
				"roof": PackedVector2Array([Vector2(-0.63, 1.38), Vector2(0.37, 1.4), Vector2(0.33, 1.47), Vector2(-0.58, 1.46)]), "rw": 1.44,
				"front": 2.34, "rear": -2.33, "light_y": 0.68, "top": 1.47, "bottom": 0.14}


static func _meshes(k: String) -> Dictionary:
	if _mesh_cache.has(k):
		return _mesh_cache[k]
	var p := _profiles(k)
	var out := {
		"body": MeshLib.extrude_profile(p["body"], p["w"], p["taper"]),
		"glass": MeshLib.extrude_profile(p["glass"], p["gw"], p["gt"]),
		"p": p,
	}
	if (p["roof"] as PackedVector2Array).size() > 0:
		out["roof"] = MeshLib.extrude_profile(p["roof"], p["rw"], 0.04)
	_mesh_cache[k] = out
	return out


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
	var meshes := _meshes(kind)
	var p: Dictionary = meshes["p"]
	var w: float = p["w"]
	var front: float = p["front"]
	var rear: float = p["rear"]
	var ly: float = p["light_y"]
	var top: float = p["top"]
	var bottom: float = p["bottom"]

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w, top - bottom - 0.05, front - rear)
	cs.shape = box
	cs.position = Vector3(0, (top + bottom) / 2.0 + 0.02, (front + rear) / 2.0)
	add_child(cs)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.96, 0.96, 0.98) if is_police else paint
	body_mat.metallic = 0.55
	body_mat.roughness = 0.22
	body_mat.metallic_specular = 0.7
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.06, 0.08, 0.11)
	glass.metallic = 0.9
	glass.roughness = 0.05
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.06, 0.07)
	dark.roughness = 0.6
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.75, 0.76, 0.78)
	chrome.metallic = 1.0
	chrome.roughness = 0.15
	var plate := StandardMaterial3D.new()
	plate.albedo_color = Color(0.92, 0.92, 0.9)

	_half_w = w / 2.0
	_front = front
	_rear_z = rear
	_hood = Vector3(0, ly + 0.25, front - 0.6)
	_dent_meshes.append(_mi(meshes["body"], body_mat))
	_dent_meshes.append(_mi(meshes["glass"], glass))
	if meshes.has("roof"):
		_dent_meshes.append(_mi(meshes["roof"], body_mat))

	# Cień pod autem (zastępuje okluzję otoczenia).
	var sh := PlaneMesh.new()
	sh.size = Vector2(w + 0.9, front - rear + 1.2)
	var shadow := _mi(sh, MeshLib.blob_shadow_material(), Vector3(0, -0.08, (front + rear) / 2.0))
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Przód: reflektory, grill, tablica, zderzak.
	var head := head_material()
	var hx := w / 2.0 - 0.32
	_head_boxes.append(_box(Vector3(0.42, 0.14, 0.06), Vector3(hx, ly, front - 0.04), head))
	_head_boxes.append(_box(Vector3(0.42, 0.14, 0.06), Vector3(-hx, ly, front - 0.04), head))
	_box(Vector3(w * 0.42, 0.16, 0.05), Vector3(0, ly - 0.08, front - 0.02), dark)
	_box(Vector3(0.5, 0.11, 0.03), Vector3(0, ly - 0.3, front + 0.02), plate)
	_box(Vector3(w + 0.04, 0.16, 0.18), Vector3(0, bottom + 0.14, front - 0.06), dark)
	# Tył: światła, tablica, zderzak.
	_tail_mat = _emissive(Color(0.95, 0.05, 0.05), 0.8)
	_tail_boxes.append(_box(Vector3(0.38, 0.13, 0.05), Vector3(hx, ly + 0.08, rear + 0.03), _tail_mat))
	_tail_boxes.append(_box(Vector3(0.38, 0.13, 0.05), Vector3(-hx, ly + 0.08, rear + 0.03), _tail_mat))
	_box(Vector3(0.5, 0.11, 0.03), Vector3(0, ly - 0.15, rear - 0.01), plate)
	_box(Vector3(w + 0.04, 0.16, 0.18), Vector3(0, bottom + 0.14, rear + 0.06), dark)
	# Lusterka i klamki.
	var glass_front: Vector2 = (p["glass"] as PackedVector2Array)[3]
	_box(Vector3(0.18, 0.1, 0.12), Vector3(w / 2.0 + 0.06, glass_front.y + 0.08, glass_front.x - 0.25), body_mat)
	_box(Vector3(0.18, 0.1, 0.12), Vector3(-w / 2.0 - 0.06, glass_front.y + 0.08, glass_front.x - 0.25), body_mat)
	# Słupek środkowy (B) – oddziela szyby drzwi.
	if kind != "van":
		var gp: PackedVector2Array = p["glass"]
		var bz := lerpf(gp[0].x, gp[3].x, 0.48)
		_box(Vector3(p["gw"] - p["gt"] * 0.6 + 0.02, 0.42, 0.09), Vector3(0, (gp[0].y + gp[1].y) / 2.0 + 0.02, bz), dark)

	if is_police:
		var navy := StandardMaterial3D.new()
		navy.albedo_color = Color(0.05, 0.12, 0.38)
		navy.metallic = 0.4
		navy.roughness = 0.3
		_box(Vector3(w + 0.02, 0.2, (front - rear) * 0.62), Vector3(0, 0.6, 0.0), navy)
		_box(Vector3(1.1, 0.1, 0.32), Vector3(0, top + 0.04, -0.1), dark)
		_siren_red = _emissive(Color(1, 0.1, 0.1), 0.3)
		_siren_blue = _emissive(Color(0.15, 0.3, 1), 0.3)
		_box(Vector3(0.5, 0.13, 0.26), Vector3(0.28, top + 0.15, -0.1), _siren_red)
		_box(Vector3(0.5, 0.13, 0.26), Vector3(-0.28, top + 0.15, -0.1), _siren_blue)
		for s in [-1.0, 1.0]:
			var lbl := Label3D.new()
			lbl.text = "POLICJA"
			lbl.font_size = 52
			lbl.pixel_size = 0.005
			lbl.modulate = Color(1, 1, 1)
			lbl.outline_size = 0
			lbl.position = Vector3(s * (w / 2.0 + 0.012), 0.6, -0.1)
			lbl.rotation.y = s * PI / 2.0
			add_child(lbl)
	if is_taxi:
		_box(Vector3(0.7, 0.2, 0.3), Vector3(0, top + 0.1, -0.1), _emissive(Color(1, 0.95, 0.7), 1.2))
		var tl := Label3D.new()
		tl.text = "TAXI"
		tl.font_size = 40
		tl.pixel_size = 0.004
		tl.modulate = Color(0.1, 0.1, 0.1)
		tl.position = Vector3(0, top + 0.1, 0.06)
		add_child(tl)
	if kind == "sports":
		_box(Vector3(w * 0.9, 0.05, 0.3), Vector3(0, 0.98, rear + 0.3), dark)
		_box(Vector3(0.06, 0.16, 0.12), Vector3(0.6, 0.88, rear + 0.3), dark)
		_box(Vector3(0.06, 0.16, 0.12), Vector3(-0.6, 0.88, rear + 0.3), dark)

	var tire := StandardMaterial3D.new()
	tire.albedo_color = Color(0.04, 0.04, 0.045)
	tire.roughness = 0.95
	var spec: Dictionary = SPECS[kind]
	var wz: float = spec["wz"]
	var track: float = spec["track"]
	for wspec in [[track, wz, true], [-track, wz, true], [track, -wz, false], [-track, -wz, false]]:
		var wh := VehicleWheel3D.new()
		wh.position = Vector3(wspec[0], 0.5, wspec[1])
		wh.wheel_radius = 0.38
		wh.wheel_rest_length = 0.3
		wh.suspension_travel = 0.28
		wh.suspension_stiffness = 30.0
		wh.suspension_max_force = 60000.0
		wh.damping_compression = 2.4
		wh.damping_relaxation = 2.9
		wh.wheel_friction_slip = 2.8
		wh.wheel_roll_influence = 0.12
		wh.use_as_steering = wspec[2]
		wh.use_as_traction = not wspec[2]
		add_child(wh)
		var tm := CylinderMesh.new()
		tm.top_radius = 0.38
		tm.bottom_radius = 0.38
		tm.height = 0.25
		tm.radial_segments = 20
		var tmi := MeshInstance3D.new()
		tmi.mesh = tm
		tmi.material_override = tire
		tmi.rotation.z = PI / 2.0
		wh.add_child(tmi)
		var rim := CylinderMesh.new()
		rim.top_radius = 0.24
		rim.bottom_radius = 0.24
		rim.height = 0.26
		rim.radial_segments = 16
		var rmi := MeshInstance3D.new()
		rmi.mesh = rim
		rmi.material_override = chrome
		rmi.rotation.z = PI / 2.0
		rmi.visibility_range_end = 70.0
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wh.add_child(rmi)
		for sp in 5:
			var spoke := BoxMesh.new()
			spoke.size = Vector3(0.27, 0.05, 0.4)
			var smi := MeshInstance3D.new()
			smi.mesh = spoke
			smi.material_override = dark
			smi.rotation.x = sp * TAU / 5.0
			smi.visibility_range_end = 30.0
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wh.add_child(smi)
		_wheels.append(wh)
		if not wspec[2]:
			_rear.append(wh)

	_ray = RayCast3D.new()
	_ray.position = Vector3(0, 0.8, front + 0.1)
	_ray.target_position = Vector3(0, 0, 10.0)
	_ray.collision_mask = 2 | 4 | 8     # gracz, auta i piesi na przejściu
	_ray.collide_with_areas = true
	_ray.enabled = false
	add_child(_ray)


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
	if not _tail_boxes.is_empty() and _tail_boxes[0].material_override == _tail_mat:
		_tail_mat.emission_energy_multiplier = 5.0 if _braking else 0.8 + 2.2 * Game.night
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
		_break_lights(_head_boxes)
		_head_broken = true
	if amount > 10.0 and ld.z < -0.55:
		_break_lights(_tail_boxes)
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


func _break_lights(boxes: Array[MeshInstance3D]) -> void:
	for b in boxes:
		b.material_override = broken_material()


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
