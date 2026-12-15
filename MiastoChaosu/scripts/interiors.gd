extends Node3D
## Wnętrza budynków: sklep całodobowy, mieszkanie (kryjówka) i hol biurowca.
## Leżą pod miastem i są widoczne tylko wtedy, gdy gracz jest w środku. Drzwi z szyldem
## na ulicy przenoszą gracza do środka (z wygaszeniem ekranu), drzwi wyjściowe z powrotem.
## Meble: Kenney Furniture Kit, produkty: Kenney Food Kit (CC0, www.kenney.nl).

const Humanoid := preload("res://scripts/humanoid.gd")
const FLOOR_SHADER := preload("res://shaders/interior_floor.gdshader")

enum Kind { SHOP, FLAT, OFFICE }
const NAMES := ["Sklep 24h", "Mieszkanie", "Biurowiec"]
const SIGNS := ["SKLEP 24h", "MIESZKANIA", "BIURO"]
const COLORS := [Color(0.35, 1.0, 0.45), Color(1.0, 0.75, 0.35), Color(0.6, 0.85, 1.0)]
const Y := -100.0
const FURN := "res://assets/interior/furniture/"
const FOOD := "res://assets/interior/food/"
const TEX := "res://assets/textures/"
const S := 2.0                  # skala mebli Kenney (1 jednostka ≈ 2 m)
const DOOR_W := 1.6
const DOOR_H := 2.4
const ROB_COOLDOWN := 120.0

var main
var rooms := {}                 # Kind -> {root, entry, spots: [{pos, r, text, fn}]}
var current := -1
var door := {}                  # drzwi na ulicy, którymi gracz wszedł
var busy := false

var _win_mat: StandardMaterial3D
var _tv_mat: StandardMaterial3D
var _tv_on := true
var _win_t := 0.0
var _robbed := {}               # id drzwi -> czas gry, od którego znów można
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _mat_cache := {}


func _ready() -> void:
	_rng.seed = 77
	_win_mat = StandardMaterial3D.new()
	_win_mat.albedo_color = Color.BLACK
	_win_mat.roughness = 0.05
	_win_mat.emission_enabled = true
	_win_mat.emission = Color(0.6, 0.75, 0.9)
	_tv_mat = StandardMaterial3D.new()
	_tv_mat.albedo_color = Color.BLACK
	_tv_mat.roughness = 0.1
	_tv_mat.emission_enabled = true
	_tv_mat.emission = Color(0.4, 0.6, 1.0)
	_build_shop(Vector3(0, Y, 0))
	_build_flat(Vector3(60, Y, 0))
	_build_office(Vector3(130, Y, 0))
	for k in rooms:
		rooms[k].root.visible = false


# ---------- Wejście / wyjście ----------

func enter(d: Dictionary) -> void:
	if busy:
		return
	busy = true
	door = d
	main.hud.fade(_do_enter)


func _do_enter() -> void:
	current = door.kind
	for k in rooms:
		rooms[k].root.visible = k == current
	main.indoors = true
	main.door_proxy.global_position = door.pos
	main.player.global_position = rooms[current].entry
	main.player.velocity = Vector3.ZERO
	main.player.model.rotation.y = 0.0
	main.cam_rig.yaw = PI
	main.cam_rig.pitch = -0.22
	main.atmosphere.refresh()
	busy = false
	Game.notify.emit(NAMES[current], COLORS[current])


func leave() -> void:
	if busy:
		return
	busy = true
	main.hud.fade(_do_leave)


func _do_leave() -> void:
	var face: Vector3 = door.face
	main.indoors = false
	for k in rooms:
		rooms[k].root.visible = false
	current = -1
	main.player.global_position = door.pos + Vector3(0, 0.3, 0)
	main.player.velocity = Vector3.ZERO
	main.player.model.rotation.y = atan2(face.x, face.z)
	main.cam_rig.yaw = atan2(-face.x, -face.z)
	main.cam_rig.pitch = -0.2
	main.atmosphere.refresh()
	busy = false


## Najbliższe miejsce interakcji w środku (albo drzwi wyjściowe).
func _spot() -> Variant:
	if current < 0:
		return null
	var pp: Vector3 = main.player.global_position
	var best = null
	var best_d := INF
	for s in rooms[current].spots:
		var d := Vector2(pp.x - s.pos.x, pp.z - s.pos.z).length()
		if d < s.r and d < best_d:
			best_d = d
			best = s
	return best


func hint_text() -> String:
	var s = _spot()
	if s == null:
		return ""
	var txt: String = s.text.call() if s.text is Callable else s.text
	if txt == "":
		return ""
	return ("[F] " if not main.hud.touch_enabled else "") + txt


func interact() -> void:
	var s = _spot()
	if s != null and not busy:
		s.fn.call()


func _process(delta: float) -> void:
	_clock += delta
	if current < 0:
		return
	# Okna pokazują niebo zgodnie z porą dnia i pogodą.
	_win_t -= delta
	if _win_t <= 0.0:
		_win_t = 0.5
		var sky = main.atmosphere.sky_mat
		var c: Color = sky.sky_horizon_color.lerp(sky.sky_top_color, 0.35)
		_win_mat.emission = c
		_win_mat.emission_energy_multiplier = lerpf(1.3, 0.6, Game.night)
	if current == Kind.FLAT and _tv_on:
		var f := 0.75 + 0.25 * sin(_clock * 7.0) * sin(_clock * 2.3 + 1.0)
		if fmod(_clock, 4.0) < delta * 2.0:
			_tv_mat.emission = Color.from_hsv(_rng.randf(), 0.5, 1.0)
		_tv_mat.emission_energy_multiplier = 1.4 * f


# ---------- Akcje ----------

func _rob_text() -> String:
	var id: int = door.get("id", 0)
	if _clock < _robbed.get(id, -1.0):
		return "Kasa pusta – kasjer się trzęsie"
	return "Okradnij kasę (policja!)"


func _rob() -> void:
	var id: int = door.get("id", 0)
	if _clock < _robbed.get(id, -1.0):
		return
	_robbed[id] = _clock + ROB_COOLDOWN
	var cash := _rng.randi_range(120, 320)
	Game.add_money(cash)
	Game.add_wanted(2)
	main.hud.big_message("NAPAD! +$%d" % cash, Color(1, 0.35, 0.3))
	Game.notify.emit("Kasjer wcisnął cichy alarm – uciekaj!", Color(1, 0.5, 0.4))


func _buy_drink() -> void:
	if Game.money < 3:
		Game.notify.emit("Napój kosztuje $3 – brak kasy.", Color(1, 0.7, 0.5))
		return
	Game.add_money(-3)
	Game.notify.emit("Zimna cola. Kupiona uczciwie!", Color(0.6, 1.0, 0.6))


func _sleep_text() -> String:
	return "Prześpij się do rana (zgubisz pościg)"


func _sleep() -> void:
	busy = true
	main.hud.fade(_do_sleep, 1.2)


func _do_sleep() -> void:
	main.atmosphere.hour = 8.0
	Game.set_wanted(0)
	if main.mission.state != main.mission.State.PAUSE:
		main.mission.fail("zaspałeś")
	main.atmosphere.refresh()
	main.hud.big_message("8:00 – wyspany", Color(1, 0.9, 0.6))
	busy = false


func _tv() -> void:
	_tv_on = not _tv_on
	_tv_mat.emission_energy_multiplier = 1.4 if _tv_on else 0.0
	_tv_mat.albedo_color = Color.BLACK


func _coffee() -> void:
	if Game.money < 2:
		Game.notify.emit("Kawa kosztuje $2.", Color(1, 0.7, 0.5))
		return
	Game.add_money(-2)
	Game.notify.emit("Kawa z automatu. Smakuje jak tektura, ale działa.", Color(0.9, 0.8, 0.6))


func _elevator() -> void:
	Game.notify.emit("Winda w przeglądzie technicznym. Zapraszamy jutro.", Color(0.8, 0.85, 1.0))


func _reception() -> void:
	Game.notify.emit("Recepcja: „Pan na rozmowę o pracę? Proszę poczekać.”", Color(0.8, 0.9, 1.0))


# ---------- Budowa ----------

func _mat(key: String, make: Callable) -> Material:
	if not _mat_cache.has(key):
		_mat_cache[key] = make.call()
	return _mat_cache[key]


func _wall_mat(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	# Gładko malowana ściana: kolor farby + delikatna faktura tynku z mapy normalnych.
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(TEX + "plaster_normal.jpg")
	m.normal_scale = 0.35
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.3
	m.roughness = 0.9
	return m


func _plain(c: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func _floor_mat(mode: int, a: Color, b: Color, tile: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FLOOR_SHADER
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("color_a", a)
	m.set_shader_parameter("color_b", b)
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("tex", load(TEX + "concrete_color.jpg"))
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, collide: bool = true) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		sb.position = pos
		parent.add_child(sb)
	return mi


func _light(parent: Node3D, pos: Vector3, rng_m: float, energy: float, col: Color = Color(1.0, 0.92, 0.8)) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.omni_range = rng_m
	l.light_energy = energy
	l.light_color = col
	l.omni_attenuation = 0.8
	parent.add_child(l)


## Pokój: podłoga, sufit, ściany z otworem na drzwi w ścianie z = 0 (wejście).
## Pokój zajmuje x ∈ [-w/2, w/2], z ∈ [0, d]. Zwraca korzeń pokoju.
func _room(kind: int, origin: Vector3, size: Vector3, wall: Material, flr: Material, ceil_c: Color) -> Node3D:
	var root := Node3D.new()
	root.position = origin
	add_child(root)
	var w := size.x
	var h := size.y
	var d := size.z
	var t := 0.3
	_box(root, Vector3(w + 2 * t, t, d + 2 * t), Vector3(0, -t / 2.0, d / 2.0), flr)
	_box(root, Vector3(w + 2 * t, t, d + 2 * t), Vector3(0, h + t / 2.0, d / 2.0), _plain(ceil_c, 0.95))
	_box(root, Vector3(t, h, d), Vector3(-w / 2.0 - t / 2.0, h / 2.0, d / 2.0), wall)
	_box(root, Vector3(t, h, d), Vector3(w / 2.0 + t / 2.0, h / 2.0, d / 2.0), wall)
	_box(root, Vector3(w, h, t), Vector3(0, h / 2.0, d + t / 2.0), wall)
	# Ściana wejściowa z otworem drzwi.
	var side := (w - DOOR_W) / 2.0
	_box(root, Vector3(side, h, t), Vector3(-w / 2.0 + side / 2.0, h / 2.0, -t / 2.0), wall)
	_box(root, Vector3(side, h, t), Vector3(w / 2.0 - side / 2.0, h / 2.0, -t / 2.0), wall)
	_box(root, Vector3(DOOR_W, h - DOOR_H, t), Vector3(0, DOOR_H + (h - DOOR_H) / 2.0, -t / 2.0), wall)
	# Drzwi wyjściowe (zamknięte skrzydło w otworze) i zielony znak WYJŚCIE.
	var frame_m := _plain(Color(0.2, 0.21, 0.23), 0.5, 0.4)
	_box(root, Vector3(DOOR_W + 0.2, 0.12, 0.36), Vector3(0, DOOR_H + 0.06, -0.12), frame_m, false)
	_box(root, Vector3(0.1, DOOR_H, 0.36), Vector3(-DOOR_W / 2.0 - 0.05, DOOR_H / 2.0, -0.12), frame_m, false)
	_box(root, Vector3(0.1, DOOR_H, 0.36), Vector3(DOOR_W / 2.0 + 0.05, DOOR_H / 2.0, -0.12), frame_m, false)
	_box(root, Vector3(DOOR_W, DOOR_H, 0.06), Vector3(0, DOOR_H / 2.0, -0.25), _plain(Color(0.12, 0.14, 0.16), 0.15, 0.5))
	_box(root, Vector3(DOOR_W - 0.3, DOOR_H - 0.5, 0.02), Vector3(0, DOOR_H / 2.0 + 0.1, -0.21), _win_mat, false)
	_box(root, Vector3(0.5, 0.06, 0.06), Vector3(0.45, 1.05, -0.18), _plain(Color(0.75, 0.75, 0.78), 0.2, 1.0), false)
	var ex := Label3D.new()
	ex.text = "WYJŚCIE"
	ex.font_size = 40
	ex.pixel_size = 0.006
	ex.modulate = Color(0.3, 1.0, 0.4)
	ex.outline_size = 0
	ex.position = Vector3(0, DOOR_H + 0.3, 0.02)
	root.add_child(ex)
	# Listwy przypodłogowe.
	var bb := _plain(Color(0.25, 0.22, 0.2), 0.6)
	_box(root, Vector3(w, 0.1, 0.03), Vector3(0, 0.05, d - 0.015), bb, false)
	_box(root, Vector3(0.03, 0.1, d), Vector3(-w / 2.0 + 0.015, 0.05, d / 2.0), bb, false)
	_box(root, Vector3(0.03, 0.1, d), Vector3(w / 2.0 - 0.015, 0.05, d / 2.0), bb, false)
	rooms[kind] = {"root": root, "entry": origin + Vector3(0, 0.1, 1.3), "spots": [
		{"pos": origin + Vector3(0, 0, 0.6), "r": 1.6, "text": "Wyjdź na ulicę", "fn": leave}]}
	return root


## Okno z widokiem na niebo (świecący panel + rama) na ścianie bocznej lub tylnej.
func _window(root: Node3D, pos: Vector3, size: Vector2, along_x: bool) -> void:
	var fm := _plain(Color(0.92, 0.92, 0.9), 0.5)
	var dpt := 0.04
	if along_x:
		_box(root, Vector3(size.x, size.y, dpt), pos, _win_mat, false)
		_box(root, Vector3(size.x + 0.2, 0.1, 0.12), pos + Vector3(0, size.y / 2.0, 0), fm, false)
		_box(root, Vector3(size.x + 0.3, 0.08, 0.25), pos - Vector3(0, size.y / 2.0, 0), fm, false)
		_box(root, Vector3(0.08, size.y, 0.1), pos, fm, false)
		_box(root, Vector3(0.1, size.y, 0.12), pos + Vector3(size.x / 2.0, 0, 0), fm, false)
		_box(root, Vector3(0.1, size.y, 0.12), pos - Vector3(size.x / 2.0, 0, 0), fm, false)
	else:
		_box(root, Vector3(dpt, size.y, size.x), pos, _win_mat, false)
		_box(root, Vector3(0.12, 0.1, size.x + 0.2), pos + Vector3(0, size.y / 2.0, 0), fm, false)
		_box(root, Vector3(0.25, 0.08, size.x + 0.3), pos - Vector3(0, size.y / 2.0, 0), fm, false)
		_box(root, Vector3(0.1, size.y, 0.08), pos, fm, false)
		_box(root, Vector3(0.12, size.y, 0.1), pos + Vector3(0, 0, size.x / 2.0), fm, false)
		_box(root, Vector3(0.12, size.y, 0.1), pos - Vector3(0, 0, size.x / 2.0), fm, false)


## Wymiary sceny GLB w jej własnym układzie (suma AABB wszystkich siatek).
func _scene_aabb(sc: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var inv := sc.global_transform.affine_inverse()
	var stack: Array[Node] = [sc]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is VisualInstance3D:
			var vi := n as VisualInstance3D
			var ab := (inv * vi.global_transform) * vi.get_aabb()
			out = ab if first else out.merge(ab)
			first = false
		for c in n.get_children():
			stack.append(c)
	return out


## Mebel / przedmiot z pliku GLB postawiony środkiem podstawy w `pos`, obrócony o `yaw` (stopnie).
## Przód modeli Kenney patrzy w +Z. `s` = skala, `collide` = pudło kolizji.
func _put(root: Node3D, file: String, pos: Vector3, yaw: float = 0.0, s: float = S, collide: bool = true) -> Node3D:
	var holder := Node3D.new()
	root.add_child(holder)
	var sc: Node3D = load(file).instantiate()
	holder.add_child(sc)
	var ab := _scene_aabb(sc)
	sc.scale = Vector3.ONE * s
	sc.position = -Vector3(ab.get_center().x, ab.position.y, ab.get_center().z) * s
	holder.position = pos
	holder.rotation.y = deg_to_rad(yaw)
	if collide:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = ab.size * s
		cs.shape = sh
		cs.position.y = ab.size.y * s / 2.0
		sb.add_child(cs)
		holder.add_child(sb)
	holder.set_meta("size", ab.size * s)
	return holder


## Wiele kopii małego przedmiotu (np. produkty na półkach) jako jeden MultiMesh.
## `items` = [[pozycja środka podstawy, obrót w stopniach], ...].
func _multi(root: Node3D, file: String, items: Array, s: float) -> void:
	var sc: Node3D = load(file).instantiate()
	root.add_child(sc)
	var ab := _scene_aabb(sc)
	var mi: MeshInstance3D = sc.find_children("*", "MeshInstance3D", true, false)[0]
	var node_xf := sc.global_transform.affine_inverse() * mi.global_transform
	var mesh: Mesh = mi.mesh
	sc.queue_free()
	var c := Vector3(ab.get_center().x, ab.position.y, ab.get_center().z)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		var p: Vector3 = items[i][0]
		var t := Transform3D(Basis(Vector3.UP, deg_to_rad(items[i][1])).scaled(Vector3.ONE * s), p) * Transform3D(Basis(), -c) * node_xf
		mm.set_instance_transform(i, t)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	root.add_child(mmi)


func _npc(root: Node3D, pos: Vector3, yaw: float, skin: String) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = deg_to_rad(yaw)
	root.add_child(n)
	var j := Humanoid.build(n, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, 1.72, 1.0, skin)
	Humanoid.animate(j, 0.0, 0.0)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	sb.add_child(cs)
	n.add_child(sb)


func _ceiling_panel(root: Node3D, pos: Vector3, size: Vector2) -> void:
	_box(root, Vector3(size.x, 0.05, size.y), pos, _mat("panel", func() -> Material: return _glow(Color(1.0, 0.97, 0.9), 2.2)), false)


# --- Sklep całodobowy ---

func _build_shop(o: Vector3) -> void:
	var w := 14.0
	var d := 11.0
	var h := 3.4
	var root := _room(Kind.SHOP, o, Vector3(w, h, d), _wall_mat(Color(0.93, 0.93, 0.9)), _floor_mat(0, Color(0.86, 0.86, 0.84), Color(0.72, 0.73, 0.74), 0.6), Color(0.95, 0.95, 0.95))
	# Pas reklamowy na ścianach.
	var stripe := _plain(Color(0.1, 0.55, 0.25), 0.6)
	_box(root, Vector3(w, 0.35, 0.02), Vector3(0, 2.7, d - 0.01), stripe, false)
	_box(root, Vector3(0.02, 0.35, d), Vector3(-w / 2.0 + 0.01, 2.7, d / 2.0), stripe, false)
	# Regały z towarem: dwie alejki, regały plecami do siebie.
	var foods := ["can", "canSmall", "carton", "cartonSmall", "bottleKetchup", "bottleOil", "sodaBottle", "sodaCan", "chocolate", "loaf", "peanutButter", "honey", "wineRed", "bag", "apple", "orange", "banana"]
	var products := {}
	for ax in [-4.6, -1.0, 2.6]:
		for i in 5:
			var z := 4.3 + i * 0.82
			for sgn in [-1.0, 1.0]:
				var shelf := _put(root, FURN + "bookcaseOpen.glb", Vector3(ax + sgn * 0.27, 0, z), 90.0 * sgn)
				var sz: Vector3 = shelf.get_meta("size")
				# Produkty na półkach (te same rzędy z obu stron alejki).
				for lvl in 4:
					var item: String = foods[_rng.randi() % foods.size()]
					for k in 3:
						var py := 0.06 + lvl * (sz.y - 0.1) / 4.0
						var pp := Vector3(ax + sgn * 0.37, py, z - 0.25 + k * 0.25)
						if not products.has(item):
							products[item] = []
						products[item].append([pp, 90.0 * sgn + _rng.randf_range(-15, 15)])
	for item in products:
		_multi(root, FOOD + item + ".glb", products[item], 0.9)
	# Lodówki z napojami pod tylną ścianą.
	for i in 5:
		_put(root, FURN + "kitchenFridgeLarge.glb", Vector3(-5.0 + i * 1.25, 0, d - 0.35), 180.0, 1.5)
	_box(root, Vector3(6.4, 0.25, 0.1), Vector3(-2.5, 2.25, d - 0.65), _glow(Color(0.7, 0.9, 1.0), 1.5), false)
	# Lada z kasą przy wejściu.
	for i in 4:
		_put(root, FURN + "kitchenBar.glb", Vector3(4.6, 0, 1.6 + i * 0.86), 90.0)
	_put(root, FURN + "kitchenBarEnd.glb", Vector3(4.6, 0, 1.6 + 4 * 0.86), 90.0)
	_put(root, FURN + "computerScreen.glb", Vector3(4.75, 0.86, 2.4), 270.0, 1.2, false)
	_put(root, FURN + "cardboardBoxClosed.glb", Vector3(6.3, 0, 8.8), 10.0)
	_put(root, FURN + "cardboardBoxOpen.glb", Vector3(6.1, 0, 7.6), -20.0)
	_put(root, FURN + "pottedPlant.glb", Vector3(-6.4, 0, 1.0), 0.0)
	_put(root, FURN + "rugDoormat.glb", Vector3(0, 0.01, 1.0), 0.0, 2.0, false)
	_npc(root, Vector3(5.9, 0, 3.0), 270.0, "survivorFemaleA")
	_window(root, Vector3(-w / 2.0 + 0.03, 1.6, 2.6), Vector2(3.0, 1.6), false)
	for x in [-4.0, 0.0, 4.0]:
		for z in [3.0, 7.5]:
			_ceiling_panel(root, Vector3(x, h - 0.03, z), Vector2(2.2, 0.5))
	_light(root, Vector3(-3.0, h - 0.4, 3.5), 9.0, 1.2)
	_light(root, Vector3(3.0, h - 0.4, 3.5), 9.0, 1.2)
	_light(root, Vector3(-1.0, h - 0.4, 8.5), 9.0, 1.1)
	rooms[Kind.SHOP].spots.append({"pos": o + Vector3(3.7, 0, 2.8), "r": 1.4, "text": _rob_text, "fn": _rob})
	rooms[Kind.SHOP].spots.append({"pos": o + Vector3(-2.5, 0, d - 1.4), "r": 2.4, "text": "Kup napój ($3)", "fn": _buy_drink})


# --- Mieszkanie (kryjówka) ---

func _build_flat(o: Vector3) -> void:
	var w := 13.0
	var d := 11.0
	var h := 3.0
	var root := _room(Kind.FLAT, o, Vector3(w, h, d), _wall_mat(Color(0.95, 0.9, 0.8)), _floor_mat(1, Color(0.55, 0.36, 0.2), Color(0.42, 0.27, 0.15), 0.2), Color(0.97, 0.96, 0.93))
	# Salon: kanapa, stolik, telewizor.
	_put(root, FURN + "rugRectangle.glb", Vector3(-3.2, 0.005, 7.0), 0.0, 2.0, false)
	_put(root, FURN + "loungeSofa.glb", Vector3(-3.2, 0, 5.4), 0.0)
	_put(root, FURN + "tableCoffee.glb", Vector3(-3.2, 0, 7.2), 0.0)
	_put(root, FURN + "laptop.glb", Vector3(-3.5, 0.46, 7.2), 200.0, 1.5, false)
	var cab := _put(root, FURN + "cabinetTelevision.glb", Vector3(-3.2, 0, d - 0.3), 180.0)
	var tv := _put(root, FURN + "televisionModern.glb", Vector3(-3.2, (cab.get_meta("size") as Vector3).y, d - 0.35), 180.0, 2.2, false)
	var tvs: Vector3 = tv.get_meta("size")
	_box(root, Vector3(tvs.x * 0.9, tvs.y * 0.62, 0.02), Vector3(-3.2, (cab.get_meta("size") as Vector3).y + tvs.y * 0.58, d - 0.42), _tv_mat, false)
	_put(root, FURN + "lampRoundFloor.glb", Vector3(-5.8, 0, 5.0), 0.0)
	_put(root, FURN + "loungeChair.glb", Vector3(-5.6, 0, 7.6), 90.0)
	_put(root, FURN + "pottedPlant.glb", Vector3(-6.0, 0, 10.4), 0.0)
	_put(root, FURN + "bookcaseClosedWide.glb", Vector3(-w / 2.0 + 0.3, 0, 2.6), 90.0)
	_put(root, FURN + "radio.glb", Vector3(-w / 2.0 + 0.35, 1.6, 2.4), 90.0, 1.5, false)
	# Sypialnia (za regałem): łóżko i szafki nocne.
	_put(root, FURN + "bookcaseOpenLow.glb", Vector3(1.0, 0, 7.6), 90.0)
	_put(root, FURN + "bookcaseOpenLow.glb", Vector3(1.0, 0, 8.4), 90.0)
	var bed := _put(root, FURN + "bedDouble.glb", Vector3(4.2, 0, d - 2.1), 180.0)
	_put(root, FURN + "cabinetBedDrawerTable.glb", Vector3(2.3, 0, d - 0.4), 180.0)
	_put(root, FURN + "cabinetBedDrawerTable.glb", Vector3(6.1, 0, d - 0.4), 180.0)
	_put(root, FURN + "lampSquareTable.glb", Vector3(2.3, 0.66, d - 0.4), 0.0, 1.6, false)
	_put(root, FURN + "rugRound.glb", Vector3(4.2, 0.005, d - 4.4), 0.0, 2.0, false)
	# Kuchnia pod prawą ścianą.
	var kx := w / 2.0 - 0.5
	var parts := ["kitchenCabinet", "kitchenSink", "kitchenCabinet", "kitchenStove", "kitchenCabinet"]
	for i in parts.size():
		_put(root, FURN + parts[i] + ".glb", Vector3(kx, 0, 1.4 + i * 0.86), 270.0)
		_put(root, FURN + "kitchenCabinetUpper.glb", Vector3(kx + 0.25, 1.55, 1.4 + i * 0.86), 270.0, 2.0, false)
	_put(root, FURN + "kitchenFridge.glb", Vector3(kx, 0, 1.4 + 5 * 0.86 + 0.1), 270.0)
	_put(root, FURN + "kitchenMicrowave.glb", Vector3(kx, 0.9, 1.4), 270.0, 1.6, false)
	_put(root, FURN + "table.glb", Vector3(3.0, 0, 3.4), 90.0, 2.2)
	_put(root, FURN + "chair.glb", Vector3(2.1, 0, 3.4), 90.0)
	_put(root, FURN + "chair.glb", Vector3(3.9, 0, 3.4), 270.0)
	_window(root, Vector3(-3.2 + 3.2, 1.6, d - 0.03), Vector2(2.0, 1.4), true)
	_window(root, Vector3(-w / 2.0 + 0.03, 1.6, 6.8), Vector2(2.2, 1.5), false)
	_window(root, Vector3(w / 2.0 - 0.03, 1.6, 8.5), Vector2(2.0, 1.5), false)
	_ceiling_panel(root, Vector3(-3.2, h - 0.03, 6.5), Vector2(0.8, 0.8))
	_ceiling_panel(root, Vector3(4.2, h - 0.03, 8.0), Vector2(0.7, 0.7))
	_ceiling_panel(root, Vector3(4.0, h - 0.03, 3.0), Vector2(0.7, 0.7))
	_light(root, Vector3(-3.2, h - 0.5, 6.5), 7.5, 1.0, Color(1.0, 0.85, 0.65))
	_light(root, Vector3(4.2, h - 0.5, 8.2), 6.5, 0.8, Color(1.0, 0.85, 0.65))
	_light(root, Vector3(4.0, h - 0.5, 3.0), 6.5, 0.9, Color(1.0, 0.92, 0.8))
	var bp: Vector3 = bed.position
	rooms[Kind.FLAT].spots.append({"pos": o + Vector3(bp.x - 1.6, 0, bp.z - 0.4), "r": 1.5, "text": _sleep_text, "fn": _sleep})
	rooms[Kind.FLAT].spots.append({"pos": o + Vector3(-3.2, 0, 4.4), "r": 1.2, "text": "Włącz / wyłącz telewizor", "fn": _tv})


# --- Hol biurowca ---

func _build_office(o: Vector3) -> void:
	var w := 16.0
	var d := 12.0
	var h := 4.2
	var root := _room(Kind.OFFICE, o, Vector3(w, h, d), _wall_mat(Color(0.85, 0.86, 0.88)), _floor_mat(2, Color(0.82, 0.8, 0.76), Color(0.42, 0.4, 0.38), 1.2), Color(0.9, 0.9, 0.92))
	# Recepcja.
	for i in 3:
		_put(root, FURN + "desk.glb", Vector3(-1.4 + i * 1.4, 0, 6.0), 180.0)
	_put(root, FURN + "computerScreen.glb", Vector3(-0.6, 0.76, 6.2), 180.0, 1.4, false)
	_put(root, FURN + "computerKeyboard.glb", Vector3(-0.6, 0.76, 5.8), 180.0, 1.4, false)
	_put(root, FURN + "chairDesk.glb", Vector3(-0.6, 0, 7.0), 180.0)
	_npc(root, Vector3(0.6, 0, 7.0), 180.0, "skaterFemaleA")
	var logo := Label3D.new()
	logo.text = "CHAOS HOLDING"
	logo.font_size = 72
	logo.pixel_size = 0.008
	logo.modulate = Color(0.85, 0.7, 0.35)
	logo.position = Vector3(0, 2.9, d - 0.02)
	logo.rotation.y = PI
	root.add_child(logo)
	# Windy w tylnej ścianie.
	var steel := _plain(Color(0.7, 0.72, 0.75), 0.25, 0.9)
	for ex in [-5.0, 5.0]:
		_box(root, Vector3(1.8, 2.5, 0.08), Vector3(ex, 1.25, d - 0.04), steel)
		_box(root, Vector3(0.02, 2.5, 0.1), Vector3(ex, 1.25, d - 0.05), _plain(Color(0.2, 0.2, 0.22), 0.5), false)
		_box(root, Vector3(2.2, 0.15, 0.12), Vector3(ex, 2.6, d - 0.06), _plain(Color(0.3, 0.3, 0.32), 0.4, 0.6), false)
		_box(root, Vector3(0.4, 0.15, 0.03), Vector3(ex, 2.85, d - 0.02), _glow(Color(1.0, 0.45, 0.2), 2.0), false)
		_box(root, Vector3(0.1, 0.2, 0.05), Vector3(ex + 1.2, 1.2, d - 0.03), _glow(Color(0.9, 0.9, 1.0), 1.0), false)
		rooms[Kind.OFFICE].spots.append({"pos": o + Vector3(ex, 0, d - 1.1), "r": 1.4, "text": "Wezwij windę", "fn": _elevator})
	# Poczekalnia.
	_put(root, FURN + "loungeDesignSofa.glb", Vector3(-5.5, 0, 3.4), 90.0)
	_put(root, FURN + "loungeDesignSofa.glb", Vector3(-3.0, 0, 5.6), 180.0)
	_put(root, FURN + "tableCoffeeGlass.glb", Vector3(-4.4, 0, 3.6), 0.0)
	_put(root, FURN + "rugRound.glb", Vector3(-4.2, 0.005, 3.8), 0.0, 2.4, false)
	for p in [Vector3(-7.4, 0, 0.6), Vector3(7.4, 0, 0.6), Vector3(-7.4, 0, d - 0.6), Vector3(7.4, 0, d - 0.6), Vector3(-2.6, 0, d - 0.5), Vector3(2.6, 0, d - 0.5)]:
		_put(root, FURN + "pottedPlant.glb", p, _rng.randf_range(0, 360), 2.4)
	# Kącik kawowy i szafy.
	_put(root, FURN + "sideTable.glb", Vector3(w / 2.0 - 0.45, 0, 3.0), 270.0)
	_put(root, FURN + "kitchenCoffeeMachine.glb", Vector3(w / 2.0 - 0.45, 0.62, 3.0), 270.0, 1.6, false)
	_put(root, FURN + "coatRackStanding.glb", Vector3(w / 2.0 - 0.6, 0, 1.0), 0.0)
	_put(root, FURN + "bookcaseClosed.glb", Vector3(w / 2.0 - 0.3, 0, 6.0), 270.0)
	_put(root, FURN + "bookcaseClosed.glb", Vector3(w / 2.0 - 0.3, 0, 7.0), 270.0)
	_put(root, FURN + "speaker.glb", Vector3(w / 2.0 - 0.4, 0, 8.6), 270.0)
	_window(root, Vector3(-w / 2.0 + 0.03, 2.0, 7.0), Vector2(4.0, 2.4), false)
	_window(root, Vector3(w / 2.0 - 0.03, 2.0, 10.0), Vector2(2.2, 2.4), false)
	for x in [-4.5, 0.0, 4.5]:
		for z in [2.5, 6.0, 9.5]:
			_ceiling_panel(root, Vector3(x, h - 0.03, z), Vector2(1.2, 1.2))
	_light(root, Vector3(-4.0, h - 0.5, 4.0), 10.0, 1.2)
	_light(root, Vector3(4.0, h - 0.5, 4.0), 10.0, 1.2)
	_light(root, Vector3(0.0, h - 0.5, 9.0), 10.0, 1.2)
	rooms[Kind.OFFICE].spots.append({"pos": o + Vector3(0.0, 0, 4.9), "r": 1.5, "text": "Porozmawiaj z recepcjonistką", "fn": _reception})
	rooms[Kind.OFFICE].spots.append({"pos": o + Vector3(w / 2.0 - 1.4, 0, 3.0), "r": 1.3, "text": "Kup kawę ($2)", "fn": _coffee})
