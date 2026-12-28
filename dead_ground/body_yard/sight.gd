extends RefCounted
## What the person sees, for the picture: how far the look goes in every direction, and a map of what was ever seen.
## The surfaces ask for it in shaders/sight.gdshaderinc. The rules decide by themselves who is seen, so this only draws.

const ROUND := 1536		# directions all around. At 20 m two of them are 8 cm apart
const KNOWN := 4.0		# points a metre on the map of what was seen

var at := Vector2.ZERO
var facing := 0.0
var wide := 1.75
var far := 32.0
var near := 3.0

var _still: Array = []		# what never moves: [a, b]
var _doors := {}			# id: [a, b, open]
var _rays := PackedFloat32Array()
var _cos := PackedFloat32Array()
var _sin := PackedFloat32Array()
var _image: Image
var _texture: ImageTexture
var _view: SubViewport
var _wipe := 2
var _was := []
var _size := Rect2()


func setup(scene: Dictionary, host: Node, haze: float) -> void:
	_rays.resize(ROUND)
	_cos.resize(ROUND)
	_sin.resize(ROUND)
	for i in ROUND:
		var a := (i + 0.5) * TAU / ROUND
		_cos[i] = cos(a)
		_sin[i] = sin(a)
	var s: Array = scene.size
	_size = Rect2(s[0], s[1], s[2] - s[0], s[3] - s[1]).grow(4.0)
	_find_still(scene)
	_image = Image.create_empty(ROUND, 1, false, Image.FORMAT_RF)
	_texture = ImageTexture.create_from_image(_image)
	RenderingServer.global_shader_parameter_set("sight_rays", _texture)
	RenderingServer.global_shader_parameter_set("sight_area", Vector4(_size.position.x, _size.position.y, _size.size.x, _size.size.y))
	RenderingServer.global_shader_parameter_set("sight_how", Vector4(far, near, 1.0, haze))
	_view = SubViewport.new()
	_view.size = Vector2i((_size.size * KNOWN).ceil())
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	var all := ColorRect.new()
	all.size = _view.size
	var paint := ShaderMaterial.new()
	paint.shader = load("res://dead_ground/body_yard/shaders/known.gdshader")
	all.material = paint
	_view.add_child(all)
	host.add_child(_view)
	RenderingServer.global_shader_parameter_set("sight_known", _view.get_texture())


## Switched off for pictures of the whole town.
func show_all(yes: bool, haze := 0.0) -> void:
	RenderingServer.global_shader_parameter_set("sight_how", Vector4(far, near, 0.0 if yes else 1.0, haze))


func door(id: String, open: bool) -> void:
	if _doors.has(id) and _doors[id][2] != open:
		_doors[id][2] = open
		_was = []


func look(new_at: Vector2, new_facing: float, sight: Dictionary, haze: float) -> void:
	at = new_at
	facing = new_facing
	wide = sight.get("wide", wide)
	far = maxf(sight.get("far", far), 0.5)
	near = sight.get("near", near)
	var now := [at, facing, wide, far, near]
	if now == _was:
		return
	_was = now
	_cast()
	_image.set_data(ROUND, 1, false, Image.FORMAT_RF, _rays.to_byte_array())
	_texture.update(_image)
	RenderingServer.global_shader_parameter_set("sight_me", Vector4(at.x, at.y, facing, wide))
	RenderingServer.global_shader_parameter_set("sight_how", Vector4(far, near, 1.0, haze))


## Is this place in the picture's own sight? For things that only the picture knows, such as roofs.
func has(p: Vector2, behind := 0.3) -> bool:
	var v := p - at
	var d := v.length()
	if d > near and (d > far or absf(angle_difference(v.angle(), facing)) > wide * 0.5):
		return false
	var i := int(fposmod(v.angle(), TAU) / TAU * ROUND) % ROUND
	return d <= 1.0 / maxf(_rays[i], 0.001) + behind


func _find_still(scene: Dictionary) -> void:
	for w in scene.get("walls", []):
		if w.get("hides", true):
			_still.append([_v(w.from), _v(w.to)])
	for b in scene.get("buildings", []):
		if not b.get("enter", false):
			_box(Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]))
	for p in scene.get("props", []):
		if p.get("blocks", "none") == "both":
			var half := _v(p.get("size", [1, 1])) * 0.5
			var turn: float = p.get("turn", 0.0)
			var c := _v(p.at)
			var e := [c + Vector2(-half.x, -half.y).rotated(turn), c + Vector2(half.x, -half.y).rotated(turn),
				c + Vector2(half.x, half.y).rotated(turn), c + Vector2(-half.x, half.y).rotated(turn)]
			for i in 4:
				_still.append([e[i], e[(i + 1) % 4]])
	for d in scene.get("doors", []).filter(func(x): return x.get("hides", true)):
		_doors[d.id] = [_v(d.from), _v(d.to), d.get("open", false)]


func _box(r: Rect2) -> void:
	var e := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		_still.append([e[i], e[(i + 1) % 4]])


func _v(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


## Each wall is laid over the directions it covers. 1 / distance along a straight wall is a plain sum of sine and
## cosine, so the card can fill in between two directions without steps.
func _cast() -> void:
	_rays.fill(1.0 / 60.0)
	for s in _still:
		_lay(s[0] - at, s[1] - at)
	for id in _doors:
		if not _doors[id][2]:
			_lay(_doors[id][0] - at, _doors[id][1] - at)


func _lay(a: Vector2, b: Vector2) -> void:
	var line := b - a
	var n := Vector2(-line.y, line.x)
	var l := n.length()
	if l < 0.01:
		return
	n /= l
	var off := n.dot(a)
	if absf(off) > far:
		return
	var t := clampf(-a.dot(line) / (l * l), 0.0, 1.0)
	var close := (a + line * t).length()
	if close > far:
		return
	if absf(off) < 0.01:
		off = 0.01 if off >= 0.0 else -0.01
	var from := a.angle()
	var span := angle_difference(from, b.angle())
	if span < 0.0:
		from = b.angle()
		span = -span
	# outside of the cone only what is within the near circle counts
	if close > near:
		var into := angle_difference(facing - wide * 0.5 - 0.1, from)
		var open := wide + 0.2
		if into < 0.0:
			into += TAU
		if into > open:
			var skip := TAU - into
			if skip >= span:
				return
			from += skip
			span = minf(span - skip, open)
		elif into + span > open:
			span = open - into
	var first := floori(from / TAU * ROUND)
	var last := ceili((from + span) / TAU * ROUND)
	var x := n.x / off
	var y := n.y / off
	for i in range(first, last + 1):
		var k := posmod(i, ROUND)
		var inv := x * _cos[k] + y * _sin[k]
		if inv > _rays[k]:
			_rays[k] = minf(inv, 20.0)


func let_go() -> void:
	if is_instance_valid(_view):
		_view.queue_free()
