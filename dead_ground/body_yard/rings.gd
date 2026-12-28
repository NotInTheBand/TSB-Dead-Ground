extends Node3D
## Rings on the ground under one's own people: a thin pale one for each, a strong one under whoever is chosen, with a point
## where they look. Every light part lies on a wider dark one, so that it can be read on snow, in shade and at night.
##   show_own(ids, chosen)   blink()   frame(dt, figures, me, facing)

const CHOSEN := Color("#7cc0ff")
const REST := Color("#dfe6ea")
const CALLS := Color("#ffd257")		# "choose one of us first"
const DARK := Color("#05080b")
const CALM := ["stand", "lying"]		# as rules/infected.gd shows them
const BLINKS := 0.9			# seconds

var own: Array = []
var chosen: Array = []

var _all := {}				# id: {node, dark, light, point, paint}
var _blink := 0.0
var _meshes := {}
var _foes := []
var _foe_dark := _colour(Color(DARK, 0.75), 0)
var _foe_calm := _colour(Color("#d8896c", 0.85), 1)
var _foe_awake := _colour(Color("#ff5a3c"), 1)


func show_own(ids: Array, picked: Array) -> void:
	own = ids
	chosen = picked
	if not picked.is_empty():
		_blink = 0.0


func blink() -> void:
	_blink = BLINKS


func frame(dt: float, figures: Dictionary, me: String, facing: float) -> void:
	_blink = maxf(0.0, _blink - dt)
	for id in _all.keys():
		if not id in own or not figures.has(id):
			_all[id].node.queue_free()
			_all.erase(id)
	for id in own:
		if not figures.has(id):
			continue
		if not _all.has(id):
			_all[id] = _make()
		var r: Dictionary = _all[id]
		var f: Dictionary = figures[id]
		var is_chosen: bool = id in chosen
		var calls := _blink > 0.0 and fmod(_blink, 0.45) > 0.16
		r.node.visible = f.live and f.state != "dead" and (_blink <= 0.0 or calls or is_chosen)
		var p: Vector3 = f.fig.position
		r.node.position = Vector3(p.x, p.y + 0.14, p.z)
		r.node.rotation.y = -(facing if id == me else float(f.fb))
		var strong := is_chosen or calls
		r.thin.visible = not strong
		r.thick.visible = strong
		r.paint.albedo_color = CALLS if calls else CHOSEN if is_chosen else REST
		r.paint.albedo_color.a = 1.0 if strong else 0.8


## Under every infected in sight, so that nobody takes them for a bush from above: thin while they stand, strong once they come.
## Whoever may be dead or not (`doubt`) has none.
func foes(figures: Dictionary, view: Dictionary) -> void:
	var n := 0
	for id in view.get("seen", {}):
		var f = figures.get(id)
		if f == null or f.kind != "infected" or not f.live or f.state == "dead" or f.doubt:
			continue
		if n == _foes.size():
			var node := Node3D.new()
			add_child(node)
			var r := {"node": node}
			for how in [["calm", 0.52, 0.57, 0.045], ["awake", 0.52, 0.62, 0.055]]:
				var both := Node3D.new()
				node.add_child(both)
				_part(both, _ring(how[1] - how[3], how[2] + how[3], 0.0, how[3]), _foe_dark, 0.0)
				_part(both, _ring(how[1], how[2], 0.0, 0.0), _foe_calm if how[0] == "calm" else _foe_awake, 0.006)
				r[how[0]] = both
			_foes.append(r)
		var p: Vector3 = f.fig.position
		_foes[n].node.position = Vector3(p.x, p.y + 0.13, p.z)
		_foes[n].node.visible = true
		var calm: bool = f.state in CALM
		_foes[n].calm.visible = calm
		_foes[n].awake.visible = not calm
		n += 1
	for i in range(n, _foes.size()):
		_foes[i].node.visible = false


func _make() -> Dictionary:
	var node := Node3D.new()
	add_child(node)
	var paint := _colour(REST, 3)
	var dark := _colour(Color(DARK, 0.85), 2)
	var through := _colour(Color(CHOSEN, 0.28), 1)		# whoever is chosen is never lost behind a wall
	through.no_depth_test = true
	var out := {"node": node, "paint": paint}
	for how in [["thin", 0.60, 0.65, 0.045, 0.0], ["thick", 0.62, 0.74, 0.06, 0.26]]:
		var both := Node3D.new()
		node.add_child(both)
		_part(both, _ring(how[1] - how[3], how[2] + how[3], how[4], how[3]), dark, 0.0)
		_part(both, _ring(how[1], how[2], how[4], 0.0), paint, 0.006)
		if how[0] == "thick":
			_part(both, _ring(how[1], how[2], how[4], 0.0), through, 0.0)
		out[how[0]] = both
	return out


func _colour(c: Color, order: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = c
	m.render_priority = order
	return m


func _part(into: Node3D, mesh: Mesh, paint: Material, up: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = paint
	m.position.y = up
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(m)


## A flat ring from `a` to `b` metres, with a point toward x that is `point` metres long. `rim`: how much wider the dark one is.
func _ring(a: float, b: float, point: float, rim: float) -> Mesh:
	var key := [a, b, point]
	if _meshes.has(key):
		return _meshes[key]
	var at := PackedVector3Array()
	for i in 48:
		var u := Vector2.from_angle(TAU * i / 48.0)
		var v := Vector2.from_angle(TAU * (i + 1) / 48.0)
		for q in [u * a, u * b, v * b, u * a, v * b, v * a]:
			at.append(Vector3(q.x, 0, q.y))
	if point > 0.0:
		var low := b - 0.01
		for q in [Vector2(low, -0.17 - rim * 1.4), Vector2(low + point + rim * 1.2, 0), Vector2(low, 0.17 + rim * 1.4)]:
			at.append(Vector3(q.x, 0, q.y))
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = at
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	_meshes[key] = m
	return m
