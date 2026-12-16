extends Node
## Zrzuty wnętrz + test wejścia/wyjścia i wind (args: <png-prefiks> [hour]).
var main
var ok := true


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _snap(path: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


func _check(cond: bool, what: String) -> void:
	print("[", "OK" if cond else "BŁĄD", "]   ", what)
	ok = ok and cond


func _wide(pre: String, k: int) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	var r: Node3D = main.interiors.rooms[k].root
	var sz: Vector3 = main.interiors.rooms[k].size
	cam.fov = 75
	cam.global_position = r.global_position + Vector3(-sz.x / 2.0 + 1.0, sz.y - 0.6, 0.8)
	cam.look_at(r.global_position + Vector3(sz.x * 0.12, 0.6, sz.z * 0.62))
	cam.current = true
	await _snap(pre + "_%d_wide.png" % k)
	cam.global_position = r.global_position + Vector3(sz.x / 2.0 - 1.0, sz.y - 0.6, sz.z - 1.2)
	cam.look_at(r.global_position + Vector3(-sz.x * 0.15, 0.6, sz.z * 0.3))
	await _snap(pre + "_%d_wide2.png" % k)
	cam.queue_free()
	main.cam_rig.cam.current = true


## Staje przy windzie nr `i` w bieżącym pokoju i naciska F.
func _ride(i: int, expect: int) -> void:
	var it = main.interiors
	var a: Node3D = it.rooms[it.current].elevs[i].a
	var v: Vector3 = -a.global_basis.z
	main.player.global_position = a.global_position + v * 1.0 + Vector3(0, 0.1, 0)
	await get_tree().physics_frame
	var hint: String = it.hint_text()
	main.toggle_car()
	await get_tree().create_timer(3.4).timeout
	_check(it.current == expect and not it.busy, "winda (%s) -> %s, y=%.1f" % [hint, it.NAMES[expect], main.player.global_position.y])


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	var args := OS.get_cmdline_user_args()
	var pre: String = args[0]
	main.atmosphere.hour = float(args[1]) if args.size() > 1 else 14.0
	main.hud.visible = false
	var it = main.interiors
	print("drzwi w mieście: ", main.city.doors.size())
	var kinds := []
	kinds.resize(it.DOOR_KINDS)
	kinds.fill(0)
	for d in main.city.doors:
		kinds[d.kind] += 1
	print("sklep/mieszk./biuro/bar/siłownia/hotel: ", kinds)
	_check(not kinds.has(0), "każdy rodzaj wnętrza jest w mieście")
	# Zewnątrz: drzwi ze szyldem.
	var d0: Dictionary = main.city.doors[0]
	for d in main.city.doors:
		if d.kind == 3:
			d0 = d
			break
	main.player.global_position = d0.pos + d0.face * 3.0 + Vector3(0, 0.3, 0)
	main.cam_rig.yaw = atan2(d0.face.x, d0.face.z)
	main.cam_rig.pitch = -0.1
	await get_tree().create_timer(0.8).timeout
	main.player.global_position = d0.pos + Vector3(0, 0.3, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(main._nearest_door(2.0) != null, "drzwi w zasięgu")
	main.player.global_position = d0.pos + d0.face * 4.5 + Vector3(0, 0.3, 0)
	await _snap(pre + "_door.png")
	for k in it.DOOR_KINDS:
		var dd := d0.duplicate()
		dd.kind = k
		main.player.global_position = d0.pos + Vector3(0, 0.3, 0)
		it.enter(dd)
		await get_tree().create_timer(1.2).timeout
		_check(main.indoors and it.current == k, "wejście do: %s y=%.2f" % [it.NAMES[k], main.player.global_position.y])
		await _snap(pre + "_%d_entry.png" % k)
		await _wide(pre, k)
		if k == 0:
			var m0: int = Game.money
			it._rob()
			_check(Game.money > m0 and Game.wanted >= 2, "napad: $%d gwiazdki=%d" % [Game.money - m0, Game.wanted])
			_check(main.get_player_target() == main.door_proxy, "policja widzi drzwi, nie gracza")
		if k == 1:
			it._sleep()
			await get_tree().create_timer(2.5).timeout
			_check(Game.wanted == 0, "sen: gwiazdki=%d godzina=%.1f" % [Game.wanted, main.atmosphere.hour])
		if k == 3:
			Game.add_money(50)
			var m1: int = Game.money
			it._beer()
			_check(Game.money == m1 - 5, "piwo w barze za $5")
		if k == 4:
			Game.add_money(50)
			var f0: float = main.player.fitness
			it._train()
			await get_tree().create_timer(2.0).timeout
			_check(main.player.fitness > f0, "trening: kondycja %.2f" % main.player.fitness)
		main.player.global_position = it.rooms[k].entry
		await get_tree().physics_frame
		var hint: String = it.hint_text()
		main.toggle_car()
		await get_tree().create_timer(1.2).timeout
		_check(not main.indoors and main.player.global_position.distance_to(d0.pos) < 2.0, "wyjście (%s)" % hint)
	# Windy: prawdziwy biurowiec i hotel.
	for kind in [2, 5]:
		var bd: Dictionary = {}
		for d in main.city.doors:
			if d.kind == kind:
				bd = d
				break
		main.player.global_position = bd.pos + Vector3(0, 0.3, 0)
		it.enter(bd)
		await get_tree().create_timer(1.2).timeout
		var up: int = it.UPPER[kind]
		await _ride(0, up)
		await _snap(pre + "_%d_up_entry.png" % kind)
		await _wide(pre, up)
		if kind == 2:
			var m2: int = Game.money
			it._safe()
			_check(Game.money > m2 and Game.wanted >= 3, "sejf: $%d" % (Game.money - m2))
		await _ride(1, it.Kind.ROOF)
		var ry: float = bd.roof.y
		_check(absf(main.player.global_position.y - ry) < 1.0 and it.outside, "dach: y=%.1f (dach %.1f), na zewnątrz=%s" % [main.player.global_position.y, ry, it.outside])
		_check(main.atmosphere.sun.visible == (main.atmosphere.sun_elevation() > -3.0) or Game.night > 0.5, "na dachu świeci słońce/niebo")
		await _snap(pre + "_%d_roof_entry.png" % kind)
		# Widok z dachu na miasto.
		var cam := Camera3D.new()
		add_child(cam)
		var rr: Node3D = it.rooms[it.Kind.ROOF].root
		cam.fov = 70
		cam.global_position = rr.global_transform * Vector3(0, 2.2, -bd.roof_size.y / 2.0 + 3.6)
		cam.look_at(rr.global_transform * Vector3(0, -4.0, bd.roof_size.y / 2.0 + 10.0))
		cam.current = true
		await _snap(pre + "_%d_roof_view.png" % kind)
		cam.global_position = rr.global_transform * Vector3(bd.roof_size.x / 2.0 - 1.0, 3.0, bd.roof_size.y / 2.0 - 1.0)
		cam.look_at(rr.global_transform * Vector3(0, 1.0, -bd.roof_size.y / 2.0 + 1.9))
		await _snap(pre + "_%d_roof_kiosk.png" % kind)
		cam.queue_free()
		main.cam_rig.cam.current = true
		await _ride(0, kind)
		main.player.global_position = it.rooms[kind].entry
		await get_tree().physics_frame
		main.toggle_car()
		await get_tree().create_timer(1.2).timeout
		_check(not main.indoors and not it.rooms.has(it.Kind.ROOF), "wyjście z %s na ulicę" % it.NAMES[kind])
	print("WYNIK WNĘTRZ: ", "WSZYSTKO OK" if ok else "SĄ BŁĘDY")
	get_tree().quit()
