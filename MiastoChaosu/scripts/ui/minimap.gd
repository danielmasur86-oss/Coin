extends Control
## Minimapa rysowana wektorowo: ulice, parki, gracz, cel misji, radiowozy.

var main
var px_per_m := 0.55
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _w2m(p: Vector3, center: Vector3) -> Vector2:
	return size / 2.0 + Vector2(p.x - center.x, p.z - center.z) * px_per_m


func _draw() -> void:
	if main == null or main.city == null:
		return
	var city = main.city
	var tgt: Node3D = main.get_player_target()
	var pp := tgt.global_position
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.18, 0.1, 0.9))
	var ext: float = city.half + city.ROAD / 2.0
	var tl := _w2m(Vector3(-ext, 0, -ext), pp)
	draw_rect(Rect2(tl, Vector2(ext, ext) * 2.0 * px_per_m), Color(0.55, 0.55, 0.6))
	var bsz: float = city.BLOCK * px_per_m
	for bx in city.N:
		for by in city.N:
			var b := Vector2i(bx, by)
			var c: Vector3 = city.block_center(b)
			var col := Color(0.3, 0.55, 0.28) if city.is_park(b) else Color(0.22, 0.24, 0.3)
			var p := _w2m(c, pp) - Vector2(bsz, bsz) / 2.0
			draw_rect(Rect2(p, Vector2(bsz, bsz)), col)
	# Wejścia do budynków (kolor jak szyld: sklep, mieszkania, biuro).
	var area := Rect2(Vector2.ZERO, size)
	for d in city.doors:
		var dp := _w2m(d.pos, pp)
		if area.has_point(dp):
			draw_rect(Rect2(dp - Vector2(2.5, 2.5), Vector2(5, 5)), main.interiors.COLORS[d.kind])
	var mp: Variant = main.mission.marker_position()
	if mp != null:
		var m := _w2m(mp, pp)
		m = m.clamp(Vector2(8, 8), size - Vector2(8, 8))
		draw_circle(m, 7.0, Color(1, 0.85, 0.1))
		draw_arc(m, 7.0, 0, TAU, 16, Color.BLACK, 1.5)
	if main.zmode:
		main.zmode.draw_minimap(self, pp)
	for p in main.police:
		if is_instance_valid(p):
			var flash := fmod(_t + p.get_instance_id() % 7 * 0.1, 0.4) < 0.2
			var col := Color(1, 0.2, 0.2) if flash else Color(0.3, 0.4, 1)
			if p.mode != 3:
				col = Color(0.4, 0.5, 0.9)
			draw_circle(_w2m(p.global_position, pp).clamp(Vector2(4, 4), size - Vector2(4, 4)), 4.5, col)
	var fwd: Vector3 = -main.cam_rig.global_basis.z
	if main.player_car:
		fwd = main.player_car.global_basis.z
	var dir := Vector2(fwd.x, fwd.z).normalized()
	var c2 := size / 2.0
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([c2 + dir * 9.0, c2 - dir * 6.0 + side * 6.0, c2 - dir * 3.0, c2 - dir * 6.0 - side * 6.0]), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.9), false, 3.0)
