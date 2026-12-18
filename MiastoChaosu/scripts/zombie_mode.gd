extends Node
## Tryb „Miasto Zombie”: fabuła w rozdziałach, zdrowie gracza, bronie i amunicja,
## skrzynki z bronią / amunicją / apteczką, ocaleni do odprowadzenia do strefy
## bezpiecznej, zombie (więcej nocą), płonące wraki i wybuchające beczki.

const ZombieScript := preload("res://scripts/zombie.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Fx := preload("res://scripts/fx.gd")
const ArmPose := preload("res://scripts/arm_pose.gd")

const ZOMBIES_DAY := 16
const ZOMBIES_NIGHT := 26
const CRATES := 16
const SAFE_RADIUS := 7.0

const CHAPTERS := [
	{"title": "Rozdział 1: Przebudzenie", "goal": "Znajdź skrzynkę z bronią (zielona na mapie)"},
	{"title": "Rozdział 2: Ocaleni", "goal": "Uratuj 3 osoby: podejdź [F] i zaprowadź do strefy bezpiecznej", "rescue": 3},
	{"title": "Rozdział 3: Oczyścić ulice", "goal": "Zabij 40 zombie", "kills": 40},
	{"title": "Rozdział 4: Długa noc", "goal": "Uratuj jeszcze 7 osób – nocą zombie są szybsze", "rescue": 10},
	{"title": "Rozdział 5: Ogień", "goal": "Wysadź 3 czerwone beczki przy hordach zombie", "barrels": 3},
	{"title": "Epilog", "goal": "Miasto wciąż żyje dzięki tobie. Ratuj dalej ocalałych"},
]

var main
var health := 100.0
var owned := {"knife": true}
var mag := {}
var reserve := {}
var current := "knife"
var kills := 0
var rescued := 0
var barrels_blown := 0
var chapter := 0
var zombies: Array = []
var followers: Array = []
var safe_pos := Vector3.ZERO

var _cool := 0.0
var _reload_t := 0.0
var _swing_t := 0.0
var _aim_t := 0.0
var _aim_dir := Vector3.FORWARD
var _spawn_t := 0.0
var _gun: Node3D
var _crates: Array = []
var _barrels: Array = []
var _touch_fire := false
var _hud: CanvasLayer
var _hp_fill: ColorRect
var _ammo_lbl: Label
var _stats_lbl: Label
var _hurt: ColorRect
var _dead := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for w in Weapons.LIST:
		mag[w] = 0
		reserve[w] = 0
	_build_safe_zone()
	_build_hud()
	for i in CRATES:
		_spawn_crate(["weapon", "weapon", "ammo", "ammo", "medkit"][i % 5])
	_spawn_wrecks_and_barrels()
	_equip("knife")
	_set_chapter(0)
	call_deferred("_intro")


func _intro() -> void:
	main.hud.toast("Epidemia. Miasto pełne zombie. Masz tylko nóż. Ratuj ludzi i siebie!", Color(1, 0.5, 0.4))
	main.hud.big_message("BITE CITY", Color(0.85, 0.1, 0.08))


func is_night() -> bool:
	return Game.night > 0.5


func player_alive() -> bool:
	return not _dead and not main.indoors


# ---------- Pętla ----------

func _process(delta: float) -> void:
	if Game.wanted > 0:
		Game.set_wanted(0)
	_cool = maxf(0.0, _cool - delta)
	_swing_t = maxf(0.0, _swing_t - delta)
	_aim_t = maxf(0.0, _aim_t - delta)
	if _reload_t > 0.0:
		_reload_t -= delta
		if _reload_t <= 0.0:
			_finish_reload()
	var on_foot: bool = main.player_car == null and not main.indoors and not _dead
	if on_foot:
		var auto: bool = Weapons.DATA[current].get("auto", false)
		var firing := Input.is_action_pressed("attack") or _touch_fire
		if firing and (auto or Input.is_action_just_pressed("attack") or _touch_fire) and _cool <= 0.0:
			attack()
			if not auto:
				_touch_fire = false
	_update_pose(delta, on_foot)
	_spawn_t -= delta
	if _spawn_t <= 0.0:
		_spawn_t = 1.0
		_manage_zombies()
		for f in followers.duplicate():
			if is_instance_valid(f):
				check_rescue(f)
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("next_weapon"):
		cycle_weapon()
	elif event.is_action_pressed("reload"):
		reload()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cycle_weapon(1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)


func aiming() -> bool:
	return _aim_t > 0.0 or _swing_t > 0.0


func touch_fire(pressed: bool) -> void:
	_touch_fire = pressed


# ---------- Bronie ----------

func _equip(w: String) -> void:
	current = w
	_reload_t = 0.0
	if _gun:
		_gun.queue_free()
	_gun = Weapons.build(w)
	main.add_child(_gun)
	if w != "knife" and mag[w] == 0:
		reload()


func cycle_weapon(step: int = 1) -> void:
	var i := Weapons.LIST.find(current)
	for k in Weapons.LIST.size():
		i = posmod(i + step, Weapons.LIST.size())
		if owned.has(Weapons.LIST[i]):
			if Weapons.LIST[i] != current:
				_equip(Weapons.LIST[i])
				main.hud.toast(Weapons.DATA[current]["name"], Color(0.9, 0.9, 0.8))
			return


func reload() -> void:
	if current == "knife" or _reload_t > 0.0:
		return
	var d: Dictionary = Weapons.DATA[current]
	if mag[current] >= d["mag"] or reserve[current] <= 0:
		return
	_reload_t = d["reload"]


func _finish_reload() -> void:
	var d: Dictionary = Weapons.DATA[current]
	var need: int = d["mag"] - mag[current]
	var take: int = mini(need, reserve[current])
	mag[current] += take
	reserve[current] -= take


func _aim_direction() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	var f: Vector3 = -cam.global_basis.z if cam else -main.player.global_basis.z
	f.y = 0.0
	f = f.normalized()
	# Lekkie automatyczne celowanie: najbliższy zombie w stożku przed graczem.
	var from: Vector3 = main.player.global_position
	var rng: float = Weapons.DATA[current].get("range", 2.0)
	var best = null
	var best_score := INF
	for z in zombies:
		if not is_instance_valid(z) or z.is_dead():
			continue
		var to: Vector3 = z.global_position - from
		to.y = 0.0
		var d := to.length()
		if d > rng or d < 0.01:
			continue
		var ang: float = f.angle_to(to / d)
		if ang < deg_to_rad(22.0 if d > 4.0 else 50.0):
			var score: float = d * (1.0 + ang * 3.0)
			if score < best_score:
				best_score = score
				best = z
	if best != null:
		var t: Vector3 = best.global_position + Vector3(0, 1.25, 0) - (from + Vector3(0, 1.35, 0))
		return t.normalized()
	return f


func attack() -> void:
	var d: Dictionary = Weapons.DATA[current]
	_aim_dir = _aim_direction()
	_aim_t = 1.6
	main.player.model.rotation.y = atan2(_aim_dir.x, _aim_dir.z)
	if d.get("melee", false):
		_cool = d["rate"]
		_swing_t = 0.32
		var from: Vector3 = main.player.global_position
		for z in zombies:
			if not is_instance_valid(z) or z.is_dead():
				continue
			var to: Vector3 = z.global_position - from
			to.y = 0.0
			if to.length() < d["range"] and Vector3(_aim_dir.x, 0, _aim_dir.z).normalized().angle_to(to.normalized()) < 1.1:
				if z.hit(d["dmg"] * randf_range(0.85, 1.2), to.normalized(), z.global_position + Vector3(0, 1.3, 0)):
					_on_kill()
				break
		return
	if _reload_t > 0.0:
		return
	if mag[current] <= 0:
		_cool = 0.3
		if reserve[current] > 0:
			reload()
		else:
			main.hud.toast("Brak amunicji – szukaj skrzynek!", Color(1, 0.7, 0.3))
		return
	mag[current] -= 1
	_cool = d["rate"]
	_swing_t = 0.12
	var muzzle: Vector3 = _gun.global_transform * (_gun.get_meta("muzzle") as Vector3)
	Fx.muzzle_flash(main, muzzle, current == "shotgun")
	main.audio.gunshot(current)
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var origin: Vector3 = main.player.global_position + Vector3(0, 1.35, 0)
	for i in int(d["pellets"]):
		var spread := deg_to_rad(d["spread"])
		var dir := _aim_dir.rotated(Vector3.UP, randf_range(-spread, spread))
		dir = dir.rotated(dir.cross(Vector3.UP).normalized(), randf_range(-spread, spread) * 0.6)
		var to: Vector3 = origin + dir * float(d["range"])
		var q := PhysicsRayQueryParameters3D.create(origin, to, 1 | 4 | 8 | 16)
		q.collide_with_areas = true
		q.exclude = [main.player.get_rid()]
		var hit := space.intersect_ray(q)
		var end := to
		if not hit.is_empty():
			end = hit["position"]
			var col: Object = hit["collider"]
			if col != null and col.has_method("hit"):
				var falloff := 1.0 - 0.5 * clampf(origin.distance_to(end) / float(d["range"]), 0.0, 1.0)
				if col.hit(float(d["dmg"]) * falloff, dir, end) and col.get_script() == ZombieScript:
					_on_kill()
			elif col is VehicleBody3D and col.has_method("shot"):
				col.shot(float(d["dmg"]), end)
			elif col != null and col.has_meta("barrel"):
				_blow_barrel(col)
			else:
				_spark(end, hit["normal"])
		if i < 2:
			Fx.tracer(main, muzzle, end)


func _spark(p: Vector3, n: Vector3) -> void:
	var s := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = 0.012
	m.height = 0.024
	m.radial_segments = 4
	m.rings = 2
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.albedo_color = Color(1.0, 0.8, 0.4)
	m.material = mt
	s.mesh = m
	s.one_shot = true
	s.explosiveness = 1.0
	s.amount = 8
	s.lifetime = 0.3
	s.direction = n
	s.spread = 40.0
	s.initial_velocity_min = 2.0
	s.initial_velocity_max = 5.0
	main.add_child(s)
	s.global_position = p
	s.emitting = true
	get_tree().create_timer(0.6).timeout.connect(s.queue_free)


## Postawa rąk i broń w dłoni.
func _update_pose(_delta: float, on_foot: bool) -> void:
	var pl = main.player
	var arms: ArmPose = pl.arms_pose()
	if arms == null:
		return
	_gun.visible = on_foot
	if not on_foot:
		arms.mode = ArmPose.Mode.NONE
		return
	var d: Dictionary = Weapons.DATA[current]
	if current == "knife":
		arms.mode = ArmPose.Mode.KNIFE if _swing_t > 0.0 else ArmPose.Mode.NONE
		arms.swing = 1.0 - _swing_t / 0.32
	else:
		arms.mode = (ArmPose.Mode.ONE_HAND if d["hands"] == 1 else ArmPose.Mode.TWO_HAND) if _aim_t > 0.0 or _reload_t > 0.0 else ArmPose.Mode.NONE
		arms.swing = _swing_t / 0.12
	if _aim_t > 0.0:
		pl.model.rotation.y = lerp_angle(pl.model.rotation.y, atan2(_aim_dir.x, _aim_dir.z), 0.5)
		arms.aim_dir = _aim_dir
	else:
		arms.aim_dir = pl.model.global_basis.z
	arms.gun = _gun
	arms.knife = current == "knife"


# ---------- Zdrowie gracza ----------

func damage_player(amount: float, from: Vector3) -> void:
	if _dead or main.player_car != null:
		return
	health -= amount
	_hurt.color.a = 0.45
	var dir: Vector3 = (main.player.global_position - from).normalized()
	Fx.blood_burst(main, main.player.global_position + Vector3(0, 1.3, 0), dir, 12)
	if health <= 0.0:
		health = 0.0
		_die()


func _die() -> void:
	_dead = true
	main.hud.big_message("NIE ŻYJESZ", Color(0.85, 0.05, 0.05))
	Fx.blood_pool(main, main.player.global_position, 1.2)
	get_tree().create_timer(3.0).timeout.connect(_respawn)


func _respawn() -> void:
	main.hud.fade(func() -> void:
		main.player.global_position = safe_pos + Vector3(2, 0.5, 2)
		health = 100.0
		_dead = false
		for w in reserve:
			reserve[w] = reserve[w] / 2
		Game.add_money(-mini(Game.money, 200))
		main.hud.toast("Obudziłeś się w strefie bezpiecznej", Color(0.6, 1, 0.6)))


# ---------- Zombie ----------

func _manage_zombies() -> void:
	var pl: Node3D = main.get_player_target()
	var want: int = Game.q(16, 21, ZOMBIES_NIGHT) if is_night() else Game.q(10, 13, ZOMBIES_DAY)
	var alive: Array = []
	for z in zombies:
		if is_instance_valid(z) and not z.is_dead():
			if z.global_position.distance_to(pl.global_position) > 110.0:
				z.queue_free()
			else:
				alive.append(z)
	zombies = alive
	var nz = nearest_zombie(pl.global_position, 18.0)
	main.audio.set_moan(0.0 if nz == null or main.indoors else 1.0 - nz.global_position.distance_to(pl.global_position) / 18.0)
	if zombies.size() < want and not main.indoors:
		var p = _spawn_point(pl.global_position, 30.0, 70.0)
		if p != null:
			spawn_zombie(p)


func _spawn_point(center: Vector3, rmin: float, rmax: float) -> Variant:
	for i in 14:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(rmin, rmax)
		var p := center + Vector3(cos(a) * r, 0, sin(a) * r)
		var ext: float = main.city.half - 2.0
		if absf(p.x) > ext or absf(p.z) > ext:
			continue
		p.y = 0.25 if main.city.on_road(p) else main.city.CURB + 0.25
		if main._is_free(p + Vector3(0, 0.8, 0)) and p.distance_to(safe_pos) > SAFE_RADIUS + 12.0:
			return p
	return null


func spawn_zombie(p: Vector3) -> Node:
	var z := ZombieScript.new()
	z.mode = self
	z.main = main
	main.add_child(z)
	z.global_position = p
	z.rotation.y = _rng.randf() * TAU
	zombies.append(z)
	return z


func nearest_zombie(p: Vector3, r: float) -> Variant:
	var best = null
	var bd := r
	for z in zombies:
		if is_instance_valid(z) and not z.is_dead():
			var d: float = z.global_position.distance_to(p)
			if d < bd:
				bd = d
				best = z
	return best


func humans_near(p: Vector3, r: float) -> Array:
	var out: Array = []
	for h in get_tree().get_nodes_in_group("peds"):
		if not h._dead and (h as Node3D).global_position.distance_to(p) < r and (h as Node3D).global_position.distance_to(safe_pos) > SAFE_RADIUS:
			out.append(h)
	return out


func human_bitten(ped: Node) -> void:
	var p: Vector3 = (ped as Node3D).global_position
	followers.erase(ped)
	get_tree().create_timer(3.5).timeout.connect(func() -> void:
		var z := spawn_zombie(p + Vector3(0, 0.2, 0))
		z.health = 70.0)
	get_tree().create_timer(10.0).timeout.connect(main._spawn_ped)


func civilian_killed(ped: Node) -> void:
	followers.erase(ped)
	Game.add_money(-mini(Game.money, 50))
	main.hud.toast("Zabiłeś cywila! (-$50)", Color(1, 0.4, 0.3))
	get_tree().create_timer(10.0).timeout.connect(main._spawn_ped)


func on_roadkill() -> void:
	_on_kill()


func _on_kill() -> void:
	kills += 1
	Game.add_money(10)
	_check_chapter()


# ---------- Ocaleni ----------

## [F] obok osoby – zabierz ją ze sobą. Zwraca true, gdy coś zrobiono.
func try_interact() -> bool:
	if main.player_car != null or main.indoors:
		return false
	var pp: Vector3 = main.player.global_position
	var best = null
	var bd := 2.6
	for h in get_tree().get_nodes_in_group("peds"):
		if h._dead or h.follower:
			continue
		var d: float = (h as Node3D).global_position.distance_to(pp)
		if d < bd:
			bd = d
			best = h
	if best == null:
		return false
	best.start_follow()
	followers.append(best)
	main.hud.toast("Ocalały idzie za tobą – zaprowadź go do strefy bezpiecznej", Color(0.6, 1, 0.6))
	return true


func nearest_person(max_d: float) -> bool:
	var pp: Vector3 = main.player.global_position
	for h in get_tree().get_nodes_in_group("peds"):
		if not h._dead and not h.follower and (h as Node3D).global_position.distance_to(pp) < max_d:
			return true
	return false


func check_rescue(ped: Node) -> void:
	if (ped as Node3D).global_position.distance_to(safe_pos) < SAFE_RADIUS:
		followers.erase(ped)
		ped._dead = true
		rescued += 1
		Game.add_money(100)
		main.hud.toast("Uratowano osobę! (%d)  +$100" % rescued, Color(0.5, 1, 0.5))
		var t := ped.create_tween()
		t.tween_property(ped, "global_position", safe_pos + Vector3(_rng.randf_range(-2, 2), 0.2, _rng.randf_range(-2, 2)), 1.5)
		t.tween_callback(ped.queue_free)
		get_tree().create_timer(8.0).timeout.connect(main._spawn_ped)
		_check_chapter()


func lost_follower(ped: Node) -> void:
	followers.erase(ped)


# ---------- Rozdziały ----------

func _set_chapter(i: int) -> void:
	chapter = i
	var c: Dictionary = CHAPTERS[i]
	main.hud.set_mission_text("%s – %s" % [c["title"], c["goal"]])
	if i > 0:
		main.hud.big_message(c["title"].to_upper(), Color(1, 0.8, 0.3))
	if i == 3:
		main.atmosphere.hour = 21.5   # zapada noc


func _check_chapter() -> void:
	var c: Dictionary = CHAPTERS[chapter]
	var done := false
	match chapter:
		0:
			done = owned.size() > 1
		1, 3:
			done = rescued >= int(c["rescue"])
		2:
			done = kills >= int(c["kills"])
		4:
			done = barrels_blown >= int(c["barrels"])
	if done and chapter < CHAPTERS.size() - 1:
		Game.add_money(250)
		_set_chapter(chapter + 1)


# ---------- Skrzynki ----------

func _spawn_crate(kind: String) -> void:
	var p: Vector3 = main.city.random_sidewalk_spot()
	if p.distance_to(safe_pos) < 20.0:
		p = main.city.random_sidewalk_spot()
	var a := Area3D.new()
	a.collision_layer = 0
	a.collision_mask = 2
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.3
	cs.shape = sh
	cs.position.y = 0.5
	a.add_child(cs)
	var model := Weapons.build_crate(kind)
	a.add_child(model)
	# Słabe światło, żeby skrzynkę było widać nocą.
	var l := OmniLight3D.new()
	l.light_color = {"weapon": Color(0.5, 1.0, 0.4), "ammo": Color(1.0, 0.85, 0.3), "medkit": Color(1, 0.4, 0.4)}[kind]
	l.light_energy = 0.8
	l.omni_range = 3.0
	l.position.y = 1.0
	a.add_child(l)
	main.add_child(a)
	a.global_position = Vector3(p.x, main.city.CURB, p.z)
	a.rotation.y = _rng.randf() * TAU
	a.set_meta("kind", kind)
	a.body_entered.connect(func(b: Node) -> void: _pickup(a, b))
	_crates.append(a)


func _pickup(a: Area3D, b: Node) -> void:
	if b != main.player or not is_instance_valid(a):
		return
	var kind: String = a.get_meta("kind")
	match kind:
		"medkit":
			if health >= 100.0:
				return
			health = minf(100.0, health + 50.0)
			main.hud.toast("Apteczka +50 zdrowia", Color(1, 0.6, 0.6))
		"ammo":
			var guns: Array = owned.keys().filter(func(w: String) -> bool: return w != "knife")
			if guns.is_empty():
				return
			for w in guns:
				reserve[w] += int(Weapons.DATA[w]["pickup"] / 2)
			main.hud.toast("Amunicja!", Color(1, 0.85, 0.4))
		"weapon":
			var new_w := ""
			for w in ["pistol", "shotgun", "smg", "rifle"]:
				if not owned.has(w):
					new_w = w
					break
			if new_w == "":
				new_w = ["pistol", "shotgun", "smg", "rifle"][_rng.randi() % 4]
				reserve[new_w] += int(Weapons.DATA[new_w]["pickup"])
				main.hud.toast("Amunicja: %s" % Weapons.DATA[new_w]["name"], Color(1, 0.85, 0.4))
			else:
				owned[new_w] = true
				reserve[new_w] += int(Weapons.DATA[new_w]["pickup"])
				main.hud.toast("Nowa broń: %s! [Q] zmiana broni" % Weapons.DATA[new_w]["name"], Color(0.6, 1, 0.5))
				_equip(new_w)
				_check_chapter()
	_crates.erase(a)
	a.queue_free()
	get_tree().create_timer(25.0).timeout.connect(func() -> void: _spawn_crate(kind))


# ---------- Ogień: wraki i beczki ----------

func _spawn_wrecks_and_barrels() -> void:
	var lights := 0
	# Część zaparkowanych aut to płonące wraki.
	var parked: Array = []
	for c in main.get_children():
		if c is VehicleBody3D and c.get("mode") == 0:
			parked.append(c)
	parked.shuffle()
	for i in mini(5, parked.size()):
		var car = parked[i]
		if car.global_position.distance_to(main.player.global_position) < 15.0:
			continue
		if car.has_method("shot"):
			car.wreck_silently()
			Fx.fire(car, car.global_position + Vector3(0, 1.1, 0), 1.2, lights < 4)
			lights += 1
	# Beczki: płonące (rdzawe) i wybuchowe (czerwone).
	for i in 18:
		var p: Vector3 = main.city.random_sidewalk_spot()
		if p.distance_to(main.player.global_position) < 12.0:
			continue
		var explosive := i % 2 == 0
		_spawn_barrel(Vector3(p.x, main.city.CURB, p.z), explosive, lights < 9)
		if not explosive:
			lights += 1


func _spawn_barrel(p: Vector3, explosive: bool, light: bool) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.3
	sh.height = 0.9
	cs.shape = sh
	cs.position.y = 0.45
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.29
	cm.bottom_radius = 0.29
	cm.height = 0.88
	cm.radial_segments = 14
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.6, 0.06, 0.04) if explosive else Color(0.28, 0.17, 0.1)
	m.roughness = 0.55 if explosive else 0.9
	m.metallic = 0.4
	mi.material_override = m
	mi.position.y = 0.44
	sb.add_child(mi)
	for y in [0.2, 0.68]:
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.3
		rm.bottom_radius = 0.3
		rm.height = 0.03
		rm.radial_segments = 14
		ring.mesh = rm
		ring.material_override = Weapons.mat("metal")
		ring.position.y = y
		sb.add_child(ring)
	main.add_child(sb)
	sb.global_position = p
	if explosive:
		sb.set_meta("barrel", true)
		_barrels.append(sb)
	else:
		Fx.fire(sb, p + Vector3(0, 0.95, 0), 0.55, light)


func _blow_barrel(b: Node3D) -> void:
	if not is_instance_valid(b) or not b.has_meta("barrel"):
		return
	b.remove_meta("barrel")
	var p := b.global_position
	_barrels.erase(b)
	b.queue_free()
	explode(p, 7.0, 220.0)
	barrels_blown += 1
	_check_chapter()


## Wybuch: ogień, obrażenia dla zombie, ludzi i gracza w promieniu.
func explode(p: Vector3, radius: float, dmg: float) -> void:
	Fx.explosion(main, p + Vector3(0, 0.5, 0), true)
	if main.audio.has_method("crash"):
		main.audio.crash(1.0)
	main.cam_rig.set("shake", 1.0)
	for z in zombies.duplicate():
		if is_instance_valid(z) and not z.is_dead():
			var d: float = z.global_position.distance_to(p)
			if d < radius:
				if z.hit(dmg * (1.0 - d / radius) + 20.0, (z.global_position - p).normalized() + Vector3.UP, z.global_position + Vector3(0, 1.0, 0)):
					_on_kill()
	var pd: float = main.player.global_position.distance_to(p)
	if pd < radius * 0.8 and main.player_car == null:
		damage_player(45.0 * (1.0 - pd / radius), p)
	for b in _barrels.duplicate():
		if is_instance_valid(b) and b.global_position.distance_to(p) < radius * 0.7:
			get_tree().create_timer(0.25).timeout.connect(func() -> void: _blow_barrel(b))


# ---------- Strefa bezpieczna ----------

func _build_safe_zone() -> void:
	var city = main.city
	var n := Vector2i(1, city.N - 1)
	safe_pos = city.node_pos(n) + Vector3(0, 0.05, 0)
	var root := Node3D.new()
	main.add_child(root)
	root.global_position = safe_pos
	# Worki z piaskiem w okręgu z przerwami na wejścia.
	var bag := StandardMaterial3D.new()
	bag.albedo_color = Color(0.55, 0.5, 0.36)
	bag.roughness = 0.95
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.35, 0.5)
	for i in 28:
		var a := TAU * i / 28.0
		if fmod(a + 0.3, PI / 2.0) < 0.45:
			continue
		for layer in 2:
			var mi := MeshInstance3D.new()
			mi.mesh = bm
			mi.material_override = bag
			mi.position = Vector3(cos(a), 0, sin(a)) * SAFE_RADIUS + Vector3(0, 0.18 + layer * 0.34, 0)
			mi.rotation.y = -a + PI / 2.0 + (0.1 if layer == 1 else 0.0)
			root.add_child(mi)
	# Flara i napis.
	var fl := OmniLight3D.new()
	fl.light_color = Color(0.3, 1.0, 0.4)
	fl.light_energy = 3.0
	fl.omni_range = 14.0
	fl.position.y = 2.5
	fl.set_script(preload("res://scripts/flicker.gd"))
	root.add_child(fl)
	var lbl := Label3D.new()
	lbl.text = "STREFA BEZPIECZNA"
	lbl.font_size = 96
	lbl.pixel_size = 0.01
	lbl.modulate = Color(0.5, 1.0, 0.5)
	lbl.outline_size = 16
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position.y = 4.2
	root.add_child(lbl)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = SAFE_RADIUS - 0.15
	tm.outer_radius = SAFE_RADIUS + 0.15
	ring.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.3, 1.0, 0.4)
	ring.material_override = rmat
	ring.scale.y = 0.05
	ring.position.y = 0.03
	root.add_child(ring)


# ---------- Minimapa ----------

func draw_minimap(mm: Control, pp: Vector3) -> void:
	var area := Rect2(Vector2.ZERO, mm.size)
	var s: Vector2 = mm._w2m(safe_pos, pp).clamp(Vector2(9, 9), mm.size - Vector2(9, 9))
	mm.draw_circle(s, 8.0, Color(0.3, 1.0, 0.4))
	mm.draw_arc(s, 8.0, 0, TAU, 16, Color.BLACK, 1.5)
	for c in _crates:
		if is_instance_valid(c):
			var p: Vector2 = mm._w2m(c.global_position, pp)
			if area.has_point(p):
				var col: Color = {"weapon": Color(0.4, 0.9, 0.3), "ammo": Color(1, 0.8, 0.2), "medkit": Color(1, 1, 1)}[c.get_meta("kind")]
				mm.draw_rect(Rect2(p - Vector2(3.5, 3.5), Vector2(7, 7)), col)
	for z in zombies:
		if is_instance_valid(z) and not z.is_dead():
			var p: Vector2 = mm._w2m(z.global_position, pp)
			if area.has_point(p):
				mm.draw_circle(p, 2.6, Color(0.85, 0.1, 0.1))
	for f in followers:
		if is_instance_valid(f):
			mm.draw_circle(mm._w2m(f.global_position, pp), 3.0, Color(0.4, 0.8, 1.0))


# ---------- HUD ----------

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 5
	add_child(_hud)
	_hurt = ColorRect.new()
	_hurt.color = Color(0.6, 0.0, 0.0, 0.0)
	_hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_hurt)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.anchor_left = 0.5
	bg.anchor_right = 0.5
	bg.anchor_top = 1.0
	bg.anchor_bottom = 1.0
	bg.offset_left = -160
	bg.offset_right = 160
	bg.offset_top = -102
	bg.offset_bottom = -86
	_hud.add_child(bg)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.85, 0.12, 0.1)
	_hp_fill.position = Vector2(2, 2)
	_hp_fill.size = Vector2(316, 12)
	bg.add_child(_hp_fill)
	_ammo_lbl = Label.new()
	_ammo_lbl.add_theme_font_size_override("font_size", 24)
	_ammo_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_ammo_lbl.add_theme_constant_override("outline_size", 6)
	_ammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ammo_lbl.anchor_left = 0.5
	_ammo_lbl.anchor_right = 0.5
	_ammo_lbl.anchor_top = 1.0
	_ammo_lbl.anchor_bottom = 1.0
	_ammo_lbl.offset_left = -220
	_ammo_lbl.offset_right = 220
	_ammo_lbl.offset_top = -136
	_ammo_lbl.offset_bottom = -104
	_ammo_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_ammo_lbl)
	_stats_lbl = Label.new()
	_stats_lbl.add_theme_font_size_override("font_size", 20)
	_stats_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_stats_lbl.add_theme_constant_override("outline_size", 5)
	_stats_lbl.position = Vector2(20, 14)
	_stats_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_stats_lbl)


func _update_hud() -> void:
	_hp_fill.size.x = 316.0 * health / 100.0
	_hp_fill.color = Color(0.85, 0.12, 0.1) if health > 30.0 else Color(1.0, 0.1, 0.05) * (0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.012))
	_hurt.color.a = maxf(0.0, _hurt.color.a - get_process_delta_time() * 0.8)
	if health < 30.0 and not _dead:
		_hurt.color.a = maxf(_hurt.color.a, 0.12 + 0.06 * sin(Time.get_ticks_msec() * 0.006))
	var d: Dictionary = Weapons.DATA[current]
	var t: String = d["name"]
	if current != "knife":
		t += "   %d / %d" % [mag[current], reserve[current]]
		if _reload_t > 0.0:
			t += "   (przeładowanie…)"
	_ammo_lbl.text = t
	_stats_lbl.text = "Zabite zombie: %d    Uratowani: %d    Za tobą: %d" % [kills, rescued, followers.size()]
	_stats_lbl.visible = not main.hud.touch_enabled or true
	_stats_lbl.position = Vector2(20, 230) if main.hud.touch_enabled else Vector2(20, 365)
