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
		if c.mode == c.Mode.PARKED:
			sport = c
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
	get_tree().quit()
