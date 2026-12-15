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
	await _wait(8.0)
	var moved := 0
	var tot := 0.0
	for c in start_pos:
		if is_instance_valid(c):
			var d: float = (c.global_position - start_pos[c]).length()
			tot += d
			if d > 20.0:
				moved += 1
	_check(moved >= start_pos.size() * 0.6, "auta AI przejechały >20 m w 8 s: %d/%d (średnio %.1f m)" % [moved, start_pos.size(), tot / max(1, start_pos.size())])
	var upright := 0
	for c in main.traffic:
		if c.global_basis.y.y > 0.8:
			upright += 1
	_check(upright >= main.traffic.size() - 1, "auta stoją na kołach: %d/%d" % [upright, main.traffic.size()])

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
		if c.mode == c.Mode.PARKED:
			sport = c
	main.player.global_position = sport.global_position + Vector3(0, 0, 2.5)
	await _wait(0.3)
	main.toggle_car()
	_check(main.player_car == sport, "gracz wsiadł do auta")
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

	# Pościg
	Game.add_wanted(3)
	for i in 6:
		await _wait(2.0)
		print("   t=%ds gwiazdki=%d radiowozy=%d gracz=%s" % [(i + 1) * 2, Game.wanted, main.police.size(), main.player.global_position])
	var chasing := 0
	var closest := INF
	for p in main.police:
		if is_instance_valid(p) and p.mode == p.Mode.POLICE:
			chasing += 1
			closest = minf(closest, p.global_position.distance_to(main.player.global_position))
	_check(chasing >= 2, "radiowozy w pościgu: %d, najbliższy %.0f m" % [chasing, closest])
	await _wait(15.0)
	print("   gwiazdki po 27 s stania w miejscu: %d (0 = złapany)" % Game.wanted)

	# Misja i monety
	_check(main.mission.marker_position() != null or main.mission.state == 2, "misja aktywna, stan=%d" % main.mission.state)
	print("   pieniądze: $%d, piesi: %d" % [Game.money, get_tree().get_nodes_in_group("cars").size()])
	print("WYNIK: ", "WSZYSTKO OK" if ok else "SĄ BŁĘDY")
	get_tree().quit(0 if ok else 1)
