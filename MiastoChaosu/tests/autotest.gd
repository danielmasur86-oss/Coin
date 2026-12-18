extends Node
## Automatyczny test rozgrywki (uruchamiany bez okna):
## godot --headless --fixed-fps 60 --path . res://tests/autotest.tscn

var main
var frame := 0
var ok := true


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	print("Silnik fizyki: ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	_run()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, true).timeout


func _check(cond: bool, msg: String) -> void:
	print(("[OK]   " if cond else "[BŁĄD] ") + msg)
	if not cond:
		ok = false


func _run() -> void:
	await _wait(1.0)
	var cars := get_tree().get_nodes_in_group("cars")
	_check(cars.size() >= 18, "auta w mieście: %d" % cars.size())
	_check(main.traffic.size() >= 15, "ruch uliczny: %d" % main.traffic.size())

	# Ruch uliczny jedzie?
	var start_pos := {}
	for c in main.traffic:
		start_pos[c] = c.global_position
	await _wait(16.0)
	var moved := 0
	var tot := 0.0
	for c in start_pos:
		if is_instance_valid(c):
			var d: float = (c.global_position - start_pos[c]).length()
			tot += d
			if d > 20.0:
				moved += 1
			else:
				var np: Vector3 = main.city.node_pos(c._to)
				print("   stoi: %s %.1f m, v=%.1f, do skrzyżowania %.1f m, światło=%d, blok=%.1f" % [c.kind, d, c.linear_velocity.length(), np.distance_to(c.global_position), main.city.light_state(absf((np - main.city.node_pos(c._from)).z) > 1.0), c._blocked_t])
	_check(moved >= start_pos.size() * 0.6, "auta AI przejechały >20 m w 16 s: %d/%d (średnio %.1f m)" % [moved, start_pos.size(), tot / max(1, start_pos.size())])
	var upright := 0
	for c in main.traffic:
		if c.global_basis.y.y > 0.8:
			upright += 1
	_check(upright >= main.traffic.size() - 1, "auta stoją na kołach: %d/%d" % [upright, main.traffic.size()])

	# Piesi przechodzą przez jezdnię po pasach.
	var crossing := 0
	var crossed_on_red := true
	for i in 40:
		await _wait(0.5)
		for n in main.get_children():
			if n.get_script() == main.PedScript and n.state == 2:
				crossing += 1
	_check(crossing > 0, "piesi przechodzą przez jezdnię (próbki: %d)" % crossing)
	var hits := 0
	for c in get_tree().get_nodes_in_group("cars"):
		if c.damage > 0.0:
			hits += 1
	print("   auta z uszkodzeniami po jeździe AI: %d" % hits)

	# Chodzenie gracza
	var p0: Vector3 = main.player.global_position
	Input.action_press("move_forward")
	await _wait(2.0)
	Input.action_release("move_forward")
	var walked: float = (main.player.global_position - p0).length()
	_check(walked > 5.0, "gracz idzie: %.1f m w 2 s, y=%.2f" % [walked, main.player.global_position.y])

	# Wsiadanie do auta
	var sport = null
	for c in get_tree().get_nodes_in_group("cars"):
		if c.mode == c.Mode.PARKED and c.kind == "sports":
			sport = c
			break
	main.player.global_position = sport.global_position + Vector3(0, 0, 2.5)
	await _wait(0.3)
	main.toggle_car()
	_check(main.player_car == sport, "gracz wsiadł do auta")
	# Test przyspieszenia na wolnym pasie (bez aut zaparkowanych przed maską).
	var lp: Vector3 = main.city.lane_point(Vector2i(0, 3), Vector2i(1, 3), 0.1)
	for c in get_tree().get_nodes_in_group("cars"):
		if c != sport and c.global_position.distance_to(lp) < 60.0:
			c.queue_free()
	sport.teleport(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP, true), lp + Vector3(0, 0.8, 0)))
	await _wait(0.6)
	var c0: Vector3 = sport.global_position
	Input.action_press("move_forward")
	await _wait(2.5)
	Input.action_release("move_forward")
	var va: float = sport.linear_velocity.length()
	_check(va > 12.0, "przyspieszenie: %.1f km/h po 2,5 s" % (va * 3.6))
	Input.action_press("move_back")
	await _wait(1.0)
	Input.action_release("move_back")
	var vb: float = sport.linear_velocity.length()
	_check(va - vb > 7.0, "hamowanie: z %.0f do %.0f km/h w 1 s" % [va * 3.6, vb * 3.6])
	Input.action_press("move_forward")
	Input.action_press("move_left")
	await _wait(1.5)
	Input.action_release("move_left")
	Input.action_release("move_forward")
	await _wait(2.0)
	_check(sport.global_basis.y.y > 0.7, "auto gracza na kołach (up.y=%.2f)" % sport.global_basis.y.y)
	print("   przejechano: %.1f m, pozycja %s" % [(sport.global_position - c0).length(), sport.global_position])
	main.toggle_car()
	_check(main.player_car == null and main.player.visible, "gracz wysiadł")

	# Uszkodzenia: uderzenie w ścianę z rozpędu.
	var dc = main.player_car if main.player_car else null
	var test_car = null
	for c in get_tree().get_nodes_in_group("cars"):
		if c.mode == c.Mode.PARKED and c.damage == 0.0:
			test_car = c
			break
	var wall_p: Vector3 = Vector3(main.city.half + main.city.ROAD / 2.0 - 6.0, 0.8, main.city.lane_point(Vector2i(6, 2), Vector2i(6, 3), 0.5).z)
	test_car.teleport(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP, true), wall_p - Vector3(4, 0, 0)))
	await _wait(0.7)
	test_car.linear_velocity = Vector3(16, 0, 0)
	await _wait(1.5)
	_check(test_car.damage > 20.0, "uszkodzenie po uderzeniu w mur przy 58 km/h: %.0f%%" % test_car.damage)

	# Pora dnia i pogoda.
	main.atmosphere.hour = 23.0
	main.atmosphere.raining = true
	Game.rain = 1.0
	await _wait(1.0)
	_check(Game.night > 0.9, "noc o 23:00 (night=%.2f)" % Game.night)
	var lit := 0
	for l in main.atmosphere._lamps:
		if l.visible:
			lit += 1
	_check(lit > 0, "latarnie świecą w nocy: %d" % lit)
	main.atmosphere.hour = 13.0
	main.atmosphere.raining = false
	await _wait(0.5)
	_check(Game.night < 0.05, "dzień o 13:00 (night=%.2f)" % Game.night)

	if main.zmode:
		await _zombie_tests()
	else:
		# Pościg
		Game.add_wanted(3)
		var max_chasing := 0
		for i in 6:
			await _wait(2.0)
			var ch := 0
			for p in main.police:
				if is_instance_valid(p) and p.mode == p.Mode.POLICE:
					ch += 1
			max_chasing = maxi(max_chasing, ch)
			print("   t=%ds gwiazdki=%d radiowozy=%d gracz=%s" % [(i + 1) * 2, Game.wanted, main.police.size(), main.player.global_position])
		var chasing := 0
		var closest := INF
		for p in main.police:
			if is_instance_valid(p) and p.mode == p.Mode.POLICE:
				chasing += 1
				closest = minf(closest, p.global_position.distance_to(main.player.global_position))
		_check(max_chasing >= 2, "radiowozy w pościgu: maks. %d (teraz %d, najbliższy %.0f m, gwiazdki %d)" % [max_chasing, chasing, closest, Game.wanted])
		await _wait(15.0)
		print("   gwiazdki po 27 s stania w miejscu: %d (0 = złapany)" % Game.wanted)

	# Misja i monety
	if not main.zmode:
		_check(main.mission.marker_position() != null or main.mission.state == 2, "misja aktywna, stan=%d" % main.mission.state)
	print("   pieniądze: $%d, auta: %d" % [Game.money, get_tree().get_nodes_in_group("cars").size()])
	print("WYNIK: ", "WSZYSTKO OK" if ok else "SĄ BŁĘDY")
	get_tree().quit(0 if ok else 1)


## Tryb zombie: zombie się pojawiają, broń zabija, zombie gryzie, skrzynki, ratowanie, beczki.
func _zombie_tests() -> void:
	var zm = main.zmode
	var pl = main.player
	await _wait(6.0)
	_check(zm.zombies.size() >= 3, "zombie w mieście: %d" % zm.zombies.size())
	# Broń: pistolet, zombie 6 m przed graczem.
	zm.owned["pistol"] = true
	zm.reserve["pistol"] = 48
	zm._equip("pistol")
	await _wait(1.6)
	var cam := get_viewport().get_camera_3d()
	var fwd: Vector3 = -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var z = zm.spawn_zombie(pl.global_position + fwd * 6.0 + Vector3(0, 0.3, 0))
	await _wait(0.5)
	var k0: int = zm.kills
	for i in 14:
		if z.is_dead():
			break
		zm.attack()
		await _wait(0.3)
	_check(z.is_dead() and zm.kills > k0, "pistolet zabija zombie (zabite: %d, amunicja %d/%d)" % [zm.kills, zm.mag["pistol"], zm.reserve["pistol"]])
	# Nóż.
	zm._equip("knife")
	var z2 = zm.spawn_zombie(pl.global_position + fwd * 1.3 + Vector3(0, 0.3, 0))
	await _wait(0.3)
	for i in 8:
		if z2.is_dead():
			break
		zm.attack()
		await _wait(0.55)
	_check(z2.is_dead(), "nóż zabija zombie")
	# Zombie gryzie gracza.
	var h0: float = zm.health
	var z3 = zm.spawn_zombie(pl.global_position + fwd * 1.5 + Vector3(0, 0.3, 0))
	for i in 12:
		await _wait(0.5)
		if zm.health < h0:
			break
	print("   zombie: stan %d, cel %s, odległość %.2f" % [z3.state, str(z3.target), z3.global_position.distance_to(pl.global_position)])
	_check(zm.health < h0, "zombie atakuje gracza: zdrowie %.0f -> %.0f" % [h0, zm.health])
	z3.hit(500.0, fwd, z3.global_position + Vector3(0, 1, 0))
	zm.health = 100.0
	# Skrzynka z bronią.
	var n0: int = zm.owned.size()
	var crate: Node3D = null
	for c in zm._crates:
		if c.get_meta("kind") == "weapon":
			crate = c
			break
	pl.global_position = crate.global_position + Vector3(0, 0.4, 0)
	await _wait(0.6)
	_check(zm.owned.size() > n0, "skrzynka daje broń: %s" % str(zm.owned.keys()))
	# Ratowanie ocalałego.
	var ped: Node3D = null
	for p in get_tree().get_nodes_in_group("peds"):
		if not p._dead:
			ped = p
			break
	pl.global_position = ped.global_position + Vector3(1.0, 0.3, 0)
	await _wait(0.3)
	_check(zm.try_interact(), "ocalały idzie za graczem")
	pl.global_position = zm.safe_pos + Vector3(1.0, 0.4, 0)
	ped.global_position = zm.safe_pos + Vector3(3.0, 0.2, 0)
	await _wait(1.0)
	_check(zm.rescued >= 1, "uratowano w strefie bezpiecznej: %d (ped valid=%s follower=%s dead=%s dist=%.1f)" % [zm.rescued, is_instance_valid(ped), ped.follower if is_instance_valid(ped) else false, ped._dead if is_instance_valid(ped) else false, ped.global_position.distance_to(zm.safe_pos) if is_instance_valid(ped) else -1.0])
	# Wybuchowa beczka.
	var b0: int = zm.barrels_blown
	zm._blow_barrel(zm._barrels[0])
	await _wait(0.5)
	_check(zm.barrels_blown > b0, "beczka wybucha")
	print("   rozdział: %d, zabite %d, uratowani %d" % [zm.chapter, zm.kills, zm.rescued])
