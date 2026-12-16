extends Node
## Szybkie zrzuty miasta: budynki i drzewa z kilku ujęć (args: <png> [hour]).
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _shot(cam: Camera3D, from: Vector3, to: Vector3, path: String) -> void:
	cam.global_position = from
	cam.look_at(to)
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	var args := OS.get_cmdline_user_args()
	main.atmosphere.hour = float(args[1]) if args.size() > 1 else 14.0
	main.hud.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 65.0
	cam.current = true
	var c: Vector3 = main.city.node_pos(Vector2i(3, 3))
	await _shot(cam, c + Vector3(-4, 2.2, 30), c + Vector3(0, 6, -20), args[0].replace(".png", "_street.png"))
	await _shot(cam, c + Vector3(60, 70, 90), c + Vector3(0, 0, 0), args[0].replace(".png", "_aerial.png"))
	var pk: Vector3 = main.city.block_center(Vector2i(2, 2))
	await _shot(cam, pk + Vector3(-26, 5, 26), pk, args[0].replace(".png", "_park.png"))
	await _shot(cam, c + Vector3(-3, 1.8, 22), c + Vector3(12, 5, 12), args[0].replace(".png", "_facade.png"))
	await _shot(cam, c + Vector3(-5, 2.0, 40), c + Vector3(-14, 6, 30), args[0].replace(".png", "_facade2.png"))
	get_tree().quit()
