extends RefCounted
## Proceduralne drzewa: pień i rozgałęzione konary (zwężające się rury) oraz korona
## z kęp liści na kartach z przezroczystością (tekstury z tools/gen_leaves.py).
## Normalne liści wskazują od środka korony, więc korona cieniuje się jak bryła.
## Zwraca {"bark": ArrayMesh, "leaves": ArrayMesh, "height": float}.

const SIDES := 6


static func broadleaf(seed_v: int, height: float = 8.0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tips: Array[Vector3] = []
	var trunk_h := height * rng.randf_range(0.32, 0.42)
	var r0 := 0.16 + height * 0.012
	var top := Vector3(rng.randf_range(-0.2, 0.2), trunk_h, rng.randf_range(-0.2, 0.2))
	_tube(bark, Vector3.ZERO, top, r0 * 1.25, r0)
	var n := rng.randi_range(4, 6)
	var phase := rng.randf() * TAU
	for i in n:
		var a := phase + TAU * i / n + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0, sin(a))
		var dir := (out * rng.randf_range(0.5, 0.9) + Vector3.UP * rng.randf_range(0.8, 1.2)).normalized()
		var l1 := (height - trunk_h) * rng.randf_range(0.42, 0.55)
		var p1 := top + dir * l1
		_tube(bark, top, p1, r0 * 0.7, r0 * 0.38)
		for j in rng.randi_range(2, 3):
			var b := a + rng.randf_range(-0.9, 0.9)
			var d2 := (Vector3(cos(b), 0, sin(b)) * rng.randf_range(0.6, 1.0) + Vector3.UP * rng.randf_range(0.5, 1.1)).normalized()
			var p2 := p1 + d2 * l1 * rng.randf_range(0.55, 0.8)
			_tube(bark, p1, p2, r0 * 0.34, r0 * 0.12)
			tips.append(p2)
			tips.append(p1.lerp(p2, 0.5))
	bark.generate_normals()
	# Korona: elipsoida wokół końców gałęzi.
	var center := Vector3.ZERO
	for t in tips:
		center += t
	center /= tips.size()
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown_r := 0.0
	for t in tips:
		crown_r = maxf(crown_r, Vector2(t.x - center.x, t.z - center.z).length())
	crown_r += 1.0
	for t in tips:
		for k in 3:
			var p := t + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.5, 0.7), rng.randf_range(-0.7, 0.7))
			_card(leaves, rng, p, rng.randf_range(1.7, 2.5), center, crown_r)
	# Dodatkowe karty wypełniające wnętrze korony.
	for k in 10:
		var dirv := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1)).normalized()
		var p := center + dirv * crown_r * rng.randf_range(0.2, 0.7) * Vector3(1, 0.7, 1)
		_card(leaves, rng, p, rng.randf_range(2.0, 2.8), center, crown_r)
	return {"bark": bark.commit(), "leaves": leaves.commit(), "height": height}


static func conifer(seed_v: int, height: float = 9.0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r0 := 0.15 + height * 0.01
	_tube(bark, Vector3.ZERO, Vector3(0, height, 0), r0, 0.03)
	bark.generate_normals()
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(0, height * 0.45, 0)
	var y := height * 0.18
	while y < height - 0.3:
		var f := 1.0 - (y - height * 0.18) / (height * 0.85)
		var rad := maxf(0.35, f * height * 0.3)
		var cnt := int(4 + rad * 4)
		var ph := rng.randf() * TAU
		for i in cnt:
			var a := ph + TAU * i / cnt
			var out := Vector3(cos(a), 0, sin(a))
			# Gałązka: pozioma karta od pnia na zewnątrz, lekko opadająca.
			var p0 := Vector3(0, y, 0)
			var p1 := p0 + out * rad + Vector3(0, -rad * 0.3, 0)
			_branch_card(leaves, p0, p1, 0.55 + rad * 0.25, center)
		y += rng.randf_range(0.55, 0.75)
	return {"bark": bark.commit(), "leaves": leaves.commit(), "height": height}


## Zwężająca się rura z a do b.
static func _tube(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var up := axis.cross(side)
	var len_v := a.distance_to(b)
	for i in SIDES:
		var a0 := TAU * i / SIDES
		var a1 := TAU * (i + 1) / SIDES
		var d0 := side * cos(a0) + up * sin(a0)
		var d1 := side * cos(a1) + up * sin(a1)
		var u0 := float(i) / SIDES
		var u1 := float(i + 1) / SIDES
		var v00 := a + d0 * ra
		var v01 := a + d1 * ra
		var v10 := b + d0 * rb
		var v11 := b + d1 * rb
		st.set_uv(Vector2(u0, 0)); st.add_vertex(v00)
		st.set_uv(Vector2(u0, len_v)); st.add_vertex(v10)
		st.set_uv(Vector2(u1, 0)); st.add_vertex(v01)
		st.set_uv(Vector2(u1, 0)); st.add_vertex(v01)
		st.set_uv(Vector2(u0, len_v)); st.add_vertex(v10)
		st.set_uv(Vector2(u1, len_v)); st.add_vertex(v11)


## Kwadratowa karta z kępą liści w losowej orientacji; normalna = kierunek od środka korony.
static func _card(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3, s: float, center: Vector3, crown_r: float) -> void:
	var b := Basis.from_euler(Vector3(rng.randf_range(-1.2, 1.2), rng.randf() * TAU, rng.randf_range(-1.2, 1.2)))
	var ex := b.x * s * 0.5
	var ey := b.z * s * 0.5
	var corners := [p - ex - ey, p + ex - ey, p + ex + ey, p - ex + ey]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	_quad(st, corners, uvs, center, clampf((p - center).length() / crown_r, 0.0, 1.0))


## Karta gałązki iglastej od p0 do p1 (płaska, prawie pozioma).
static func _branch_card(st: SurfaceTool, p0: Vector3, p1: Vector3, w: float, center: Vector3) -> void:
	var along := p1 - p0
	var side := along.normalized().cross(Vector3.UP).normalized() * w * 0.5
	var corners := [p0 - side, p1 - side, p1 + side, p0 + side]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	_quad(st, corners, uvs, center, 1.0)


static func _quad(st: SurfaceTool, c: Array, uvs: Array, center: Vector3, outer: float) -> void:
	for idx in [0, 1, 2, 0, 2, 3]:
		var v: Vector3 = c[idx]
		var nrm := (v - center).normalized()
		st.set_normal(nrm)
		# Kolor wierzchołka: głębia w koronie (wnętrze ciemniejsze – zastępuje okluzję).
		var occl := clampf(0.55 + 0.45 * outer + 0.1 * nrm.y, 0.4, 1.0)
		st.set_color(Color(occl, occl, occl))
		st.set_uv(uvs[idx])
		st.add_vertex(v)
