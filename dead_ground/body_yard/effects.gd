extends Node3D
## What happens for a moment: rings of a noise, a flash at the muzzle, stains, the spot one clicked on.

const MOST_STAINS := 80

var lib
var K
var _rings := []		# [node, age, seconds]
var _flashes := []		# [node, age, seconds]
var _bits := []			# [node, age, speed, seconds]
var _stains := []
var _puffs := []		# [node, age, way]
var _plane: PlaneMesh
var _ring_paint: ShaderMaterial
var _stain_paint: ShaderMaterial
var _spread_paint: ShaderMaterial
var _foot := false
var _air_paint: ShaderMaterial
var _quad: QuadMesh


func setup(new_lib) -> void:
	lib = new_lib
	K = lib.of("body_yard/kit")
	_plane = PlaneMesh.new()
	_plane.size = Vector2(2, 2)
	_ring_paint = ShaderMaterial.new()
	_ring_paint.shader = load("res://dead_ground/body_yard/shaders/ring.gdshader")
	_ring_paint.render_priority = 5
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


## A noise of one's own: a thin line that runs out as far as others could hear it.
func own_noise(what: String, at: Vector2, far: float) -> void:
	if far < 1.5:
		return
	if _spread_paint == null:
		_spread_paint = ShaderMaterial.new()
		_spread_paint.shader = load("res://dead_ground/body_yard/shaders/spread.gdshader")
		_spread_paint.render_priority = 3
	if what == "step":
		_foot = not _foot		# every other one, or the ground never comes to rest
		if _foot:
			return
	var m := _flat(at, far, _spread_paint, 0.13)
	K.put(m, "far", far)
	K.put(m, "tint", Color(0.3, 0.6, 1.0, 0.22 if what == "step" else 0.7))
	_rings.append([m, 0.0, clampf(0.55 + far * 0.03, 0.6, 1.6)])


func clicked(at: Vector2, colour: Color) -> void:
	var m := _flat(at, 0.8, _ring_paint, 0.16)
	K.put(m, "tint", colour)
	_rings.append([m, 0.0, 0.55])


func stain(at: Vector2, big := 0.0) -> void:
	var m := _flat(at, big if big > 0.0 else randf_range(0.45, 0.95), _stain_paint, 0.105 + _stains.size() % 20 * 0.0006)
	m.rotation.y = randf() * TAU
	K.put(m, "tint", Color("#3a1f18").darkened(randf() * 0.3))
	_stains.append(m)
	if _stains.size() > MOST_STAINS:
		_stains.pop_front().queue_free()


func shot(from: Vector3, to: Vector3) -> void:
	var l := OmniLight3D.new()
	l.position = from + Vector3(0, 0.2, 0)
	l.light_color = Color("#ffcf8a")
	l.light_energy = 7.0
	l.omni_range = 11.0
	l.shadow_enabled = true
	add_child(l)
	_flashes.append([l, 0.0, 0.07])
	var k = K.new()
	var way := (to - from).normalized()
	k.pole(K.GLOW, from, from + way * 0.55, 0.12, 0.01, Color("#ffd793"), 5)
	k.pole(K.GLOW, from + way * minf(1.0, from.distance_to(to) * 0.3), to, 0.012, 0.012, Color("#c9a869"), 3)
	var m = k.build(self, {"reach": -1.0, "glow": 3.0})
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flashes.append([m, 0.0, 0.05])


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
	for f in _flashes.duplicate():
		f[1] += dt
		if f[1] >= f[2]:
			f[0].queue_free()
			_flashes.erase(f)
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
	for list in [_rings, _flashes, _bits, _puffs]:
		for e in list:
			e[0].queue_free()
		list.clear()
	for s in _stains:
		s.queue_free()
	_stains.clear()
