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
const LAND := 1000.0         # metres. A wider scene has maps that go along
const WINDOW := 256.0        # metres of them then
const STEP := 64.0
const LATE := -49            # after the game's water, before smoke and marks

var names
var body
var night := false           # whether the scene is at night. Before `setup`
var on := true               # false: everything is shown, for tries and before the first step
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
var _moves := false          # the maps go along, because the land is too large for one
var _other: SubViewport      # the one that isn't drawn on then
var _job := -1               # the roofs are being drawn on another core, into `_drawn`
var _drawn := {}
var _due := false            # they have to be drawn anew
var _known_houses := {}      # Rect2 of those whose roof is known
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
		FileAccess.get_file_as_string(lib.folder.path_join("body_yard/shaders/sight.gdshaderinc"))).replace("global uniform", "uniform")
	return s


func setup(host: Node, lib, names_, body_, size: Array) -> void:
	names = names_
	body = body_
	_area = Rect2(size[0], size[1], size[2] - size[0], size[3] - size[1]).grow(4.0)
	_moves = maxf(_area.size.x, _area.size.y) > LAND
	if _moves:
		_area = _window(Vector2.ZERO)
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
	if _moves:
		_other = SubViewport.new()
		_other.size = _view.size
		_other.disable_3d = true
		host.add_child(_other)


func _window(around: Vector2) -> Rect2:
	return Rect2((around / STEP).round() * STEP - Vector2.ONE * WINDOW / 2.0, Vector2.ONE * WINDOW)


## The map goes along with one's own person: a second sheet with the first one drawn on it where it belongs, by turns, as in the
## Yard. What is farther away is forgotten. The roofs for there are drawn first, on another core.
func _go_along(at: Vector2) -> void:
	if _job >= 0:
		if WorkerThreadPool.is_task_completed(_job):
			WorkerThreadPool.wait_for_task_completion(_job)
			_job = -1
			if _drawn.area != _area:
				_move_to(_drawn.area)
			_take_roofs(_drawn.image)
		return
	var to := _window(at)
	if absf(at.x - _area.get_center().x) < STEP * 0.75 and absf(at.y - _area.get_center().y) < STEP * 0.75:
		to = _area
	if to != _area or _due:
		_due = false
		_drawn = {"area": to}
		_job = WorkerThreadPool.add_task(_draw_on.bind(_drawn, body.houses.map(func(h): return h[1]), _known_houses.duplicate(), body.walls))


static func _draw_on(out: Dictionary, houses: Array, known: Dictionary, walls: Array) -> void:
	out.image = _drawn_roofs(out.area, houses, known, walls)


func _move_to(to: Rect2) -> void:
	var old := _view
	_view = _other
	_other = old
	_view.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var before := TextureRect.new()
	before.texture = old.get_texture()
	before.position = (_area.position - to.position) * _fine
	_view.add_child(before)
	_area = to
	for sheet in _maps:
		old.remove_child(sheet)
		_view.add_child(sheet)
	for p in paints:
		p.set_shader_parameter("sight_area", Vector4(_area.position.x, _area.position.y, _area.size.x, _area.size.y))
	_paint.set_shader_parameter("sight_known", _view.get_texture())
	old.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_wipe(before)


func _wipe(before: TextureRect) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw        # it is on the new sheet now, which is never wiped
	if is_instance_valid(before):
		before.queue_free()


## Other houses stand there now. Only in a land.
func places_changed() -> void:
	var there := {}
	for h in body.houses:
		there[h[1]] = true
	for r in _known_houses.keys():
		if not there.has(r):
			_known_houses.erase(r)
	_due = true


func _make_roofs() -> void:
	_take_roofs(_drawn_roofs(_area, body.houses.map(func(h): return h[1]), {}, body.walls))


func _take_roofs(image: Image) -> void:
	_roofs = image
	_houses = []
	for h in body.houses:
		if _known_houses.has(h[1]):
			_roofs.fill_rect(_on_map(h[1].grow(0.4)), Color(1, 1, 1))
		elif _area.intersects(h[1]):
			_houses.append(h[1])
	if _roofs_texture != null and Vector2i(_roofs_texture.get_size()) == _roofs.get_size():
		_roofs_texture.update(_roofs)
		return
	_roofs_texture = ImageTexture.create_from_image(_roofs)
	_paint.set_shader_parameter("roofs", _roofs_texture)


static func _drawn_roofs(area: Rect2, houses: Array, known: Dictionary, walls: Array) -> Image:
	var out := Image.create_empty(maxi(1, ceili(area.size.x * 2.0)), maxi(1, ceili(area.size.y * 2.0)), false, Image.FORMAT_RGB8)
	for r in houses:
		if area.intersects(r) and not known.has(r):
			out.fill_rect(Rect2i(Vector2i(((r.position - area.position) * 2.0).floor()), Vector2i((r.size * 2.0).ceil())), Color(0, 1, 0))
	for w in walls:          # they hide what is behind them, too, also where no house is
		if not area.intersects(Rect2(w[0], Vector2.ZERO).expand(w[1]).grow(0.5)):
			continue
		var parts := maxi(1, ceili(w[0].distance_to(w[1]) * 2.0))
		for i in parts + 1:
			var p: Vector2 = w[0].lerp(w[1], float(i) / parts)
			for beside in [Vector2(-0.3, -0.3), Vector2(0.3, -0.3), Vector2(-0.3, 0.3), Vector2(0.3, 0.3)]:
				var on_map := Vector2i(((p + beside - area.position) * 2.0).floor())
				if Rect2i(Vector2i.ZERO, out.get_size()).has_point(on_map):
					var c := out.get_pixelv(on_map)
					out.set_pixelv(on_map, Color(c.r, c.g, 1))
	return out


# --- In a step of the game's clock ---------------------------------------------------------------

## `eyes`: whoever sees for this player, the own person first: [{at, facing, wide, far, near}].
func has_eyes() -> bool:
	return not _all[0].fresh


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
	var ask := PhysicsRayQueryParameters3D.create(eye, eye, body.WALLS | body.SCREENS)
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
	_hits.clear()
	var out := _filled(space, ask, eye, _round.far)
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


func _filled(space: PhysicsDirectSpaceState3D, ask: PhysicsRayQueryParameters3D, eye: Vector3, far: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(ROUND)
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
	return out


## For body_yard/night.gd, which has a map of light for all that ask who sees what.
func share(what: String, value: Variant) -> void:
	for p in paints:
		p.set_shader_parameter(what, value)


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
				_known_houses[r] = true
				fresh = true
				_roofs.fill_rect(_on_map(wide), Color(1, 1, 1))
				break
	if fresh:
		_roofs_texture.update(_roofs)


# --- In every picture ----------------------------------------------------------------------------

func frame(dt: float, eyes: Array) -> void:
	var from := Time.get_ticks_usec()
	_sheet.visible = on
	if _moves and not eyes.is_empty():
		_go_along(eyes[0].at)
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
	var me: Dictionary = _all[0]
	_paint.set_shader_parameter("sight_me", Vector4(me.at.x, me.at.y, me.facing, me.wide))
	_paint.set_shader_parameter("sight_how", Vector4(me.far, me.near, float(_count), 0.0))
	_paint.set_shader_parameter("low", body.ground(me.at).y)
	took += Time.get_ticks_usec() - from


## The rays of one's own eyes, for the torch in the same hand.
func own_rays() -> PackedFloat32Array:
	return _all[0].rays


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
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	for n in [_sheet, _view, _other]:
		if is_instance_valid(n):
			n.queue_free()
