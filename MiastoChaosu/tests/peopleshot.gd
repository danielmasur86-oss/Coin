extends Node
## Zrzuty realistycznych postaci: wszystkie warianty w rzędzie, twarze z bliska, bieg
## (args: <prefix> [godzina]).
const Humanoid := preload("res://scripts/humanoid.gd")
const People := preload("res://scripts/people.gd")
var main


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run()


func _shot(cam: Camera3D, pos: Vector3, look: Vector3, name: String) -> void:
	cam.global_position = pos
	cam.look_at(look)
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "_" + name + ".png")


func _head(body: Node) -> Vector3:
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	var bi := sk.find_bone("Head")
	return (sk.global_transform * sk.get_bone_global_pose(bi)).origin + Vector3(0, 0.08, 0)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	await get_tree().create_timer(1.0).timeout
	main.atmosphere.hour = float(args[1]) if args.size() > 1 else 15.0
	main.hud.visible = false
	var pl: Node3D = main.player
	pl.visible = false
	var base: Vector3 = pl.global_position + Vector3(0, 0, -6)
	var names := People.MALE.duplicate() + People.FEMALE.duplicate()
	var uniq: Array = []
	for n in names:
		if not n in uniq:
			uniq.append(n)
	var tops := [Color(0.7, 0.15, 0.12), Color(0.15, 0.3, 0.55), Color(0.9, 0.9, 0.88), Color(0.25, 0.4, 0.25), Color(0.5, 0.2, 0.45), Color(0.85, 0.7, 0.2), Color(0.2, 0.2, 0.22)]
	var skins := [Color(0.88, 0.68, 0.56), Color(0.45, 0.3, 0.21), Color(0.9, 0.7, 0.58), Color(0.8, 0.6, 0.48), Color(0.92, 0.74, 0.62), Color(0.85, 0.66, 0.5), Color(0.5, 0.34, 0.24)]
	var people: Array = []
	for i in uniq.size():
		var n := Node3D.new()
		main.add_child(n)
		n.global_position = base + Vector3(i * 0.9 - uniq.size() * 0.45, 0, 0)
		var look := People.random_look(tops[i], Color(0.15, 0.17, 0.25), skins[i], Color(0.12, 0.08, 0.05), 1 if People.is_female(uniq[i]) else 0)
		look["variant"] = uniq[i]
		var hb := Node3D.new()
		n.add_child(hb)
		# Bezpośrednio przez build z nazwą-presetem nie da się wybrać wariantu – składamy ręcznie.
		var j := Humanoid.build(hb, tops[i], Color(0.15, 0.17, 0.25), skins[i], Color(0.12, 0.08, 0.05), 1.78)
		People.apply(j["body"], look)
		people.append(j)
	await get_tree().create_timer(1.0).timeout
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 50.0
	await _shot(cam, base + Vector3(0, 1.1, 5.2), base + Vector3(0, 0.9, 0), "lineup")
	for k in [0, 4, 1]:
		var h := _head(people[k]["body"])
		await _shot(cam, h + Vector3(0.12, 0.02, 0.62), h + Vector3(0, -0.03, 0), "face%d" % k)
	for j in people:
		Humanoid.animate(j, 0.0, 0.5)
	await get_tree().create_timer(0.45).timeout
	await _shot(cam, base + Vector3(-2.5, 1.2, 4.6), base + Vector3(0, 0.9, 0), "walk")
	get_tree().quit()
