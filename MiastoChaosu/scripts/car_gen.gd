extends RefCounted
## Proceduralne nadwozia aut (zamiast zabawkowych modeli): bryła „wyciągnięta” z przekrojów
## wzdłuż auta – profil boczny (maska, szyba, dach, bagażnik), zaokrąglony obrys z góry,
## zwężająca się kabina, nadkola nad kołami. Szyby, uszczelki, zderzaki, światła, grill,
## lusterka i felgi aluminiowe. Format wyniku jak w car_model.gd (lista trójkątów z kolorami:
## R = lakier, G = reflektor / kogut czerwony, B = światło tylne / kogut niebieski, A = 0 szyba),
## a UV.x to numer materiału dla shadera (0 lakier, 1 czarny plastik, 2 chrom, 3 klosz reflektora,
## 4 klosz tylny, 5 grill, 6 tablica / podświetlenie, 7 drugi kolor lakieru).

const WHEEL_RADIUS := 0.38
const GROUND_Y := -0.1

## Profil boczny: pary (t od tyłu 0 do przodu 1, wysokość dachu w m).
const TYPES := {
	"sedan": {"size": Vector3(1.84, 1.46, 4.6), "belt": 0.98, "glass": Vector2(0.2, 0.8), "wheels": Vector2(0.17, 0.8),
		"prof": [[0.0, 0.62], [0.025, 0.9], [0.07, 0.99], [0.2, 1.02], [0.27, 1.06], [0.41, 1.43], [0.6, 1.46], [0.75, 1.03], [0.88, 0.93], [0.97, 0.82], [1.0, 0.68]]},
	"hatchback-sports": {"size": Vector3(1.78, 1.44, 4.1), "belt": 0.96, "glass": Vector2(0.06, 0.8), "wheels": Vector2(0.15, 0.82),
		"prof": [[0.0, 0.66], [0.025, 0.98], [0.06, 1.24], [0.15, 1.41], [0.55, 1.44], [0.73, 1.0], [0.88, 0.89], [0.97, 0.79], [1.0, 0.66]]},
	"suv": {"size": Vector3(1.95, 1.78, 4.7), "belt": 1.16, "glass": Vector2(0.05, 0.8), "wheels": Vector2(0.17, 0.81),
		"prof": [[0.0, 0.8], [0.025, 1.2], [0.06, 1.68], [0.12, 1.76], [0.6, 1.78], [0.74, 1.2], [0.9, 1.1], [0.975, 0.96], [1.0, 0.75]]},
	"suv-luxury": {"size": Vector3(1.98, 1.82, 4.9), "belt": 1.18, "glass": Vector2(0.05, 0.8), "wheels": Vector2(0.17, 0.81),
		"prof": [[0.0, 0.82], [0.025, 1.2], [0.07, 1.7], [0.13, 1.8], [0.6, 1.82], [0.75, 1.22], [0.9, 1.12], [0.975, 0.98], [1.0, 0.76]]},
	"van": {"size": Vector3(2.0, 2.15, 5.0), "belt": 1.3, "glass": Vector2(0.03, 0.84), "wheels": Vector2(0.15, 0.82),
		"prof": [[0.0, 0.9], [0.015, 2.05], [0.04, 2.13], [0.7, 2.15], [0.83, 1.45], [0.94, 1.16], [0.985, 1.0], [1.0, 0.82]]},
	"delivery": {"size": Vector3(2.15, 2.75, 5.8), "belt": 1.5, "glass": Vector2(0.68, 0.86), "wheels": Vector2(0.17, 0.83),
		"prof": [[0.0, 1.0], [0.012, 2.7], [0.03, 2.75], [0.655, 2.75], [0.665, 2.3], [0.8, 2.3], [0.87, 1.5], [0.97, 1.32], [1.0, 0.95]]},
	"sedan-sports": {"size": Vector3(1.9, 1.3, 4.45), "belt": 0.88, "glass": Vector2(0.25, 0.72), "wheels": Vector2(0.16, 0.8),
		"prof": [[0.0, 0.66], [0.03, 0.9], [0.17, 0.96], [0.3, 1.18], [0.45, 1.3], [0.56, 1.28], [0.71, 0.88], [0.88, 0.76], [0.97, 0.66], [1.0, 0.56]]},
	"police": {"size": Vector3(1.86, 1.5, 4.8), "belt": 1.0, "glass": Vector2(0.2, 0.8), "wheels": Vector2(0.17, 0.8),
		"prof": [[0.0, 0.64], [0.025, 0.92], [0.07, 1.01], [0.2, 1.04], [0.27, 1.08], [0.41, 1.47], [0.6, 1.5], [0.75, 1.05], [0.88, 0.95], [0.97, 0.84], [1.0, 0.7]]},
	"kombi": {"size": Vector3(1.82, 1.5, 4.75), "belt": 0.99, "glass": Vector2(0.05, 0.8), "wheels": Vector2(0.16, 0.8),
		"prof": [[0.0, 0.64], [0.02, 0.98], [0.05, 1.4], [0.1, 1.48], [0.58, 1.5], [0.75, 1.04], [0.88, 0.94], [0.97, 0.82], [1.0, 0.68]]},
	"compact": {"size": Vector3(1.68, 1.5, 3.7), "belt": 0.98, "glass": Vector2(0.06, 0.78), "wheels": Vector2(0.14, 0.84),
		"prof": [[0.0, 0.66], [0.02, 1.0], [0.06, 1.38], [0.14, 1.48], [0.52, 1.5], [0.72, 1.06], [0.88, 0.94], [0.97, 0.82], [1.0, 0.66]]},
	"pickup": {"size": Vector3(1.96, 1.86, 5.35), "belt": 1.18, "glass": Vector2(0.4, 0.78), "wheels": Vector2(0.16, 0.8),
		"prof": [[0.0, 0.82], [0.02, 1.12], [0.38, 1.12], [0.405, 1.8], [0.44, 1.86], [0.62, 1.86], [0.74, 1.24], [0.9, 1.14], [0.975, 1.0], [1.0, 0.78]]},
	"coupe": {"size": Vector3(1.86, 1.34, 4.4), "belt": 0.92, "glass": Vector2(0.22, 0.74), "wheels": Vector2(0.16, 0.81),
		"prof": [[0.0, 0.66], [0.03, 0.92], [0.15, 0.98], [0.26, 1.1], [0.44, 1.33], [0.56, 1.34], [0.72, 0.94], [0.88, 0.82], [0.97, 0.7], [1.0, 0.58]]},
	"taxi": {"size": Vector3(1.84, 1.46, 4.6), "belt": 0.98, "glass": Vector2(0.2, 0.8), "wheels": Vector2(0.17, 0.8),
		"prof": [[0.0, 0.62], [0.025, 0.9], [0.07, 0.99], [0.2, 1.02], [0.27, 1.06], [0.41, 1.43], [0.6, 1.46], [0.75, 1.03], [0.88, 0.93], [0.97, 0.82], [1.0, 0.68]]},
}

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var uvs := PackedVector2Array()


static func generate(file: String) -> Dictionary:
	var g = new()
	return g._make(file)


func _yt(prof: Array, t: float) -> float:
	for i in prof.size() - 1:
		var a: Array = prof[i]
		var b: Array = prof[i + 1]
		if t <= b[0]:
			var f := (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-4)
			f = f * f * (3.0 - 2.0 * f)
			return lerpf(a[1], b[1], f)
	return prof[prof.size() - 1][1]


func _tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color, mat: int) -> void:
	# Godot: przód trójkąta = kolejność zgodna z ruchem wskazówek zegara.
	var fn := (b - a).cross(c - a)
	if fn.dot(na + nb + nc) > 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
	verts.append(a)
	verts.append(b)
	verts.append(c)
	norms.append(na)
	norms.append(nb)
	norms.append(nc)
	for k in 3:
		cols.append(col)
		uvs.append(Vector2(mat, 0))


func _quad_flat(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, mat: int) -> void:
	_tri(a, b, c, n, n, n, col, mat)
	_tri(a, c, d, n, n, n, col, mat)


func _box(lo: Vector3, hi: Vector3, col: Color, mat: int) -> void:
	var x0 := lo.x
	var y0 := lo.y
	var z0 := lo.z
	var x1 := hi.x
	var y1 := hi.y
	var z1 := hi.z
	_quad_flat(Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col, mat)
	_quad_flat(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.DOWN, col, mat)
	_quad_flat(Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3.RIGHT, col, mat)
	_quad_flat(Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3.LEFT, col, mat)
	_quad_flat(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.BACK, col, mat)
	_quad_flat(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3.FORWARD, col, mat)


func _make(file: String) -> Dictionary:
	var spec: Dictionary = TYPES.get(file, TYPES["sedan"])
	var size: Vector3 = spec["size"]
	var L := size.z
	var W0 := size.x / 2.0
	var prof: Array = spec["prof"]
	var belt: float = spec["belt"]
	var gl: Vector2 = spec["glass"]
	var wt: Vector2 = spec["wheels"]
	var g0 := GROUND_Y
	var wheel_cy := g0 + WHEEL_RADIUS
	var wz := [-L / 2.0 + wt.x * L, -L / 2.0 + wt.y * L]
	var arch_r := WHEEL_RADIUS + 0.07

	# Rozkład przekrojów: gęściej przy końcach i nadkolach.
	var ts: Array[float] = []
	var ns := 64
	for i in ns + 1:
		var u := float(i) / ns
		ts.append(0.5 - 0.5 * cos(u * PI))
	# Przekroje: punkty prawej połowy od dołu na środku do środka dachu.
	var K := 13
	var grid: Array = []           # [slice][k] Vector3 (prawa strona)
	var info: Array = []           # [yt, glass_zone, windscreen, belt]
	for i in ts.size():
		var t: float = ts[i]
		var z := -L / 2.0 + t * L
		var yt := _yt(prof, t) + g0
		var d := minf(t, 1.0 - t) * L               # odległość od końca auta
		var round_k := 1.0 - pow(1.0 - minf(d / 0.45, 1.0), 2.0)
		var W := W0 * (0.84 + 0.16 * round_k)
		# Spód: próg 0.24 m nad ziemią, wyżej na końcach i w nadkolach.
		var yb := g0 + 0.24 + (1.0 - minf(d / 0.6, 1.0)) * 0.18
		# Nadkole: łuk nad kołem wycięty w dolnej części boku (bok powyżej zostaje płaski).
		var arch_y := -10.0
		for zw in wz:
			var dz: float = absf(z - zw)
			if dz < arch_r:
				arch_y = maxf(arch_y, wheel_cy + sqrt(arch_r * arch_r - dz * dz) * 0.95)
		var bl := minf(belt + g0, yt - 0.02)
		var has_gh := yt > bl + 0.12 and t >= gl.x and t <= gl.y
		var slope := absf(_yt(prof, minf(t + 0.01, 1.0)) - _yt(prof, maxf(t - 0.01, 0.0))) / (0.02 * L)
		var screen := has_gh and slope > 0.45
		var Wr := W * 0.8 if yt > bl + 0.12 else W * 0.9
		var pts: Array[Vector3] = []
		pts.append(Vector3(0, yb, z))
		pts.append(Vector3(W - 0.14, yb, z))
		pts.append(Vector3(W - 0.04, yb + 0.05, z))
		pts.append(Vector3(W, yb + 0.16, z))
		pts.append(Vector3(W + 0.015, lerpf(yb + 0.16, bl, 0.55), z))
		pts.append(Vector3(W, bl - 0.08, z))
		pts.append(Vector3(W - 0.04, bl, z))
		pts.append(Vector3(lerpf(W - 0.07, Wr, 0.08), lerpf(bl, yt, 0.04), z))
		pts.append(Vector3(lerpf(W - 0.07, Wr, 0.5), lerpf(bl, yt, 0.5), z))
		pts.append(Vector3(lerpf(W - 0.07, Wr, 0.92), lerpf(bl, yt, 0.9), z))
		pts.append(Vector3(Wr - 0.05, yt - 0.015, z))
		pts.append(Vector3(Wr * 0.5, yt, z))
		pts.append(Vector3(0, yt + 0.005, z))
		if arch_y > yb:
			for k in 4:
				pts[k].y = maxf(pts[k].y, arch_y)
			pts[4].y = maxf(pts[4].y, arch_y + 0.07)
		grid.append(pts)
		info.append([yt, has_gh, screen, bl, yb])

	# Gładkie normalne z siatki.
	var nrm: Array = []
	for i in grid.size():
		var row: Array[Vector3] = []
		for k in K:
			var p0: Vector3 = grid[maxi(i - 1, 0)][k]
			var p1: Vector3 = grid[mini(i + 1, grid.size() - 1)][k]
			var q0: Vector3 = grid[i][maxi(k - 1, 0)]
			var q1: Vector3 = grid[i][mini(k + 1, K - 1)]
			var n := (q1 - q0).cross(p1 - p0).normalized()
			# Na zewnątrz: dla prawej połowy +x / +y.
			var mid: Vector3 = grid[i][k]
			var c := Vector3(0, (info[i][0] + info[i][4]) / 2.0, mid.z)
			if n.dot(mid - c) < 0.0:
				n = -n
			row.append(n)
		nrm.append(row)

	var paint := Color(1, 0, 0, 1)
	var black := Color(0, 0, 0, 1)
	var glass := Color(0, 0, 0, 0)
	var bpil_z := -L / 2.0 + (gl.x + gl.y) * 0.5 * L
	for i in grid.size() - 1:
		var gh: bool = info[i][1] and info[i + 1][1]
		var scr: bool = info[i][2] or info[i + 1][2]
		var zc: float = (grid[i][0].z + grid[i + 1][0].z) / 2.0
		for k in K - 1:
			var col := paint
			var mat := 0
			if k == 0:
				col = black
				mat = 1
			elif k == 1:
				col = black
				mat = 1
			elif k == 6:
				col = black if gh else paint
				mat = 1 if gh else 0
			elif k >= 7 and k <= 8:
				if gh:
					col = glass
					mat = 1
					if not scr and absf(zc - bpil_z) < 0.07 and file != "delivery":
						col = black
			elif k >= 9:
				if gh and scr:
					col = glass
					mat = 1
			for side in [1.0, -1.0]:
				var m := Vector3(side, 1, 1)
				var a: Vector3 = grid[i][k] * m
				var b: Vector3 = grid[i][k + 1] * m
				var c: Vector3 = grid[i + 1][k + 1] * m
				var d: Vector3 = grid[i + 1][k] * m
				var na: Vector3 = nrm[i][k] * m
				var nb: Vector3 = nrm[i][k + 1] * m
				var nc: Vector3 = nrm[i + 1][k + 1] * m
				var nd: Vector3 = nrm[i + 1][k] * m
				_tri(a, b, c, na, nb, nc, col, mat)
				_tri(a, c, d, na, nc, nd, col, mat)
	# Zaślepki przodu i tyłu.
	for e in [0, grid.size() - 1]:
		var pts: Array = grid[e]
		var fz: float = pts[0].z
		var dirz := 1.0 if e > 0 else -1.0
		var n := Vector3(0, 0, dirz)
		var cen := Vector3(0, (info[e][0] + info[e][4]) / 2.0, fz)
		for k in K - 1:
			for side in [1.0, -1.0]:
				var m := Vector3(side, 1, 1)
				_tri(cen, pts[k] * m, pts[k + 1] * m, n, n, n, paint, 0)
	_details(file, grid, info, W0, L, g0, wz)

	var bb := AABB(verts[0], Vector3.ZERO)
	for v in verts:
		bb = bb.expand(v)
	# Lusterka nie poszerzają kolizji ani obrysu.
	bb.position.x = -(W0 + 0.02)
	bb.size.x = 2.0 * (W0 + 0.02)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	var body := ArrayMesh.new()
	body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var wheel_mesh := _wheel_mesh(file == "delivery" or file == "van")
	var wheels: Array = []
	var track := W0 - 0.17
	for zi in 2:
		for s in [1.0, -1.0]:
			var xf := Transform3D.IDENTITY if s > 0.0 else Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
			wheels.append({"mesh": wheel_mesh, "pos": Vector3(s * track, wheel_cy, wz[zi]), "xf": xf, "half_w": 0.12, "front": zi == 1, "own_mat": true})
	return {"body": body, "aabb": bb, "wheels": wheels, "recolor": true, "paint_luma": 0.5, "proc": true}


## Wysokość dachu w danym z (przybliżona – do rozmieszczenia detali).
func _slice_at(grid: Array, z: float) -> int:
	var best := 0
	for i in grid.size():
		if absf(grid[i][0].z - z) < absf(grid[best][0].z - z):
			best = i
	return best


func _details(file: String, grid: Array, info: Array, W0: float, L: float, g0: float, wz: Array) -> void:
	var last := grid.size() - 1
	var fz: float = grid[last][0].z
	var rz: float = grid[0][0].z
	var fpts: Array = grid[last]
	var rpts: Array = grid[0]
	var fW: float = fpts[3].x
	var rW: float = rpts[3].x
	var f_top: float = info[last][0]
	var f_bot: float = info[last][4]
	var r_top: float = info[0][0]
	var r_bot: float = info[0][4]
	var head := Color(0, 1, 0, 1)
	var tail := Color(0, 0, 1, 1)
	var black := Color(0, 0, 0, 1)
	var paint := Color(1, 0, 0, 1)
	# Reflektory i grill na przodzie.
	var hy0 := f_top - 0.17
	var hy1 := f_top + 0.02
	for s in [1.0, -1.0]:
		_box(Vector3(minf(s * (fW - 0.01), s * (fW - 0.5)), hy0, fz - 0.16), Vector3(maxf(s * (fW - 0.01), s * (fW - 0.5)), hy1, fz + 0.012), head, 3)
	_box(Vector3(-fW + 0.48, lerpf(f_bot, f_top, 0.32), fz - 0.03), Vector3(fW - 0.48, hy1 - 0.02, fz + 0.012), black, 5)
	_box(Vector3(-fW + 0.15, f_bot + 0.02, fz - 0.03), Vector3(fW - 0.15, f_bot + 0.14, fz + 0.01), black, 1)
	# Światła tylne, tablica rejestracyjna, dolna listwa zderzaka.
	var ty0 := lerpf(r_bot, r_top, 0.5)
	var ty1 := r_top - 0.04
	for s in [1.0, -1.0]:
		_box(Vector3(minf(s * (rW - 0.01), s * (rW - 0.42)), ty0, rz - 0.012), Vector3(maxf(s * (rW - 0.01), s * (rW - 0.42)), ty1, rz + 0.14), tail, 4)
	_box(Vector3(-0.26, lerpf(r_bot, r_top, 0.25), rz - 0.012), Vector3(0.26, lerpf(r_bot, r_top, 0.25) + 0.12, rz + 0.02), black, 6)
	_box(Vector3(-0.27, f_bot + 0.16, fz - 0.02), Vector3(0.27, f_bot + 0.28, fz + 0.02), black, 6)
	_box(Vector3(-rW + 0.12, r_bot + 0.02, rz - 0.01), Vector3(rW - 0.12, r_bot + 0.13, rz + 0.03), black, 1)
	# Lusterka przy podstawie przedniej szyby.
	var gl: Vector2 = TYPES.get(file, TYPES["sedan"])["glass"]
	var mz := -L / 2.0 + gl.y * L - 0.12
	var mi := _slice_at(grid, mz)
	var my: float = info[mi][3] + 0.08
	var mw: float = grid[mi][5].x
	for s in [1.0, -1.0]:
		_box(Vector3(minf(s * (mw - 0.03), s * (mw + 0.15)), my, mz - 0.04), Vector3(maxf(s * (mw - 0.03), s * (mw + 0.15)), my + 0.1, mz + 0.05), paint, 0)
	# Klamki drzwi i listwa progowa.
	for s in [1.0, -1.0]:
		for hz in [-0.1, 0.85]:
			var hi := _slice_at(grid, hz)
			var hw: float = grid[hi][5].x
			var hy: float = info[hi][3] - 0.13
			_box(Vector3(minf(s * hw, s * (hw + 0.02)), hy, hz - 0.1), Vector3(maxf(s * hw, s * (hw + 0.02)), hy + 0.035, hz + 0.08), Color(0, 0, 0, 1), 2)
	if file == "police":
		# Belka świetlna na dachu: lewa połowa czerwona, prawa niebieska.
		var ri := _slice_at(grid, -0.1)
		var ry: float = info[ri][0]
		_box(Vector3(-0.62, ry, -0.28), Vector3(-0.02, ry + 0.13, 0.05), Color(0, 0.5, 0, 1), 3)
		_box(Vector3(0.02, ry, -0.28), Vector3(0.62, ry + 0.13, 0.05), Color(0, 0, 0.5, 1), 3)
		_box(Vector3(-0.66, ry - 0.01, -0.3), Vector3(0.66, ry + 0.02, 0.07), black, 1)
		# Drzwi w drugim kolorze (biały pas).
		for s in [1.0, -1.0]:
			for i in grid.size() - 1:
				var z0: float = grid[i][0].z
				var z1: float = grid[i + 1][0].z
				if z0 < -1.1 or z1 > 1.0:
					continue
				var a: Vector3 = grid[i][4]
				var b: Vector3 = grid[i][5]
				var c: Vector3 = grid[i + 1][5]
				var d: Vector3 = grid[i + 1][4]
				var off := Vector3(0.004, 0, 0)
				var m := Vector3(s, 1, 1)
				var n := Vector3(s, 0, 0)
				_quad_flat((a + off) * m, (b + off) * m, (c + off) * m, (d + off) * m, n, paint, 7)
	elif file == "taxi":
		var ri := _slice_at(grid, -0.1)
		var ry: float = info[ri][0]
		_box(Vector3(-0.32, ry, -0.2), Vector3(0.32, ry + 0.2, 0.05), Color(0, 0, 0, 1), 6)


## Koło: opona (guma z bokiem) i felga aluminiowa z pięcioma ramionami. Oś wzdłuż X,
## felga po stronie +X (koła lewe są obracane o 180°).
func _wheel_mesh(steel: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 28
	var R := WHEEL_RADIUS
	var tire := [Vector2(-0.12, 0.25), Vector2(-0.125, 0.33), Vector2(-0.11, 0.37), Vector2(-0.07, R), Vector2(0.07, R), Vector2(0.11, 0.37), Vector2(0.125, 0.33), Vector2(0.12, 0.25)]
	_revolve(st, tire, seg, Color(0.035, 0.035, 0.038))
	var rim_c := Color(0.55, 0.56, 0.58) if steel else Color(0.75, 0.76, 0.78)
	var barrel := [Vector2(0.12, 0.25), Vector2(0.105, 0.245), Vector2(0.03, 0.24)]
	_revolve(st, barrel, seg, rim_c * 0.8)
	# Tarcza za ramionami (ciemna – „głębia” felgi z hamulcem).
	_disc(st, 0.03, 0.245, seg, Color(0.08, 0.08, 0.09), 1.0)
	# Ramiona.
	var nsp := 5 if not steel else 8
	for k in nsp:
		var ang := TAU * k / nsp
		var dir := Vector2(cos(ang), sin(ang))
		var perp := Vector2(-dir.y, dir.x)
		var w0 := 0.045 if not steel else 0.03
		var w1 := 0.03 if not steel else 0.02
		var p0 := dir * 0.06
		var p1 := dir * 0.24
		var xs := 0.1
		var xb := 0.06
		var quad := [Vector3(xs, (p0 + perp * w0).y, (p0 + perp * w0).x), Vector3(xs, (p1 + perp * w1).y, (p1 + perp * w1).x),
			Vector3(xs, (p1 - perp * w1).y, (p1 - perp * w1).x), Vector3(xs, (p0 - perp * w0).y, (p0 - perp * w0).x)]
		_sq(st, quad[0], quad[1], quad[2], quad[3], Vector3.RIGHT, rim_c)
		for e in 4:
			var a: Vector3 = quad[e]
			var b: Vector3 = quad[(e + 1) % 4]
			var nn := Vector3(0, (a + b).y, (a + b).z).normalized()
			_sq(st, a, b, b - Vector3(xs - xb, 0, 0), a - Vector3(xs - xb, 0, 0), nn, rim_c * 0.85)
	# Piasta.
	_disc(st, 0.105, 0.065, 12, rim_c * 0.9, 1.0)
	var m := st.commit()
	var tm := StandardMaterial3D.new()
	tm.vertex_color_use_as_albedo = true
	tm.roughness = 0.45
	tm.metallic = 0.35
	m.surface_set_material(0, tm)
	return m


func _sq(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	var lst := [a, b, c, a, c, d]
	if (b - a).cross(c - a).dot(n) > 0.0:
		lst = [a, c, b, a, d, c]
	for p in lst:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(p)


func _revolve(st: SurfaceTool, prof: Array, seg: int, col: Color) -> void:
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		for j in prof.size() - 1:
			var p: Vector2 = prof[j]
			var q: Vector2 = prof[j + 1]
			var v00 := Vector3(p.x, cos(a0) * p.y, sin(a0) * p.y)
			var v01 := Vector3(q.x, cos(a0) * q.y, sin(a0) * q.y)
			var v11 := Vector3(q.x, cos(a1) * q.y, sin(a1) * q.y)
			var v10 := Vector3(p.x, cos(a1) * p.y, sin(a1) * p.y)
			var dp := q - p
			var nr := Vector2(dp.y, -dp.x).normalized()     # (x, promień)
			if nr.y < 0.0 or (absf(nr.y) < 0.01 and p.x < 0.0 and nr.x > 0.0):
				nr = -nr
			var am := (a0 + a1) / 2.0
			var n := Vector3(nr.x, cos(am) * nr.y, sin(am) * nr.y).normalized()
			_sq(st, v00, v01, v11, v10, n, col)


func _disc(st: SurfaceTool, x: float, r: float, seg: int, col: Color, nx: float) -> void:
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var c := Vector3(x, 0, 0)
		var p0 := Vector3(x, cos(a0) * r, sin(a0) * r)
		var p1 := Vector3(x, cos(a1) * r, sin(a1) * r)
		var n := Vector3(nx, 0, 0)
		var lst := [c, p0, p1]
		if (p0 - c).cross(p1 - c).dot(n) > 0.0:
			lst = [c, p1, p0]
		for p in lst:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(p)
