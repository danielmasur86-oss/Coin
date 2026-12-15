extends Node3D
## Proceduralne miasto: siatka ulic, kwartały z budynkami, parki, latarnie
## oraz graf skrzyżowań (AStar2D), po którym jeżdżą auta AI i policja.

const N := 6                 # liczba kwartałów w każdym kierunku
const BLOCK := 40.0          # bok kwartału (m)
const ROAD := 12.0           # szerokość ulicy (m)
const P := BLOCK + ROAD      # odstęp między osiami ulic
const LANE := 3.0            # odległość środka pasa od osi ulicy
const CURB := 0.2            # wysokość chodnika

const BUILDING_SHADER := preload("res://shaders/building.gdshader")

var half := N * P / 2.0
var astar := AStar2D.new()
var parks: Array[Vector2i] = [Vector2i(2, 2), Vector2i(4, 4), Vector2i(0, 5)]
var rng := RandomNumberGenerator.new()

var _mat_cache := {}
var _building_mats: Array[ShaderMaterial] = []
var _static: StaticBody3D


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
	_build_lamps()
	_build_walls()
	_build_graph()
	rng.randomize()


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
	var palette := [
		Color(0.62, 0.58, 0.52), Color(0.45, 0.5, 0.56), Color(0.7, 0.66, 0.6),
		Color(0.55, 0.36, 0.3), Color(0.36, 0.4, 0.45), Color(0.78, 0.74, 0.66),
		Color(0.3, 0.33, 0.38), Color(0.6, 0.48, 0.38),
	]
	for i in palette.size():
		var m := ShaderMaterial.new()
		m.shader = BUILDING_SHADER
		m.set_shader_parameter("base_color", palette[i])
		m.set_shader_parameter("lit_ratio", rng.randf_range(0.2, 0.5))
		m.set_shader_parameter("seed", float(i) * 13.7)
		_building_mats.append(m)


func _build_ground() -> void:
	var ext := N * P + ROAD
	var asphalt := PlaneMesh.new()
	asphalt.size = Vector2(ext, ext)
	_add_mesh(asphalt, Vector3.ZERO, mat(Color(0.17, 0.17, 0.19), 0.95))
	var grass := PlaneMesh.new()
	grass.size = Vector2(ext + 600.0, ext + 600.0)
	_add_mesh(grass, Vector3(0, -0.05, 0), mat(Color(0.22, 0.33, 0.17)))
	_add_collider_box(Vector3(ext + 600.0, 2.0, ext + 600.0), Vector3(0, -1.0, 0))


func _build_block(b: Vector2i) -> void:
	var c := block_center(b)
	_add_box(Vector3(BLOCK, CURB, BLOCK), c + Vector3(0, CURB / 2.0, 0), mat(Color(0.52, 0.52, 0.5)))
	if is_park(b):
		_build_park(c)
		return
	var inner := BLOCK - 6.0
	if rng.randf() < 0.22:
		var s := rng.randf_range(0.7, 0.92)
		_building(c, Vector2(inner * s, inner * s), true)
	else:
		var ls := (inner - 1.0) / 2.0
		for ix in 2:
			for iz in 2:
				var off := Vector3((ix - 0.5) * (ls + 1.0), 0, (iz - 0.5) * (ls + 1.0))
				var fp := Vector2(ls - rng.randf_range(0.0, 3.0), ls - rng.randf_range(0.0, 3.0))
				_building(c + off, fp, false)


func _building(pos: Vector3, fp: Vector2, tower: bool) -> void:
	var center_factor := 1.0 - clampf(Vector2(pos.x, pos.z).length() / (half * 1.2), 0.0, 1.0)
	var h := rng.randf_range(8.0, 20.0) + center_factor * rng.randf_range(10.0, 45.0)
	if tower:
		h += rng.randf_range(20.0, 45.0)
	var m: ShaderMaterial = _building_mats[rng.randi() % _building_mats.size()]
	_add_box(Vector3(fp.x, h, fp.y), pos + Vector3(0, CURB + h / 2.0, 0), m)
	var top := CURB + h
	_add_box(Vector3(fp.x + 0.4, 0.6, fp.y + 0.4), pos + Vector3(0, top + 0.3, 0), mat(Color(0.24, 0.24, 0.26)), false)
	if rng.randf() < 0.55:
		var off := Vector3(rng.randf_range(-fp.x / 4.0, fp.x / 4.0), 0, rng.randf_range(-fp.y / 4.0, fp.y / 4.0))
		_add_box(Vector3(3, 2, 3), pos + off + Vector3(0, top + 1.6, 0), mat(Color(0.42, 0.42, 0.44)), false)
	if tower:
		var ant := CylinderMesh.new()
		ant.top_radius = 0.08
		ant.bottom_radius = 0.15
		ant.height = 10.0
		_add_mesh(ant, pos + Vector3(0, top + 5.6, 0), mat(Color(0.3, 0.3, 0.3)))
		var blink := SphereMesh.new()
		blink.radius = 0.35
		blink.height = 0.7
		_add_mesh(blink, pos + Vector3(0, top + 10.8, 0), mat(Color.RED, 0.5, Color.RED, 4.0))


func _build_park(c: Vector3) -> void:
	_add_box(Vector3(BLOCK - 4.0, 0.06, BLOCK - 4.0), c + Vector3(0, CURB + 0.03, 0), mat(Color(0.24, 0.48, 0.2)), false)
	var fm := CylinderMesh.new()
	fm.top_radius = 4.0
	fm.bottom_radius = 4.3
	fm.height = 0.8
	_add_mesh(fm, c + Vector3(0, CURB + 0.4, 0), mat(Color(0.62, 0.62, 0.64)))
	var water := CylinderMesh.new()
	water.top_radius = 3.6
	water.bottom_radius = 3.6
	water.height = 0.1
	_add_mesh(water, c + Vector3(0, CURB + 0.82, 0), mat(Color(0.2, 0.45, 0.75), 0.05, Color(0.1, 0.3, 0.6), 0.6))
	_add_collider_cylinder(4.3, 0.8, c + Vector3(0, CURB + 0.4, 0))
	var placed := 0
	var tries := 0
	while placed < 16 and tries < 100:
		tries += 1
		var p := c + Vector3(rng.randf_range(-15.0, 15.0), 0, rng.randf_range(-15.0, 15.0))
		if Vector2(p.x - c.x, p.z - c.z).length() < 7.0:
			continue
		_tree(p)
		placed += 1


func _tree(p: Vector3) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.22
	trunk.bottom_radius = 0.3
	trunk.height = 3.0
	_add_mesh(trunk, p + Vector3(0, CURB + 1.5, 0), mat(Color(0.35, 0.24, 0.15)))
	var crown := SphereMesh.new()
	var r := rng.randf_range(1.6, 2.4)
	crown.radius = r
	crown.height = r * 2.0
	var g := rng.randf_range(0.0, 0.12)
	_add_mesh(crown, p + Vector3(0, CURB + 3.2 + r * 0.6, 0), mat(Color(0.16 + g, 0.42 + g, 0.15)))
	_add_collider_cylinder(0.35, 3.0, p + Vector3(0, CURB + 1.5, 0))


func _near_intersection(t: float, margin: float) -> bool:
	for k in N + 1:
		if absf(t - road_coord(k)) < ROAD / 2.0 + margin:
			return true
	return false


func _build_road_markings() -> void:
	var dash := BoxMesh.new()
	dash.size = Vector3(0.22, 0.02, 2.6)
	var dashes: Array[Transform3D] = []
	var start := -half - ROAD / 2.0
	var end := half + ROAD / 2.0
	var rot := Basis(Vector3.UP, PI / 2.0)
	for i in N + 1:
		var line := road_coord(i)
		var t := start + 2.0
		while t < end - 2.0:
			if not _near_intersection(t, 4.0):
				dashes.append(Transform3D(Basis(), Vector3(line, 0.015, t)))
				dashes.append(Transform3D(rot, Vector3(t, 0.015, line)))
			t += 6.0
	_multimesh(dash, mat(Color(0.95, 0.88, 0.6), 0.6), dashes)

	# Przejścia dla pieszych przy skrzyżowaniach.
	var stripe := BoxMesh.new()
	stripe.size = Vector3(0.55, 0.02, 2.6)
	var stripes: Array[Transform3D] = []
	for i in N + 1:
		for j in N + 1:
			var n := Vector2i(i, j)
			var c := node_pos(n)
			for m in neighbors(n):
				var d := (node_pos(m) - c).normalized()
				var side := d.cross(Vector3.UP)
				var bs := Basis() if absf(d.z) > 0.5 else rot
				var mid := c + d * (ROAD / 2.0 + 1.6)
				var s := -4.5
				while s <= 4.6:
					stripes.append(Transform3D(bs, mid + side * s + Vector3(0, 0.016, 0)))
					s += 1.1
	_multimesh(stripe, mat(Color(0.92, 0.92, 0.9), 0.6), stripes)


func _build_lamps() -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.08
	pole.bottom_radius = 0.12
	pole.height = 6.0
	var bulb := SphereMesh.new()
	bulb.radius = 0.32
	bulb.height = 0.64
	var poles: Array[Transform3D] = []
	var bulbs: Array[Transform3D] = []
	for bx in N:
		for by in N:
			for corner in block_ring(Vector2i(bx, by), 0.9):
				poles.append(Transform3D(Basis(), corner + Vector3(0, 3.0, 0)))
				bulbs.append(Transform3D(Basis(), corner + Vector3(0, 6.1, 0)))
				_add_collider_cylinder(0.15, 6.0, corner + Vector3(0, 3.0, 0))
	_multimesh(pole, mat(Color(0.2, 0.22, 0.24), 0.5), poles)
	_multimesh(bulb, mat(Color(1, 0.9, 0.7), 0.3, Color(1.0, 0.8, 0.5), 5.0), bulbs)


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
