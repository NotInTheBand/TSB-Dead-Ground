extends RefCounted
## The shaded copies: what somebody saw once and doesn't see now. Each screen keeps its own.
##   keep(view, sees)  with every new view. `sees` is the ground's sees(a, b), so that a copy behind a wall stays.
##   stale()           {id: as it was last seen, with "age"}
## A copy goes when its place is looked at and nobody is there.

var _kept := {}         # id -> {"what": entry, "time"}
var _now := {}
var _time := 0.0


func keep(view: Dictionary, sees := Callable()) -> void:
	_time = view.time
	_now = view.seen
	# a friend who joined is shown a little ahead of what the host has seen for them (together/guest.gd)
	var me: Dictionary = view.me.get("really", view.me)
	var eyes: Array = view.get("eyes_really", view.get("eyes", [{"x": me.at[0], "z": me.at[1], "look": me.facing, "width": me.sight.wide, "far": me.sight.far, "ear": me.sight.near}]))
	for id in view.seen:
		_kept[id] = {"what": view.seen[id], "time": _time}
	for id in _kept.keys():
		if view.seen.has(id):
			continue
		var there := Vector2(_kept[id].what.at[0], _kept[id].what.at[1])
		for e in eyes:
			var at := Vector2(e.x, e.z)
			if looks_at(at, e.look, {"wide": e.width, "far": e.far, "near": e.ear}, there) and (not sees.is_valid() or sees.call(at, there)):
				_kept.erase(id)
				break


func stale() -> Dictionary:
	var out := {}
	for id in _kept:
		if not _now.has(id):
			var e: Dictionary = _kept[id].what.duplicate()
			e.age = _time - _kept[id].time
			out[id] = e
	return out


func forget() -> void:
	_kept = {}
	_now = {}


## For a save, for JSON. The shade is part of what a player knows.
func save() -> Dictionary:
	var out := {}
	for id in _kept:
		out[id] = {"what": _kept[id].what.duplicate(true), "time": _kept[id].time}
	return out


func load(from: Dictionary) -> void:
	forget()
	for id in from:
		var e = from[id]
		if e is Dictionary and e.get("time") is float and e.get("what") is Dictionary and e.what.get("at") is Array and e.what.at.size() == 2 and e.what.at.all(func(x): return x is float or x is int):
			_kept[id] = e.duplicate(true)


## A little less than what is really seen, so that nobody goes from the shade because of a rounded number.
static func looks_at(at: Vector2, facing: float, sight: Dictionary, there: Vector2) -> bool:
	var far := at.distance_to(there)
	if far < sight.near * 0.9:
		return true
	return far < sight.far * 0.97 and absf(angle_difference(facing, (there - at).angle())) < sight.wide / 2.0 - 0.03
