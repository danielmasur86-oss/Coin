extends Node3D
## Misje kurierskie: odbierz paczkę przy żółtym znaczniku i dowieź ją na czas.

enum State { PICKUP, DELIVER, PAUSE }

signal text_changed(text: String)

var city
var main
var state: State = State.PAUSE
var time_left := 0.0
var _pause := 2.0
var _marker: Node3D
var _beam_mat: StandardMaterial3D
var _t := 0.0
var completed := 0
var disabled := false     # tryb zombie ma własne zadania


func _ready() -> void:
	_marker = Node3D.new()
	add_child(_marker)
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_mat.albedo_color = Color(1.0, 0.85, 0.1, 0.35)
	var beam := CylinderMesh.new()
	beam.top_radius = 1.4
	beam.bottom_radius = 1.4
	beam.height = 40.0
	beam.cap_top = false
	beam.cap_bottom = false
	var bmi := MeshInstance3D.new()
	bmi.mesh = beam
	bmi.material_override = _beam_mat
	bmi.position.y = 20.0
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.add_child(bmi)
	var ring := TorusMesh.new()
	ring.inner_radius = 2.2
	ring.outer_radius = 2.7
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(1.0, 0.85, 0.1)
	rm.emission_enabled = true
	rm.emission = Color(1.0, 0.8, 0.1)
	rm.emission_energy_multiplier = 3.0
	var rmi := MeshInstance3D.new()
	rmi.mesh = ring
	rmi.material_override = rm
	rmi.position.y = 0.3
	_marker.add_child(rmi)
	_marker.visible = false


func marker_position() -> Variant:
	if disabled:
		return null
	if _marker.visible:
		return _marker.global_position
	return null


func fail(reason: String) -> void:
	if state == State.PAUSE:
		return
	Game.notify.emit("Misja nieudana: " + reason, Color(1, 0.4, 0.3))
	_to_pause(4.0)


func _to_pause(t: float) -> void:
	state = State.PAUSE
	_pause = t
	_marker.visible = false
	text_changed.emit("")


func _place_far(min_dist: float) -> void:
	var from: Vector3 = main.get_player_target().global_position
	var p: Vector3 = city.random_sidewalk_spot()
	for i in 30:
		if p.distance_to(from) >= min_dist:
			break
		p = city.random_sidewalk_spot()
	_marker.global_position = Vector3(p.x, city.CURB, p.z)
	_marker.visible = true


func _process(delta: float) -> void:
	if disabled:
		_marker.visible = false
		return
	_t += delta
	_beam_mat.albedo_color.a = 0.25 + 0.12 * sin(_t * 4.0)
	match state:
		State.PAUSE:
			_pause -= delta
			if _pause <= 0.0:
				state = State.PICKUP
				_place_far(60.0)
				text_changed.emit("Kurier: odbierz paczkę (żółty znacznik)")
		State.PICKUP:
			if _reached():
				var start: Vector3 = _marker.global_position
				_place_far(110.0)
				var dist := start.distance_to(_marker.global_position)
				time_left = dist / 8.0 + 15.0
				state = State.DELIVER
				Game.notify.emit("Paczka odebrana! Dowieź ją na czas.", Color(1, 0.9, 0.4))
		State.DELIVER:
			time_left -= delta
			text_changed.emit("Dostarcz paczkę: %d s" % ceili(time_left))
			if _reached():
				var reward := 150 + int(time_left) * 5
				completed += 1
				Game.add_money(reward)
				Game.notify.emit("Dostarczono! +$%d" % reward, Color(0.5, 1, 0.5))
				_to_pause(3.0)
			elif time_left <= 0.0:
				fail("koniec czasu")


func _reached() -> bool:
	var tgt: Node3D = main.get_player_target()
	var d := Vector2(tgt.global_position.x - _marker.global_position.x, tgt.global_position.z - _marker.global_position.z)
	return d.length() < (6.0 if main.player_car else 3.5)
