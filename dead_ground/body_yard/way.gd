extends Control
## Where to go: a mark for the newest open goal that has a place (`at` in `view.goals`). Over the place while it is in the
## window, else at the edge with an arrow toward it. Beside it stands how far it is.
##   take(view)   frame(dt, camera, me, room, keep_off)

const GOLD := Color("#ffd257")
const DARK := Color("#0a0e12")

var goal := {}				# {id, text, at}
var spot := Vector2.INF		# where the mark is in the window, INF: none
var outside := false
var _way := Vector2.UP
var _far := 0.0
var _time := 0.0
var _ring := PackedVector2Array()
var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = ThemeDB.fallback_font


func take(view: Dictionary) -> void:
	goal = {}
	for g in view.get("goals", []):
		var at = g.get("at")
		if not g.get("done", false) and at is Array and at.size() >= 2:
			goal = {"id": g.id, "text": g.get("text", ""), "at": Vector2(at[0], at[1])}		# the newest one counts


## `room`: the part of the window in which the mark may be. `keep_off`: a plate in it that stays free.
func frame(dt: float, camera: Camera3D, me: Vector2, room: Rect2, keep_off := Rect2()) -> void:
	_time += dt
	spot = Vector2.INF
	_ring = PackedVector2Array()
	queue_redraw()
	if goal.is_empty():
		return
	_far = me.distance_to(goal.at)
	if _far < 2.5:
		return
	var s := _scale()
	var inside := room.grow(-34.0 * s)
	var p := Vector3(goal.at.x, 2.2, goal.at.y)
	outside = camera.is_position_behind(p)
	if not outside:
		spot = camera.unproject_position(p)
		outside = not inside.has_point(spot)
	if outside:
		# A straight line on the ground is a straight line in the window. So a step toward the goal that surely lies
		# before the camera says the direction, also for a goal behind it, and however the camera is turned
		var o := camera.global_position
		var look := -camera.global_basis.z
		var middle := o + look * (-o.y / minf(look.y, -0.05))
		var on_ground := Vector2(middle.x, middle.z)
		var step := (goal.at as Vector2 - on_ground).limit_length(o.y * 0.35)
		var a := camera.unproject_position(middle)
		var b := camera.unproject_position(Vector3(on_ground.x + step.x, 0.0, on_ground.y + step.y))
		_way = (b - a).normalized() if a.distance_to(b) > 0.01 else Vector2.UP
		spot = _to_edge(inside, _way)
	if keep_off.has_area() and keep_off.grow(30.0 * s).has_point(spot):
		spot.y = keep_off.end.y + 34.0 * s
	if not outside:
		for i in 25:
			var c := Vector2.from_angle(TAU * i / 24.0) * 0.9
			_ring.append(camera.unproject_position(Vector3(goal.at.x + c.x, 0.05, goal.at.y + c.y)))


func _to_edge(r: Rect2, way: Vector2) -> Vector2:
	var c := r.get_center()
	var t := INF
	if absf(way.x) > 0.0001:
		t = minf(t, r.size.x * 0.5 / absf(way.x))
	if absf(way.y) > 0.0001:
		t = minf(t, r.size.y * 0.5 / absf(way.y))
	return c + way * t


func _scale() -> float:
	return maxf(get_viewport().get_visible_rect().size.y / 1080.0, 0.67)


func _draw() -> void:
	if spot == Vector2.INF:
		return
	var s := _scale()
	if _ring.size() > 2:
		draw_polyline(_ring, Color(DARK, 0.8), 7.0 * s, true)
		draw_polyline(_ring, GOLD, 3.0 * s, true)
	var at := spot + (Vector2(0, -6.0 * s * absf(sin(_time * 2.4))) if not outside else Vector2.ZERO)
	var r := 13.0 * s
	if outside:
		var side := _way.orthogonal()
		_shape([at + _way * 30.0 * s, at + _way * 12.0 * s + side * 12.0 * s, at + _way * 12.0 * s - side * 12.0 * s], s)
		draw_circle(at, r + 2.5 * s, DARK, true, -1.0, true)
		draw_circle(at, r, GOLD, true, -1.0, true)
		draw_circle(at, r * 0.42, DARK, true, -1.0, true)
	else:
		_shape([at + Vector2(0, r * 1.3), at + Vector2(r, 0), at + Vector2(0, -r * 1.3), at + Vector2(-r, 0)], s)
		draw_circle(at, r * 0.32, DARK, true, -1.0, true)
	var text := "%d m" % roundi(_far)
	var big := int(19.0 * s)
	var wide := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	# the words stand toward the middle of the window, away from the arrow
	var to := at + Vector2(-wide * 0.5, -r * 1.3 - 8.0 * s)
	if outside:
		var mid := at - _way * (r + 8.0 * s + (wide * 0.5 * absf(_way.x) + big * 0.5 * absf(_way.y)))
		to = mid + Vector2(-wide * 0.5, big * 0.35)
	draw_string_outline(_font, to, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, int(7.0 * s), DARK)
	draw_string(_font, to, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color("#fff2c8"))


func _shape(points: Array, s: float) -> void:
	var p := PackedVector2Array(points)
	var ring := p.duplicate()
	ring.append(p[0])
	ring.append(p[1])
	draw_polyline(ring, DARK, 6.0 * s, true)
	draw_colored_polygon(p, GOLD)
