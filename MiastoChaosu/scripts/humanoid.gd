extends RefCounted
## Postać człowieka z prostych brył: tułów, głowa z włosami, ręce i nogi ze stawami
## (bark/łokieć, biodro/kolano), buty. Animacja chodu i biegu.


static func _mat(c: Color, rough: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0)
	c.radial_segments = 10
	c.rings = 4
	return c


static func _part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.scale = scale
	mi.visibility_range_end = 75.0
	parent.add_child(mi)
	return mi


static func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


## Buduje postać (stopy na y=0, twarz w stronę +Z). Zwraca słownik stawów do animacji.
static func build(root: Node3D, top: Color, bottom: Color, skin: Color, hair: Color, height: float = 1.78, wide: float = 1.0) -> Dictionary:
	var s := height / 1.78
	var body := Node3D.new()
	body.scale = Vector3(s * wide, s, s * wide)
	root.add_child(body)
	var top_m := _mat(top)
	var bottom_m := _mat(bottom)
	var skin_m := _mat(skin, 0.6)
	var hair_m := _mat(hair, 0.9)
	var shoe_m := _mat(Color(0.08, 0.07, 0.07), 0.5)

	# Tułów (lekko spłaszczony) i miednica.
	_part(body, _capsule(0.2, 0.62), top_m, Vector3(0, 1.22, 0), Vector3(1.15, 1.0, 0.75))
	_part(body, _capsule(0.17, 0.36), bottom_m, Vector3(0, 0.93, 0), Vector3(1.15, 1.0, 0.8))
	_part(body, _capsule(0.06, 0.14), skin_m, Vector3(0, 1.53, 0))
	var head := SphereMesh.new()
	head.radius = 0.115
	head.height = 0.25
	_part(body, head, skin_m, Vector3(0, 1.66, 0.01))
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.122
	hair_mesh.height = 0.17
	_part(body, hair_mesh, hair_m, Vector3(0, 1.72, -0.012))
	var nose := BoxMesh.new()
	nose.size = Vector3(0.03, 0.05, 0.04)
	_part(body, nose, skin_m, Vector3(0, 1.65, 0.12))

	var legs: Array[Node3D] = []
	var knees: Array[Node3D] = []
	var arms: Array[Node3D] = []
	var elbows: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var hip := _pivot(body, Vector3(0.1 * side, 0.9, 0))
		_part(hip, _capsule(0.075, 0.46), bottom_m, Vector3(0, -0.2, 0))
		var knee := _pivot(hip, Vector3(0, -0.42, 0))
		_part(knee, _capsule(0.06, 0.44), bottom_m, Vector3(0, -0.2, 0))
		var shoe := BoxMesh.new()
		shoe.size = Vector3(0.1, 0.08, 0.24)
		_part(knee, shoe, shoe_m, Vector3(0, -0.44, 0.04))
		legs.append(hip)
		knees.append(knee)
		var sh := _pivot(body, Vector3(0.27 * side, 1.43, 0))
		_part(sh, _capsule(0.055, 0.32), top_m, Vector3(0, -0.14, 0))
		var el := _pivot(sh, Vector3(0, -0.29, 0))
		_part(el, _capsule(0.045, 0.3), skin_m, Vector3(0, -0.13, 0))
		arms.append(sh)
		elbows.append(el)
	return {"body": body, "legs": legs, "knees": knees, "arms": arms, "elbows": elbows}


## phase – postęp kroku (radiany), amount 0..1 – jak szybko (0 = stoi, 1 = bieg).
static func animate(j: Dictionary, phase: float, amount: float) -> void:
	var swing := sin(phase) * (0.35 + 0.35 * amount) * minf(1.0, amount * 3.0)
	var legs: Array[Node3D] = j["legs"]
	var knees: Array[Node3D] = j["knees"]
	var arms: Array[Node3D] = j["arms"]
	var elbows: Array[Node3D] = j["elbows"]
	for i in 2:
		var sgn := 1.0 if i == 0 else -1.0
		legs[i].rotation.x = swing * sgn
		# Kolano zgina się, gdy noga idzie do przodu.
		knees[i].rotation.x = maxf(0.0, sin(phase + (0.0 if i == 0 else PI) - 0.6)) * (0.5 + 0.6 * amount) * minf(1.0, amount * 3.0)
		arms[i].rotation.x = -swing * sgn * 0.9
		arms[i].rotation.z = (0.08 + 0.04 * amount) * (-sgn)
		elbows[i].rotation.x = -(0.25 + 0.9 * amount) * minf(1.0, amount * 3.0 + 0.3)
	var body: Node3D = j["body"]
	body.position.y = absf(sin(phase)) * 0.04 * amount
	body.rotation.x = 0.12 * amount
