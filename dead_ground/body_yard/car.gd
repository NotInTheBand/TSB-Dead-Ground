extends Node3D
## A car that drives or stands, with the same doors as figure.gd: follows its place while it is in sight, and stands
## still as a shaded copy after that.

const SIZES := {"small_car": [1.6, 3.9, 1.45], "estate": [1.75, 4.6, 1.5], "van": [1.95, 5.0, 1.75], "post_van": [1.95, 4.9, 1.75], "ambulance": [2.05, 5.4, 1.9], "truck": [2.35, 7.2, 2.7], "bus": [2.4, 9.6, 2.7]}

var movement := ""
var facing := 0.0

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


func setup(lib, id: String, _type: String, look: Dictionary) -> void:
	_lib = lib
	_look = look
	_kind = look.get("model", "small_car")
	_size = SIZES.get(_kind, SIZES.small_car)
	_time = absi(hash(id)) % 10
	_make("whole", false)


func _make(state: String, open: bool) -> void:
	_state = state
	_open = open
	for c in get_children():
		c.queue_free()
	var K = _lib.of("body_yard/kit")
	var stuff = _lib.of("body_yard/props").new()
	stuff.K = K
	var k = K.new()
	var p := {"kind": _kind, "size": [_size[0], _size[1]], "height": _size[2], "state": state, "open": open}
	if _look.has("paint"):
		p.paint = _look.paint
	stuff.make(k, p, RandomNumberGenerator.new())
	_body = k.build(self, {"reach": -1.0, "ghost": _ghost, "shade": _shade})
	_lamps = Node3D.new()
	add_child(_lamps)
	var g = K.new()
	var r = K.new()
	for s in [-1, 1]:
		g.box(K.GLOW, Vector3(s * _size[0] * 0.36, _size[2] * 0.4, -_size[1] * 0.51), Vector3(0.28, 0.14, 0.05), Color("#f2dfae"))
		r.box(K.GLOW, Vector3(s * _size[0] * 0.38, _size[2] * 0.42, _size[1] * 0.51), Vector3(0.24, 0.12, 0.05), Color("#c2392c"))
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
	_lamps.visible = false


func show_state(e: Dictionary) -> void:
	var state: String = e.get("state", "whole")
	var open: bool = e.get("doors", false)
	if state != _state or open != _open:
		_make(state, open)
	_alarm = e.get("alarm", false)
	_brakes = e.get("brakes", false)
	_lamps.visible = (e.get("engine", false) or _alarm) and state != "burnt"
	_stop.set_instance_shader_parameter("glow", 1.0 if _brakes else -1.6)


func act(_movement: String, _since := -1.0) -> void:
	pass


func hold(_id: String) -> void:
	pass


func jump() -> void:
	pass


func stand_at(at: Vector2, new_facing: float) -> void:
	position = Vector3(at.x, 0.0, at.y)
	facing = new_facing
	rotation.y = -facing - PI / 2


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
	var g := move_toward(_ghost, 0.0 if _gone else 1.0, dt * 5.0)
	if g != _ghost:
		_ghost = g
		_body.set_instance_shader_parameter("ghost", g)
	var s := move_toward(_shade, 1.0 if _shaded else 0.0, dt * 5.0)
	if s != _shade:
		_shade = s
		_body.set_instance_shader_parameter("shade", s)
	if _alarm and not _shaded and not _gone:
		_lamps.visible = fmod(_time, 0.8) < 0.4
