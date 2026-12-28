extends RefCounted
## One car that moves along points, for bodies that have no vehicles of their own.
## The front follows the points and the rear is pulled along, so a bus swings out and nothing turns on the spot.

var at := Vector2.ZERO
var facing := 0.0
var speed := 0.0              # metres a second, below zero backwards

var _half := 1.3              # from the middle to an axle
var _gain := 3.0
var _brake := 5.0
var _wish := 0.0
var _hard := 5.0
var _points := PackedVector2Array()
var _far := PackedFloat32Array()
var _seg := 0
var _s := 0.0
var _slip := Vector2.ZERO     # how far the leading axle still is beside the new points
var _back := false


func setup(where: Vector2, facing_: float, long: float, gain := 3.0, brake := 5.0) -> void:
	at = where
	facing = facing_
	_half = long * 0.31
	_gain = gain
	_brake = brake
	_hard = brake


## Speed below zero: goes backwards along the points.
func drive(points: Array, speed_: float) -> void:
	_points = PackedVector2Array()
	for p in points:
		var v: Vector2 = p if p is Vector2 else Vector2(p[0], p[1])
		if _points.is_empty() or _points[-1].distance_squared_to(v) > 0.0004:
			_points.append(v)
	if _points.size() < 2:
		halt()
		return
	_far = PackedFloat32Array([0.0])
	for i in range(1, _points.size()):
		_far.append(_far[-1] + _points[i].distance_to(_points[i - 1]))
	_back = speed_ < 0.0
	_seg = 0
	_s = 0.0
	_wish = absf(speed_)
	_hard = _brake
	var lead := at + Vector2.from_angle(facing) * (-_half if _back else _half)
	_slip = lead - _on(_half)
	if signf(speed) != (-1.0 if _back else 1.0):
		speed = 0.0


## The same points at another speed. `hard`: how strongly it may brake for it, metres a second in each second.
func pace(speed_: float, hard := 0.0) -> void:
	_wish = absf(speed_)
	_hard = maxf(hard, _brake)


## Stands at once, as after a crash.
func halt() -> void:
	speed = 0.0
	_wish = 0.0
	_points = PackedVector2Array()


## Pushed to a place from outside.
func set_at(where: Vector2, facing_: float) -> void:
	halt()
	at = where
	facing = facing_


func is_going() -> bool:
	return _points.size() > 1


func tick(dt: float) -> void:
	if _points.size() < 2:
		speed = 0.0
		return
	var now := absf(speed)
	var left := _far[-1] - _s
	# Rolls to the last point instead of stopping dead there.
	var aim := minf(_wish, sqrt(2.0 * _brake * 0.8 * maxf(left, 0.0)) + 0.15)
	now = minf(now + _gain * dt, aim) if aim > now else maxf(now - _hard * dt, aim)
	var step := now * dt
	speed = -now if _back else now
	if step <= 0.0:
		return
	_s = minf(_s + step, _far[-1])
	_slip = _slip.move_toward(Vector2.ZERO, step * 0.35)
	var lead := _on(_s + _half) + _slip
	var way := -1.0 if _back else 1.0
	var trail := at - Vector2.from_angle(facing) * _half * way
	var bar := lead - trail
	if bar.length_squared() < 0.0001:
		bar = Vector2.from_angle(facing) * way
	bar = bar.normalized() * _half
	at = lead - bar
	facing = (bar * way).angle()
	if _s >= _far[-1] - 0.05:
		_points = PackedVector2Array()
		speed = 0.0


func _on(s: float) -> Vector2:
	var n := _points.size()
	while _seg < n - 2 and _far[_seg + 1] < s:
		_seg += 1
	while _seg > 0 and _far[_seg] > s:
		_seg -= 1
	var a := _points[_seg]
	var b := _points[_seg + 1]
	return a + (b - a) * ((s - _far[_seg]) / (_far[_seg + 1] - _far[_seg]))      # also straight on behind the last point


## Whether the points out of a save fit together.
func is_whole() -> bool:
	return _points.is_empty() or _points.size() > 1 and _far.size() == _points.size() and _seg >= 0 and _seg < _points.size() - 1
