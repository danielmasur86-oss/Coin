extends Area3D
## Pieszy spacerujący dookoła kwartału. Na rogach czasem przechodzi przez jezdnię
## po pasach – czeka na czerwone dla aut. Uskakuje przed nadjeżdżającym autem.
## Potrącony przez auto – przewraca się (fizyka).

signal knocked_down

const Humanoid := preload("res://scripts/humanoid.gd")
const MeshLib := preload("res://scripts/mesh_lib.gd")
const Fx := preload("res://scripts/fx.gd")

enum State { WALK, WAIT, CROSS }

var city
var ring: Array[Vector3] = []
var state: State = State.WALK
var _cross_from := Vector3.ZERO
var _cross_to := Vector3.ZERO
var _cross_ns := true
var _cross_speed := 1.5
var _wait_t := 0.0
var _dodge_t := 0.0
var _dodge_v := Vector3.ZERO
var _look_t := 0.0
var color := Color.WHITE
var dir_sign := 1
var speed := 1.4
var _idx := 0
var _t := 0.0
var _knocked := false
var model: Node3D
var _joints := {}
# Tryb zombie: ucieczka przed zombie, podążanie za graczem (ratowanie), zarażenie.
var zmode = null
var follower := false
var _panic_t := 0.0
var _dead := false


func setup(ring_points: Array[Vector3], shirt: Color, start_idx: int, clockwise: bool) -> void:
	ring = ring_points
	color = shirt
	_idx = start_idx
	dir_sign = 1 if clockwise else -1
	speed = randf_range(1.1, 1.8)


func _ready() -> void:
	collision_layer = 8
	collision_mask = 4
	monitoring = true
	monitorable = true      # widoczny dla czujnika aut (hamują przed przejściem)
	_look_t = randf() * 0.25
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	model = Node3D.new()
	add_child(model)
	var skins := [Color(0.96, 0.74, 0.62), Color(0.9, 0.64, 0.5), Color(0.76, 0.52, 0.38), Color(0.55, 0.37, 0.26), Color(0.36, 0.24, 0.17)]
	var hairs := [Color(0.08, 0.06, 0.05), Color(0.3, 0.18, 0.1), Color(0.6, 0.45, 0.25), Color(0.75, 0.72, 0.68), Color(0.15, 0.1, 0.06)]
	var pants := [Color(0.12, 0.15, 0.28), Color(0.1, 0.1, 0.11), Color(0.35, 0.3, 0.24), Color(0.25, 0.27, 0.3), Color(0.45, 0.4, 0.35)]
	_joints = Humanoid.build(model, color, pants[randi() % pants.size()], skins[randi() % skins.size()], hairs[randi() % hairs.size()], randf_range(1.6, 1.94), randf_range(0.96, 1.05))
	var sh := PlaneMesh.new()
	sh.size = Vector2(0.9, 0.9)
	var smi := MeshInstance3D.new()
	smi.mesh = sh
	smi.material_override = _shadow_mat()
	smi.position.y = 0.02
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(smi)
	body_entered.connect(_on_body_entered)


static var _shadow: StandardMaterial3D


static func _shadow_mat() -> StandardMaterial3D:
	if _shadow == null:
		_shadow = MeshLib.blob_shadow_material()
	return _shadow


func _physics_process(delta: float) -> void:
	if _knocked or _dead or ring.is_empty():
		return
	if zmode != null and _zombie_behaviour(delta):
		return
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.2
		_check_danger()
	var move := Vector3.ZERO
	var spd := speed
	if _dodge_t > 0.0:
		_dodge_t -= delta
		move = _dodge_v * delta
		spd = _dodge_v.length()
	else:
		match state:
			State.WALK:
				move = _walk(delta)
			State.WAIT:
				_wait(delta)
				spd = 0.0
			State.CROSS:
				move = _cross(delta)
				spd = _cross_speed
	if move.length() > 0.0001:
		global_position += move
		model.rotation.y = lerp_angle(model.rotation.y, atan2(move.x, move.z), 8.0 * delta)
	elif state == State.WAIT:
		var face := _cross_to - global_position
		model.rotation.y = lerp_angle(model.rotation.y, atan2(face.x, face.z), 4.0 * delta)
	if city:
		global_position.y = 0.0 if city.on_road(global_position) else city.CURB
	_t += delta * spd * 4.0
	Humanoid.animate(_joints, _t, spd / 9.0)


func _walk(delta: float) -> Vector3:
	var target := ring[_idx]
	var to := target - global_position
	to.y = 0.0
	if to.length() < 0.3:
		if city and randf() < 0.35 and _plan_crossing(target):
			return Vector3.ZERO
		_idx = posmod(_idx + dir_sign, ring.size())
		return Vector3.ZERO
	return to.normalized() * minf(speed * delta, to.length())


## Na rogu kwartału: wybór przejścia na sąsiedni kwartał.
func _plan_crossing(corner: Vector3) -> bool:
	var b: Vector2i = city.block_of(corner)
	var c: Vector3 = city.block_center(b)
	var sx := signf(corner.x - c.x)
	var sz := signf(corner.z - c.z)
	var span: float = 2.0 * (city.P / 2.0 - absf(corner.x - c.x))
	var options := []
	if b.x + int(sx) >= 0 and b.x + int(sx) < city.N:
		options.append([Vector3(sx, 0, 0), true])     # idzie wzdłuż X – przecina ulicę biegnącą wzdłuż Z
	if b.y + int(sz) >= 0 and b.y + int(sz) < city.N:
		options.append([Vector3(0, 0, sz), false])
	if options.is_empty():
		return false
	var o: Array = options[randi() % options.size()]
	var dir: Vector3 = o[0]
	_cross_ns = o[1]
	_cross_from = corner + dir * (absf(span) / 2.0 - city.ROAD / 2.0 - 0.3)
	_cross_to = corner + dir * absf(span)
	state = State.WAIT
	_wait_t = 0.0
	return true


func _wait(delta: float) -> void:
	_wait_t += delta
	var to := _cross_from - global_position
	to.y = 0.0
	if to.length() > 0.2:
		global_position += to.normalized() * minf(speed * delta, to.length())
		return
	# Rusza na początku czerwonego dla aut, żeby zdążyć przejść.
	var length := _cross_from.distance_to(_cross_to)
	var left: float = city.red_remaining(_cross_ns)
	if left > 7.0:
		_cross_speed = maxf(speed * 1.1, length / (left - 2.0))
		state = State.CROSS
	elif _wait_t > 40.0:
		state = State.WALK


func _cross(delta: float) -> Vector3:
	var to := _cross_to - global_position
	to.y = 0.0
	# Zielone dla aut, a pieszy jeszcze na jezdni – przyspiesza.
	if city.light_state(_cross_ns) != 2:
		_cross_speed = maxf(_cross_speed, 3.2)
	if to.length() < 0.3:
		_arrive()
		return Vector3.ZERO
	return to.normalized() * minf(_cross_speed * delta, to.length())


func _arrive() -> void:
	var b: Vector2i = city.block_of(_cross_to)
	ring = city.block_ring(b)
	var best := 0
	for i in ring.size():
		if ring[i].distance_to(_cross_to) < ring[best].distance_to(_cross_to):
			best = i
	_idx = best
	dir_sign = 1 if randf() < 0.5 else -1
	state = State.WALK


## Uskok przed autem, które jedzie prosto na pieszego.
func _check_danger() -> void:
	if _dodge_t > 0.0:
		return
	var p := global_position
	for car in get_tree().get_nodes_in_group("cars"):
		var c := car as Node3D
		var rel := p - c.global_position
		rel.y = 0.0
		if rel.length_squared() > 225.0:
			continue
		var v: Vector3 = (car as RigidBody3D).linear_velocity
		v.y = 0.0
		var vl2 := v.length_squared()
		if vl2 < 16.0:
			continue
		var t := rel.dot(v) / vl2
		if t < 0.0 or t > 1.4:
			continue
		var closest := rel - v * t
		if closest.length() < 1.7:
			var away := closest
			if away.length() < 0.2:
				away = v.cross(Vector3.UP)
			_dodge_v = away.normalized() * 6.0
			_dodge_t = 0.45
			return


func _on_body_entered(body: Node3D) -> void:
	if _knocked:
		return
	if body is VehicleBody3D and (body as VehicleBody3D).linear_velocity.length() > 3.0:
		_knocked = true
		call_deferred("_knock", body)


func _knock(car: VehicleBody3D) -> void:
	set_deferred("monitoring", false)
	var rb := RigidBody3D.new()
	rb.mass = 60.0
	rb.collision_layer = 0
	rb.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	rb.add_child(cs)
	get_parent().add_child(rb)
	rb.global_transform = global_transform
	model.reparent(rb, true)
	var v := car.linear_velocity
	rb.linear_velocity = v * 1.1 + Vector3.UP * (3.0 + v.length() * 0.15)
	rb.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-3, 3), randf_range(-6, 6))
	get_tree().create_timer(7.0).timeout.connect(rb.queue_free)
	if car.get("mode") == 1:  # Mode.PLAYER
		Game.add_wanted(1)
		Game.notify.emit("Potrąciłeś przechodnia!", Color(1, 0.5, 0.4))
	knocked_down.emit()
	queue_free()


# ---------- Tryb zombie ----------

## Zwraca true, gdy zachowanie zombie-trybu przejęło ruch w tej klatce.
func _zombie_behaviour(delta: float) -> bool:
	if follower:
		var pl: Node3D = zmode.main.get_player_target()
		var to := pl.global_position - global_position
		to.y = 0.0
		var d := to.length()
		var spd := 0.0
		if d > 2.6:
			spd = clampf(d - 1.5, 1.5, 5.5)
			global_position += to / d * minf(spd * delta, d - 2.5)
			model.rotation.y = lerp_angle(model.rotation.y, atan2(to.x, to.z), 8.0 * delta)
		if d > 70.0:
			follower = false     # zgubił gracza
			zmode.lost_follower(self)
		global_position.y = 0.0 if city.on_road(global_position) else city.CURB
		_t += delta * spd * 4.0
		Humanoid.animate(_joints, _t, spd / 8.0)
		zmode.check_rescue(self)
		return true
	_panic_t -= delta
	if _panic_t <= 0.0:
		_panic_t = 0.35
		var z = zmode.nearest_zombie(global_position, 10.0)
		if z != null:
			# Ucieka wzdłuż chodnika w stronę dalszą od zombie, biegiem.
			var nxt := ring[posmod(_idx + dir_sign, ring.size())]
			if nxt.distance_to(z.global_position) < global_position.distance_to(z.global_position):
				dir_sign = -dir_sign
				_idx = posmod(_idx + dir_sign, ring.size())
			speed = 4.3
			state = State.WALK
		elif speed > 3.0:
			speed = randf_range(1.1, 1.8)
	return false


## Gracz zabiera osobę ze sobą.
func start_follow() -> void:
	follower = true
	state = State.WALK


## Ugryzienie przez zombie: krew, upadek, po chwili wstaje jako zombie.
func infect(z: Node3D) -> void:
	if _dead:
		return
	_dead = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	var dir := (global_position - z.global_position).normalized()
	Fx.blood_burst(get_parent(), global_position + Vector3(0, 1.4, 0), dir, 30)
	_fall(dir)
	if zmode:
		zmode.human_bitten(self)


## Trafiony pociskiem.
func hit(dmg: float, dir: Vector3, at: Vector3) -> bool:
	if _dead:
		return false
	_dead = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	Fx.blood_burst(get_parent(), at, dir, 24)
	_fall(dir)
	if zmode:
		zmode.civilian_killed(self)
	return true


func _fall(dir: Vector3) -> void:
	var tree: AnimationTree = _joints.get("tree")
	if tree:
		tree.active = false
	var fall := Vector3(dir.x, 0, dir.z).normalized()
	model.rotation.y = atan2(-fall.x, -fall.z)
	var t := create_tween()
	t.tween_property(model, "rotation:x", -PI / 2.0 + 0.08, 0.5).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(model, "position", fall * 0.5 + Vector3(0, 0.12, 0), 0.5)
	t.tween_callback(func() -> void: Fx.blood_pool(get_parent(), global_position + fall * 0.9, 1.0))
	t.tween_interval(3.0)
	t.tween_callback(queue_free)
