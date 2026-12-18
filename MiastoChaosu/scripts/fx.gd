extends RefCounted
## Efekty walki: krew (rozprysk, kałuże, ślady), błysk z lufy, smuga pocisku, ogień i wybuchy.
## Cząsteczki CPU (działają w przeglądarce, tryb Compatibility).

static var _mats := {}
static var _quad: QuadMesh
static var _drop: SphereMesh


static func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	if key == "pool":
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/blood_pool.gdshader")
		_mats[key] = sm
		return sm
	var m := StandardMaterial3D.new()
	match key:
		"blood":
			m.albedo_color = Color(0.38, 0.015, 0.015)
			m.roughness = 0.2
			m.metallic_specular = 0.7
			m.vertex_color_use_as_albedo = false
		"fire":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.vertex_color_use_as_albedo = true
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.albedo_texture = _soft_tex()
			m.disable_receive_shadows = true
		"smoke":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.vertex_color_use_as_albedo = true
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.albedo_texture = _soft_tex()
			m.disable_receive_shadows = true
		"flash":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_color = Color(1.0, 0.75, 0.35)
			m.albedo_texture = _soft_tex()
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		"tracer":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_color = Color(1.0, 0.85, 0.5, 0.7)
	_mats[key] = m
	return m


static var _soft: Texture2D
static func _soft_tex() -> Texture2D:
	if _soft == null:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for y in 32:
			for x in 32:
				var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a * a))
		_soft = ImageTexture.create_from_image(img)
	return _soft


## Rozprysk krwi w kierunku dir (np. kierunek pocisku).
static func blood_burst(parent: Node, pos: Vector3, dir: Vector3, amount: int = 24) -> void:
	var p := CPUParticles3D.new()
	if _drop == null:
		_drop = SphereMesh.new()
		_drop.radius = 0.018
		_drop.height = 0.036
		_drop.radial_segments = 6
		_drop.rings = 3
	p.mesh = _drop
	p.material_override = _mat("blood")
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 0.9
	p.direction = dir.normalized() + Vector3(0, 0.4, 0)
	p.spread = 35.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.8
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	_auto_free(p, 1.2)
	# Czerwona mgiełka przy trafieniu.
	var m := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	m.mesh = q
	m.material_override = _mat("smoke")
	m.one_shot = true
	m.explosiveness = 1.0
	m.amount = 6
	m.lifetime = 0.45
	m.direction = dir.normalized()
	m.spread = 40.0
	m.initial_velocity_min = 0.4
	m.initial_velocity_max = 1.4
	m.gravity = Vector3(0, -1.0, 0)
	m.scale_amount_min = 0.6
	m.scale_amount_max = 1.6
	var g := Gradient.new()
	g.set_color(0, Color(0.55, 0.02, 0.02, 0.75))
	g.set_color(1, Color(0.3, 0.0, 0.0, 0.0))
	m.color_ramp = g
	parent.add_child(m)
	m.global_position = pos
	m.emitting = true
	_auto_free(m, 0.8)


## Kałuża krwi na ziemi (rośnie, potem po długim czasie znika).
static func blood_pool(parent: Node, pos: Vector3, size: float = 1.0) -> void:
	var mi := MeshInstance3D.new()
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(1, 1)
		_quad.orientation = PlaneMesh.FACE_Y
	mi.mesh = _quad
	mi.material_override = _mat("pool")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("seed", randf() * 100.0)
	parent.add_child(mi)
	mi.global_position = pos + Vector3(0, 0.012 + randf() * 0.004, 0)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3.ONE * 0.1
	var t := mi.create_tween()
	t.tween_property(mi, "scale", Vector3.ONE * size * randf_range(1.2, 1.9), 3.0).set_ease(Tween.EASE_OUT)
	t.tween_interval(60.0)
	t.tween_property(mi, "scale", Vector3.ONE * 0.01, 4.0)
	t.tween_callback(mi.queue_free)


## Błysk z lufy + krótkie światło.
static func muzzle_flash(parent: Node, pos: Vector3, big: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * (0.55 if big else 0.35)
	mi.mesh = q
	mi.material_override = _mat("flash")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.rotation.z = randf() * TAU
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.35)
	l.light_energy = 3.0
	l.omni_range = 6.0
	mi.add_child(l)
	_auto_free(mi, 0.06)


## Smuga pocisku od a do b.
static func tracer(parent: Node, a: Vector3, b: Vector3) -> void:
	var len := a.distance_to(b)
	if len < 0.5:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.012, minf(len, 6.0))
	mi.mesh = bm
	mi.material_override = _mat("tracer")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var mid := a.lerp(b, 0.35)
	mi.global_position = mid
	mi.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT)
	_auto_free(mi, 0.05)


## Ogień (płomienie + dym). light = czy dodać migające światło. Zwraca węzeł ognia.
static func fire(parent: Node, pos: Vector3, size: float = 1.0, light: bool = true) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	var f := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.9 * size
	f.mesh = q
	f.material_override = _mat("fire")
	f.amount = 26
	f.lifetime = 0.8
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.35 * size
	f.direction = Vector3.UP
	f.spread = 12.0
	f.initial_velocity_min = 0.8 * size
	f.initial_velocity_max = 2.0 * size
	f.gravity = Vector3(0, 1.2, 0)
	f.scale_amount_min = 0.6
	f.scale_amount_max = 1.2
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.6))
	sc.add_point(Vector2(0.3, 1.0))
	sc.add_point(Vector2(1, 0.15))
	f.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 0.9))
	g.set_color(1, Color(0.6, 0.08, 0.0, 0.0))
	g.add_point(0.4, Color(1.0, 0.45, 0.08, 0.75))
	f.color_ramp = g
	root.add_child(f)
	var s := CPUParticles3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2.ONE * 1.6 * size
	s.mesh = q2
	s.material_override = _mat("smoke")
	s.amount = 14
	s.lifetime = 3.0
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	s.emission_sphere_radius = 0.3 * size
	s.direction = Vector3.UP
	s.spread = 15.0
	s.initial_velocity_min = 1.0
	s.initial_velocity_max = 2.0
	s.gravity = Vector3(0.4, 0.6, 0)
	s.position.y = 0.8 * size
	var sc2 := Curve.new()
	sc2.add_point(Vector2(0, 0.4))
	sc2.add_point(Vector2(1, 1.6))
	s.scale_amount_curve = sc2
	var g2 := Gradient.new()
	g2.set_color(0, Color(0.12, 0.11, 0.1, 0.55))
	g2.set_color(1, Color(0.2, 0.2, 0.2, 0.0))
	s.color_ramp = g2
	root.add_child(s)
	if light:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.55, 0.2)
		l.light_energy = 2.2 * size
		l.omni_range = 7.0 * size
		l.position.y = 0.6 * size
		l.set_script(preload("res://scripts/flicker.gd"))
		root.add_child(l)
	return root


## Wybuch: kula ognia, dym, mocne światło; zostawia ogień na wraku (jeśli keep_fire).
static func explosion(parent: Node, pos: Vector3, keep_fire: bool = true) -> void:
	var f := fire(parent, pos, 2.6, true)
	for c in f.get_children():
		if c is CPUParticles3D:
			(c as CPUParticles3D).amount *= 2
			(c as CPUParticles3D).initial_velocity_max *= 3.0
			(c as CPUParticles3D).spread = 70.0
		if c is OmniLight3D:
			(c as OmniLight3D).light_energy = 10.0
			(c as OmniLight3D).omni_range = 18.0
	var t := f.create_tween()
	t.tween_interval(0.5)
	t.tween_callback(func() -> void: _shrink(f))
	if keep_fire:
		fire(parent, pos + Vector3(0, 0.6, 0), 1.0, true)


static func _shrink(f: Node3D) -> void:
	for c in f.get_children():
		if c is CPUParticles3D:
			(c as CPUParticles3D).emitting = false
		if c is OmniLight3D:
			c.queue_free()
	_auto_free(f, 3.5)


static func _auto_free(n: Node, t: float) -> void:
	var tw := n.create_tween()
	tw.tween_interval(t)
	tw.tween_callback(n.queue_free)
