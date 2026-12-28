extends MultiMeshInstance3D
## Tracks in the snow, as the news `tracks` tell them. All of them are one thing to draw, and they fade by themselves in the
## shader, so a track costs something only in the moment when it is told.
##   setup(high)   told(news, clock)

const MOST := 3072			# a few more than the rules keep (`snow.most`), so that a new number never meets an old one that counts
const WHAT := {"steps": 0.0, "car": 2.0, "drag": 3.0}
const SIZE := {"steps": Vector2(1.1, 1.0), "car": Vector2(3.0, 2.2), "drag": Vector2(1.1, 1.0)}

var _until := 0				# places in use


func setup(high: float) -> void:
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE
	sheet.material = ShaderMaterial.new()
	sheet.material.shader = load("res://dead_ground/body_yard/shaders/tracks.gdshader")
	sheet.material.render_priority = -10		# below stains and rings, above unsharp.gdshader
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = sheet
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	position.y = high
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2000, -1, -2000), Vector3(4000, 2, 4000))		# or it would be worked out anew with each print


## `now`: what the shaders have as `clock`.
func told(news: Dictionary, now: float) -> void:
	if news.get("all", false):
		_until = 0
		for i in MOST:
			multimesh.set_instance_custom_data(i, Color(0, 0, 1, 0))
	for p in news.points:
		var i := posmod(int(p[0]), MOST)
		var what: String = p[4]
		var size: Vector2 = SIZE.get(what, SIZE.steps)
		var lasts := maxf(p[6], 1.0)
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -float(p[3])).scaled_local(Vector3(size.x, 1, size.y)), Vector3(p[1], 0, p[2]) - _half(what, p[3])))
		multimesh.set_instance_custom_data(i, Color(1.0 if p[7] == "limps" else WHAT.get(what, 0.0), now + p[5] * lasts, lasts, 1.0 if p[7] != "" else 0.0))
		_until = maxi(_until, i + 1)
	multimesh.visible_instance_count = _until


## The rules name the end of each piece of the way.
func _half(what: String, way: float) -> Vector3:
	var v: Vector2 = Vector2.from_angle(way) * SIZE.get(what, SIZE.steps).x * 0.5
	return Vector3(v.x, 0, v.y)
