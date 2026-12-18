extends RefCounted
## Postać człowieka: model z kośćmi z Kenney Animated Characters (CC0, www.kenney.nl)
## z jedną z kilku skór (tekstur ubrań) i animacjami stania i biegu. Chód to bieg
## zmiksowany ze staniem i spowolniony (AnimationTree), więc krok płynnie rośnie z prędkością.

const MODEL := "res://assets/characters/characterMedium.fbx"
const ANIMS := {"idle": "res://assets/characters/idle.fbx", "run": "res://assets/characters/run.fbx"}
const SKINS_DIR := "res://assets/characters/skins/"
const CIVILIAN_SKINS := ["survivorFemaleA", "survivorMaleB", "skaterFemaleA", "skaterMaleA"]
const MODEL_HEIGHT := 3.76      # wysokość oryginalnego modelu w jego jednostkach

## Proporcje „dorosłego” zamiast „chibi”: skala kości w jej własnym układzie (Y = wzdłuż kości).
## Głowa mniejsza, nogi i ręce dłuższe, tułów i kończyny smuklejsze.
const SHAPE := {
	"Hips": Vector3(0.9, 1.0, 0.92),
	"Spine": Vector3(0.88, 1.05, 0.9),
	"Chest": Vector3(0.88, 1.05, 0.9),
	"UpperChest": Vector3(0.9, 1.04, 0.9),
	"Neck": Vector3(0.75, 0.95, 0.75),
	"Head": Vector3(0.54, 0.54, 0.54),
	"LeftShoulder": Vector3(0.9, 0.95, 0.9), "RightShoulder": Vector3(0.9, 0.95, 0.9),
	"LeftArm": Vector3(0.8, 1.2, 0.8), "RightArm": Vector3(0.8, 1.2, 0.8),
	"LeftForeArm": Vector3(0.8, 1.18, 0.8), "RightForeArm": Vector3(0.8, 1.18, 0.8),
	"LeftHand": Vector3(0.78, 0.78, 0.78), "RightHand": Vector3(0.78, 0.78, 0.78),
	"LeftUpLeg": Vector3(0.84, 1.4, 0.84), "RightUpLeg": Vector3(0.84, 1.4, 0.84),
	"LeftLeg": Vector3(0.8, 1.42, 0.8), "RightLeg": Vector3(0.8, 1.42, 0.8),
	"LeftFoot": Vector3(0.85, 0.85, 0.85), "RightFoot": Vector3(0.85, 0.85, 0.85),
}
## Kości, których skala przechodzi na dzieci (palce, czubek głowy, palce stóp).
const SHAPE_INHERIT := ["Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]

## Typy budowy ciała (mnożniki szerokości/grubości kości): przeciętna, szczupła, tęga, wysportowana.
const BODY_TYPES := [
	{},
	{"Hips": Vector3(0.92, 1, 0.92), "Spine": Vector3(0.9, 1, 0.88), "Chest": Vector3(0.9, 1, 0.88), "UpperChest": Vector3(0.92, 1, 0.9),
		"LeftArm": Vector3(0.88, 1, 0.88), "RightArm": Vector3(0.88, 1, 0.88), "LeftUpLeg": Vector3(0.88, 1, 0.88), "RightUpLeg": Vector3(0.88, 1, 0.88)},
	{"Hips": Vector3(1.15, 1, 1.18), "Spine": Vector3(1.2, 1, 1.3), "Chest": Vector3(1.15, 1, 1.22), "UpperChest": Vector3(1.08, 1, 1.1), "Neck": Vector3(1.15, 1, 1.15),
		"LeftArm": Vector3(1.12, 1, 1.12), "RightArm": Vector3(1.12, 1, 1.12), "LeftUpLeg": Vector3(1.15, 1, 1.15), "RightUpLeg": Vector3(1.15, 1, 1.15)},
	{"Hips": Vector3(0.95, 1, 0.95), "Spine": Vector3(0.95, 1, 0.95), "Chest": Vector3(1.06, 1, 1.05), "UpperChest": Vector3(1.14, 1, 1.06),
		"LeftArm": Vector3(1.1, 1, 1.1), "RightArm": Vector3(1.1, 1, 1.1), "LeftForeArm": Vector3(1.06, 1, 1.06), "RightForeArm": Vector3(1.06, 1, 1.06)},
]
## Kolory skóry i włosów w teksturach (sRGB) – punkt odniesienia dla podmiany odcienia.
const SKIN_REF := {"survivorFemaleA": Color8(124, 81, 58)}
const HAIR_REF := {"skaterMaleA": Color8(77, 22, 14), "survivorMaleB": Color8(163, 104, 65), "survivorFemaleA": Color8(34, 25, 21)}
const CHAR_SHADER := preload("res://shaders/character.gdshader")
const People := preload("res://scripts/people.gd")
const ArmPose := preload("res://scripts/arm_pose.gd")

static var _library: AnimationLibrary
static var _skin_mats := {}
static var _shaped_by := {}     # typ budowy → {mesh, skin, rests, height, lift}
static var _shaped := {}


static func _get_library() -> AnimationLibrary:
	if _library != null:
		return _library
	_library = AnimationLibrary.new()
	for key in ANIMS:
		var sc: Node = (load(ANIMS[key]) as PackedScene).instantiate()
		var ap: AnimationPlayer = sc.find_child("AnimationPlayer", true, false)
		var best: Animation = null
		for a in ap.get_animation_list():
			var an := ap.get_animation(a)
			if best == null or an.length > best.length:
				best = an
		var copy: Animation = best.duplicate(true)
		copy.loop_mode = Animation.LOOP_LINEAR
		_straighten(copy, 0.3 if key == "idle" else 0.72, 0.2 if key == "idle" else 0.5)
		_library.add_animation(key, copy)
		sc.free()
	return _library


## Animacje z paczki mają mocno ugięte kolana (pasują do krępych postaci). Dla ludzkich proporcji
## zmniejszamy ugięcie nóg (f) i podnosimy biodra (hip = ile zostaje z obniżenia).
static func _straighten(a: Animation, f: float, hip: float) -> void:
	var m: Node = (load(MODEL) as PackedScene).instantiate()
	var sk: Skeleton3D = m.find_child("Skeleton3D", true, false)
	for t in a.get_track_count():
		var bn := str(a.track_get_path(t)).get_slice(":", 1)
		var bi := sk.find_bone(bn)
		if bi < 0:
			continue
		var rest := sk.get_bone_rest(bi)
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D and (bn.ends_with("UpLeg") or bn.ends_with("Leg") or bn.ends_with("Foot") or bn == "Hips"):
			var rq := rest.basis.get_rotation_quaternion()
			for k in a.track_get_key_count(t):
				var q: Quaternion = a.track_get_key_value(t, k)
				var d: Quaternion = rq.inverse() * q
				a.track_set_key_value(t, k, rq * Quaternion.IDENTITY.slerp(d, f))
		elif a.track_get_type(t) == Animation.TYPE_POSITION_3D and bn == "HipsCtrl":
			for k in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, k)
				v.z = rest.origin.z - (rest.origin.z - v.z) * hip
				a.track_set_key_value(t, k, v)
	m.free()


## Materiał skóry; tone/hair = kolory docelowe (alfa 0 = bez zmian), hue = obrót barwy ubrań.
static func _skin_material(skin_name: String, tone := Color(0, 0, 0, 0), hair := Color(0, 0, 0, 0), hue := -1.0) -> ShaderMaterial:
	var key := "%s|%s|%s|%.2f" % [skin_name, tone.to_html(), hair.to_html(), hue]
	if not _skin_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = CHAR_SHADER
		m.set_shader_parameter("albedo_tex", load(SKINS_DIR + skin_name + ".png"))
		var recolor := tone.a > 0.0
		m.set_shader_parameter("recolor", 1.0 if recolor else 0.0)
		if recolor:
			var sr: Color = SKIN_REF.get(skin_name, Color8(245, 142, 109))
			var hr: Color = HAIR_REF.get(skin_name, Color8(34, 15, 15))
			m.set_shader_parameter("skin_ref", Vector3(sr.r, sr.g, sr.b))
			m.set_shader_parameter("hair_ref", Vector3(hr.r, hr.g, hr.b))
			m.set_shader_parameter("skin_new", Vector3(tone.r, tone.g, tone.b))
			var hc := hair if hair.a > 0.0 else hr
			m.set_shader_parameter("hair_new", Vector3(hc.r, hc.g, hc.b))
			m.set_shader_parameter("cloth_hue", maxf(hue, 0.0))
			var h := absi(hash(key))
			m.set_shader_parameter("cloth_sat", 0.75 + float(h % 50) / 100.0)
			m.set_shader_parameter("cloth_val", 0.75 + float((h / 50) % 40) / 100.0)
		_skin_mats[key] = m
	return _skin_mats[key]


## Raz na grę przelicza model na ludzkie proporcje: nowe pozycje spoczynkowe kości,
## przesunięte wierzchołki siatki (każdy według wag swoich kości) i nowe macierze wiązań skóry.
## Animacje obracają tylko kości, więc działają bez zmian.
static func _get_shaped(body: Node, btype: int = 0) -> Dictionary:
	if _shaped_by.has(btype):
		return _shaped_by[btype]
	var extra: Dictionary = BODY_TYPES[btype]
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	var mi: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0]
	var n := sk.get_bone_count()
	var eff: Array[Vector3] = []
	var passdown: Array[Vector3] = []
	var rests: Array[Transform3D] = []
	var g_old: Array[Transform3D] = []
	var g_new: Array[Transform3D] = []
	for i in n:
		var par := sk.get_bone_parent(i)
		var bname := sk.get_bone_name(i)
		var own: Vector3 = SHAPE.get(bname, Vector3.ONE) * extra.get(bname, Vector3.ONE)
		var inh: Vector3 = passdown[par] if par >= 0 else Vector3.ONE
		eff.append(inh * own)
		passdown.append(inh * own if bname in SHAPE_INHERIT else inh)
		var r := sk.get_bone_rest(i)
		if par >= 0:
			r.origin = eff[par] * r.origin
		rests.append(r)
		g_old.append(sk.get_bone_global_rest(i))
		g_new.append(g_new[par] * r if par >= 0 else r)
	var deform: Array[Transform3D] = []
	for i in n:
		deform.append(g_new[i] * Transform3D(Basis.from_scale(eff[i]), Vector3.ZERO) * g_old[i].affine_inverse())

	var skin: Skin = mi.skin
	var bind_bone: Array[int] = []
	var m := Transform3D.IDENTITY
	var have_m := false
	for b in skin.get_bind_count():
		var bi := sk.find_bone(skin.get_bind_name(b))
		if bi < 0:
			bi = skin.get_bind_bone(b)
		bind_bone.append(bi)
		if bi >= 0 and not have_m:
			m = g_old[bi] * skin.get_bind_pose(b)
			have_m = true
	var mi_inv := m.affine_inverse()
	var new_skin := Skin.new()
	for b in skin.get_bind_count():
		var bi := bind_bone[b]
		var pose := g_new[bi].affine_inverse() * m if bi >= 0 else skin.get_bind_pose(b)
		new_skin.add_named_bind(skin.get_bind_name(b), pose)

	var to_body := Transform3D.IDENTITY
	var node: Node = mi
	while node != body and node != null:
		to_body = (node as Node3D).transform * to_body
		node = node.get_parent()
	var old_min := INF
	var new_min := INF
	var new_max := -INF
	var mesh := ArrayMesh.new()
	for si in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var tans: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var vc := verts.size()
		var per := bones.size() / maxi(vc, 1)
		for v in vc:
			var acc := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
			var wsum := 0.0
			for k in per:
				var w := weights[v * per + k]
				if w <= 0.0:
					continue
				var bi := bind_bone[bones[v * per + k]]
				if bi < 0:
					continue
				var d := deform[bi]
				acc.basis.x += d.basis.x * w
				acc.basis.y += d.basis.y * w
				acc.basis.z += d.basis.z * w
				acc.origin += d.origin * w
				wsum += w
			if wsum <= 0.0:
				continue
			acc.basis.x /= wsum
			acc.basis.y /= wsum
			acc.basis.z /= wsum
			acc.origin /= wsum
			var full := mi_inv * acc * m
			old_min = minf(old_min, (to_body * verts[v]).y)
			verts[v] = full * verts[v]
			var p := (to_body * verts[v]).y
			new_min = minf(new_min, p)
			new_max = maxf(new_max, p)
			var nb := full.basis.inverse().transposed()
			if norms.size() == vc:
				norms[v] = (nb * norms[v]).normalized()
			if tans.size() == vc * 4:
				var t := (full.basis * Vector3(tans[v * 4], tans[v * 4 + 1], tans[v * 4 + 2])).normalized()
				tans[v * 4] = t.x
				tans[v * 4 + 1] = t.y
				tans[v * 4 + 2] = t.z
		arr[Mesh.ARRAY_VERTEX] = verts
		if norms.size() == vc:
			arr[Mesh.ARRAY_NORMAL] = norms
		if tans.size() == vc * 4:
			arr[Mesh.ARRAY_TANGENT] = tans
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		mesh.surface_set_material(si, mi.mesh.surface_get_material(si))
	var res := {"mesh": mesh, "skin": new_skin, "rests": rests,
		"height": new_max - new_min, "lift": old_min - new_min}
	_shaped_by[btype] = res
	if btype == 0:
		_shaped = res
	return res


static func model_height() -> float:
	if _shaped.is_empty():
		return MODEL_HEIGHT
	return _shaped.get("height", MODEL_HEIGHT)


## Wygląd postaci z nazwą (gracz, ludzie we wnętrzach): stały wariant ciała i ubranie.
const PRESETS := {
	"criminalMaleA": {"variant": "m_avg", "sleeve": 1.0, "shoes": Color(0.07, 0.06, 0.06)},
	"survivorFemaleA": {"variant": "f_avg", "top": Color(0.18, 0.42, 0.46), "bottom": Color(0.16, 0.17, 0.22), "skin": Color(0.55, 0.38, 0.28), "hair": Color(0.06, 0.04, 0.03), "longhair": true},
	"survivorMaleB": {"variant": "m_heavy", "top": Color(0.42, 0.33, 0.24), "bottom": Color(0.2, 0.2, 0.22), "skin": Color(0.86, 0.66, 0.54), "hair": Color(0.35, 0.22, 0.12)},
	"skaterFemaleA": {"variant": "f_slim", "top": Color(0.68, 0.18, 0.28), "bottom": Color(0.12, 0.13, 0.2), "skin": Color(0.9, 0.72, 0.6), "hair": Color(0.12, 0.07, 0.04), "longhair": true},
	"skaterMaleA": {"variant": "m_fit", "top": Color(0.18, 0.28, 0.6), "bottom": Color(0.25, 0.25, 0.27), "skin": Color(0.42, 0.28, 0.2), "hair": Color(0.04, 0.03, 0.03)},
}


## Buduje postać (stopy na y=0, twarz w stronę +Z): realistyczna osoba MakeHuman (people.gd)
## na szkielecie Kenney. Cywile (bez nazwy) dostają losowe ciało, ubranie i fryzurę
## w podanych kolorach; nazwane postacie mają stały wygląd. Zwraca dane do animate().
static func build(root: Node3D, _top: Color, _bottom: Color, _skin: Color, _hair: Color, height: float = 1.78, wide: float = 1.0, skin_name: String = "", zombie := false) -> Dictionary:
	var look: Dictionary
	if skin_name == "" or not PRESETS.has(skin_name):
		look = People.random_look(_top, _bottom, _skin, _hair)
	else:
		var st := randi()
		seed(hash(skin_name))
		look = People.random_look(_top, _bottom, _skin, _hair, 1 if People.is_female(PRESETS[skin_name]["variant"]) else 0)
		seed(st)
		for k in PRESETS[skin_name]:
			look[k] = PRESETS[skin_name][k]
		look["skirt"] = false
		look["leg_cut"] = 1.0
		if not look.has("longhair") or not People.is_female(look["variant"]):
			look["longhair"] = look.get("longhair", false)
	if zombie:
		look["zombie"] = 1.0
		look["blood_seed"] = randi() % 4
		look["lipstick"] = 0.0
		look["longhair"] = look["longhair"] and randf() < 0.6
		look["top"] = (look["top"] as Color).darkened(0.35)
		look["bottom"] = (look["bottom"] as Color).darkened(0.3)
	if People.is_female(look["variant"]):
		height *= 0.93
	var body: Node3D = (load(MODEL) as PackedScene).instantiate()
	var info := People.apply(body, look)
	var s := height / float(info["height"])
	body.scale = Vector3(s * wide, s, s * wide)
	body.position.y = -float(info["min_y"]) * s
	root.add_child(body)
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 80.0

	var ap := AnimationPlayer.new()
	body.add_child(ap)
	ap.root_node = NodePath("..")
	ap.add_animation_library("", _get_library())

	var tree := AnimationTree.new()
	var bt := AnimationNodeBlendTree.new()
	var idle := AnimationNodeAnimation.new()
	idle.animation = "idle"
	var run := AnimationNodeAnimation.new()
	run.animation = "run"
	var blend := AnimationNodeBlend2.new()
	var scale := AnimationNodeTimeScale.new()
	bt.add_node("idle", idle, Vector2(0, 0))
	bt.add_node("run", run, Vector2(0, 150))
	bt.add_node("blend", blend, Vector2(200, 50))
	bt.add_node("scale", scale, Vector2(400, 50))
	bt.connect_node("blend", 0, "idle")
	bt.connect_node("blend", 1, "run")
	bt.connect_node("scale", 0, "blend")
	bt.connect_node("output", 0, "scale")
	tree.tree_root = bt
	body.add_child(tree)
	tree.anim_player = tree.get_path_to(ap)
	tree.active = true
	tree.set("parameters/blend/blend_amount", 0.0)
	tree.set("parameters/scale/scale", 1.0)
	var arms := ArmPose.new()
	(body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).add_child(arms)
	return {"body": body, "tree": tree, "skin": skin_name, "look": look, "arms": arms}


## phase – nieużywane (animacja sama się przesuwa), amount 0..1 – jak szybko (0 = stoi, 1 = bieg).
static func animate(j: Dictionary, _phase: float, amount: float) -> void:
	var tree: AnimationTree = j.get("tree")
	if tree == null:
		return
	var b := clampf(amount * 2.6, 0.0, 1.0)
	tree.set("parameters/blend/blend_amount", b)
	tree.set("parameters/scale/scale", 0.55 + amount * 1.05 if b > 0.02 else 1.0)
