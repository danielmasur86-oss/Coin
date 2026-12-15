extends Node
## Robi zrzuty ekranu z gry (potrzebny ekran, np. xvfb-run).
## godot --path . res://tests/screenshots.tscn -- <katalog>

var main
var out_dir := "user://"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, true).timeout


func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file_name))
	print("zapisano ", file_name)


func _run() -> void:
	await _wait(2.5)
	main.cam_rig.yaw = PI * 0.85
	main.cam_rig.pitch = -0.2
	await _wait(0.5)
	await _shot("1_pieszo.png")
	var sport = null
	for c in get_tree().get_nodes_in_group("cars"):
		if c.mode == c.Mode.PARKED and c.kind == "sports":
			sport = c
			break
	main.player.global_position = sport.global_position + Vector3(0, 0, 2.5)
	await _wait(0.2)
	main.toggle_car()
	Input.action_press("move_forward")
	await _wait(3.5)
	Input.action_press("move_left")
	await _wait(0.6)
	Input.action_release("move_left")
	await _wait(1.0)
	await _shot("2_jazda.png")
	Input.action_release("move_forward")
	Game.add_wanted(3)
	await _wait(9.0)
	main.cam_rig._idle = 0.0
	main.cam_rig.yaw += PI
	main.cam_rig.pitch = -0.45
	await _wait(0.1)
	await _shot("3_poscig.png")
	# Zbliżenia z wolnej kamery: skrzyżowanie z sygnalizacją i galeria aut.
	var cam := Camera3D.new()
	add_child(cam)
	var c: Vector3 = main.city.node_pos(Vector2i(2, 4))
	cam.global_position = c + Vector3(16, 6, 16)
	cam.look_at(c + Vector3(0, 2, 0))
	cam.current = true
	main.hud.visible = false
	await _wait(0.3)
	await _shot("4_skrzyzowanie.png")
	var kinds := ["sedan", "hatch", "suv", "van", "sports", "taxi"]
	var base: Vector3 = main.city.node_pos(Vector2i(1, 1)) + Vector3(12, 0, 4.0)
	var spawned := []
	for i in kinds.size():
		var car = main._spawn_car(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP, true), base + Vector3(i * 6.0, 0.8, 0)), main.CAR_COLORS[(i * 3) % main.CAR_COLORS.size()], false, kinds[i])
		car.park()
		spawned.append(car)
	var pol = main._spawn_car(Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP, true), base + Vector3(14, 0.8, -6.0)), Color.WHITE, true, "sedan")
	pol.park()
	await _wait(1.5)
	cam.global_position = base + Vector3(14, 4.0, 12.0)
	cam.look_at(base + Vector3(14, 0.6, -1.5))
	cam.fov = 60
	await _wait(0.2)
	await _shot("5_auta.png")
	cam.global_position = base + Vector3(2, 1.6, 6.0)
	cam.look_at(base + Vector3(0, 0.6, 0))
	await _wait(0.2)
	await _shot("6_auto_blisko.png")
	# Piesi z bliska.
	var ped = null
	for n in main.get_children():
		if n.get_script() == main.PedScript:
			ped = n
			break
	if ped:
		var pp: Vector3 = ped.global_position
		cam.global_position = pp + Vector3(2.5, 1.6, 2.5)
		cam.look_at(pp + Vector3(0, 1.0, 0))
		await _wait(0.05)
		await _shot("7_pieszy.png")
	# Rozbite auto (uderzenie w mur).
	var wreck = spawned[0]
	var wall_p: Vector3 = Vector3(main.city.half + main.city.ROAD / 2.0 - 6.0, 0.8, main.city.lane_point(Vector2i(6, 2), Vector2i(6, 3), 0.5).z)
	wreck.teleport(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP, true), wall_p - Vector3(6, 0, 0)))
	await _wait(0.7)
	wreck.linear_velocity = Vector3(13, 0, 0)
	await _wait(2.0)
	var wp: Vector3 = wreck.global_position
	cam.global_position = wp + Vector3(-3.5, 1.8, 3.5)
	cam.look_at(wp + Vector3(1.0, 0.6, 0))
	await _wait(0.1)
	await _shot("8_wrak.png")
	# Noc i deszcz.
	main.atmosphere.hour = 21.8
	main.atmosphere.raining = true
	Game.rain = 1.0
	Game.wetness = 1.0
	var c2: Vector3 = main.city.node_pos(Vector2i(3, 3))
	cam.global_position = c2 + Vector3(-22, 2.2, 5.5)
	cam.look_at(c2 + Vector3(10, 1.0, 3.0))
	await _wait(1.5)
	await _shot("9_noc_deszcz.png")
	main.atmosphere.raining = false
	Game.rain = 0.0
	Game.wetness = 0.0
	await _wait(1.0)
	await _shot("10_noc.png")
	main.atmosphere.hour = 12.5
	await _wait(1.0)
	cam.global_position = c2 + Vector3(-30, 9.0, -20)
	cam.look_at(c2 + Vector3(10, 2.0, 10.0))
	await _wait(0.5)
	await _shot("11_poludnie.png")
	get_tree().quit()
