extends Node3D
## Pora dnia i pogoda: ruch słońca i księżyca, kolory nieba, mgła,
## latarnie zapalane o zmierzchu (prawdziwe światła przy kamerze),
## deszcz z kroplami, mokrą nawierzchnią i kałużami.


const DAY_LENGTH := 960.0          # sekund na pełną dobę (1 h gry = 40 s)
const LAMP_LIGHTS := 12            # ile latarni świeci prawdziwym światłem naraz
const START_HOUR := 16.5

var main
var env: Environment
var sky_mat: ShaderMaterial
var sky_top := Color(0.22, 0.42, 0.78)
var sky_hor := Color(0.66, 0.76, 0.88)
var _cloud_off := Vector2.ZERO
var _cover := 0.4
var sun: DirectionalLight3D
var moon: DirectionalLight3D

var hour := START_HOUR
var raining := false
var _weather_t := 0.0
var _sky_t := 0.0
var _lamp_t := 0.0
var _rain_fx: CPUParticles3D
var _lamps: Array[OmniLight3D] = []
var _rng := RandomNumberGenerator.new()
var post_mat: ShaderMaterial


func _ready() -> void:
	_rng.randomize()
	_weather_t = _rng.randf_range(90.0, 160.0)
	env = Environment.new()
	# Filtr obrazu pod HUD-em (winieta, ziarno, split toning).
	var pl := CanvasLayer.new()
	pl.layer = -5
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = preload("res://shaders/post.gdshader")
	rect.material = post_mat
	post_mat.set_meta("rect", rect)
	pl.add_child(rect)
	add_child(pl)
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.62, 0.58, 0.56)
	env.ambient_light_sky_contribution = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_sun_scatter = 0.35
	env.fog_aerial_perspective = 0.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_blur = 1.5
	sun.light_angular_distance = 0.6
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 0.95)
	moon.shadow_enabled = false
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(moon)

	for i in LAMP_LIGHTS:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.8, 0.55)
		l.omni_range = 22.0
		l.omni_attenuation = 0.9
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lamps.append(l)
	_make_rain()
	_apply(true)
	_apply_quality(Game.quality)
	Game.quality_changed.connect(_apply_quality)


## Ustawienia grafiki zależne od jakości (niska / średnia / wysoka).
func _apply_quality(ql: int) -> void:
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = [0.6, 0.8, 1.0][ql]
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X][ql]
	sun.shadow_enabled = ql > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if ql == 1 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = [40.0, 70.0, 160.0][ql]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][ql], true)
	env.glow_enabled = ql > 0
	(post_mat.get_meta("rect") as CanvasItem).visible = ql > 0


func _make_rain() -> void:
	_rain_fx = CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.55)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.8, 0.88, 0.32)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	q.material = m
	_rain_fx.mesh = q
	_rain_fx.amount = 1600
	_rain_fx.lifetime = 1.1
	_rain_fx.local_coords = false
	_rain_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_fx.emission_box_extents = Vector3(22, 0.5, 22)
	_rain_fx.direction = Vector3(0.05, -1, 0.02)
	_rain_fx.spread = 2.0
	_rain_fx.initial_velocity_min = 16.0
	_rain_fx.initial_velocity_max = 19.0
	_rain_fx.gravity = Vector3(0, -9.8, 0)
	_rain_fx.emitting = false
	_rain_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_fx)


func _process(delta: float) -> void:
	hour = fmod(hour + delta * 24.0 / DAY_LENGTH, 24.0)
	Game.hour = hour
	# Pogoda: na zmianę pogodnie i deszczowo.
	_weather_t -= delta
	if _weather_t <= 0.0:
		raining = not raining
		_weather_t = _rng.randf_range(70.0, 130.0) if raining else _rng.randf_range(140.0, 260.0)
		if raining:
			Game.notify.emit("Zaczyna padać – jezdnia będzie śliska.", Color(0.7, 0.85, 1.0))
	Game.rain = move_toward(Game.rain, 1.0 if raining else 0.0, delta / 12.0)
	# Nawierzchnia moknie szybko, a schnie powoli.
	Game.wetness = move_toward(Game.wetness, 1.0 if Game.rain > 0.3 else 0.0, delta / (25.0 if raining else 70.0))
	RenderingServer.global_shader_parameter_set("rain", Game.rain)
	RenderingServer.global_shader_parameter_set("wetness", Game.wetness)

	var cam := get_viewport().get_camera_3d()
	if cam:
		var cp := cam.global_position
		_rain_fx.global_position = Vector3(cp.x, cp.y + 13.0, cp.z) + cam.global_basis.z * -8.0
	_rain_fx.emitting = Game.rain > 0.15 and not _indoors()

	# Chmury płyną z wiatrem.
	_cloud_off += Vector2(0.004, 0.0015) * delta * (1.0 + Game.rain)
	_sky_t -= delta
	if _sky_t <= 0.0:
		_sky_t = 0.25
		_apply(false)
	_lamp_t -= delta
	if _lamp_t <= 0.0 and cam:
		_lamp_t = 0.3
		_update_lamps(cam.global_position)


## W zamkniętym wnętrzu (na dachu budynku gracz jest „w środku”, ale pod gołym niebem).
func _indoors() -> bool:
	return main != null and main.indoors and not main.interiors.outside


## Natychmiastowe przeliczenie oświetlenia (np. po wejściu do budynku).
func refresh() -> void:
	_apply(false)
	_sky_t = 0.25


func sun_elevation() -> float:
	# Słońce najwyżej (62°) w południe, wschód ok. 6:00, zachód ok. 18:00.
	return sin((hour - 6.0) / 12.0 * PI) * 62.0


func _apply(_first: bool) -> void:
	var e := sun_elevation()
	var r := Game.rain
	var dusk := smoothstep(-10.0, 2.0, e)
	var day := smoothstep(5.0, 32.0, e)
	Game.night = 1.0 - smoothstep(-8.0, 6.0, e)
	RenderingServer.global_shader_parameter_set("night", Game.night)

	var top := Color(0.012, 0.018, 0.045).lerp(Color(0.2, 0.32, 0.6), dusk).lerp(Color(0.22, 0.42, 0.78), day)
	var hor := Color(0.05, 0.06, 0.1).lerp(Color(0.95, 0.58, 0.38), dusk).lerp(Color(0.66, 0.76, 0.88), day)
	var grey := Color(0.42, 0.44, 0.47) * lerpf(0.12, 1.0, dusk)
	top = top.lerp(grey * 0.9, r * 0.85)
	hor = hor.lerp(grey, r * 0.85)
	sky_top = top
	sky_hor = hor
	# Zachmurzenie zmienia się w ciągu dnia; przy deszczu niebo jest zaciągnięte.
	_cover = clampf(0.42 + 0.2 * sin(hour * 0.7 + 1.3) + r * 0.6, 0.15, 0.97)
	var lit := Color(1.0, 0.98, 0.95).lerp(Color(1.0, 0.62, 0.42), (1.0 - day) * dusk).lerp(Color(0.65, 0.66, 0.68), r * 0.8)
	lit = lit * lerpf(0.07, 1.0, dusk)
	var shade := Color(0.5, 0.55, 0.64).lerp(Color(0.42, 0.3, 0.38), (1.0 - day) * dusk).lerp(Color(0.38, 0.4, 0.43), r) * lerpf(0.05, 0.85, dusk)
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", hor)
	sky_mat.set_shader_parameter("ground_color", hor.darkened(0.6))
	sky_mat.set_shader_parameter("cloud_lit", lit)
	sky_mat.set_shader_parameter("cloud_shade", shade)
	sky_mat.set_shader_parameter("coverage", _cover)
	sky_mat.set_shader_parameter("stars", smoothstep(0.75, 1.0, Game.night) * (1.0 - r))
	sky_mat.set_shader_parameter("cloud_offset", _cloud_off)
	sky_mat.set_shader_parameter("sun_disc", 1.0 - r)

	var az := (hour - 12.0) / 12.0 * 160.0
	sun.rotation_degrees = Vector3(-maxf(e, -5.0), -50.0 + az, 0.0)
	var sun_col := Color(1.0, 0.62, 0.38).lerp(Color(1.0, 0.86, 0.7), smoothstep(3.0, 20.0, e)).lerp(Color(1.0, 0.97, 0.92), day)
	sun.light_color = sun_col
	sun.light_energy = smoothstep(-3.0, 8.0, e) * lerpf(1.1, 1.6, day) * (1.0 - r * 0.7) * (1.0 - smoothstep(0.6, 0.95, _cover) * 0.45)
	sun.visible = sun.light_energy > 0.01
	moon.rotation_degrees = Vector3(-40.0, 120.0 + az * 0.5, 0.0)
	moon.light_energy = Game.night * 0.32 * (1.0 - r * 0.5)
	moon.visible = moon.light_energy > 0.01

	env.ambient_light_energy = lerpf(0.55, 1.0, dusk) * (1.0 - r * 0.15)
	if _indoors():
		# W środku nie świeci słońce ani księżyc, a niebo daje tylko trochę światła.
		sun.visible = false
		moon.visible = false
		env.ambient_light_energy = lerpf(0.25, 0.35, dusk)
	env.tonemap_exposure = lerpf(1.2, 1.5, Game.night)
	env.ambient_light_color = Color(0.62, 0.58, 0.56).lerp(Color(0.35, 0.42, 0.6), Game.night)
	env.fog_light_color = hor.lerp(Color(0.5, 0.52, 0.55) * lerpf(0.15, 1.0, dusk), r)
	env.fog_density = 0.0022 + r * 0.0075 + Game.night * 0.001
	env.glow_intensity = lerpf(0.7, 1.1, Game.night)
	if post_mat:
		post_mat.set_shader_parameter("night", Game.night)
		post_mat.set_shader_parameter("warmth", 1.0 - smoothstep(10.0, 35.0, e) * 0.7)
	env.glow_hdr_threshold = lerpf(1.0, 0.7, Game.night)

	if main and main.city:
		main.city.lamp_mat.emission_energy_multiplier = lerpf(0.4, 6.0, Game.night)
		if main.city.door_mat:
			main.city.door_mat.emission_energy_multiplier = lerpf(0.15, 0.7, Game.night)


func _update_lamps(cp: Vector3) -> void:
	var on: bool = Game.night > 0.15 and main != null and main.city != null
	if not on:
		for l in _lamps:
			l.visible = false
		return
	var heads: PackedVector3Array = main.city.lamp_heads
	var best: Array = []
	for p in heads:
		var d := p.distance_squared_to(cp)
		if d < 70.0 * 70.0:
			best.append([d, p])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _lamps.size():
		var l := _lamps[i]
		if i < best.size():
			l.global_position = best[i][1]
			l.light_energy = 6.5 * smoothstep(0.15, 0.6, Game.night)
			l.visible = true
		else:
			l.visible = false
