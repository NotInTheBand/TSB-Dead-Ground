extends RefCounted
## Saves a scene in the middle, builds it anew, loads, and plays on with the same input: every tick has to be the same.
## Everything goes through the text that a save really is, so whatever isn't plain data shows up here.

var keep = load("res://dead_ground/rules/keep.gd").new()
var shapes := {}  ## for looking at: what kinds of values the rules remember


## parts: Callable -> {name: rule}, asked anew after `again` has built the scene. go: Callable(step), one tick with its input.
## Gives back what went wrong, "" for nothing.
func twice(parts: Callable, again: Callable, go: Callable, ticks: int) -> String:
	var texts := {}
	var all: Dictionary = parts.call()
	for name in all:
		var now: Dictionary = keep.plainly(all[name].save())
		if not keep.is_plain(now):
			return "%s isn't plain data: %s" % [name, keep.odd(now)]
		texts[name] = keep.to_text(now)
	var course := []
	var states := []
	for i in ticks:
		go.call(i)
		course.append(_print_of(parts.call()))
	var last := _state(parts.call())
	again.call()
	all = parts.call()
	for name in all:
		var data: Variant = keep.from_text(texts[name])
		if data == null:
			return "%s isn't taken as text" % name
		if not all[name].load(data):
			return "%s doesn't take its own save" % name
	for i in ticks:
		go.call(i)
		var now := _print_of(parts.call())
		for name in now:
			if now[name] != course[i][name]:
				return "%s differs at tick %d of %d" % [name, i, ticks]
	return "" if _state(parts.call()) == last else "differs at the end"


func _print_of(all: Dictionary) -> Dictionary:
	var out := {}
	for name in all:
		out[name] = hash(var_to_bytes(keep.plainly(all[name].save())))
	return out


func _state(all: Dictionary) -> Dictionary:
	var out := {}
	for name in all:
		out[name] = var_to_bytes(keep.plainly(all[name].save()))
	return out


## Notes the kinds of values under each path. Ids and lanes become "*".
func note(path: String, value: Variant, names: Array) -> void:
	var kind := type_string(typeof(value))
	shapes.get_or_add(path, {})[kind] = value if not (value is Dictionary or value is Array) else value.size()
	if value is Dictionary:
		for key in value:
			note(path + "." + (str(key) if str(key) in names else "*"), value[key], names)
	elif value is Array:
		for one in value:
			note(path + "[]", one, names)
