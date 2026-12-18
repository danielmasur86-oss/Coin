extends RefCounted
## Realistyczne postacie z siatki MakeHuman (CC0) na szkielecie i animacjach Kenney.
## Siedem wariantów ciała (kobiety i mężczyźni, różna waga, wiek i pochodzenie),
## do tego ubrania, fryzury, kolor skóry, oczu i włosów losowane dla każdej osoby.

const DATA_PATH := "res://assets/people/people.res"
const SHADER := preload("res://shaders/person.gdshader")
const MALE := ["m_avg", "m_avg", "m_fit", "m_heavy", "m_old"]
const FEMALE := ["f_avg", "f_avg", "f_slim", "f_heavy"]
const EYES := [Color8(74, 48, 28), Color8(52, 34, 20), Color8(70, 100, 130), Color8(85, 110, 70), Color8(110, 90, 50)]

static var _data: Resource
static var _meshes := {}
static var _skins := {}
static var _mats := {}
static var _heights := {}


static func data() -> Resource:
	if _data == null:
		_data = load(DATA_PATH)
	return _data


static func is_female(variant: String) -> bool:
	return variant.begins_with("f_")


## Siatka wariantu (z warstwą ubrania, opcjonalnie spódnicą i długimi włosami).
static func mesh(variant: String, skirt: bool, longhair: bool) -> ArrayMesh:
	var key := "%s|%s|%s" % [variant, skirt, longhair]
	if _meshes.has(key):
		return _meshes[key]
	var D := data()
	var v: Dictionary = D.variants[variant]
	var m := ArrayMesh.new()
	var order := ["body", "cloth", "hair"]
	if skirt:
		order.append("skirt")
	if longhair:
		order.append("longhair")
	for sname in order:
		var t: Dictionary = D.topo[sname]
		var s: Dictionary = v["surfaces"][sname]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = s["pos"]
		arr[Mesh.ARRAY_NORMAL] = s["nrm"]
		arr[Mesh.ARRAY_TEX_UV] = t["uv"]
		arr[Mesh.ARRAY_TEX_UV2] = t["uv2"]
		arr[Mesh.ARRAY_COLOR] = t["col"]
		arr[Mesh.ARRAY_BONES] = s.get("bones", t["bones"])
		arr[Mesh.ARRAY_WEIGHTS] = s.get("weights", t["weights"])
		arr[Mesh.ARRAY_INDEX] = t["idx"]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], t.get("lods", {}))
		m.surface_set_name(m.get_surface_count() - 1, sname)
	_meshes[key] = m
	return m


static func skin(variant: String) -> Skin:
	if _skins.has(variant):
		return _skins[variant]
	var D := data()
	var sk := Skin.new()
	var binds: Array = D.variants[variant]["binds"]
	for i in D.bones.size():
		sk.add_named_bind(D.bones[i], binds[i])
	_skins[variant] = sk
	return sk


static func rests(variant: String) -> Array:
	return data().variants[variant]["rests"]


static func _q(c: Color) -> String:
	return "%d,%d,%d" % [int(c.r * 24.0), int(c.g * 24.0), int(c.b * 24.0)]


static func _mat(part: int, look: Dictionary) -> ShaderMaterial:
	var key := str(part) + "|" + ("z%d|" % look.get("blood_seed", 0) if look.get("zombie", 0.0) > 0.0 else "")
	match part:
		0:
			key += _q(look["skin"]) + _q(look["hair"]) + _q(look["eyes"]) + str(look["lipstick"]) + str(look["age"])
		1:
			key += _q(look["top"]) + _q(look["bottom"]) + _q(look["shoes"]) + "%.2f%.2f%.2f%s" % [look["sleeve"], look["leg_cut"], look["waist"], look["stripes"]]
		2:
			key += _q(look["bottom"])
		_:
			key += _q(look["hair"]) + "%.2f%.2f" % [look["hair_cut"], look["bald"]]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("part", part)
	m.set_shader_parameter("skin", look["skin"])
	m.set_shader_parameter("hair", look["hair"])
	m.set_shader_parameter("eye_col", look["eyes"])
	m.set_shader_parameter("top_col", look["top"])
	m.set_shader_parameter("bottom_col", look["bottom"])
	m.set_shader_parameter("shoe_col", look["shoes"])
	m.set_shader_parameter("sleeve", look["sleeve"])
	m.set_shader_parameter("leg_cut", look["leg_cut"])
	m.set_shader_parameter("waist", look["waist"])
	m.set_shader_parameter("hair_cut", look["hair_cut"])
	m.set_shader_parameter("bald", look["bald"])
	m.set_shader_parameter("stripes", 1.0 if look["stripes"] else 0.0)
	m.set_shader_parameter("lipstick", look["lipstick"])
	m.set_shader_parameter("age", look["age"])
	m.set_shader_parameter("zombie", look.get("zombie", 0.0))
	m.set_shader_parameter("blood_seed", float(look.get("blood_seed", 0)) * 13.7)
	_mats[key] = m
	return m


## Losowy (albo częściowo podany) wygląd osoby.
static func random_look(top: Color, bottom: Color, skin_c: Color, hair_c: Color, female := -1) -> Dictionary:
	var fem := randf() < 0.5 if female < 0 else female == 1
	var variant: String = (FEMALE if fem else MALE)[randi() % (FEMALE if fem else MALE).size()]
	var old := variant == "m_old" or variant.ends_with("heavy") and randf() < 0.4
	if old and randf() < 0.6:
		hair_c = Color(0.55, 0.53, 0.5).lerp(Color(0.8, 0.79, 0.76), randf())
	var skirt := fem and randf() < 0.35
	var shoes := [Color(0.06, 0.05, 0.05), Color(0.25, 0.15, 0.08), Color(0.85, 0.85, 0.83), Color(0.12, 0.12, 0.14)]
	return {
		"variant": variant, "skin": skin_c, "hair": hair_c, "eyes": EYES[randi() % EYES.size()],
		"top": top, "bottom": bottom, "shoes": shoes[randi() % shoes.size()],
		"sleeve": 0.28 if randf() < 0.45 else 1.0,
		"leg_cut": 0.0 if skirt else (0.42 if randf() < 0.15 else 1.0),
		"waist": 0.34, "stripes": randf() < 0.15,
		"skirt": skirt,
		"longhair": fem and randf() < 0.75,
		"hair_cut": (0.0 if not fem else -0.05) + (0.1 if old and not fem else 0.0),
		"bald": 0.75 if (old and not fem and randf() < 0.6) else 9.0,
		"lipstick": 1.0 if fem and randf() < 0.3 else 0.0,
		"age": 0.8 if old else 0.0,
	}


## Podmienia siatkę postaci Kenney (body = instancja characterMedium) na realistyczną osobę.
## Zwraca {height, min_y} w układzie body (do skalowania i postawienia na ziemi).
static func apply(body: Node3D, look: Dictionary) -> Dictionary:
	var variant: String = look["variant"]
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	var r: Array = rests(variant)
	for i in r.size():
		sk.set_bone_rest(i, r[i])
	sk.reset_bone_poses()
	var mi: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0]
	var m := mesh(variant, look["skirt"], look["longhair"])
	mi.mesh = m
	mi.skin = skin(variant)
	mi.material_override = null
	for si in m.get_surface_count():
		var part: int = ["body", "cloth", "hair", "skirt", "longhair"].find(m.surface_get_name(si))
		mi.set_surface_override_material(si, _mat(part, look))
	# Wysokość w układzie body.
	var to_body := Transform3D.IDENTITY
	var node: Node = mi
	while node != body and node != null:
		to_body = (node as Node3D).transform * to_body
		node = node.get_parent()
	if not _heights.has(variant):
		var pos: PackedVector3Array = data().variants[variant]["surfaces"]["body"]["pos"]
		var lo := INF
		var hi := -INF
		for p in pos:
			var y := (to_body * p).y
			lo = minf(lo, y)
			hi = maxf(hi, y)
		_heights[variant] = {"height": hi - lo, "min_y": lo}
	return _heights[variant]
