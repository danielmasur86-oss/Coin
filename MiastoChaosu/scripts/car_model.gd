extends RefCounted
## Modele aut z Kenney Car Kit (CC0, www.kenney.nl).
## GLB jest wczytywany raz na typ: siatka nadwozia zostaje przeskalowana do realnych
## wymiarów, rozpakowana do listy trójkątów (żeby dało się ją zgniatać przy kolizjach)
## i opisana kolorem wierzchołków: R = lakier (do przemalowania), G = reflektory /
## czerwony kogut, B = światła tylne / niebieski kogut, A = 0 dla szyb.

const DIR := "res://assets/vehicles/"
const COLORMAP := "res://assets/vehicles/Textures/colormap.png"

## Wymiary docelowe (szerokość, wysokość, długość) w metrach.
const TARGET := {
	"sedan": Vector3(1.84, 1.46, 4.6),
	"hatchback-sports": Vector3(1.78, 1.44, 4.1),
	"suv": Vector3(1.95, 1.78, 4.7),
	"suv-luxury": Vector3(1.98, 1.82, 4.9),
	"van": Vector3(2.0, 2.15, 5.0),
	"delivery": Vector3(2.15, 2.75, 5.8),
	"sedan-sports": Vector3(1.9, 1.3, 4.45),
	"police": Vector3(1.86, 1.62, 4.8),
	"taxi": Vector3(1.84, 1.58, 4.6),
}
const CarGen := preload("res://scripts/car_gen.gd")
## true = proceduralne, realistyczne nadwozia (car_gen.gd); false = modele Kenney.
const PROCEDURAL := true
const WHEEL_RADIUS := 0.38
const GROUND_Y := -0.1

static var _cache := {}
static var _img: Image


static func colormap() -> Texture2D:
	return load(COLORMAP)


static func get_model(file: String) -> Dictionary:
	if _cache.has(file):
		return _cache[file]
	if PROCEDURAL:
		_cache[file] = CarGen.generate(file)
		return _cache[file]
	if _img == null:
		_img = colormap().get_image()
		if _img.is_compressed():
			_img.decompress()
	var root: Node3D = (load(DIR + file + ".glb") as PackedScene).instantiate()
	var parts: Array = []        # [mesh, transform względem korzenia]
	var wheels: Array = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var xf := _to_root(mi, root)
		var nm := String(mi.name)
		if nm.begins_with("wheel") and (nm.ends_with("-left") or nm.ends_with("-right")):
			wheels.append([mi.mesh, xf, nm])
		else:
			parts.append([mi.mesh, xf])

	# Obrys nadwozia w układzie modelu.
	var raw := AABB()
	var first := true
	for p in parts:
		var a: AABB = (p[1] as Transform3D) * (p[0] as Mesh).get_aabb()
		raw = a if first else raw.merge(a)
		first = false
	var tgt: Vector3 = TARGET.get(file, Vector3(1.84, 1.46, 4.6))
	# Ziemia modelu to y = 0 (spód kół), więc wysokość liczymy od zera.
	var s := Vector3(tgt.x / raw.size.x, tgt.y / raw.end.y, tgt.z / raw.size.z)
	var off := Vector3(-(raw.position.x + raw.size.x / 2.0) * s.x, GROUND_Y, -(raw.position.z + raw.size.z / 2.0) * s.z)
	var scale_xf := Transform3D(Basis.from_scale(s), off)

	# Rozpakowanie trójkątów.
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	for p in parts:
		var mesh: Mesh = p[0]
		var xf: Transform3D = scale_xf * (p[1] as Transform3D)
		var nb := xf.basis.inverse().transposed()
		for si in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			if idx.is_empty():
				idx.resize(v.size())
				for i in v.size():
					idx[i] = i
			for i in idx:
				verts.append(xf * v[i])
				norms.append((nb * n[i]).normalized())
				uvs.append(uv[i])

	var bb := AABB(verts[0], Vector3.ZERO)
	for v in verts:
		bb = bb.expand(v)

	# Kolor każdego trójkąta z palety i klasyfikacja.
	var tri_n := verts.size() / 3
	var tri_col: Array[Color] = []
	var hue_area := {}
	for t in tri_n:
		var u := (uvs[t * 3] + uvs[t * 3 + 1] + uvs[t * 3 + 2]) / 3.0
		var c := _img.get_pixel(clampi(int(fposmod(u.x, 1.0) * _img.get_width()), 0, _img.get_width() - 1),
			clampi(int(fposmod(u.y, 1.0) * _img.get_height()), 0, _img.get_height() - 1))
		tri_col.append(c)
		if c.s > 0.35 and c.v > 0.35:
			var a := verts[t * 3]
			var area := (verts[t * 3 + 1] - a).cross(verts[t * 3 + 2] - a).length()
			var hk := int(c.h * 36.0)
			hue_area[hk] = hue_area.get(hk, 0.0) + area
	var paint_hue := -1.0
	var best := 0.0
	for hk in hue_area:
		if hue_area[hk] > best:
			best = hue_area[hk]
			paint_hue = (hk + 0.5) / 36.0
	var len_z := bb.size.z
	var paint_luma := 0.0
	var paint_n := 0
	var colors := PackedColorArray()
	colors.resize(verts.size())
	for t in tri_n:
		var c: Color = tri_col[t]
		var cen := (verts[t * 3] + verts[t * 3 + 1] + verts[t * 3 + 2]) / 3.0
		var nz := (norms[t * 3] + norms[t * 3 + 1] + norms[t * 3 + 2]).normalized()
		var paint := 0.0
		var g := 0.0
		var b := 0.0
		var a := 1.0
		var high := cen.y > bb.end.y - 0.32
		if c.b > 0.85 and c.b - c.r > 0.06 and c.v > 0.8:
			a = 0.0                                                    # szyba
		elif cen.z > bb.end.z - len_z * 0.08 and c.r > 0.9 and c.g > 0.7 and c.b < 0.5:
			g = 1.0                                                    # reflektor
		elif cen.z < bb.position.z + len_z * 0.08 and nz.z < -0.3 and c.r > 0.75 and c.g < 0.4:
			b = 1.0                                                    # światło tylne
		elif high and c.s > 0.45 and (c.h < 0.04 or c.h > 0.94):
			g = 0.5                                                    # kogut czerwony
		elif high and c.s > 0.45 and c.h > 0.55 and c.h < 0.72:
			b = 0.5                                                    # kogut niebieski
		elif paint_hue >= 0.0 and c.s > 0.3 and absf(angle_difference(c.h * TAU, paint_hue * TAU)) < 0.45:
			paint = 1.0
			paint_luma += c.get_luminance()
			paint_n += 1
		var col := Color(paint, g, b, a)
		colors[t * 3] = col
		colors[t * 3 + 1] = col
		colors[t * 3 + 2] = col

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var body := ArrayMesh.new()
	body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	# Koła: pozycja środka w układzie auta, siatka wyśrodkowana i przeskalowana do promienia.
	var wheel_out: Array = []
	for wd in wheels:
		var wm: Mesh = wd[0]
		var wxf: Transform3D = wd[1]
		var wa: AABB = wxf * wm.get_aabb()
		var ws := WHEEL_RADIUS / (wa.size.y / 2.0)
		var c_model := wa.get_center()
		var c_car := scale_xf * c_model
		# Siatka koła ma własny układ: przesuwamy ją tak, by jej środek wypadł w zerze węzła koła.
		var local_c := wxf.affine_inverse() * c_model
		var wb := wxf.basis.scaled(Vector3.ONE * ws)
		var mesh_xf := Transform3D(wb, -(wb * local_c))
		wheel_out.append({"mesh": wm, "pos": c_car, "xf": mesh_xf, "half_w": wa.size.x * ws / 2.0, "front": c_car.z > 0.0})

	var out := {
		"body": body,
		"aabb": bb,
		"wheels": wheel_out,
		"recolor": paint_n > 0,
		"paint_luma": paint_luma / maxf(1.0, paint_n),
	}
	root.free()
	_cache[file] = out
	return out


static func _to_root(n: Node3D, root: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf
