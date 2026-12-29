extends Control
## What one's own person hears from outside of what they see: a ring around them with a mark toward each noise.
## The thick core is the likeliest direction, the thin tails show how far off that may be. Thicker and less see-through:
## louder. The sign beside it says what it may have been, by its shape, never by colour. And one's own noise, as a ring on
## the ground that runs as far as it was heard. All of it comes from the news (`noise`, `say`, `own`), so it knows no more
## than the ears do, and never from what is played.
##   heard(what, at, off, loud)   own(what, at, far)   frame(dt, camera, me, facing)   wipe()

const MOST := 6
const LASTS := 2.0
const HOLDS := 0.4
const COMES := 0.08
const RING := 90.0			# this and all sizes below in points of a window 1080 high
const LIGHT := Color("#f4f1e6")
const DARK := Color("#0e1213")
const CORE := deg_to_rad(16.0)
const WIDEST := deg_to_rad(80.0)
const EDGE := 1.5			# the dark rim. Without it the marks vanish on snow
const STEPS_EVERY := 2.0	# walking makes one faint ring in this time, not one for each step
const KINDS := {
	"step": "steps", "shot": "shot", "glass": "breaking", "break": "breaking", "crowbar": "breaking", "crash": "breaking", "crack": "breaking", "ping": "breaking",
	"door": "door", "doors": "door", "knock": "door", "beat": "door", "gate": "door",
	"voice": "voice", "call": "voice", "say": "voice", "scream": "voice", "radio": "voice", "hiss": "voice",
	"engine": "engine", "start": "engine", "horn": "engine", "alarm": "engine", "bell": "engine",
	"groan": "infected", "shuffle": "infected", "cloth": "infected", "grabbed": "infected",
}

var on := true
var text_size := 1.0
var low := 0.0				# height of the ground, where it isn't 0
var folder := "res://dead_ground"		# where our files lie
var _marks := []			# {kind, at, loud, age, way, wide}
var _own := []				# {at, far, steady, age}
var _me := Vector2.ZERO
var _high := 1.0
var _mid := Vector2.ZERO
var _camera: Camera3D
var _times := 1.0
var _walked := INF			# seconds since the last ring for walking
var _signs := {}			# kind: [the sign, the same one fatter for the dark rim]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(Control.PRESET_FULL_RECT)


func heard(what: String, at: Vector2, off: float, loud: float) -> void:
	if not on or off <= 0.0 or at.distance_to(_me) < 0.5:
		return
	loud = clampf(loud, 0.0, 1.0)
	var kind: String = KINDS.get(what, "")
	var way := (at - _me).angle()
	var wide := clampf(2.0 * atan(off / maxf(at.distance_to(_me), 1.0)), CORE, WIDEST)
	# the same from the same side is one noise that goes on
	for m in _marks:
		var away := angle_difference(m.way, way)
		if m.kind == kind and absf(away) <= deg_to_rad(30.0):
			m.way += away * 0.5
			m.wide = clampf(maxf(wide, m.wide * _left(m)) + absf(away) * 0.5, CORE, deg_to_rad(100.0))
			m.loud = maxf(loud, m.loud * _left(m))
			m.age = minf(m.age, COMES)
			return
	_marks.append({"kind": kind, "loud": loud, "age": 0.0, "way": way, "wide": wide})
	if _marks.size() > MOST:
		var least = _marks[0]
		for m in _marks:
			if m.loud * _left(m) < least.loud * _left(least):
				least = m
		_marks.erase(least)


## A noise the player made. Creeping makes none that is worth showing.
func own(what: String, at: Vector2, far: float) -> void:
	if not on or far < 1.5:
		return
	if what == "step":
		if _walked < STEPS_EVERY:
			return
		_walked = 0.0
	_own.append({"at": at, "far": far, "steady": what == "step", "age": 0.0})
	if _own.size() > MOST:
		_own.pop_front()


func frame(dt: float, camera: Camera3D, me: Vector2, high := 1.0) -> void:
	var was := not _marks.is_empty() or not _own.is_empty()
	_camera = camera
	_me = me
	_high = high
	_mid = camera.unproject_position(Vector3(me.x, low + high, me.y))
	var tall := clampf(size.y, 720.0, 1080.0)
	_times = remap(tall, 720.0, 1080.0, 0.8, 1.0) * size.y / tall * clampf(remap(text_size, 1.0, 1.5, 1.0, 1.25), 1.0, 1.25)
	_walked += dt
	for m in _marks:
		m.age += dt
	for n in _own:
		n.age += dt
	_marks = _marks.filter(func(m): return m.age < LASTS)
	_own = _own.filter(func(n): return n.age < 1.1)
	if was:
		queue_redraw()


func wipe() -> void:
	_marks.clear()
	_own.clear()
	_walked = INF
	queue_redraw()


## 1 while it is new, 0 when it goes.
func _left(m: Dictionary) -> float:
	return clampf(1.0 - (m.age - HOLDS) / (LASTS - HOLDS), 0.0, 1.0)


## Where a direction on the ground points to in the window: up the window everything is foreshortened.
func _on_screen(way: float) -> float:
	var d := Vector2.from_angle(way)
	return (_camera.unproject_position(Vector3(_me.x + d.x, low + _high, _me.y + d.y)) - _mid).angle()


func _arc(way: float, wide: float, thick: float, c: Color) -> void:
	draw_arc(_mid, RING * _times, way - wide * 0.5, way + wide * 0.5, maxi(8, int(rad_to_deg(wide) / 3.0)), c, thick, true)


func _draw() -> void:
	if not on or _camera == null or not is_instance_valid(_camera):
		return
	for n in _own:
		_draw_own(n)
	if _marks.is_empty():
		return
	var most := 0.0
	for m in _marks:
		most = maxf(most, _left(m))
	draw_arc(_mid, RING * _times, 0.0, TAU, 96, Color(DARK, 0.16 * most), 3.0 * _times, true)
	draw_arc(_mid, RING * _times, 0.0, TAU, 96, Color(LIGHT, 0.16 * most), _times, true)
	var ways := []
	for m in _marks:
		ways.append(_on_screen(m.way))
	var places := _apart(ways)
	for i in _marks.size():
		var m: Dictionary = _marks[i]
		var a: float = lerpf(0.6, 0.95, m.loud) * _left(m) * minf(1.0, m.age / COMES + 0.3)
		var line: float = lerpf(3.0, 6.0, m.loud) * _times
		var tail := maxf(2.0, line * 0.4)
		var rim := EDGE * _times
		var more := 2.0 * rim / (RING * _times)
		var dark := Color(DARK, a * 0.8)
		var light := Color(LIGHT, sqrt(a))		# stays light on snow while the rim fades
		# first both dark rims, then both light parts, so that core and tail are one shape
		_arc(ways[i], m.wide + more, tail + 2.0 * rim, dark)
		_arc(ways[i], CORE + more, line + 2.0 * rim, dark)
		_arc(ways[i], m.wide, tail, light)
		_arc(ways[i], CORE, line, light)
		var both := _sign(m.kind)
		if not both.is_empty():
			var s := maxf(16.0, lerpf(18.0, 24.0, m.loud) * _times)
			var at := _mid + Vector2.from_angle(places[i]) * (RING * _times + line * 0.5 + 5.0 * _times + s * 0.5)
			var box := Rect2((at - Vector2.ONE * s * 14.0 / 24.0).round(), Vector2.ONE * s * 28.0 / 24.0)		# the file has room for the rim
			draw_texture_rect(both[1], box, false, dark)
			draw_texture_rect(both[0], box, false, light)


## The marks stay where they are, because they are the truth. Only signs that would lie on each other move apart.
func _apart(ways: Array) -> Array:
	var at := ways.duplicate()
	var order := range(at.size())
	order.sort_custom(func(a, b): return wrapf(ways[a], 0, TAU) < wrapf(ways[b], 0, TAU))
	var least := deg_to_rad(18.0)
	for turn in 6:
		for i in order.size():
			var a: int = order[i]
			var b: int = order[(i + 1) % order.size()]
			var gap := wrapf(at[b] - at[a], 0, TAU)
			if a != b and gap < least:
				at[a] -= (least - gap) * 0.5
				at[b] += (least - gap) * 0.5
	return at


func _sign(kind: String) -> Array:
	if kind == "":
		return []
	if not _signs.has(kind):
		var both := []
		for end in ["", "-back"]:
			var image := Image.new()
			if image.load_svg_from_string(FileAccess.get_file_as_string(folder.path_join("art/svg/sound-%s%s.svg" % [kind, end])), 3.0) == OK:
				image.generate_mipmaps()
				both.append(ImageTexture.create_from_image(image))
		_signs[kind] = both if both.size() == 2 else []
	return _signs[kind]


## A thin ring that runs over the ground as far as the noise was heard, and is gone after a second.
func _draw_own(n: Dictionary) -> void:
	var t := clampf(n.age / 0.6, 0.0, 1.0)
	var r: float = n.far * (1.0 - (1.0 - t) * (1.0 - t))
	var a: float = (0.2 if n.steady else 0.4) * (1.0 - clampf((n.age - 0.6) / 0.5, 0.0, 1.0))
	var line := PackedVector2Array()
	for i in 97:
		var p: Vector2 = n.at + Vector2.from_angle(TAU * i / 96.0) * r
		var at := Vector3(p.x, low + 0.13, p.y)
		if _camera.is_position_behind(at):
			return
		line.append(_camera.unproject_position(at))
	draw_polyline(line, Color(DARK, a * 0.8), 3.5 * _times, true)
	draw_polyline(line, Color(LIGHT, a), 1.5 * _times, true)
