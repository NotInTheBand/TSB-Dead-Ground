extends RefCounted
## What this player sees, for the picture: how far each pair of eyes looks in every direction, and a map of what was ever
## seen. The first pair is their own person's, the others belong to whoever sees for them, such as hired men.
## The surfaces ask for it in shaders/sight.gdshaderinc. The rules decide by themselves who is seen, so this only draws.

const ROUND := 1536		# directions all around. At 20 m two of them are 8 cm apart
const KNOWN := 4.0		# points a metre on the map of what was seen
const ROLL := 320.0		# on a large land the map covers only this many metres around the person. It has to hold whole STEPs
const STEP := 16.0		# and goes along in steps of so many
const COARSE := 1.0		# points a metre on a second map, of the whole land, from which a place comes back
const MOST := 5			# pairs of eyes, as in the shader
const CASTS := 3		# of them are looked through anew in one picture at the most, the own ones among them
const AROUND := 6.0		# metres one may go before the walls near by are picked out anew

var at := Vector2.ZERO
var facing := 0.0
var wide := 1.75
var far := 32.0
var near := 3.0

var night				# night.gd, or null by day

var _still: Array = []		# what never moves: [a, b]
var _own: Array = []		# of it, what the scene itself has
var _parts := {}			# block of a city -> [its walls, its doors]
var _doors := {}			# id: [a, b, open]
var _all: Array[Dictionary] = []	# for each pair: {at, facing, wide, far, near, rays, was, home, walls}, as they are drawn
var _count := 1
var _next := 1				# whose turn it is
var _cos := PackedFloat32Array()
var _sin := PackedFloat32Array()
var _image: Image
var _texture: ImageTexture
var _eyes_image: Image
var _eyes_texture: ImageTexture
var _view: SubViewport
var _sheets := []			# for each pair [sheets, paint], over the part of the map that they can reach. On a map that rolls along a
							# part can lie over the edge and go on at the other side, so there are four of each
var _rolls := false
var _here := Rect2()		# what the map covers now, if it rolls along
var _all_view: SubViewport	# the coarse map
var _all_sheets := []
var _again := []			# [sheets, paint, picture in which it was shown]: the pieces that have just come onto the map
var _size := Rect2()


func setup(scene: Dictionary, host: Node, haze: float) -> void:
	_cos.resize(ROUND)
	_sin.resize(ROUND)
	for i in ROUND:
		var a := (i + 0.5) * TAU / ROUND
		_cos[i] = cos(a)
		_sin[i] = sin(a)
	for n in MOST:
		var rays := PackedFloat32Array()
		rays.resize(ROUND)
		_all.append({"at": Vector2.ZERO, "facing": 0.0, "wide": wide, "far": 0.5, "most": 0.5, "near": 0.1, "rays": rays, "was": [], "home": Vector2.INF, "walls": [], "doors": []})
	var s: Array = scene.size
	_size = Rect2(s[0], s[1], s[2] - s[0], s[3] - s[1]).grow(4.0)
	_find_still(scene)
	_own = _still
	_image = Image.create_empty(ROUND, MOST, false, Image.FORMAT_RF)
	_texture = ImageTexture.create_from_image(_image)
	_eyes_image = Image.create_empty(MOST, 2, false, Image.FORMAT_RGBAF)
	_eyes_texture = ImageTexture.create_from_image(_eyes_image)
	RenderingServer.global_shader_parameter_set("sight_rays", _texture)
	RenderingServer.global_shader_parameter_set("sight_eyes", _eyes_texture)
	RenderingServer.global_shader_parameter_set("sight_area", Vector4(_size.position.x, _size.position.y, _size.size.x, _size.size.y))
	RenderingServer.global_shader_parameter_set("sight_how", Vector4(far, near, 1.0, haze))
	_rolls = scene.has("land") and maxf(_size.size.x, _size.size.y) > ROLL
	_view = _map(Vector2(ROLL, ROLL) * KNOWN if _rolls else _size.size * KNOWN, host)
	if _rolls:
		_all_view = _map(_size.size * COARSE, host)
		for i in 2:
			var one := _sheet(_view, load("res://dead_ground/body_yard/shaders/known_again.gdshader"), 4)
			one[1].set_shader_parameter("all", _all_view.get_texture())
			one[1].set_shader_parameter("area", Vector4(_size.position.x, _size.position.y, _size.size.x, _size.size.y))
			one.append(0)
			_again.append(one)
		RenderingServer.global_shader_parameter_set("sight_area", Vector4(0, 0, -ROLL, -ROLL))
	for n in MOST:
		_sheets.append(_sheet(_view, load("res://dead_ground/body_yard/shaders/known.gdshader"), 4 if _rolls else 1))
		_sheets[n][1].set_shader_parameter("eyes", n)
		if _rolls:
			_all_sheets.append(_sheet(_all_view, _sheets[n][1].shader, 1))
			_all_sheets[n][1].set_shader_parameter("eyes", n)
	RenderingServer.global_shader_parameter_set("sight_known", _view.get_texture())


func _map(size: Vector2, host: Node) -> SubViewport:
	var v := SubViewport.new()
	v.size = Vector2i(size.ceil())
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	v.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	host.add_child(v)
	return v


func _sheet(on: SubViewport, shader: Shader, how_many: int) -> Array:
	var paint := ShaderMaterial.new()
	paint.shader = shader
	var list := []
	for i in how_many:
		var sheet := ColorRect.new()
		sheet.material = paint
		sheet.visible = false
		on.add_child(sheet)
		list.append(sheet)
	return [list, paint]


## Lays a sheet over a piece of the world, on the map that rolls along in up to four pieces.
func _put(sheet: Array, part: Rect2) -> void:
	sheet[1].set_shader_parameter("part", Vector4(part.position.x, part.position.y, part.size.x, part.size.y))
	if not _rolls:
		_put_one(sheet[0][0], part, _size, _view)
		return
	var from := part.position.posmod(ROLL)
	for i in 4:
		_put_one(sheet[0][i], Rect2(from - Vector2(i % 2, i / 2) * ROLL, part.size), Rect2(0, 0, ROLL, ROLL), _view)


func _put_one(sheet: ColorRect, part: Rect2, area: Rect2, view: SubViewport) -> void:
	sheet.position = (part.position - area.position) / area.size * Vector2(view.size)
	sheet.size = part.size / area.size * Vector2(view.size)


## The map goes along with the person. What comes onto it takes the place of what lies farthest behind.
func _roll() -> void:
	for a in _again:
		if Engine.get_frames_drawn() > a[2]:
			for s in a[0]:
				s.visible = false
	var to := Rect2((at / STEP).round() * STEP - Vector2(ROLL, ROLL) * 0.5, Vector2(ROLL, ROLL))
	if to == _here:
		return
	for a in _again:		# the last ones aren't on the map yet: a moment more, there is room enough at the edge
		if a[0][0].visible and _here.has_point(at) and _here.grow(-STEP * 3.0).has_point(at):
			return
	var by := to.position - _here.position
	var fresh := [to]
	if _here.size.x > 0.0 and absf(by.x) < ROLL and absf(by.y) < ROLL:
		fresh = [
			Rect2(_here.end.x if by.x > 0.0 else to.position.x, to.position.y, absf(by.x), ROLL),
			Rect2(to.position.x, _here.end.y if by.y > 0.0 else to.position.y, ROLL, absf(by.y))]
	for i in fresh.size():
		if fresh[i].has_area():
			_put(_again[i], fresh[i])
			_again[i][2] = Engine.get_frames_drawn()
			for s in _again[i][0]:
				s.visible = true
	_here = to


## Other walls stand there now (body_yard/towns.gd).
func land(scene: Dictionary) -> void:
	var was := _doors
	_still = []
	_doors = {}
	_find_still(scene)
	_own = _still
	for p in _parts.values():
		_still = _still + p[0]
		for id in p[1]:
			_doors[id] = was[id]
	for id in _doors:
		if was.has(id):
			_doors[id][2] = was[id][2]
	_pick_anew()


## Switched off for pictures of the whole town.
func show_all(yes: bool, haze := 0.0) -> void:
	RenderingServer.global_shader_parameter_set("sight_how", Vector4(far, near, 0.0 if yes else float(_count), haze))


func door(id: String, open: bool) -> void:
	if _doors.has(id) and _doors[id][2] != open:
		_doors[id][2] = open
		for e in _all:
			e.was = []
		if night != null:
			night.cast_anew(_doors[id][0])


## `others`: [{at, facing, wide, far, near}] of everybody else who sees for this player.
func look(new_at: Vector2, new_facing: float, sight: Dictionary, haze: float, others := []) -> void:
	at = new_at
	facing = new_facing
	wide = sight.get("wide", wide)
	far = maxf(sight.get("far", far), 0.5)
	near = sight.get("near", near)
	_count = mini(1 + others.size(), MOST)
	var fresh := _take(0, {"at": at, "facing": facing, "wide": wide, "far": far, "near": near, "most": sight.get("most", far)})
	# the others take turns when all of them walk. Their place and their walls always go together, so nothing tears
	var left := CASTS - 1
	for i in _count - 1:
		if left == 0:
			break
		var n := 1 + (_next - 1 + i) % (_count - 1)
		if _take(n, others[n - 1]):
			fresh = true
			left -= 1
			if left == 0:
				_next = n + 1
	for n in MOST:
		for s in _sheets[n][0]:
			s.visible = n < _count
		if _rolls:
			_all_sheets[n][0][0].visible = n < _count
	if _rolls:
		_roll()
	if not fresh:
		return
	var rays := PackedByteArray()
	for n in MOST:
		var e: Dictionary = _all[n]
		rays.append_array(e.rays.to_byte_array())
		_eyes_image.set_pixel(n, 0, Color(e.at.x, e.at.y, e.facing, e.wide))
		_eyes_image.set_pixel(n, 1, Color(e.far, e.near, e.most, 0.0))
	_image.set_data(ROUND, MOST, false, Image.FORMAT_RF, rays)
	_texture.update(_image)
	_eyes_texture.update(_eyes_image)
	RenderingServer.global_shader_parameter_set("sight_me", Vector4(at.x, at.y, facing, wide))
	RenderingServer.global_shader_parameter_set("sight_how", Vector4(far, near, float(_count), haze))


func _take(n: int, from: Dictionary) -> bool:
	var e: Dictionary = _all[n]
	var now := [from.at, from.facing, from.wide, from.far, from.near, from.get("most", from.far)]
	if now == e.was:
		return false
	e.was = now
	e.at = from.at
	e.facing = from.facing
	e.wide = from.wide
	e.far = maxf(from.far, 0.5)
	e.near = from.near
	e.most = maxf(e.far, from.get("most", 0.0))		# how far what lies in light is seen
	cast(e)
	var r := maxf(e.most, e.near * 1.05)
	var part := Rect2(e.at - Vector2(r, r), Vector2(r, r) * 2.0)
	_put(_sheets[n], part)
	if _rolls:
		_all_sheets[n][1].set_shader_parameter("part", Vector4(part.position.x, part.position.y, part.size.x, part.size.y))
		_put_one(_all_sheets[n][0][0], part, _size, _all_view)
	return true


## Is this place in the picture's own sight? For things that only the picture knows, such as roofs.
func has(p: Vector2, behind := 0.3) -> bool:
	for n in _count:
		var e: Dictionary = _all[n]
		var v: Vector2 = p - e.at
		var d := v.length()
		if d > e.near and (d > e.far and (d > e.most or night == null or not night.is_lit(p)) or absf(angle_difference(v.angle(), e.facing)) > e.wide * 0.5):
			continue
		var i := int(fposmod(v.angle(), TAU) / TAU * ROUND) % ROUND
		if d <= 1.0 / maxf(e.rays[i], 0.001) + behind:
			return true
	return false


## The rays of one's own eyes, for the torch in the same hand.
func own_rays() -> PackedFloat32Array:
	return _all[0].rays


## Could anybody see something in there? Asked first, because it costs little.
func may_reach(r: Rect2) -> bool:
	for n in _count:
		if r.grow(_all[n].most).has_point(_all[n].at):
			return true
	return false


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


## Blocks of a city come and go (streets.gd).
func wake(id: String, part: Dictionary) -> void:
	var before := _still
	_still = []
	_find_still(part)
	_parts[id] = [_still, part.get("doors", []).map(func(d): return d.id)]
	_still = before + _parts[id][0]
	_pick_anew()


func sleep(id: String) -> void:
	for d in _parts[id][1]:
		_doors.erase(d)
	_parts.erase(id)
	_still = _own
	for p in _parts.values():
		_still = _still + p[0]
	_pick_anew()


func _pick_anew() -> void:
	for e in _all:
		e.home = Vector2.INF
		e.was = []


func _box(r: Rect2) -> void:
	var e := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		_still.append([e[i], e[(i + 1) % 4]])


func _v(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


## Each wall is laid over the directions it covers. 1 / distance along a straight wall is a plain sum of sine and
## cosine, so the card can fill in between two directions without steps.
func cast(e: Dictionary) -> void:
	var from: Vector2 = e.at
	if from.distance_to(e.home) > AROUND or e.get("home_far", 0.0) < e.most:
		e.home = from
		e.home_far = e.most + 2.0
		e.walls = _still.filter(func(s): return Geometry2D.get_closest_point_to_segment(from, s[0], s[1]).distance_to(from) < e.home_far + AROUND)
		e.doors = _doors.values().filter(func(d): return d[0].distance_to(from) < e.home_far + AROUND + 4.0)
	var rays: PackedFloat32Array = e.rays
	rays.fill(1.0 / 60.0)
	for s in e.walls:
		_lay(rays, e, s[0] - from, s[1] - from)
	for d in e.doors:
		if not d[2]:
			_lay(rays, e, d[0] - from, d[1] - from)


func _lay(rays: PackedFloat32Array, e: Dictionary, a: Vector2, b: Vector2) -> void:
	var line := b - a
	var n := Vector2(-line.y, line.x)
	var l := n.length()
	if l < 0.01:
		return
	n /= l
	var off := n.dot(a)
	if absf(off) > e.most:
		return
	var t := clampf(-a.dot(line) / (l * l), 0.0, 1.0)
	var close := (a + line * t).length()
	if close > e.most:
		return
	if absf(off) < 0.01:
		off = 0.01 if off >= 0.0 else -0.01
	var from := a.angle()
	var span := angle_difference(from, b.angle())
	if span < 0.0:
		from = b.angle()
		span = -span
	# outside of the cone only what is within the near circle counts
	if close > e.near:
		var into := angle_difference(e.facing - e.wide * 0.5 - 0.1, from)
		var open: float = e.wide + 0.2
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
		if inv > rays[k]:
			rays[k] = minf(inv, 20.0)


func let_go() -> void:
	for v in [_view, _all_view]:
		if is_instance_valid(v):
			v.queue_free()
