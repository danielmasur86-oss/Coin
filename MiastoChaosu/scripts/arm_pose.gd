extends SkeletonModifier3D
## Ustawia ręce po animacji: celowanie bronią (jedną lub dwiema rękami), zamach nożem
## i wyciągnięte przed siebie ręce zombie. Kierunek celu podawany w świecie.

enum Mode { NONE, ONE_HAND, TWO_HAND, ZOMBIE, KNIFE }

var mode: int = Mode.NONE
var aim_dir := Vector3(0, 0, 1)
var swing := 0.0        # 0..1 – faza zamachu nożem / odrzutu broni
var weight := 0.0
var _phase := randf() * 10.0
var gun: Node3D = null      # broń trzymana w prawej dłoni (ustawiana po pozie rąk)
var knife := false


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var target := 0.0 if mode == Mode.NONE else 1.0
	weight = move_toward(weight, target, 0.12)
	if weight <= 0.001:
		_place_gun(sk)
		return
	_phase += 0.016
	var inv := sk.global_basis.inverse()
	var d := (inv * aim_dir).normalized()
	var up := (inv * Vector3.UP).normalized()
	var side := d.cross(up).normalized()     # w prawo od kierunku patrzenia
	match mode:
		Mode.ONE_HAND:
			var dd := (d - up * 0.05 * swing + up * 0.25 * swing).normalized()
			_point(sk, "RightArm", dd)
			_point(sk, "RightForeArm", dd)
		Mode.TWO_HAND:
			var dd := (d + up * 0.2 * swing).normalized()
			_point(sk, "RightArm", (dd - side * 0.15 - up * 0.35).normalized())
			_point(sk, "RightForeArm", (dd - side * 0.25).normalized())
			var rsh := sk.get_bone_global_pose(sk.find_bone("RightArm")).origin
			var lsh := sk.get_bone_global_pose(sk.find_bone("LeftArm")).origin
			var arm := lsh.distance_to(rsh) * 1.25
			var grip := rsh + dd * arm * 0.85 - up * arm * 0.12
			var to := (grip - lsh).normalized()
			_point(sk, "LeftArm", (to - up * 0.35).normalized())
			_point(sk, "LeftForeArm", (to + side * 0.1).normalized())
		Mode.KNIFE:
			# Zamach: ręka idzie z góry-prawa w dół na skos.
			var a := clampf(swing, 0.0, 1.0)
			var dd := (d * 0.8 + up * lerpf(0.9, -0.5, a) + side * lerpf(0.6, -0.4, a)).normalized()
			_point(sk, "RightArm", dd)
			_point(sk, "RightForeArm", (dd + d * 0.6).normalized())
		Mode.ZOMBIE:
			var w := sin(_phase * 2.3) * 0.08
			_point(sk, "RightArm", (d - up * 0.15 + side * 0.15 + up * w).normalized())
			_point(sk, "RightForeArm", (d - up * 0.05 + side * 0.05).normalized())
			_point(sk, "LeftArm", (d - up * 0.2 - side * 0.15 - up * w).normalized())
			_point(sk, "LeftForeArm", (d - up * 0.1 - side * 0.05).normalized())

	_place_gun(sk)


## Broń w dłoni – liczona tu, bo dopiero teraz znamy końcową pozę ręki.
func _place_gun(sk: Skeleton3D) -> void:
	if gun == null or not is_instance_valid(gun) or not gun.visible:
		return
	var bi := sk.find_bone("RightHand")
	if bi < 0:
		return
	var g := sk.global_transform * sk.get_bone_global_pose(bi)
	var hy := g.basis.y.normalized()
	var fwd: Vector3
	if knife:
		fwd = hy if mode == Mode.KNIFE else (hy + aim_dir * 0.3).normalized()
	elif mode == Mode.NONE or weight < 0.5:
		fwd = (-hy + aim_dir * 0.9).normalized()
	else:
		fwd = aim_dir.normalized()
	var up: Vector3 = Vector3.UP if absf(fwd.y) < 0.95 else aim_dir
	gun.global_transform = Transform3D(Basis.looking_at(fwd, up), g.origin + hy * 0.07)


## Obraca kość tak, by jej oś (Y) wskazywała kierunek dir (w układzie szkieletu).
func _point(sk: Skeleton3D, bone: String, dir: Vector3) -> void:
	var bi := sk.find_bone(bone)
	if bi < 0:
		return
	var gp := sk.get_bone_global_pose(bi)
	var axis := gp.basis.y.normalized()
	var q := Quaternion(axis, dir)
	var nb := Basis(Quaternion.IDENTITY.slerp(q, weight)) * gp.basis
	sk.set_bone_global_pose(bi, Transform3D(nb, gp.origin))
