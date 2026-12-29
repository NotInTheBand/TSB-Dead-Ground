extends Node3D
## A car that drives or stands, with the same doors as figure.gd: follows its place while it is in sight, and stands
## still as a shaded copy after that.

const SIZES := {"small_car": [1.6, 3.9, 1.45], "estate": [1.75, 4.6, 1.5], "van": [1.95, 5.0, 1.75], "post_van": [1.95, 4.9, 1.75], "ambulance": [2.05, 5.4, 1.9], "truck": [2.35, 7.2, 2.7], "bus": [2.4, 9.6, 2.7], "army_van": [1.95, 5.0, 2.1], "army_truck": [2.5, 7.1, 2.8]}

var movement := ""
var facing := 0.0
var night := false		# its light falls on the map of night.gd then

var K		# kit.gd
var _lib
var _kind := ""
var _look := {}
var _body: MeshInstance3D
var _lamps: Node3D
var _beam: SpotLight3D
var _ghost := 0.0
var _shade := 0.0
var _shaded := false
var _gone := false
var _state := ""
var _open := false
var _size := []
var _time := 0.0
var _alarm := false
var _brakes := false
var _stop: MeshInstance3D
var _vehicles	# vehicles.gd
var _model := ""		# its model there, "" for the one made of simple shapes
var _others := []		# wheels and the like, which fade and get their shade with the body
var _wheels := []		# [node, how it is turned from the start, does it steer]
var _covers := []		# the snow on one that has stood. Gone once it drives
var _boot := false		# somebody has it open
var _lids := []			# [node, how it is shut, how it is open]
var _swung := 0.0
var _bonnet := false	# open, because something is missing under it
var _rolled := 0.0
var _steer := 0.0
var _placed := false


func setup(lib, id: String, _type: String, look: Dictionary) -> void:
	_lib = lib
	_look = look
	_kind = look.get("model", "small_car")
	_size = SIZES.get(_kind, SIZES.small_car)
	_vehicles = lib.of("body_yard/vehicles").of(lib)
	_model = _vehicles.model(_kind, str(look.get("paint", "")))
	_bonnet = look.get("bonnet", false)
	_time = absi(hash(id)) % 10
	_make("whole", false)


func _make(state: String, open: bool) -> void:
	_state = state
	_open = open
	for c in get_children():
		c.queue_free()
	K = _lib.of("body_yard/kit")
	_others = []
	_wheels = []
	_covers = []
	_lids = []
	var front := Vector3(_size[0] * 0.36, _size[2] * 0.4, -_size[1] * 0.51)
	var back := Vector3(_size[0] * 0.38, _size[2] * 0.42, _size[1] * 0.51)
	if _model != "" and _put_model():
		var grown: Vector3 = _vehicles.scale_to(_model, _size[0], _size[1])
		var its: Dictionary = _vehicles.about.models[_model]
		front = Vector3(its.lamps[0], its.lamps[1], its.lamps[2]) * grown
		back = Vector3(its.tails[0], its.tails[1], its.tails[2]) * grown
	else:
		_draw_one(state, open)
	_put_lamps(front, back)
	if _look.has("lean"):		# one that slid into the ditch: nose down, onto its right side, so far down
		var l: Array = _look.lean
		var way := Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(l[0])) * Basis(Vector3.BACK, -deg_to_rad(l[1])), Vector3(0, -float(l[2]), 0))
		for c in get_children():
			if not c.is_queued_for_deletion():
				c.transform = way * c.transform


## The one made of simple shapes, for kinds without a model.
func _draw_one(state: String, open: bool) -> void:
	var stuff = _lib.of("body_yard/props").new()
	stuff.K = K
	var k = K.new()
	var p := {"kind": _kind, "size": [_size[0], _size[1]], "height": _size[2], "state": state, "open": open}
	if _look.has("paint"):
		p.paint = _look.paint
	stuff.make(k, p, RandomNumberGenerator.new())
	_body = k.build(self, {"reach": -1.0, "ghost": _ghost, "shade": _shade})


func _put_model() -> bool:
	var how := "open" if _bonnet and _state == "whole" and _vehicles.has_bonnet(_model) else _state	# with the bonnet up, and what is below it
	var parts: Dictionary = _vehicles.parts(_model, how)
	if parts.is_empty():
		return false
	var its: Dictionary = _vehicles.about.models[_model]
	var frame_ := Node3D.new()
	frame_.scale = _vehicles.scale_to(_model, _size[0], _size[1])
	add_child(frame_)
	if _look.has("on_roof") and its.has("roof") and _state != "burnt":
		var top_ = _lib.of("body_yard/things").of(_lib).standing({"kind": _look.on_roof, "size": [1.3, 2.0], "height": 0.5}, Vector2(0, -1))
		if top_ != null:
			top_.position = Vector3(0, its.roof[0], its.roof[1])
			frame_.add_child(top_)
			_others.append(top_)
	var props = _lib.of("body_yard/props")
	var coat: Color = props.coat_of(_look.paint) if _look.has("paint") and its.has("paint") else Color(0, 0, 0, 0)
	for p in parts:
		var m := MeshInstance3D.new()
		m.mesh = parts[p][0]
		m.material_override = _vehicles.material(_model, how)
		if p in ["engine", "lid"]:
			m.name = "Bonnet_" + p
		m.transform = _vehicles.door(_model, p, parts[p][2], null if _state == "burnt" else _open and (not _look.has("doors") or p in _look.doors))
		if _state != "burnt" and _vehicles.swings(_model).has(p):
			_lids.append([m, m.transform, _vehicles.door(_model, p, parts[p][2], null, true)])
		frame_.add_child(m)
		K.put(m, "coat", coat)
		if p == "body":
			_body = m
		else:
			_others.append(m)
		if p.begins_with("wheel"):
			if _state != "burnt":
				m.basis = Basis(Vector3.UP, PI if p.ends_with("r") else 0.0)
			_wheels.append([m, m.basis, p.begins_with("wheel_f")])
	if _look.get("stood", false) and _state != "burnt":
		var white: Dictionary = _vehicles.cover(_model)
		for p in white:
			if p == "snow_boot" and _look.get("boot_shaken", false):
				continue
			var c := MeshInstance3D.new()
			c.name = p
			c.mesh = white[p]
			c.material_override = _vehicles.white_paint(float(its.bonnet) if how == "open" else -100.0)
			frame_.add_child(c)
			_covers.append(c)
			_others.append(c)
	_swing()
	for m in [_body] + _others:
		K.put(m, "reach", -1.0)
		K.put(m, "ghost", _ghost)
		K.put(m, "shade", _shade)
		K.put(m, "snow", 0.0 if not _look.get("stood", false) or str(m.name).begins_with("Bonnet") else _vehicles.BURNT if _state == "burnt" else _vehicles.SNOWED)
	return true


func _put_lamps(front: Vector3, back: Vector3) -> void:
	_lamps = Node3D.new()
	add_child(_lamps)
	var g = K.new()
	var r = K.new()
	for s in [-1, 1]:
		g.box(K.GLOW, Vector3(s * front.x, front.y, front.z), Vector3(0.28, 0.14, 0.05) if _model == "" else Vector3(0.2, 0.18, 0.06), Color("#f2dfae"))
		r.box(K.GLOW, Vector3(s * back.x, back.y, back.z), Vector3(0.24, 0.12, 0.05) if _model == "" else Vector3(0.16, 0.16, 0.06), Color("#c2392c"))
	g.build(_lamps, {"reach": -1.0})
	_stop = r.build(_lamps, {"reach": -1.0, "glow": -1.6})
	_beam = SpotLight3D.new()
	_beam.position = Vector3(0, 0.8, -_size[1] * 0.5)
	_beam.rotation.x = -0.12
	_beam.light_color = Color("#f0ddb0")
	_beam.light_energy = 5.0
	_beam.spot_range = 17.0
	_beam.spot_angle = 27.0
	_lamps.add_child(_beam)
	_beam.visible = not night
	_lamps.visible = false


func show_state(e: Dictionary) -> void:
	var state: String = e.get("state", "whole")
	var open: bool = e.get("doors", false)
	var drives: bool = e.get("engine", false)
	if state != _state or open != _open or (_bonnet and drives):
		_bonnet = _bonnet and not drives		# whoever starts it has shut it
		_make(state, open)
	open_boot(e.get("boot", false))
	_alarm = e.get("alarm", false)
	_brakes = e.get("brakes", false)
	_lamps.visible = (e.get("lights", e.get("engine", false)) or _alarm) and state != "burnt"
	K.put(_stop, "glow", 1.0 if _brakes else -1.6)


## Opens or shuts the boot. What lay on its lid falls off and stays off.
func open_boot(yes: bool) -> void:
	if yes and not _boot:
		_look.boot_shaken = true
		_drop(_covers.filter(func(c): return c.name == "snow_boot"))
	_boot = yes


func _drop(covers: Array) -> void:
	for c in covers:
		_covers.erase(c)
		_others.erase(c)
		c.queue_free()


func _swing() -> void:
	var far := smoothstep(0.0, 1.0, _swung)
	for l in _lids:
		l[0].transform = l[1].interpolate_with(l[2], far)


func shines() -> bool:
	return _lamps.visible


func act(_movement: String, _since := -1.0) -> void:
	pass


func hold(_id: String) -> void:
	pass


func jump() -> void:
	pass


func stand_at(at: Vector2, new_facing: float) -> void:
	if _placed and not _wheels.is_empty():
		_roll(at - Vector2(position.x, position.z), angle_difference(facing, new_facing))
	_placed = true
	position = Vector3(at.x, position.y, at.y)
	facing = new_facing
	rotation.y = -facing - PI / 2


## Turns the wheels as far as it has gone, and the front ones into the bend.
func _roll(gone: Vector2, turned: float) -> void:
	var far := gone.dot(Vector2.from_angle(facing))
	if absf(far) < 0.0005 or gone.length() > 3.0 or _state == "burnt":
		return
	if not _covers.is_empty():
		_drop(_covers.duplicate())
		_look.erase("stood")
		for m in [_body] + _others:
			K.put(m, "snow", 0.0)
	var its: Dictionary = _vehicles.about.models[_model]
	var size: Vector3 = _vehicles.scale_to(_model, _size[0], _size[1])
	_rolled = fposmod(_rolled + far / (float(its.wheel) * size.y), TAU)
	_steer = lerpf(_steer, clampf(atan(float(its.base) * size.z * turned / far), -0.6, 0.6), minf(absf(far) * 1.5, 1.0))
	for w in _wheels:
		w[0].basis = Basis(Vector3.UP, -_steer if w[2] else 0.0) * Basis(Vector3.RIGHT, -_rolled) * w[1]


func shade(yes: bool) -> void:
	_shaded = yes
	if yes:
		_lamps.visible = false


func fade_out() -> void:
	_gone = true
	_lamps.visible = false


func is_gone() -> bool:
	return _gone and _ghost <= 0.0


func top() -> Vector3:
	return position + Vector3(0, _size[2] + 0.4, 0)


func frame(dt: float) -> void:
	_time += dt
	var swung := move_toward(_swung, 1.0 if _boot else 0.0, dt * 2.2)
	if swung != _swung:
		_swung = swung
		_swing()
	var g := move_toward(_ghost, 0.0 if _gone else 1.0, dt * 5.0)
	if g != _ghost:
		_ghost = g
		for m in [_body] + _others:
			K.put(m, "ghost", g)
	var s := move_toward(_shade, 1.0 if _shaded else 0.0, dt * 5.0)
	if s != _shade:
		_shade = s
		for m in [_body] + _others:
			K.put(m, "shade", s)
	if _alarm and not _shaded and not _gone:
		_lamps.visible = fmod(_time, 0.8) < 0.4
