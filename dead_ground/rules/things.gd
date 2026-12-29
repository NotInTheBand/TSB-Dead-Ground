extends RefCounted
## The bag, what lies about, and everything done with the hands: searching, doors, the bench, helping up.
## `verbs` is the one place that says what can be done with something. Screen, wishes and work all ask it.


static func setup(w) -> void:
	w.s.spots = {}
	w.s.things = {}
	w.s.flying = []
	w.s.lit = {}
	w.s.dark = {}
	w.s.question = {}
	for e in w.scene.get("spots", []):
		w.s.spots[e.id] = fresh(w, e)
	for p in w.scene.get("props", []):
		if p.get("light", false):
			var house: String = w.body.is_inside(w.from_plain(p.at))
			if house != "":
				w.s.lit[house] = true
	for t in w.scene.get("things", []):
		lay(w, t.thing, int(t.get("count", 1)), w.from_plain(t.at))


## A tin that stands there to be shot at. The one nearest to `at`, or null.
static func tin_at(w, at: Vector2):
	var best = null
	for x in w.s.spots.values():
		if x.kind == "tin" and x.portions > 0 and is_there(w, x) and x.at.distance_to(at) < 0.6 and (best == null or x.at.distance_to(at) < best.at.distance_to(at)):
			best = x
	return best


## A spot as nobody has touched it yet.
static func fresh(w, e: Dictionary) -> Dictionary:
	var n: int = w.players.size()
	var x: Dictionary = e.duplicate(true)
	x.at = w.from_plain(e.at)
	x.portions = 1
	if e.get("for_each", false):
		x.portions = n
	elif e.get("for_each_two", false):
		x.portions = (n + 1) / 2
	elif e.has("choose"):
		x.portions = n
		for t in x.holds:
			t.count = int(t.count) * n
	if n >= int(e.get("more_from", 99)):
		x.holds += e.more.duplicate(true)
	if x.has("boot"):		# the boot of a car that only stands there
		x.kind = "boot"
	x.took = {}
	return x


static func lay(w, thing: String, count: int, at: Vector2, more := {}) -> String:
	var id: String = w.new_id("thing")
	w.s.things[id] = {"thing": thing, "count": count, "at": at}
	w.s.things[id].merge(more)
	if w.vest.pouches_of(w, thing) > 0:
		if not more.has("plates"):
			w.s.things[id].plates = w.things_data[thing].plates.duplicate()
		if not more.has("holds"):
			w.s.things[id].holds = range(w.vest.pouches_of(w, thing)).map(func(_n): return {})
		w.s.things[id].plates = w.s.things[id].plates.map(func(p): return int(p))
	return id


# ---------------------------------------------------------------- the bag

static func has(h: Dictionary, thing: String) -> int:
	var n := 0
	for list in _all(h):
		for b in list:
			if b.get("thing", "") == thing:
				n += b.count
	for x in [h.weapon, h.other]:
		if x.get("id", "") == thing:
			n += 1
	return n + int(h.get("pack", {}).get("thing", "") == thing) + int(h.get("vest", {}).get("thing", "") == thing)


## The pockets, and after them the places of the backpack.
static func _lists(h: Dictionary) -> Array:
	return [h.bag, h.pack.holds] if not h.get("pack", {}).is_empty() else [h.bag]


## Those, and the pouches of a plate carrier before them: rounds come out of there first.
static func _all(h: Dictionary) -> Array:
	return _lists(h) if h.get("vest", {}).is_empty() else [h.vest.holds] + _lists(h)


## Whether it is only in the backpack and has to be dug out first.
static func _dig(w, h: Dictionary, thing: String) -> float:
	if h.bag.any(func(b): return b.get("thing", "") == thing) or has(h, thing) == 0 or thing in [h.weapon.get("id", ""), h.other.get("id", "")]:
		return 0.0
	return w.numbers.bag.out


static func spend(h: Dictionary, thing: String, count: int) -> void:
	for list in _all(h):
		for n in range(list.size() - 1, -1, -1):
			var b: Dictionary = list[n]
			if count > 0 and b.get("thing", "") == thing and b.count > 0:
				var now := mini(count, b.count)
				b.count -= now
				count -= now
				if b.count <= 0:
					list[n] = {}
	_tidy(h, thing)


## A heavy thing lies in one place of the bag and fills others, which hold it with a count of 0. Without it they are free.
static func _tidy(h: Dictionary, thing: String) -> void:
	if has(h, thing) == 0:
		for list in _all(h):
			for n in list.size():
				if list[n].get("thing", "") == thing:
					list[n] = {}


## Puts it where it fits, first into the pockets, then into the backpack, and gives back how many didn't.
static func give(w, h: Dictionary, thing: String, count: int, rounds := -1) -> int:
	if w.purse.is_money(thing):
		w.money(h, thing, count, "found", w.boots.name_of(w, h.boot) if h.boot != "" else "")
		return 0
	if w.pack.places_of(w, thing) > 0:
		if not h.pack.is_empty() or count < 1:
			return count
		w.pack.put_on(w, h, thing, [])
		return count - 1
	if w.vest.pouches_of(w, thing) > 0:
		if not h.vest.is_empty() or count < 1:
			return count
		w.vest.put_on(w, h, thing)
		return count - 1
	if w.weapons.has(thing):
		if rounds < 0:
			rounds = int(w.weapons[thing].get("starts", 0))
		var one := {"id": thing, "rounds": rounds}
		if h.weapon.is_empty() and count > 0:
			h.weapon = one
			return count - 1
		if h.other.is_empty() and count > 0:
			h.other = one
			return count - 1
	elif thing == "torch" and count > 0 and w.light.is_night(w) and has(h, "torch") == 0:
		h.torch = true		# at night nobody puts one into a pocket. Whoever wants the dark puts it out
	elif int(w.things_data.get(thing, {}).get("places", 1)) > 1 and has(h, thing) > 0:
		return count
	if w.vest.is_ammo(w, thing) and not h.vest.is_empty():
		count = put(w, h.vest.holds, thing, count)
	for list in _lists(h):
		count = put(w, list, thing, count, rounds)
	return count


static func is_gun(w, thing: String) -> bool:
	return w.weapons.has(thing) and w.weapons[thing].kind == "shot"


## Any gun, also one that is in a pocket: whoever has the muffled pistol has a pistol.
static func has_gun(w, h: Dictionary) -> bool:
	return is_gun(w, h.weapon.get("id", "")) or is_gun(w, h.other.get("id", "")) or _lists(h).any(func(list): return list.any(func(b): return is_gun(w, b.get("thing", ""))))


## A gun that is handed over goes into the hand, so that nobody misses it: what was there is the second weapon now, and what
## was second goes into a pocket, the backpack, or on the ground, with a word.
static func arm(w, h: Dictionary, thing: String, rounds := -1) -> void:
	var second: Dictionary = h.other
	if not h.weapon.is_empty():
		h.other = h.weapon
		if not second.is_empty():
			var left := 1
			for list in _lists(h):
				if left > 0:
					left = put(w, list, second.id, left, int(second.get("rounds", 0)))
			if left > 0:
				lay(w, second.id, 1, h.at, {"rounds": int(second.get("rounds", 0))})
				w.tell(h.id, {"kind": "no", "text": "You put down: %s" % w.weapons[second.id].name})
	h.weapon = {"id": thing, "rounds": int(w.weapons[thing].get("starts", 0)) if rounds < 0 else rounds}
	h.reload = 0.0
	h.cool = maxf(h.cool, 0.4)
	w.count.found += 1
	w.tell(h.id, {"kind": "found", "thing": thing, "count": 1})


## What the story hands to everybody: [[thing, how many], ...]. `lacking`: only what they don't have, up to that number.
static func hand_out(w, h: Dictionary, all: Array, lacking := false) -> void:
	for g in all:
		var n := int(g[1])
		if is_gun(w, g[0]):
			if not has_gun(w, h):
				arm(w, h, g[0])
			continue
		if lacking or w.weapons.has(g[0]):		# nobody needs a second spade
			n -= has(h, g[0])
		if n > 0:
			_found(w, h, g[0], n)


## Into these places, wherever it fits. Gives back how many didn't.
static func put(w, list: Array, thing: String, count: int, rounds := -1) -> int:
	var gun: bool = w.weapons.has(thing)
	var stack := 1 if gun else int(w.things_data.get(thing, {}).get("stack", 1))
	var places := int(w.things_data.get(thing, {}).get("places", 1))
	if places > 1:
		var free: Array = range(list.size()).filter(func(n): return list[n].is_empty())
		if count < 1 or free.size() < places:
			return count
		for k in places:
			list[free[k]] = {"thing": thing, "count": 1 if k == 0 else 0}
		return count - 1
	for b in list:
		if count > 0 and b.get("thing", "") == thing and b.count < stack:
			var now := mini(count, stack - b.count)
			b.count += now
			count -= now
	for n in list.size():
		if count > 0 and list[n].is_empty():
			var now := mini(count, stack)
			list[n] = {"thing": thing, "count": now}
			if rounds >= 0:
				list[n].rounds = rounds
			count -= now
	return count


## For something heavy: what matters least goes on the ground, so that nobody has to know that this needs two places.
static func _make_room(w, h: Dictionary, places: int) -> void:
	if h.pack.get("holds", []).filter(func(b): return b.is_empty()).size() >= places:
		return
	for thing in ["bottle", "overshoes", "tin", "pistol_rounds", "crowbar", "spade", "torch", "dressing"]:
		for n in h.bag.size():
			if h.bag.filter(func(b): return b.is_empty()).size() >= places:
				return
			if h.bag[n].get("thing", "") == thing:
				w.tell(h.id, {"kind": "no", "text": "You put down: %s" % w.things_data.get(thing, w.weapons.get(thing, {})).get("name", thing)})
				drop(w, h, n)


## Whether at least one of it can be taken up. Otherwise it would only fall down again beside them.
static func _has_room(w, h: Dictionary, t: Dictionary) -> bool:
	if w.purse.is_money(t.thing):
		return true
	var stack := int(w.things_data.get(t.thing, {}).get("stack", 1))
	var places := int(w.things_data.get(t.thing, {}).get("places", 1))
	if w.weapons.has(t.thing) and (h.weapon.is_empty() or h.other.is_empty()):
		return true
	if w.vest.is_ammo(w, t.thing) and h.vest.get("holds", []).any(func(b): return b.is_empty() or b.thing == t.thing and b.count < stack):
		return true
	if _lists(h).any(func(list): return list.filter(func(b): return b.is_empty()).size() >= places):
		return places == 1 or has(h, t.thing) == 0
	if places > 1 and w.lv("fights"):
		return has(h, t.thing) == 0      # room is made for it
	return not w.weapons.has(t.thing) and _lists(h).any(func(list): return list.any(func(b): return b.get("thing", "") == t.thing and b.count > 0 and b.count < stack))


static func _found(w, h: Dictionary, thing: String, count: int, rounds := -1) -> void:
	if w.pack.places_of(w, thing) > 0:
		w.pack.found(w, h, thing)
		return
	if w.vest.pouches_of(w, thing) > 0:
		w.vest.found(w, h, thing)
		return
	var before: Array = h.pack.get("holds", []).duplicate(true)
	if int(w.things_data.get(thing, {}).get("places", 1)) > 1 and w.lv("fights") and has(h, thing) == 0:
		_make_room(w, h, int(w.things_data[thing].places))
	var left := give(w, h, thing, count, rounds)
	if left < count:
		w.count.found += 1
		var what := {"kind": "found", "thing": thing, "count": count - left}
		if h.pack.get("holds", []) != before:
			what.pack = true
		if not w.purse.is_money(thing):
			w.tell(h.id, what)
	if left > 0:
		lay(w, thing, left, w.body.nearest(h.at, h.at + Vector2.from_angle(w.rng.randf() * TAU) * 0.6) if w.body.has_method("nearest") else h.at, {} if rounds < 0 else {"rounds": rounds})
		w.tell(h.id, {"kind": "no", "text": "No room for it: %s" % w.things_data.get(thing, {}).get("name", thing)})


## `n` counts on into the backpack: after the last pocket comes its first place.
static func drop(w, h: Dictionary, n: int) -> String:
	var list: Array = h.bag
	if n >= h.bag.size():
		list = h.pack.get("holds", [])
		n -= h.bag.size()
	if n < 0 or n >= list.size() or list[n].is_empty():
		return "Nothing there"
	var b: Dictionary = list[n]
	if b.count == 0:
		n = list.find_custom(func(o): return o.get("thing", "") == b.thing and o.count > 0)
		b = list[n]
	list[n] = {}
	_tidy(h, b.thing)
	lay(w, b.thing, b.count, h.at, {"rounds": b.rounds} if b.has("rounds") else {})
	if b.thing == "overshoes" and has(h, "overshoes") == 0:
		h.overshoes = false
	if b.thing == "torch" and has(h, "torch") == 0:
		h.torch = false
	return ""


static func pocket(w, h: Dictionary, what: Dictionary) -> String:
	var n := int(what.get("n", -1))
	if n >= w.boots.FROM:
		return w.boots.use(w, h, n)
	if n >= w.vest.POUCH:				# only what a weapon needs is in there
		return "" if w.fight.reload(w, h) else ("Nothing to load" if w.fight.data(w, h).kind != "shot" else "It is full")
	var deep: bool = n >= h.bag.size()
	var list: Array = h.pack.get("holds", []) if deep else h.bag
	if deep:
		n -= h.bag.size()
	if n < 0 or n >= list.size() or list[n].is_empty():
		return "Nothing there"
	var b: Dictionary = list[n]
	var c: Dictionary = w.numbers.care
	if h.state == "down":
		if b.thing != "stim":
			return "You are down"
		_do(w, h, "stim", "Stim", w.numbers.down.stim + (w.numbers.bag.out if deep else 0.0), "", h.at)
		return ""
	if b.thing == w.vest.PLATE:
		return w.vest.fit(w, h)
	# out of the backpack it is used like out of a pocket, only the hand has to find it first
	var more: float = w.numbers.bag.out if deep else 0.0
	if deep and w.weapons.has(b.thing):
		_stop(w, h)
		_do(w, h, "draw", w.pack._name(w, b.thing), more, "", h.at)
		h.doing.merge({"n": n, "thing": b.thing})
		return ""
	if deep and b.thing in ["torch", "overshoes"] or deep and not b.thing in ["dressing", "tin", "stim", "bottle", "pistol_rounds"]:
		return w.pack.wish(w, h, {"n": n + h.bag.size()})
	match b.thing:
		"dressing":
			var target := str(what.get("target", ""))
			if target != "" and target != h.id:
				return w.hero.wish(w, h, {"do": "help", "target": target})
			if h.health >= w.hero.most(w, h):
				return "You don't need it"
			_stop(w, h)
			_do(w, h, "bandage", "Dressing", c.dressing_seconds + more, "", h.at)
		"tin":
			if h.health >= w.hero.most(w, h):
				return "Later. You aren't hurt"
			_stop(w, h)
			_do(w, h, "eat", "Peaches", c.tin_seconds + more, "", h.at)
		"stim":
			return "For when you are down"
		"bottle":
			var at = w.hero._place(what)
			if at == null:
				var i = h.seen.has(what.get("target", "")) and w.s.infected.get(what.target)
				if not i:
					return "Throw it where?"
				at = i.at
			spend(h, "bottle", 1)
			throw(w, h, "bottle", at)
		"torch":
			h.torch = not h.torch
		"overshoes":
			h.overshoes = not h.overshoes
		"pistol_rounds":
			if not w.fight.reload(w, h):
				return "Nothing to load" if w.fight.data(w, h).kind != "shot" else "It is full"
		"parts":
			return "They belong on a workbench"
		"chemist_key":
			return "It fits a door"
		_:
			if w.weapons.has(b.thing):
				var old: Dictionary = h.weapon
				h.weapon = {"id": b.thing, "rounds": b.get("rounds", 0)}
				h.bag[n] = {} if old.is_empty() else {"thing": old.id, "count": 1, "rounds": old.get("rounds", 0)}
				h.cool = maxf(h.cool, 0.6)
				h.reload = 0.0
				return ""
			return "Nothing to do with it here"
	return ""


## The smallest thing that helps, from the pockets or else from the backpack. A tin only if it is enough, or if there is nothing else.
static func heal(w, h: Dictionary) -> String:
	var n := -1
	if h.state == "down":
		n = _place_with(h, "stim")
		return pocket(w, h, {"n": n}) if n >= 0 else "You are down. A friend can help you up"
	var lacks: float = w.hero.most(w, h) - h.health
	if lacks <= 0.0:
		return "You aren't hurt"
	if h.doing.get("how", "") in ["bandage", "eat"]:
		return ""
	for thing in ["tin", "dressing"] if lacks <= w.numbers.care.tin else ["dressing", "tin"]:
		n = _place_with(h, thing)
		if n >= 0:
			return pocket(w, h, {"n": n})
	return "You have no dressing and nothing to eat"


## The first place with it, those of the backpack after the pockets. -1: nowhere.
static func _place_with(h: Dictionary, thing: String) -> int:
	var all: Array = h.bag + h.pack.get("holds", [])
	for n in all.size():
		if all[n].get("thing", "") == thing and all[n].get("count", 0) > 0:
			return n
	return -1


## A weapon out of the backpack: it changes with the one in the hands.
static func _drawn(w, h: Dictionary, d: Dictionary) -> void:
	var list: Array = h.pack.get("holds", []).duplicate(true)
	if d.n >= list.size() or list[d.n].get("thing", "") != d.thing:
		return
	var one: Dictionary = w.pack.lift(w, list, d.n)
	var old: Dictionary = h.weapon
	if not old.is_empty():
		if h.other.is_empty():
			h.other = old
		elif not w.pack._into(w, list, {"thing": old.id, "count": 1, "rounds": old.get("rounds", 0)}, d.n):
			w.tell(h.id, {"kind": "no", "text": "No room for what you hold"})
			return
	h.pack.holds = list
	h.weapon = {"id": d.thing, "rounds": maxi(0, one.get("rounds", 0))}
	h.cool = maxf(h.cool, 0.6)
	h.reload = 0.0


static func _stop(w, h: Dictionary) -> void:
	h.want = {}
	h.scope = false
	h.choice = {}
	w.body.stop(h.id)


static func throw(w, h: Dictionary, thing: String, at: Vector2) -> void:
	var d: Vector2 = at - h.at
	d = d.limit_length(w.numbers["throw"].far)
	# it breaks at the first wall
	var to: Vector2 = h.at
	var steps := maxi(1, ceili(d.length() / 0.4))
	for k in steps:
		var next: Vector2 = h.at + d * float(k + 1) / steps
		if not w.body.shot(h.at, next):
			break
		to = next
	w.act(h.id, "shoot", 0.4)
	w.tell_who_sees(h.at, {"kind": "throw", "thing": thing, "from": w.plain(h.at), "to": w.plain(to)}, h.id)
	w.s.flying.append({"at": to, "left": 0.3 + to.distance_to(h.at) / 16.0, "by": h.id})


# ---------------------------------------------------------------- what can be done with something

## Where to stand for it.
static func place_of(w, target: String, from: Vector2) -> Vector2:
	if w.s.spots.has(target):
		return w.s.spots[target].at
	if w.s.doors.has(target):
		return w.doors.beside(w, target, from)
	if w.s.things.has(target):
		return w.s.things[target].at
	if w.s.heroes.has(target):
		return w.s.heroes[target].at
	if w.loot.is_body(w, target):
		return w.loot.at(w, target)
	return from


## Where this person goes to do something with it: on their side of a door, and in the same house as a cupboard. Without
## this they would walk round the block to reach the back of a wall.
static func stand_for(w, h: Dictionary, target: String) -> Vector2:
	var tries := []
	if w.s.doors.has(target):
		var d: Dictionary = w.s.doors[target]
		var side: Vector2 = (d.to - d.from).normalized().orthogonal() * 0.95
		tries = [d.at + side, d.at - side]
	elif w.s.spots.has(target):
		var at: Vector2 = w.s.spots[target].at
		if is_in_reach(w, h, target):
			return h.at
		for k in 12:
			tries.append(at + Vector2.from_angle(TAU * k / 12.0) * 1.15)
		tries.sort_custom(func(a, b): return h.at.distance_squared_to(a) < h.at.distance_squared_to(b))
		var house: String = w.body.is_inside(at)
		var good: Variant = null
		for p in tries:
			var q: Vector2 = w.body.nearest(h.at, p) if w.body.has_method("nearest") else p
			if q.distance_to(at) <= w.numbers.walk.reach and w.body.is_inside(q) == house and w.body.way(h.at, q) < INF:
				if w.body.sees(q, at.move_toward(q, 0.8)):
					return q
				good = q if good == null else good		# beside it, but the crate itself is in between
		return at if good == null else good
	else:
		return place_of(w, target, h.at)
	var best: Vector2 = tries[0]
	var least := INF
	for p in tries:
		var far: float = w.body.way(h.at, p)
		if far < least:
			least = far
			best = p
	return best


## Near enough, and nothing between: nobody reaches through a wall.
static func is_in_reach(w, h: Dictionary, target: String, more := 0.0) -> bool:
	var at: Vector2 = place_of(w, target, h.at)
	if h.at.distance_to(at) > w.numbers.walk.reach + more:
		return false
	return w.s.doors.has(target) or w.body.sees(h.at, at.move_toward(h.at, 0.8))


static func is_there(w, x: Dictionary) -> bool:
	return not x.has("after") or w.s.flags.has(x.after)


static func is_empty_for(w, h: Dictionary, x: Dictionary) -> bool:
	if x.kind == "tin":
		return x.portions <= 0
	if x.kind != "search":
		return x.kind == "read" and x.took.has(h.id)
	return x.portions <= 0 or (x.get("for_each", false) and x.took.has(h.id)) or (x.has("choose") and x.took.get(h.id, 0) >= int(x.choose))


static func _verb(how: String, label: String, seconds: float, loud := 0.0, can := true, why := "") -> Dictionary:
	return {"how": how, "label": label, "seconds": snappedf(seconds, 0.1), "loud": loud, "can": can, "why": why}


static func verbs(w, h: Dictionary, target: String) -> Array:
	var n: Dictionary = w.numbers
	var quick: float = 1.0 - n.search.each_hands * (h.traits.hands - 2)
	if w.s.spots.has(target) and (h.spots.has(target)):
		var x: Dictionary = w.s.spots[target]
		if not is_there(w, x):
			return []
		match x.kind:
			"search":
				if is_empty_for(w, h, x):
					return []
				return [_verb("search", x.get("verb", "Take" if x.has("looks") and x.holds.size() == 1 else "Search"), minf(x.seconds * quick, w.lv("search")), x.get("loud", 0.0))]
			"read":
				return [_verb("read", "Look", 0.6)]
			"boot":
				return [w.boots.verb(w, target)] if h.boot != target else []
			"radio":
				if w.s.did.has(target):		# whoever took it was asked once, and that was all
					return []
				return [_verb("answer", "Take the handset", x.seconds)]
			"stove":
				var again: bool = x.took.has(h.id)
				var well: bool = h.health >= w.hero.most(w, h) and h.wounds == 0
				return [_verb("rest", "Rest by the stove", x.seconds, 0.0, not again and not well, "You have rested here" if again else ("You aren't hurt" if well else ""))]
			"bench":
				var out := []
				for gun in [h.weapon, h.other]:
					for way in w.weapons.get(gun.get("id", ""), {}).get("ways", []):
						if out.any(func(v): return v.how == way):
							continue
						out.append(_verb(way, "Make it the %s" % w.weapons[way].name.to_lower(), x.seconds * quick, x.get("loud", 0.0), has(h, "parts") > 0, "You carry no weapon parts"))
				for v in out:
					v.seconds = snappedf(v.seconds + _dig(w, h, "parts"), 0.1)
				return out
		return []
	if w.s.doors.has(target) and h.doors.has(target):
		var d: Dictionary = w.s.doors[target]
		var dn: Dictionary = n.doors
		if d.broken or d.kind == "wire":
			return []
		if d.stays != "":
			return [_verb("open", "Open", dn.open, 0.0, false, d.stays)]
		var swings: Array = d.swings if d.swings.size() == 2 else [dn.open, dn.open]
		var bar: bool = d.bar and w.body.is_inside(h.at) != ""
		if d.open:
			var out := [_verb("close", "Close", swings[1], n.loud.door, not w.doors.is_blocked(w, target), w.doors.why_blocked(w, target, h.id))]
			if bar:
				out.append(_verb("bar", "Close and bar", dn.bar, n.loud.door, out[0].can, out[0].why))
			return out
		if d.barred and not bar:
			return [_verb("open", "Open", dn.open, 0.0, false, "Barred from inside")]
		if d.barred:
			return [_verb("unbar", "Take off the bar", dn.bar / 2.0, n.loud.door)]
		if d.wedged:
			return [_verb("open", "Take the chair away", dn.chair, n.loud.door)]
		if d.locked:
			var out := []
			if d.key != "":
				out.append(_verb("key", "Unlock", dn.key + _dig(w, h, d.key), 2.0, has(h, d.key) > 0, "You need the key"))
			if h.role == "driver":
				out.append(_verb("pick", "Open it quietly", dn.pick, 0.0))
			out.append(_verb("force", "Break it open", dn.crowbar + _dig(w, h, "crowbar"), n.loud.crowbar, has(h, "crowbar") > 0, "Locked. You need a crowbar"))
			return out
		var both := [_verb("open", "Open", swings[0], n.loud.gate if d.kind == "gate" else n.loud.door)]
		if bar:
			both.append(_verb("bar", "Bar it", dn.bar, n.loud.door))
		return both
	if h.things.has(target) and w.s.things.has(target):
		var t: Dictionary = w.s.things[target]
		if t.thing == "set":
			return [_verb("fetch", "Take the set", 0.8, 0.0, t.owner == h.id, "It isn't yours")]
		if t.thing == w.boots.BOX:
			return [w.boots.verb(w, target)] if h.boot != target else []
		if w.pack.places_of(w, t.thing) > 0:
			return w.pack.verbs(w, h, target, t)
		if t.has("plates"):
			return w.vest.verbs(w, h, target, t)
		return [_verb("take", "Take: %s" % w.things_data.get(t.thing, {}).get("name", t.thing), 0.3, 0.0, _has_room(w, h, t), "No room for it")]
	if w.s.heroes.has(target) and target != h.id and w.s.heroes[target].state == "down":
		var out := [_verb("help", "Get them up", _help_seconds(w, h))]
		if h.role == "medic":
			out.append(_verb("drag", "Drag", 0.4))
		if w.pack.has_goods(w, w.s.heroes[target]):
			out.append(w.pack.look_in(w))
		return out
	if w.s.heroes.has(target) and target != h.id and w.s.heroes[target].state == "dead" and w.pack.has_goods(w, w.s.heroes[target]):
		return [w.pack.look_in(w)]
	if _wants_plate(w, h, target):
		return [w.vest.friend_verb(w)]
	if h.seen.has(target) and h.boot != target and w.boots._gear(w, target) != null and w.boots._gear(w, target).is_dead(target):
		return w.boots._gear(w, target).body_verbs(target)
	if h.seen.has(target) and h.boot != target and w.loot.is_body(w, target) and not w.boots.is_empty(w, target):
		return [w.loot.verb(w)]
	return []


static func _wants_plate(w, h: Dictionary, target: String) -> bool:
	return w.s.heroes.has(target) and target != h.id and w.s.heroes[target].state == "up" and h.seen.has(target) and w.vest.why_not(w, h, w.s.heroes[target]) == ""


static func _help_seconds(w, h: Dictionary) -> float:
	return minf(w.numbers.down.help_dressing + _dig(w, h, "dressing"), w.numbers.down.help) if has(h, "dressing") > 0 else w.numbers.down.help


static func why_not(w, h: Dictionary, target: String, how: String, known: bool) -> String:
	var all := verbs(w, h, target)
	if all.is_empty():
		return "Nothing to do there"
	for v in all:
		if v.how == how or (how == "" and v.can):
			return "" if v.can else v.why
	return all[0].why if how == "" else "That can't be done there"


## What the person stands at: the nearest thing with something to do.
static func at_hand(w, h: Dictionary):
	if h.state != "up":
		return null
	var best := ""
	var least: float = w.numbers.walk.reach + 0.35
	for o in w.s.heroes.values():
		if o.id != h.id and o.state == "down" and h.at.distance_to(o.at) < least:
			return {"target": o.id, "label": o.name, "verbs": verbs(w, h, o.id)}
	for o in w.s.heroes.values():
		if o.id != h.id and o.state == "dead" and h.at.distance_to(o.at) < least and w.pack.has_goods(w, o):
			least = h.at.distance_to(o.at)
			best = o.id
	var doing: String = h.doing.get("target", "")
	for id in h.things:
		var far: float = h.at.distance_to(h.things[id].at)
		if far < least and w.s.things.has(id) and not (w.pack.is_no_better(w, h, w.s.things[id]) and w.pack.is_empty(w.s.things[id])):
			least = far
			best = id
	for id in h.spots:
		var x: Dictionary = w.s.spots[id]
		# something to do counts more than something to read
		var far: float = h.at.distance_to(x.at) + (0.4 if x.kind == "read" else 0.0) + (0.7 if x.kind == "stove" else 0.0)
		if far < least and is_there(w, x) and not is_empty_for(w, h, x) and is_in_reach(w, h, id, 0.35):
			least = far
			best = id
	for id in h.doors:
		var far: float = h.at.distance_to(w.doors.beside(w, id, h.at)) + 0.1
		if far < least and not w.s.doors[id].broken and w.s.doors[id].kind != "wire":
			least = far
			best = id
	if doing != "":
		best = doing
	# somebody who is tied there counts more than what lies about
	if best == "" or h.get("car", "") != "" or doing == "" and w.s.has("tied") and w.s.tied.get("is", "") == "calls":
		var car = null
		for g in w.guests:
			if g.has_method("at_hand"):
				var hand = g.at_hand(w, h)
				if hand != null and (best == "" or h.get("car", "") != "" or w.s.has("tied") and hand.target == w.scene.tied.who):
					if h.get("car", "") != "" or w.s.has("tied") or g.get("KIND") != "town":
						return hand
					car = hand		# a car stands about anywhere: whatever else is there goes first
		if car != null:
			return car
	if best == "":		# a friend whose plate is broken, and nothing else to do
		for o in w.s.heroes.values():
			if h.at.distance_to(o.at) < least and _wants_plate(w, h, o.id):
				best = o.id
	if best == "":		# the dead come last of all
		for id in h.seen:
			if not w.s.heroes.has(id) and w.body.where(id).distance_squared_to(h.at) < least * least and w.loot.is_body(w, id) and not verbs(w, h, id).is_empty():
				least = w.body.where(id).distance_to(h.at)
				best = id
	if best == "":
		return null
	var v := verbs(w, h, best)
	if w.s.things.has(best) and w.pack.is_no_better(w, h, w.s.things[best]):
		v = v.filter(func(x): return x.how != "take")		# what is in it, but not the bag itself: that takes a click on it
	if v.is_empty():
		return null
	var label := ""
	if w.s.spots.has(best):
		label = w.s.spots[best].label
	elif w.s.doors.has(best):
		label = w.s.doors[best].label
	elif w.s.heroes.has(best):
		label = w.s.heroes[best].name
	elif w.s.things.has(best):
		label = w.things_data.get(w.s.things[best].thing, {}).get("name", "")
	elif w.loot.is_body(w, best):
		label = w.loot.name_of(w, best)
	return {"target": best, "label": label, "verbs": v}


# ---------------------------------------------------------------- doing it

static func _do(w, h: Dictionary, how: String, label: String, seconds: float, target: String, at: Vector2) -> void:
	h.doing = {"how": how, "label": label, "seconds": maxf(0.05, seconds), "done": 0.0, "target": target, "at": at, "noise": 0.0}
	w.act(h.id, "kneel" if how in ["help", "bandage", "fit"] else ("search" if how != "stim" else "down"))


static func begin(w, h: Dictionary, target: String, how: String) -> void:
	for v in verbs(w, h, target):
		if v.can and (v.how == how or how == ""):
			_do(w, h, v.how, v.label, v.seconds, target, place_of(w, target, h.at))
			h.doing.loud = v.loud
			if v.how == "search" and h.begun == target and w.lv("fights"):
				h.doing.done = h.begun_share * h.doing.seconds       # goes on where they broke off
			if v.how == "help":
				h.doing.dressing = has(h, "dressing") > 0
			if v.how in ["search", "boot"] + w.weapons.keys():
				w.noise.make(w, "rummage", h.at, v.loud, h.id)
			return
	w.tell(h.id, {"kind": "no", "text": why_not(w, h, target, how, true)})


## Walking ends at something shut, and the place is behind it: whoever has only to push opens it and goes on.
## A heavy gate opens only by an order for it, or for whoever comes home: a click that misses mustn't let them in.
## True if something was done or said.
static func open_on_the_way(w, h: Dictionary, want: Dictionary) -> bool:
	for id in h.doors:
		var d: Dictionary = w.s.doors[id]
		if d.open or d.broken or h.doors[id].open or not is_in_reach(w, h, id, 0.6) or d.at.distance_to(want.at) > h.at.distance_to(want.at):
			continue
		var opens: Array = verbs(w, h, id).filter(func(v): return v.how == "open" and v.can)
		if opens.is_empty():
			continue
		if opens[0].seconds >= 3.0 and not w.guests.any(func(g): return g.has_method("opens_for") and g.opens_for(h, id)):
			w.tell(h.id, {"kind": "no", "text": "The gate is shut. Right click it to open it"})
			return true
		begin(w, h, id, "open")
		h.doing.then = want.at
		h.doing.then_run = want.get("run", false) == true
		return true
	return _to_the_door(w, h, want)


## They ended up beside the door instead of in front of it, at the wall that is nearest to the place: to the door, then, and on.
static func _to_the_door(w, h: Dictionary, want: Dictionary) -> bool:
	var best := ""
	var least: float = h.at.distance_to(want.at) * 1.5 + 6.0
	for id in h.doors:
		var d: Dictionary = w.s.doors[id]
		var there: float = h.at.distance_to(d.at)
		if d.open or d.broken or h.doors[id].open or there > 10.0 or there + d.at.distance_to(want.at) >= least:
			continue
		var along: Vector2 = d.to - d.from
		if along.cross(h.at - d.from) * along.cross(want.at - d.from) >= 0.0:		# they are on the same side of it
			continue
		if verbs(w, h, id).any(func(v): return v.how == "open" and v.can and v.seconds < 3.0):
			best = id
			least = there + d.at.distance_to(want.at)
	if best == "":
		return false
	h.want = {"kind": "use", "target": best, "how": "open", "then": want.at, "run": want.get("run", false) == true}
	return true


static func work(w, h: Dictionary, dt: float) -> void:
	var d: Dictionary = h.doing
	if d.how == "force":
		d.noise -= dt
		if d.noise <= 0.0:
			d.noise = 1.0
			w.noise.make(w, "crowbar", h.at, d.loud, h.id)
	if d.how == "help":
		var o = w.s.heroes.get(d.target)
		if o == null or o.state != "down" or o.at.distance_to(h.at) > w.numbers.down.help_far + 0.8:
			h.doing = {}
			return
		# nobody bleeds away under your hands
		o.left = maxf(o.left, 0.5)
		if o.want.get("kind", "") == "go":
			o.want = {}
			w.body.stop(o.id)
		d.at = o.at
	if _is_plate(w, d) and d.target != "":
		var o = w.s.heroes.get(d.target)
		if o == null or o.state != "up" or o.at.distance_to(h.at) > w.numbers.walk.reach + 0.8:
			h.doing = {}
			return
		d.at = o.at
	d.done += dt
	if d.how == "search":
		h.begun = d.target
		h.begun_share = clampf(d.done / d.seconds, 0.0, 0.9)
	if d.done < d.seconds:
		return
	h.begun = ""
	h.doing = {}
	w.act(h.id, "stand")
	_finish(w, h, d)
	if d.get("then") is Vector2 and h.want.is_empty():
		h.want = {"kind": "go", "at": d.then, "run": d.get("then_run", false) == true}
	if h.spots.has(d.target) and w.s.spots[d.target].kind != "boot":
		h.spots[d.target] = is_empty_for(w, h, w.s.spots[d.target])


## A plate goes in, their own or a friend's. A battery is fitted into a car, too, which is rules/town.gd's work.
static func _is_plate(w, d: Dictionary) -> bool:
	return d.how == "fit" and (d.target == "" or w.s.heroes.has(d.target))


static func _finish(w, h: Dictionary, d: Dictionary) -> void:
	var c: Dictionary = w.numbers.care
	match d.how:
		"pack_out", "pack_in":
			w.pack.moved(w, h, d)
		"draw":
			_drawn(w, h, d)
		"from_pack":
			w.pack.offer(w, h, d.target)
		"boot":
			w.boots.opened(w, h, d.target)
		"fit" when _is_plate(w, d):
			w.vest.fitted(w, h, h if d.target == "" else w.s.heroes[d.target])
		"bandage":
			if has(h, "dressing") > 0:
				spend(h, "dressing", 1)
				h.health = minf(w.hero.most(w, h), h.health + c.dressing)
				h.bandaged = true
		"eat":
			if has(h, "tin") > 0:
				spend(h, "tin", 1)
				h.health = minf(w.hero.most(w, h), h.health + c.tin)
				for g in w.guests:
					if g.has_method("ate"):
						g.ate(h)
		"stim":
			if has(h, "stim") > 0:
				spend(h, "stim", 1)
				w.hero.get_up(w, h, 100.0 * w.numbers.down.stim_back_with, h.id)
		"help":
			var o: Dictionary = w.s.heroes[d.target]
			if d.dressing and has(h, "dressing") > 0:
				spend(h, "dressing", 1)
			w.hero.get_up(w, o, 100.0 * w.numbers.down.back_with, h.id)
		"drag":
			h.drags = d.target
			h.drag_done = 0.0
		"take", "fetch":
			var t = w.s.things.get(d.target)
			if t == null:
				w.tell(h.id, {"kind": "no", "text": "It is gone"})
				return
			if w.pack.places_of(w, t.thing) > 0:
				w.pack.wear(w, h, d.target)
				return
			if t.has("plates"):
				w.vest.wear(w, h, d.target)
				return
			w.s.things.erase(d.target)
			h.things.erase(d.target)
			if d.how == "fetch":
				h.set = {}
			else:
				_found(w, h, t.thing, t.count, t.get("rounds", -1))
		"open", "key", "pick", "force":
			w.doors.swing(w, d.target, true, h.id, d.how in ["pick", "force"])
			if d.how == "key":
				spend(h, w.s.doors[d.target].key, 1)
		"close", "bar":
			if d.how == "close" or w.s.doors[d.target].open:
				if w.doors.is_blocked(w, d.target):
					w.tell(h.id, {"kind": "no", "text": w.doors.why_blocked(w, d.target, h.id)})
					return
				w.doors.swing(w, d.target, false, h.id)
			if d.how == "bar":
				w.s.doors[d.target].barred = true
				h.doors[d.target].barred = true
		"unbar":
			w.s.doors[d.target].barred = false
			h.doors[d.target].barred = false
			w.doors.swing(w, d.target, true, h.id)
		_:
			if w.s.spots.has(d.target):
				_at_spot(w, h, w.s.spots[d.target], d.how)
				return
			for g in w.guests:
				if g.has_method("done") and g.done(w, h, d):
					return


static func _at_spot(w, h: Dictionary, x: Dictionary, how: String) -> void:
	match x.kind:
		"search":
			if is_empty_for(w, h, x):
				w.tell(h.id, {"kind": "no", "text": "Empty"})
				return
			if x.has("choose"):
				_offer(w, h, x)
				return
			x.portions -= 1
			x.took[h.id] = 1
			for t in x.holds + x.get("by_level", {}).get(w.level, []):
				if is_gun(w, t.thing) and x.get("in_hand", false):
					if not has_gun(w, h):
						arm(w, h, t.thing)
				else:
					_found(w, h, t.thing, int(t.count))
			if x.holds.is_empty():
				w.tell(h.id, {"kind": "no", "text": "Empty"})
			w.course.did(w, x.id, h)
		"read":
			x.took[h.id] = 1
			var text: String = w.words.get("looked_at", {}).get(x.get("reads", x.id), "")
			if text != "":
				w.tell(h.id, {"kind": "say", "who": "text", "name": "", "how": "text", "text": w.course.fill(w, text, h), "seconds": 5.0, "at": w.plain(x.at), "off": 0.0})
			w.course.did(w, x.id, h)
		"stove":
			x.took[h.id] = 1
			h.wounds = 0
			h.health = minf(w.hero.most(w, h), h.health + w.numbers.care.stove)
			w.course.did(w, x.id, h)
		"radio":
			w.course.did(w, x.id, h)
		"bench":
			for slot in ["weapon", "other"]:
				var gun: Dictionary = h[slot]
				if how in w.weapons.get(gun.get("id", ""), {}).get("ways", []) and has(h, "parts") > 0:
					spend(h, "parts", 1)
					h[slot] = {"id": how, "rounds": gun.rounds}
					w.tell(h.id, {"kind": "found", "thing": how, "count": 1})
					w.course.did(w, x.id, h)
					return


static func _offer(w, h: Dictionary, x: Dictionary) -> void:
	var names := []
	var which := []
	for t in x.holds:
		if t.count > 0:
			which.append(t.thing)
			names.append(w.things_data[t.thing].name)
	if names.is_empty():
		h.choice = {}
		return
	h.choice = {"id": x.id, "text": w.words.get("choices", {}).get(x.id, x.label), "answers": names, "things": which, "takes": int(x.choose) - int(x.took[h.id]) if x.took.has(h.id) else 0}		# so many more, once one is taken


static func choose(w, h: Dictionary, id: String, n: int) -> String:
	if not h.choice.is_empty() and h.choice.id == id:
		if h.choice.has("pack"):
			return w.pack.chosen(w, h, n)
		if n < 0 or n >= h.choice.things.size():
			return "Which one?"
		var x: Dictionary = w.s.spots[id]
		var thing: String = h.choice.things[n]
		for t in x.holds:
			if t.thing == thing and t.count > 0:
				t.count -= 1
				x.took[h.id] = x.took.get(h.id, 0) + 1
				_found(w, h, thing, 1)
				break
		h.spots[id] = is_empty_for(w, h, x)
		if is_empty_for(w, h, x):
			h.choice = {}
			w.course.did(w, id, h)
		else:
			_offer(w, h, x)
		return ""
	return w.course.choose(w, h, id, n)


# ---------------------------------------------------------------- what only one role can do

static func ability_state(w, h: Dictionary) -> String:
	if h.state != "up":
		return "off"
	match w.roles[h.role].ability.id:
		"set":
			if h.set.is_empty():
				return "can"
			var t = w.s.things.get(h.set.id)
			return "on" if t != null and t.on else "now"
		"scope":
			return "on" if h.scope else "can"
		"drag":
			if h.drags != "":
				return "on"
			return "can" if w.s.heroes.values().any(func(o): return o.id != h.id and o.state == "down") else "off"
		"pick":
			return "can" if h.doors.values().any(func(d): return d.locked and not d.open) else "off"
	return "off"


static func ability(w, h: Dictionary, what: Dictionary) -> String:
	match w.roles[h.role].ability.id:
		"set":
			if h.set.is_empty():
				var at = w.hero._place(what)
				if at == null or at.distance_to(h.at) > w.numbers.ability.set_far or not w.body.sees(h.at, at):
					at = h.at
				h.set = {"id": lay(w, "set", 1, at, {"owner": h.id, "on": true, "hiss": 1.0})}
				return ""
			var t: Dictionary = w.s.things[h.set.id]
			t.on = not t.on
			t.hiss = 0.0
		"scope":
			var on: bool = not h.scope
			_stop(w, h)
			h.doing = {}
			h.scope = on
		"drag":
			if h.drags != "":
				h.drags = ""
				return ""
			return w.hero.wish(w, h, {"do": "use", "target": what.get("target", ""), "how": "drag"})
		"pick":
			var target := str(what.get("target", ""))
			if not w.s.doors.has(target):
				return "Which door?"
			return w.hero.wish(w, h, {"do": "use", "target": target, "how": "pick"})
	return ""


static func drag(w, h: Dictionary, dt: float) -> void:
	var o = w.s.heroes.get(h.drags)
	if o == null or o.state != "down":
		h.drags = ""
		return
	var d: Vector2 = h.at - o.at
	if d.length() > 2.5:
		h.drags = ""
		return
	if d.length() > 0.8:
		w.body.shove(o.id, d.normalized() * (d.length() - 0.8))
	o.left = maxf(o.left, 0.5)
	h.drag_done += dt * w.numbers.down.drag_help
	if h.drag_done >= _help_seconds(w, h):
		h.drags = ""
		if has(h, "dressing") > 0:
			spend(h, "dressing", 1)
		w.hero.get_up(w, o, 100.0 * w.numbers.down.back_with, h.id)


static func tick(w, dt: float) -> void:
	for f in w.s.flying:
		f.left -= dt
		if f.left <= 0.0:
			w.noise.make(w, "glass", f.at, w.numbers.loud.glass, f.by)
			for h in w.s.heroes.values():
				if h.id == f.by:
					w.tell(h.id, {"kind": "noise", "what": "glass", "at": w.plain(f.at), "off": 0.0, "loud": 1.0})
	w.s.flying = w.s.flying.filter(func(f): return f.left > 0.0)
	for t in w.s.things.values():
		if t.thing == "set" and t.on:
			t.hiss -= dt
			if t.hiss <= 0.0:
				t.hiss = w.numbers.loud.set_every
				w.noise.make(w, "hiss", t.at, w.numbers.loud.set, "set")
