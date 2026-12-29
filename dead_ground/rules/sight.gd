extends RefCounted
## What somebody knows: what is in their cone now, what they saw before, and the view that goes to their screen.
## Nothing gets into a view that this person can't know. Everything about others goes through `seen` and `heard`.


## The cone as it is now: {"wide", "far", "near"}.
static func cone(w, h: Dictionary) -> Dictionary:
	var n: Dictionary = w.numbers.sight
	var wide := deg_to_rad(n.wide + n.wide_each_eyes * (h.traits.eyes - 2))
	var far: float = minf(float(w.scene.get("light", {}).get("far", n.far)) if not w.light.is_night(w) else float(w.numbers.night.lit if h.torch else w.numbers.night.far), _far_in(w, h, h.at))
	if h.state == "down":
		far = minf(far, n.down_far)
	elif h.scope:
		wide *= n.scope_wide
		far *= n.scope_far
	return {"wide": wide, "far": far, "near": float(w.lv("near"))}


## At night one sees without light only so far, but whatever lies in light from much farther away.
static func _night(w, e: Dictionary) -> Dictionary:
	if w.light.is_night(w) and e.far >= w.numbers.night.far:
		e.most = maxf(e.far, w.numbers.night.lit)
		if not e.torch:
			e.far = minf(e.far, w.numbers.night.far)
		e.night = true
	return e


## How far a pair of eyes sees into the house at this place: some are lit, and a torch helps. INF outside.
static func _far_in(w, e: Dictionary, at: Vector2) -> float:
	var n: Dictionary = w.numbers.sight
	var house: String = w.body.is_inside(at)
	if house == "":
		return INF
	return maxf(n.far_lit if w.s.lit.has(house) else n.far_dark, n.far_torch if e.torch else 0.0)


## Whether there is light enough for this pair of eyes to see something at that place, `far` metres away: the one place to change for
## what is lit from afar. `most` in an eye is the furthest that it could ever be, so that whoever is beyond costs nothing.
static func _is_light_enough(w, e: Dictionary, at: Vector2, far: float) -> bool:
	if far > e.far:
		return e.has("night") and far <= e.most and w.light.falls(w, at) and w.body.is_inside(at) == ""
	return far <= _far_in(w, e, at)


## A player's own person as a pair of eyes.
static func own_eye(w, h: Dictionary) -> Dictionary:
	var c := cone(w, h)
	return _night(w, {"who": h.id, "x": h.at.x, "z": h.at.y, "look": h.facing, "width": c.wide, "far": c.far, "ear": c.near, "at": h.at, "torch": h.torch, "most": c.far})


## All eyes that serve this player: their own person first, then whoever a guest lends them, such as hired men. Players'
## own persons never see for each other.
static func eyes_of(w, h: Dictionary) -> Array:
	var out := [own_eye(w, h)]
	_lent(w, h, out)
	return out


static func _lent(w, h: Dictionary, out: Array) -> void:
	for g in w.guests:
		if g.has_method("eyes"):
			for e in g.eyes(h.id):
				if out.size() < int(w.numbers.sight.eyes_most):
					var one: Dictionary = e.duplicate()
					one.at = Vector2(e.x, e.z)
					one.torch = e.get("torch", false)
					one.far = minf(e.far, _far_in(w, one, one.at))
					one.most = one.far
					out.append(_night(w, one))


## Whether anybody who sees for this player sees this place.
static func is_in_sight(w, h: Dictionary, at: Vector2) -> bool:
	var eyes := [own_eye(w, h)]
	if sees(w, eyes[0], at):
		return true
	_lent(w, h, eyes)
	for k in range(1, eyes.size()):
		if sees(w, eyes[k], at):
			return true
	return false


static func sees(w, e: Dictionary, at: Vector2) -> bool:
	var d: Vector2 = at - e.at
	var far2 := d.length_squared()
	if far2 > e.most * e.most:
		return false
	if far2 > e.ear * e.ear and (absf(angle_difference(e.look, d.angle())) > e.width / 2.0 or not _is_light_enough(w, e, at, sqrt(far2))):
		return false
	return w.body.sees(e.at, at)


## Works out anew what is in sight, for one player. `h.by` has those whom only somebody else sees for them.
static func look(w, h: Dictionary) -> void:
	h.cone = cone(w, h)
	var eyes := eyes_of(w, h)
	var was: Dictionary = h.seen
	var now := {}
	var by := {}
	for e in eyes:
		var from: Vector2 = e.at
		var far2: float = e.most * e.most
		var ear2: float = e.ear * e.ear
		var front := Vector2.from_angle(e.look)
		var edge := cos(minf(e.width / 2.0, PI))
		var own: bool = e.who == h.id
		var dark: bool = e.most > e.far
		for part in [w.near_infected(from, e.most), w.s.heroes.values()]:
			for o in part:
				var at: Vector2 = o.at
				var d := at - from
				var len2 := d.length_squared()
				if len2 > far2:
					continue
				if len2 > ear2:
					var far := sqrt(len2)
					if front.dot(d) < edge * far:
						continue
					if (dark or o.get("inside", "?") != "") and not _is_light_enough(w, e, at, far):
						continue
				var id: String = o.id
				if id != h.id and not now.has(id) and w.body.sees(from, at):
					now[id] = was.get(id, w.time)
					if not own:
						by[id] = e.who
		for g in w.guests:
			if g.has_method("near"):
				for c in g.near(e.at, e.most):
					if not now.has(c.id) and sees(w, e, c.at):
						now[c.id] = was.get(c.id, w.time)
						if not own:
							by[c.id] = e.who
			elif g.has_method("ids"):
				for id in g.ids():
					if not now.has(id) and (id == e.who or sees(w, e, w.body.where(id))):		# whoever sees for a player is known to them
						now[id] = was.get(id, w.time)
						if not own:
							by[id] = e.who
	h.seen = now
	h.by = by
	w.snow.look(w, h, eyes)
	var later: float = h.get("look_round", -1.0) - w.time
	if later > 0.0 and later < 1.0:			# a time far ahead is from a damaged save
		return
	h.look_round = w.time + 0.3
	# things that stand still are asked less often
	for x in w.s.spots.values():
		# whether it is empty is only known from the last look at it
		if _sees_beside(w, eyes, x.at):
			h.spots[x.id] = w.things.is_empty_for(w, h, x)
	for id in w.s.doors:
		var d: Dictionary = w.s.doors[id]
		if _sees_beside(w, eyes, d.at):
			h.doors[id] = w.doors.as_seen(w, h, d)
	for id in w.s.things:
		var t: Dictionary = w.s.things[id]
		if _any_sees(w, eyes, t.at):
			h.things[id] = {"thing": t.thing, "count": t.count, "at": t.at}
			if t.get("owner", "") == h.id and t.has("holds"):
				h.things[id].mine = true
			if t.has("holds") and not w.pack.is_empty(t):
				h.things[id].full = true
	for id in h.things.keys():
		if not w.s.things.has(id) and _any_sees(w, eyes, h.things[id].at):
			h.things.erase(id)


## For what is part of a wall or stands in a cupboard: a point a little towards whoever looks has to be seen.
static func _sees_beside(w, eyes: Array, at: Vector2) -> bool:
	for e in eyes:
		if at.distance_to(e.at) < e.most + 1.0 and sees(w, e, at.move_toward(e.at, 0.8)):
			return true
	return false


static func _any_sees(w, eyes: Array, at: Vector2) -> bool:
	for e in eyes:
		if sees(w, e, at):
			return true
	return false


# ---------------------------------------------------------------- the view

static func view(w, h: Dictionary) -> Dictionary:
	var out := {"time": snappedf(w.time, 0.01), "scene": w.scene.id, "level": w.level, "place": _place(w, h.at), "over": w.over, "me": _me(w, h)}
	for g in w.guests:
		if g.has_method("me"):
			var more: Dictionary = g.me(w, h)
			if out.me.doing == null and more.has("doing"):
				out.me.doing = more.doing
			out.me.merge(more)
	var friends := []
	for o in w.s.heroes.values():
		if o.id == h.id:
			continue
		var heard = h.heard.get(o.id)
		var e := {"id": o.id, "name": o.name, "role": o.role, "health": roundi(o.health), "most": roundi(w.hero.most(w, o)), "state": o.state, "left": snappedf(o.left, 0.1),
			"seen": h.seen.has(o.id), "heard": null}
		if heard != null and w.time - heard.time < w.numbers.hearing.forget_friend and not e.seen:
			e.heard = {"at": w.plain(heard.at), "off": snappedf(heard.off, 0.1), "age": snappedf(w.time - heard.time, 0.1)}
		friends.append(e)
	out.friends = friends
	if not w.s.dark.is_empty():
		out.dark = w.s.dark.keys()
	var seen := {}
	for id in h.seen:
		if w.s.infected.has(id):
			var i: Dictionary = w.s.infected[id]
			seen[id] = {"kind": "infected", "look": i.look, "at": w.plain(i.at), "facing": snappedf(i.facing, 0.01), "act": w.acting(id),
				"since": snappedf(h.seen[id], 0.01), "state": w.infected.shown(i), "type": w.infected.type_shown(i)}
			if i.doubt or i.kind == "liar" and i.state == "lying":
				seen[id].doubt = true       # one may strike it once to be sure: true for each of those who might be one
		elif w.s.heroes.has(id):
			var o: Dictionary = w.s.heroes[id]
			seen[id] = {"kind": "hero", "look": {"role": o.role, "weapon": o.weapon.get("id", "hands"), "torch": o.torch}, "at": w.plain(o.at), "facing": snappedf(o.facing, 0.01),
				"act": w.acting(id), "since": snappedf(h.seen[id], 0.01), "state": o.state}
			if not o.pack.is_empty():
				seen[id].look.pack = o.pack.thing
			if not o.vest.is_empty():
				seen[id].look.vest = o.vest.thing
			for g in w.guests:
				if g.has_method("carried") and g.carried(id) != "":
					seen[id].look.holds = g.carried(id)
					seen[id].look.weapon = "hands"
		else:
			for g in w.guests:
				if g.has_method("shown"):
					var e: Dictionary = g.shown(w, id)
					if not e.is_empty():
						e.since = snappedf(h.seen[id], 0.01)
						seen[id] = e
						break
	var eyes := eyes_of(w, h)
	var farthest: float = w.numbers.sight.far * (w.numbers.sight.scope_far if h.scope else 1.0)
	for id in seen:
		# from how far away this place can be seen at all: the memory needs it for dark houses
		var e: Dictionary = seen[id]
		var at := Vector2(e.at[0], e.at[1])
		e.from = snappedf(farthest if w.body.is_inside(at) == "" else minf(farthest, _far_in(w, h, at)), 0.1)
		e.snow = w.snow.on(w, id)
		if h.by.has(id):
			e.by = h.by[id]
	out.seen = seen
	out.eyes = eyes.map(func(e): return {"who": e.who, "x": snappedf(e.x, 0.01), "z": snappedf(e.z, 0.01), "look": snappedf(e.look, 0.001), "width": snappedf(e.width, 0.001), "far": snappedf(e.far, 0.1), "ear": e.ear})
	var spots := {}
	for id in h.spots:
		var x: Dictionary = w.s.spots[id]
		if w.things.is_there(w, x):
			spots[id] = {"kind": x.kind, "at": w.plain(x.at), "label": x.label, "searched": h.spots[id]}
	out.spots = spots
	var lying := {}
	for id in h.things:
		var t: Dictionary = h.things[id]
		lying[id] = {"thing": t.thing, "count": t.count, "at": w.plain(t.at)}
		for k in ["mine", "full"]:
			if t.has(k):
				lying[id][k] = true
	out.things = lying
	out.doors = h.doors.duplicate(true)
	out.at_hand = w.things.at_hand(w, h)
	out.orders = _orders(w, h, out.at_hand)
	out.goals = w.course.goals(w, h)
	out.offers = []
	for o in w.s.offers.filter(func(x): return w.course.is_asked(w, h, x)):
		out.offers.append({"id": o.id, "label": o.label})
	out.offers.append_array(w.trade.asked(w, h))
	out.choice = null
	if not h.choice.is_empty():
		out.choice = {"id": h.choice.id, "text": h.choice.text, "answers": h.choice.answers.duplicate(), "mine": true, "left": snappedf(h.choice.get("left", 0.0), 0.1)}
		if h.choice.has("things"):
			out.choice.things = h.choice.things.duplicate()
			out.choice.takes = h.choice.get("takes", 0)
	elif not w.s.question.is_empty():
		out.choice = {"id": w.s.question.id, "text": w.s.question.text, "answers": w.s.question.answers.duplicate(), "mine": w.s.question.who == h.id, "left": snappedf(w.s.question.left, 0.1)}
	return out


static func _me(w, h: Dictionary) -> Dictionary:
	var bag := []
	for b in h.bag:
		bag.append(null if b.is_empty() else {"thing": b.thing, "count": b.count})
	var conditions := []
	if h.wounds > 0:
		conditions.append("wounded")
	if h.bandaged:
		conditions.append("bandaged")
	if h.tired and h.breath < 0.95 or h.breath < w.numbers.walk.tired:
		conditions.append("tired")
	if h.overshoes:
		conditions.append("overshoes")
	if h.torch:
		conditions.append("torch")
	var pack = null
	if not h.pack.is_empty():
		pack = {"thing": h.pack.thing, "holds": h.pack.holds.map(func(b): return null if b.is_empty() else {"thing": b.thing, "count": b.count})}
		if w.hero.is_laden(h) and w.lv("laden") < 1.0:
			conditions.append("laden")
	var weapon := {"id": h.weapon.get("id", "hands"), "rounds": int(h.weapon.get("rounds", 0)), "spare": 0, "ways": [], "missing": "", "reloading": h.reload > 0.0}
	var data: Dictionary = w.weapons[weapon.id]
	if data.kind == "shot":
		weapon.clip = int(data.clip)
		weapon.spare = w.things.has(h, w.fight.ammo_of(w, weapon.id))
		weapon.ways = data.get("ways", [])
		if weapon.ways.size() > 0 and not w.things.has(h, "parts"):
			weapon.missing = "parts"
	var doing = null
	if not h.doing.is_empty():
		doing = {"what": h.doing.how, "label": h.doing.label, "share": snappedf(clampf(h.doing.done / h.doing.seconds, 0.0, 1.0), 0.01), "target": h.doing.target}
	var ability: Dictionary = w.roles[h.role].ability
	var c: Dictionary = h.get("cone", {})
	if c.is_empty():
		c = cone(w, h)
	# nobody left who could help, and the level lets them come round by themselves
	var round_in: float = w.numbers.up_again.after - w.s.get("lost", 0.0) if h.state == "down" and w.s.get("lost", 0.0) > 0.0 and w.safe.comes_round(w) else -1.0
	return {"id": h.id, "name": h.name, "role": h.role, "comes_round": round_in >= 0.0, "at": w.plain(h.at), "facing": snappedf(h.facing, 0.001), "act": w.acting(h.id),
		"state": h.state, "left": snappedf(h.left if round_in < 0.0 else round_in, 0.1), "health": roundi(h.health), "most": roundi(w.hero.most(w, h)), "wounds": h.wounds, "breath": snappedf(h.breath, 0.01),
		"stance": h.stance, "traits": h.traits.duplicate(), "conditions": conditions, "weapon": weapon,
		"other": null if h.other.is_empty() else {"id": h.other.id, "rounds": int(h.other.get("rounds", 0))}, "bag": bag, "pack": pack, "tag": true, "doing": doing,
		"sight": {"wide": snappedf(c.wide, 0.001), "far": c.far, "near": c.near}, "held": h.held.size(), "snow": w.snow.on(w, h.id), "free": snappedf(h.free, 0.01),
		"money": {"rub": int(h.purse.rub), "usd": int(h.purse.usd), "last": h.purse.last if h.book else null}, "boot": w.boots.seen(w, h), "trade": w.trade.seen(w, h), "vest": w.vest.seen(h),
		"holds_fire": h.get("holds_fire", false), "watches": w.plain(h.look) if h.get("kept", false) and h.look != null else null,
		"ability": {"id": ability.id, "label": ability.label, "hint": ability.hint, "state": w.things.ability_state(w, h)}}


static func _orders(w, h: Dictionary, hand) -> Array:
	var up: bool = h.state == "up"
	var out := []
	for id in ["move", "attack", "hold", "look", "take", "use", "help", "drop", "ride", "drive", "call", "quiet"]:
		var state := "can" if up else "off"
		var why: String = "" if up else {"grabbed": "Something has hold of you", "down": "You are down", "dead": "You are dead"}[h.state]
		match id:
			"move":
				if h.state == "down" or h.want.get("kind", "") == "go":
					state = "now" if h.want.get("kind", "") == "go" else "can"
			"attack":
				if h.want.get("kind", "") == "attack" or h.state == "grabbed":
					state = "now"
					why = ""
			"look", "call":
				if h.state != "dead":
					state = "can"
					why = ""
			"take", "use":
				var fits: bool = hand != null and hand.verbs.any(func(v): return v.can and (v.how in ["take", "search"]) == (id == "take"))
				if up and not fits:
					state = "off"
					why = "Nothing here"
				elif up and not h.doing.is_empty():
					state = "now"
			"help":
				if up and not w.s.heroes.values().any(func(o): return o.state == "down" and o.id != h.id):
					state = "off"
					why = "Nobody is down"
			"drop":
				if up and h.bag.all(func(b): return b.is_empty()) and w.pack.is_empty(h.pack):
					state = "off"
					why = "Your bag is empty"
			"ride", "drive":
				state = "off"
				why = "No car here"
				if hand != null:
					for v in hand.verbs:
						if v.how == ("in" if id == "ride" else "drive"):
							state = "can" if v.can else "off"
							why = v.why
				if h.get("car", "") != "":
					state = "on"
					why = ""
			"quiet":
				if up and (h.stance == "creep" if h.get("car", "") == "" else w.guests.any(func(g): return g.has_method("lights_on") and g.lights_on(h))):
					state = "on"
		out.append({"id": id, "state": state, "why": why})
	return out


static func _place(w, at: Vector2) -> String:
	var best := ""
	var least := INF
	for p in w.scene.places.values():
		if p.has("name") and w.is_in(p, at):
			var big: float = p.rect[2] * p.rect[3] if p.has("rect") else 1.0
			if big < least:
				least = big
				best = p.name
	return best
