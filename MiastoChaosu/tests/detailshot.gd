extends Node
## Zrzuty detali ulic i fasad z bliska (args: <prefix> [godzina]).
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _shot(cam: Camera3D, pos: Vector3, look: Vector3, name: String) -> void:
	cam.global_position = pos
	cam.look_at(look)
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "_" + name + ".png")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	await get_tree().create_timer(1.0).timeout
	main.atmosphere.hour = float(args[1]) if args.size() > 1 else 11.0
	main.hud.visible = false
	await get_tree().create_timer(2.0).timeout
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var city = main.city
	# Narożnik kwartału (1,1): słupki, znak, przejście.
	var ring: Array = city.block_ring(Vector2i(1, 1), 0.55)
	var a: Vector3 = ring[0]
	await _shot(cam, a + Vector3(-6, 1.7, -3), a + Vector3(4, 1.0, 4), "corner")
	# Fasada kamienicy z bliska (z ulicy, pod kątem).
	await _shot(cam, a + Vector3(8, 1.7, -5), a + Vector3(14, 6, 3), "facade")
	# Przystanek – pierwszy znaleziony.
	for ch in city.get_children():
		if ch is Label3D and ch.text == "PRZYSTANEK":
			var t: Transform3D = ch.global_transform
			await _shot(cam, t.origin + t.basis.z * 5.0 + t.basis.x * -3.0 + Vector3(0, -0.8, 0), t.origin + t.basis.x * -2.3 + Vector3(0, -1.4, 0), "stop")
			break
	# Widok wzdłuż chodnika.
	var r2: Array = city.block_ring(Vector2i(2, 3), 1.2)
	await _shot(cam, r2[0] + Vector3(0.5, 1.6, 0.5), r2[1] + Vector3(0, 0.6, 0), "sidewalk")
	get_tree().quit()
