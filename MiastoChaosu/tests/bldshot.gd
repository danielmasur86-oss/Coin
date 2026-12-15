extends Node3D
## Zrzut: surowe modele budynków i drzew w rzędzie (args: <png>).

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.6, 0.7, 0.85)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	add_child(sun)
	var names := ["building-a", "building-e", "building-h", "building-i", "building-j", "building-k", "building-l", "building-n", "building-skyscraper-a", "building-skyscraper-b", "building-skyscraper-c", "building-skyscraper-d", "building-skyscraper-e"]
	var x := 0.0
	for n in names:
		var s: Node3D = load("res://assets/buildings/" + n + ".glb").instantiate()
		s.position = Vector3(x, 0, 0)
		add_child(s)
		x += 2.6
	var trees := ["tree_default", "tree_oak", "tree_detailed", "tree_fat", "tree_cone", "tree_pineRoundA", "tree_pineRoundC", "tree_pineTallC_detailed", "plant_bushLarge", "plant_bush"]
	x = 0.0
	for n in trees:
		var s: Node3D = load("res://assets/trees/" + n + ".glb").instantiate()
		s.position = Vector3(x, 0, 4.0)
		s.scale = Vector3.ONE * 1.5
		add_child(s)
		x += 1.6
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(15.6, 5.0, 17.0)
	cam.look_at(Vector3(15.6, 1.2, 0))
	cam.fov = 70
	cam.current = true
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
