extends MultiMeshInstance3D
## Ślady opon na asfalcie: pula odcinków (bufor cykliczny) w jednym MultiMesh.
## Najstarsze ślady są nadpisywane przez nowe.

const MAX_SEGMENTS := 900
const WIDTH := 0.24

var _next := 0


func _ready() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	mm.mesh = pm
	mm.instance_count = MAX_SEGMENTS
	mm.visible_instance_count = 0
	multimesh = mm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.02, 0.02, 0.02, 1.0)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.9
	m.render_priority = 1
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Ślady są w układzie świata, więc granice muszą obejmować całe miasto.
	custom_aabb = AABB(Vector3(-400, -5, -400), Vector3(800, 20, 800))


func add_segment(a: Vector3, b: Vector3, alpha: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.05:
		return
	var z := d / length
	var x := Vector3.UP.cross(z).normalized()
	var bs := Basis(x * WIDTH, Vector3.UP, z * (length + 0.05))
	multimesh.set_instance_transform(_next, Transform3D(bs, (a + b) * 0.5))
	multimesh.set_instance_color(_next, Color(0.03, 0.03, 0.03, alpha))
	_next = (_next + 1) % MAX_SEGMENTS
	multimesh.visible_instance_count = maxi(multimesh.visible_instance_count, _next if _next > 0 else MAX_SEGMENTS)
