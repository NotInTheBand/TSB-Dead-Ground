extends RefCounted
## The plate carrier: worn on the chest, a place of its own on the card. `h.vest` is {} or
## {"thing", "plates": [front, back], "holds": [pouches, each {} or {"thing", "count"}]}. Off the body it lies about like a
## backpack, with "plates", "holds" and, if somebody put theirs down, "owner".
##
## A plate: 3 whole, 2 and 1 cracked, 0 broken, -1 none there. It stops bullets and nothing else (`stops`, asked only by
## `harm` in rules/crew_world.gd), and only those from its side. The pouches take ammunition only.
## Places are counted on after those of the backpack: POUCH is the first pouch.
## Wishes: {"do": "vest", "how": "fit"}          a spare plate goes in, the worse of the two sides first
##         {"do": "vest", "n", "into"}           rounds from a pocket or the backpack into the pouches, or from there out
##         {"do": "vest", "how": "drop"}

const POUCH := 30
const WHOLE := 3
const PLATE := "plate"


## How many pouches this has. 0: it isn't a plate carrier.
static func pouches_of(w, thing: String) -> int:
	return int(w.things_data.get(thing, {}).get("vest", 0))


static func is_ammo(w, thing: String) -> bool:
	return w.things_data.get(thing, {}).get("ammo", false)


static func put_on(w, h: Dictionary, thing: String, from := {}) -> void:
	h.vest = {"thing": thing, "plates": from.get("plates", w.things_data[thing].get("plates", [WHOLE, WHOLE])).duplicate(), "holds": from.get("holds", []).duplicate(true)}
	h.vest.holds.resize(pouches_of(w, thing))
	for n in h.vest.holds.size():
		if h.vest.holds[n] == null:
			h.vest.holds[n] = {}
	h.vest.plates = h.vest.plates.map(func(p): return int(p))
	# loose rounds go where they belong
	for list in w.things._lists(h):
		for n in list.size():
			if list[n].get("count", 0) > 0 and is_ammo(w, list[n].thing):
				list[n].count = w.things.put(w, h.vest.holds, list[n].thing, list[n].count)
				if list[n].count == 0:
					list[n] = {}


## One out of a crate or from a hook: worn at once by whoever has none, else it lies beside them.
static func found(w, h: Dictionary, thing: String, how := {}) -> void:
	w.count.found += 1
	var at: Vector2 = w.body.nearest(h.at, h.at + Vector2.from_angle(w.rng.randf() * TAU) * 0.7) if w.body.has_method("nearest") else h.at
	var id: String = w.things.lay(w, thing, 1, at, how)
	if h.vest.is_empty():
		wear(w, h, id)
	else:
		w.tell(h.id, {"kind": "no", "text": "You wear one already. It lies beside you"})


static func verbs(w, h: Dictionary, id: String, t: Dictionary) -> Array:
	var called: String = w.things_data[t.thing].name
	var all := [w.things._verb("take", ("Put it on: %s" if h.vest.is_empty() else "Take this one instead: %s") % called, 1.2)]
	if goods(w, t).any(func(b): return b.get("count", 0) > 0):
		all.append(w.things._verb("from_pack", "Take something out of it", w.numbers.bag.out))
	# a friend's own isn't put on by a click that wanted a few rounds
	if t.get("owner", "") not in ["", h.id] and w.s.heroes.has(t.owner):
		all.reverse()
	return all


static func wear(w, h: Dictionary, id: String) -> void:
	var t: Dictionary = w.s.things[id]
	var old: Dictionary = h.vest
	w.s.things.erase(id)
	h.things.erase(id)
	if not old.is_empty():		# its rounds change over with it
		h.vest = {}
		var over: Array = old.holds.duplicate(true)
		put_on(w, h, t.thing, t)
		var falls := []
		for b in over:
			var left: int = b.get("count", 0)
			for list in [h.vest.holds, h.bag, h.pack.get("holds", [])]:
				if left > 0:
					left = w.things.put(w, list, b.thing, left)
			if left > 0:
				falls.append({"thing": b.thing, "count": left})
		w.things.lay(w, old.thing, 1, t.at, {"plates": old.plates, "holds": over.map(func(_b): return {})})
		w.pack.spill(w, h, falls, "Its pouches hold less. On the ground")
	else:
		put_on(w, h, t.thing, t)
	w.tell(h.id, {"kind": "found", "thing": t.thing, "count": 1})


# ---------------------------------------------------------------- a bullet

## What of it gets through. `from`: where the shot came from. `plates` changes.
static func through(w, plates: Array, facing: float, at: Vector2, from: Vector2) -> Dictionary:
	var n: Dictionary = w.numbers.vest
	var side := 0 if absf(angle_difference(facing, (from - at).angle())) <= PI / 2.0 else 1
	var was: int = plates[side]
	if was <= 0:
		return {"share": 1.0, "side": side, "is": ""}
	plates[side] = 2 if was == WHOLE else (0 if was == 1 or w.rng.randf() < n.breaks else 1)
	return {"share": n.whole if was == WHOLE else n.cracked, "side": side, "is": "cracked" if was == WHOLE else ("broken" if plates[side] == 0 else "")}


## For a player: how much harm is left of a bullet.
static func stops(w, h: Dictionary, harm: float, from: Vector2) -> float:
	if h.vest.is_empty() or h.at.distance_to(from) < 0.01:
		return harm
	var one := through(w, h.vest.plates, h.facing, h.at, from)
	if one.share < 1.0:
		w.tell(h.id, {"kind": "plate", "side": one.side, "is": one.is})
	if one.is == "broken" and w.level == "easy":
		var has: bool = w.things.has(h, PLATE) > 0
		w.tell(h.id, {"kind": "say", "who": h.id, "name": h.name, "how": "near", "text": "%s plate is gone. %s" % [["My front", "My back"][one.side], "I have a spare one." if has else "I need another one."], "seconds": 4.0, "at": w.plain(h.at), "off": 0.0})
	return harm * one.share


## For a soldier whom nobody leads: he came with one of his own. The others have theirs in rules/gear.gd.
static func stops_man(w, id: String, harm: float, facing: float, at: Vector2, from: Vector2) -> float:
	var all: Dictionary = w.s.get_or_add("plates", {})
	return harm * through(w, all.get_or_add(id, [WHOLE, WHOLE]), facing, at, from).share


# ---------------------------------------------------------------- a new plate

static func worst(vest: Dictionary) -> int:
	return 0 if vest.plates[0] <= vest.plates[1] else 1


## Why no plate can go in. "" if one can.
static func why_not(w, h: Dictionary, on: Dictionary) -> String:
	if on.vest.is_empty():
		return "It goes into a plate carrier"
	if on.vest.plates.min() >= WHOLE:
		return "Both plates are whole"
	return "" if w.things.has(h, PLATE) > 0 else "You have no spare plate"


static func fit(w, h: Dictionary) -> String:
	var no := why_not(w, h, h)
	if no != "":
		return no
	if h.doing.get("how", "") == "fit":
		return ""
	w.things._stop(w, h)
	w.things._do(w, h, "fit", "New plate", w.numbers.vest.fit, "", h.at)
	return ""


static func friend_verb(w) -> Dictionary:
	return w.things._verb("fit", "Put in a new plate", w.numbers.vest.fit_friend)


static func fitted(w, h: Dictionary, on: Dictionary) -> void:
	var no := why_not(w, h, on)
	if no != "":
		w.tell(h.id, {"kind": "no", "text": no})
		return
	w.things.spend(h, PLATE, 1)
	var side := worst(on.vest)
	on.vest.plates[side] = WHOLE
	w.tell(on.id, {"kind": "plate", "side": side, "is": "whole"})


# ---------------------------------------------------------------- pouches

static func wish(w, h: Dictionary, what: Dictionary) -> String:
	if h.vest.is_empty():
		return "You wear no plate carrier"
	match str(what.get("how", "")):
		"fit":
			return fit(w, h)
		"drop":
			w.things._stop(w, h)
			h.doing = {}
			w.things.lay(w, h.vest.thing, 1, h.at, {"plates": h.vest.plates, "holds": h.vest.holds, "owner": h.id})
			h.vest = {}
			w.act(h.id, "stand")
			return ""
	var n := int(what.get("n", -1))
	var into := int(what.get("into", -1))
	if n >= POUCH:
		n -= POUCH
		if n >= h.vest.holds.size() or h.vest.holds[n].is_empty():
			return "Nothing there"
		var side := h.bag as Array
		var at := into
		if into >= h.bag.size():
			side = h.pack.get("holds", [])
			at -= h.bag.size()
		if into >= POUCH or at >= side.size():
			return "It is there already"
		var b: Dictionary = h.vest.holds[n]
		if at >= 0 and side[at].is_empty():
			side[at] = b
			h.vest.holds[n] = {}
			return ""
		if at >= 0 and side[at].thing != b.thing:
			return "There is something in that place"
		var before: int = b.count
		for list in w.things._lists(h):
			b.count = w.things.put(w, list, b.thing, b.count)
		if b.count == 0:
			h.vest.holds[n] = {}
		return "" if b.count < before else "No room for it"
	var from: Array = h.bag
	if n >= h.bag.size():
		from = h.pack.get("holds", [])
		n -= h.bag.size()
	if n < 0 or n >= from.size() or from[n].is_empty():
		return "Nothing there"
	if from[n].thing == PLATE:
		return fit(w, h)
	if not is_ammo(w, from[n].thing):
		return "Only ammunition goes into the pouches"
	var had: int = from[n].count
	from[n].count = w.things.put(w, h.vest.holds, from[n].thing, had)
	var left: int = from[n].count
	if left == 0:
		from[n] = {}
	return "" if left < had else "The pouches are full"


# ---------------------------------------------------------------- what others can take out

## The rounds in the pouches and the whole plates, each like a place of a backpack: {"thing", "count"}.
static func goods(_w, vest: Dictionary) -> Array:
	var all: Array = vest.get("holds", []).duplicate()
	for p in vest.get("plates", []):
		all.append({"thing": PLATE, "count": 1} if p == WHOLE else {})
	return all


## `n` as in `goods`. {} if it is gone.
static func lift(w, vest: Dictionary, n: int) -> Dictionary:
	if n < vest.holds.size():
		return w.pack.lift(w, vest.holds, n)
	if vest.plates[n - vest.holds.size()] != WHOLE:
		return {}
	vest.plates[n - vest.holds.size()] = -1
	return {"thing": PLATE, "count": 1}


static func put_back(vest: Dictionary, n: int, one: Dictionary) -> void:
	if n < vest.holds.size():
		vest.holds[n] = one
	else:
		vest.plates[n - vest.holds.size()] = WHOLE


# ---------------------------------------------------------------- seen, and kept

## For `me.vest` in the view.
static func seen(h: Dictionary):
	if h.vest.is_empty():
		return null
	return {"thing": h.vest.thing, "plates": h.vest.plates.duplicate(), "holds": h.vest.holds.map(func(b): return null if b.is_empty() else {"thing": b.thing, "count": b.count})}


static func is_plates(p) -> bool:
	return p is Array and p.size() == 2 and p.all(func(x): return x is int and x >= -1 and x <= WHOLE)


static func is_sane(w, v, is_thing: Callable) -> bool:
	return v is Dictionary and v.get("thing") is String and pouches_of(w, v.thing) > 0 and is_plates(v.get("plates")) and v.get("holds") is Array and v.holds.size() == pouches_of(w, v.thing) \
		and v.holds.all(func(b): return b is Dictionary and (b.is_empty() or is_thing.call(w, b) and not b.has("holds") and is_ammo(w, b.thing)))
