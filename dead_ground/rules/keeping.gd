extends RefCounted
## A match saved in the middle: everything that is true, as plain data, and back again. docs/SAVING.md says how it is used.
##   save(w, shades) -> Dictionary                 numbers, texts, lists, places. No name of a player and no node
##   why_not(d, scene) -> String                   "" or why this save can't go on with this scene, before anything is built
##   seats(d) -> [{"id", "role"}]                  whose persons were playing. Who waits in `away` isn't among them
##   load_state(w, d) -> String                    into a world that was just set up with the same scene, all of its guests and
##                                                 the seats of the save. "" or why not: then throw that world away
##   shade(d, player) -> Dictionary                for rules/memory.gd of that player's screen
## A save can be old, damaged or somebody else's. So nothing in it is taken over before it was looked at: what a fresh world
## has serves as the pattern, and whatever is of another kind there is refused. What is missing is taken from the pattern,
## so that a save of yesterday goes on although a rule remembers something more today.

const VERSION := 1              # raise it when an older save can't go on with the rules any more
## What an order and a task may say, where they say it.
const DOES := {"kind": TYPE_STRING, "target": TYPE_STRING, "at": TYPE_VECTOR2, "run": TYPE_BOOL, "how": TYPE_STRING, "label": TYPE_STRING, "seconds": TYPE_FLOAT, "left": TYPE_FLOAT}
## Without these it can't be carried out.
const NEEDS := {"go": ["at", "run"], "use": ["target", "how"], "doing": ["how", "label", "seconds", "done", "target"]}
const DEEPEST := 24
const MOST := 400000            # values in a save
const HUGE := 1000000.0         # no number of ours comes near it. One that does would keep a loop busy for ever
const MOST_EACH := {"infected": 1500, "things": 4000, "talks": 200, "goals": 200, "offers": 100, "flying": 200}


static var library              # lib.gd, which puts itself here


static func save(w, shades := {}) -> Dictionary:
	var out := {"what": "dead_ground", "version": VERSION, "scene": w.scene.id, "print": print_of(w.scene), "time": w.time, "turn": w.turn,
		"dice": w.rng.state, "seats": [], "now": _without_names(w.s), "stove": _without_names(w.saved), "over": w.over.duplicate(true), "count": w.count.duplicate(true),
		"acts": w._acts.duplicate(), "guests": {}, "shades": shades.duplicate(true)}
	for h in w.s.heroes.values():
		out.seats.append({"id": h.id, "role": h.role})
	if w.body.has_method("save"):
		out["body"] = w.body.save()
	for g in w.guests:
		if g.has_method("save"):
			out.guests[g.KIND] = g.save()
	return _keep().plainly(out)


## Names are only shown while somebody plays, never kept.
static func _without_names(s: Dictionary) -> Dictionary:
	var out := s.duplicate(true)
	for list in [out.heroes, out.get("away", {})]:
		for h in list.values():
			h.name = ""
	return out


## A fingerprint of the land and of what lies where. The course and the words may change: they only say what comes next.
static func print_of(scene: Dictionary) -> String:
	var kept := {}
	if scene.has("land"):
		# as in its file: a world that runs has the blocks of its cities among the places (rules/places.gd)
		var land: Dictionary = scene.land.duplicate()
		land.places = land.places.filter(func(e): return not e.has("city"))
		return JSON.stringify([scene.size, land, scene.get("roads")], "", true).sha256_text().left(16)
	for n in ["size", "walls", "windows", "buildings", "doors", "props", "roads"]:
		kept[n] = scene.get(n)
	kept["spots"] = scene.get("spots", []).map(func(x): return [x.id, x.at])
	return JSON.stringify(kept, "", true).sha256_text().left(16)


static func why_not(d: Dictionary, scene: Dictionary) -> String:
	if not d.get("what") is String or d.what != "dead_ground" or not d.get("version") is int:
		return "This isn't a save of Dead Ground."
	if d.version != VERSION:
		return "This was saved with another version of Dead Ground, which kept things in another way."
	if not d.get("scene") is String or d.scene != scene.id:
		return "This save belongs to another scene."
	if not d.get("print") is String or d["print"] != print_of(scene):
		return "The place was changed after this was saved, so nobody would stand where they stood."
	if seats(d).is_empty():
		return "Nobody is in this save."
	return ""


static func seats(d: Dictionary) -> Array:
	var out := []
	for x in d.get("seats") if d.get("seats") is Array else []:
		if x is Dictionary and x.get("id") is String and x.get("role") is String and x.id.length() < 20 and not out.any(func(o): return o.id == x.id):
			out.append({"id": x.id, "role": x.role})
	return out.slice(0, 4)


static func load_state(w, d: Dictionary) -> String:
	var why := why_not(d, w.scene)
	if why != "":
		return why
	why = "This save is damaged: "
	if not d.get("time") is float or not is_finite(d.time) or not d.get("turn") is int or not d.get("dice") is int or _count(d, 0) > MOST:
		return why + "it holds what no save has."
	for n in ["now", "stove", "over", "count", "acts", "guests", "shades"]:
		if not d.get(n) is Dictionary:
			return why + "a part is missing."
	var pattern := _pattern(w)
	var now = _whole(w, d.now, pattern) if not w.places else w.places.whole(w, d.now, pattern, _whole)
	var stove = _whole(w, d.stove, pattern) if not w.places else w.places.whole(w, d.stove, pattern, _whole)
	var count = _like(d.count, w.count)
	if now == null or stove == null or count == null or now.heroes.is_empty() or stove.heroes.is_empty():
		return why + "somebody or something in it can't be."
	if not d.acts.keys().all(func(id): return id is String and d.acts[id] is String):
		return why + "nobody moves like that."
	if w.places:
		w.places.settle(w, now)
	# everybody looks through their own part before anything is changed
	var whole: bool = w.body.has_method("load")
	for g in w.guests:
		if g.has_method("load"):
			for state in [now, stove]:
				var no: String = g.unfit(d.guests[g.KIND], state) if d.guests.get(g.KIND) is Dictionary else "it is missing"
				if no != "":
					return why + "%s: %s." % [g.KIND, no]
	if whole:
		var no: String = w.body.unfit(d.get("body"))
		if no != "":
			return why + no + "."
	for id in now.doors:
		w.body.door(id, now.doors[id].open)
	if whole:
		w.body.load(d.body)
	else:
		_put_all(w, now, d.acts)
	w.s = now
	w.saved = stove
	w.time = d.time
	w.turn = d.turn
	w.rng.state = d.dice
	w.over = d.over.duplicate(true)
	w.count = count
	w._acts = d.acts.duplicate()
	for p in w._news:
		w._news[p] = []
		w._all_tracks[p] = true         # their screen begins anew
	for g in w.guests:
		if g.has_method("load"):
			g.load(d.guests[g.KIND], whole)
	for p in w.players:
		for list in [now.heroes, now.get("away", {}), stove.heroes, stove.get("away", {})]:
			if list.has(p.id):
				list[p.id].name = str(p.get("name", ""))
	return ""


## As one line of text for a file, exact to the last digit, and back: {} if it can't be read (rules/keep.gd).
static func to_text(d: Dictionary) -> String:
	return _keep().to_text(d)


static func from_text(text: String) -> Dictionary:
	var d = _keep().from_text(text)
	return d if d is Dictionary else {}


static func _keep():
	return library.of("rules/keep").new()


static func shade(d: Dictionary, player: String) -> Dictionary:
	var all = d.get("shades")
	return all[player] if all is Dictionary and all.get(player) is Dictionary else {}


# ---------------------------------------------------------------- a body that keeps nothing itself

static func _put_all(w, s: Dictionary, acts: Dictionary) -> void:
	for id in w.s.heroes.keys() + w.s.infected.keys():
		w.body.take(id)
	for h in s.heroes.values():
		w.body.put(h.id, "hero", h.at, h.facing, {"role": h.role})
	# the living first: in a battle of Defilade there may be fewer soldiers left than there were infected
	for dead in [false, true]:
		for i in s.infected.values():
			if (i.state == "dead") == dead:
				w.body.put(i.id, "infected", i.at, i.facing, i.look.merged({"dead": true}) if dead else i.look)
	for id in acts:
		if s.heroes.has(id) or s.infected.has(id):
			w.body.act(id, acts[id], 0.0)


# ---------------------------------------------------------------- looking through it

## A body in which nobody stands.
class Nobody:
	var real
	func put(_id, _kind, _at, _facing, _look) -> void: pass
	func is_inside(at): return real.is_inside(at)
	func act(_id, _what, _at := 0.0) -> void: pass


## A fresh state, and one of each kind that may be missing in it.
static func _pattern(w) -> Dictionary:
	var out: Dictionary = w.s.duplicate(true)
	var id := "a pattern"
	var kept := [w.s.next, w.rng.state]
	var body = w.body
	w.body = Nobody.new()         # nobody has to stand anywhere for this
	w.body.real = body
	w.infected.add(w, {"id": id, "kind": "stander", "at": w.scene.start[0].slice(0, 2)})
	out["_infected"] = w.s.infected[id].duplicate(true)
	w.s.infected.erase(id)
	# a new hero, because one who has played has fields that others may do without
	w.hero.add(w, {"id": id, "role": w.players[0].role}, [0, 0, 0])
	out["_hero"] = w.s.heroes[id]
	w.s.heroes.erase(id)
	for all in [w.s.snow.on, w.s.snow.was, w.s.tracks.from]:
		all.erase(id)
	w.body = body
	w._acts.erase(id)
	w.s.next = kept[0]
	w.rng.state = kept[1]
	return out


## An infected as a pattern, for places that sleep (rules/places.gd).
static func somebody(w) -> Dictionary:
	return _pattern(w)._infected


## The state in `from` if it can be played, or null.
static func _whole(w, from: Dictionary, pattern: Dictionary):
	var plain := pattern.duplicate(true)
	for n in ["_hero", "_infected"]:
		plain.erase(n)
	for n in ["heroes", "infected", "things", "spots", "doors"]:
		if not from.get(n) is Dictionary:
			return null
	for n in MOST_EACH:
		if (from.get(n) is Dictionary or from.get(n) is Array) and from[n].size() > MOST_EACH[n]:
			return null
	var s = _like(from, plain, ["heroes", "infected", "things", "spots", "doors", "course", "crew", "refugees", "defence", "tied", "soldiers", "crowd", "lit", "dark", "snow", "tracks"])
	if s == null or not s.get("course") is Dictionary or not s.course.keys().all(func(id): return id is String):
		return null
	if not s.goals.all(func(g): return g is Dictionary and g.get("id") is String and g.get("text") is String and g.get("done") is bool):
		return null
	if not s.get("lit") is Dictionary or not s.lit.keys().all(func(id): return id is String and s.lit[id] is bool) or s.lit.size() > w.scene.get("buildings", []).size():
		return null
	s.dark = {}
	if from.get("dark") is Dictionary:
		for id in from.dark:
			var of_house: bool = id is String and w.scene.has("land") and w.lib.json_kept("data/tales").houses.get(id.trim_suffix("_lamp"), {}).has("lamp")      # its block may be asleep
			if of_house or w.scene.get("lights", []).any(func(l): return l.get("from", "") is String and l.get("from", "") == str(id)):
				s.dark[str(id)] = true
	# snow and tracks: a save from before there were any begins with those of the scene
	for n in ["snow", "tracks"]:
		s[n] = pattern[n].duplicate(true) if not from.has(n) else from[n].duplicate(true) if _is_snow(n, from[n], w) else null
		if s[n] == null:
			return null
	# what guests keep in the state they look through themselves (`unfit`). A part that is newer than the save begins as in a new match
	for n in ["crew", "refugees", "defence", "tied", "soldiers", "crowd"]:
		if pattern.has(n):
			if not from.get(n, {}) is Dictionary:
				return null
			s[n] = from.get(n, {}).duplicate(true)
			s[n].merge(pattern[n].duplicate(true))
			if n == "crew" and not from.get(n, {}).has("gear"):		# nobody carries what somebody has in the match that runs now
				s[n].gear = {}
	for list in ["heroes", "away"]:
		if not from.get(list, {}) is Dictionary or from.get(list, {}).size() > (4 if list == "heroes" else 8):
			return null
		var all := {}
		for id in from.get(list, {}):
			var h = _hero(w, from[list][id], pattern._hero)
			if h == null or h.id != id:
				return null
			# prints that are gone, and whoever sees for them, are only for the eyes, too
			for serial in h.tracks.keys():
				if not serial is int or not h.tracks[serial] is int or serial < 0 or serial >= s.tracks.n or serial < s.tracks.n - int(w.numbers.snow.most):
					h.tracks.erase(serial)
			for one in h.by.keys():
				if not one is String or not h.by[one] is String:
					h.by.erase(one)
			all[id] = h
		if list == "heroes" or from.has(list):
			s[list] = all
	if not w.boots.is_sane(w, s.get("boots", {}), _is_thing):
		return null
	s.boots = s.get("boots", {}).duplicate(true)
	s.erase("sounding")
	var sounding: Array = w.noise.whole(from.get("sounding"))
	if not sounding.is_empty():
		s.sounding = sounding
	if s.has("stored"):
		s.stored = w.boots.whole(w, s.stored, _is_thing)
	s.stock = w.trade.whole(w, from.get("stock"))
	if s.has("plates") and not (s.plates is Dictionary and s.plates.keys().all(func(id): return id is String and w.vest.is_plates(s.plates[id]))):
		s.erase("plates")
	s.infected = {}
	for id in from.infected:
		var i = _like(from.infected[id], pattern._infected)
		if i == null or i.id != id or not w.kinds.has(i.kind) or not i.state in ["lying", "rising", "idle", "come", "hunt", "grab", "linger", "beat", "dead"]:
			return null
		if i.target != "" and i.state == "grab" and not s.heroes.has(i.target):
			i.target = ""
			i.state = "come"
		s.infected[id] = i
	for part in ["spots", "doors"]:
		s[part] = {}
		for id in from[part]:
			if not pattern[part].has(id):
				return null
		for id in pattern[part]:
			var x = _like(from[part].get(id, pattern[part][id]), pattern[part][id])
			if x == null:
				return null
			s[part][id] = x
	s.things = {}
	for id in from.things:
		var t = from.things[id]
		if not t is Dictionary or not _is_thing(w, t) or not t.get("at") is Vector2:
			return null
		s.things[id] = t.duplicate(true)
	if not s.talks.all(func(t): return t is Dictionary and w.words.talks.has(t.get("id")) and t.get("n") is int and t.n >= 0 and _is_number(t.get("left")) and t.get("who") is String and t.has("at")):
		return null
	return s


static func _is_snow(what: String, x, w) -> bool:
	if not x is Dictionary:
		return false
	if what == "snow":
		return _is_number(x.get("falls")) and _is_table(x.get("on"), TYPE_FLOAT) and _is_table(x.get("was"), TYPE_VECTOR2)
	var most := int(w.numbers.snow.most)
	if not x.get("n") is int or x.n < 0 or not _is_table(x.get("from"), TYPE_VECTOR2) or not x.get("at") is PackedVector2Array or x.at.size() > most or x.at.size() != mini(x.n, most):
		return false
	for list in ["way", "born", "lasts"]:
		if not x.get(list) is PackedFloat32Array or x[list].size() != x.at.size():
			return false
	return x.get("what") is PackedInt32Array and x.what.size() == x.at.size() and not Array(x.what).any(func(k): return k < 0 or k > 3) and not Array(x.lasts).any(func(k): return k <= 0.0)


## Ids, each with a value of this kind.
static func _is_table(x, kind: int) -> bool:
	return x is Dictionary and x.size() < 5000 and x.keys().all(func(k): return k is String and typeof(x[k]) == kind)


## Somebody of this world without what can't be, or null if they can't be at all. For what comes along from the scene
## before (rules/onward.gd).
static func is_thing(w, t: Dictionary) -> bool:
	return _is_thing(w, t)


static func hero(w, h: Dictionary):
	return _hero(w, h, _pattern(w)._hero)


static func _hero(w, from, pattern: Dictionary):
	var h = _like(from, pattern, ["weapon", "other", "bag", "purse", "trade", "pack", "vest", "seen", "spots", "things", "doors", "heard", "tracks", "told"])
	if h == null or not h.get("car", "") is String or not w.roles.has(h.role) or not h.state in ["up", "grabbed", "down", "dead"]:
		return null
	for n in ["weapon", "other"]:
		if not from.get(n) is Dictionary or not from[n].is_empty() and (not w.weapons.has(from[n].get("id")) or not _is_number(from[n].get("rounds"))):
			return null
		h[n] = from[n].duplicate(true)
	if not from.get("bag") is Array or from.bag.size() != pattern.bag.size():
		return null
	h.bag = []
	for b in from.bag:
		if not b is Dictionary or not b.is_empty() and not _is_thing(w, b):
			return null
		h.bag.append(b.duplicate(true))
	h.glance = {}
	h.purse = w.purse.whole(from.purse) if from.has("purse") else w.purse.fresh()
	if h.purse == null:
		return null
	h.trade = {}			# whoever was trading asks again
	h.pack = {}				# a save from before there were any has none
	if from.get("pack") is Dictionary and not from.pack.is_empty():
		if int(w.things_data.get(from.pack.get("thing"), {}).get("pack", 0)) == 0 or not _holds(w, from.pack):
			return null
		h.pack = {"thing": from.pack.thing, "holds": from.pack.holds.duplicate(true)}
	h.vest = {}
	if from.get("vest") is Dictionary and not from.vest.is_empty():
		if not w.vest.is_sane(w, from.vest, _is_thing):
			return null
		h.vest = {"thing": from.vest.thing, "plates": from.vest.plates.duplicate(), "holds": from.vest.holds.duplicate(true)}
	for n in ["seen", "spots", "things", "doors", "heard"]:
		if not from.get(n) is Dictionary:
			return null
		h[n] = from[n].duplicate(true)
	# an order or a task that makes no sense is forgotten: the player gives another one
	for n in ["want", "doing"]:
		for k in h[n]:
			if DOES.has(k) and typeof(h[n][k]) != DOES[k] and not (DOES[k] == TYPE_FLOAT and h[n][k] is int):
				h[n] = {}
				break
		if not h[n].is_empty() and not (h[n].get("kind", h[n].get("how")) is String):
			h[n] = {}
		elif not h[n].is_empty() and not NEEDS.get(h[n].get("kind", "doing"), []).all(func(k): return h[n].has(k)):
			h[n] = {}
	if not _is_number(h.get("quiet_for", 0.0)):
		h.quiet_for = 0.0
	if not _is_number(h.get("dead_for", 0.0)):
		h.dead_for = 0.0
	if not _is_number(h.get("look_round", 0.0)):
		h.erase("look_round")
	h.held = h.held.filter(func(id): return id is String)
	if not h.get("before", h.at) is Vector2:
		h.erase("before")
	# what was seen is only for the eyes: whatever isn't there any more is left out, never a reason to refuse
	for id in h.seen.keys():
		if not id is String or not _is_number(h.seen[id]):
			h.seen.erase(id)
	for id in h.spots.keys():
		if not w.s.spots.has(id):
			h.spots.erase(id)
	for id in h.doors.keys():
		if not w.s.doors.has(id) or not h.doors[id] is Dictionary:
			h.doors.erase(id)
	for id in h.things.keys():
		if not h.things[id] is Dictionary or not _is_thing(w, h.things[id]) or not h.things[id].get("at") is Vector2:
			h.things.erase(id)
	for id in h.heard.keys():
		var e = h.heard[id]
		if not e is Dictionary or not e.get("at") is Vector2 or not _is_number(e.get("off")) or not _is_number(e.get("time")):
			h.heard.erase(id)
	# which prints were looked at, and which hints were given
	h.tracks = {}
	h.told = {}
	if from.get("tracks") is Dictionary:
		for n in from.tracks:
			if n is int and from.tracks[n] is int and n >= 0:
				h.tracks[n] = from.tracks[n]
	if from.get("told") is Dictionary and from.told.size() < 100:
		h.told = from.told.duplicate(true)
	return h


static func _is_number(x) -> bool:
	return x is int or x is float and is_finite(x)


## What is in a backpack: as many places as it has, and no other backpack.
static func _holds(w, t: Dictionary) -> bool:
	if w.vest.pouches_of(w, t.thing) > 0:
		return w.vest.is_sane(w, t, _is_thing)
	var places := int(w.things_data.get(t.thing, {}).get("pack", 0))
	return t.get("holds") is Array and t.holds.size() == places and t.holds.all(func(b): return b is Dictionary and (b.is_empty() or _is_thing(w, b) and not b.has("holds") and int(w.things_data.get(b.thing, {}).get("pack", 0)) == 0))


static func _is_thing(w, t: Dictionary) -> bool:
	return (not t.has("holds") or t.get("thing") is String and _holds(w, t)) and (not t.has("owner") or t.owner is String) and t.get("thing") is String and (w.things_data.has(t.thing) or w.weapons.has(t.thing)) and t.get("count") is int and (t.count > 0 or t.count == 0 and int(w.things_data.get(t.thing, {}).get("places", 1)) > 1) and t.count < 1000


## A copy of `x` in which everything that the pattern has is there and of the same kind. null if something is of another kind.
## An empty list, an empty dictionary or null in the pattern says nothing about what may be in it. `apart`: looked at elsewhere.
static func _like(x, pattern, apart := []):
	if pattern is float and x is int:
		return float(x)
	if pattern is int and x is float and is_finite(x):
		return x
	if typeof(x) != typeof(pattern) and not (pattern == null and (x is Vector2 or x is Array)) and not (pattern is Vector2 and x == null):
		return null
	if not pattern is Dictionary:
		return x.duplicate(true) if x is Array else x
	var out: Dictionary = x.duplicate(true)
	for k in pattern:
		if k in apart:
			continue
		if not x.has(k):
			out[k] = pattern[k].duplicate(true) if pattern[k] is Dictionary or pattern[k] is Array else pattern[k]
		elif pattern[k] != null or x[k] != null:
			var v = _like(x[k], pattern[k])
			if v == null:
				return null
			out[k] = v
	return out


## How many values, with nothing in them that isn't plain. Far too many if there is.
static func _count(x, deep: int) -> int:
	if deep > DEEPEST:
		return MOST + 1
	var n := 1
	match typeof(x):
		TYPE_DICTIONARY:
			for k in x:
				if k is String and k == "dice" and x[k] is int:
					continue             # the state of the dice may be any number
				if not (k is String or k is StringName or k is int or k is float or k is Array or k is Vector2):
					return MOST + 1
				n += _count(x[k], deep + 1)
				if n > MOST:
					break
		TYPE_ARRAY:
			for v in x:
				n += _count(v, deep + 1)
				if n > MOST:
					break
		TYPE_FLOAT, TYPE_INT:
			# INF is "never" and "nowhere" for rules
			if is_nan(x) or absf(x) > HUGE and absf(x) != INF:
				return MOST + 1
		TYPE_VECTOR2:
			if x != Vector2.INF and not (absf(x.x) < HUGE and absf(x.y) < HUGE):
				return MOST + 1
		TYPE_RECT2:
			for v in [x.position.x, x.position.y, x.size.x, x.size.y]:
				if not absf(v) < HUGE:
					return MOST + 1
		TYPE_PACKED_VECTOR2_ARRAY:
			n += x.size()
			for v in x:
				if not (absf(v.x) < HUGE and absf(v.y) < HUGE):
					return MOST + 1
		TYPE_PACKED_FLOAT32_ARRAY:
			n += x.size()
			for v in x:
				if not absf(v) < HUGE:
					return MOST + 1
		TYPE_PACKED_BYTE_ARRAY:
			n += x.size() / 64      # only looked at by the window it belongs to
		TYPE_PACKED_INT32_ARRAY:
			n += x.size()
		TYPE_NIL, TYPE_BOOL, TYPE_STRING, TYPE_STRING_NAME:
			pass
		_:
			return MOST + 1
	return n
