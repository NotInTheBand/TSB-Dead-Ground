extends Node3D
## Rings on the ground under one's own people: a quiet pale one for each, a clear one under whoever is chosen, with a tip
## where they look. Under every infected in sight lies a faint warm one. All of them are soft (halo.gdshader): the user
## found hard lines too bold (29 December 2026).
##   show_own(ids, chosen)   blink()   frame(dt, figures, me, facing)   foes(figures, view)

const CHOSEN := Color("#7cc0ff")
const REST := Color("#dfe6ea")
const CALLS := Color("#ffd257")		# "choose one of us first"
const CALM := ["stand", "lying"]		# as rules/infected.gd shows them
const FOE_CALM := Color("#d8896c")
const FOE_AWAKE := Color("#ff6a4a")
const THROUGH := 0.34			# how strong somebody shines through a wall
const HIGHEST := 9.0			# metres of a house that can hide somebody
const ASKS := 0.2				# seconds until the walls are asked again about somebody
const BLINKS := 0.9			# seconds
const HOW := {				# what the shader gets for each
	"rest": {"strength": 0.55, "round_at": 0.62, "soft": 0.05, "point": 0.0, "within": 0.0, "dark": 0.25},
	"chosen": {"strength": 0.88, "round_at": 0.66, "soft": 0.047, "point": 0.26, "within": 0.08, "dark": 0.4, "through": 0.26},
	"foe_calm": {"strength": 0.3, "round_at": 0.5, "soft": 0.1, "within": 0.3, "dark": 0.15},
	"foe_awake": {"strength": 0.55, "round_at": 0.52, "soft": 0.11, "within": 0.4, "dark": 0.2}}

var own: Array = []
var chosen: Array = []
var lib						# only to find our shaders; set before the first picture

var sees := Callable()			# (from, to) -> bool: is there no wall between these two places? In the figures' own metres

var _all := {}				# id: {node, paint, how}
var _blink := 0.0
var quick := true:			# false: the old way, for whoever compares
	set(v):
		if v != quick:			# the two keep different things of each
			for r in _foes.values():
				r.node.queue_free()
			_foes = {}
			for n in _settled:
				n.visible = false
		quick = v
var _time := 0				# pictures
var _settled := []			# two drawing orders: for all who only stand, and for all who come
var _foes := {}				# id: {node, paint, much, awake}
static var _box: BoxMesh


func show_own(ids: Array, picked: Array) -> void:
	own = ids
	chosen = picked
	if not picked.is_empty():
		_blink = 0.0


func blink() -> void:
	_blink = BLINKS


## Gives {id: colour} for those who shine through walls (`behind` in figure.gd): only who is led by this player, and only
## while a wall stands between them and the camera. In the open nothing is drawn for it.
func frame(dt: float, figures: Dictionary, me: String, facing: float) -> Dictionary:
	var out := {}
	_blink = maxf(0.0, _blink - dt)
	for id in _all.keys():
		if not id in own or not figures.has(id):
			_all[id].node.queue_free()
			_all.erase(id)
	for id in own:
		if not figures.has(id):
			continue
		if not _all.has(id):
			_all[id] = _make(1)
			_all[id].merge({"covered": false, "next": 0.0})
		var r: Dictionary = _all[id]
		var f: Dictionary = figures[id]
		var is_chosen: bool = id in chosen
		var calls := _blink > 0.0 and fmod(_blink, 0.45) > 0.16
		r.node.visible = f.live and f.state != "dead" and (_blink <= 0.0 or calls or is_chosen)
		r.node.position = f.fig.position
		r.node.rotation.y = -(facing if id == me else float(f.fb))
		_as(r, "chosen" if is_chosen or calls else "rest")
		r.paint.set_shader_parameter("tint", CALLS if calls else CHOSEN if is_chosen else REST)
		r.next -= dt
		if r.next <= 0.0:
			r.next = ASKS * randf_range(0.8, 1.2)		# not all of them in the same picture
			r.covered = _is_covered(f.fig.position)
		if f.live and f.state != "dead" and r.covered:
			out[id] = Color(CHOSEN, THROUGH) if is_chosen else Color(REST, THROUGH * 0.7)
	return out


## May a wall hide this place from the camera? Asked generously, on the flat map: how much is hidden the shader sees itself.
func _is_covered(at: Vector3) -> bool:
	if not sees.is_valid():
		return true
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	var to := camera.global_position - at if camera.projection == Camera3D.PROJECTION_PERSPECTIVE else camera.global_basis.z
	var there := Vector2(to.x, to.z)
	var far := clampf(HIGHEST * there.length() / maxf(to.y, 0.01), 2.0, 14.0)
	var from := Vector2(at.x, at.z)
	return not sees.call(from, from + there.normalized() * far)


## Under every infected in sight, so that nobody takes them for a bush from above: faint while they stand, clearer once they
## come. It comes and goes softly. Whoever may be dead or not (`doubt`) has none. Gives {id: how much, 0 to 1} for the light
## around them, which says the same.
func foes(dt: float, figures: Dictionary, view: Dictionary) -> Dictionary:
	if quick:
		return _foes_of_many(dt, figures, view)
	var here := {}
	for id in view.get("seen", {}):
		var f = figures.get(id)
		if f == null or f.kind != "infected" or not f.live or f.state == "dead" or f.doubt:
			continue
		here[id] = true
		if not _foes.has(id):
			_foes[id] = _make(1)
			_foes[id].merge({"much": 0.0, "awake": 0.0})
		_foes[id].node.position = f.fig.position
		_foes[id].awake = move_toward(_foes[id].awake, 0.0 if f.state in CALM else 1.0, dt * 3.0)
	var out := {}
	for id in _foes.keys():
		var r: Dictionary = _foes[id]
		r.much = move_toward(r.much, 1.0 if here.has(id) else 0.0, dt * 4.0)
		if r.much <= 0.0 and not here.has(id):
			r.node.queue_free()
			_foes.erase(id)
			continue
		_tell(r)
		if here.has(id):
			out[id] = r.much * (0.5 + 0.5 * r.awake)
	return out


func _tell(r: Dictionary) -> void:
	for k in HOW.foe_calm:
		r.paint.set_shader_parameter(k, lerpf(HOW.foe_calm[k], HOW.foe_awake[k], r.awake) * (r.much if k == "strength" else 1.0))
	r.paint.set_shader_parameter("tint", FOE_CALM.lerp(FOE_AWAKE, r.awake))


## The same, but most of them only move.
func _foes_of_many(dt: float, figures: Dictionary, view: Dictionary) -> Dictionary:
	_time += 1
	var out := {}
	var at := [PackedFloat32Array(), PackedFloat32Array()]
	for id in view.get("seen", {}):
		var f = figures.get(id)
		if f == null or f.kind != "infected" or not f.live or f.doubt:
			continue
		var state: String = f.state
		if state == "dead":
			continue
		var r = _foes.get(id)
		if r == null:
			r = _make(1)
			r.merge({"much": 0.0, "awake": 0.0, "told": Vector2(-1, -1), "with": -1, "spot": Vector3.ZERO})
			_foes[id] = r
		r.time = _time
		var spot: Vector3 = f.fig.position
		var awake: float = r.awake
		var to := 0.0 if state in CALM else 1.0
		if awake != to:
			awake = move_toward(awake, to, dt * 3.0)
			r.awake = awake
		var much: float = r.much
		if much != 1.0:
			much = move_toward(much, 1.0, dt * 4.0)
			r.much = much
		if r.told != Vector2(much, awake):
			_paint_foe(r)
		if r.with >= 0:			# drawn with all the others of its kind, in one order
			at[r.with].append_array([1.0, 0.0, 0.0, spot.x, 0.0, 1.0, 0.0, spot.y, 0.0, 0.0, 1.0, spot.z])
			r.spot = spot
		else:
			r.node.position = spot
		out[id] = much * (0.5 + 0.5 * awake)
	if out.size() < _foes.size():
		for id in _foes.keys():
			var r: Dictionary = _foes[id]
			if r.time == _time:
				continue
			r.much = move_toward(r.much, 0.0, dt * 4.0)
			if r.much <= 0.0:
				r.node.queue_free()
				_foes.erase(id)
			else:
				_paint_foe(r)
	for i in _settled.size():
		var m: MultiMesh = _settled[i].multimesh
		var count: int = at[i].size() / 12
		_settled[i].visible = count > 0
		if count > 0:
			if m.instance_count != count:
				m.instance_count = count
			m.buffer = at[i]
	return out


## Whoever is at one of both ends gets the common paint.
func _paint_foe(r: Dictionary) -> void:
	var now := Vector2(r.much, r.awake)
	r.told = now
	if now != Vector2(1, 0) and now != Vector2(1, 1):
		if r.with >= 0:
			r.with = -1
			r.node.position = r.spot
			r.node.visible = true
		_tell(r)
		return
	if _settled.is_empty():
		for how in [HOW.foe_calm, HOW.foe_awake]:
			var paint: ShaderMaterial = lib.of("body_yard/shaders").paint("halo")
			paint.render_priority = 1
			for k in how:
				paint.set_shader_parameter(k, how[k])
			paint.set_shader_parameter("tint", FOE_CALM if _settled.is_empty() else FOE_AWAKE)
			var n := MultiMeshInstance3D.new()
			n.multimesh = MultiMesh.new()
			n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			n.multimesh.mesh = _box
			n.material_override = paint
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(n)
			_settled.append(n)
	r.with = int(now.y)
	r.node.visible = false


func _make(order: int) -> Dictionary:
	if _box == null:
		_box = BoxMesh.new()
		_box.size = Vector3(2.4, 0.84, 2.4)
	var m := MeshInstance3D.new()
	m.mesh = _box
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint: ShaderMaterial = lib.of("body_yard/shaders").paint("halo")
	paint.render_priority = order
	m.material_override = paint
	add_child(m)
	return {"node": m, "paint": paint, "how": ""}


func _as(r: Dictionary, how: String) -> void:
	if r.how == how:
		return
	r.how = how
	for k in ["strength", "round_at", "soft", "point", "within", "dark", "through"]:
		r.paint.set_shader_parameter(k, HOW[how].get(k, 0.0))
