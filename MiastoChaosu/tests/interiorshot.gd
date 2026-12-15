extends Node
## Zrzuty wnętrz + test wejścia/wyjścia (args: <png-prefiks> [hour]).
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _snap(path: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	var args := OS.get_cmdline_user_args()
	var pre: String = args[0]
	main.atmosphere.hour = float(args[1]) if args.size() > 1 else 14.0
	main.hud.visible = false
	var ok := true
	print("drzwi w mieście: ", main.city.doors.size())
	var kinds := [0, 0, 0]
	for d in main.city.doors:
		kinds[d.kind] += 1
	print("sklepy/mieszkania/biura: ", kinds)
	# Zewnątrz: drzwi ze szyldem.
	var d0: Dictionary = main.city.doors[0]
	for d in main.city.doors:
		if d.kind == 0:
			d0 = d
			break
	main.player.global_position = d0.pos + d0.face * 3.0 + Vector3(0, 0.3, 0)
	main.cam_rig.yaw = atan2(d0.face.x, d0.face.z)
	main.cam_rig.pitch = -0.1
	await get_tree().create_timer(0.8).timeout
	main.player.global_position = d0.pos + Vector3(0, 0.3, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var near = main._nearest_door(2.0)
	print("[", "OK" if near != null else "BŁĄD", "]   drzwi w zasięgu: ", near != null)
	ok = ok and near != null
	main.player.global_position = d0.pos + d0.face * 4.5 + Vector3(0, 0.3, 0)
	await _snap(pre + "_door.png")
	for k in 3:
		var dd := d0.duplicate()
		dd.kind = k
		main.player.global_position = d0.pos + Vector3(0, 0.3, 0)
		main.interiors.enter(dd)
		await get_tree().create_timer(1.2).timeout
		var inside: bool = main.indoors and main.interiors.current == k
		print("[", "OK" if inside else "BŁĄD", "]   wejście do: ", main.interiors.NAMES[k], " y=", snappedf(main.player.global_position.y, 0.01))
		ok = ok and inside
		await _snap(pre + "_%d_entry.png" % k)
		# Ujęcie z rogu pokoju.
		var cam := Camera3D.new()
		add_child(cam)
		var r: Node3D = main.interiors.rooms[k].root
		cam.global_position = r.global_position + Vector3(-5.5, 2.6, 0.8)
		cam.look_at(r.global_position + Vector3(1.5, 0.6, 7.0))
		cam.fov = 75
		cam.current = true
		await _snap(pre + "_%d_wide.png" % k)
		cam.global_position = r.global_position + Vector3(5.5, 2.5, 9.5)
		cam.look_at(r.global_position + Vector3(-2.0, 0.6, 3.0))
		await _snap(pre + "_%d_wide2.png" % k)
		cam.queue_free()
		main.cam_rig.cam.current = true
		# Akcje we wnętrzu.
		if k == 0:
			var m0: int = Game.money
			main.interiors._rob()
			ok = ok and Game.money > m0 and Game.wanted >= 2
			print("[", "OK" if Game.money > m0 else "BŁĄD", "]   napad: $", Game.money - m0, " gwiazdki=", Game.wanted)
			var tgt = main.get_player_target()
			print("[", "OK" if tgt == main.door_proxy else "BŁĄD", "]   policja widzi drzwi, nie gracza")
		if k == 1:
			main.interiors._sleep()
			await get_tree().create_timer(2.5).timeout
			print("[", "OK" if Game.wanted == 0 else "BŁĄD", "]   sen: gwiazdki=", Game.wanted, " godzina=", snappedf(main.atmosphere.hour, 0.1))
			ok = ok and Game.wanted == 0
		# Wyjście przez drzwi.
		main.player.global_position = main.interiors.rooms[k].entry
		await get_tree().physics_frame
		var hint: String = main.interiors.hint_text()
		main.toggle_car()
		await get_tree().create_timer(1.2).timeout
		var out: bool = not main.indoors and main.player.global_position.distance_to(d0.pos) < 2.0
		print("[", "OK" if out else "BŁĄD", "]   wyjście (", hint, ") pozycja=", main.player.global_position.snapped(Vector3.ONE * 0.1))
		ok = ok and out
	print("WYNIK WNĘTRZ: ", "WSZYSTKO OK" if ok else "SĄ BŁĘDY")
	get_tree().quit()
