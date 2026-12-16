extends RefCounted
## Detale ulic: włazy kanałowe, kratki ściekowe, znaki drogowe, słupki, przystanki,
## stojaki z rowerami, parkometry, szafki energetyczne, donice z kwiatami,
## słupy ogłoszeniowe i drobne śmieci / liście na chodnikach.
## Wszystko jako MultiMeshe (mało wywołań rysowania), kolizje tylko dla większych rzeczy.

var c        # city.gd
var rng := RandomNumberGenerator.new()


func build(city, stops: Array[Transform3D]) -> void:
	c = city
	rng.seed = 4242
	_manholes_and_drains()
	_bollards()
	_bus_stops(stops)
	var sides := _sides()
	_signs(sides)
	_sidewalk_items(sides)
	_litter(sides)


## Boki kwartałów (bez parków): [a, e, along, out].
func _sides() -> Array:
	var res := []
	for bx in c.N:
		for by in c.N:
			var b := Vector2i(bx, by)
			var park: bool = c.is_park(b)
			var ring: Array[Vector3] = c.block_ring(b, 0.55)
			for k in 4:
				var a: Vector3 = ring[k]
				var e: Vector3 = ring[(k + 1) % 4]
				var along := (e - a).normalized()
				res.append([a, e, along, Vector3.UP.cross(along), park])
	return res


func _cyl(r: float, h: float, seg := 10) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	return m


func _boxm(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = s
	return m


## Rura między dwoma punktami w płaszczyźnie XY (lokalnie roweru).
func _tube(p0: Vector2, p1: Vector2) -> Transform3D:
	var d := p1 - p0
	var th := atan2(-d.x, d.y)
	var bs := Basis(Vector3.BACK, th) * Basis.from_scale(Vector3(1, d.length(), 1))
	var m := (p0 + p1) / 2.0
	return Transform3D(bs, Vector3(m.x, m.y, 0))


func _manholes_and_drains() -> void:
	var holes: Array[Transform3D] = []
	var drains: Array[Transform3D] = []
	var R: float = c.ROAD
	for i in c.N + 1:
		var line: float = c.road_coord(i)
		for b in c.N:
			var mid: float = c.road_coord(b) + c.P / 2.0
			for k in 2:
				var along := mid + rng.randf_range(-14.0, 14.0)
				var lane: float = [-c.LANE, c.LANE][rng.randi() % 2] + rng.randf_range(-0.5, 0.5)
				holes.append(Transform3D(Basis(), Vector3(line + lane, 0.012, along)))
				along = mid + rng.randf_range(-14.0, 14.0)
				holes.append(Transform3D(Basis(), Vector3(along, 0.012, line + lane)))
			# Kratki przy krawężnikach, blisko skrzyżowań.
			for sd in [-1.0, 1.0]:
				for en in [-1.0, 1.0]:
					var at: float = mid + en * (c.P / 2.0 - R / 2.0 - 3.5)
					drains.append(Transform3D(Basis(), Vector3(line + sd * (R / 2.0 - 0.25), 0.012, at)))
					drains.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(at, 0.012, line + sd * (R / 2.0 - 0.25))))
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.17, 0.17, 0.17)
	hm.metallic = 0.6
	hm.roughness = 0.55
	c._multimesh(_cyl(0.36, 0.02, 18), hm, holes)
	c._multimesh(_cyl(0.42, 0.012, 18), c.mat(Color(0.3, 0.3, 0.29), 0.9), _lift(holes, -0.004))
	var grate := _boxm(Vector3(0.38, 0.02, 0.8))
	c._multimesh(grate, hm, drains)
	# Pręty kratki: ciemne szczeliny.
	var slots: Array[Transform3D] = []
	for t in drains:
		for s in 5:
			slots.append(t * Transform3D(Basis(), Vector3(0, 0.011, -0.3 + s * 0.15)))
	c._multimesh(_boxm(Vector3(0.3, 0.003, 0.05)), c.mat(Color(0.02, 0.02, 0.02), 0.9), slots)


func _lift(xs: Array[Transform3D], dy: float) -> Array[Transform3D]:
	var res: Array[Transform3D] = []
	for t in xs:
		res.append(Transform3D(t.basis, t.origin + Vector3(0, dy, 0)))
	return res


## Słupki na narożnikach chodników (przy przejściach), żeby auta nie wjeżdżały na róg.
func _bollards() -> void:
	var xs: Array[Transform3D] = []
	var bands: Array[Transform3D] = []
	for bx in c.N:
		for by in c.N:
			var ring: Array[Vector3] = c.block_ring(Vector2i(bx, by), 0.3)
			for k in 4:
				var cor: Vector3 = ring[k]
				var prev: Vector3 = ring[(k + 3) % 4]
				var nxt: Vector3 = ring[(k + 1) % 4]
				for dir in [(prev - cor).normalized(), (nxt - cor).normalized()]:
					for s in [3.9, 4.8]:
						var p: Vector3 = cor + dir * s
						xs.append(Transform3D(Basis(), p + Vector3(0, 0.45, 0)))
						bands.append(Transform3D(Basis(), p + Vector3(0, 0.75, 0)))
						c._add_collider_cylinder(0.09, 0.9, p + Vector3(0, 0.45, 0))
	c._multimesh(_cyl(0.075, 0.9, 8), c.mat(Color(0.16, 0.17, 0.18), 0.5), xs)
	c._multimesh(_cyl(0.078, 0.08, 8), c.mat(Color(0.9, 0.9, 0.88), 0.5), bands)


## Wiaty przystankowe: dach, szklane ściany, ławka i słupek z tablicą. Przód (+Z) do jezdni.
func _bus_stops(stops: Array[Transform3D]) -> void:
	if stops.is_empty():
		return
	var roofs: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var glass_back: Array[Transform3D] = []
	var glass_side: Array[Transform3D] = []
	var seats: Array[Transform3D] = []
	var sign_posts: Array[Transform3D] = []
	var sign_heads: Array[Transform3D] = []
	var ads: Array[Transform3D] = []
	for t in stops:
		roofs.append(t * Transform3D(Basis(), Vector3(0, 2.45, 0.05)))
		for px in [-1.55, 1.55]:
			for pz in [-0.6, 0.6]:
				posts.append(t * Transform3D(Basis(), Vector3(px, 1.2, pz)))
		glass_back.append(t * Transform3D(Basis(), Vector3(0, 1.3, -0.62)))
		for px in [-1.55, 1.55]:
			glass_side.append(t * Transform3D(Basis(), Vector3(px, 1.3, -0.05)))
		seats.append(t * Transform3D(Basis(), Vector3(0, 0.46, -0.38)))
		ads.append(t * Transform3D(Basis(), Vector3(1.0, 1.3, -0.6)))
		sign_posts.append(t * Transform3D(Basis(), Vector3(2.3, 1.4, 0.55)))
		sign_heads.append(t * Transform3D(Basis(), Vector3(2.3, 2.55, 0.55)))
		var gp := t.origin + t.basis * Vector3(0, 1.25, -0.1)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(3.2, 2.5, 1.3)
		cs.shape = sh
		cs.transform = Transform3D(t.basis, gp)
		c._static.add_child(cs)
		var lb := Label3D.new()
		lb.text = "PRZYSTANEK"
		lb.font_size = 40
		lb.pixel_size = 0.005
		lb.modulate = Color(0.1, 0.25, 0.1)
		lb.outline_size = 0
		lb.transform = t * Transform3D(Basis(), Vector3(2.3, 2.55, 0.59))
		c.add_child(lb)
	var metal: Material = c.mat(Color(0.2, 0.22, 0.24), 0.4)
	c._multimesh(_boxm(Vector3(3.4, 0.1, 1.5)), metal, roofs)
	c._multimesh(_cyl(0.04, 2.4, 8), metal, posts)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.75, 0.85, 0.9, 0.22)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.roughness = 0.05
	gm.metallic_specular = 1.0
	c._multimesh(_boxm(Vector3(3.1, 2.0, 0.02)), gm, glass_back)
	c._multimesh(_boxm(Vector3(0.02, 2.0, 1.1)), gm, glass_side)
	c._multimesh(_boxm(Vector3(2.0, 0.06, 0.4)), c.mat(Color(0.45, 0.3, 0.18), 0.8), seats)
	c._multimesh(_boxm(Vector3(1.0, 1.6, 0.04)), c.mat(Color(0.9, 0.85, 0.7), 0.6, Color(1, 0.95, 0.85), 0.35), ads)
	c._multimesh(_cyl(0.045, 2.8, 8), metal, sign_posts)
	c._multimesh(_boxm(Vector3(0.75, 0.45, 0.05)), c.mat(Color(0.95, 0.8, 0.1), 0.5), sign_heads)


## Znaki: przejście dla pieszych przy skrzyżowaniach, parking i ograniczenie prędkości w połowie kwartału.
func _signs(sides: Array) -> void:
	var posts: Array[Transform3D] = []
	var blue_sq: Array[Transform3D] = []
	var white_tri: Array[Transform3D] = []
	var red_disc: Array[Transform3D] = []
	var white_disc: Array[Transform3D] = []
	for sd in sides:
		var a: Vector3 = sd[0]
		var e: Vector3 = sd[1]
		var along: Vector3 = sd[2]
		var out: Vector3 = sd[3]
		var base := a.lerp(e, 0.13) + out * 0.25
		# Przejście dla pieszych (niebieski kwadrat z białym trójkątem) – twarzą do nadjeżdżających.
		var face := Basis.looking_at(along, Vector3.UP)
		posts.append(Transform3D(Basis(), base + Vector3(0, 1.3, 0)))
		c._add_collider_cylinder(0.06, 2.6, base + Vector3(0, 1.3, 0))
		blue_sq.append(Transform3D(face, base + Vector3(0, 2.35, 0) + along * 0.05))
		white_tri.append(Transform3D(face, base + Vector3(0, 2.32, 0) + along * 0.075))
		if sd[4]:
			continue
		var roll := rng.randf()
		if roll < 0.35:
			var p := a.lerp(e, 0.86) + out * 0.25
			var f2 := Basis.looking_at(-along, Vector3.UP)
			posts.append(Transform3D(Basis(), p + Vector3(0, 1.3, 0)))
			c._add_collider_cylinder(0.06, 2.6, p + Vector3(0, 1.3, 0))
			var txt := ""
			if roll < 0.18:
				blue_sq.append(Transform3D(f2, p + Vector3(0, 2.35, 0) - along * 0.05))
				txt = "P"
			else:
				red_disc.append(Transform3D(f2 * Basis(Vector3.RIGHT, PI / 2.0), p + Vector3(0, 2.35, 0) - along * 0.05))
				white_disc.append(Transform3D(f2 * Basis(Vector3.RIGHT, PI / 2.0), p + Vector3(0, 2.35, 0) - along * 0.075))
				txt = "50"
			var lb := Label3D.new()
			lb.text = txt
			lb.font_size = 96 if txt == "P" else 64
			lb.pixel_size = 0.004
			lb.modulate = Color.WHITE if txt == "P" else Color(0.05, 0.05, 0.05)
			lb.outline_size = 0
			lb.transform = Transform3D(Basis.looking_at(along, Vector3.UP), p + Vector3(0, 2.35, 0) - along * 0.1)
			c.add_child(lb)
	c._multimesh(_cyl(0.035, 2.6, 8), c.mat(Color(0.6, 0.62, 0.64), 0.4), posts)
	c._multimesh(_boxm(Vector3(0.6, 0.6, 0.03)), c.mat(Color(0.05, 0.3, 0.75), 0.4), blue_sq)
	var prism := PrismMesh.new()
	prism.size = Vector3(0.44, 0.38, 0.02)
	c._multimesh(prism, c.mat(Color(0.95, 0.95, 0.95), 0.4), white_tri)
	c._multimesh(_cyl(0.33, 0.03, 20), c.mat(Color(0.8, 0.08, 0.06), 0.4), red_disc)
	c._multimesh(_cyl(0.25, 0.02, 20), c.mat(Color(0.95, 0.95, 0.95), 0.4), white_disc)


## Rzeczy na chodniku: parkometry, stojaki z rowerami, szafki, donice, słupy ogłoszeniowe.
func _sidewalk_items(sides: Array) -> void:
	var meter_posts: Array[Transform3D] = []
	var meter_heads: Array[Transform3D] = []
	var racks: Array[Transform3D] = []
	var wheels: Array[Transform3D] = []
	var tubes: Array[Transform3D] = []
	var tube_cols: Array[Color] = []
	var saddles: Array[Transform3D] = []
	var cabinets: Array[Transform3D] = []
	var cab_cols: Array[Color] = []
	var planters: Array[Transform3D] = []
	var bushes: Array[Transform3D] = []
	var flowers: Array[Transform3D] = []
	var flower_cols: Array[Color] = []
	var columns: Array[Transform3D] = []
	var bike_cols := [Color(0.1, 0.1, 0.1), Color(0.7, 0.1, 0.1), Color(0.1, 0.3, 0.6), Color(0.85, 0.85, 0.85), Color(0.15, 0.45, 0.25), Color(0.9, 0.6, 0.1)]
	var bike_tubes := [
		[Vector2(-0.1, 0.34), Vector2(-0.2, 0.88)], [Vector2(-0.2, 0.86), Vector2(0.36, 0.84)],
		[Vector2(-0.1, 0.34), Vector2(0.36, 0.84)], [Vector2(-0.1, 0.34), Vector2(-0.52, 0.34)],
		[Vector2(-0.52, 0.34), Vector2(-0.2, 0.86)], [Vector2(0.36, 0.84), Vector2(0.52, 0.34)],
		[Vector2(0.36, 0.84), Vector2(0.33, 1.02)],
	]
	var col_spots := 0
	for sd in sides:
		if sd[4]:
			continue
		var a: Vector3 = sd[0]
		var e: Vector3 = sd[1]
		var along: Vector3 = sd[2]
		var out: Vector3 = sd[3]
		var face := Basis.looking_at(out, Vector3.UP)        # -Z w stronę jezdni
		var par := Basis.looking_at(along, Vector3.UP)
		# Parkometr przy krawężniku.
		if rng.randf() < 0.5 and not c.near_spawn(a.lerp(e, 0.31), 3.0):
			var p := a.lerp(e, 0.31) + out * 0.2
			meter_posts.append(Transform3D(Basis(), p + Vector3(0, 0.6, 0)))
			meter_heads.append(Transform3D(face, p + Vector3(0, 1.3, 0)))
			c._add_collider_cylinder(0.08, 1.5, p + Vector3(0, 0.75, 0))
		# Stojak z rowerami (równolegle do krawężnika).
		if rng.randf() < 0.3 and not c.near_spawn(a.lerp(e, 0.56), 4.0):
			var p := a.lerp(e, 0.56) - out * 0.75
			for k in 3:
				var rp := p + along * (k * 0.7 - 0.7)
				racks.append(Transform3D(face, rp))
				if rng.randf() < 0.7:
					# Rower: koła i rama; lokalnie X wzdłuż roweru, ustawiony prostopadle do krawężnika.
					var bb := Basis(out, Vector3.UP, out.cross(Vector3.UP))
					var bt := Transform3D(bb, rp + along * 0.08)
					var bc: Color = bike_cols[rng.randi() % bike_cols.size()]
					for wx in [-0.52, 0.52]:
						wheels.append(bt * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(wx, 0.34, 0)))
					for tb in bike_tubes:
						tubes.append(bt * _tube(tb[0], tb[1]))
						tube_cols.append(bc)
					tubes.append(bt * Transform3D(Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(1, 0.5, 1)), Vector3(0.33, 1.02, 0)))
					tube_cols.append(Color(0.1, 0.1, 0.1))
					saddles.append(bt * Transform3D(Basis(), Vector3(-0.21, 0.9, 0)))
			c._add_collider_box(Vector3(2.2, 1.0, 0.5), p + Vector3(0, 0.5, 0))
		# Szafka energetyczna / telekomunikacyjna przy ścianie, blisko narożnika.
		if rng.randf() < 0.3 and not c.near_spawn(a.lerp(e, 0.13), 3.0):
			var p := a.lerp(e, 0.13) - out * 2.05
			cabinets.append(Transform3D(face, p + Vector3(0, 0.6, 0)))
			cab_cols.append([Color(0.55, 0.57, 0.55), Color(0.3, 0.38, 0.3), Color(0.7, 0.68, 0.6)][rng.randi() % 3])
			c._add_collider_box(Vector3(0.9, 1.2, 0.9), p + Vector3(0, 0.6, 0))
		# Donice z krzewem i kwiatami.
		for tt in [0.42, 0.58]:
			if rng.randf() < 0.3 and not c.near_spawn(a.lerp(e, tt), 3.0):
				var p := a.lerp(e, tt) - out * 2.0
				planters.append(Transform3D(Basis(), p + Vector3(0, 0.25, 0)))
				bushes.append(Transform3D(Basis().scaled(Vector3(1, 0.7, 1)), p + Vector3(0, 0.75, 0)))
				var fc: Color = [Color(0.9, 0.2, 0.3), Color(0.95, 0.85, 0.2), Color(0.85, 0.4, 0.8), Color(1, 1, 1)][rng.randi() % 4]
				for f in 6:
					var ang := rng.randf() * TAU
					flowers.append(Transform3D(Basis(), p + Vector3(cos(ang) * 0.3, 0.95 + rng.randf() * 0.12, sin(ang) * 0.3)))
					flower_cols.append(fc)
				c._add_collider_box(Vector3(0.8, 0.5, 0.8), p + Vector3(0, 0.25, 0))
		# Słup ogłoszeniowy, rzadko.
		if rng.randf() < 0.12 and col_spots < 10 and not c.near_spawn(a.lerp(e, 0.7), 3.5):
			col_spots += 1
			var p := a.lerp(e, 0.7) - out * 1.9
			columns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
			c._add_collider_cylinder(0.62, 3.0, p + Vector3(0, 1.5, 0))
	c._multimesh(_cyl(0.04, 1.2, 8), c.mat(Color(0.25, 0.27, 0.3), 0.4), meter_posts)
	c._multimesh(_boxm(Vector3(0.25, 0.4, 0.18)), c.mat(Color(0.2, 0.35, 0.5), 0.35), meter_heads)
	# Stojak: odwrócone U z dwóch słupków i poprzeczki.
	var rack_parts: Array[Transform3D] = []
	for t in racks:
		for sx in [-0.3, 0.3]:
			rack_parts.append(t * Transform3D(Basis(), Vector3(0, 0.4, sx)))
	var rack_top: Array[Transform3D] = []
	for t in racks:
		rack_top.append(t * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0.8, 0)))
	var steel: Material = c.mat(Color(0.6, 0.62, 0.64), 0.3)
	c._multimesh(_cyl(0.025, 0.8, 8), steel, rack_parts)
	c._multimesh(_cyl(0.025, 0.62, 8), steel, rack_top)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.3
	torus.outer_radius = 0.345
	torus.rings = 20
	torus.ring_segments = 6
	c._multimesh(torus, c.mat(Color(0.06, 0.06, 0.06), 0.8), wheels)
	_colored_mm(_cyl(0.018, 1.0, 6), tubes, tube_cols, 0.4)
	c._multimesh(_boxm(Vector3(0.25, 0.05, 0.12)), c.mat(Color(0.08, 0.08, 0.08), 0.7), saddles)
	_colored_mm(_boxm(Vector3(0.9, 1.2, 0.45)), cabinets, cab_cols, 0.6)
	c._multimesh(_boxm(Vector3(0.8, 0.5, 0.8)), c.mat(Color(0.6, 0.58, 0.55), 0.9), planters)
	var bush := SphereMesh.new()
	bush.radius = 0.42
	bush.height = 0.84
	bush.radial_segments = 10
	bush.rings = 6
	c._multimesh(bush, c.mat(Color(0.2, 0.38, 0.15), 0.9), bushes)
	var fl := SphereMesh.new()
	fl.radius = 0.07
	fl.height = 0.12
	fl.radial_segments = 6
	fl.rings = 3
	_colored_mm(fl, flowers, flower_cols, 0.8)
	_ad_columns(columns)


func _colored_mm(mesh: Mesh, xs: Array[Transform3D], cols: Array[Color], rough: float) -> void:
	if xs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
		mm.set_instance_color(i, cols[i])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = m
	c.add_child(mmi)


## Słup ogłoszeniowy z afiszami (tekstura generowana: kolorowe plakaty).
func _ad_columns(xs: Array[Transform3D]) -> void:
	if xs.is_empty():
		return
	var img := Image.create(512, 128, false, Image.FORMAT_RGB8)
	img.fill(Color(0.85, 0.82, 0.75))
	var x := 0
	var pal := [Color(0.85, 0.2, 0.15), Color(0.15, 0.3, 0.7), Color(0.95, 0.75, 0.1), Color(0.1, 0.1, 0.1), Color(0.2, 0.6, 0.35), Color(0.9, 0.5, 0.6), Color(0.95, 0.95, 0.92)]
	while x < 512:
		var w := rng.randi_range(50, 90)
		var bg: Color = pal[rng.randi() % pal.size()]
		img.fill_rect(Rect2i(x + 2, 4, w - 4, 120), bg)
		for k in rng.randi_range(2, 5):
			var fg: Color = pal[rng.randi() % pal.size()]
			var yy := rng.randi_range(10, 100)
			img.fill_rect(Rect2i(x + rng.randi_range(5, 15), yy, rng.randi_range(15, w - 20), rng.randi_range(4, 18)), fg)
		x += w
	var tex := ImageTexture.create_from_image(img)
	var pm := StandardMaterial3D.new()
	pm.albedo_texture = tex
	pm.roughness = 0.8
	var body := _cyl(0.6, 2.6, 20)
	c._multimesh(body, pm, _lift(xs, 1.4))
	var green: Material = c.mat(Color(0.12, 0.28, 0.2), 0.5)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.15
	cap.bottom_radius = 0.7
	cap.height = 0.4
	cap.radial_segments = 20
	c._multimesh(cap, green, _lift(xs, 2.9))
	c._multimesh(_cyl(0.66, 0.1, 20), green, _lift(xs, 0.05))


## Drobne śmieci i opadłe liście przy krawężnikach i na chodniku.
func _litter(sides: Array) -> void:
	var xs: Array[Transform3D] = []
	var cols: Array[Color] = []
	var pal := [Color(0.9, 0.9, 0.86), Color(0.75, 0.7, 0.6), Color(0.6, 0.35, 0.15), Color(0.7, 0.5, 0.15), Color(0.45, 0.3, 0.12), Color(0.8, 0.15, 0.1), Color(0.3, 0.45, 0.2)]
	var R: float = c.ROAD
	for sd in sides:
		var a: Vector3 = sd[0]
		var e: Vector3 = sd[1]
		var out: Vector3 = sd[3]
		var n := rng.randi_range(6, 14)
		for k in n:
			var t := rng.randf()
			var gutter := rng.randf() < 0.5
			var p := a.lerp(e, t)
			if gutter:
				p += out * rng.randf_range(0.6, 0.9)
				p.y = 0.013
			else:
				p += -out * rng.randf_range(-0.3, 2.2)
				p.y += 0.008
			var s := rng.randf_range(0.6, 1.4)
			xs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, -PI / 2.0).scaled(Vector3(s, s, s)), p))
			cols.append(pal[rng.randi() % pal.size()] * rng.randf_range(0.85, 1.1))
	var q := QuadMesh.new()
	q.size = Vector2(0.14, 0.1)
	_colored_mm(q, xs, cols, 0.9)
