extends Control
## Gwiazdki poszukiwania (rysowane wektorowo – bez fontów z emoji).

var level := 0
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	level = Game.wanted
	queue_redraw()


func _star(c: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var r := r_out if i % 2 == 0 else r_in
		var a := -PI / 2.0 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


func _draw() -> void:
	var flash := Game.is_seen() and fmod(_t, 0.5) < 0.25
	for i in Game.MAX_WANTED:
		var c := Vector2(size.x - (Game.MAX_WANTED - i) * 34.0 + 14.0, size.y / 2.0)
		var pts := _star(c, 14.0, 6.0)
		var col := Color(0.25, 0.25, 0.25, 0.55)
		if i < level:
			col = Color(0.75, 0.85, 1.0) if flash else Color(1.0, 0.85, 0.2)
		draw_colored_polygon(pts, col)
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, Color(0, 0, 0, 0.8), 2.0, true)
