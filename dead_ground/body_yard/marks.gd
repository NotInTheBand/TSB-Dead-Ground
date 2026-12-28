extends Control
## What one's own person hears from outside of what they see: a ring around them with a short arc toward each noise.
## Longer and stronger: louder. Wider: less sure where it was. A small sign beside it says what it may have been, by its
## shape. It all comes from the news (`noise`, `say`), so it knows no more than the ears do, and never from what is played.
##   heard(what, at, off, loud)   frame(dt, camera, me, facing)   wipe()

const MOST := 6
const LASTS := 2.0
const RING := 45.0			# radius in points of a window 720 high
const INK := Color("#f4ead0")
const EDGE := Color(0.03, 0.045, 0.06)
const THEIRS := Color("#f0a070")		# the infected, who have a sign of their own as well
const KINDS := {
	"step": "steps", "shot": "shot", "glass": "glass", "break": "glass", "crowbar": "glass", "crash": "glass",
	"door": "door", "doors": "door", "knock": "door", "beat": "door", "gate": "door",
	"voice": "voice", "call": "voice", "say": "voice", "scream": "voice", "radio": "voice", "hiss": "voice",
	"engine": "car", "start": "car", "horn": "car", "alarm": "car",
	"groan": "dead", "shuffle": "dead", "cloth": "dead", "grabbed": "dead",
}

var on := true
var _marks := []			# {kind, at, off, loud, age, way, wide}
var _me := Vector2.ZERO
var _mid := Vector2.ZERO
var _flat := 0.79			# how much the ground is foreshortened up the window
var _times := 1.0
var _seen := 0.0			# the ring itself, faint while there is something on it


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func heard(what: String, at: Vector2, off: float, loud: float) -> void:
	if not on or off <= 0.0 or at.distance_to(_me) < 0.5:
		return
	loud = clampf(loud, 0.0, 1.0)
	var kind: String = KINDS.get(what, "")
	var way := (at - _me).angle()
	var far := at.distance_to(_me)
	var wide := clampf(atan(off / maxf(far, 1.0)) * 0.55, 0.13, 0.62)
	# the same from the same side is one noise that goes on
	for m in _marks:
		if m.kind == kind and absf(angle_difference(m.way, way)) < 0.6:
			var new := clampf(0.35 + m.age, 0.0, 1.0)
			m.way = lerp_angle(m.way, way, new)
			m.at = at
			m.loud = maxf(loud, m.loud * (1.0 - m.age / LASTS))
			m.wide = lerpf(m.wide, wide, new)
			m.age = 0.0
			return
	_marks.append({"kind": kind, "at": at, "loud": loud, "age": 0.0, "way": way, "wide": wide})
	if _marks.size() > MOST:
		var least = _marks[0]
		for m in _marks:
			if m.loud * (1.0 - m.age / LASTS) < least.loud * (1.0 - least.age / LASTS):
				least = m
		_marks.erase(least)


func frame(dt: float, camera: Camera3D, me: Vector2, high := 1.0) -> void:
	_me = me
	_mid = camera.unproject_position(Vector3(me.x, high, me.y))
	_times = size.y / 720.0
	_flat = sin(-camera.rotation.x)
	var any := not _marks.is_empty()
	for m in _marks.duplicate():
		m.age += dt
		if m.age >= LASTS:
			_marks.erase(m)
	_seen = move_toward(_seen, 1.0 if not _marks.is_empty() else 0.0, dt * 3.0)
	if any or _seen > 0.0:
		queue_redraw()


func wipe() -> void:
	_marks.clear()
	_seen = 0.0
	queue_redraw()


func _spot(way: float, r: float) -> Vector2:
	return _mid + Vector2(cos(way), sin(way) * _flat) * r * _times


func _arc(way: float, wide: float, r: float, thick: float, c: Color) -> void:
	var points := PackedVector2Array()
	for i in 17:
		points.append(_spot(way + wide * (i / 8.0 - 1.0), r))
	draw_polyline(points, c, thick * _times, true)


func _draw() -> void:
	if not on or _seen <= 0.0:
		return
	_arc(0.0, PI, RING, 3.0, Color(EDGE, 0.16 * _seen))
	_arc(0.0, PI, RING, 1.0, Color(INK, 0.3 * _seen))
	for m in _marks:
		var old := smoothstep(0.35, 1.0, m.age / LASTS)
		var strong: float = clampf(0.35 + m.loud * 0.65, 0.0, 1.0)
		var a := (1.0 - old) * lerpf(0.62, 1.0, m.loud)
		var c := THEIRS if m.kind == "dead" else INK
		var wide: float = m.wide * lerpf(0.75, 1.25, m.loud)
		var thick := lerpf(3.0, 8.0, strong)
		var r := RING + thick * 0.5 + 6.0 * (1.0 - smoothstep(0.0, 0.18, m.age))		# it jumps in, so that the eye catches it
		_arc(m.way, wide + 0.03, r, thick + 3.5, Color(EDGE, 0.85 * a))
		_arc(m.way, wide, r, thick, Color(c, a))
		var tip := [_spot(m.way - 0.07, r + thick * 0.5), _spot(m.way, r + thick * 0.5 + 5.0 + 4.0 * strong), _spot(m.way + 0.07, r + thick * 0.5)]
		draw_colored_polygon(PackedVector2Array(tip), Color(c, a))
		if m.kind != "":
			_sign(m.kind, _spot(m.way, r + thick * 0.5 + 24.0), Color(c, a), Color(EDGE, 0.8 * a))


## Seven signs that differ in shape, drawn into a dark round plate, so that they hold on snow and on dark alike.
func _sign(kind: String, at: Vector2, c: Color, under: Color) -> void:
	var s := _times
	draw_circle(at, 12.0 * s, under, true, -1.0, true)
	var line := func(points: Array, w := 2.0):
		var p := PackedVector2Array()
		for q in points:
			p.append(at + q * s)
		draw_polyline(p, c, w * s, true)
	match kind:
		"steps":		# two prints
			for x in [Vector2(-3.4, 2.4), Vector2(3.4, -2.4)]:
				draw_circle(at + (x + Vector2(0, -2.6)) * s, 2.5 * s, c, true, -1.0, true)
				draw_circle(at + (x + Vector2(0, 2.7)) * s, 1.7 * s, c, true, -1.0, true)
		"voice":		# a bubble
			draw_circle(at + Vector2(0, -1) * s, 6.0 * s, c, false, 2.0 * s, true)
			line.call([Vector2(-2.5, 4.5), Vector2(-5.5, 8), Vector2(1, 5)])
		"shot":			# a star
			for i in 4:
				var d := Vector2.from_angle(PI * i / 4.0) * (7.5 if i % 2 == 0 else 5.0)
				line.call([-d, d])
		"glass":		# a crack
			line.call([Vector2(-6, -6), Vector2(-1, -2), Vector2(-3, 2), Vector2(3, 6)], 2.4)
			line.call([Vector2(-1, -2), Vector2(6, -5)], 1.8)
			line.call([Vector2(-3, 2), Vector2(-7, 4)], 1.8)
		"door":			# a frame with a leaf that stands open
			line.call([Vector2(-5, 7), Vector2(-5, -7), Vector2(5, -7), Vector2(5, 7)])
			line.call([Vector2(-5, -7), Vector2(1, -4), Vector2(1, 8), Vector2(-5, 7)], 1.8)
		"car":
			line.call([Vector2(-8, 3), Vector2(-7, -1), Vector2(-4, -2), Vector2(-2, -6), Vector2(4, -6), Vector2(6, -2), Vector2(8, 0), Vector2(8, 3), Vector2(-8, 3)])
			for x in [-4.5, 4.5]:
				draw_circle(at + Vector2(x, 4) * s, 2.2 * s, c, true, -1.0, true)
		"dead":			# a crooked one: head sunk to the side, one arm hanging
			draw_circle(at + Vector2(3.5, -5) * s, 2.7 * s, c, true, -1.0, true)
			line.call([Vector2(1.5, -3), Vector2(-1.5, 1), Vector2(-3, 8)], 2.6)
			line.call([Vector2(-1.5, 1), Vector2(3, 8)], 2.2)
			line.call([Vector2(0.5, -2), Vector2(5.5, 1.5), Vector2(6, 4)], 1.8)
