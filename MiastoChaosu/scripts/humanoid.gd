extends RefCounted
## Postać człowieka: model z kośćmi z Kenney Animated Characters (CC0, www.kenney.nl)
## z jedną z kilku skór (tekstur ubrań) i animacjami stania i biegu. Chód to bieg
## zmiksowany ze staniem i spowolniony (AnimationTree), więc krok płynnie rośnie z prędkością.

const MODEL := "res://assets/characters/characterMedium.fbx"
const ANIMS := {"idle": "res://assets/characters/idle.fbx", "run": "res://assets/characters/run.fbx"}
const SKINS_DIR := "res://assets/characters/skins/"
const CIVILIAN_SKINS := ["survivorFemaleA", "survivorMaleB", "skaterFemaleA", "skaterMaleA"]
const MODEL_HEIGHT := 3.76      # wysokość modelu w jego jednostkach

static var _library: AnimationLibrary
static var _skin_mats := {}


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
		_library.add_animation(key, copy)
		sc.free()
	return _library


static func _skin_material(skin_name: String) -> StandardMaterial3D:
	if not _skin_mats.has(skin_name):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(SKINS_DIR + skin_name + ".png")
		m.roughness = 0.85
		_skin_mats[skin_name] = m
	return _skin_mats[skin_name]


## Buduje postać (stopy na y=0, twarz w stronę +Z). Kolory są ignorowane – wygląd daje skóra
## (skin_name; pusta = losowa skóra cywila). Zwraca dane do animate().
static func build(root: Node3D, _top: Color, _bottom: Color, _skin: Color, _hair: Color, height: float = 1.78, wide: float = 1.0, skin_name: String = "") -> Dictionary:
	if skin_name == "":
		skin_name = CIVILIAN_SKINS[randi() % CIVILIAN_SKINS.size()]
	var s := height / MODEL_HEIGHT
	var body: Node3D = (load(MODEL) as PackedScene).instantiate()
	body.scale = Vector3(s * wide, s, s * wide)
	root.add_child(body)
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _skin_material(skin_name)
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
	return {"body": body, "tree": tree, "skin": skin_name}


## phase – nieużywane (animacja sama się przesuwa), amount 0..1 – jak szybko (0 = stoi, 1 = bieg).
static func animate(j: Dictionary, _phase: float, amount: float) -> void:
	var tree: AnimationTree = j.get("tree")
	if tree == null:
		return
	var b := clampf(amount * 2.6, 0.0, 1.0)
	tree.set("parameters/blend/blend_amount", b)
	tree.set("parameters/scale/scale", 0.55 + amount * 1.05 if b > 0.02 else 1.0)
