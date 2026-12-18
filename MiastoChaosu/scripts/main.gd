extends Node3D
## Główna scena: buduje świat, tworzy gracza, auta, pieszych, monety, misje
## i zarządza pościgiem policji.

const CityScript := preload("res://scripts/city.gd")
const CarScript := preload("res://scripts/car.gd")
const PlayerScript := preload("res://scripts/player.gd")
const PedScript := preload("res://scripts/pedestrian.gd")
const CoinScript := preload("res://scripts/coin.gd")
const CamScript := preload("res://scripts/camera_rig.gd")
const MissionScript := preload("res://scripts/mission.gd")
const HudScript := preload("res://scripts/hud.gd")
const AudioScript := preload("res://scripts/audio.gd")
const AtmosphereScript := preload("res://scripts/atmosphere.gd")
const SkidScript := preload("res://scripts/skidmarks.gd")
const InteriorsScript := preload("res://scripts/interiors.gd")
const ZombieModeScript := preload("res://scripts/zombie_mode.gd")
## Tryb „Miasto Zombie” (fabuła, bronie, zombie). false = dawna gra kurierska z policją.
const ZOMBIE_MODE := true

const TRAFFIC_COUNT := 30
const PARKED_COUNT := 14
const PED_COUNT := 110
const COIN_COUNT := 45
const POLICE_BY_LEVEL := [0, 1, 2, 3, 5, 7]
# Kolory jak na prawdziwej ulicy: dużo srebrnych, szarych, czarnych i białych.
const CAR_COLORS := [
	Color(0.75, 0.76, 0.78), Color(0.75, 0.76, 0.78), Color(0.42, 0.44, 0.47), Color(0.42, 0.44, 0.47),
	Color(0.05, 0.05, 0.06), Color(0.05, 0.05, 0.06), Color(0.92, 0.92, 0.9), Color(0.92, 0.92, 0.9),
	Color(0.12, 0.2, 0.42), Color(0.5, 0.06, 0.07), Color(0.2, 0.28, 0.22), Color(0.55, 0.45, 0.32),
	Color(0.75, 0.1, 0.08), Color(0.1, 0.35, 0.65),
]
const CAR_KINDS := ["sedan", "sedan", "hatch", "hatch", "hatch", "suv", "suv", "van", "sports", "taxi",
	"kombi", "kombi", "compact", "compact", "pickup", "coupe"]

var city: CityScript
var player: PlayerScript
var cam_rig: CamScript
var hud: HudScript
var mission: MissionScript
var player_car: CarScript = null
var traffic: Array[CarScript] = []
var police: Array[CarScript] = []

# Sterowanie dotykowe (ustawiane przez HUD).
var touch_move := Vector2.ZERO
var touch_handbrake := false
var touch_sprint := false
var touch_jump := false

var _police_spawn_t := 0.0
var _traffic_t := 0.0
var _bust_t := 0.0
var _rng := RandomNumberGenerator.new()
var audio: AudioScript
var atmosphere: AtmosphereScript
var skids: SkidScript
var _red_cool := 0.0
var _in_box := false
var interiors: InteriorsScript
var zmode: ZombieModeScript = null
## Gracz jest we wnętrzu budynku; policja i misje widzą wtedy drzwi, którymi wszedł.
var indoors := false
var door_proxy := Node3D.new()


func _ready() -> void:
	_rng.randomize()
	Game.quality_changed.connect(_on_quality_changed)
	atmosphere = AtmosphereScript.new()
	atmosphere.main = self
	add_child(atmosphere)

	city = CityScript.new()
	city.name = "City"
	add_child(city)
	city.build()
	skids = SkidScript.new()
	add_child(skids)
	add_child(door_proxy)
	interiors = InteriorsScript.new()
	interiors.name = "Interiors"
	interiors.main = self
	add_child(interiors)

	cam_rig = CamScript.new()
	add_child(cam_rig)

	player = PlayerScript.new()
	player.name = "Player"
	player.main = self
	player.cam_rig = cam_rig
	add_child(player)
	var start_node := Vector2i(3, 3)
	var road_z: float = city.road_coord(start_node.y)
	var mid_x: float = city.road_coord(start_node.x) + city.P / 2.0
	player.global_position = Vector3(mid_x + 4.0, 0.5, road_z + city.ROAD / 2.0 + 2.2)
	cam_rig.target = player
	cam_rig.yaw = PI / 2.0 - 0.35

	# Sportowe auto zaparkowane obok startu.
	var sport := _spawn_car(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP, true), Vector3(mid_x - 2.0, 0.8, road_z + city.PARK_LANE)), Color(0.8, 0.04, 0.06), false, "sports")
	sport.park()
	# Auta zaparkowane przy krawężnikach.
	for t in city.make_parking_spots(PARKED_COUNT):
		var tt: Transform3D = t
		if tt.origin.distance_to(sport.global_position) < 10.0:
			continue
		var pc := _spawn_car(Transform3D(tt.basis, tt.origin + Vector3(0, 0.8, 0)), _random_color(), false, _random_kind())
		pc.park()

	for i in Game.traffic_count():
		_spawn_traffic_car(false)
	for i in 2:
		_spawn_traffic_car(true)
	for i in Game.ped_count():
		_spawn_ped()
	for i in COIN_COUNT:
		var coin := CoinScript.new()
		coin.city = city
		coin.main = self
		add_child(coin)
		coin.relocate()

	mission = MissionScript.new()
	mission.city = city
	mission.main = self
	add_child(mission)

	audio = AudioScript.new()
	audio.main = self
	add_child(audio)

	hud = HudScript.new()
	hud.main = self
	add_child(hud)
	mission.text_changed.connect(hud.set_mission_text)
	if ZOMBIE_MODE:
		mission.disabled = true
		zmode = ZombieModeScript.new()
		zmode.name = "ZombieMode"
		zmode.main = self
		add_child(zmode)
		for p in get_tree().get_nodes_in_group("peds"):
			p.zmode = zmode

	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not ZOMBIE_MODE:
		hud.toast.call_deferred("Witaj w Mieście Chaosu! Wsiądź do czerwonego auta [F]", Color(1, 0.9, 0.5))


# ---------- Spawning ----------

func _spawn_car(t: Transform3D, color: Color, is_police: bool, kind: String = "sedan") -> CarScript:
	var car: CarScript = CarScript.new()
	car.setup(city, self, color, is_police, kind)
	add_child(car)
	car.teleport(t)
	return car


func _random_color() -> Color:
	return CAR_COLORS[_rng.randi() % CAR_COLORS.size()]


func _random_kind() -> String:
	return CAR_KINDS[_rng.randi() % CAR_KINDS.size()]


func _free_spot(p: Vector3, min_dist: float) -> bool:
	for c in get_tree().get_nodes_in_group("cars"):
		if (c as Node3D).global_position.distance_to(p) < min_dist:
			return false
	if player and player.global_position.distance_to(p) < min_dist:
		return false
	return true


func _spawn_traffic_car(is_police: bool) -> void:
	for attempt in 12:
		var seg: Array[Vector2i] = city.random_segment()
		var p: Vector3 = city.lane_point(seg[0], seg[1], _rng.randf_range(0.3, 0.7))
		if not _free_spot(p, 12.0):
			continue
		var d: Vector3 = (city.node_pos(seg[1]) - city.node_pos(seg[0])).normalized()
		var car := _spawn_car(Transform3D(Basis.looking_at(d, Vector3.UP, true), p + Vector3(0, 0.8, 0)), _random_color(), is_police, "sedan" if is_police else _random_kind())
		car.start_traffic(seg[0], seg[1])
		car.linear_velocity = d * 8.0
		if is_police:
			police.append(car)
		else:
			traffic.append(car)
		return


func _spawn_ped() -> void:
	if get_tree().get_nodes_in_group("peds").size() >= Game.ped_count():
		return
	var b: Vector2i = city.random_block()
	var ring: Array[Vector3] = city.block_ring(b)
	var ped: PedScript = PedScript.new()
	ped.city = city
	var idx := _rng.randi() % 4
	ped.setup(ring, Color.from_hsv(_rng.randf(), _rng.randf_range(0.4, 0.9), _rng.randf_range(0.5, 0.95)), (idx + 1) % 4, _rng.randf() < 0.5)
	ped.zmode = zmode
	ped.add_to_group("peds")
	add_child(ped)
	ped.global_position = ring[idx].lerp(ring[(idx + 1) % 4], _rng.randf())
	ped.knocked_down.connect(func() -> void: get_tree().create_timer(6.0).timeout.connect(_spawn_ped))


## Zmiana jakości w trakcie gry: dopasuj liczbę przechodniów i aut.
func _on_quality_changed(_q: int) -> void:
	var peds := get_tree().get_nodes_in_group("peds")
	var extra := peds.size() - Game.ped_count()
	for p in peds:
		if extra <= 0:
			break
		if p.follower or p._dead:
			continue
		p.remove_from_group("peds")
		p.queue_free()
		extra -= 1
	for i in maxi(0, -extra):
		_spawn_ped()
	var cut := traffic.size() - Game.traffic_count()
	for c in traffic.duplicate():
		if cut <= 0:
			break
		if is_instance_valid(c) and c.mode == c.Mode.TRAFFIC and c != player_car:
			traffic.erase(c)
			c.queue_free()
			cut -= 1


func _spawn_police_chaser() -> void:
	var pp := get_player_target().global_position
	var candidates: Array[Vector2i] = []
	for i in city.N + 1:
		for j in city.N + 1:
			var n := Vector2i(i, j)
			var d: float = (city.node_pos(n) as Vector3).distance_to(pp)
			if d > 70.0 and d < 160.0:
				candidates.append(n)
	if candidates.is_empty():
		return
	var n: Vector2i = candidates[_rng.randi() % candidates.size()]
	var ns: Array[Vector2i] = city.neighbors(n)
	var best: Vector2i = ns[0]
	var best_d := INF
	for m in ns:
		var dd: float = (city.node_pos(m) as Vector3).distance_to(pp)
		if dd < best_d:
			best_d = dd
			best = m
	var p: Vector3 = city.lane_point(n, best, 0.15)
	if not _free_spot(p, 8.0):
		return
	var dir: Vector3 = (city.node_pos(best) - city.node_pos(n)).normalized()
	var car := _spawn_car(Transform3D(Basis.looking_at(dir, Vector3.UP, true), p + Vector3(0, 0.8, 0)), Color.WHITE, true)
	car.start_chase()
	police.append(car)


# ---------- Pomocnicze dla innych skryptów ----------

func get_player_target() -> Node3D:
	if indoors:
		return door_proxy
	return player_car if player_car else player


func get_target_velocity() -> Vector3:
	if indoors:
		return Vector3.ZERO
	return player_car.linear_velocity if player_car else player.velocity


func is_player_body(body: Node) -> bool:
	return body == player or (player_car != null and body == player_car)


func consume_touch_jump() -> bool:
	var j := touch_jump
	touch_jump = false
	return j


func respawn_player() -> void:
	player.global_position = Vector3(0, 1.0, city.road_coord(3) + city.ROAD / 2.0 + 1.6)
	player.velocity = Vector3.ZERO


func respawn_player_car(car: CarScript) -> void:
	var p: Vector3 = city.lane_point(Vector2i(3, 3), Vector2i(4, 3), 0.5)
	car.teleport(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP, true), p + Vector3(0, 1.0, 0)))


# ---------- Wsiadanie / wysiadanie ----------

## Klawisz F / przycisk AUTO: wnętrze, drzwi budynku albo auto.
func toggle_car() -> void:
	if zmode and not indoors and player_car == null and zmode.try_interact():
		return
	if indoors:
		interiors.interact()
	elif player_car:
		_exit_car()
	else:
		var d = _nearest_door(2.0)
		var car := _nearest_car(4.5)
		if d != null and (car == null or car.global_position.distance_to(player.global_position) > d.pos.distance_to(player.global_position)):
			interiors.enter(d)
		else:
			_try_enter_car()


func _nearest_door(max_dist: float) -> Variant:
	var best = null
	var best_d := max_dist
	var pp := player.global_position
	for d in city.doors:
		var dd := Vector2(pp.x - d.pos.x, pp.z - d.pos.z).length()
		if dd < best_d and absf(pp.y - d.pos.y) < 2.0:
			best_d = dd
			best = d
	return best


func _nearest_car(max_dist: float) -> CarScript:
	var best: CarScript = null
	var best_d := max_dist
	for c in get_tree().get_nodes_in_group("cars"):
		var d := (c as Node3D).global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = c
	return best


func _try_enter_car() -> void:
	var car := _nearest_car(4.5)
	if car == null:
		return
	if car.mode == car.Mode.TRAFFIC:
		Game.add_wanted(2 if car.is_police else 1)
		Game.notify.emit("Kradzież radiowozu!" if car.is_police else "Kradzież auta!", Color(1, 0.5, 0.4))
	elif car.mode == car.Mode.POLICE:
		Game.add_wanted(2)
		Game.notify.emit("Ukradłeś radiowóz!", Color(1, 0.5, 0.4))
	traffic.erase(car)
	police.erase(car)
	car.set_player_control()
	if not car.crashed.is_connected(audio.crash):
		car.crashed.connect(audio.crash)
	player_car = car
	player.set_active(false)
	cam_rig.target = car
	cam_rig.car_mode = true


func _exit_car() -> void:
	var car := player_car
	var side_offsets := [Vector3(1.9, 0.3, 0), Vector3(-1.9, 0.3, 0), Vector3(0, 0.3, -3.2), Vector3(0, 2.2, 0)]
	var spot: Vector3 = car.global_position + Vector3(0, 2.2, 0)
	for off: Vector3 in side_offsets:
		var p := car.global_transform * off
		if _is_free(p + Vector3(0, 0.9, 0)):
			spot = p
			break
	car.park()
	player_car = null
	player.set_active(true)
	player.global_position = spot
	cam_rig.target = player
	cam_rig.car_mode = false


func _is_free(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.35
	s.height = 1.6
	q.shape = s
	q.transform = Transform3D(Basis(), p)
	q.collision_mask = 1 | 4
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# ---------- Pętla gry ----------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and not hud.touch_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("interact"):
		toggle_car()
	elif event.is_action_pressed("help"):
		hud.toggle_help()
	elif event.is_action_pressed("quality"):
		Game.cycle_quality()


func _process(_delta: float) -> void:
	if indoors:
		hud.set_hint(interiors.hint_text())
	elif player_car:
		hud.set_hint("[F] wysiądź   [Spacja] ręczny   [R] postaw auto" if not hud.touch_enabled else "")
	else:
		var near := _nearest_car(4.5)
		var dr = _nearest_door(2.0)
		if zmode and zmode.nearest_person(2.6):
			hud.set_hint("[F] zabierz ocalałego ze sobą" if not hud.touch_enabled else "AUTO: zabierz ocalałego")
		elif dr != null:
			var nm: String = interiors.NAMES[dr.kind]
			hud.set_hint(("[F] wejdź: " if not hud.touch_enabled else "Naciśnij AUTO: ") + nm)
		elif near:
			hud.set_hint("[F] wsiądź do auta" if not hud.touch_enabled else "Naciśnij AUTO, by wsiąść")
		else:
			hud.set_hint("")


func _physics_process(delta: float) -> void:
	_check_red_light(delta)
	_update_police(delta)
	_check_bust(delta)
	_traffic_t -= delta
	if _traffic_t <= 0.0:
		_traffic_t = 2.0
		var alive_t: Array[CarScript] = []
		for c in traffic:
			if is_instance_valid(c) and c.mode == c.Mode.TRAFFIC:
				alive_t.append(c)
		traffic = alive_t
		if traffic.size() < Game.traffic_count():
			_spawn_traffic_car(false)


## Wjazd na skrzyżowanie na czerwonym świetle przy policji = gwiazdka.
func _check_red_light(delta: float) -> void:
	_red_cool = maxf(0.0, _red_cool - delta)
	if player_car == null:
		_in_box = false
		return
	var p := player_car.global_position
	var n: Vector2i = city.nearest_node(p)
	var c: Vector3 = city.node_pos(n)
	var h: float = city.ROAD / 2.0
	var inside := absf(p.x - c.x) < h and absf(p.z - c.z) < h
	if inside and not _in_box:
		var v := player_car.linear_velocity
		v.y = 0.0
		if v.length() > 5.0:
			var ns := absf(v.z) > absf(v.x)
			# Sprawdź, czy auto wjechało od strony swojego kierunku (a nie skręca w środku).
			var entry := (p - c)
			var from_side := absf(entry.z) > absf(entry.x) if ns else absf(entry.x) > absf(entry.z)
			if from_side and city.light_state(ns) == 2 and _red_cool <= 0.0:
				_red_cool = 4.0
				var seen := false
				for q in police:
					if is_instance_valid(q) and q.global_position.distance_to(p) < 45.0:
						seen = true
						break
				if seen:
					Game.add_wanted(1)
					Game.notify.emit("Przejazd na czerwonym! Policja to widziała.", Color(1, 0.45, 0.4))
				else:
					Game.notify.emit("Przejazd na czerwonym!", Color(1, 0.75, 0.5))
	_in_box = inside


func _update_police(delta: float) -> void:
	var alive_p: Array[CarScript] = []
	for c in police:
		if is_instance_valid(c) and c != player_car:
			alive_p.append(c)
	police = alive_p
	var want: int = POLICE_BY_LEVEL[Game.wanted]
	var chasing := 0
	for p in police:
		if p.mode == p.Mode.POLICE:
			chasing += 1
	if Game.wanted > 0:
		# Najpierw do pościgu dołączają radiowozy patrolujące okolicę.
		for p in police:
			if chasing >= want:
				break
			if p.mode == p.Mode.TRAFFIC and p.global_position.distance_to(get_player_target().global_position) < 120.0:
				p.start_chase()
				chasing += 1
		_police_spawn_t -= delta
		if chasing < want and _police_spawn_t <= 0.0 and police.size() < 9:
			_police_spawn_t = maxf(1.0, 4.0 - Game.wanted * 0.6)
			_spawn_police_chaser()
	else:
		# Po zgubieniu pościgu nadmiarowe radiowozy znikają, gdy są daleko.
		var pp := get_player_target().global_position
		var kept := 0
		for p in police:
			if p.global_position.distance_to(pp) > 90.0 and kept >= 2:
				p.queue_free()
			else:
				kept += 1


func _check_bust(delta: float) -> void:
	if Game.wanted == 0 or indoors:
		_bust_t = 0.0
		hud.set_bust_progress(0.0)
		return
	var tgt := get_player_target()
	var spd := get_target_velocity().length()
	var near := false
	for p in police:
		if p.mode == p.Mode.POLICE and p.global_position.distance_to(tgt.global_position) < 8.0 and p.linear_velocity.length() < 6.0:
			near = true
			break
	if near and spd < 3.0:
		_bust_t += delta
	else:
		_bust_t = maxf(0.0, _bust_t - delta * 0.7)
	hud.set_bust_progress(_bust_t / 3.0)
	if _bust_t > 3.0:
		_busted()


func _busted() -> void:
	_bust_t = 0.0
	var fine := int(Game.money * 0.25)
	Game.add_money(-fine)
	Game.set_wanted(0)
	mission.fail("areszt")
	hud.big_message("ZATRZYMANY!", Color(0.4, 0.6, 1.0))
	Game.notify.emit("Mandat: $%d" % fine, Color(0.7, 0.8, 1.0))
	if player_car:
		_exit_car()
	player.global_position = Vector3(city.road_coord(0) + 10.0, 0.5, city.road_coord(0) + 10.0)
	for p in police:
		if is_instance_valid(p):
			p.queue_free()
	police.clear()
