extends RefCounted
## A body as another game would be: it can only do what docs/BODY.md asks at least, its cars have a mind of their own
## (slow to answer, never quite on the line), and nobody can stop one at once.

var inner
var _wheels
var _cars := {}
var _dice := RandomNumberGenerator.new()


func _init(lib) -> void:
	inner = lib.of("body_yard/ground").new()
	_wheels = lib.of("body_yard/wheels")


func setup(s: Dictionary) -> void:
	inner.setup(s)


func put(id: String, kind: String, at: Vector2, f: float, look: Dictionary) -> void:
	if kind == "car":
		var c = _wheels.new()
		c.setup(at, f, look.long, 1.8, 6.0)
		_cars[id] = c
	else:
		inner.put(id, kind, at, f, look)


func take(id: String) -> void:
	_cars.erase(id)
	inner.take(id)


func where(id: String) -> Vector2:
	return _cars[id].at + _cars[id].at.rotated(1.0).normalized() * 0.15 if _cars.has(id) else inner.where(id)


func facing(id: String) -> float:
	return _cars[id].facing if _cars.has(id) else inner.facing(id)


func go(id: String, to: Vector2, speed: float) -> void:
	inner.go(id, to, speed)


func drive(id: String, points: Array, speed: float) -> void:
	_cars[id].drive(points, speed)


func stop(id: String) -> void:
	if _cars.has(id):
		_cars[id].pace(0.0)
	else:
		inner.stop(id)


func is_going(id: String) -> bool:
	return _cars[id].is_going() if _cars.has(id) else inner.is_going(id)


func turn(id: String, a: float, s: float) -> void:
	inner.turn(id, a, s)


func act(id: String, m: String, s: float) -> void:
	inner.act(id, m, s)


func sees(a: Vector2, b: Vector2) -> bool:
	return inner.sees(a, b)


func shot(a: Vector2, b: Vector2) -> bool:
	return inner.shot(a, b)


func way(a: Vector2, b: Vector2) -> float:
	return inner.way(a, b)


func door(id: String, open: bool) -> void:
	inner.door(id, open)


func is_inside(at: Vector2) -> String:
	return inner.is_inside(at)


func tick(dt: float) -> void:
	inner.tick(dt)
	for c in _cars.values():
		c.tick(dt)
