extends RefCounted
## The backpack: a thing one finds, which has a place of its own on the card and holds more things. `h.pack` is {} or
## {"thing", "holds": [as many places as it has, each {} or {"thing", "count"}]}. Off the back it lies about like any other
## thing, with "holds" and, if somebody put theirs down, "owner".
##
## Places are counted on after the pockets: 0 to 5 are pockets, 6 is the first place of the backpack.
## Wishes: {"do": "pack", "n", "into"}   that thing to the other side, `into` a certain place there if it matters (the two swap)
##         {"do": "pack", "how": "drop"}  the whole backpack goes on the ground


## How many places a backpack of this kind has. 0: it isn't one.
static func places_of(w, thing: String) -> int:
	return int(w.things_data.get(thing, {}).get("pack", 0))


static func is_empty(pack: Dictionary) -> bool:
	return pack.get("holds", []).all(func(b): return b.is_empty())


static func _name(w, thing: String) -> String:
	return w.things_data.get(thing, w.weapons.get(thing, {})).get("name", thing)


static func put_on(w, h: Dictionary, thing: String, holds: Array) -> void:
	h.pack = {"thing": thing, "holds": holds.duplicate(true)}
	h.pack.holds.resize(places_of(w, thing))
	for n in h.pack.holds.size():
		if h.pack.holds[n] == null:
			h.pack.holds[n] = {}


## One that was in a crate or a cupboard: worn if it is better than what they have, else it stays beside it.
static func found(w, h: Dictionary, thing: String) -> void:
	var at: Vector2 = h.at
	if w.body.has_method("nearest"):
		at = w.body.nearest(h.at, h.at + Vector2.from_angle(w.rng.randf() * TAU) * 0.7)
	var id: String = w.things.lay(w, thing, 1, at)
	w.count.found += 1
	if places_of(w, thing) > places_of(w, h.pack.get("thing", "")):
		wear(w, h, id)
	else:
		w.tell(h.id, {"kind": "no", "text": "%s. Yours is as good" % _name(w, thing)})


# ---------------------------------------------------------------- one that lies there

static func verbs(w, h: Dictionary, id: String, t: Dictionary) -> Array:
	var all := []
	var owner: String = t.get("owner", "")
	var full := not is_empty(t)
	if h.pack.is_empty():
		all.append(w.things._verb("take", "Put it on: %s" % _name(w, t.thing), 0.8))
	else:
		all.append(w.things._verb("take", "%s: %s" % ["Take this one instead" if places_of(w, t.thing) >= h.pack.holds.size() else "Take the smaller one", _name(w, t.thing)], 1.2))
	if full and not h.pack.is_empty():
		all.append(look_in(w))
	# somebody's own, who is still about: whoever clicks on it wants something out of it, not the whole
	if full and owner != "" and owner != h.id and w.s.heroes.has(owner):
		if all.size() > 1:
			all.reverse()
		else:
			all.push_front(look_in(w))
	return all


## A backpack lying there that holds no more than the one on their back. The key for what is beside you doesn't offer it.
static func is_no_better(w, h: Dictionary, t: Dictionary) -> bool:
	var places := places_of(w, t.thing)
	return places > 0 and not h.pack.is_empty() and places <= h.pack.holds.size()


static func look_in(w) -> Dictionary:
	return w.things._verb("from_pack", "Take from the backpack", w.numbers.bag.out)


## Puts on the one that lies there. Everything goes over by itself, and the old one stays in its place.
static func wear(w, h: Dictionary, id: String) -> void:
	var t: Dictionary = w.s.things[id]
	var old: Dictionary = h.pack
	var places := places_of(w, t.thing)
	w.s.things.erase(id)
	h.things.erase(id)
	put_on(w, h, t.thing, t.get("holds", []))
	w.tell(h.id, {"kind": "found", "thing": t.thing, "count": 1})
	if old.is_empty():
		return
	# what matters most goes over first, so that the least important is what is left over
	var rest: Array = old.holds.duplicate(true)
	var order := range(rest.size())
	order.sort_custom(func(a, b): return [_worth(w, rest[b]), -b] < [_worth(w, rest[a]), -a])
	var falls := []
	for n in order:
		var b := lift(w, rest, n)
		if b.is_empty():
			continue
		if _is_heavy(w, b.thing) and w.things.has({"bag": h.pack.holds, "weapon": {}, "other": {}}, b.thing) > 0:
			falls.append(b)
			continue
		var left: int = w.things.put(w, h.pack.holds, b.thing, b.count, b.get("rounds", -1))
		if left > 0:				# free pockets, before anything falls
			left = w.things.put(w, h.bag, b.thing, left, b.get("rounds", -1))
		if left > 0:
			b.count = left
			falls.append(b)
	w.things.lay(w, old.thing, 1, t.at, {"holds": rest.map(func(_b): return {}), "owner": h.id})
	spill(w, h, falls, "It holds less. On the ground")


## How much somebody would mind if this fell out: what the way on needs, then weapons and what they shoot, then what heals.
static func _worth(w, b: Dictionary) -> int:
	var thing: String = b.get("thing", "")
	var about: Dictionary = w.things_data.get(thing, {})
	if thing == "":
		return -1
	if about.get("stays", false) or about.get("story", false) or thing.ends_with("_key"):
		return 5
	if w.weapons.has(thing) or thing in ["torch", "stim"]:
		return 4
	if about.get("ammo", false) or thing == "dressing":
		return 3
	return 2 if thing in ["tin", "plate"] else 1


## Lays it around their feet, where each can be seen and picked up, and says what it was.
static func spill(w, h: Dictionary, falls: Array, said: String) -> void:
	if falls.is_empty():
		return
	var names := []
	for i in falls.size():
		var b: Dictionary = falls[i]
		var at: Vector2 = h.at + Vector2.from_angle(h.facing + TAU * (i + 0.5) / maxi(falls.size(), 3)) * 0.75
		if w.body.has_method("nearest"):
			at = w.body.nearest(h.at, at)
		w.things.lay(w, b.thing, b.count, at, {"rounds": b.rounds} if b.has("rounds") else {})
		names.append(_name(w, b.thing) + (" x%d" % b.count if b.count > 1 else ""))
	w.tell(h.id, {"kind": "no", "text": "%s: %s" % [said, ", ".join(names)]})


static func _is_heavy(w, thing: String) -> bool:
	return int(w.things_data.get(thing, {}).get("places", 1)) > 1


## Takes out what is in this place, with the other places that something heavy fills. {} if there is nothing.
static func lift(w, list: Array, n: int) -> Dictionary:
	if n < 0 or n >= list.size() or list[n].is_empty():
		return {}
	var b: Dictionary = list[n]
	if _is_heavy(w, b.thing):
		for k in list.size():
			if list[k].get("thing", "") == b.thing:
				if list[k].count > 0:
					b = list[k]
				list[k] = {}
	list[n] = {}
	return b.duplicate(true)


# ---------------------------------------------------------------- one's own

static func wish(w, h: Dictionary, what: Dictionary) -> String:
	if h.pack.is_empty():
		return "You have no backpack"
	if what.get("how", "") == "drop":
		w.things._stop(w, h)
		h.doing = {}
		w.things.lay(w, h.pack.thing, 1, h.at, {"holds": h.pack.holds, "owner": h.id})
		h.pack = {}
		w.act(h.id, "stand")
		return ""
	var pockets: int = h.bag.size()
	var n := int(what.get("n", -1))
	var into := int(what.get("into", -1))
	var out := n >= pockets
	var from: Array = h.pack.holds if out else h.bag
	if out:
		n -= pockets
	if n < 0 or n >= from.size() or from[n].is_empty():
		return "Nothing there"
	if into >= 0:
		if (into >= pockets) == out or into >= pockets + h.pack.holds.size():
			return "It is there already"
		if not out:
			into -= pockets
	var b: Dictionary = from[n]
	var try := {"bag": h.bag.duplicate(true), "pack": h.pack.duplicate(true)}
	if not _move(w, try, out, n, into):
		return "Your pockets are full" if out else "The backpack is full"
	w.things._stop(w, h)
	w.things._do(w, h, "pack_out" if out else "pack_in", "Out of the backpack" if out else "Into the backpack", w.numbers.bag.out if out else w.numbers.bag["in"], "", h.at)
	h.doing.merge({"n": n, "into": into, "thing": b.thing})
	return ""


## From one side to the other. False, and nothing has changed, if it doesn't fit.
static func _move(w, h: Dictionary, out: bool, n: int, into: int) -> bool:
	var a: Array = (h.pack.holds if out else h.bag).duplicate(true)
	var b: Array = (h.bag if out else h.pack.holds).duplicate(true)
	var one := lift(w, a, n)
	if one.is_empty():
		return false
	var there: Dictionary = b[into] if into >= 0 and into < b.size() else {}
	if not there.is_empty() and there.thing != one.thing:
		var other := lift(w, b, into)
		if not _into(w, b, one, into) or not _into(w, a, other, n):
			return false
	elif into >= 0 and there.is_empty():
		if not _into(w, b, one, into):
			return false
	else:
		var left: int = w.things.put(w, b, one.thing, one.count, one.get("rounds", -1))
		if left == one.count:
			return false
		if left > 0:
			one.count = left
			_into(w, a, one, n)
	if out:
		h.pack.holds = a
		h.bag = b
	else:
		h.bag = a
		h.pack.holds = b
	return true


## Into this very place, if it is free and one place is enough. Else wherever it fits. All of it, or false.
static func _into(w, list: Array, one: Dictionary, n: int) -> bool:
	if n >= 0 and n < list.size() and list[n].is_empty() and not _is_heavy(w, one.thing):
		list[n] = one
		return true
	return w.things.put(w, list, one.thing, one.count, one.get("rounds", -1)) == 0


## The hands are done with it.
static func moved(w, h: Dictionary, d: Dictionary) -> void:
	var out: bool = d.how == "pack_out"
	var from: Array = h.pack.get("holds", []) if out else h.bag
	var n := int(d.get("n", -1))
	if h.pack.is_empty() or n < 0 or n >= from.size() or from[n].get("thing", "") != d.get("thing", "?") or not _move(w, h, out, n, int(d.get("into", -1))):
		w.tell(h.id, {"kind": "no", "text": "It no longer fits"})


# ---------------------------------------------------------------- somebody else's

## What is open before them: backpack and plate carrier of a friend who is down or dead, or one of them that lies there.
## Each of them a dictionary with "holds"; a plate carrier has "plates", too. Empty if it is gone.
static func _open(w, target: String) -> Array:
	if w.s.things.has(target):
		return [w.s.things[target]] if w.s.things[target].has("holds") else []
	var o = w.s.heroes.get(target)
	return [o.pack, o.vest].filter(func(x): return not x.is_empty()) if o != null and o.state in ["down", "dead"] else []


static func _goods(w, x: Dictionary) -> Array:
	return w.vest.goods(w, x) if x.has("plates") else x.holds


## Whether a friend who is down has anything on them that one could take.
static func has_goods(w, o: Dictionary) -> bool:
	return _open(w, o.id).any(func(x): return _goods(w, x).any(func(b): return b.get("count", 0) > 0))


static func offer(w, h: Dictionary, target: String) -> void:
	h.choice = {}
	var goods := []
	for x in _open(w, target):
		goods.append_array(_goods(w, x))
	if goods.all(func(b): return b.get("count", 0) < 1):
		return
	var names := ["All of it"]
	var which := [""]
	for b in goods:
		if b.get("count", 0) > 0 and not b.thing in which:
			which.append(b.thing)
			names.append(_name(w, b.thing))
	# the window has six rows. What isn't in them comes up once something is out
	h.choice = {"id": "pack.%s" % target, "text": "What do you take?", "answers": names.slice(0, 6), "things": which.slice(0, 6), "pack": target}


static func chosen(w, h: Dictionary, n: int) -> String:
	var target: String = h.choice.pack
	if n < 0 or n >= h.choice.things.size():
		return "Which one?"
	var from := _open(w, target)
	var thing: String = h.choice.things[n]
	if from.is_empty() or h.state != "up" or w.things.place_of(w, target, h.at).distance_to(h.at) > w.numbers.walk.reach + 1.2:
		h.choice = {}
		return "It is gone" if from.is_empty() else "Too far away"
	var got := false
	var none := true
	for x in from:
		var all := _goods(w, x)
		for k in all.size():
			if all[k].get("count", 0) < 1 or thing != "" and all[k].thing != thing:
				continue
			none = false
			var b: Dictionary = w.vest.lift(w, x, k) if x.has("plates") else lift(w, x.holds, k)
			if b.is_empty():
				continue
			var left: int = w.things.give(w, h, b.thing, b.count, b.get("rounds", -1))
			if left < b.count:
				got = true
				w.tell(h.id, {"kind": "found", "thing": b.thing, "count": b.count - left})
			if left > 0:
				b.count = left
				if x.has("plates"):
					w.vest.put_back(x, k, b)
				else:
					_into(w, x.holds, b, k)
	offer(w, h, target)
	if none:
		return "Somebody else has it"
	return "" if got else "No room for it"
