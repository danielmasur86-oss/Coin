extends RefCounted
## Budowa siatek z kodu: bryła "wyciągnięta" z bocznego obrysu (np. sylwetka auta).


## Profil w płaszczyźnie (z = przód/tył, y = góra), wyciągany symetrycznie wzdłuż osi X.
## taper: o ile węższa (z każdej strony) jest bryła na górze obrysu niż na dole.
static func extrude_profile(profile: PackedVector2Array, width: float, taper: float = 0.0) -> ArrayMesh:
	var ymin := INF
	var ymax := -INF
	var centroid := Vector2.ZERO
	for p in profile:
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
		centroid += p
	centroid /= profile.size()
	var hspan := maxf(0.001, ymax - ymin)
	var hw := func(y: float) -> float: return width / 2.0 - taper * (y - ymin) / hspan

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := profile.size()
	# Boki (obwód profilu).
	for i in n:
		var a := profile[i]
		var b := profile[(i + 1) % n]
		var e := b - a
		var out2 := Vector2(e.y, -e.x)
		if out2.dot((a + b) / 2.0 - centroid) < 0.0:
			out2 = -out2
		var guess := Vector3(0.0, out2.y, out2.x)
		var wa: float = hw.call(a.y)
		var wb: float = hw.call(b.y)
		var p1 := Vector3(-wa, a.y, a.x)
		var p2 := Vector3(wa, a.y, a.x)
		var p3 := Vector3(wb, b.y, b.x)
		var p4 := Vector3(-wb, b.y, b.x)
		_tri(st, p1, p2, p3, guess)
		_tri(st, p1, p3, p4, guess)
	# Ściany boczne (lewa i prawa).
	var idx := Geometry2D.triangulate_polygon(profile)
	for s in [-1.0, 1.0]:
		for t in range(0, idx.size(), 3):
			var v := []
			for k in 3:
				var p := profile[idx[t + k]]
				v.append(Vector3(s * hw.call(p.y), p.y, p.x))
			_tri(st, v[0], v[1], v[2], Vector3(s, 0, 0))
	return st.commit()


## Dodaje trójkąt z płaską normalną skierowaną zgodnie z "guess" (front = zgodnie ze wskazówkami zegara w Godocie).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, guess: Vector3) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.length_squared() < 1e-10:
		return
	if nrm.dot(guess) < 0.0:
		var tmp := b
		b = c
		c = tmp
		nrm = -nrm
	nrm = nrm.normalized()
	# Godot: ściana przednia ma wierzchołki w kolejności zgodnej ze wskazówkami zegara.
	st.set_normal(nrm)
	st.add_vertex(a)
	st.set_normal(nrm)
	st.add_vertex(c)
	st.set_normal(nrm)
	st.add_vertex(b)


## Łuk (np. nadkole) jako lista punktów od kąta a0 do a1.
static func arc(center: Vector2, r: float, a0: float, a1: float, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(a0, a1, float(i) / steps)
		out.append(center + Vector2(cos(a), sin(a)) * r)
	return out


## Miękki, okrągły cień (tekstura z gradientem) do podłożenia pod auto lub postać.
static func blob_shadow_material() -> StandardMaterial3D:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.55))
	g.set_color(1, Color(0, 0, 0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static var _puff: GradientTexture2D


## Miękka okrągła plamka (dym, para) – biała z przezroczystymi brzegami.
static func soft_puff() -> GradientTexture2D:
	if _puff == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		_puff = GradientTexture2D.new()
		_puff.gradient = g
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(1.0, 0.5)
		_puff.width = 64
		_puff.height = 64
	return _puff
