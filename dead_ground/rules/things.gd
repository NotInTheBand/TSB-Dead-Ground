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
	var n: int = w.players.size()
	for e in w.scene.get("spots", []):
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
		x.took = {}
		w.s.spots[e.id] = x
	for p in w.scene.get("props", []):
		if p.get("light", false):
			var house: String = w.body.is_inside(w.from_plain(p.at))
			if house != "":
				w.s.lit[house] = true
	for t in w.scene.get("things", []):
		lay(w, t.thing, int(t.get("count", 1)), w.from_plain(t.at))


static func lay(w, thing: String, count: int, at: Vector2, more := {}) -> String:
	var id: String = w.new_id("thing")
	w.s.things[id] = {"thing": thing, "count": count, "at": at}
	w.s.things[id].merge(more)
	return id


# ---------------------------------------------------------------- the bag

static func has(h: Dictionary, thing: String) -> int:
	var n := 0
	for b in h.bag:
		if b.get("thing", "") == thing:
			n += b.count
	for x in [h.weapon, h.other]:
		if x.get("id", "") == thing:
			n += 1
	return n


static func spend(h: Dictionary, thing: String, count: int) -> void:
	for n in range(h.bag.size() - 1, -1, -1):
		var b: Dictionary = h.bag[n]
		if count > 0 and b.get("thing", "") == thing and b.count > 0:
			var now := mini(count, b.count)
			b.count -= now
			count -= now
			if b.count <= 0:
				h.bag[n] = {}
	_tidy(h, thing)


## A heavy thing lies in one place of the bag and fills others, which hold it with a count of 0. Without it they are free.
static func _tidy(h: Dictionary, thing: String) -> void:
	if has(h, thing) == 0:
		for n in h.bag.size():
			if h.bag[n].get("thing", "") == thing:
				h.bag[n] = {}


## Puts it where it fits and gives back how many didn't.
static func give(w, h: Dictionary, thing: String, count: int, rounds := -1) -> int:
	if w.weapons.has(thing):
		var one := {"id": thing, "rounds": rounds if rounds >= 0 else int(w.weapons[thing].get("starts", 0))}
		if h.weapon.is_empty():
			h.weapon = one
		elif h.other.is_empty():
			h.other = one
		else:
			for n in h.bag.size():
				if h.bag[n].is_empty():
					h.bag[n] = {"thing": thing, "count": 1, "rounds": one.rounds}
					return count - 1
			return count
		return count - 1
	if thing == "torch" and count > 0 and w.light.is_night(w) and has(h, "torch") == 0:
		h.torch = true		# at night nobody puts one into a pocket. Whoever wants the dark puts it out
	var stack := int(w.things_data.get(thing, {}).get("stack", 1))
	var places := int(w.things_data.get(thing, {}).get("places", 1))
	if places > 1:
		var free: Array = range(h.bag.size()).filter(func(n): return h.bag[n].is_empty())
		if count < 1 or free.size() < places or has(h, thing) > 0:
			return count
		for k in places:
			h.bag[free[k]] = {"thing": thing, "count": 1 if k == 0 else 0}
		return count - 1
	for b in h.bag:
		if count > 0 and b.get("thing", "") == thing and b.count < stack:
			var now := mini(count, stack - b.count)
			b.count += now
			count -= now
	for n in h.bag.size():
		if count > 0 and h.bag[n].is_empty():
			var now := mini(count, stack)
			h.bag[n] = {"thing": thing, "count": now}
			count -= now
	return count


## For something heavy: what matters least goes on the ground, so that nobody has to know that this needs two places.
static func _make_room(w, h: Dictionary, places: int) -> void:
	for thing in ["bottle", "overshoes", "tin", "pistol_rounds", "crowbar", "spade", "torch", "dressing"]:
		for n in h.bag.size():
			if h.bag.filter(func(b): return b.is_empty()).size() >= places:
				return
			if h.bag[n].get("thing", "") == thing:
				w.tell(h.id, {"kind": "no", "text": "You put down: %s" % w.things_data.get(thing, w.weapons.get(thing, {})).get("name", thing)})
				drop(w, h, n)


## Whether at least one of it can be taken up. Otherwise it would only fall down again beside them.
static func _has_room(w, h: Dictionary, t: Dictionary) -> bool:
	var stack := int(w.things_data.get(t.thing, {}).get("stack", 1))
	var places := int(w.things_data.get(t.thing, {}).get("places", 1))
	if w.weapons.has(t.thing) and (h.weapon.is_empty() or h.other.is_empty()):
		return true
	if h.bag.filter(func(b): return b.is_empty()).size() >= places:
		return places == 1 or has(h, t.thing) == 0
	if places > 1 and w.lv("fights"):
		return has(h, t.thing) == 0      # room is made for it
	return not w.weapons.has(t.thing) and h.bag.any(func(b): return b.get("thing", "") == t.thing and b.count > 0 and b.count < stack)


static func _found(w, h: Dictionary, thing: String, count: int, rounds := -1) -> void:
	if int(w.things_data.get(thing, {}).get("places", 1)) > 1 and w.lv("fights") and has(h, thing) == 0:
		_make_room(w, h, int(w.things_data[thing].places))
	var left := give(w, h, thing, count, rounds)
	if left < count:
		w.count.found += 1
		w.tell(h.id, {"kind": "found", "thing": thing, "count": count - left})
	if left > 0:
		lay(w, thing, left, w.body.nearest(h.at, h.at + Vector2.from_angle(w.rng.randf() * TAU) * 0.6) if w.body.has_method("nearest") else h.at, {} if rounds < 0 else {"rounds": rounds})
		w.tell(h.id, {"kind": "no", "text": "No room for it: %s" % w.things_data.get(thing, {}).get("name", thing)})


static func drop(w, h: Dictionary, n: int) -> String:
	if n < 0 or n >= h.bag.size() or h.bag[n].is_empty():
		return "Nothing there"
	var b: Dictionary = h.bag[n]
	if b.count == 0:
		return drop(w, h, h.bag.find_custom(func(o): return o.get("thing", "") == b.thing and o.count > 0))
	h.bag[n] = {}
	_tidy(h, b.thing)
	lay(w, b.thing, b.count, h.at, {"rounds": b.rounds} if b.has("rounds") else {})
	if b.thing == "overshoes" and has(h, "overshoes") == 0:
		h.overshoes = false
	if b.thing == "torch" and has(h, "torch") == 0:
		h.torch = false
	return ""


static func pocket(w, h: Dictionary, what: Dictionary) -> String:
	var n := int(what.get("n", -1))
	if n < 0 or n >= h.bag.size() or h.bag[n].is_empty():
		return "Nothing there"
	var b: Dictionary = h.bag[n]
	var c: Dictionary = w.numbers.care
	if h.state == "down":
		if b.thing != "stim":
			return "You are down"
		_do(w, h, "stim", "Stim", w.numbers.down.stim, "", h.at)
		return ""
	match b.thing:
		"dressing":
			var target := str(what.get("target", ""))
			if target != "" and target != h.id:
				return w.hero.wish(w, h, {"do": "help", "target": target})
			if h.health >= w.hero.most(w, h):
				return "You don't need it"
			_stop(w, h)
			_do(w, h, "bandage", "Dressing", c.dressing_seconds, "", h.at)
		"tin":
			if h.health >= w.hero.most(w, h):
				return "Later. You aren't hurt"
			_stop(w, h)
			_do(w, h, "eat", "Peaches", c.tin_seconds, "", h.at)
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
				return [_verb("search", x.get("verb", "Search"), minf(x.seconds * quick, w.lv("search")), x.get("loud", 0.0))]
			"read":
				return [_verb("read", "Look", 0.6)]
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
				out.append(_verb("key", "Unlock", dn.key, 2.0, has(h, d.key) > 0, "You need the key"))
			if h.role == "driver":
				out.append(_verb("pick", "Open it quietly", dn.pick, 0.0))
			out.append(_verb("force", "Break it open", dn.crowbar, n.loud.crowbar, has(h, "crowbar") > 0, "Locked. You need a crowbar"))
			return out
		var both := [_verb("open", "Open", swings[0], n.loud.gate if d.kind == "gate" else n.loud.door)]
		if bar:
			both.append(_verb("bar", "Bar it", dn.bar, n.loud.door))
		return both
	if h.things.has(target) and w.s.things.has(target):
		var t: Dictionary = w.s.things[target]
		if t.thing == "set":
			return [_verb("fetch", "Take the set", 0.8, 0.0, t.owner == h.id, "It isn't yours")]
		return [_verb("take", "Take: %s" % w.things_data.get(t.thing, {}).get("name", t.thing), 0.3, 0.0, _has_room(w, h, t), "No room for it")]
	if w.s.heroes.has(target) and target != h.id and w.s.heroes[target].state == "down":
		var out := [_verb("help", "Get them up", _help_seconds(w, h))]
		if h.role == "medic":
			out.append(_verb("drag", "Drag", 0.4))
		return out
	return []


static func _help_seconds(w, h: Dictionary) -> float:
	return w.numbers.down.help_dressing if has(h, "dressing") > 0 else w.numbers.down.help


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
	var doing: String = h.doing.get("target", "")
	for id in h.things:
		var far: float = h.at.distance_to(h.things[id].at)
		if far < least and w.s.things.has(id):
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
	if best == "":
		return null
	var v := verbs(w, h, best)
	if v.is_empty():
		return null
	var label := ""
	if w.s.spots.has(best):
		label = w.s.spots[best].label
	elif w.s.doors.has(best):
		label = w.s.doors[best].label
	elif w.s.things.has(best):
		label = w.things_data.get(w.s.things[best].thing, {}).get("name", "")
	return {"target": best, "label": label, "verbs": v}


# ---------------------------------------------------------------- doing it

static func _do(w, h: Dictionary, how: String, label: String, seconds: float, target: String, at: Vector2) -> void:
	h.doing = {"how": how, "label": label, "seconds": maxf(0.05, seconds), "done": 0.0, "target": target, "at": at, "noise": 0.0}
	w.act(h.id, "kneel" if how in ["help", "bandage"] else ("search" if how != "stim" else "down"))


static func begin(w, h: Dictionary, target: String, how: String) -> void:
	for v in verbs(w, h, target):
		if v.can and (v.how == how or how == ""):
			_do(w, h, v.how, v.label, v.seconds, target, place_of(w, target, h.at))
			h.doing.loud = v.loud
			if v.how == "search" and h.begun == target and w.lv("fights"):
				h.doing.done = h.begun_share * h.doing.seconds       # goes on where they broke off
			if v.how == "help":
				h.doing.dressing = has(h, "dressing") > 0
			if v.how in ["search"] + w.weapons.keys():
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
	return false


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
	if h.spots.has(d.target):
		h.spots[d.target] = is_empty_for(w, h, w.s.spots[d.target])


static func _finish(w, h: Dictionary, d: Dictionary) -> void:
	var c: Dictionary = w.numbers.care
	match d.how:
		"bandage":
			if has(h, "dressing") > 0:
				spend(h, "dressing", 1)
				h.health = minf(w.hero.most(w, h), h.health + c.dressing)
				h.bandaged = true
		"eat":
			if has(h, "tin") > 0:
				spend(h, "tin", 1)
				h.health = minf(w.hero.most(w, h), h.health + c.tin)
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
	h.choice = {"id": x.id, "text": w.words.get("choices", {}).get(x.id, x.label), "answers": names, "things": which}


static func choose(w, h: Dictionary, id: String, n: int) -> String:
	if not h.choice.is_empty() and h.choice.id == id:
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
