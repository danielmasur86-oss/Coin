extends Node
## Ostry skręt przy dużej prędkości – auto gracza nie może się przewrócić.
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _run() -> void:
	await get_tree().create_timer(2.5).timeout
	for k in ["sedan", "hatch", "suv", "van", "sports"]:
		var base: Vector3 = main.city.lane_point(Vector2i(0, 1), Vector2i(0, 5), 0.05)
		var car = main._spawn_car(Transform3D(Basis.looking_at(Vector3(0, 0, 1), Vector3.UP, true), base + Vector3(0, 0.8, 0)), Color.RED, false, k)
		await get_tree().create_timer(0.5).timeout
		car.set_player_control()
		Input.action_press("move_forward")
		await get_tree().create_timer(3.5).timeout
		var v: float = car.forward_speed() * 3.6
		Input.action_press("move_left")
		await get_tree().create_timer(0.6).timeout
		Input.action_release("move_left")
		await get_tree().create_timer(1.0).timeout
		Input.action_release("move_forward")
		print("%s (%s): v=%.0f km/h, up.y=%.2f %s" % [k, car.model_file, v, car.global_basis.y.y, "OK" if car.global_basis.y.y > 0.8 else "PRZEWRÓCONE"])
		car.queue_free()
		await get_tree().create_timer(0.3).timeout
	get_tree().quit()
