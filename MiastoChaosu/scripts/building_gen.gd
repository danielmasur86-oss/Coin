extends RefCounted
## Proceduralna kamienica / blok: prawdziwe otwory okienne z ościeżami i szybą w głębi,
## parapety, nadproża, gzymsy, cokół, balkony, witryny sklepów z markizami, dach płaski
## z attyką i urządzeniami albo dwuspadowy z kominami.
## Układ lokalny: front (ulica) w stronę +Z, X wzdłuż fasady, y = 0 na poziomie chodnika.
## Rodzaj powierzchni zapisany w alfie koloru wierzchołka (patrz building_proc.gdshader).

const T_WALL := 0
const T_TRIM := 1
const T_GLASS := 2
const T_PAINT := 3
const T_ROOF := 4
const T_FABRIC := 5

const GROUND_H := 4.0
const FLOOR_H := 3.2

var v := PackedVector3Array()
var nrm := PackedVector3Array()
var col := PackedColorArray()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var idx := PackedInt32Array()
var rng := RandomNumberGenerator.new()
var st := {}           # styl budynku


func _c(c: Color, t: int) -> Color:
	return Color(c.r, c.g, c.b, (t + 0.5) / 8.0)


## Czworokąt a-b-c-d (dowolna kolejność obiegu – kierunek ustala normalna n).
## Dla szyb: uaxis ≠ 0 → UV = położenie względem ucenter (metry, oś uaxis i pion).
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, cl: Color, t: int, ucenter := Vector3.ZERO, uaxis := Vector3.ZERO, s := Vector2.ZERO) -> void:
	var i := v.size()
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tmp := b
		b = d
		d = tmp
	v.append(a)
	v.append(b)
	v.append(c)
	v.append(d)
	var cc := _c(cl, t)
	for p in [a, b, c, d]:
		nrm.append(n)
		col.append(cc)
		uv2.append(s)
		if uaxis == Vector3.ZERO:
			uv.append(Vector2.ZERO)
		else:
			var q: Vector3 = p - ucenter
			uv.append(Vector2(q.dot(uaxis), q.y))
	idx.append(i)
	idx.append(i + 1)
	idx.append(i + 2)
	idx.append(i)
	idx.append(i + 2)
	idx.append(i + 3)


func tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, cl: Color, t: int) -> void:
	var i := v.size()
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tmp := b
		b = c
		c = tmp
	v.append_array([a, b, c])
	var cc := _c(cl, t)
	for k in 3:
		nrm.append(n)
		col.append(cc)
		uv.append(Vector2.ZERO)
		uv2.append(Vector2.ZERO)
	idx.append_array([i, i + 1, i + 2])


## Prostopadłościan wyrównany do osi; skip = pomijane ściany ("-y" dół itd.).
func box(lo: Vector3, hi: Vector3, cl: Color, t: int, skip := "-y") -> void:
	var x0 := lo.x
	var y0 := lo.y
	var z0 := lo.z
	var x1 := hi.x
	var y1 := hi.y
	var z1 := hi.z
	if not skip.contains("+y"):
		quad(Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, cl, t)
	if not skip.contains("-y"):
		quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.DOWN, cl, t)
	if not skip.contains("+x"):
		quad(Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3.RIGHT, cl, t)
	if not skip.contains("-x"):
		quad(Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3.LEFT, cl, t)
	if not skip.contains("+z"):
		quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.BACK, cl, t)
	if not skip.contains("-z"):
		quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3.FORWARD, cl, t)


## Pudełko w układzie fasady: s wzdłuż (oś t), y w górę, o = wysunięcie na zewnątrz (oś n).
func fbox(org: Vector3, t: Vector3, n: Vector3, s0: float, s1: float, y0: float, y1: float, o0: float, o1: float, cl: Color, ty: int, skip_ends := false) -> void:
	var a := org + t * s0 + n * o0
	var b := org + t * s1 + n * o1
	var lo := Vector3(minf(a.x, b.x), y0, minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), y1, maxf(a.z, b.z))
	var sk := "-y"
	if skip_ends:
		sk += "+x-x" if absf(t.x) > 0.5 else "+z-z"
	box(lo, hi, cl, ty, sk)


## Losuje styl budynku. kind = rodzaj wejścia z gry (-1 brak), flat = wymuszony płaski dach.
func make_style(seed: int, floors: int, wall_tint: Color, flat: bool) -> void:
	rng.seed = seed
	var classic := rng.randf() < 0.6
	var trims := [Color(0.9, 0.88, 0.83), Color(0.82, 0.8, 0.76), Color(0.95, 0.94, 0.9), Color(0.62, 0.6, 0.57)]
	var awn := [Color(0.55, 0.12, 0.1), Color(0.12, 0.3, 0.2), Color(0.15, 0.2, 0.4), Color(0.75, 0.55, 0.15), Color(0.3, 0.3, 0.32)]
	var tiles := [Color(0.55, 0.25, 0.16), Color(0.42, 0.2, 0.14), Color(0.25, 0.26, 0.28)]
	st = {
		"floors": floors,
		"classic": classic,
		"wall": wall_tint,
		"trim": trims[rng.randi() % trims.size()] if classic else Color(0.78, 0.78, 0.76),
		"base": Color(0.5, 0.48, 0.45) if rng.randf() < 0.5 else Color(0.66, 0.62, 0.55),
		"frame": 1.0 if rng.randf() < 0.65 else 0.1,
		"win_w": rng.randf_range(1.2, 1.45) if classic else rng.randf_range(1.5, 2.1),
		"win_h": rng.randf_range(1.75, 2.0) if classic else rng.randf_range(1.5, 1.7),
		"bay": rng.randf_range(2.8, 3.3) if classic else rng.randf_range(3.2, 3.8),
		"shops": rng.randf() < 0.75,
		"awning": awn[rng.randi() % awn.size()],
		"awnings": rng.randf() < 0.6,
		"fascia": awn[rng.randi() % awn.size()].darkened(0.3),
		"balc": rng.randf_range(0.15, 0.45) if rng.randf() < 0.65 else 0.0,
		"balc_metal": classic or rng.randf() < 0.3,
		"pitched": (not flat) and classic and floors <= 5 and rng.randf() < 0.55,
		"tile": tiles[rng.randi() % tiles.size()],
		"ac": rng.randf() < 0.35,
		"lit": rng.randf_range(0.18, 0.42),
	}


func height() -> float:
	return GROUND_H + (st.floors - 1) * FLOOR_H


## Buduje całą bryłę W × D. street = lokalne kierunki boków przy ulicy (front +Z zawsze),
## door = czy w środku frontu jest wejście z gry (wtedy zostaje pusta ściana pod drzwi).
func build(W: float, D: float, street: Array, game_door: bool, roof_items: bool) -> ArrayMesh:
	var H := height()
	var pitched: bool = st.pitched
	var top := H if pitched else H + 0.9      # ściany zewnętrzne z attyką
	var sides := [
		[Vector3(0, 0, D / 2.0), Vector3.RIGHT, Vector3.BACK, W],
		[Vector3(0, 0, -D / 2.0), Vector3.LEFT, Vector3.FORWARD, W],
		[Vector3(W / 2.0, 0, 0), Vector3.FORWARD, Vector3.RIGHT, D],
		[Vector3(-W / 2.0, 0, 0), Vector3.BACK, Vector3.LEFT, D],
	]
	for i in 4:
		var sd: Array = sides[i]
		var n: Vector3 = sd[2]
		var is_street := i == 0 or street.has(n)
		_facade(sd[0], sd[1], n, sd[3], top, is_street, i == 0, game_door and i == 0)
	if pitched:
		_pitched_roof(W, D, H)
	else:
		_flat_roof(W, D, H, roof_items)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Jedna elewacja. org = środek u podstawy, t = kierunek „w prawo” patrząc z ulicy, n = na zewnątrz.
func _facade(org: Vector3, t: Vector3, n: Vector3, L: float, top: float, street: bool, front: bool, game_door: bool) -> void:
	var wall: Color = st.wall
	var trim: Color = st.trim
	var base_c: Color = st.base
	var H := height()
	var half_l := L / 2.0
	# Narożniki pokrywają wysunięte elementy ścian frontu/tyłu (oś X), boczne są krótsze.
	var ext := 1.0 if absf(t.x) > 0.5 else 0.0
	# Cokół i gzymsy (na wszystkich bokach, żeby obiegały bryłę).
	fbox(org, t, n, -half_l - 0.06 * ext, half_l + 0.06 * ext, 0.0, 0.55, -0.01, 0.06, base_c, T_TRIM)
	fbox(org, t, n, -half_l - 0.14 * ext, half_l + 0.14 * ext, GROUND_H - 0.12, GROUND_H + 0.14, -0.01, 0.14, trim, T_TRIM)
	if st.pitched:
		fbox(org, t, n, -half_l - 0.4 * ext, half_l + 0.4 * ext, H - 0.35, H + 0.05, -0.01, 0.4, trim, T_TRIM, false)
	else:
		fbox(org, t, n, -half_l - 0.3 * ext, half_l + 0.3 * ext, H - 0.4, H - 0.05, -0.01, 0.3 if st.classic else 0.12, trim, T_TRIM)
		# Czapa attyki.
		fbox(org, t, n, -half_l - 0.05 * ext, half_l + 0.05 * ext, top, top + 0.08, -0.3, 0.05, trim.darkened(0.1), T_TRIM)
		# Wewnętrzna strona attyki.
		var ip := org - n * 0.25
		quad(ip + t * -half_l + Vector3(0, H, 0), ip + t * half_l + Vector3(0, H, 0), ip + t * half_l + Vector3(0, top, 0), ip + t * -half_l + Vector3(0, top, 0), -n, wall.darkened(0.15), T_WALL)
	if st.classic and st.floors > 2:
		# Gzyms podokienny między pierwszym a drugim piętrem.
		var yb := GROUND_H + FLOOR_H
		fbox(org, t, n, -half_l - 0.06 * ext, half_l + 0.06 * ext, yb - 0.05, yb + 0.07, -0.01, 0.06, trim, T_TRIM)

	if not street:
		# Ściana od podwórza: gładka, z rzadkimi małymi oknami.
		var rows: Array = []
		var nb := maxi(1, int(L / 4.0))
		for f in range(1, st.floors):
			var y0 := GROUND_H + (f - 1) * FLOOR_H
			var ops: Array = []
			for b in nb:
				if (b + f) % 2 == 0:
					var c := -half_l + (b + 0.5) * L / nb
					ops.append([c - 0.5, c + 0.5, y0 + 1.1, y0 + 2.3, 0])
			rows.append([y0, y0 + FLOOR_H, ops])
		rows.push_front([0.0, GROUND_H, []])
		_wall_rows(org, t, n, L, top, rows)
		return

	var bay: float = st.bay
	var nb := maxi(1, int(round(L / bay)))
	if front and nb % 2 == 0:
		nb += 1 if L / (nb + 1) > 2.3 else -1
	nb = maxi(nb, 1)
	var bw := L / nb
	var ww: float = minf(st.win_w, bw - 0.9)
	var wh: float = st.win_h
	var mid := nb / 2
	var rows: Array = []
	# Parter: witryny sklepów albo okna mieszkań, w środku frontu drzwi.
	var g_ops: Array = []
	for b in nb:
		var c := -half_l + (b + 0.5) * bw
		if front and b == mid and nb % 2 == 1:
			if not game_door:
				g_ops.append([c - 0.75, c + 0.75, 0.15, 2.6, 3])     # drzwi do klatki
			continue
		if st.shops:
			g_ops.append([c - bw / 2.0 + 0.35, c + bw / 2.0 - 0.35, 0.55, 3.05, 1])
		else:
			g_ops.append([c - ww / 2.0, c + ww / 2.0, 1.25, 1.25 + wh * 0.85, 0])
	rows.append([0.0, GROUND_H, g_ops])
	for f in range(1, st.floors):
		var y0 := GROUND_H + (f - 1) * FLOOR_H
		var ops: Array = []
		for b in nb:
			var c := -half_l + (b + 0.5) * bw
			var balcony: bool = rng.randf() < st.balc and bw > 2.4
			if balcony:
				ops.append([c - minf(ww, 1.1) / 2.0, c + minf(ww, 1.1) / 2.0, y0 + 0.08, y0 + 2.45, 2])
			else:
				ops.append([c - ww / 2.0, c + ww / 2.0, y0 + 0.9, y0 + 0.9 + wh, 0])
		rows.append([y0, y0 + FLOOR_H, ops])
	_wall_rows(org, t, n, L, top, rows)
	# Szyld nad witrynami.
	if st.shops:
		fbox(org, t, n, -half_l + 0.2, half_l - 0.2, 3.2, 3.7, -0.01, 0.1, st.fascia, T_PAINT)


## Rzędy ścian z otworami: row = [y0, y1, [[x0, x1, oy0, oy1, kind], ...]].
func _wall_rows(org: Vector3, t: Vector3, n: Vector3, L: float, top: float, rows: Array) -> void:
	var wall: Color = st.wall
	var half_l := L / 2.0
	for r in rows.size():
		var row: Array = rows[r]
		var y0: float = row[0]
		var y1: float = row[1]
		if r == rows.size() - 1:
			y1 = top
		var ops: Array = row[2]
		var ground := r == 0
		var wc := wall
		var wt := T_WALL
		if ground and st.classic:
			wc = st.trim.darkened(0.05)
			wt = T_TRIM
		var x := -half_l
		for op in ops:
			var ox0: float = op[0]
			var ox1: float = op[1]
			if ox0 > x + 0.001:
				_wq(org, t, n, x, ox0, y0, y1, wc, wt)
			_wq(org, t, n, ox0, ox1, y0, op[2], wc, wt)
			_wq(org, t, n, ox0, ox1, op[3], y1, wc, wt)
			_opening(org, t, n, ox0, ox1, op[2], op[3], op[4])
			x = ox1
		if x < half_l - 0.001:
			_wq(org, t, n, x, half_l, y0, y1, wc, wt)


func _wq(org: Vector3, t: Vector3, n: Vector3, s0: float, s1: float, y0: float, y1: float, c: Color, ty: int) -> void:
	if y1 - y0 < 0.001 or s1 - s0 < 0.001:
		return
	quad(org + t * s0 + Vector3(0, y0, 0), org + t * s1 + Vector3(0, y0, 0), org + t * s1 + Vector3(0, y1, 0), org + t * s0 + Vector3(0, y1, 0), n, c, ty)


## Otwór: ościeża w głąb muru, szyba (lub drzwi) w głębi, parapet, nadproże, balkon, markiza.
## kind: 0 okno, 1 witryna sklepu, 2 drzwi balkonowe, 3 drzwi do klatki.
func _opening(org: Vector3, t: Vector3, n: Vector3, x0: float, x1: float, y0: float, y1: float, kind: int) -> void:
	var dep := 0.22 if kind != 1 else 0.3
	var rev: Color = st.wall.darkened(0.12)
	var rt := T_WALL
	if kind == 1 or (kind == 3 and st.classic):
		rev = st.trim.darkened(0.08)
		rt = T_TRIM
	var a := org + t * x0
	var b := org + t * x1
	var din := -n * dep
	var Y0 := Vector3(0, y0, 0)
	var Y1 := Vector3(0, y1, 0)
	quad(a + Y0, a + Y1, a + Y1 + din, a + Y0 + din, t, rev, rt)
	quad(b + Y0, b + Y1, b + Y1 + din, b + Y0 + din, -t, rev, rt)
	quad(a + Y1, b + Y1, b + Y1 + din, a + Y1 + din, Vector3.DOWN, rev.darkened(0.1), rt)
	quad(a + Y0, b + Y0, b + Y0 + din, a + Y0 + din, Vector3.UP, rev, rt)
	var hw := (x1 - x0) / 2.0
	var hh := (y1 - y0) / 2.0
	if kind == 3:
		quad(a + Y0 + din, b + Y0 + din, b + Y1 + din, a + Y1 + din, n, Color(0.28, 0.18, 0.1) if st.classic else Color(0.15, 0.16, 0.18), T_PAINT)
		# Naświetle nad drzwiami.
		fbox(org, t, n, x0 - 0.12, x1 + 0.12, y1, y1 + 0.2, -0.01, 0.08, st.trim, T_TRIM)
		return
	var seed := rng.randf() * 97.0
	var sill_h := y0 - floorf(y0 / FLOOR_H) * FLOOR_H if y0 > GROUND_H else y0
	var gcol := Color(clampf(hw / 4.0, 0.0, 1.0), clampf(hh / 4.0, 0.0, 1.0), st.frame, 0)
	var ctr := (a + b) / 2.0 + Vector3(0, (y0 + y1) / 2.0, 0) + din
	quad(a + Y0 + din, b + Y0 + din, b + Y1 + din, a + Y1 + din, n, gcol, T_GLASS, ctr, t, Vector2(seed, kind + clampf(sill_h, 0.0, 2.0) * 0.1))
	var trim: Color = st.trim
	if kind == 0:
		fbox(org, t, n, x0 - 0.08, x1 + 0.08, y0 - 0.07, y0, -0.01, 0.09, trim, T_TRIM)
		if st.classic:
			fbox(org, t, n, x0 - 0.16, x1 + 0.16, y1, y1 + 0.2, -0.01, 0.07, trim, T_TRIM)
		elif st.ac and rng.randf() < 0.12:
			fbox(org, t, n, x0 + 0.1, x0 + 0.85, y0 - 0.75, y0 - 0.2, 0.0, 0.45, Color(0.78, 0.78, 0.76), T_PAINT)
	elif kind == 2:
		_balcony(org, t, n, x0, x1, y0)
	elif kind == 1 and st.awnings:
		var aw: Color = st.awning
		var ah := y1 + 0.45
		var al := y1 - 0.15
		var p0 := org + t * (x0 - 0.1)
		var p1 := org + t * (x1 + 0.1)
		var o := n * 1.1
		var tn := (n * 0.6 + Vector3.UP * 1.1).normalized()
		quad(p0 + Vector3(0, ah, 0), p1 + Vector3(0, ah, 0), p1 + Vector3(0, al, 0) + o, p0 + Vector3(0, al, 0) + o, tn, aw, T_FABRIC)
		quad(p0 + Vector3(0, ah, 0), p1 + Vector3(0, ah, 0), p1 + Vector3(0, al, 0) + o, p0 + Vector3(0, al, 0) + o, -tn, aw.darkened(0.35), T_FABRIC)
		quad(p0 + Vector3(0, al, 0) + o, p1 + Vector3(0, al, 0) + o, p1 + Vector3(0, al - 0.28, 0) + o, p0 + Vector3(0, al - 0.28, 0) + o, n, aw, T_FABRIC)
		quad(p0 + Vector3(0, al, 0) + o, p1 + Vector3(0, al, 0) + o, p1 + Vector3(0, al - 0.28, 0) + o, p0 + Vector3(0, al - 0.28, 0) + o, -n, aw.darkened(0.35), T_FABRIC)


func _balcony(org: Vector3, t: Vector3, n: Vector3, x0: float, x1: float, y0: float) -> void:
	var c := (x0 + x1) / 2.0
	var s0 := c - 1.05
	var s1 := c + 1.05
	var fy := y0 - 0.08
	var slab: Color = st.trim.darkened(0.05)
	fbox(org, t, n, s0, s1, fy - 0.16, fy, 0.0, 1.0, slab, T_TRIM, false)
	if st.balc_metal:
		var mc := Color(0.12, 0.12, 0.13)
		fbox(org, t, n, s0, s1, fy + 0.95, fy + 1.0, 0.92, 0.98, mc, T_PAINT)
		fbox(org, t, n, s0, s1, fy + 0.08, fy + 0.12, 0.93, 0.97, mc, T_PAINT)
		for k in 9:
			var sx := lerpf(s0 + 0.03, s1 - 0.03, k / 8.0)
			fbox(org, t, n, sx - 0.015, sx + 0.015, fy, fy + 0.95, 0.935, 0.965, mc, T_PAINT)
		for sx in [s0 + 0.02, s1 - 0.02]:
			fbox(org, t, n, sx - 0.02, sx + 0.02, fy + 0.95, fy + 1.0, 0.0, 0.95, mc, T_PAINT)
	else:
		fbox(org, t, n, s0, s1, fy, fy + 1.0, 0.9, 1.0, slab, T_TRIM)
		fbox(org, t, n, s0, s0 + 0.08, fy, fy + 1.0, 0.0, 0.9, slab, T_TRIM)
		fbox(org, t, n, s1 - 0.08, s1, fy, fy + 1.0, 0.0, 0.9, slab, T_TRIM)


func _flat_roof(W: float, D: float, H: float, items: bool) -> void:
	var rc := Color(0.32, 0.31, 0.3)
	quad(Vector3(-W / 2, H, -D / 2), Vector3(W / 2, H, -D / 2), Vector3(W / 2, H, D / 2), Vector3(-W / 2, H, D / 2), Vector3.UP, rc, T_ROOF)
	if not items:
		return
	# Nadbudówka klatki schodowej, klimatyzatory, wywietrzniki.
	var hx := rng.randf_range(-W / 4.0, W / 4.0)
	var hz := rng.randf_range(-D / 4.0, D / 6.0)
	box(Vector3(hx - 1.6, H, hz - 1.3), Vector3(hx + 1.6, H + 2.6, hz + 1.3), st.wall.darkened(0.1), T_WALL)
	box(Vector3(hx - 1.75, H + 2.6, hz - 1.45), Vector3(hx + 1.75, H + 2.75, hz + 1.45), st.trim, T_TRIM, "")
	for k in rng.randi_range(1, 4):
		var ax := rng.randf_range(-W / 2.0 + 1.5, W / 2.0 - 1.5)
		var az := rng.randf_range(-D / 2.0 + 1.5, D / 2.0 - 1.5)
		if absf(ax - hx) < 2.5 and absf(az - hz) < 2.2:
			continue
		box(Vector3(ax - 0.6, H, az - 0.45), Vector3(ax + 0.6, H + 0.9, az + 0.45), Color(0.72, 0.73, 0.74), T_PAINT)
		box(Vector3(ax - 0.35, H + 0.9, az - 0.35), Vector3(ax + 0.35, H + 0.95, az + 0.35), Color(0.2, 0.2, 0.21), T_PAINT)
	for k in rng.randi_range(2, 5):
		var px := rng.randf_range(-W / 2.0 + 1.0, W / 2.0 - 1.0)
		var pz := rng.randf_range(-D / 2.0 + 1.0, D / 2.0 - 1.0)
		box(Vector3(px - 0.08, H, pz - 0.08), Vector3(px + 0.08, H + 0.7, pz + 0.08), Color(0.55, 0.56, 0.57), T_PAINT)


func _pitched_roof(W: float, D: float, H: float) -> void:
	var tile: Color = st.tile
	var ov := 0.45
	var rh := D * 0.32
	var x0 := -W / 2.0 - 0.25
	var x1 := W / 2.0 + 0.25
	var ridge := H + rh
	for s in [1.0, -1.0]:
		var e0 := Vector3(x0, H - 0.15, s * (D / 2.0 + ov))
		var e1 := Vector3(x1, H - 0.15, s * (D / 2.0 + ov))
		var r0 := Vector3(x0, ridge, 0)
		var r1 := Vector3(x1, ridge, 0)
		var nn := Vector3(0, D / 2.0 + ov, s * (rh + 0.15)).normalized()
		quad(e0, e1, r1, r0, nn, tile, T_ROOF)
		var lo := Vector3(0, -0.12, 0)
		quad(e0 + lo, e1 + lo, r1 + lo, r0 + lo, -nn, st.wall.darkened(0.35), T_WALL)
		quad(e0, e1, e1 + lo, e0 + lo, Vector3(0, 0, s), tile.darkened(0.3), T_PAINT)
	# Szczyty.
	for sx in [W / 2.0, -W / 2.0]:
		tri(Vector3(sx, H, D / 2.0), Vector3(sx, H, -D / 2.0), Vector3(sx, ridge - 0.05, 0), Vector3(signf(sx), 0, 0), st.wall, T_WALL)
	quad(Vector3(x0, ridge + 0.06, -0.12), Vector3(x1, ridge + 0.06, -0.12), Vector3(x1, ridge + 0.06, 0.12), Vector3(x0, ridge + 0.06, 0.12), Vector3.UP, tile.darkened(0.25), T_ROOF)
	# Kominy.
	for k in rng.randi_range(1, 3):
		var cx := rng.randf_range(-W / 2.0 + 1.0, W / 2.0 - 1.0)
		var cz := rng.randf_range(-D / 4.0, D / 4.0)
		var bottom := ridge - absf(cz) / (D / 2.0) * rh - 0.3
		box(Vector3(cx - 0.35, bottom, cz - 0.3), Vector3(cx + 0.35, ridge + 1.0, cz + 0.3), Color(0.55, 0.3, 0.22) if st.classic else st.wall, T_TRIM)
		box(Vector3(cx - 0.42, ridge + 1.0, cz - 0.37), Vector3(cx + 0.42, ridge + 1.1, cz + 0.37), Color(0.3, 0.3, 0.3), T_PAINT, "")
