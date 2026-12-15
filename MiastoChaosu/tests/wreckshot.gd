extends Node
## Szybki zrzut: rozbite auto z dymem i ślady opon.
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	main.atmosphere.hour = 15.0
	main.hud.visible = false
	var car = main._spawn_car(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP, true), Vector3(main.city.half + 1.0 - 12.0, 0.8, main.city.lane_point(Vector2i(6, 2), Vector2i(6, 3), 0.5).z)), Color(0.12, 0.2, 0.42), false, "hatch")
	car.park()
	await get_tree().create_timer(0.7).timeout
	car.linear_velocity = Vector3(11, 0, 0)
	await get_tree().create_timer(0.8).timeout
	car.linear_velocity = Vector3(7, 0, 0)
	await get_tree().create_timer(2.5).timeout
	print("damage ", car.damage)
	# Ślady opon (rysowane ręcznie: zakręt).
	var o: Vector3 = car.global_position + Vector3(-14, 0.03, -2)
	for i in 30:
		var a := o + Vector3(i * 0.5, 0, sin(i * 0.12) * 2.0)
		var b := o + Vector3((i + 1) * 0.5, 0, sin((i + 1) * 0.12) * 2.0)
		main.skids.add_segment(a, b, 0.55)
		main.skids.add_segment(a + Vector3(0, 0, 1.6), b + Vector3(0, 0, 1.6), 0.55)
	var cam := Camera3D.new()
	add_child(cam)
	var wp: Vector3 = car.global_position
	cam.global_position = wp + Vector3(-6.5, 2.4, 4.5)
	cam.look_at(wp + Vector3(-2.0, 0.5, 0))
	cam.current = true
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
