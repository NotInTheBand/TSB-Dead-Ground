extends RefCounted
## The light of the night, for the picture: a map, from above, of all the light that falls on the ground around the camera.
## Torches, headlights, lamps and fires are drawn onto it with the shadows of walls, and every surface asks there
## (night_light in shaders/sight.gdshaderinc). Only for scenes with "light": {"night": true}, and only what the view says.
## The numbers are those of the rules (rules/light.gd), so what looks lit is what one can see from far away.

const AREA := 112.0			# metres of the map, each way
const FINE := 4.0			# points for each metre
const MOST := 20			# lights on the map at a time, the nearest ones
const CASTS := 2			# of them get their shadows anew in one picture, those in one's own hand not counted
const FLASH := 11.0			# metres that a shot lights up
const DIES := 1.1			# seconds until lamps are out once their current is gone
const LOOK := {				# colour, how bright
	"torch": [Color(1.0, 0.86, 0.6), 1.45], "beam": [Color(1.0, 0.86, 0.6), 1.5], "lamp": [Color(1.0, 0.77, 0.45), 1.3],
	"flood": [Color(0.95, 0.95, 0.9), 1.1], "window": [Color(1.0, 0.72, 0.38), 0.85], "lantern": [Color(1.0, 0.7, 0.36), 0.9],
	"candle": [Color(1.0, 0.65, 0.32), 0.7], "fire": [Color(1.0, 0.56, 0.24), 1.0], "flash": [Color(1.0, 0.84, 0.55), 1.5]}

static var library			# lib.gd, which puts itself here
var numbers := {}

var share := Callable()		# (name, value): who gets the map of light, if not all surfaces at once
var panes := {}				# id of a light -> its window's bright panes (town.gd)

var _sight
var _still := []			# the scene's own lights, as in its data
var _seats := {}			# id of a light -> its row
var _all := {}				# id -> {at, reach, look, wide, kind, rays, was}
var _view: SubViewport
var _sheets: Array[ColorRect] = []
var _image: Image
var _texture: ImageTexture
var _rays := []				# a row of bytes for each seat
var _bulbs := {}			# id -> what shines there
var _glows := {}			# colour -> its paint
var _power := {}			# what lamps hang on -> 1 with current, 0 without, and a moment in between
var _corner := Vector2.INF
var _time := 0.0
var _next := 0
var _mine := ""			# whose eyes these are


func setup(host: Node3D, scene: Dictionary, sight, K, new_numbers: Dictionary) -> void:
	numbers = new_numbers
	_sight = sight
	_still = scene.get("lights", [])
	var n: int = sight.ROUND
	_image = Image.create_empty(n, MOST, false, Image.FORMAT_RF)
	_texture = ImageTexture.create_from_image(_image)
	_view = SubViewport.new()
	_view.size = Vector2i.ONE * int(AREA * FINE)
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var under := ColorRect.new()
	under.color = Color.BLACK
	under.size = _view.size
	_view.add_child(under)
	var empty := PackedByteArray()
	empty.resize(n * 4)
	for i in MOST:
		var sheet := ColorRect.new()
		var paint := ShaderMaterial.new()
		paint.shader = library.of("body_yard/shaders").of("light")
		paint.set_shader_parameter("rays", _texture)
		paint.set_shader_parameter("row", (i + 0.5) / MOST)
		sheet.material = paint
		sheet.visible = false
		_view.add_child(sheet)
		_sheets.append(sheet)
		_rays.append(empty)
	host.add_child(_view)
	_tell("night_map", _view.get_texture())
	_tell("night_on", 1.0)
	for l in _still:
		_bulb(host, l, K)


## Other lights are there now (body_yard/towns.gd).
func land(host: Node3D, scene: Dictionary, K) -> void:
	_still = scene.get("lights", [])
	var here := {}
	for l in _still:
		here[l.id] = true
		if not _bulbs.has(l.id):
			_bulb(host, l, K)
	for id in _bulbs.keys():
		if not here.has(id):
			_bulbs[id].queue_free()
			_bulbs.erase(id)
	for l in _all.values():		# their shadows anew, there are other walls
		l.home = Vector2.INF
		l.was = Vector2.INF


func _tell(what: String, value: Variant) -> void:
	if share.is_valid():
		share.call(what, value)
	else:
		RenderingServer.global_shader_parameter_set(what, value)


## What shines itself: a bulb, and a soft glow around it.
func _bulb(host: Node3D, l: Dictionary, K) -> void:
	var c: Color = LOOK.get(l.kind, LOOK.lamp)[0]
	var node := Node3D.new()
	node.position = Vector3(l.at[0], float(l.get("high", 1.0)), l.at[1])
	host.add_child(node)
	if l.kind in ["lamp", "flood", "lantern"]:
		var k = K.new()
		k.box(K.GLOW, Vector3.ZERO, Vector3(0.42, 0.12, 0.24) if l.kind != "lantern" else Vector3(0.14, 0.2, 0.14), c)
		k.build(node, {"reach": -1.0, "glow": 1.5}).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2.ONE * (3.4 if l.kind in ["lamp", "flood"] else 1.8)
	var m := MeshInstance3D.new()
	m.mesh = q
	m.material_override = _glow(c)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(m)
	_bulbs[l.id] = node


## One for each colour, and kept: the last one that goes would take the engine's shader with it, and making that anew stops the picture.
func _glow(c: Color) -> StandardMaterial3D:
	if _glows.has(c):
		return _glows[c]
	var soft := Gradient.new()
	soft.offsets = [0.0, 0.25, 1.0]
	soft.colors = [Color(c, 0.55), Color(c, 0.16), Color(c, 0.0)]
	var round_it := GradientTexture2D.new()
	round_it.gradient = soft
	round_it.fill = GradientTexture2D.FILL_RADIAL
	round_it.fill_from = Vector2(0.5, 0.5)
	round_it.fill_to = Vector2(1.0, 0.5)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.albedo_texture = round_it
	_glows[c] = paint
	return paint


## `view`: what this player gets. `carried`: torches and headlights where the picture shows them now: [{id, kind, at, look}].
func frame(dt: float, focus: Vector2, view: Dictionary, carried: Array) -> void:
	_time += dt
	var corner := (focus - Vector2.ONE * AREA * 0.5).snapped(Vector2.ONE * 2.0)
	if corner != _corner:
		_corner = corner
		_tell("night_area", Vector4(corner.x, corner.y, AREA, AREA))
	var dark: Array = view.get("dark", [])
	var out: Array = view.me.get("lamps_out", [])
	var now := []
	for l in _still:
		var from: String = l.get("from", "")
		if from != "" and not _power.has(from):
			_power[from] = 0.0 if dark.has(from) else 1.0
	for from in _power:
		_power[from] = move_toward(_power[from], 0.0 if dark.has(from) else 1.0, dt / DIES)
	for l in _still:
		var power: float = _power.get(l.get("from", ""), 1.0)
		if power > 0.0 and power < 1.0:		# it stutters before it goes out, and before it burns
			power *= 0.25 + 0.75 * roundf(0.5 + 0.5 * sin(_time * 31.0) * sin(_time * 13.0 + 1.0))
		var on: bool = power > 0.0 and not out.has(l.get("house", ""))
		_bulbs[l.id].visible = on and power > 0.4
		if panes.has(l.id):
			panes[l.id].visible = _bulbs[l.id].visible
		if on:
			var at := Vector2(l.at[0], l.at[1])
			if at.distance_to(focus) < AREA * 0.6 + float(l.reach):
				now.append({"id": l.id, "kind": l.kind, "at": at, "reach": float(l.reach), "look": 0.0, "wide": 7.0, "power": power, "off": at.distance_to(focus)})
	for c in carried:
		if c.kind == "flash":		# gone before anybody could work out its shadows
			now.append({"id": c.id, "kind": "flash", "at": c.at, "look": 0.0, "reach": FLASH, "wide": 7.0, "power": c.power, "off": c.at.distance_to(focus) - 40.0})
			continue
		var beam: bool = c.kind == "beam"
		now.append({"id": c.id, "kind": c.kind, "at": c.at, "look": c.look, "reach": float(numbers.headlights if beam else numbers.torch),
			"wide": deg_to_rad(numbers.headlights_wide if beam else numbers.torch_wide), "power": 1.0, "off": c.at.distance_to(focus) - 40.0})
	now.sort_custom(func(a, b): return a.off < b.off)
	now.resize(mini(now.size(), MOST))
	_mine = view.me.id
	_seat(now)
	_draw()


func _seat(now: Array) -> void:
	var stays := {}
	for l in now:
		stays[l.id] = true
	for id in _seats.keys():
		if not stays.has(id):
			_seats.erase(id)
			_all.erase(id)
	var free := range(MOST).filter(func(i): return not _seats.values().has(i))
	for l in now:
		if not _seats.has(l.id):
			_seats[l.id] = free.pop_front()
			var rays := PackedFloat32Array()
			rays.resize(_sight.ROUND)
			_all[l.id] = {"rays": rays, "was": Vector2.INF, "home": Vector2.INF, "walls": [], "facing": 0.0, "near": 999.0}
		_all[l.id].merge(l, true)


func _draw() -> void:
	var fresh := false
	var ids := _all.keys()
	var left := CASTS
	for i in ids.size():
		var id: String = ids[(i + _next) % ids.size()]
		var l: Dictionary = _all[id]
		if id == _mine:
			# the torch is in the hand of whoever looks, so what they see is what it lights
			_rays[_seats[id]] = _sight.own_rays().to_byte_array()
			l.was = l.at
			fresh = true
		elif l.kind == "flash":
			if l.was != l.at:
				l.was = l.at
				l.rays.fill(1.0 / FLASH)
				_rays[_seats[id]] = l.rays.to_byte_array()
				fresh = true
		elif l.get("anew", false):		# the shadows come later, inside of a battle (lights.gd there)
			l.anew = false
			_rays[_seats[id]] = l.rays.to_byte_array()
			fresh = true
		elif l.was != l.at and (left > 0 or l.was == Vector2.INF):
			left -= 1
			l.was = l.at
			l.far = l.reach
			l.most = l.reach
			_sight.cast(l)
			_rays[_seats[id]] = l.rays.to_byte_array()
			fresh = true
	_next += 1
	if fresh:
		var all := PackedByteArray()
		for r in _rays:
			all.append_array(r)
		_image.set_data(_sight.ROUND, MOST, false, Image.FORMAT_RF, all)
		_texture.update(_image)
	for s in _sheets:
		s.visible = false
	for id in _all:
		var l: Dictionary = _all[id]
		var sheet := _sheets[_seats[id]]
		var how: Array = LOOK.get(l.kind, LOOK.lamp)
		var strong: float = how[1] * l.power
		if l.kind in ["fire", "candle"]:
			var own := absi(hash(id)) % 10
			strong *= 0.86 + 0.14 * sin(_time * 7.0 + own) * sin(_time * 3.1 + own * 2.0)
		sheet.visible = not l.get("waits", false)
		sheet.position = (l.was - Vector2.ONE * l.reach - _corner) * FINE
		sheet.size = Vector2.ONE * l.reach * 2.0 * FINE
		var paint: ShaderMaterial = sheet.material
		paint.set_shader_parameter("part", Vector4(0.0, 0.0, l.reach * 2.0, l.reach * 2.0))
		paint.set_shader_parameter("colour", Vector3(how[0].r, how[0].g, how[0].b) * strong)
		paint.set_shader_parameter("look", l.look)
		paint.set_shader_parameter("wide", l.wide)
		paint.set_shader_parameter("reach", l.reach)


## Whether light falls there, in the picture.
func is_lit(p: Vector2) -> bool:
	for l in _all.values():
		var v: Vector2 = p - l.at
		var d := v.length()
		if d > l.reach * 0.8 or l.wide < 6.3 and absf(angle_difference(v.angle(), l.look)) > l.wide * 0.4:
			continue
		var rays: PackedFloat32Array = _sight.own_rays() if l.id == _mine else l.rays
		if d < 1.0 / maxf(rays[int(fposmod(v.angle(), TAU) / TAU * _sight.ROUND) % int(_sight.ROUND)], 0.001) + 0.4:
			return true
	return false


## Is this light still on the map?
func has(l: Dictionary) -> bool:
	return is_same(_all.get(l.id), l)


## A door opened or closed there.
func cast_anew(at: Vector2) -> void:
	for l in _all.values():
		if l.at.distance_to(at) < l.reach:
			l.was = Vector2.INF


func let_go() -> void:
	_tell("night_on", 0.0)
	if is_instance_valid(_view):
		_view.queue_free()
