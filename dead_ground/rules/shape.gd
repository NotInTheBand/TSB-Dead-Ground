extends RefCounted
## Looks whether data from outside has the shape of our own. Everything here gives "" or what is wrong.

const FAR := 1.0e7  ## no honest number is larger, apart from INF where our own may be INF, too


## Every field of `like` has to be there with the same kind of value. `free`: fields that somebody else looks at.
static func wrong(what, like: Dictionary, free := []) -> String:
	if not what is Dictionary:
		return "no fields"
	for key in like:
		if not what.has(key):
			return "%s is missing" % key
		if key in free:
			if like[key] != null and what[key] != null and typeof(what[key]) != typeof(like[key]):
				return "%s is of another kind" % key
			continue
		var no := _pair(what[key], like[key])
		if no != "":
			return "%s %s" % [key, no]
	return ""


## The same, and none of the fields may be empty: for lists that are always there.
static func full(what, like: Dictionary) -> String:
	var no := wrong(what, like)
	for key in like:
		if no == "" and what[key] == null:
			no = "%s is empty" % key
	return no


static func _pair(a, b) -> String:
	if a == null or b == null:
		return ""
	var ta := typeof(a)
	if ta != typeof(b) and not (ta in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]):
		return "is of another kind"
	return "has a number that can't be" if not sane(a) else ""


## The same for each entry of a list by id. `ids`: exactly these.
static func each(all, like: Dictionary, ids = null) -> String:
	if not all is Dictionary:
		return "no list"
	if ids != null and all.keys() != ids:
		return "others are in it"
	for id in all:
		if not id is String:
			return "an id that isn't a text"
		var no := wrong(all[id], like)
		if no != "":
			return "%s: %s" % [id.left(40), no]
	return ""


## No number that would send somebody out of the world or a loop on for ever.
static func sane(v, depth := 0) -> bool:
	match typeof(v):
		TYPE_FLOAT:
			return not is_nan(v) and (is_inf(v) or absf(v) < FAR)
		TYPE_VECTOR2:
			return sane(v.x) and sane(v.y)
		TYPE_RECT2:
			return is_finite(v.position.x + v.position.y + v.size.x + v.size.y) and sane(v.position) and sane(v.size)
		TYPE_STRING:
			return v.length() < 4000
		TYPE_ARRAY:
			return depth < 12 and v.size() < 100000 and v.all(func(x): return sane(x, depth + 1))
		TYPE_DICTIONARY:
			return depth < 12 and v.size() < 100000 and v.values().all(func(x): return sane(x, depth + 1))
		TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_FLOAT32_ARRAY:
			for x in v:
				if not sane(x):
					return false
	return true


## Fields that may be there or not and hold a list, in the world's own state.
static func lists(s: Dictionary) -> Array:
	return s.keys().filter(func(k): return s[k] is Dictionary or s[k] is Array)
