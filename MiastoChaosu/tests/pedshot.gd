extends Node
## Szybki zrzut: gracz i piesi z bliska (args: <png>).
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	main.atmosphere.hour = 15.5
	main.hud.visible = false
	await get_tree().create_timer(3.0).timeout
	var pl: Node3D = main.player
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = pl.global_position + Vector3(2.2, 1.5, 3.0)
	cam.look_at(pl.global_position + Vector3(0, 1.0, 0))
	cam.current = true
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	var args := OS.get_cmdline_user_args()
	get_viewport().get_texture().get_image().save_png(args[0])
	# Najbliższy pieszy w ruchu.
	var best: Node3D = null
	for p in main.get_children():
		if not (p.get_script() == preload("res://scripts/pedestrian.gd")):
			continue
		if best == null or p.global_position.distance_to(pl.global_position) < best.global_position.distance_to(pl.global_position):
			best = p
	if best:
		for i in 3:
			cam.global_position = best.global_position + best.get("model").global_basis.z * 3.5 + Vector3(1.5, 1.4, 0)
			cam.look_at(best.global_position + Vector3(0, 0.9, 0))
			await get_tree().create_timer(0.25).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(args[0].replace(".png", "_ped%d.png" % i))
	get_tree().quit()
