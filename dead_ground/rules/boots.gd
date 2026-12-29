extends RefCounted
## Boots of cars: shared by everybody, open beside the backpack, and like it a row of places. `w.s.boots` has them by the car's
## id (rules/traffic.gd) or by that of the spot or the box that they belong to: {"holds": [places], "ours": somebody of the
## players drove it or put something in}. One is made when somebody opens it for the first time.
##
## `h.boot`: the one that is open before this person. It shuts when they walk off, fall or are held.
## Wishes: {"do": "use", "target", "how": "boot"}     walks there and opens it
##         {"do": "boot", "n", "into"}                that thing to the other side, `into` a certain place there if it matters.
##                                                    Places of the boot count from FROM on, the others as in rules/pack.gd
##         {"do": "boot", "how": "all" | "shut"}
## Each is done at once and as a whole, so two people at one boot lose nothing and find nothing twice.

const FROM := 40
const MOST := 18
const STORE := 54				## as many as the panel shows
const BOX := "car_box"          ## the thing in which a scene without a car has what was in the last one's boot


## What somebody carries whom a player leads, or did until they died: rules/gear.gd. null for everything else.
static func _gear(w, id: String):
	for g in w.guests:
		if g.has_method("has_gear") and g.has_gear(id):
			return g.gear
	return null


static func places_of(w, id: String) -> int:
	if w.s.spots.has(id):
		return clampi(int(w.s.spots[id].get("boot", 6)), 1, STORE if w.s.spots[id].get("store", false) else MOST)
	if w.s.things.has(id):
		return MOST
	if w.loot.is_body(w, id):
		return w.loot.places(w)
	return clampi(int(w.numbers.boots.places.get(_kind(w, id), 6)), 1, MOST)


static func _car(w, id: String):
	for g in w.guests:
		if g.get("KIND") == "town":
			return g.traffic.cars.get(id)
	return null


static func _kind(w, id: String) -> String:
	var c = _car(w, id)
	return "" if c == null else c.kind


static func name_of(w, id: String) -> String:
	if w.s.spots.has(id):
		return w.s.spots[id].label
	if w.s.things.has(id):
		return "Box from the car"
	return w.loot.name_of(w, id) if w.loot.is_body(w, id) else "Boot"


## Is there one at all? That of a burnt car is gone.
static func is_there(w, id: String) -> bool:
	if w.s.spots.has(id):
		return w.s.spots[id].kind == "boot" and w.things.is_there(w, w.s.spots[id])
	if w.s.things.has(id):
		return w.s.things[id].thing == BOX
	if _gear(w, id) != null:
		return true
	var c = _car(w, id)
	if c == null:
		return w.loot.is_body(w, id)
	return c.players and c.state != "burnt"


static func is_near(w, h: Dictionary, id: String) -> bool:
	var gear = _gear(w, id)
	if gear != null:
		return h.get("car", "") == "" and gear.may(h, id) and gear.is_near(h, id)
	if h.get("car", "") != "":
		return h.car == id and absf(_car(w, id).speed) < 2.0
	if w.s.spots.has(id) or w.s.things.has(id) or w.loot.is_body(w, id):
		return w.things.is_in_reach(w, h, id, 0.8)
	var c = _car(w, id)
	return c != null and absf(c.speed) < 0.5 and h.at.distance_to(Geometry2D.get_closest_point_to_segment(h.at, c.at - c.nose * c.half, c.at + c.nose * c.half)) - c.wide < 2.4


static func verb(w, id: String) -> Dictionary:
	if w.s.spots.has(id) and w.s.spots[id].get("store", false):
		return w.things._verb("boot", "Open the store", 0.5)
	return w.things._verb("boot", "Look into the box" if w.s.things.has(id) else "Open the boot", w.numbers.boots.open, 0.0 if w.level == "easy" or w.s.things.has(id) else float(w.numbers.boots.loud))


## What is in it. A stranger's car has what its owner packed: by its name, so that looking twice or on two computers gives the same.
static func of(w, id: String) -> Dictionary:
	if w.s.boots.has(id):
		return w.s.boots[id]
	var one := {"holds": [], "ours": false}
	for n in places_of(w, id):
		one.holds.append({})
	var inside := []
	if w.s.spots.has(id):
		inside = w.s.spots[id].get("holds", [])
	elif w.loot.is_body(w, id):
		inside = w.loot.inside(w, id)
	elif _car(w, id) != null:
		var packed: Array = w.numbers.boots.packed
		if _is_ours(w, id):
			inside = w.scene.get("their_boot", [])
		if packed.size() > 0 and not _is_ours(w, id):
			inside = packed[absi(hash("%s %s" % [w.scene.get("id", ""), id])) % packed.size()]
	for t in inside:
		w.things.put(w, one.holds, t.thing, int(t.get("count", 1)))
	w.s.boots[id] = one
	return one


## A car that the scene hands to the players: what is in it, they put there, but for what the scene has in "their_boot".
static func _is_ours(w, id: String) -> bool:
	return id == w.scene.get("their_car", "")


static func is_empty(w, id: String) -> bool:
	if _gear(w, id) != null:
		return _gear(w, id).is_empty(id)
	return w.s.boots.has(id) and w.s.boots[id].holds.all(func(b): return b.is_empty())


## Somebody drives it now.
static func rides(w, id: String) -> void:
	if is_there(w, id):
		of(w, id).ours = true


# ---------------------------------------------------------------- open

static func opened(w, h: Dictionary, id: String) -> void:
	if not is_there(w, id):
		w.tell(h.id, {"kind": "no", "text": "It is gone"})
		return
	if w.s.infected.has(id) and w.s.infected[id].state != "dead":		# he only lay there
		w.tell(h.id, {"kind": "no", "text": "He moves"})
		return
	if _gear(w, id) != null:
		if _gear(w, id).may(h, id):
			h.boot = id
		return
	of(w, id)
	h.boot = id
	if w.s.spots.has(id):
		w.course.did(w, id, h)


## In every tick: nobody reaches into a boot from the other side of the street.
static func tick(w, h: Dictionary) -> void:
	if h.boot != "" and (h.state != "up" or not is_there(w, h.boot) or not is_near(w, h, h.boot)):
		h.boot = ""


## For `me.boot` in the view.
static func seen(w, h: Dictionary):
	if h.get("boot", "") == "" or not is_there(w, h.boot):
		return null
	if _gear(w, h.boot) != null:
		return _gear(w, h.boot).seen(h, h.boot)
	var out := {"id": h.boot, "name": name_of(w, h.boot), "holds": of(w, h.boot).holds.map(func(b): return null if b.is_empty() else {"thing": b.thing, "count": b.count})}
	if _car(w, h.boot) != null:
		out.kind = _car(w, h.boot).kind
	elif w.loot.is_body(w, h.boot):
		out.body = true
		out.watched = w.loot.watched(w, h, h.boot)
	return out


static func wish(w, h: Dictionary, what: Dictionary) -> String:
	if str(what.get("how", "")) == "shut":
		h.boot = ""
		return ""
	tick(w, h)
	if h.boot == "":
		return "No boot is open"
	if _gear(w, h.boot) != null:
		return _gear(w, h.boot).wish(h, h.boot, what)
	var boot: Dictionary = of(w, h.boot)
	if str(what.get("how", "")) == "all":
		var got := false
		for n in boot.holds.size():
			if boot.holds[n].get("count", 0) > 0:
				got = _to_hand(w, h, boot, n) or got
		_look(w, h)
		return "" if got else ("Empty" if is_empty(w, h.boot) else "No room for it")
	var n := int(what.get("n", -1))
	var into := int(what.get("into", -1))
	if n >= FROM:
		n -= FROM
		if n >= boot.holds.size() or boot.holds[n].is_empty():
			return "Somebody else has it"
		if into >= 0 and not w.purse.is_money(boot.holds[n].thing) and not w.loot.is_body(w, h.boot) and into < h.bag.size() + h.pack.get("holds", []).size():
			var side: Array = h.bag if into < h.bag.size() else h.pack.holds
			var at: int = into if into < h.bag.size() else into - h.bag.size()
			if side[at].is_empty() or not _stays(w, side[at].thing):
				var no := _change(w, h, boot, boot.holds, n, side, at)
				_look(w, h)
				return no
			return "You keep that on you"
		var fits := _to_hand(w, h, boot, n)
		_look(w, h)
		return "" if fits else "No room for it"
	if w.loot.is_body(w, h.boot):
		return "Nobody needs it there"
	var from: Array = h.bag
	if n >= h.bag.size():
		from = h.pack.get("holds", [])
		n -= h.bag.size()
	if n < 0 or n >= from.size() or from[n].is_empty():
		return "Nothing there"
	if _stays(w, from[n].thing):
		return "You keep that on you"
	var no := _change(w, h, boot, from, n, boot.holds, into - FROM if into >= FROM and into - FROM < boot.holds.size() else -1)
	if no == "":
		boot.ours = true
	_look(w, h)
	return no


## A click on something in the boot: taken, and used where that makes sense, as if it had been in a pocket.
static func use(w, h: Dictionary, n: int) -> String:
	tick(w, h)
	if h.boot != "" and _gear(w, h.boot) != null:		# one of their people's things: he uses it himself
		return wish(w, h, {"how": "use", "n": n})
	var holds: Array = of(w, h.boot).holds if h.boot != "" else []
	var thing: String = holds[n - FROM].get("thing", "") if n - FROM < holds.size() else ""
	var no := wish(w, h, {"n": n})
	if no != "" or not (thing in ["dressing", "tin", "torch"]):
		return no
	if thing == "torch" and h.torch or thing != "torch" and h.health >= w.hero.most(w, h):
		return ""
	var at: int = w.things._place_with(h, thing)
	return w.things.pocket(w, h, {"n": at}) if at >= 0 else ""


## What the way on needs never goes into a boot: the car could burn.
static func _stays(w, thing: String) -> bool:
	return w.things_data.get(thing, {}).get("stays", false)


## Out of the boot, to wherever it fits: hands, pockets, backpack. True if at least some of it did.
static func _to_hand(w, h: Dictionary, boot: Dictionary, n: int) -> bool:
	var one: Dictionary = w.pack.lift(w, boot.holds, n)
	if one.is_empty():
		return false
	var left: int = w.things.give(w, h, one.thing, one.count, one.get("rounds", -1))
	if left < one.count:
		if not w.purse.is_money(one.thing):
			w.tell(h.id, {"kind": "found", "thing": one.thing, "count": one.count - left})
		if w.loot.is_body(w, h.boot):
			w.loot.took(w, h, h.boot, one.thing)
	if left > 0:
		var rest: Dictionary = one.duplicate(true)
		rest.count = left
		w.pack._into(w, boot.holds, rest, n)
	return left < one.count


## From one side to the other, both as a whole or not at all.
static func _change(w, h: Dictionary, boot: Dictionary, from: Array, n: int, to: Array, into: int) -> String:
	var a := from.duplicate(true)
	var b := to.duplicate(true)
	var one: Dictionary = w.pack.lift(w, a, n)
	var full: String = "It is full" if is_same(to, boot.holds) else "No room for it"
	var there: Dictionary = b[into] if into >= 0 else {}
	if not there.is_empty() and there.thing != one.thing:
		var other: Dictionary = w.pack.lift(w, b, into)
		if not w.pack._into(w, b, one, into) or not w.pack._into(w, a, other, n):
			return full
	elif into >= 0 and there.is_empty():
		if not w.pack._into(w, b, one, into):
			return full
	else:
		var left: int = w.things.put(w, b, one.thing, one.count, one.get("rounds", -1))
		if left == one.count:
			return full
		if left > 0:
			one.count = left
			if not w.pack._into(w, a, one, n):
				return full
	from.assign(a)
	to.assign(b)
	return ""


## What somebody no longer has can't be on.
static func _look(w, h: Dictionary) -> void:
	if h.torch and w.things.has(h, "torch") == 0:
		h.torch = false
	if h.overshoes and w.things.has(h, "overshoes") == 0:
		h.overshoes = false
	if w.s.spots.has(h.boot):
		for o in w.s.heroes.values():
			if o.spots.has(h.boot):
				o.spots[h.boot] = is_empty(w, h.boot)


# ---------------------------------------------------------------- from scene to scene

## Everything that the players have in cars that are theirs. What lies in a box that nobody unpacked comes along, too.
static func keep(w) -> Array:
	var out := []
	for id in w.s.boots:
		if w.s.boots[id].ours and is_there(w, id) and not (w.s.spots.has(id) and w.s.spots[id].get("store", false)):
			for b in w.s.boots[id].holds:
				if b.get("count", 0) > 0:
					out.append(b.duplicate(true))
	return out


## Into the car of the next scene, or into a box where the players begin.
static func bring(w, all: Array) -> void:
	if all.is_empty():
		return
	var id: String = w.scene.get("their_car", "")
	if id == "" or not is_there(w, id):
		var at: Vector2 = w.s.heroes.values()[0].at
		id = w.things.lay(w, BOX, 1, w.body.nearest(at, at + Vector2(1.6, 0.6)) if w.body.has_method("nearest") else at)
	var boot := of(w, id)
	boot.ours = true
	for b in all:
		var left: int = w.things.put(w, boot.holds, b.thing, b.count, b.get("rounds", -1))
		if left > 0 and id == w.scene.get("their_car", ""):
			w.things.lay(w, b.thing, left, w.s.heroes.values()[0].at, {"rounds": b.rounds} if b.has("rounds") else {})
		elif left > 0:
			boot.holds.append({"thing": b.thing, "count": left})


## What the players have in the store of their safehouse. A scene without one only hands it on.
static func keep_store(w) -> Array:
	var id: String = w.lib.of("rules/important").store_of(w)
	if id == "":
		return w.s.get("stored", []).duplicate(true)
	return of(w, id).holds.filter(func(b): return b.get("count", 0) > 0).duplicate(true) if w.s.boots.has(id) else []


static func bring_store(w, all: Array) -> void:
	if all.is_empty():
		return
	var id: String = w.lib.of("rules/important").store_of(w)
	if id == "":
		w.s.stored = all.duplicate(true)
		return
	var store := of(w, id)
	store.ours = true
	for b in all:
		w.things.put(w, store.holds, b.thing, b.count, b.get("rounds", -1))
	w.s.stocked = true


## Only what can be true, from a file or a save.
static func whole(w, all, is_thing: Callable) -> Array:
	if not all is Array:
		return []
	return all.slice(0, 3 * MOST).filter(func(b): return is_goods(w, b, is_thing)).map(func(b): return b.duplicate(true))


static func is_goods(w, b, is_thing: Callable) -> bool:
	return b is Dictionary and is_thing.call(w, b) and not b.has("holds") and b.thing != BOX and int(w.things_data.get(b.thing, {}).get("pack", 0)) == 0 and b.count > 0


static func is_sane(w, boots, is_thing: Callable) -> bool:
	return boots is Dictionary and boots.size() < 1500 and boots.keys().all(func(id): return id is String and boots[id] is Dictionary and boots[id].get("ours") is bool \
		and boots[id].get("holds") is Array and boots[id].holds.size() <= 3 * MOST and boots[id].holds.all(func(b): return b is Dictionary and (b.is_empty() or is_thing.call(w, b) and not b.has("holds") and int(w.things_data.get(b.thing, {}).get("pack", 0)) == 0)))
