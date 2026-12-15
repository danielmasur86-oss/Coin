extends Node
## Szybki zrzut nocnej sceny (do strojenia oświetlenia).
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	main.atmosphere.hour = 22.5
	var rainy := OS.get_cmdline_user_args().size() > 1
	main.atmosphere.raining = rainy
	Game.rain = 1.0 if rainy else 0.0
	Game.wetness = 1.0 if rainy else 0.0
	main.hud.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	var c2: Vector3 = main.city.node_pos(Vector2i(3, 3))
	cam.global_position = c2 + Vector3(-24, 2.0, 4.0)
	cam.look_at(c2 + Vector3(10, 0.5, 3.0))
	cam.current = true
	await get_tree().create_timer(1.2).timeout
	for l in main.atmosphere._lamps:
		print("lamp ", l.visible, " ", l.global_position, " e=", l.light_energy, " d=", l.global_position.distance_to(cam.global_position))
	print("lamp_mat energy ", main.city.lamp_mat.emission_energy_multiplier, " night ", Game.night)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
