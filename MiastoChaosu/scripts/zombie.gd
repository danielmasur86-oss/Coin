extends CharacterBody3D
## Zombie: snuje się po ulicy, a gdy zobaczy człowieka (gracza albo pieszego), idzie
## do niego z wyciągniętymi rękami. Gryzie gracza, pieszych zaraża. Ginie od broni
## albo przejechany autem – zostaje kałuża krwi.

signal died(z: Node)

const Humanoid := preload("res://scripts/humanoid.gd")
const Fx := preload("res://scripts/fx.gd")
const ArmPose := preload("res://scripts/arm_pose.gd")

enum State { WANDER, CHASE, ATTACK, DEAD }

var mode            # zombie_mode.gd
var main
var state: State = State.WANDER
var health := 100.0
var speed := 1.2
var runner := false
var target: Node3D = null
var model: Node3D
var _j := {}
var _think := randf() * 0.5
var _wander_dir := Vector3.ZERO
var _attack_t := 0.0
var _swing := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	collision_layer = 16
	collision_mask = 1 | 4 | 16
	floor_snap_length = 0.4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.88
	add_child(cs)
	model = Node3D.new()
	add_child(model)
	var tops := [Color(0.35, 0.3, 0.28), Color(0.25, 0.3, 0.4), Color(0.45, 0.4, 0.3), Color(0.5, 0.15, 0.12), Color(0.3, 0.35, 0.25), Color(0.6, 0.6, 0.55)]
	var skins := [Color(0.9, 0.72, 0.62), Color(0.8, 0.62, 0.5), Color(0.55, 0.4, 0.3), Color(0.42, 0.3, 0.22)]
	_j = Humanoid.build(model, tops[randi() % tops.size()], Color(0.2, 0.2, 0.22), skins[randi() % skins.size()], Color(0.12, 0.1, 0.08), randf_range(1.62, 1.9), randf_range(0.95, 1.08), "", true)
	(_j["arms"] as ArmPose).mode = ArmPose.Mode.ZOMBIE
	runner = randf() < (0.25 if mode and mode.is_night() else 0.08)
	speed = randf_range(2.8, 3.6) if runner else randf_range(0.8, 1.45)
	health = randf_range(80.0, 120.0)
	_wander_dir = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	_last_pos = global_position


func is_dead() -> bool:
	return state == State.DEAD


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.5
	_think -= delta
	if _think <= 0.0:
		_think = 0.4
		_pick_target()
		_check_cars()
		if state == State.DEAD:
			return
	var want := Vector3.ZERO
	var amount := 0.0
	var aim := Vector3.ZERO
	match state:
		State.WANDER:
			want = _wander_dir * 0.6
			amount = 0.22
		State.CHASE, State.ATTACK:
			if target == null or not is_instance_valid(target):
				state = State.WANDER
			else:
				var to := target.global_position - global_position
				to.y = 0.0
				var d := to.length()
				aim = to / maxf(d, 0.01)
				if d < 1.15:
					state = State.ATTACK
					want = Vector3.ZERO
					_attack(delta, d)
				else:
					state = State.CHASE
					want = aim * speed
					amount = 0.75 if runner else 0.3
	velocity.x = move_toward(velocity.x, want.x, 6.0 * delta)
	velocity.z = move_toward(velocity.z, want.z, 6.0 * delta)
	move_and_slide()
	# Utknął na ścianie – idzie bokiem.
	var hv := Vector2(velocity.x, velocity.z).length()
	_stuck_t += delta
	if _stuck_t > 1.0:
		if global_position.distance_to(_last_pos) < 0.25 and want.length() > 0.1:
			_wander_dir = want.normalized().rotated(Vector3.UP, PI / 2.0 * (1.0 if randf() < 0.5 else -1.0))
			velocity += _wander_dir * 1.5
		_stuck_t = 0.0
		_last_pos = global_position
	var face := aim if aim.length() > 0.1 else Vector3(velocity.x, 0, velocity.z)
	if face.length() > 0.1:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(face.x, face.z), 5.0 * delta)
	Humanoid.animate(_j, 0.0, amount if hv > 0.1 else 0.0)
	var arms: ArmPose = _j["arms"]
	arms.aim_dir = model.global_basis.z
	arms.swing = _swing
	_swing = maxf(0.0, _swing - delta * 3.0)


func _pick_target() -> void:
	var best: Node3D = null
	var best_d := 22.0 if not (mode and mode.is_night()) else 30.0
	var pl: Node3D = main.get_player_target() if main else null
	if pl and mode and mode.player_alive():
		var d := global_position.distance_to(pl.global_position)
		if d < best_d * 1.3:
			best = pl
			best_d = d / 1.3
	if mode:
		for p in mode.humans_near(global_position, best_d):
			var d2: float = global_position.distance_to(p.global_position)
			if d2 < best_d:
				best = p
				best_d = d2
	target = best
	if best != null and state == State.WANDER:
		state = State.CHASE
	elif best == null:
		state = State.WANDER
		if randf() < 0.15:
			_wander_dir = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)


func _attack(delta: float, _d: float) -> void:
	_attack_t -= delta
	if _attack_t > 0.0:
		return
	_attack_t = 1.1
	_swing = 1.0
	if mode == null:
		return
	if target == main.get_player_target():
		mode.damage_player(randf_range(9.0, 15.0), global_position)
	elif target.has_method("infect"):
		target.infect(self)


## Przejechany autem (gracza albo innym szybkim).
func _check_cars() -> void:
	if main == null:
		return
	var car: Node3D = main.player_car
	if car == null or not is_instance_valid(car):
		return
	if car.global_position.distance_to(global_position + Vector3(0, 0.8, 0)) < 2.4:
		var v: Vector3 = (car as RigidBody3D).linear_velocity
		if v.length() > 4.0:
			hit(200.0, v.normalized(), global_position + Vector3(0, 1.0, 0))
			if mode:
				mode.on_roadkill()


## Trafienie: dmg, kierunek pocisku, miejsce trafienia. Głowa = większe obrażenia.
func hit(dmg: float, dir: Vector3, at: Vector3) -> bool:
	if state == State.DEAD:
		return false
	var head := at.y - global_position.y > 1.42
	if head:
		dmg *= 2.6
	health -= dmg
	Fx.blood_burst(get_parent(), at, dir, 14 if dmg < 40.0 else 30)
	velocity += Vector3(dir.x, 0, dir.z).normalized() * minf(dmg * 0.04, 3.0)
	if target == null and mode:
		target = main.get_player_target()
		state = State.CHASE
	if health <= 0.0:
		_die(dir, head)
		return true
	return false


func _die(dir: Vector3, head: bool) -> void:
	state = State.DEAD
	collision_layer = 0
	collision_mask = 1
	velocity = Vector3.ZERO
	(_j["arms"] as ArmPose).mode = ArmPose.Mode.NONE
	var tree: AnimationTree = _j["tree"]
	tree.active = false
	died.emit(self)
	if head:
		Fx.blood_burst(get_parent(), global_position + Vector3(0, 1.6, 0), dir, 40)
	# Upadek na plecy w kierunku strzału.
	var fall := Vector3(dir.x, 0, dir.z).normalized()
	if fall.length() < 0.1:
		fall = -model.global_basis.z
	model.rotation.y = atan2(-fall.x, -fall.z)
	var t := create_tween()
	t.tween_property(model, "rotation:x", -PI / 2.0 + 0.08, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(model, "position", fall * 0.5 + Vector3(0, 0.12, 0), 0.55)
	t.tween_callback(func() -> void: Fx.blood_pool(get_parent(), global_position + fall * 0.9, 1.0))
	t.tween_interval(25.0)
	t.tween_property(model, "position:y", -0.6, 3.0)
	t.tween_callback(queue_free)
