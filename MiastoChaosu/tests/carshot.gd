extends Node
## Szybki zrzut: wszystkie modele aut w rzędzie (args: <png> [hour]).
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	var args := OS.get_cmdline_user_args()
	main.atmosphere.hour = float(args[1]) if args.size() > 1 else 14.0
	main.hud.visible = false
	var base: Vector3 = main.city.lane_point(Vector2i(3, 1), Vector2i(3, 2), 0.2)
	var specs := [["sedan", false, Color(0.7, 0.08, 0.08)], ["hatch", false, Color(0.1, 0.25, 0.55)], ["suv", false, Color(0.2, 0.22, 0.24)], ["van", false, Color(0.9, 0.9, 0.9)], ["sports", false, Color(0.95, 0.75, 0.1)], ["sedan", true, Color.WHITE], ["taxi", false, Color.WHITE]]
	if args.size() > 2 and args[2] == "new":
		specs = [["kombi", false, Color(0.12, 0.2, 0.42)], ["compact", false, Color(0.5, 0.06, 0.07)], ["pickup", false, Color(0.42, 0.44, 0.47)], ["coupe", false, Color(0.05, 0.05, 0.06)]]
	var cars := []
	for i in specs.size():
		var s: Array = specs[i]
		var p := Vector3(base.x, 0.8, base.z + i * 6.0)
		var car = main._spawn_car(Transform3D(Basis.looking_at(Vector3(1, 0, 0.5).normalized(), Vector3.UP, true), p), s[2], s[1], s[0])
		car.park()
		cars.append(car)
	await get_tree().create_timer(1.5).timeout
	var cam := Camera3D.new()
	add_child(cam)
	var mid: Vector3 = (cars[0].global_position + cars[cars.size() - 1].global_position) / 2.0
	cam.global_position = mid + Vector3(11.0, 3.5, 2.0)
	cam.look_at(mid + Vector3(0, 0.6, 0))
	cam.fov = 60.0
	cam.current = true
	for c in cars:
		print(c.model_file, " pos=", c.global_position.snapped(Vector3.ONE * 0.01))
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args[0])
	# Zbliżenie na pierwsze auto.
	var wp: Vector3 = cars[0].global_position
	cam.global_position = wp + Vector3(4.5, 1.8, 5.5)
	cam.look_at(wp + Vector3(0, 0.6, 0))
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args[0].replace(".png", "_close.png"))
	# Każde auto z bliska, z przodu pod kątem 3/4 (na wysokości oczu).
	for i in cars.size():
		var c: Node3D = cars[i]
		var f: Vector3 = c.global_transform.basis.z
		var r: Vector3 = c.global_transform.basis.x
		cam.global_position = c.global_position + f * 4.6 + r * 3.4 + Vector3(0, 1.1, 0)
		cam.look_at(c.global_position + Vector3(0, 0.55, 0))
		await get_tree().create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0].replace(".png", "_%d.png" % i))
	get_tree().quit()
