extends Node
## Zrzuty i pomiar klatek dla każdej jakości grafiki (args: <prefiks>).
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _run() -> void:
	var prefix: String = OS.get_cmdline_user_args()[0]
	await get_tree().create_timer(2.0).timeout
	main.hud.visible = false
	var ok := true
	for ql in [2, 1, 0]:
		Game.set_quality(ql)
		await get_tree().create_timer(1.5).timeout
		var peds := get_tree().get_nodes_in_group("peds").size()
		var t0 := Time.get_ticks_msec()
		var f0 := Engine.get_frames_drawn()
		await get_tree().create_timer(3.0).timeout
		var ms := float(Time.get_ticks_msec() - t0) / maxf(1.0, Engine.get_frames_drawn() - f0)
		print("jakość %s: przechodnie %d (cel %d), auta %d, %.1f ms/klatkę" % [Game.QUALITY_NAMES[ql], peds, Game.ped_count(), main.traffic.size(), ms])
		if peds > Game.ped_count():
			ok = false
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%d.png" % [prefix, ql])
	print("WYNIK JAKOŚCI: ", "WSZYSTKO OK" if ok else "BŁĄD")
	Game.set_quality(Game.default_quality())
	get_tree().quit()
