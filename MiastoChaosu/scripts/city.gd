extends Node3D
## Proceduralne miasto: siatka ulic, kwartały z budynkami, parki, latarnie
## oraz graf skrzyżowań (AStar2D), po którym jeżdżą auta AI i policja.

const N := 6                 # liczba kwartałów w każdym kierunku
const BLOCK := 40.0          # bok kwartału (m)
const ROAD := 14.0           # szerokość ulicy (m) – pas ruchu + pas postojowy w każdą stronę
const P := BLOCK + ROAD      # odstęp między osiami ulic
const LANE := 3.0            # odległość środka pasa od osi ulicy
const CURB := 0.2            # wysokość chodnika
const PARK_LANE := 5.7       # odległość parkujących aut od osi ulicy
const LIGHT_CYCLE := 24.0    # pełny cykl sygnalizacji (s)

const BUILDING_SHADER := preload("res://shaders/building.gdshader")
const ASPHALT_SHADER := preload("res://shaders/asphalt.gdshader")
const SIDEWALK_SHADER := preload("res://shaders/sidewalk.gdshader")
const TEX := "res://assets/textures/"
const GRASS_SHADER := preload("res://shaders/grass.gdshader")

var half := N * P / 2.0
var astar := AStar2D.new()
var parks: Array[Vector2i] = [Vector2i(2, 2), Vector2i(4, 4), Vector2i(0, 5)]
var rng := RandomNumberGenerator.new()

var _mat_cache := {}
var _building_mats: Array[ShaderMaterial] = []
var _static: StaticBody3D
var _tower_mats: Array[ShaderMaterial] = []
var _grass_mat: ShaderMaterial
var _sidewalk_mat: ShaderMaterial
var _light_time := 0.0
var _light_mats := {}          # "ns0".."ew2" → materiał lampy sygnalizatora
var _light_shown := [-1, -1]
var parking_spots: Array[Transform3D] = []
var lamp_heads: PackedVector3Array = []
var lamp_mat: StandardMaterial3D


func build(seed_value: int = 1337) -> void:
	rng.seed = seed_value
	_static = StaticBody3D.new()
	_static.name = "CityCollision"
	_static.collision_layer = 1
	_static.collision_mask = 0
	add_child(_static)
	_make_building_materials()
	_build_ground()
	for bx in N:
		for by in N:
			_build_block(Vector2i(bx, by))
	_build_road_markings()
	_build_traffic_lights()
	_build_street_furniture()
	_build_walls()
	_build_graph()
	rng.randomize()


func _process(delta: float) -> void:
	_light_time = fmod(_light_time + delta, LIGHT_CYCLE)
	var ns := light_state(true)
	var ew := light_state(false)
	if ns != _light_shown[0] or ew != _light_shown[1]:
		_light_shown = [ns, ew]
		_show_lights("ns", ns)
		_show_lights("ew", ew)


## Ile sekund zostało do końca czerwonego dla danej osi (0, gdy nie jest czerwone).
func red_remaining(axis_ns: bool) -> float:
	if light_state(axis_ns) != 2:
		return 0.0
	var t := _light_time if axis_ns else fmod(_light_time + LIGHT_CYCLE / 2.0, LIGHT_CYCLE)
	return LIGHT_CYCLE - t


## Czy punkt leży na jezdni (a nie na chodniku).
func on_road(p: Vector3) -> bool:
	var rx := fposmod(p.x + half, P)
	var rz := fposmod(p.z + half, P)
	return minf(rx, P - rx) < ROAD / 2.0 or minf(rz, P - rz) < ROAD / 2.0


func block_of(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x + half) / P), floori((p.z + half) / P))


## Stan świateł dla ruchu wzdłuż osi Z (ns = true) lub X: 0 zielone, 1 żółte, 2 czerwone.
## Wszystkie skrzyżowania działają w jednym cyklu, z krótką fazą „wszystkie czerwone”.
func light_state(axis_ns: bool) -> int:
	var t := _light_time if axis_ns else fmod(_light_time + LIGHT_CYCLE / 2.0, LIGHT_CYCLE)
	if t < 9.0:
		return 0
	if t < 11.5:
		return 1
	return 2


func _show_lights(axis: String, state: int) -> void:
	for i in 3:
		var m: StandardMaterial3D = _light_mats[axis + str(i)]
		var on := (i == state)
		m.emission_energy_multiplier = 6.0 if on else 0.0
		m.albedo_color = m.emission * (1.0 if on else 0.18)


# ---------- Geometria pomocnicza ----------

func road_coord(i: int) -> float:
	return i * P - half


func node_pos(n: Vector2i) -> Vector3:
	return Vector3(road_coord(n.x), 0.0, road_coord(n.y))


func block_center(b: Vector2i) -> Vector3:
	return Vector3(road_coord(b.x) + P / 2.0, 0.0, road_coord(b.y) + P / 2.0)


func nearest_node(p: Vector3) -> Vector2i:
	return Vector2i(clampi(roundi((p.x + half) / P), 0, N), clampi(roundi((p.z + half) / P), 0, N))


func node_id(n: Vector2i) -> int:
	return n.x * (N + 1) + n.y


@warning_ignore("integer_division")
func id_to_node(id: int) -> Vector2i:
	return Vector2i(id / (N + 1), id % (N + 1))


func neighbors(n: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var m: Vector2i = n + d
		if m.x >= 0 and m.x <= N and m.y >= 0 and m.y <= N:
			out.append(m)
	return out


func find_path(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for id in astar.get_id_path(node_id(a), node_id(b)):
		out.append(id_to_node(id))
	return out


## Punkt na prawym pasie odcinka a→b (t = 0..1).
func lane_point(a: Vector2i, b: Vector2i, t: float) -> Vector3:
	var pa := node_pos(a)
	var pb := node_pos(b)
	var d := (pb - pa).normalized()
	return pa.lerp(pb, t) + d.cross(Vector3.UP) * LANE


func random_node() -> Vector2i:
	return Vector2i(rng.randi_range(0, N), rng.randi_range(0, N))


func random_segment() -> Array[Vector2i]:
	var a := random_node()
	var ns := neighbors(a)
	return [a, ns[rng.randi() % ns.size()]]


func random_road_spot() -> Vector3:
	var s := random_segment()
	return lane_point(s[0], s[1], rng.randf_range(0.25, 0.75))


func random_block() -> Vector2i:
	return Vector2i(rng.randi_range(0, N - 1), rng.randi_range(0, N - 1))


func is_park(b: Vector2i) -> bool:
	return b in parks


## Prostokąt chodnika wokół kwartału (4 narożniki).
func block_ring(b: Vector2i, inset: float = 2.2) -> Array[Vector3]:
	var c := block_center(b)
	var h := BLOCK / 2.0 - inset
	return [c + Vector3(-h, CURB, -h), c + Vector3(h, CURB, -h), c + Vector3(h, CURB, h), c + Vector3(-h, CURB, h)]


func random_sidewalk_spot() -> Vector3:
	var ring := block_ring(random_block())
	var i := rng.randi() % 4
	return ring[i].lerp(ring[(i + 1) % 4], rng.randf())


func mat(color: Color, rough: float = 0.85, emission: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%s|%.2f" % [color.to_html(), rough, emission.to_html(), energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	_mat_cache[key] = m
	return m


func _add_mesh(mesh: Mesh, pos: Vector3, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	add_child(mi)
	return mi


func _add_box(size: Vector3, pos: Vector3, material: Material, collide: bool = true) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := _add_mesh(bm, pos, material)
	if collide:
		_add_collider_box(size, pos)
	return mi


func _add_collider_box(size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	_static.add_child(cs)


func _add_collider_cylinder(radius: float, height: float, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position = pos
	_static.add_child(cs)


func _multimesh(mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	add_child(mmi)


# ---------- Budowa świata ----------

func _make_building_materials() -> void:
	# [styl, kolor ściany, kolor detali]; style: 0 tynk, 1 cegła, 2 beton, 3 szkło
	var looks := [
		[1, Color(0.55, 0.27, 0.2), Color(0.86, 0.82, 0.74)],
		[1, Color(0.47, 0.25, 0.19), Color(0.9, 0.88, 0.82)],
		[1, Color(0.62, 0.4, 0.3), Color(0.32, 0.3, 0.28)],
		[0, Color(0.86, 0.8, 0.68), Color(0.96, 0.95, 0.92)],
		[0, Color(0.74, 0.78, 0.8), Color(0.95, 0.95, 0.95)],
		[0, Color(0.88, 0.72, 0.55), Color(0.97, 0.94, 0.88)],
		[0, Color(0.68, 0.74, 0.62), Color(0.94, 0.94, 0.9)],
		[2, Color(0.6, 0.6, 0.58), Color(0.3, 0.32, 0.34)],
		[2, Color(0.5, 0.5, 0.5), Color(0.78, 0.78, 0.76)],
	]
	for i in looks.size():
		_building_mats.append(_building_mat(looks[i][0], looks[i][1], looks[i][2], i))
	var towers := [
		[3, Color(0.4, 0.45, 0.5), Color(0.55, 0.58, 0.6)],
		[3, Color(0.3, 0.36, 0.4), Color(0.2, 0.22, 0.24)],
		[3, Color(0.45, 0.42, 0.38), Color(0.7, 0.65, 0.55)],
		[2, Color(0.66, 0.65, 0.62), Color(0.35, 0.37, 0.4)],
	]
	for i in towers.size():
		_tower_mats.append(_building_mat(towers[i][0], towers[i][1], towers[i][2], 20 + i))
	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = GRASS_SHADER
	_sidewalk_mat = ShaderMaterial.new()
	_sidewalk_mat.shader = SIDEWALK_SHADER
	_sidewalk_mat.set_shader_parameter("tex_color", load(TEX + "concrete_color.jpg"))
	_sidewalk_mat.set_shader_parameter("tex_normal", load(TEX + "concrete_normal.jpg"))


func _building_mat(style: int, base: Color, trim: Color, i: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = BUILDING_SHADER
	m.set_shader_parameter("style", style)
	m.set_shader_parameter("base_color", base)
	m.set_shader_parameter("trim_color", trim)
	m.set_shader_parameter("lit_ratio", rng.randf_range(0.18, 0.45))
	m.set_shader_parameter("seed", float(i) * 13.7)
	m.set_shader_parameter("win_w", 3.0 if style != 3 else 1.6)
	m.set_shader_parameter("floor_h", 3.3 if style != 3 else 3.6)
	# Zdjęciowe faktury ścian (ambientCG, CC0): tynk, cegła, beton.
	var tex_name: String = ["plaster", "brick", "concrete", "concrete"][style]
	m.set_shader_parameter("wall_color", load(TEX + tex_name + "_color.jpg"))
	m.set_shader_parameter("wall_normal", load(TEX + tex_name + "_normal.jpg"))
	m.set_shader_parameter("roof_color", load(TEX + "concrete_color.jpg"))
	return m


func _build_ground() -> void:
	var ext := N * P + ROAD
	var am := ShaderMaterial.new()
	am.shader = ASPHALT_SHADER
	am.set_shader_parameter("road_pitch", P)
	am.set_shader_parameter("half_size", half)
	am.set_shader_parameter("lane", LANE)
	am.set_shader_parameter("tex_color", load(TEX + "asphalt_color.jpg"))
	am.set_shader_parameter("tex_normal", load(TEX + "asphalt_normal.jpg"))
	am.set_shader_parameter("tex_rough", load(TEX + "asphalt_roughness.jpg"))
	# Jezdnia w kafelkach: każdy dostaje światła latarni ze swojej okolicy
	# (renderer Compatibility ogranicza liczbę świateł na obiekt).
	var tiles := N + 1
	var ts := ext / tiles
	var asphalt := PlaneMesh.new()
	asphalt.size = Vector2(ts, ts)
	for i in tiles:
		for j in tiles:
			_add_mesh(asphalt, Vector3(-ext / 2.0 + ts * (i + 0.5), 0.0, -ext / 2.0 + ts * (j + 0.5)), am)
	var grass := PlaneMesh.new()
	grass.size = Vector2(ext + 600.0, ext + 600.0)
	_add_mesh(grass, Vector3(0, -0.05, 0), _grass_mat)
	_add_collider_box(Vector3(ext + 600.0, 2.0, ext + 600.0), Vector3(0, -1.0, 0))


func _build_block(b: Vector2i) -> void:
	var c := block_center(b)
	_add_box(Vector3(BLOCK, CURB, BLOCK), c + Vector3(0, CURB / 2.0, 0), _sidewalk_mat)
	if is_park(b):
		_build_park(c)
		return
	var inner := BLOCK - 6.0
	if rng.randf() < 0.22:
		var s := rng.randf_range(0.72, 0.92)
		_building(c, Vector2(inner * s, inner * s), true)
	else:
		var ls := (inner - 1.0) / 2.0
		for ix in 2:
			for iz in 2:
				var off := Vector3((ix - 0.5) * (ls + 1.0), 0, (iz - 0.5) * (ls + 1.0))
				var fp := Vector2(ls - rng.randf_range(0.0, 2.5), ls - rng.randf_range(0.0, 2.5))
				# Budynek przesunięty do linii zabudowy (pierzeja przy ulicy).
				off.x += signf(off.x) * (ls - fp.x) / 2.0
				off.z += signf(off.z) * (ls - fp.y) / 2.0
				_building(c + off, fp, false)


func _building(pos: Vector3, fp: Vector2, tower: bool) -> void:
	var center_factor := 1.0 - clampf(Vector2(pos.x, pos.z).length() / (half * 1.2), 0.0, 1.0)
	var floors := rng.randi_range(3, 6) + int(center_factor * rng.randf_range(2.0, 12.0))
	var m: ShaderMaterial
	if tower:
		floors += rng.randi_range(6, 12)
		m = _tower_mats[rng.randi() % _tower_mats.size()]
	else:
		m = _building_mats[rng.randi() % _building_mats.size()]
	var h := 4.4 + floors * 3.3
	_add_box(Vector3(fp.x, h, fp.y), pos + Vector3(0, CURB + h / 2.0, 0), m)
	var top := CURB + h
	var trim_col: Color = m.get_shader_parameter("trim_color")
	# Attyka / gzyms wieńczący.
	_add_box(Vector3(fp.x + 0.5, 0.7, fp.y + 0.5), pos + Vector3(0, top + 0.35, 0), mat(trim_col.darkened(0.15), 0.8), false)
	# Uskoki wieżowca: coraz węższe kondygnacje.
	if tower:
		var sz := fp
		var tiers := rng.randi_range(1, 2)
		for t in tiers:
			sz *= rng.randf_range(0.62, 0.78)
			var th := rng.randf_range(8.0, 20.0)
			_add_box(Vector3(sz.x, th, sz.y), pos + Vector3(0, top + th / 2.0, 0), m)
			top += th
			_add_box(Vector3(sz.x + 0.4, 0.6, sz.y + 0.4), pos + Vector3(0, top + 0.3, 0), mat(trim_col.darkened(0.2), 0.8), false)
		var ant := CylinderMesh.new()
		ant.top_radius = 0.08
		ant.bottom_radius = 0.15
		ant.height = 10.0
		_add_mesh(ant, pos + Vector3(0, top + 5.6, 0), mat(Color(0.3, 0.3, 0.3)))
		var blink := SphereMesh.new()
		blink.radius = 0.35
		blink.height = 0.7
		_add_mesh(blink, pos + Vector3(0, top + 10.8, 0), mat(Color.RED, 0.5, Color.RED, 4.0))
	# Urządzenia na dachu: klimatyzatory, wyjście na dach, zbiornik.
	var roof_items := rng.randi_range(1, 3)
	for i in roof_items:
		var off := Vector3(rng.randf_range(-fp.x / 4.0, fp.x / 4.0), 0, rng.randf_range(-fp.y / 4.0, fp.y / 4.0))
		var s := Vector3(rng.randf_range(1.5, 3.5), rng.randf_range(1.0, 2.6), rng.randf_range(1.5, 3.0))
		if tower:
			off *= 0.4
		_add_box(s, pos + off + Vector3(0, CURB + h + 0.7 + s.y / 2.0, 0), mat(Color(0.5, 0.5, 0.52), 0.6), false)


func _build_park(c: Vector3) -> void:
	_add_box(Vector3(BLOCK - 4.0, 0.06, BLOCK - 4.0), c + Vector3(0, CURB + 0.03, 0), _grass_mat, false)
	# Alejki.
	var path_mat := mat(Color(0.66, 0.6, 0.5), 0.95)
	_add_box(Vector3(BLOCK - 4.0, 0.08, 2.4), c + Vector3(0, CURB + 0.04, 0), path_mat, false)
	_add_box(Vector3(2.4, 0.08, BLOCK - 4.0), c + Vector3(0, CURB + 0.04, 0), path_mat, false)
	var fm := CylinderMesh.new()
	fm.top_radius = 4.0
	fm.bottom_radius = 4.3
	fm.height = 0.8
	_add_mesh(fm, c + Vector3(0, CURB + 0.4, 0), mat(Color(0.62, 0.62, 0.64)))
	var water := CylinderMesh.new()
	water.top_radius = 3.6
	water.bottom_radius = 3.6
	water.height = 0.1
	_add_mesh(water, c + Vector3(0, CURB + 0.82, 0), mat(Color(0.2, 0.42, 0.6), 0.02, Color(0.05, 0.15, 0.3), 0.4))
	var jet := CylinderMesh.new()
	jet.top_radius = 0.05
	jet.bottom_radius = 0.35
	jet.height = 2.2
	var jm := mat(Color(0.85, 0.92, 1.0), 0.1)
	_add_mesh(jet, c + Vector3(0, CURB + 1.9, 0), jm)
	_add_collider_cylinder(4.3, 0.8, c + Vector3(0, CURB + 0.4, 0))
	var placed := 0
	var tries := 0
	while placed < 14 and tries < 120:
		tries += 1
		var p := c + Vector3(rng.randf_range(-15.0, 15.0), 0, rng.randf_range(-15.0, 15.0))
		if Vector2(p.x - c.x, p.z - c.z).length() < 7.0 or absf(p.x - c.x) < 2.2 or absf(p.z - c.z) < 2.2:
			continue
		_tree_specs.append([p + Vector3(0, CURB, 0), rng.randf_range(0.9, 1.3)])
		placed += 1
	for k in 4:
		var a := k * PI / 2.0
		var bp := c + Vector3(cos(a), 0, sin(a)) * 6.5 + Vector3(sin(a), 0, -cos(a)) * 2.2
		_bench_specs.append(Transform3D(Basis(Vector3.UP, -a + PI / 2.0), bp + Vector3(0, CURB, 0)))


var _tree_specs: Array = []
var _bench_specs: Array[Transform3D] = []


func _near_intersection(t: float, margin: float) -> bool:
	for k in N + 1:
		if absf(t - road_coord(k)) < ROAD / 2.0 + margin:
			return true
	return false


func _build_road_markings() -> void:
	var dash := BoxMesh.new()
	dash.size = Vector3(0.15, 0.02, 3.0)
	var dashes: Array[Transform3D] = []
	var start := -half - ROAD / 2.0
	var end := half + ROAD / 2.0
	var rot := Basis(Vector3.UP, PI / 2.0)
	for i in N + 1:
		var line := road_coord(i)
		var t := start + 2.0
		while t < end - 2.0:
			if not _near_intersection(t, 4.5):
				dashes.append(Transform3D(Basis(), Vector3(line, 0.015, t)))
				dashes.append(Transform3D(rot, Vector3(t, 0.015, line)))
			t += 9.0
		# Linie krawędziowe pasa postojowego (ciągłe odcinki między skrzyżowaniami).
	_multimesh(dash, mat(Color(0.93, 0.93, 0.9), 0.6), dashes)

	var edge := BoxMesh.new()
	edge.size = Vector3(0.12, 0.02, BLOCK - 9.0)
	var edges: Array[Transform3D] = []
	for i in N + 1:
		var line := road_coord(i)
		for b in N:
			var mid := road_coord(b) + P / 2.0
			for sd in [-1.0, 1.0]:
				edges.append(Transform3D(Basis(), Vector3(line + sd * 4.6, 0.015, mid)))
				edges.append(Transform3D(rot, Vector3(mid, 0.015, line + sd * 4.6)))
	_multimesh(edge, mat(Color(0.85, 0.85, 0.82), 0.6), edges)

	# Przejścia dla pieszych i linie zatrzymania przy skrzyżowaniach.
	var stripe := BoxMesh.new()
	stripe.size = Vector3(0.5, 0.02, 2.8)
	var stripes: Array[Transform3D] = []
	var stop := BoxMesh.new()
	stop.size = Vector3(ROAD / 2.0 - 0.4, 0.02, 0.4)
	var stops: Array[Transform3D] = []
	for i in N + 1:
		for j in N + 1:
			var n := Vector2i(i, j)
			var c := node_pos(n)
			for m in neighbors(n):
				var d := (node_pos(m) - c).normalized()
				var side := d.cross(Vector3.UP)
				var bs := Basis() if absf(d.z) > 0.5 else rot
				var mid := c + d * (ROAD / 2.0 + 1.7)
				var s := -ROAD / 2.0 + 0.6
				while s <= ROAD / 2.0 - 0.5:
					stripes.append(Transform3D(bs, mid + side * s + Vector3(0, 0.016, 0)))
					s += 1.0
				# Linia zatrzymania na pasie wjazdowym (lewa strona patrząc od skrzyżowania).
				var sbs := rot if absf(d.z) > 0.5 else Basis()
				stops.append(Transform3D(sbs, c + d * (ROAD / 2.0 + 3.6) - side * (ROAD / 4.0) + Vector3(0, 0.016, 0)))
	_multimesh(stripe, mat(Color(0.92, 0.92, 0.9), 0.6), stripes)
	_multimesh(stop, mat(Color(0.92, 0.92, 0.9), 0.6), stops)


func _build_traffic_lights() -> void:
	for axis in ["ns", "ew"]:
		var cols := [Color(0.1, 1.0, 0.35), Color(1.0, 0.7, 0.05), Color(1.0, 0.08, 0.05)]
		for i in 3:
			var m := StandardMaterial3D.new()
			m.emission_enabled = true
			m.emission = cols[i]
			m.albedo_color = cols[i] * 0.18
			m.roughness = 0.3
			_light_mats[axis + str(i)] = m
	var pole := CylinderMesh.new()
	pole.top_radius = 0.1
	pole.bottom_radius = 0.13
	pole.height = 5.6
	pole.radial_segments = 10
	var arm := CylinderMesh.new()
	arm.top_radius = 0.06
	arm.bottom_radius = 0.08
	arm.height = 5.2
	arm.radial_segments = 8
	var head := BoxMesh.new()
	head.size = Vector3(0.38, 1.05, 0.3)
	var lamp := SphereMesh.new()
	lamp.radius = 0.12
	lamp.height = 0.24
	lamp.radial_segments = 10
	lamp.rings = 5
	var poles: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var lamps := {}
	for k in _light_mats:
		lamps[k] = [] as Array[Transform3D]
	for i in N + 1:
		for j in N + 1:
			var n := Vector2i(i, j)
			var c := node_pos(n)
			for m in neighbors(n):
				var dir := (c - node_pos(m)).normalized()    # kierunek jazdy w stronę skrzyżowania
				var right := dir.cross(Vector3.UP)
				var base := c - dir * (ROAD / 2.0 + 0.9) + right * (ROAD / 2.0 + 0.9)
				poles.append(Transform3D(Basis(), base + Vector3(0, CURB + 2.8, 0)))
				_add_collider_cylinder(0.15, 5.6, base + Vector3(0, CURB + 2.8, 0))
				# Wysięgnik nad jezdnię.
				var arm_mid := base - right * 2.55 + Vector3(0, CURB + 5.4, 0)
				var arm_basis := Basis(Vector3.FORWARD if absf(right.x) > 0.5 else Vector3.RIGHT, PI / 2.0)
				arms.append(Transform3D(arm_basis, arm_mid))
				var hp := base - right * (ROAD / 2.0 + 0.9 - LANE) + Vector3(0, CURB + 4.75, 0)
				var hb := Basis() if absf(dir.z) > 0.5 else Basis(Vector3.UP, PI / 2.0)
				heads.append(Transform3D(hb, hp))
				var axis := "ns" if absf(dir.z) > 0.5 else "ew"
				for s in 3:
					var lp := hp - dir * 0.16 + Vector3(0, 0.32 - s * 0.32, 0)
					(lamps[axis + str(s)] as Array[Transform3D]).append(Transform3D(Basis(), lp))
				# Mniejszy sygnalizator na słupie (dla stojących przy linii).
				var hp2 := base + Vector3(0, CURB + 2.9, 0) - dir * 0.2
				heads.append(Transform3D(hb.scaled(Vector3(0.8, 0.8, 0.8)), hp2))
				for s in 3:
					var lp2 := hp2 - dir * 0.13 + Vector3(0, 0.26 - s * 0.26, 0)
					(lamps[axis + str(s)] as Array[Transform3D]).append(Transform3D(Basis().scaled(Vector3(0.8, 0.8, 0.8)), lp2))
	var metal := mat(Color(0.16, 0.17, 0.18), 0.45)
	_multimesh(pole, metal, poles)
	_multimesh(arm, metal, arms)
	_multimesh(head, mat(Color(0.08, 0.08, 0.08), 0.5), heads)
	for k in lamps:
		_multimesh(lamp, _light_mats[k], lamps[k])
	_light_shown = [-1, -1]


func _build_street_furniture() -> void:
	# Latarnie w połowie każdego boku kwartału, z wysięgnikiem nad jezdnię.
	var pole := CylinderMesh.new()
	pole.top_radius = 0.07
	pole.bottom_radius = 0.12
	pole.height = 7.0
	pole.radial_segments = 8
	var arm := BoxMesh.new()
	arm.size = Vector3(0.1, 0.1, 1.6)
	var lamp_head := BoxMesh.new()
	lamp_head.size = Vector3(0.36, 0.14, 0.75)
	var poles: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	var lheads: Array[Transform3D] = []
	var tree_mid: Array = []
	var benches: Array[Transform3D] = _bench_specs.duplicate()
	var bins: Array[Transform3D] = []
	var hydrants: Array[Transform3D] = []
	for bx in N:
		for by in N:
			var b := Vector2i(bx, by)
			var ring := block_ring(b, 0.55)
			var park := is_park(b)
			for k in 4:
				var a := ring[k]
				var e := ring[(k + 1) % 4]
				var along := (e - a).normalized()
				var out := Vector3.UP.cross(along)    # na zewnątrz kwartału (w stronę jezdni)
				var ab := Basis.looking_at(out, Vector3.UP)
				for lt in [0.25, 0.75]:
					var lp := a.lerp(e, lt)
					poles.append(Transform3D(Basis(), lp + Vector3(0, 3.5, 0)))
					_add_collider_cylinder(0.14, 7.0, lp + Vector3(0, 3.5, 0))
					arms.append(Transform3D(ab, lp + out * 0.75 + Vector3(0, 6.95, 0)))
					lheads.append(Transform3D(ab, lp + out * 1.45 + Vector3(0, 6.88, 0)))
					lamp_heads.append(lp + out * 1.45 + Vector3(0, 6.6, 0))
				# Drzewa przy krawężniku.
				for t in [0.08, 0.5, 0.92]:
					var tp := a.lerp(e, t) + out * -0.35
					tree_mid.append([tp, rng.randf_range(0.75, 1.0)])
				if park:
					continue
				var sub := a - out * 0.75
				var sub_e := e - out * 0.75
				if rng.randf() < 0.55:
					benches.append(Transform3D(Basis.looking_at(out, Vector3.UP), sub.lerp(sub_e, 0.36)))
				if rng.randf() < 0.6:
					bins.append(Transform3D(Basis(), a.lerp(e, 0.4) - out * 0.1))
				if rng.randf() < 0.35:
					hydrants.append(Transform3D(Basis(), a.lerp(e, 0.64) + out * 0.1))
	_multimesh(pole, mat(Color(0.2, 0.22, 0.24), 0.5), poles)
	_multimesh(arm, mat(Color(0.2, 0.22, 0.24), 0.5), arms)
	lamp_mat = StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1, 0.92, 0.75)
	lamp_mat.roughness = 0.3
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.82, 0.55)
	lamp_mat.emission_energy_multiplier = 1.0
	_multimesh(lamp_head, lamp_mat, lheads)
	_build_trees(_tree_specs + tree_mid)
	_build_benches(benches)
	_build_small_props(bins, hydrants)


func _build_trees(specs: Array) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.14
	trunk.bottom_radius = 0.22
	trunk.height = 3.2
	trunk.radial_segments = 7
	var crown := SphereMesh.new()
	crown.radius = 1.0
	crown.height = 2.0
	crown.radial_segments = 9
	crown.rings = 6
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var crown_cols: Array[Color] = []
	for sp in specs:
		var p: Vector3 = sp[0]
		var sc: float = sp[1]
		trunks.append(Transform3D(Basis().scaled(Vector3(sc, sc, sc)), p + Vector3(0, 1.6 * sc, 0)))
		_add_collider_cylinder(0.25, 3.0, p + Vector3(0, 1.5, 0))
		var g := rng.randf_range(-0.05, 0.08)
		var blobs := 4
		for i in blobs:
			var a := rng.randf() * TAU
			var r := rng.randf_range(1.1, 1.7) * sc
			var off := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.3, 0.9) * sc
			off.y = (3.3 + rng.randf_range(0.0, 1.4)) * sc
			if i == 0:
				off = Vector3(0, 4.0 * sc, 0)
				r = 1.8 * sc
			var bs := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, r * rng.randf_range(0.75, 0.95), r))
			crowns.append(Transform3D(bs, p + off))
			var shade := rng.randf_range(-0.03, 0.03)
			crown_cols.append(Color(0.17 + g + shade, 0.36 + g + shade, 0.12 + shade * 0.5))
	_multimesh(trunk, mat(Color(0.3, 0.22, 0.15), 0.95), trunks)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = crown
	mm.instance_count = crowns.size()
	for i in crowns.size():
		mm.set_instance_transform(i, crowns[i])
		mm.set_instance_color(i, crown_cols[i])
	var cm := StandardMaterial3D.new()
	cm.vertex_color_use_as_albedo = true
	cm.roughness = 0.95
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = cm
	add_child(mmi)


func _build_benches(xf: Array[Transform3D]) -> void:
	# Ławka: siedzisko i oparcie z desek, metalowe nogi. Przód = -Z lokalnie.
	var seat := BoxMesh.new()
	seat.size = Vector3(1.8, 0.07, 0.45)
	var back := BoxMesh.new()
	back.size = Vector3(1.8, 0.4, 0.06)
	var leg := BoxMesh.new()
	leg.size = Vector3(0.06, 0.45, 0.5)
	var seats: Array[Transform3D] = []
	var backs: Array[Transform3D] = []
	var legs: Array[Transform3D] = []
	for t in xf:
		seats.append(t * Transform3D(Basis(), Vector3(0, 0.45, 0)))
		backs.append(t * Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(0, 0.75, 0.22)))
		for sx in [-0.75, 0.75]:
			legs.append(t * Transform3D(Basis(), Vector3(sx, 0.22, 0.02)))
		var gp := t.origin + t.basis * Vector3(0, 0.45, 0)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(1.8, 0.9, 0.5)
		cs.shape = sh
		cs.transform = Transform3D(t.basis, gp)
		_static.add_child(cs)
	var wood := mat(Color(0.45, 0.3, 0.18), 0.85)
	_multimesh(seat, wood, seats)
	_multimesh(back, wood, backs)
	_multimesh(leg, mat(Color(0.12, 0.13, 0.14), 0.5), legs)


func _build_small_props(bins: Array[Transform3D], hydrants: Array[Transform3D]) -> void:
	var bin_mesh := CylinderMesh.new()
	bin_mesh.top_radius = 0.28
	bin_mesh.bottom_radius = 0.24
	bin_mesh.height = 0.9
	bin_mesh.radial_segments = 10
	var bt: Array[Transform3D] = []
	for t in bins:
		bt.append(Transform3D(Basis(), t.origin + Vector3(0, 0.45, 0)))
		_add_collider_cylinder(0.28, 0.9, t.origin + Vector3(0, 0.45, 0))
	_multimesh(bin_mesh, mat(Color(0.18, 0.3, 0.22), 0.6), bt)
	var hyd := CylinderMesh.new()
	hyd.top_radius = 0.12
	hyd.bottom_radius = 0.15
	hyd.height = 0.7
	hyd.radial_segments = 8
	var cap := SphereMesh.new()
	cap.radius = 0.14
	cap.height = 0.2
	var nozzle := CylinderMesh.new()
	nozzle.top_radius = 0.06
	nozzle.bottom_radius = 0.06
	nozzle.height = 0.42
	var ht: Array[Transform3D] = []
	var ct: Array[Transform3D] = []
	var nt: Array[Transform3D] = []
	for t in hydrants:
		ht.append(Transform3D(Basis(), t.origin + Vector3(0, 0.35, 0)))
		ct.append(Transform3D(Basis(), t.origin + Vector3(0, 0.72, 0)))
		nt.append(Transform3D(Basis(Vector3.FORWARD, PI / 2.0), t.origin + Vector3(0, 0.48, 0)))
		_add_collider_cylinder(0.16, 0.8, t.origin + Vector3(0, 0.4, 0))
	var red := mat(Color(0.75, 0.1, 0.08), 0.5)
	_multimesh(hyd, red, ht)
	_multimesh(cap, red, ct)
	_multimesh(nozzle, red, nt)


## Miejsca postojowe przy krawężnikach (z dala od skrzyżowań i hydrantów).
func make_parking_spots(count: int) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var tries := 0
	while out.size() < count and tries < count * 20:
		tries += 1
		var s := random_segment()
		var pa := node_pos(s[0])
		var pb := node_pos(s[1])
		var d := (pb - pa).normalized()
		var t := rng.randf_range(0.3, 0.7)
		var p := pa.lerp(pb, t) + d.cross(Vector3.UP) * PARK_LANE
		var ok := true
		for o in out:
			if o.origin.distance_to(p) < 7.0:
				ok = false
				break
		if ok:
			out.append(Transform3D(Basis.looking_at(-d, Vector3.UP), p))
	return out


func _build_walls() -> void:
	var e := half + ROAD / 2.0 + 0.5
	var length := 2.0 * e + 1.0
	var m := mat(Color(0.55, 0.55, 0.55))
	_add_box(Vector3(length, 2.5, 1.0), Vector3(0, 1.25, -e), m)
	_add_box(Vector3(length, 2.5, 1.0), Vector3(0, 1.25, e), m)
	_add_box(Vector3(1.0, 2.5, length), Vector3(-e, 1.25, 0), m)
	_add_box(Vector3(1.0, 2.5, length), Vector3(e, 1.25, 0), m)


func _build_graph() -> void:
	for i in N + 1:
		for j in N + 1:
			astar.add_point(node_id(Vector2i(i, j)), Vector2(road_coord(i), road_coord(j)))
	for i in N + 1:
		for j in N + 1:
			if i < N:
				astar.connect_points(node_id(Vector2i(i, j)), node_id(Vector2i(i + 1, j)))
			if j < N:
				astar.connect_points(node_id(Vector2i(i, j)), node_id(Vector2i(i, j + 1)))
