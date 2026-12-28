extends Node3D
## Who holds whom, to be read from above at a glance: jaws on the ground around whoever is held, one for each that holds
## them and on that one's side, and a hand above their head. The picture says who it is, see _find_grips in picture.gd.

const HOLDS := Color("#e2382b")		# the infected's edge and the jaws
const FROM := 0.74					# metres from the middle of whoever is held to the points of the jaws

var _paint: StandardMaterial3D
var _jaws: ArrayMesh
var _hand: ImageTexture
var _all: Array[MeshInstance3D] = []
var _signs: Array[Sprite3D] = []
var _time := 0.0


func setup(lib) -> void:
	_paint = StandardMaterial3D.new()
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.vertex_color_use_as_albedo = true
	_paint.albedo_color = HOLDS
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var points := PackedVector3Array()
	var spot := func(a: float, r: float) -> Vector3: return Vector3(cos(a) * r, 0, sin(a) * r)
	var steps := 14
	var half := 0.85
	for i in steps:			# the arc, thick in the middle
		var a := lerpf(-half, half, float(i) / steps)
		var b := lerpf(-half, half, float(i + 1) / steps)
		var wa := 0.14 * cos(a / half * 1.3)
		var wb := 0.14 * cos(b / half * 1.3)
		for p in [spot.call(a, FROM + 0.12), spot.call(b, FROM + 0.12), spot.call(b, FROM + 0.14 + wb), spot.call(a, FROM + 0.12), spot.call(b, FROM + 0.14 + wb), spot.call(a, FROM + 0.14 + wa)]:
			points.append(p)
	for a in [-0.55, 0.0, 0.55]:	# teeth that point at whoever is held
		for p in [spot.call(a - 0.14, FROM + 0.14), spot.call(a + 0.14, FROM + 0.14), spot.call(a, FROM - 0.14)]:
			points.append(p)
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = points
	_jaws = ArrayMesh.new()
	_jaws.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	_jaws.surface_set_material(0, _paint)
	var text := FileAccess.get_file_as_string(lib.folder.path_join("art/svg/sign-held.svg"))
	var image := Image.new()
	if text != "" and image.load_svg_from_string(text, 4.0) == OK:
		var round_ := Image.create_empty(144, 144, false, Image.FORMAT_RGBA8)
		for y in 144:
			for x in 144:
				var d := Vector2(x - 71.5, y - 71.5).length()
				round_.set_pixel(x, y, Color(HOLDS if d > 62.0 else Color(0.07, 0.08, 0.09), clampf(71.0 - d, 0.0, 1.0)))
		image.convert(Image.FORMAT_RGBA8)
		round_.blend_rect(image, Rect2i(0, 0, image.get_width(), image.get_height()), Vector2i((144 - image.get_width()) / 2, (144 - image.get_height()) / 2))
		round_.generate_mipmaps()
		_hand = ImageTexture.create_from_image(round_)


## `list`: [{"held": id, "at": Vector2, "top": Vector3, "y", "name": whether a name stands there, "by": [Vector2, ...]}]
func frame(dt: float, list: Array) -> void:
	_time += dt
	var n := 0
	for g in list:
		for at in g.by:
			if n >= _all.size():
				var m := MeshInstance3D.new()
				m.mesh = _jaws
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(m)
				_all.append(m)
			_all[n].visible = true
			_all[n].position = Vector3(g.at.x, g.y + 0.1, g.at.y)
			_all[n].rotation.y = -(at - g.at).angle()
			_all[n].scale = Vector3.ONE * (1.0 + 0.07 * sin(_time * 9.0))		# they close and open
			n += 1
	for i in range(n, _all.size()):
		_all[i].visible = false
	for i in maxi(list.size(), _signs.size()):
		if i >= _signs.size():
			var s := Sprite3D.new()
			s.texture = _hand
			s.pixel_size = 0.62 / 144.0
			s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			s.no_depth_test = true
			s.render_priority = 6
			s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			add_child(s)
			_signs.append(s)
		_signs[i].visible = i < list.size()
		if i < list.size():
			_signs[i].position = list[i].top + Vector3(0, 1.3 if list[i].name else 0.6, 0)
