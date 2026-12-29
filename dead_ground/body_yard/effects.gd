extends Node3D
## What happens for a moment: rings of a click, breath, stains, the spot one clicked on.

const MOST_STAINS := 80
const AIM_DOTS := 9

var lib
var K
var on_click := Callable()	# (at): whatever lies there blinks
var _click_paint: ShaderMaterial
var _rings := []		# [node, age, seconds]
var _bits := []			# [node, age, speed, seconds]
var _stains := []
var _puffs := []		# [node, age, way]
var _plane: PlaneMesh
var _ring_paint: ShaderMaterial
var _stain_paint: ShaderMaterial
var _air_paint: ShaderMaterial
var _quad: QuadMesh
var _aim: Node3D			# the dots of a throw and the ring where it lands
var _aim_paint: StandardMaterial3D


func setup(new_lib) -> void:
	lib = new_lib
	K = lib.of("body_yard/kit")
	_plane = PlaneMesh.new()
	_plane.size = Vector2(2, 2)
	_ring_paint = ShaderMaterial.new()
	_ring_paint.shader = load("res://dead_ground/body_yard/shaders/ring.gdshader")
	_ring_paint.render_priority = 5
	_click_paint = ShaderMaterial.new()
	_click_paint.shader = load("res://dead_ground/body_yard/shaders/click.gdshader")
	_click_paint.render_priority = 6
	_stain_paint = ShaderMaterial.new()
	_stain_paint.shader = load("res://dead_ground/body_yard/shaders/stain.gdshader")


## Breath in the cold: a small cloud that spreads and is gone.
func breath(at: Vector3, way: Vector2) -> void:
	if _quad == null:
		_quad = QuadMesh.new()
		_air_paint = ShaderMaterial.new()
		_air_paint.shader = load("res://dead_ground/body_yard/shaders/spot.gdshader")
		_air_paint.render_priority = 4
	var m := MeshInstance3D.new()
	m.mesh = _quad
	m.material_override = _air_paint
	m.position = at + Vector3(way.x, 0, way.y) * 0.22
	m.rotation.x = -0.9
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	K.put(m, "torn", 0.4)
	K.put(m, "seed", randf())
	m.scale = Vector3.ONE * 0.2
	add_child(m)
	_puffs.append([m, 0.0, Vector3(way.x * 0.45, 0.22, way.y * 0.45)])


func _flat(at: Vector2, r: float, paint: Material, y: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _plane
	m.material_override = paint
	m.position = Vector3(at.x, y, at.y)
	m.scale = Vector3(r, 1, r)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	K.put(m, "seed", randf())
	add_child(m)
	return m


## The answer to a click, at once: a ring that closes in on the place, and the thing there blinks.
func clicked(at: Vector2, colour: Color) -> void:
	var m := _flat(at, 0.95, _click_paint, 0.16)
	K.put(m, "tint", colour.lerp(Color.WHITE, 0.3))
	_rings.append([m, 0.0, 0.6])
	if on_click.is_valid():
		on_click.call(at)


## While a throw waits for its click: the way through the air and where it lands. Vector2.INF takes it away. `short`: it is
## farther than the arm reaches or a wall is in the way.
func aim(from: Vector2, to: Vector2, short := false) -> void:
	if to == Vector2.INF:
		if _aim != null:
			_aim.visible = false
		return
	if _aim == null:
		_make_aim()
	_aim.visible = true
	var c := Color("#e0a35a") if short else Color("#ffe3a0")
	_aim_paint.albedo_color = Color(c, 0.9)
	var high := 0.6 + from.distance_to(to) * 0.13
	for i in AIM_DOTS:
		var t := float(i + 1) / (AIM_DOTS + 1)
		var on := from.lerp(to, t)
		_aim.get_child(i).position = Vector3(on.x, lerpf(1.6, 0.15, t) + 4.0 * high * t * (1.0 - t), on.y)
	_aim.get_child(AIM_DOTS).position = Vector3(to.x, 0.17, to.y)


func _make_aim() -> void:
	_aim_paint = StandardMaterial3D.new()
	_aim_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_paint.no_depth_test = true
	_aim = Node3D.new()
	add_child(_aim)
	var dot := SphereMesh.new()
	dot.radius = 0.055
	dot.height = 0.11
	dot.radial_segments = 8
	dot.rings = 4
	var ring := TorusMesh.new()
	ring.inner_radius = 0.62
	ring.outer_radius = 0.74
	ring.rings = 40
	ring.ring_segments = 6
	for i in AIM_DOTS + 1:
		var m := MeshInstance3D.new()
		m.mesh = dot if i < AIM_DOTS else ring
		m.material_override = _aim_paint
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_aim.add_child(m)
	_aim.get_child(AIM_DOTS).scale.y = 0.15


func stain(at: Vector2, big := 0.0) -> void:
	var m := _flat(at, big if big > 0.0 else randf_range(0.45, 0.95), _stain_paint, 0.105 + _stains.size() % 20 * 0.0006)
	m.rotation.y = randf() * TAU
	K.put(m, "tint", Color("#3a1f18").darkened(randf() * 0.3))
	_stains.append(m)
	if _stains.size() > MOST_STAINS:
		_stains.pop_front().queue_free()


func thrown(from: Vector2, to: Vector2, colour: Color) -> void:
	var k = K.new()
	k.pole(K.GLASS, Vector3(0, -0.15, 0), Vector3(0, 0.15, 0), 0.06, 0.03, colour, 6)
	var m = k.build(self, {"reach": -1.0, "glow": 0.15})
	m.position = Vector3(from.x, 1.6, from.y)
	var seconds := clampf(from.distance_to(to) / 13.0, 0.25, 1.2)
	var up := (0.0 - 1.6 + 4.9 * seconds * seconds) / seconds
	_bits.append([m, 0.0, Vector3((to.x - from.x) / seconds, up, (to.y - from.y) / seconds), seconds])


## Splinters, drops: small bits that fly and fall.
func burst(at: Vector3, colour: Color, how_many: int, wide := 2.0) -> void:
	for i in how_many:
		var k = K.new()
		var s := randf_range(0.03, 0.09)
		k.box(K.PLAIN, Vector3.ZERO, Vector3(s, s * 0.6, s), colour)
		var m = k.build(self, {})
		m.position = at
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bits.append([m, 0.0, Vector3(randf_range(-1, 1) * wide, randf_range(0.5, 2.6), randf_range(-1, 1) * wide), randf_range(1.0, 2.5)])


func frame(dt: float) -> void:
	for r in _rings.duplicate():
		r[1] += dt
		if r[1] >= r[2]:
			r[0].queue_free()
			_rings.erase(r)
		else:
			K.put(r[0], "age", r[1] / r[2])
	for p in _puffs.duplicate():
		p[1] += dt
		if p[1] >= 1.5:
			p[0].queue_free()
			_puffs.erase(p)
			continue
		var t: float = p[1] / 1.5
		p[0].position += p[2] * dt * (1.0 - t)
		p[0].scale = Vector3.ONE * lerpf(0.22, 0.85, sqrt(t))
		K.put(p[0], "tint", Color(0.8, 0.86, 0.93, 0.5 * (1.0 - t) * minf(t * 8.0, 1.0)))
	for b in _bits.duplicate():
		b[1] += dt
		if b[1] > b[3]:
			b[0].queue_free()
			_bits.erase(b)
		elif b[0].position.y > 0.12 or b[2].y > 0.0:
			b[2].y -= 9.8 * dt
			b[0].position += b[2] * dt
			b[0].rotation += Vector3(7, 5, 3) * dt


func wipe() -> void:
	for list in [_rings, _bits, _puffs]:
		for e in list:
			e[0].queue_free()
		list.clear()
	for s in _stains:
		s.queue_free()
	_stains.clear()
