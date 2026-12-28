extends RefCounted
## What the person sees, for the picture: how far each pair of eyes looks in every direction, and a map of what was ever
## seen. The rules decide by themselves who is seen. This only draws, with the same tones and edges as body_yard/sight.gd.
##
## The game's walls are asked with rays, a part of a round in each step of its clock. Between two rays that hit different
## things a few more look for the edge. The picture goes over from one round to the next, so shadows glide.

const RAYS := 480            # directions in a round at first
const FINE := 4              # columns of the picture for each, so an edge at 20 m is right to 7 cm
const ROUND := RAYS * FINE
const EACH := 80             # of them in one step
const MOST := 48.0           # metres
const EYES := 5              # pairs, as in the shader
const KNOWN := 4.0           # points a metre on the map of what was seen
const LARGEST := 4096.0      # points
const LATE := -49            # after the game's water, before smoke and marks

var names
var body
var night := false           # whether the scene is at night. Before `setup`
var on := true               # false: everything is shown, for tries and for the closing screen
var took := 0                # microseconds of the last picture and step, for whoever measures
var rays_cast := 0

var paints: Array[ShaderMaterial] = []      # all that ask who sees what
var _all: Array[Dictionary] = []            # for each pair: {at, facing, wide, far, near, rays, since, long}
var _count := 1
var _turn := 0
var _round := {}             # the one that is being cast: {n, at, rays, next}
var _bytes := PackedByteArray()
var _image: Image
var _texture: ImageTexture
var _eyes_image: Image
var _eyes_texture: ImageTexture
var _sheet: MeshInstance3D
var _paint: ShaderMaterial
var _view: SubViewport
var _maps: Array[ColorRect] = []
var _area := Rect2()
var _fine := KNOWN
var _houses := []            # [Rect2] whose roof isn't known yet
var _roofs: Image
var _roofs_texture: ImageTexture
var _smooth := {}
var _hits := PackedVector2Array()


## Our shader files as they can be read outside of a project: what they include is put in, and what the Yard sets for all
## surfaces at once belongs to each paint here.
static func shader(lib, file: String) -> Shader:
	var s := Shader.new()
	s.code = FileAccess.get_file_as_string(lib.folder.path_join(file)).replace("#include \"sight.gdshaderinc\"",
		"#define NIGHT_BY_TORCH\n" + FileAccess.get_file_as_string(lib.folder.path_join("body_yard/shaders/sight.gdshaderinc"))).replace("global uniform", "uniform")
	return s


func setup(host: Node, lib, names_, body_, size: Array) -> void:
	names = names_
	body = body_
	_area = Rect2(size[0], size[1], size[2] - size[0], size[3] - size[1]).grow(4.0)
	for n in EYES:
		var rays := PackedFloat32Array()
		rays.resize(ROUND)
		rays.fill(20.0)
		_all.append({"at": Vector2.ZERO, "was": Vector2.ZERO, "facing": 0.0, "wide": 0.0, "far": 0.5, "near": 0.1, "rays": rays, "since": 1.0, "long": 0.1, "fresh": true})
	_bytes.resize(ROUND * EYES * 2 * 4)
	_image = Image.create_from_data(ROUND, EYES * 2, false, Image.FORMAT_RF, _bytes)
	_texture = ImageTexture.create_from_image(_image)
	_eyes_image = Image.create_empty(EYES * 2, 2, false, Image.FORMAT_RGBAF)
	_eyes_texture = ImageTexture.create_from_image(_eyes_image)
	_make_map(host, lib)
	_paint = ShaderMaterial.new()
	_paint.shader = shader(lib, "body_defilade/shade.gdshader")
	_paint.render_priority = LATE
	_paint.set_shader_parameter("shift", body.offset)
	paints.append(_paint)
	for p in paints:
		p.set_shader_parameter("sight_rays", _texture)
		p.set_shader_parameter("sight_eyes", _eyes_texture)
		p.set_shader_parameter("night_on", 1.0 if night else 0.0)
		p.set_shader_parameter("sight_area", Vector4(_area.position.x, _area.position.y, _area.size.x, _area.size.y))
	_paint.set_shader_parameter("sight_known", _view.get_texture())
	_make_roofs()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_sheet = MeshInstance3D.new()
	_sheet.mesh = quad
	_sheet.material_override = _paint
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.extra_cull_margin = 16384.0
	_sheet.custom_aabb = AABB(Vector3.ONE * -8000.0, Vector3.ONE * 16000.0)
	host.add_child(_sheet)


## What was ever seen, drawn by the graphics card and never wiped, so that it adds up.
func _make_map(host: Node, lib) -> void:
	_fine = minf(KNOWN, LARGEST / maxf(_area.size.x, _area.size.y))
	_view = SubViewport.new()
	_view.size = Vector2i((_area.size * _fine).ceil())
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	var known := shader(lib, "body_yard/shaders/known.gdshader")
	known.code = known.code.replace("#define DRAWS_KNOWN", "#define DRAWS_KNOWN\n#define EYES_ROWS %d" % (EYES * 2))
	for n in EYES:
		var sheet := ColorRect.new()
		var paint := ShaderMaterial.new()
		paint.shader = known
		paint.set_shader_parameter("eyes", n)
		paints.append(paint)
		sheet.material = paint
		sheet.visible = false
		_view.add_child(sheet)
		_maps.append(sheet)
	host.add_child(_view)


func _make_roofs() -> void:
	_roofs = Image.create_empty(maxi(1, ceili(_area.size.x * 2.0)), maxi(1, ceili(_area.size.y * 2.0)), false, Image.FORMAT_RG8)
	for h in body.houses:
		_houses.append(h[1])
		_roofs.fill_rect(_on_map(h[1]), Color(0, 1, 0))
	_roofs_texture = ImageTexture.create_from_image(_roofs)
	_paint.set_shader_parameter("roofs", _roofs_texture)


# --- In a step of the game's clock ---------------------------------------------------------------

## `eyes`: whoever sees for this player, the own person first: [{at, facing, wide, far, near}].
func cast(eyes: Array) -> void:
	var from := Time.get_ticks_usec()
	if _round.is_empty():
		_count = clampi(eyes.size(), 1, EYES)
		# the own eyes in every second round, the others take turns
		_turn += 1
		var n := 0 if _count == 1 or _turn % 2 == 0 else 1 + (_turn >> 1) % (_count - 1)
		if n >= eyes.size():
			return
		_round = {"n": n, "at": eyes[n].at, "step": 0, "far": PackedFloat32Array(), "shut": []}
		_round.far.resize(RAYS)
		for d in body.doors.values():
			if not d.open and Geometry2D.get_closest_point_to_segment(_round.at, d.from, d.to).distance_to(_round.at) < MOST:
				_round.shut.append(d)
	var space: PhysicsDirectSpaceState3D = body.game.get_world_3d().direct_space_state
	var eye: Vector3 = body.ground(_round.at, body.EYES)
	var ask := PhysicsRayQueryParameters3D.create(eye, eye, body.WALLS)
	if _round.step * EACH < RAYS:
		var first: int = _round.step * EACH
		for k in range(first, mini(first + EACH, RAYS)):
			_round.far[k] = _ray(space, ask, eye, k * FINE)
		_round.step += 1
	else:
		_edges(space, ask, eye)
	took = Time.get_ticks_usec() - from


## How far it is to the first thing in the way, in the direction of this column of the picture.
func _ray(space: PhysicsDirectSpaceState3D, ask: PhysicsRayQueryParameters3D, eye: Vector3, column: int) -> float:
	var way := Vector2.from_angle((column + 0.5) * TAU / ROUND)
	ask.to = eye + Vector3(way.x, 0, way.y) * MOST
	rays_cast += 1
	var hit := space.intersect_ray(ask)
	var far: float = MOST if hit.is_empty() else eye.distance_to(hit.position)
	for d in _round.shut:
		var at = Geometry2D.segment_intersects_segment(_round.at, _round.at + way * far, d.from, d.to)
		if at != null:
			far = _round.at.distance_to(at)
	return maxf(far, 0.05)


## The round is full: 1 / distance is a straight line along a straight wall, so between two rays on the same wall it is
## filled in. Where they hit different things, two more rays find the edge.
func _edges(space: PhysicsDirectSpaceState3D, ask: PhysicsRayQueryParameters3D, eye: Vector3) -> void:
	var e: Dictionary = _all[_round.n]
	var far: PackedFloat32Array = _round.far
	var out := PackedFloat32Array()
	out.resize(ROUND)
	_hits.clear()
	for k in RAYS:
		var a := far[k]
		var b := far[(k + 1) % RAYS]
		var i := k * FINE
		if a < MOST:
			_hits.append(_round.at + Vector2.from_angle((i + 0.5) * TAU / ROUND) * (a + 0.3))
		if absf(a - b) < 0.3 + 0.05 * minf(a, b):
			var from := 1.0 / a
			var by := (1.0 / b - from) / FINE
			out[i] = from
			out[i + 1] = from + by
			out[i + 2] = from + by * 2.0
			out[i + 3] = from + by * 3.0
			continue
		var mid := _ray(space, ask, eye, i + 2)
		out[i] = 1.0 / a
		out[i + 2] = 1.0 / mid
		if absf(mid - a) < absf(mid - b):        # the edge is behind the middle
			out[i + 1] = (out[i] + out[i + 2]) * 0.5
			out[i + 3] = 1.0 / _ray(space, ask, eye, i + 3)
		else:
			out[i + 1] = 1.0 / _ray(space, ask, eye, i + 1)
			out[i + 3] = (1.0 / mid + 1.0 / b) * 0.5
	e.was = _round.at if e.fresh or e.at.distance_to(_round.at) > 3.0 else e.at
	var old: PackedFloat32Array = out if e.fresh or e.at.distance_to(_round.at) > 3.0 else e.rays
	e.rays = out
	e.at = _round.at
	e.long = clampf(e.since, 0.04, 0.3)
	e.since = 0.0
	e.fresh = false
	_put(_round.n, out)
	_put(_round.n + EYES, old)
	_image.set_data(ROUND, EYES * 2, false, Image.FORMAT_RF, _bytes)
	_texture.update(_image)
	_look_at_houses()
	_round = {}


func _put(row: int, rays: PackedFloat32Array) -> void:
	var one := rays.to_byte_array()
	var long := ROUND * 4
	_bytes = _bytes.slice(0, row * long) + one + _bytes.slice((row + 1) * long)


func _on_map(r: Rect2) -> Rect2i:
	return Rect2i(Vector2i(((r.position - _area.position) * 2.0).floor()), Vector2i((r.size * 2.0).ceil()))


## A house is known from outside once one of its walls was looked at.
func _look_at_houses() -> void:
	var fresh := false
	for r in _houses.duplicate():
		if not may_reach(r):
			continue
		var wide: Rect2 = r.grow(0.4)
		for h in _hits:
			if wide.has_point(h) and has(h, 0.6):
				_houses.erase(r)
				fresh = true
				_roofs.fill_rect(_on_map(wide), Color(1, 1, 0))
				break
	if fresh:
		_roofs_texture.update(_roofs)


# --- In every picture ----------------------------------------------------------------------------

## `torches`: those that burn in sight: [{at, look, far}].
func frame(dt: float, eyes: Array, torches := []) -> void:
	var from := Time.get_ticks_usec()
	_sheet.visible = on
	_count = clampi(eyes.size(), 1, EYES)
	var soft := 1.0 - exp(-dt * 7.0)
	for n in EYES:
		_maps[n].visible = on and n < _count and not _all[n].fresh
		if n >= _count:
			_all[n].fresh = true
			continue
		var e: Dictionary = _all[n]
		var to: Dictionary = eyes[n]
		for k in ["wide", "far", "near"]:
			e[k] = to[k] if e.fresh else lerpf(e[k], to[k], soft)
		e.facing = to.facing
		e.since += dt
		for old in 2:
			var at: Vector2 = e.was if old == 1 else e.at
			_eyes_image.set_pixel(n + EYES * old, 0, Color(at.x, at.y, e.facing, e.wide))
			_eyes_image.set_pixel(n + EYES * old, 1, Color(maxf(e.far, 0.5) if not e.fresh else 0.0, e.near if not e.fresh else 0.0, maxf(e.far, to.get("most", 0.0)) if not e.fresh else 0.0, clampf(e.since / e.long, 0.0, 1.0)))
		var r := maxf(maxf(e.far, to.get("most", 0.0)), e.near * 1.05)
		var part := Rect2(e.at - Vector2(r, r), Vector2(r, r) * 2.0)
		_maps[n].position = (part.position - _area.position) * _fine
		_maps[n].size = part.size * _fine
		_maps[n].material.set_shader_parameter("part", Vector4(part.position.x, part.position.y, part.size.x, part.size.y))
	_eyes_texture.update(_eyes_image)
	if night:
		var beams := []
		for n in 5:
			beams.append(Vector4(torches[n].at.x, torches[n].at.y, torches[n].look, torches[n].far) if n < torches.size() else Vector4.ZERO)
		for p in paints:
			p.set_shader_parameter("torches", beams)
	var me: Dictionary = _all[0]
	_paint.set_shader_parameter("sight_me", Vector4(me.at.x, me.at.y, me.facing, me.wide))
	_paint.set_shader_parameter("sight_how", Vector4(me.far, me.near, float(_count), 0.0))
	_paint.set_shader_parameter("low", body.ground(me.at).y)
	took += Time.get_ticks_usec() - from


## Is this place in the picture's own sight? For what the rules know nothing of, such as soldiers of the battle around.
func has(p: Vector2, behind := 0.3) -> bool:
	for n in _count:
		var e: Dictionary = _all[n]
		var v: Vector2 = p - e.at
		var d := v.length()
		if e.fresh or d > e.near and (d > e.far or absf(angle_difference(v.angle(), e.facing)) > e.wide * 0.5):
			continue
		if d <= 1.0 / maxf(e.rays[int(fposmod(v.angle(), TAU) / TAU * ROUND) % ROUND], 0.001) + behind:
			return true
	return false


## Could anybody see something in there? Asked first, because it costs little.
func may_reach(r: Rect2) -> bool:
	for n in _count:
		if r.grow(_all[n].far).has_point(_all[n].at):
			return true
	return false


func let_go() -> void:
	for n in [_sheet, _view]:
		if is_instance_valid(n):
			n.queue_free()
