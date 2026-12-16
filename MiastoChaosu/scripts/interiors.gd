extends Node3D
## Wnętrza budynków: sklep całodobowy, mieszkanie (kryjówka), biurowiec, bar, siłownia i hotel.
## Leżą pod miastem i są widoczne tylko wtedy, gdy gracz jest w środku. Drzwi z szyldem
## na ulicy przenoszą gracza do środka (z wygaszeniem ekranu), drzwi wyjściowe z powrotem.
## Biurowiec i hotel mają działające windy: na wyższe piętro (open space / apartament)
## i na prawdziwy dach budynku, z którego widać miasto.
## Meble: Kenney Furniture Kit, produkty: Kenney Food Kit (CC0, www.kenney.nl).

const Humanoid := preload("res://scripts/humanoid.gd")
const FLOOR_SHADER := preload("res://shaders/interior_floor.gdshader")

## Rodzaje drzwi na ulicy to pierwsze DOOR_KINDS pozycji; reszta to piętra dostępne windą.
enum Kind { SHOP, FLAT, OFFICE, BAR, GYM, HOTEL, OFFICE_UP, HOTEL_UP, ROOF }
const DOOR_KINDS := 6
const NAMES := ["Sklep 24h", "Mieszkanie", "Biurowiec", "Bar „Pod Neonem”", "Siłownia", "Hotel Centralny",
	"Biuro – open space", "Apartament hotelowy", "Dach"]
const SIGNS := ["SKLEP 24h", "MIESZKANIA", "BIURO", "BAR", "SIŁOWNIA", "HOTEL"]
const COLORS := [Color(0.35, 1.0, 0.45), Color(1.0, 0.75, 0.35), Color(0.6, 0.85, 1.0),
	Color(1.0, 0.4, 0.8), Color(1.0, 0.95, 0.3), Color(0.75, 0.55, 1.0),
	Color(0.6, 0.85, 1.0), Color(0.75, 0.55, 1.0), Color(0.7, 0.9, 1.0)]
const UPPER := {Kind.OFFICE: Kind.OFFICE_UP, Kind.HOTEL: Kind.HOTEL_UP}
const Y := -100.0
const FURN := "res://assets/interior/furniture/"
const FOOD := "res://assets/interior/food/"
const TEX := "res://assets/textures/"
const S := 2.0                  # skala mebli Kenney (1 jednostka ≈ 2 m)
const DOOR_W := 1.6
const DOOR_H := 2.4
const ROB_COOLDOWN := 120.0

var main
var rooms := {}                 # Kind -> {root, entry, spots: [{pos, r, text, fn}], elevs: [...]}
var current := -1
var outside := false            # gracz jest na dachu (pod gołym niebem)
var floors := 3                 # liczba pięter budynku, do którego wszedł gracz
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
var _roof_y := 0.0
var _ride_to := []              # [pokój docelowy, numer windy]
var _ride_from := {}            # winda, którą gracz odjeżdża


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
	_build_bar(Vector3(200, Y, 0))
	_build_gym(Vector3(260, Y, 0))
	_build_hotel(Vector3(330, Y, 0))
	_build_office_up(Vector3(400, Y, 0))
	_build_hotel_up(Vector3(470, Y, 0))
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
	var roof: Vector3 = door.get("roof", Vector3(0, 20, 0))
	floors = maxi(3, int((roof.y - 0.2) / 3.3))
	_show(door.kind)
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
	_drop_state()
	main.player.global_position = door.pos + Vector3(0, 0.3, 0)
	main.player.velocity = Vector3.ZERO
	main.player.model.rotation.y = atan2(face.x, face.z)
	main.cam_rig.yaw = atan2(-face.x, -face.z)
	main.cam_rig.pitch = -0.2
	main.atmosphere.refresh()
	busy = false


## Pokazuje tylko pokój `k` (dach buduje na bieżąco nad budynkiem, do którego wszedł gracz).
func _show(k: int) -> void:
	if k == Kind.ROOF:
		_build_roof(door)
	current = k
	outside = k == Kind.ROOF
	for r in rooms:
		rooms[r].root.visible = r == k
	for e in rooms[k].elevs:
		e.lab.text = _floor_label(k)


## Gracz nie jest już w budynku (wyszedł drzwiami albo spadł z dachu).
func _drop_state() -> void:
	main.indoors = false
	outside = false
	for k in rooms:
		rooms[k].root.visible = false
	current = -1
	if rooms.has(Kind.ROOF):
		rooms[Kind.ROOF].root.queue_free()
		rooms.erase(Kind.ROOF)


func _floor_label(k: int) -> String:
	if k == Kind.ROOF:
		return "D"
	if k == Kind.OFFICE_UP or k == Kind.HOTEL_UP:
		return str(floors - 1)
	return "0"


func _floor_name(k: int) -> String:
	if k == Kind.ROOF:
		return "dach"
	if k == Kind.OFFICE_UP or k == Kind.HOTEL_UP:
		return "%d. piętro" % (floors - 1)
	return "parter"


# ---------- Windy ----------

func _ride_text(target: int) -> String:
	return "Winda: jedź na " + _floor_name(target)


## Jazda windą: drzwi się rozsuwają, ekran gaśnie, gracz wysiada na innym piętrze.
func _ride(own: int, target: int, tidx: int) -> void:
	if busy:
		return
	busy = true
	_ride_to = [target, tidx]
	_ride_from = rooms[current].elevs[own]
	var tw := create_tween()
	_door_anim(_ride_from, true, tw)
	tw.tween_interval(0.2)
	tw.tween_callback(main.hud.fade.bind(_do_ride, 1.0))


func _do_ride() -> void:
	_set_doors(_ride_from, false)
	var tgt: int = _ride_to[0]
	_show(tgt)
	var e: Dictionary = rooms[tgt].elevs[_ride_to[1]]
	_set_doors(e, true)
	var a: Node3D = e.a
	var v: Vector3 = -a.global_basis.z
	v.y = 0.0
	v = v.normalized()
	main.player.global_position = a.global_position + v * 1.3 + Vector3(0, 0.15, 0)
	main.player.velocity = Vector3.ZERO
	main.player.model.rotation.y = atan2(v.x, v.z)
	main.cam_rig.yaw = atan2(-v.x, -v.z)
	main.cam_rig.pitch = -0.2
	main.atmosphere.refresh()
	Game.notify.emit("%s – %s" % [NAMES[tgt], _floor_name(tgt)], COLORS[tgt])
	var tw := create_tween()
	tw.tween_interval(1.0)
	_door_anim(e, false, tw)
	tw.tween_callback(_ride_done)


func _ride_done() -> void:
	busy = false


func _door_anim(e: Dictionary, open: bool, tw: Tween) -> void:
	var off := 1.27 if open else 0.43
	tw.tween_property(e.l, "position:x", -off, 0.55).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(e.r, "position:x", off, 0.55).set_trans(Tween.TRANS_SINE)


func _set_doors(e: Dictionary, open: bool) -> void:
	var off := 1.27 if open else 0.43
	(e.l as Node3D).position.x = -off
	(e.r as Node3D).position.x = off


## Winda w ścianie: `pos` = środek drzwi na licu ściany, pokój leży w kierunku −Z kotwicy
## (obrót `yaw` w stopniach). Jedzie do windy nr `tidx` w pokoju `target`.
func _elevator(kind: int, root: Node3D, pos: Vector3, yaw: float, target: int, tidx: int) -> void:
	var a := Node3D.new()
	a.position = pos
	a.rotation.y = deg_to_rad(yaw)
	root.add_child(a)
	var steel := _mat("steel", func() -> Material: return _plain(Color(0.74, 0.76, 0.79), 0.22, 0.9))
	var frame := _mat("elframe", func() -> Material: return _plain(Color(0.3, 0.31, 0.33), 0.35, 0.7))
	# Kabina widoczna po otwarciu drzwi: jasna tylna ściana i poręcz.
	_box(a, Vector3(1.75, 2.42, 0.02), Vector3(0, 1.21, -0.02), _mat("cabin", func() -> Material: return _glow(Color(1.0, 0.9, 0.75), 0.7)), false)
	_box(a, Vector3(1.5, 0.05, 0.05), Vector3(0, 0.95, -0.04), steel, false)
	var l := _box(a, Vector3(0.88, 2.4, 0.04), Vector3(-0.43, 1.2, -0.08), steel, false)
	var r := _box(a, Vector3(0.88, 2.4, 0.04), Vector3(0.43, 1.2, -0.08), steel, false)
	# Obudowa, za którą chowają się rozsunięte skrzydła.
	_box(a, Vector3(0.85, 2.7, 0.07), Vector3(-1.325, 1.35, -0.135), frame, false)
	_box(a, Vector3(0.85, 2.7, 0.07), Vector3(1.325, 1.35, -0.135), frame, false)
	_box(a, Vector3(3.5, 0.32, 0.07), Vector3(0, 2.56, -0.135), frame, false)
	_box(a, Vector3(1.8, 0.02, 0.32), Vector3(0, 0.01, -0.16), steel, false)
	# Wyświetlacz piętra i przycisk.
	_box(a, Vector3(0.5, 0.22, 0.02), Vector3(0, 2.56, -0.175), _mat("eldisp", func() -> Material: return _plain(Color(0.03, 0.03, 0.04), 0.3)), false)
	var lab := Label3D.new()
	lab.text = "0"
	lab.font_size = 48
	lab.pixel_size = 0.004
	lab.modulate = Color(1.0, 0.45, 0.2)
	lab.outline_size = 0
	lab.position = Vector3(0, 2.56, -0.19)
	lab.rotation.y = PI
	a.add_child(lab)
	_box(a, Vector3(0.12, 0.25, 0.03), Vector3(-1.1, 1.2, -0.18), frame, false)
	_box(a, Vector3(0.06, 0.06, 0.02), Vector3(-1.1, 1.25, -0.2), _mat("elbtn", func() -> Material: return _glow(Color(1.0, 0.8, 0.4), 2.0)), false)
	# Kolizja zamyka wnękę (gracz nie wchodzi w ścianę za drzwiami).
	_collider(a, Vector3(3.5, 2.7, 0.1), Vector3(0, 1.35, -0.05))
	var idx: int = rooms[kind].elevs.size()
	rooms[kind].elevs.append({"a": a, "l": l, "r": r, "lab": lab})
	var spot_pos: Vector3 = a.global_transform * Vector3(0, 0, -1.0)
	rooms[kind].spots.append({"pos": spot_pos, "r": 1.25, "text": _ride_text.bind(target), "fn": _ride.bind(idx, target, tidx)})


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
	if outside and main.player.global_position.y < _roof_y - 3.0:
		# Spadł z dachu: znów jest na ulicy.
		_drop_state()
		main.atmosphere.refresh()
		return
	if (current == Kind.FLAT or current == Kind.HOTEL_UP) and _tv_on:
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


func _reception() -> void:
	Game.notify.emit("Recepcja: „Pan na rozmowę o pracę? Proszę poczekać.”", Color(0.8, 0.9, 1.0))


func _pay(cost: int, what: String) -> bool:
	if Game.money < cost:
		Game.notify.emit("%s kosztuje $%d – brak kasy." % [what, cost], Color(1, 0.7, 0.5))
		return false
	Game.add_money(-cost)
	return true


func _beer() -> void:
	if _pay(5, "Piwo"):
		Game.notify.emit("Zimne piwo z kranu. Barman kiwa głową.", Color(1.0, 0.85, 0.4))


func _slots() -> void:
	if not _pay(5, "Gra"):
		return
	var roll := _rng.randf()
	if roll < 0.06:
		Game.add_money(100)
		main.hud.big_message("JACKPOT! +$100", Color(1.0, 0.85, 0.2))
	elif roll < 0.3:
		Game.add_money(12)
		Game.notify.emit("Trzy wiśnie: +$12", Color(1.0, 0.5, 0.8))
	else:
		Game.notify.emit("Automat mruga i zjada piątkę.", Color(0.9, 0.6, 0.8))


func _pool() -> void:
	if not _pay(20, "Partia bilardu"):
		return
	if _rng.randf() < 0.45:
		Game.add_money(40)
		Game.notify.emit("Czarna bila wpada – wygrywasz $40!", Color(0.5, 1.0, 0.6))
	else:
		Game.notify.emit("Bila białą do łuzy. Przegrywasz $20.", Color(1.0, 0.6, 0.5))


func _train_text() -> String:
	if main.player.fitness >= 0.3:
		return "Bieżnia (forma na maksa)"
	return "Trening na bieżni ($10) – szybszy bieg"


func _train() -> void:
	if main.player.fitness >= 0.3:
		Game.notify.emit("Trener: „Lepiej już nie będzie. Idź biegać po mieście.”", Color(1.0, 0.95, 0.5))
		return
	if not _pay(10, "Trening"):
		return
	busy = true
	main.hud.fade(_do_train, 0.8)


func _do_train() -> void:
	main.player.fitness = minf(main.player.fitness + 0.05, 0.3)
	main.atmosphere.hour = fmod(main.atmosphere.hour + 1.0, 24.0)
	main.atmosphere.refresh()
	main.hud.big_message("Kondycja +%d%%" % roundi(main.player.fitness * 100.0), Color(1.0, 0.95, 0.4))
	busy = false


func _punch() -> void:
	Game.notify.emit("Worek się buja. Ręka boli.", Color(1.0, 0.8, 0.5))


func _hotel_desk() -> void:
	Game.notify.emit("Recepcja: „Apartament na górze jest otwarty. Windy w głębi holu.”", Color(0.85, 0.75, 1.0))


func _shower() -> void:
	Game.notify.emit("Gorący prysznic. Pościg wydaje się mniej straszny.", Color(0.7, 0.9, 1.0))


func _safe_text() -> String:
	if _clock < _robbed.get("safe", -1.0):
		return "Sejf otwarty i pusty"
	return "Otwórz sejf szefa (policja!)"


func _safe() -> void:
	if _clock < _robbed.get("safe", -1.0):
		return
	_robbed["safe"] = _clock + ROB_COOLDOWN * 2.0
	var cash := _rng.randi_range(400, 750)
	Game.add_money(cash)
	Game.add_wanted(3)
	main.hud.big_message("SEJF! +$%d" % cash, Color(1, 0.35, 0.3))
	Game.notify.emit("Ochrona budynku wezwała policję – czekają na dole!", Color(1, 0.5, 0.4))


func _computer() -> void:
	var tips := ["Mail od szefa: „Premii nie będzie.”", "Arkusz kalkulacyjny z napisem TAJNE. Nudne.",
		"Ktoś zostawił zalogowany bank. Saldo: $3.", "Na pulpicie 214 ikon. Nie dotykasz."]
	Game.notify.emit(tips[_rng.randi() % tips.size()], Color(0.75, 0.9, 1.0))


func _view() -> void:
	Game.notify.emit("Całe Miasto Chaosu jak na dłoni.", Color(0.8, 0.9, 1.0))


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
func _room(kind: int, origin: Vector3, size: Vector3, wall: Material, flr: Material, ceil_c: Color, exit: bool = true) -> Node3D:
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
	var bb := _plain(Color(0.25, 0.22, 0.2), 0.6)
	_box(root, Vector3(w, 0.1, 0.03), Vector3(0, 0.05, d - 0.015), bb, false)
	_box(root, Vector3(0.03, 0.1, d), Vector3(-w / 2.0 + 0.015, 0.05, d / 2.0), bb, false)
	_box(root, Vector3(0.03, 0.1, d), Vector3(w / 2.0 - 0.015, 0.05, d / 2.0), bb, false)
	if not exit:
		# Piętro bez wyjścia na ulicę (dostępne tylko windą).
		_box(root, Vector3(w, h, t), Vector3(0, h / 2.0, -t / 2.0), wall)
		_box(root, Vector3(w, 0.1, 0.03), Vector3(0, 0.05, 0.015), bb, false)
		rooms[kind] = {"root": root, "entry": origin + Vector3(0, 0.1, 1.3), "spots": [], "elevs": [], "size": size}
		return root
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
	rooms[kind] = {"root": root, "entry": origin + Vector3(0, 0.1, 1.3), "elevs": [], "size": size, "spots": [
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


## Sama kolizja (niewidoczna ściana / bryła).
func _collider(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	sb.position = pos
	parent.add_child(sb)


func _glass_mat() -> Material:
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.75, 0.88, 0.95, 0.22)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.roughness = 0.05
	g.metallic = 0.3
	return g


func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, m: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 16
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _sphere(parent: Node3D, r: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func _label(parent: Node3D, text: String, pos: Vector3, yaw: float, size: int, px: float, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.rotation.y = yaw
	parent.add_child(l)
	return l


## Przegródka ze ścianką na wysokość `h` od (x0, z0) do (x1, z1) (pozioma lub pionowa w planie).
func _partition(root: Node3D, a: Vector2, b: Vector2, h: float, m: Material) -> void:
	var c := (a + b) / 2.0
	var sz := Vector3(maxf(absf(b.x - a.x), 0.12), h, maxf(absf(b.y - a.y), 0.12))
	_box(root, sz, Vector3(c.x, h / 2.0, c.y), m)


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
	# Windy w tylnej ścianie: lewa na piętro biurowe, prawa na dach.
	_elevator(Kind.OFFICE, root, Vector3(-5.0, 0, d), 0.0, Kind.OFFICE_UP, 0)
	_elevator(Kind.OFFICE, root, Vector3(5.0, 0, d), 0.0, Kind.ROOF, 0)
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


# --- Bar „Pod Neonem” ---

func _build_bar(o: Vector3) -> void:
	var w := 14.0
	var d := 11.0
	var h := 3.4
	var root := _room(Kind.BAR, o, Vector3(w, h, d), _wall_mat(Color(0.42, 0.19, 0.16)), _floor_mat(1, Color(0.3, 0.19, 0.11), Color(0.22, 0.14, 0.08), 0.18), Color(0.1, 0.09, 0.09))
	# Boazeria do wysokości 1,1 m.
	var panel := _plain(Color(0.2, 0.12, 0.07), 0.55)
	_box(root, Vector3(w, 1.1, 0.04), Vector3(0, 0.55, d - 0.02), panel, false)
	_box(root, Vector3(0.04, 1.1, d), Vector3(-w / 2.0 + 0.02, 0.55, d / 2.0), panel, false)
	_box(root, Vector3(0.04, 1.1, d), Vector3(w / 2.0 - 0.02, 0.55, d / 2.0), panel, false)
	# Lada wzdłuż tylnej ściany, barman za nią.
	var bar_z := d - 2.3
	var top := 0.9
	for i in 6:
		var c := _put(root, FURN + "kitchenBar.glb", Vector3(-5.4 + i * 0.86, 0, bar_z), 0.0)
		top = (c.get_meta("size") as Vector3).y
	_put(root, FURN + "kitchenBarEnd.glb", Vector3(-5.4 + 6 * 0.86, 0, bar_z), 0.0)
	_npc(root, Vector3(-3.0, 0, d - 1.4), 180.0, "survivorMaleB")
	var chrome := _plain(Color(0.85, 0.86, 0.88), 0.15, 1.0)
	for i in 3:
		_cyl(root, 0.025, 0.42, Vector3(-3.6 + i * 0.3, top + 0.21, bar_z + 0.05), chrome)
		_box(root, Vector3(0.12, 0.05, 0.05), Vector3(-3.6 + i * 0.3, top + 0.4, bar_z - 0.02), chrome, false)
	var drinks := {"glass": [], "glassWine": [], "mug": []}
	for i in 9:
		var dk: String = drinks.keys()[_rng.randi() % 3]
		drinks[dk].append([Vector3(-5.6 + _rng.randf() * 5.0, top, bar_z - 0.15 + _rng.randf_range(-0.08, 0.08)), _rng.randf() * 360.0])
	# Regały z butelkami za barem.
	var bottles := {"wineRed": [], "wineWhite": [], "sodaBottle": []}
	for i in 6:
		var x := -5.3 + i * 0.84
		var sh := _put(root, FURN + "bookcaseOpen.glb", Vector3(x, 0, d - 0.28), 180.0)
		var sz: Vector3 = sh.get_meta("size")
		for lvl in 4:
			var bk: String = bottles.keys()[_rng.randi() % 3]
			for k in 3:
				bottles[bk].append([Vector3(x - 0.25 + k * 0.25, 0.06 + lvl * (sz.y - 0.1) / 4.0, d - 0.32), 180.0 + _rng.randf_range(-20, 20)])
	for b in bottles:
		_multi(root, FOOD + b + ".glb", bottles[b], 0.9)
	for i in 5:
		_put(root, FURN + "stoolBar.glb", Vector3(-5.2 + i * 1.05, 0, bar_z - 0.85), 0.0)
	_label(root, "POD NEONEM", Vector3(-3.0, 2.85, d - 0.03), PI, 96, 0.007, Color(2.2, 0.45, 1.7))
	_box(root, Vector3(4.2, 0.04, 0.04), Vector3(-3.0, 2.55, d - 0.04), _glow(Color(0.3, 0.9, 1.0), 3.0), false)
	# Stoliki z jedzeniem.
	var food := {"plateDinner": [], "burger": [], "pizza": []}
	for tp in [Vector3(1.6, 0, 8.5), Vector3(4.6, 0, 8.5), Vector3(-5.2, 0, 5.2)]:
		var t := _put(root, FURN + "tableRound.glb", tp, 0.0)
		var ty: float = (t.get_meta("size") as Vector3).y
		_put(root, FURN + "chairCushion.glb", tp + Vector3(-0.85, 0, 0), 90.0)
		_put(root, FURN + "chairCushion.glb", tp + Vector3(0.85, 0, 0), 270.0)
		food.plateDinner.append([tp + Vector3(-0.2, ty, 0.05), 0.0])
		food[["burger", "pizza"][_rng.randi() % 2]].append([tp + Vector3(-0.2, ty + 0.02, 0.05), _rng.randf() * 360.0])
		drinks.mug.append([tp + Vector3(0.25, ty, -0.1), 30.0])
	for f in food:
		if not food[f].is_empty():
			_multi(root, FOOD + f + ".glb", food[f], 1.1)
	for dk in drinks:
		_multi(root, FOOD + dk + ".glb", drinks[dk], 1.0)
	# Stół bilardowy z lampą.
	var pc := Vector3(3.8, 0, 3.6)
	var wood := _plain(Color(0.28, 0.15, 0.08), 0.45)
	_box(root, Vector3(2.7, 0.2, 1.55), pc + Vector3(0, 0.78, 0), wood)
	_box(root, Vector3(2.4, 0.04, 1.25), pc + Vector3(0, 0.9, 0), _plain(Color(0.05, 0.38, 0.18), 0.95), false)
	for sx in [-1.15, 1.15]:
		for sz in [-0.6, 0.6]:
			_box(root, Vector3(0.16, 0.7, 0.16), pc + Vector3(sx, 0.35, sz), wood, false)
	var cols := [Color(0.95, 0.95, 0.9), Color(0.9, 0.75, 0.1), Color(0.1, 0.2, 0.8), Color(0.85, 0.1, 0.1), Color(0.4, 0.1, 0.5), Color(0.95, 0.45, 0.05), Color(0.05, 0.05, 0.05), Color(0.1, 0.5, 0.2)]
	for i in cols.size():
		_sphere(root, 0.045, pc + Vector3(-0.6 + (i % 4) * 0.12 + (0.5 if i == 0 else 0.0), 0.965, -0.2 + (i / 4) * 0.11), _plain(cols[i], 0.15))
	_cyl(root, 0.012, 1.45, pc + Vector3(0.2, 0.935, 0.45), _plain(Color(0.75, 0.6, 0.4), 0.5), Vector3(0, 0.3, PI / 2.0))
	_box(root, Vector3(1.8, 0.12, 0.45), pc + Vector3(0, 2.1, 0), _plain(Color(0.08, 0.25, 0.12), 0.5), false)
	_box(root, Vector3(1.7, 0.02, 0.4), pc + Vector3(0, 2.035, 0), _glow(Color(1.0, 0.92, 0.75), 3.0), false)
	_box(root, Vector3(0.02, h - 2.1, 0.02), pc + Vector3(0, 2.1 + (h - 2.1) / 2.0, 0), chrome, false)
	_light(root, pc + Vector3(0, 1.8, 0), 4.5, 1.6, Color(1.0, 0.92, 0.75))
	_npc(root, pc + Vector3(1.9, 0, -1.0), 300.0, "criminalMaleA")
	# Automaty do gry i szafa grająca.
	for i in 2:
		var sp := Vector3(-w / 2.0 + 0.4, 0, 2.6 + i * 0.95)
		_box(root, Vector3(0.6, 1.75, 0.8), sp + Vector3(0, 0.875, 0), _plain(Color(0.12, 0.1, 0.16), 0.4, 0.3))
		_box(root, Vector3(0.02, 0.5, 0.55), sp + Vector3(0.31, 1.25, 0), _glow(Color.from_hsv(0.08 + i * 0.5, 0.7, 1.0), 2.2), false)
		_box(root, Vector3(0.03, 0.12, 0.6), sp + Vector3(0.31, 1.66, 0), _glow(Color(1.0, 0.3, 0.6), 3.0), false)
		_box(root, Vector3(0.2, 0.06, 0.5), sp + Vector3(0.38, 0.95, 0), _plain(Color(0.3, 0.3, 0.33), 0.3, 0.8), false)
	var jb := Vector3(w / 2.0 - 0.4, 0, 7.0)
	_box(root, Vector3(0.6, 1.5, 1.0), jb + Vector3(0, 0.75, 0), _plain(Color(0.35, 0.12, 0.06), 0.35, 0.2))
	_box(root, Vector3(0.02, 0.6, 0.8), jb + Vector3(-0.31, 1.0, 0), _glow(Color(1.0, 0.55, 0.15), 2.0), false)
	_box(root, Vector3(0.03, 0.08, 0.9), jb + Vector3(-0.31, 1.42, 0), _glow(Color(0.3, 0.9, 1.0), 3.0), false)
	_put(root, FOOD + "barrel.glb", Vector3(w / 2.0 - 0.6, 0, d - 0.6), 0.0, 2.2)
	_put(root, FOOD + "barrel.glb", Vector3(w / 2.0 - 1.6, 0, d - 0.6), 40.0, 2.2)
	_put(root, FURN + "pottedPlant.glb", Vector3(-6.4, 0, 0.7), 0.0)
	_put(root, FURN + "rugDoormat.glb", Vector3(0, 0.01, 1.0), 0.0, 2.0, false)
	_window(root, Vector3(w / 2.0 - 0.03, 1.7, 2.2), Vector2(2.2, 1.3), false)
	# Ciepłe, przyciemnione światło.
	for x in [-5.0, -3.0, -1.0]:
		_sphere(root, 0.12, Vector3(x, h - 0.7, bar_z - 0.3), _mat("bulb", func() -> Material: return _glow(Color(1.0, 0.75, 0.4), 4.0)))
		_box(root, Vector3(0.01, 0.6, 0.01), Vector3(x, h - 0.35, bar_z - 0.3), chrome, false)
	_light(root, Vector3(-3.0, h - 0.9, bar_z - 0.6), 7.0, 1.2, Color(1.0, 0.7, 0.4))
	_light(root, Vector3(-3.0, 2.6, d - 0.8), 5.0, 0.9, Color(1.0, 0.35, 0.8))
	_light(root, Vector3(-4.5, 2.4, 3.5), 6.0, 0.7, Color(0.7, 0.5, 1.0))
	_light(root, Vector3(3.0, 2.4, 8.3), 6.0, 0.8, Color(1.0, 0.75, 0.5))
	rooms[Kind.BAR].spots.append({"pos": o + Vector3(-3.0, 0, bar_z - 1.2), "r": 1.6, "text": "Zamów piwo ($5)", "fn": _beer})
	rooms[Kind.BAR].spots.append({"pos": o + Vector3(-w / 2.0 + 1.4, 0, 3.05), "r": 1.2, "text": "Zagraj na automacie ($5)", "fn": _slots})
	rooms[Kind.BAR].spots.append({"pos": o + pc + Vector3(-0.6, 0, -1.3), "r": 1.2, "text": "Zagraj w bilard o $20", "fn": _pool})


# --- Siłownia ---

func _build_gym(o: Vector3) -> void:
	var w := 16.0
	var d := 12.0
	var h := 4.0
	var root := _room(Kind.GYM, o, Vector3(w, h, d), _wall_mat(Color(0.8, 0.81, 0.83)), _floor_mat(0, Color(0.17, 0.17, 0.18), Color(0.12, 0.12, 0.13), 1.0), Color(0.32, 0.33, 0.35))
	var yellow := _plain(Color(0.95, 0.78, 0.1), 0.6)
	_box(root, Vector3(w, 0.3, 0.02), Vector3(0, 1.3, d - 0.01), yellow, false)
	_box(root, Vector3(0.02, 0.3, d), Vector3(-w / 2.0 + 0.01, 1.3, d / 2.0), yellow, false)
	_box(root, Vector3(0.02, 0.3, d), Vector3(w / 2.0 - 0.01, 1.3, d / 2.0), yellow, false)
	_label(root, "ŻELAZO GYM", Vector3(2.5, 3.1, d - 0.03), PI, 110, 0.008, Color(1.0, 0.85, 0.15))
	var black := _plain(Color(0.07, 0.07, 0.08), 0.6)
	var grey := _plain(Color(0.35, 0.36, 0.38), 0.35, 0.7)
	var chrome := _plain(Color(0.85, 0.86, 0.88), 0.15, 1.0)
	# Bieżnie przodem do okna.
	for i in 4:
		var tp := Vector3(-6.3 + i * 1.3, 0, 8.4)
		_box(root, Vector3(0.8, 0.18, 1.9), tp + Vector3(0, 0.09, 0), grey, false)
		_box(root, Vector3(0.52, 0.03, 1.7), tp + Vector3(0, 0.19, -0.05), black, false)
		for sx in [-0.34, 0.34]:
			_box(root, Vector3(0.05, 1.25, 0.05), tp + Vector3(sx, 0.75, 0.82), grey, false)
			_box(root, Vector3(0.04, 0.04, 0.6), tp + Vector3(sx, 1.05, 0.55), chrome, false)
		_box(root, Vector3(0.78, 0.32, 0.14), tp + Vector3(0, 1.38, 0.85), black, false)
		_box(root, Vector3(0.4, 0.18, 0.02), tp + Vector3(0, 1.4, 0.775), _mat("gymscr", func() -> Material: return _glow(Color(0.3, 0.8, 1.0), 1.6)), false)
		_collider(root, Vector3(0.8, 1.4, 1.9), tp + Vector3(0, 0.7, 0))
	# Ławki ze sztangą.
	for bx in [2.6, 5.4]:
		var bp := Vector3(bx, 0, 6.4)
		_box(root, Vector3(0.36, 0.12, 1.25), bp + Vector3(0, 0.45, 0), _plain(Color(0.55, 0.08, 0.08), 0.7))
		_box(root, Vector3(0.08, 0.4, 0.08), bp + Vector3(0, 0.2, -0.45), grey, false)
		_box(root, Vector3(0.08, 0.4, 0.08), bp + Vector3(0, 0.2, 0.45), grey, false)
		for sx in [-0.5, 0.5]:
			_box(root, Vector3(0.07, 1.35, 0.07), bp + Vector3(sx, 0.675, 0.55), grey, false)
			_cyl(root, 0.23, 0.07, bp + Vector3(sx * 1.5, 1.18, 0.5), black, Vector3(0, 0, PI / 2.0))
		_cyl(root, 0.018, 2.0, bp + Vector3(0, 1.18, 0.5), chrome, Vector3(0, 0, PI / 2.0))
	# Stojak z hantlami pod lustrem.
	var rx := w / 2.0 - 0.45
	_box(root, Vector3(0.55, 0.7, 3.4), Vector3(rx, 0.35, 4.2), grey)
	for i in 8:
		var z := 2.75 + i * 0.41
		var hp := Vector3(rx, 0.77, z)
		var r := 0.05 + i * 0.006
		_cyl(root, 0.018, 0.32, hp, chrome, Vector3(0, 0, PI / 2.0))
		_cyl(root, r, 0.08, hp + Vector3(-0.17, 0, 0), black, Vector3(0, 0, PI / 2.0))
		_cyl(root, r, 0.08, hp + Vector3(0.17, 0, 0), black, Vector3(0, 0, PI / 2.0))
	_box(root, Vector3(0.02, 2.0, 4.0), Vector3(w / 2.0 - 0.02, 2.05, 4.2), _plain(Color(0.8, 0.85, 0.9), 0.03, 1.0), false)
	# Worek treningowy.
	var bag := Vector3(-5.6, 0, 3.2)
	_box(root, Vector3(0.02, h - 1.85, 0.02), bag + Vector3(0, 1.85 + (h - 1.85) / 2.0, 0), chrome, false)
	_cyl(root, 0.23, 1.15, bag + Vector3(0, 1.3, 0), _plain(Color(0.6, 0.1, 0.08), 0.6))
	_collider(root, Vector3(0.5, 1.2, 0.5), bag + Vector3(0, 1.3, 0))
	# Maty, ławeczki, recepcja.
	_box(root, Vector3(2.6, 0.03, 3.4), Vector3(-1.5, 0.015, 4.0), _plain(Color(0.1, 0.25, 0.55), 0.9), false)
	_put(root, FURN + "bench.glb", Vector3(-1.5, 0, 1.0), 0.0)
	_put(root, FURN + "benchCushion.glb", Vector3(4.0, 0, d - 0.5), 180.0)
	_put(root, FURN + "desk.glb", Vector3(5.6, 0, 1.6), 0.0)
	_put(root, FURN + "computerScreen.glb", Vector3(5.6, 0.76, 1.55), 180.0, 1.4, false)
	_npc(root, Vector3(5.6, 0, 2.6), 180.0, "skaterMaleA")
	_npc(root, Vector3(1.0, 0, 7.4), 40.0, "survivorFemaleA")
	_put(root, FURN + "trashcan.glb", Vector3(-7.4, 0, 0.6), 0.0)
	_put(root, FURN + "speaker.glb", Vector3(-7.4, 0, d - 0.5), 180.0)
	_put(root, FURN + "speaker.glb", Vector3(7.4, 0, d - 0.5), 180.0)
	_put(root, FURN + "pottedPlant.glb", Vector3(7.4, 0, 0.6), 0.0)
	_put(root, FURN + "kitchenFridgeSmall.glb", Vector3(3.6, 0, 0.45), 0.0)
	_window(root, Vector3(-4.3, 2.3, d - 0.03), Vector2(5.5, 1.6), true)
	_window(root, Vector3(-w / 2.0 + 0.03, 2.3, 7.0), Vector2(3.0, 1.6), false)
	for x in [-5.0, 0.0, 5.0]:
		for z in [2.5, 6.0, 9.5]:
			_ceiling_panel(root, Vector3(x, h - 0.03, z), Vector2(2.4, 0.35))
	_light(root, Vector3(-4.0, h - 0.5, 4.0), 10.0, 1.2, Color(0.95, 0.97, 1.0))
	_light(root, Vector3(4.0, h - 0.5, 4.0), 10.0, 1.2, Color(0.95, 0.97, 1.0))
	_light(root, Vector3(-2.0, h - 0.5, 9.0), 10.0, 1.1, Color(0.95, 0.97, 1.0))
	rooms[Kind.GYM].spots.append({"pos": o + Vector3(-4.35, 0, 6.6), "r": 2.2, "text": _train_text, "fn": _train})
	rooms[Kind.GYM].spots.append({"pos": o + bag + Vector3(0.9, 0, -0.6), "r": 1.0, "text": "Uderz w worek", "fn": _punch})


# --- Hotel: hol ---

func _build_hotel(o: Vector3) -> void:
	var w := 18.0
	var d := 13.0
	var h := 5.0
	var root := _room(Kind.HOTEL, o, Vector3(w, h, d), _wall_mat(Color(0.92, 0.88, 0.79)), _floor_mat(2, Color(0.9, 0.87, 0.82), Color(0.5, 0.45, 0.4), 1.5), Color(0.95, 0.94, 0.9))
	var gold := _plain(Color(0.85, 0.65, 0.3), 0.3, 0.9)
	var cream := _plain(Color(0.95, 0.93, 0.88), 0.6)
	# Kolumny.
	for cx in [-4.6, 4.6]:
		for cz in [4.0, 8.6]:
			_box(root, Vector3(0.7, h, 0.7), Vector3(cx, h / 2.0, cz), cream)
			_box(root, Vector3(0.84, 0.3, 0.84), Vector3(cx, 0.15, cz), gold, false)
			_box(root, Vector3(0.84, 0.2, 0.84), Vector3(cx, h - 0.1, cz), gold, false)
	# Czerwony chodnik od wejścia do wind.
	_box(root, Vector3(2.0, 0.012, d - 1.6), Vector3(0, 0.006, d / 2.0 + 0.2), _plain(Color(0.5, 0.07, 0.08), 0.95), false)
	# Windy w tylnej ścianie: lewa do apartamentu, prawa na dach.
	_elevator(Kind.HOTEL, root, Vector3(-2.2, 0, d), 0.0, Kind.HOTEL_UP, 0)
	_elevator(Kind.HOTEL, root, Vector3(2.2, 0, d), 0.0, Kind.ROOF, 0)
	_box(root, Vector3(6.6, 0.9, 0.03), Vector3(0, 3.8, d - 0.015), _plain(Color(0.16, 0.1, 0.07), 0.4), false)
	_label(root, "HOTEL CENTRALNY", Vector3(0, 3.8, d - 0.04), PI, 96, 0.008, Color(1.0, 0.78, 0.4))
	# Recepcja po prawej.
	for i in 4:
		_put(root, FURN + "kitchenBar.glb", Vector3(6.4, 0, 4.6 + i * 0.86), 90.0)
	_put(root, FURN + "kitchenBarEnd.glb", Vector3(6.4, 0, 4.6 + 4 * 0.86), 90.0)
	_put(root, FURN + "computerScreen.glb", Vector3(6.55, 0.86, 5.6), 270.0, 1.2, false)
	_npc(root, Vector3(7.7, 0, 6.2), 270.0, "survivorFemaleA")
	_box(root, Vector3(0.05, 1.2, 2.4), Vector3(w / 2.0 - 0.03, 1.9, 6.2), _plain(Color(0.3, 0.18, 0.1), 0.5), false)
	for i in 12:
		_box(root, Vector3(0.03, 0.08, 0.05), Vector3(w / 2.0 - 0.07, 1.5 + (i / 4) * 0.35, 5.4 + (i % 4) * 0.5), gold, false)
	_label(root, "RECEPCJA", Vector3(w / 2.0 - 0.03, 2.9, 6.2), -PI / 2.0, 72, 0.007, Color(0.9, 0.7, 0.35))
	# Strefa wypoczynku po lewej.
	_put(root, FURN + "rugRectangle.glb", Vector3(-6.0, 0.005, 6.2), 90.0, 2.8, false)
	_put(root, FURN + "loungeSofaLong.glb", Vector3(-8.2, 0, 6.2), 90.0)
	_put(root, FURN + "loungeChair.glb", Vector3(-4.6 + 0.9, 0, 5.4), 270.0)
	_put(root, FURN + "loungeChair.glb", Vector3(-4.6 + 0.9, 0, 7.2), 270.0)
	_put(root, FURN + "tableCoffeeGlass.glb", Vector3(-6.2, 0, 6.3), 90.0)
	_put(root, FURN + "lampRoundFloor.glb", Vector3(-8.4, 0, 8.6), 0.0)
	_put(root, FURN + "lampRoundFloor.glb", Vector3(-8.4, 0, 3.8), 0.0)
	for p in [Vector3(-8.3, 0, 0.6), Vector3(8.3, 0, 0.6), Vector3(-8.3, 0, d - 0.6), Vector3(8.3, 0, d - 0.6), Vector3(-4.8, 0, d - 0.5), Vector3(4.8, 0, d - 0.5)]:
		_put(root, FURN + "pottedPlant.glb", p, _rng.randf_range(0, 360), 2.6)
	_put(root, FURN + "coatRackStanding.glb", Vector3(-2.0, 0, 0.6), 0.0)
	_put(root, FURN + "rugDoormat.glb", Vector3(0, 0.01, 1.0), 0.0, 2.4, false)
	_window(root, Vector3(-w / 2.0 + 0.03, 2.4, 6.2), Vector2(4.0, 3.0), false)
	# Żyrandol.
	var chand := Vector3(0, h - 1.0, 6.2)
	_box(root, Vector3(0.02, 0.9, 0.02), chand + Vector3(0, 0.55, 0), gold, false)
	_cyl(root, 0.6, 0.06, chand, gold)
	for i in 10:
		var ang := TAU * i / 10.0
		_sphere(root, 0.08, chand + Vector3(cos(ang) * 0.55, -0.12, sin(ang) * 0.55), _mat("bulb2", func() -> Material: return _glow(Color(1.0, 0.88, 0.65), 5.0)))
	_light(root, chand + Vector3(0, -0.4, 0), 12.0, 1.5, Color(1.0, 0.88, 0.7))
	_light(root, Vector3(-6.0, 3.0, 6.0), 9.0, 0.9, Color(1.0, 0.85, 0.65))
	_light(root, Vector3(6.0, 3.0, 6.0), 9.0, 0.9, Color(1.0, 0.85, 0.65))
	_light(root, Vector3(0, 3.0, d - 1.5), 8.0, 0.8, Color(1.0, 0.9, 0.75))
	rooms[Kind.HOTEL].spots.append({"pos": o + Vector3(5.2, 0, 6.2), "r": 1.6, "text": "Porozmawiaj z recepcją", "fn": _hotel_desk})


# --- Hotel: apartament na górze (tylko windą) ---

func _build_hotel_up(o: Vector3) -> void:
	var w := 14.0
	var d := 12.0
	var h := 3.2
	var root := _room(Kind.HOTEL_UP, o, Vector3(w, h, d), _wall_mat(Color(0.86, 0.8, 0.72)), _floor_mat(1, Color(0.62, 0.46, 0.32), Color(0.5, 0.36, 0.24), 0.2), Color(0.96, 0.95, 0.92), false)
	_elevator(Kind.HOTEL_UP, root, Vector3(-5.0, 0, 0), 180.0, Kind.HOTEL, 0)
	_elevator(Kind.HOTEL_UP, root, Vector3(-1.4, 0, 0), 180.0, Kind.ROOF, 1)
	# Łazienka w prawym przednim rogu.
	var tile := _plain(Color(0.93, 0.94, 0.95), 0.25)
	_partition(root, Vector2(2.9, 0.0), Vector2(2.9, 4.6), h, tile)
	_partition(root, Vector2(4.2, 4.6), Vector2(7.0, 4.6), h, tile)
	_box(root, Vector3(1.3, h - 2.3, 0.12), Vector3(3.55, 2.3 + (h - 2.3) / 2.0, 4.6), tile)
	_box(root, Vector3(4.0, 0.012, 4.55), Vector3(4.95, 0.006, 2.3), _floor_mat(0, Color(0.85, 0.87, 0.9), Color(0.7, 0.72, 0.76), 0.35), false)
	_put(root, FURN + "bathtub.glb", Vector3(5.6, 0, 0.55), 0.0)
	_put(root, FURN + "toilet.glb", Vector3(6.55, 0, 3.4), 270.0)
	_put(root, FURN + "bathroomSink.glb", Vector3(3.3, 0, 2.2), 90.0)
	_put(root, FURN + "bathroomMirror.glb", Vector3(3.0, 1.3, 2.2), 90.0, 2.0, false)
	_put(root, FURN + "bathroomCabinet.glb", Vector3(3.3, 0, 3.4), 90.0)
	_light(root, Vector3(4.9, h - 0.4, 2.3), 4.5, 0.9, Color(1.0, 0.97, 0.92))
	_ceiling_panel(root, Vector3(4.9, h - 0.03, 2.3), Vector2(0.6, 0.6))
	# Sypialnia.
	var bed := _put(root, FURN + "bedDouble.glb", Vector3(4.6, 0, d - 2.1), 180.0)
	_put(root, FURN + "cabinetBedDrawerTable.glb", Vector3(2.7, 0, d - 0.4), 180.0)
	_put(root, FURN + "cabinetBedDrawerTable.glb", Vector3(6.5, 0, d - 0.4), 180.0)
	_put(root, FURN + "lampSquareTable.glb", Vector3(2.7, 0.66, d - 0.4), 0.0, 1.6, false)
	_put(root, FURN + "lampSquareTable.glb", Vector3(6.5, 0.66, d - 0.4), 0.0, 1.6, false)
	_put(root, FURN + "rugRectangle.glb", Vector3(4.6, 0.005, d - 4.2), 90.0, 2.2, false)
	var cab := _put(root, FURN + "cabinetTelevision.glb", Vector3(5.2, 0, 4.95), 0.0)
	var cy: float = (cab.get_meta("size") as Vector3).y
	var tv := _put(root, FURN + "televisionModern.glb", Vector3(5.2, cy, 4.98), 0.0, 2.2, false)
	var tvs: Vector3 = tv.get_meta("size")
	_box(root, Vector3(tvs.x * 0.9, tvs.y * 0.62, 0.02), Vector3(5.2, cy + tvs.y * 0.58, 5.05), _tv_mat, false)
	# Salon z widokiem.
	_put(root, FURN + "rugRound.glb", Vector3(-3.4, 0.005, 8.6), 0.0, 2.6, false)
	_put(root, FURN + "loungeSofaCorner.glb", Vector3(-4.6, 0, 7.4), 0.0)
	_put(root, FURN + "loungeSofa.glb", Vector3(-2.2, 0, 7.4), 0.0)
	_put(root, FURN + "tableCoffeeGlass.glb", Vector3(-3.4, 0, 9.0), 0.0)
	_put(root, FURN + "loungeChairRelax.glb", Vector3(-6.0, 0, 10.6), 30.0)
	_put(root, FURN + "desk.glb", Vector3(-6.4, 0, 4.0), 90.0)
	_put(root, FURN + "laptop.glb", Vector3(-6.4, 0.76, 4.0), 90.0, 1.5, false)
	_put(root, FURN + "chairModernCushion.glb", Vector3(-5.5, 0, 4.0), 270.0)
	_put(root, FURN + "kitchenFridgeSmall.glb", Vector3(1.2, 0, 0.45), 0.0)
	_put(root, FURN + "pottedPlant.glb", Vector3(-0.2, 0, d - 0.6), 0.0)
	_put(root, FURN + "lampRoundFloor.glb", Vector3(-6.4, 0, 6.4), 0.0)
	_put(root, FURN + "coatRackStanding.glb", Vector3(2.3, 0, 0.5), 0.0)
	_window(root, Vector3(-3.4, 1.6, d - 0.03), Vector2(5.0, 2.0), true)
	_window(root, Vector3(w / 2.0 - 0.03, 1.6, 8.0), Vector2(2.6, 1.8), false)
	_window(root, Vector3(-w / 2.0 + 0.03, 1.6, 9.0), Vector2(3.0, 1.8), false)
	for p in [Vector3(-3.4, h - 0.03, 8.0), Vector3(4.6, h - 0.03, 8.0), Vector3(-3.0, h - 0.03, 2.5)]:
		_ceiling_panel(root, p, Vector2(0.7, 0.7))
	_light(root, Vector3(-3.4, h - 0.5, 8.0), 7.5, 1.0, Color(1.0, 0.86, 0.68))
	_light(root, Vector3(4.6, h - 0.5, 8.0), 6.5, 0.8, Color(1.0, 0.86, 0.68))
	_light(root, Vector3(-3.0, h - 0.5, 2.5), 7.0, 0.9, Color(1.0, 0.92, 0.8))
	var bp: Vector3 = bed.position
	rooms[Kind.HOTEL_UP].spots.append({"pos": o + Vector3(bp.x - 1.6, 0, bp.z - 0.4), "r": 1.4, "text": _sleep_text, "fn": _sleep})
	rooms[Kind.HOTEL_UP].spots.append({"pos": o + Vector3(5.2, 0, 6.3), "r": 0.9, "text": "Włącz / wyłącz telewizor", "fn": _tv})
	rooms[Kind.HOTEL_UP].spots.append({"pos": o + Vector3(4.6, 0, 1.6), "r": 1.1, "text": "Weź prysznic", "fn": _shower})


# --- Biurowiec: piętro open space (tylko windą) ---

func _build_office_up(o: Vector3) -> void:
	var w := 18.0
	var d := 13.0
	var h := 3.6
	var root := _room(Kind.OFFICE_UP, o, Vector3(w, h, d), _wall_mat(Color(0.88, 0.89, 0.9)), _floor_mat(0, Color(0.42, 0.45, 0.5), Color(0.36, 0.39, 0.44), 0.6), Color(0.92, 0.92, 0.93), false)
	_elevator(Kind.OFFICE_UP, root, Vector3(-6.5, 0, 0), 180.0, Kind.OFFICE, 0)
	_elevator(Kind.OFFICE_UP, root, Vector3(-2.9, 0, 0), 180.0, Kind.ROOF, 1)
	# Rzędy biurek.
	var top := 0.76
	var k := 0
	for z in [3.6, 6.2, 8.8]:
		for x in [-7.0, -5.6, -4.2, -1.6, -0.2, 1.2]:
			var dk := _put(root, FURN + "desk.glb", Vector3(x, 0, z), 180.0)
			top = (dk.get_meta("size") as Vector3).y
			if k % 3 == 2:
				_put(root, FURN + "laptop.glb", Vector3(x, top, z - 0.05), 0.0, 1.5, false)
			else:
				_put(root, FURN + "computerScreen.glb", Vector3(x, top, z - 0.15), 0.0, 1.4, false)
				_put(root, FURN + "computerKeyboard.glb", Vector3(x, top, z + 0.2), 0.0, 1.4, false)
			_put(root, FURN + "chairDesk.glb", Vector3(x, 0, z + 0.85), 180.0 + _rng.randf_range(-25, 25))
			k += 1
	_npc(root, Vector3(-4.9, 0, 5.0), 200.0, "skaterMaleA")
	_npc(root, Vector3(0.5, 0, 7.6), 160.0, "survivorFemaleA")
	_npc(root, Vector3(2.6, 0, 1.3), 30.0, "survivorMaleB")
	# Sala konferencyjna za szkłem.
	var glass := _mat("roofglass", _glass_mat)
	_partition(root, Vector2(4.0, 0.0), Vector2(4.0, 3.0), h, glass)
	_partition(root, Vector2(4.0, 4.5), Vector2(9.0, 4.5), h, glass)
	_put(root, FURN + "tableGlass.glb", Vector3(6.5, 0, 2.2), 90.0, 2.6)
	for cz in [1.5, 2.9]:
		_put(root, FURN + "chairModernCushion.glb", Vector3(5.6, 0, cz), 90.0)
		_put(root, FURN + "chairModernCushion.glb", Vector3(7.4, 0, cz), 270.0)
	_box(root, Vector3(0.04, 1.2, 2.2), Vector3(w / 2.0 - 0.03, 1.6, 2.2), _plain(Color(0.97, 0.97, 0.97), 0.3), false)
	# Gabinet prezesa z sejfem.
	var wall := _wall_mat(Color(0.75, 0.68, 0.6))
	_partition(root, Vector2(3.5, 9.2), Vector2(3.5, d), h, wall)
	_partition(root, Vector2(3.5, 8.0), Vector2(9.0, 8.0), h, wall)
	_label(root, "PREZES", Vector3(6.2, 2.5, 7.93), PI, 64, 0.007, Color(0.85, 0.7, 0.35))
	_put(root, FURN + "rugRectangle.glb", Vector3(6.4, 0.005, 10.6), 0.0, 2.4, false)
	_put(root, FURN + "deskCorner.glb", Vector3(6.4, 0, 11.0), 180.0)
	_put(root, FURN + "chairDesk.glb", Vector3(6.4, 0, 12.1), 180.0)
	_put(root, FURN + "laptop.glb", Vector3(6.2, 0.76, 10.9), 0.0, 1.5, false)
	_put(root, FURN + "bookcaseClosedWide.glb", Vector3(4.0, 0, d - 0.3), 180.0)
	_put(root, FURN + "pottedPlant.glb", Vector3(8.4, 0, d - 0.5), 0.0)
	var safe := Vector3(w / 2.0 - 0.38, 0, 9.3)
	var steel := _plain(Color(0.25, 0.27, 0.3), 0.3, 0.8)
	_box(root, Vector3(0.72, 0.95, 0.75), safe + Vector3(0, 0.475, 0), steel)
	_cyl(root, 0.08, 0.04, safe + Vector3(-0.38, 0.6, 0), _plain(Color(0.8, 0.8, 0.82), 0.2, 1.0), Vector3(0, 0, PI / 2.0))
	_box(root, Vector3(0.04, 0.2, 0.04), safe + Vector3(-0.38, 0.35, 0.18), _plain(Color(0.8, 0.8, 0.82), 0.2, 1.0), false)
	# Kawa, rośliny, okna.
	_put(root, FURN + "sideTable.glb", Vector3(1.2, 0, 0.45), 0.0)
	_put(root, FURN + "kitchenCoffeeMachine.glb", Vector3(1.2, 0.62, 0.45), 0.0, 1.6, false)
	_put(root, FURN + "trashcan.glb", Vector3(2.2, 0, 0.4), 0.0)
	for p in [Vector3(-8.4, 0, d - 0.6), Vector3(3.0, 0, 5.5), Vector3(-8.4, 0, 1.6)]:
		_put(root, FURN + "pottedPlant.glb", p, _rng.randf_range(0, 360), 2.4)
	_window(root, Vector3(-5.6, 1.9, d - 0.03), Vector2(4.0, 2.0), true)
	_window(root, Vector3(-0.6, 1.9, d - 0.03), Vector2(4.0, 2.0), true)
	_window(root, Vector3(6.4, 1.9, d - 0.03), Vector2(3.0, 2.0), true)
	_window(root, Vector3(-w / 2.0 + 0.03, 1.9, 6.0), Vector2(4.0, 2.0), false)
	_window(root, Vector3(w / 2.0 - 0.03, 1.9, 6.2), Vector2(2.0, 2.0), false)
	for x in [-5.6, -0.6, 6.4]:
		for z in [2.5, 6.0, 10.0]:
			_ceiling_panel(root, Vector3(x, h - 0.03, z), Vector2(1.2, 1.2))
	_light(root, Vector3(-4.5, h - 0.5, 4.5), 10.0, 1.1)
	_light(root, Vector3(0.5, h - 0.5, 8.0), 10.0, 1.1)
	_light(root, Vector3(6.4, h - 0.5, 10.4), 6.0, 0.9)
	_light(root, Vector3(6.4, h - 0.5, 2.2), 6.0, 0.9)
	rooms[Kind.OFFICE_UP].spots.append({"pos": o + safe + Vector3(-1.1, 0, 0), "r": 1.1, "text": _safe_text, "fn": _safe})
	rooms[Kind.OFFICE_UP].spots.append({"pos": o + Vector3(-0.2, 0, 7.0), "r": 0.9, "text": "Zajrzyj do komputera", "fn": _computer})
	rooms[Kind.OFFICE_UP].spots.append({"pos": o + Vector3(1.2, 0, 1.4), "r": 1.0, "text": "Kup kawę ($2)", "fn": _coffee})


# --- Dach budynku (taras widokowy na prawdziwym dachu) ---

func _build_roof(d: Dictionary) -> void:
	if rooms.has(Kind.ROOF):
		rooms[Kind.ROOF].root.free()
		rooms.erase(Kind.ROOF)
	var top: Vector3 = d.get("roof", Vector3(0, 20, 0))
	var rs: Vector2 = d.get("roof_size", Vector2(14, 14))
	var face: Vector3 = d.face
	_roof_y = top.y
	var root := Node3D.new()
	add_child(root)
	root.position = top
	root.rotation.y = atan2(face.x, face.z)
	rooms[Kind.ROOF] = {"root": root, "entry": top, "spots": [], "elevs": []}
	# Lokalnie: X wzdłuż fasady, +Z w stronę ulicy.
	var W := maxf(rs.x, 9.0)
	var D := maxf(rs.y, 9.0)
	var deck := 0.14
	_box(root, Vector3(W - 0.3, deck, D - 0.3), Vector3(0, deck / 2.0, 0), _mat("deck", func() -> Material: return _floor_mat(1, Color(0.5, 0.36, 0.24), Color(0.38, 0.27, 0.18), 0.2)))
	# Murek z balustradą ze szkła i niewidoczna wysoka ściana (żeby nie spaść).
	var concrete := _mat("roofcon", func() -> Material: return _plain(Color(0.55, 0.55, 0.53), 0.9))
	var glass := _mat("roofglass", _glass_mat)
	var steel := _mat("steel", func() -> Material: return _plain(Color(0.74, 0.76, 0.79), 0.22, 0.9))
	var bulbs: Array[Transform3D] = []
	for side in 4:
		var along_x := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		var length := W - 0.3 if along_x else D - 0.3
		var pos := Vector3(0, 0, sgn * (D / 2.0 - 0.27)) if along_x else Vector3(sgn * (W / 2.0 - 0.27), 0, 0)
		var sz := Vector3(length, 0.5, 0.24) if along_x else Vector3(0.24, 0.5, length)
		_box(root, sz, pos + Vector3(0, deck + 0.25, 0), concrete, false)
		var gs := Vector3(length, 0.85, 0.03) if along_x else Vector3(0.03, 0.85, length)
		_box(root, gs, pos + Vector3(0, deck + 0.5 + 0.425, 0), glass, false)
		var rail := Vector3(length, 0.05, 0.07) if along_x else Vector3(0.07, 0.05, length)
		_box(root, rail, pos + Vector3(0, deck + 1.38, 0), steel, false)
		var col := Vector3(length, 3.0, 0.3) if along_x else Vector3(0.3, 3.0, length)
		_collider(root, col, pos + Vector3(0, deck + 1.5, 0))
		var n := int(length / 1.2)
		for i in n:
			var t := -length / 2.0 + (i + 0.5) * length / n
			var bp := pos + (Vector3(t, 0, 0) if along_x else Vector3(0, 0, t)) + Vector3(0, deck + 1.45, 0)
			bulbs.append(Transform3D(Basis(), bp))
	var bm := SphereMesh.new()
	bm.radius = 0.06
	bm.height = 0.12
	bm.radial_segments = 8
	bm.rings = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = bulbs.size()
	for i in bulbs.size():
		mm.set_instance_transform(i, bulbs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat("bulb3", func() -> Material: return _glow(Color(1.0, 0.8, 0.5), 4.0))
	root.add_child(mmi)
	# Nadbudówka z dwiema windami (przodem do ulicy).
	var kz := -D / 2.0 + 1.9
	_box(root, Vector3(7.6, 2.9, 2.6), Vector3(0, deck + 1.45, kz), concrete)
	_box(root, Vector3(7.9, 0.15, 2.9), Vector3(0, deck + 2.97, kz), _plain(Color(0.3, 0.3, 0.32), 0.7), false)
	var lobby: int = d.kind
	_elevator(Kind.ROOF, root, Vector3(-1.85, deck, kz + 1.3), 180.0, lobby, 1)
	_elevator(Kind.ROOF, root, Vector3(1.85, deck, kz + 1.3), 180.0, UPPER.get(lobby, lobby), 1)
	_box(root, Vector3(1.2, 0.9, 1.0), Vector3(W / 2.0 - 1.4, deck + 0.45, kz), _plain(Color(0.7, 0.71, 0.72), 0.5, 0.4))
	_box(root, Vector3(1.2, 0.9, 1.0), Vector3(-W / 2.0 + 1.4, deck + 0.45, kz), _plain(Color(0.7, 0.71, 0.72), 0.5, 0.4))
	# Leżaki przodem do ulicy, stolik, rośliny.
	for i in 3:
		_put(root, FURN + "loungeChairRelax.glb", Vector3(-2.6 + i * 2.6, deck, D / 2.0 - 1.8), 0.0)
	var tp := Vector3(W / 2.0 - 2.4, deck, 0.0)
	_put(root, FURN + "tableRound.glb", tp, 0.0)
	_put(root, FURN + "chairCushion.glb", tp + Vector3(-0.85, 0, 0), 90.0)
	_put(root, FURN + "chairCushion.glb", tp + Vector3(0.85, 0, 0), 270.0)
	_put(root, FURN + "benchCushion.glb", Vector3(-W / 2.0 + 1.0, deck, 0.0), 90.0)
	for p in [Vector3(-W / 2.0 + 0.9, deck, D / 2.0 - 0.9), Vector3(W / 2.0 - 0.9, deck, D / 2.0 - 0.9), Vector3(-W / 2.0 + 0.9, deck, -1.5), Vector3(W / 2.0 - 0.9, deck, -1.8)]:
		_put(root, FURN + "pottedPlant.glb", p, _rng.randf_range(0, 360), 2.6)
	_light(root, Vector3(0, deck + 2.6, D / 4.0), 12.0, 0.9, Color(1.0, 0.82, 0.55))
	_light(root, Vector3(0, deck + 3.4, kz + 1.6), 6.0, 0.7, Color(1.0, 0.9, 0.75))
	var vp: Vector3 = root.global_transform * Vector3(0, 0, D / 2.0 - 1.0)
	rooms[Kind.ROOF].spots.append({"pos": vp, "r": 2.0, "text": "Podziwiaj panoramę", "fn": _view})
