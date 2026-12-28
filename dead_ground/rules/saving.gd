extends RefCounted
## A match in the middle, as one dictionary that JSON can hold, and back. docs/BODY.md, "Saving", says how to use it.
## The state itself is packed whole: JSON has no whole numbers, sorts keys and rounds, and then a loaded match would go
## another way than the one that was saved. What a menu wants to show lies beside it, readable.

const VERSION := 1              # raise it when an old save can't go on with the new rules
const MOST := 32 * 1024 * 1024  # bytes, unpacked. A real one has about one
const PLAIN := [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_STRING_NAME, TYPE_VECTOR2, TYPE_ARRAY, TYPE_DICTIONARY,
	TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_VECTOR2_ARRAY]


static func save(w) -> Dictionary:
	var state: Dictionary = w.s.duplicate(true)
	var kept: Dictionary = w.saved.duplicate(true)
	for all in [state, kept]:
		for h in all.heroes.values():
			h.name = ""             # who sits where is settled anew when it is loaded
	var guests := {}
	for g in w.guests:
		if g.has_method("save"):
			guests[g.PART] = g.save()
		elif g.has_method("tick"):
			push_error("Dead Ground: a part of this scene can't be saved: %s" % g.get_script().resource_path)
			return {}
	var body = w.body.save() if w.body.has_method("save") else null
	var raw := var_to_bytes({"s": state, "saved": kept, "over": w.over, "count": w.count, "time": w.time, "turn": w.turn, "dice": w.rng.state,
		"seed": w.rng.seed, "acts": w._acts, "guests": guests, "body": body})
	var players := []
	for h in w.s.heroes.values():
		players.append({"id": h.id, "role": h.role, "health": roundi(h.health), "state": h.state})
	return {"what": "dead_ground", "version": VERSION, "scene": w.scene.id, "scene_is": w.scene_is, "seconds": roundi(w.time), "place": w.sight._place(w, w.s.heroes.values()[0].at),
		"players": players, "long": raw.size(), "sum": _sum(raw), "state": Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_DEFLATE))}


static func print_of(scene: Dictionary) -> String:
	return JSON.stringify(scene).sha256_text().left(16)


static func _sum(raw: PackedByteArray) -> String:
	var c := HashingContext.new()
	c.start(HashingContext.HASH_SHA256)
	c.update(raw)
	return c.finish().hex_encode()


## Why it can't be loaded, for the player, or "". Looks only at what can be read without unpacking.
static func why_not(saved: Dictionary, scene: Dictionary) -> String:
	if not saved.get("what") is String or saved.what != "dead_ground" or not _is_number(saved.get("version")):
		return "This isn't a saved match of Dead Ground."
	if int(saved.version) > VERSION:
		return "This match was saved with a newer version of Dead Ground."
	if int(saved.version) < VERSION:
		return "This match was saved with an older version of Dead Ground and can't go on."
	if not saved.get("scene") is String or saved.scene != scene.id:
		return "This match was saved in another place."
	if not saved.get("scene_is") is String or saved.scene_is != print_of(scene):
		return "This place has changed since the match was saved."
	return ""


## Unpacks and looks through it. {} if it is damaged.
static func open(saved: Dictionary) -> Dictionary:
	if not saved.get("state") is String or not saved.get("sum") is String or not _is_number(saved.get("long")):
		return {}
	if saved.long < 8 or saved.long > MOST or saved.state.length() > MOST:
		return {}
	var packed := Marshalls.base64_to_raw(saved.state)
	if packed.is_empty():
		return {}
	var raw := packed.decompress(int(saved.long), FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != int(saved.long) or _sum(raw) != saved.sum:
		return {}
	var got = bytes_to_var(raw)
	return got if got is Dictionary and _is_plain(got, 0) else {}


static func _is_plain(v, deep: int) -> bool:
	if deep > 24 or not typeof(v) in PLAIN:
		return false
	if v is float:
		return not is_nan(v)
	if v is Vector2:
		return not is_nan(v.x) and not is_nan(v.y)
	if v is Array:
		for x in v:
			if not _is_plain(x, deep + 1):
				return false
	elif v is Dictionary:
		for k in v:
			if not (k is String or k is StringName or k is int) or not _is_plain(v[k], deep + 1):
				return false
	return true


static func _is_number(v) -> bool:
	return v is int or v is float and is_finite(v)


## Has everything that `like` has, and of the same kind. What `like` has as null may be anything.
static func fits(v, like: Dictionary) -> bool:
	if not v is Dictionary:
		return false
	for k in like:
		if not v.has(k):
			return false
		if like[k] == null or typeof(v[k]) == typeof(like[k]):
			continue
		if not (_is_number(v[k]) and _is_number(like[k])):
			return false
	return true


## Puts it into a world that was just set up with the same scene. Gives why it can't, or "".
static func load_into(w, got: Dictionary) -> String:
	var no := "This saved match is damaged."
	if not fits(got, {"s": {}, "saved": {}, "over": {}, "count": w.count, "time": 0.0, "turn": 0, "dice": 0, "seed": 0, "acts": {}, "guests": {}, "body": null}) or not fits(got.count, w.count):
		return no
	# a fresh infected shows which fields one has
	w.infected.add(w, {"id": "_like", "kind": "stander", "at": w.scene.start[0], "facing": 0.0})
	for s in [got.s, got.saved]:
		if not _state_fits(w, s):
			return no
	# some parts are there with the scene, others are set up beside it
	var made: Array = w.guests.filter(func(g): return g.has_method("save"))
	for part in got.guests:
		if made.any(func(g): return g.PART == part):
			continue
		if part != "rules/town":        # never a script that a file names
			return no
		var g = w.lib.of(part).new()
		g.setup(w, 0)
		made.append(g)
	if made.size() != got.guests.size():
		return no
	# from here on everything of the fresh match goes
	for id in w.s.heroes.keys() + w.s.infected.keys():
		w.body.take(id)
	var names := {}
	for h in w.s.heroes.values():
		names[h.id] = h.name
	w.s = got.s
	w.saved = got.saved
	for all in [w.s, w.saved]:
		for h in all.heroes.values():
			h.name = names[h.id]
	w.over = got.over
	w.count = got.count
	w.time = got.time
	w.turn = got.turn
	w.rng.seed = got.seed
	w.rng.state = got.dice
	w._acts = got.acts
	for p in w._news:
		w._news[p] = []
		w._all_tracks[p] = true
	var exact: bool = w.body.has_method("load") and got.body is Dictionary
	if not exact:
		_put_all(w)
	for g in made:
		if not fits(got.guests[g.PART], g.save()) or not g.load(got.guests[g.PART], exact):
			return no
	if exact:
		if not w.body.load(got.body):
			return no
		for g in made:
			if g.has_method("body_is_back"):
				g.body_is_back()
	return ""


static func _state_fits(w, s: Dictionary) -> bool:
	if not fits(s, w.s) or s.heroes.keys() != w.s.heroes.keys() or s.doors.keys() != w.s.doors.keys() or s.spots.keys() != w.s.spots.keys():
		return false
	for part in ["heroes", "doors", "spots"]:
		for id in s[part]:
			if not fits(s[part][id], w.s[part][id].duplicate().merged({"look": null}, true) if part == "heroes" else w.s[part][id]):
				return false
	for h in s.heroes.values():
		if not w.roles.has(h.role) or not w.weapons.has(h.weapon.get("id", "hands")) or h.bag.size() != w.s.heroes[h.id].bag.size() or not (h.look == null or h.look is Vector2):
			return false
		if h.bag.any(func(b): return not b is Dictionary or not b.is_empty() and not _thing_fits(w, b)):
			return false
	for id in s.infected:
		var i = s.infected[id]
		if not fits(i, w.s.infected._like) or not w.kinds.has(i.kind) or i.id != id:
			return false
	for t in s.things.values():
		if not fits(t, {"thing": "", "count": 0, "at": Vector2.ZERO}) or not _thing_fits(w, t):
			return false
	return true


static func _thing_fits(w, t: Dictionary) -> bool:
	return t.get("thing") is String and w.things_data.has(t.thing) and _is_number(t.get("count"))


## For a body that can't be loaded by itself: everybody stands where they were and sets out again.
static func _put_all(w) -> void:
	for id in w.s.doors:
		w.body.door(id, w.s.doors[id].open)
	for h in w.s.heroes.values():
		w.body.put(h.id, "hero", h.at, h.facing, {"role": h.role})
		if h.want.get("to") is Vector2:
			w.body.go(h.id, h.want.to, w.numbers.walk.walk)
	for i in w.s.infected.values():
		w.body.put(i.id, "infected", i.at, i.facing, i.look)
	for id in w._acts:
		w.body.act(id, w._acts[id], 0.0)
