extends Node
## Zrzuty trybu zombie: gracz z karabinem, zombie z bliska, strzelanie i krew, noc z ogniem.
## args: <prefix>
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _shot(cam: Camera3D, pos: Vector3, look: Vector3, name: String) -> void:
	cam.global_position = pos
	cam.look_at(look)
	await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "_" + name + ".png")


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	main.atmosphere.hour = 16.0
	var zm = main.zmode
	var pl = main.player
	for z in zm.zombies:
		z.queue_free()
	zm.zombies.clear()
	var base: Vector3 = pl.global_position
	var fwd := Vector3(1, 0, 0)
	var space: PhysicsDirectSpaceState3D = pl.get_world_3d().direct_space_state
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var q := PhysicsRayQueryParameters3D.create(base + Vector3(0, 1.3, 0), base + Vector3(0, 1.3, 0) + d * 14.0, 1)
		if space.intersect_ray(q).is_empty():
			fwd = d
			break
	pl.model.rotation.y = atan2(fwd.x, fwd.z)
	var zs := []
	for i in 5:
		var z = zm.spawn_zombie(base + fwd * (5.0 + i * 1.6) + Vector3(0, 0.3, (i - 2) * 1.3))
		z.set_physics_process(false)
		z.model.rotation.y = atan2(-fwd.x, -fwd.z)
		zs.append(z)
	zm.owned["rifle"] = true
	zm.reserve["rifle"] = 120
	zm._equip("rifle")
	await get_tree().create_timer(2.5).timeout
	zm._aim_dir = fwd
	zm._aim_t = 30.0
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 55.0
	main.hud.visible = false
	await get_tree().create_timer(0.5).timeout
	await _shot(cam, base - fwd * 2.6 + fwd.cross(Vector3.UP) * 1.3 + Vector3(0, 1.9, 0), base + fwd * 6.0 + Vector3(0, 1.0, 0), "aim")
	var zf: Vector3 = zs[0].global_position
	await _shot(cam, zf + fwd * -1.0 + fwd.cross(Vector3.UP) * 0.25 + Vector3(0, 1.65, 0), zf + Vector3(0, 1.55, 0), "face")
	await _shot(cam, base + fwd * 1.0 + fwd.cross(Vector3.UP) * 2.2 + Vector3(0, 1.4, 0), base + fwd * 2.0 + Vector3(0, 1.3, 0), "player")
	cam.global_position = base - fwd * 3.0 + Vector3(0, 1.8, 0)
	cam.look_at(base + fwd * 6.0 + Vector3(0, 1.2, 0))
	for i in 6:
		zm._aim_dir = (zs[i % 3].global_position + Vector3(0, 1.3, 0) - (base + Vector3(0, 1.35, 0))).normalized()
		zm._cool = 0.0
		zm.attack()
		await get_tree().create_timer(0.09).timeout
	await _shot(cam, base - fwd * 2.2 + fwd.cross(Vector3.UP) * 2.4 + Vector3(0, 1.7, 0), base + fwd * 6.0 + Vector3(0, 0.9, 0), "fire")
	await get_tree().create_timer(2.5).timeout
	await _shot(cam, base - fwd * 1.0 + fwd.cross(Vector3.UP) * 3.0 + Vector3(0, 2.6, 0), base + fwd * 6.0, "dead")
	main.atmosphere.hour = 22.5
	await get_tree().create_timer(1.0).timeout
	var b = zm._barrels[0]
	var wp: Vector3 = b.global_position
	for i in 3:
		var z = zm.spawn_zombie(wp + Vector3(i - 1, 0.3, 2.0))
		z.set_physics_process(false)
	await get_tree().create_timer(1.5).timeout
	await _shot(cam, wp + Vector3(-6, 2.4, 7), wp + Vector3(0, 1.0, 0), "night")
	zm._blow_barrel(b)
	await get_tree().create_timer(0.35).timeout
	await _shot(cam, wp + Vector3(-7, 3.0, 9), wp + Vector3(0, 1.5, 0), "boom")
	get_tree().quit()
