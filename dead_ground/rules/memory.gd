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
			# a dark house is seen into less far, and whoever is dead went nowhere: only from close by is such a place empty
			var far := minf(e.far, float(_kept[id].what.get("from", e.far)))
			if _kept[id].what.get("state", "") == "dead":
				far = minf(far, e.ear * 2.0)
			if looks_at(at, e.look, {"wide": e.width, "far": far, "near": e.ear}, there) and (not sees.is_valid() or sees.call(at, there)):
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


## A little less than what is really seen, so that nobody goes from the shade because of a rounded number.
static func looks_at(at: Vector2, facing: float, sight: Dictionary, there: Vector2) -> bool:
	var far := at.distance_to(there)
	if far < sight.near * 0.9:
		return true
	return far < sight.far * 0.97 and absf(angle_difference(facing, (there - at).angle())) < sight.wide / 2.0 - 0.03


## The shade is part of a save in the middle: what this player saw and doesn't see now.
func save() -> Dictionary:
	return {"kept": _kept.duplicate(true), "now": _now.duplicate(true), "time": _time}


## "" or why not. It may come from another computer, so only entries that can be drawn.
func load_state(from: Dictionary) -> String:
	if not from.get("kept") is Dictionary or not from.get("now") is Dictionary or not from.get("time") is float or from.kept.size() > 4000:
		return "what was seen isn't in the save"
	for id in from.kept:
		var e = from.kept[id]
		if not id is String or not e is Dictionary or not e.get("time") is float or not e.get("what") is Dictionary or not e.what.get("kind") is String \
				or not e.what.get("look", {}) is Dictionary or not e.what.get("at") is Array or e.what.at.size() != 2 or not e.what.at.all(func(n): return n is float and is_finite(n)):
			return "what was seen can't be read"
	_kept = from.kept.duplicate(true)
	_now = from.now.duplicate(true)
	_time = from.time
	return ""
