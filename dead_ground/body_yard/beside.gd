extends Control
## Puts the card's small window with the verbs beside the thing one stands at, with a line to it. Never over a person,
## one's own ring or the card: it takes the side where the least is in the way, and stays there while that is good enough.

const EDGE := Color(0.03, 0.045, 0.06, 0.75)
const INK := Color("#e6dfb8")

var _what := ""
var _side := -1
var _now := Vector2.INF
var _from := Vector2.INF
var _box := Rect2()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func rest() -> void:
	if _what != "":
		_what = ""
		_side = -1
		_now = Vector2.INF
		queue_redraw()


## `at`: the thing in the window. `big`: size of the small window. `busy`: [Rect2, how bad it is to cover it]. Gives its place.
func place(dt: float, what: String, at: Vector2, big: Vector2, busy: Array, room: Rect2) -> Vector2:
	if what != _what:
		_what = what
		_side = -1
		_now = Vector2.INF
	var s := size.y / 720.0
	var off := 30.0 * s
	var ways := [Vector2(off, -big.y * 0.5), Vector2(-big.x - off, -big.y * 0.5), Vector2(-big.x * 0.5, -big.y - off * 1.4), Vector2(-big.x * 0.5, off),
		Vector2(off, -big.y - off), Vector2(-big.x - off, -big.y - off), Vector2(off, off), Vector2(-big.x - off, off),
		Vector2(off * 3.4, -big.y * 0.5), Vector2(-big.x - off * 3.4, -big.y * 0.5), Vector2(-big.x * 0.5, -big.y - off * 4.0)]
	var best := 0
	var least := INF
	var kept := INF
	for i in ways.size():
		var r := Rect2(at + ways[i], big)
		var into := Rect2(r.position.clamp(room.position, (room.end - big).max(room.position)), big)
		var bad: float = i * 0.03 + r.position.distance_to(into.position) / (60.0 * s)
		if into.has_point(at):
			bad += 0.6
		for b in busy:
			var cut: Rect2 = into.intersection(b[0])
			if cut.has_area():
				bad += b[1] * (0.4 + cut.get_area() / maxf(minf(b[0].get_area(), big.x * big.y), 1.0))
		if i == _side:
			kept = bad
		if bad < least:
			least = bad
			best = i
	if _side < 0 or kept > least + 0.45:
		_side = best
	var to: Vector2 = (at + ways[_side]).clamp(room.position, (room.end - big).max(room.position))
	_now = to if _now == Vector2.INF else _now.lerp(to, 1.0 - exp(-dt * 14.0))
	_from = at
	_box = Rect2(_now.round(), big)
	queue_redraw()
	return _box.position


func _draw() -> void:
	if _what == "":
		return
	var to := _from.clamp(_box.position, _box.end)
	var s := size.y / 720.0
	if to.distance_to(_from) > 8.0 * s:
		draw_line(_from, to, EDGE, 4.0 * s, true)
		draw_line(_from, to, INK, 1.5 * s, true)
	draw_circle(_from, 5.0 * s, EDGE, true, -1.0, true)
	draw_circle(_from, 3.0 * s, INK, true, -1.0, true)
