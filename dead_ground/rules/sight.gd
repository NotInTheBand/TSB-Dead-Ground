extends RefCounted
## What somebody knows: what is in their cone now, what they saw before, and the view that goes to their screen.
## Nothing gets into a view that this person can't know. Everything about others goes through `seen` and `heard`.


## The cone as it is now: {"wide", "far", "near"}.
static func cone(w, h: Dictionary) -> Dictionary:
	var n: Dictionary = w.numbers.sight
	var wide := deg_to_rad(n.wide + n.wide_each_eyes * (h.traits.eyes - 2))
	var far: float = _far_in(w, h, h.at) if w.body.is_inside(h.at) != "" else n.far
	if h.state == "down":
		far = minf(far, n.down_far)
	elif h.scope:
		wide *= n.scope_wide
		far *= n.scope_far
	return {"wide": wide, "far": far, "near": n.near}


## How far this person sees into a house: some are lit, and a torch helps.
static func _far_in(w, h: Dictionary, at: Vector2) -> float:
	var n: Dictionary = w.numbers.sight
	var house: String = w.body.is_inside(at)
	if house == "":
		return n.far * (n.scope_far if h.scope else 1.0)
	return maxf(n.far_lit if w.s.lit.has(house) else n.far_dark, n.far_torch if h.torch else 0.0)


static func is_in_sight(w, h: Dictionary, at: Vector2) -> bool:
	var c := cone(w, h)
	var d: Vector2 = at - h.at
	var far: float = d.length()
	if far > c.far:
		return false
	if far > c.near and (absf(angle_difference(h.facing, d.angle())) > c.wide / 2.0 or far > _far_in(w, h, at)):
		return false
	return w.body.sees(h.at, at)


## Works out anew what is in sight, for one person.
static func look(w, h: Dictionary) -> void:
	var c := cone(w, h)
	h.cone = c
	var was: Dictionary = h.seen
	var now := {}
	var half: float = c.wide / 2.0
	var far2: float = c.far * c.far
	var front := Vector2.from_angle(h.facing)
	var edge := cos(minf(half, PI))
	for part in [w.s.infected, w.s.heroes]:
		for o in part.values():
			if o.id == h.id:
				continue
			var d: Vector2 = o.at - h.at
			var len2 := d.length_squared()
			if len2 > far2:
				continue
			if len2 > c.near * c.near:
				var far := sqrt(len2)
				if front.dot(d) < edge * far:
					continue
				if o.get("inside", "?") != "" and far > _far_in(w, h, o.at):
					continue
			if w.body.sees(h.at, o.at):
				now[o.id] = was.get(o.id, w.time)
	for g in w.guests:
		if g.has_method("ids"):
			for id in g.ids():
				if is_in_sight(w, h, w.body.where(id)):
					now[id] = was.get(id, w.time)
	h.seen = now
	if w.time < h.get("look_round", -1.0):
		return
	h.look_round = w.time + 0.3
	# things that stand still are asked less often
	for x in w.s.spots.values():
		# whether it is empty is only known from the last look at it
		if _sees_beside(w, h, x.at):
			h.spots[x.id] = w.things.is_empty_for(w, h, x)
	for id in w.s.doors:
		var d: Dictionary = w.s.doors[id]
		if _sees_beside(w, h, d.at):
			h.doors[id] = w.doors.as_seen(w, h, d)
	for id in w.s.things:
		var t: Dictionary = w.s.things[id]
		if is_in_sight(w, h, t.at):
			h.things[id] = {"thing": t.thing, "count": t.count, "at": t.at}
	for id in h.things.keys():
		if not w.s.things.has(id) and is_in_sight(w, h, h.things[id].at):
			h.things.erase(id)


## For what is part of a wall or stands in a cupboard: a point a little towards whoever looks has to be seen.
static func _sees_beside(w, h: Dictionary, at: Vector2) -> bool:
	return is_in_sight(w, h, at.move_toward(h.at, 0.8))


# ---------------------------------------------------------------- the view

static func view(w, h: Dictionary) -> Dictionary:
	var out := {"time": snappedf(w.time, 0.01), "scene": w.scene.id, "place": _place(w, h.at), "over": w.over, "me": _me(w, h)}
	for g in w.guests:
		if g.has_method("me"):
			out.me.merge(g.me(w, h))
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
		else:
			for g in w.guests:
				if g.has_method("shown"):
					var e: Dictionary = g.shown(w, id)
					if not e.is_empty():
						e.since = snappedf(h.seen[id], 0.01)
						seen[id] = e
						break
	for id in seen:
		# from how far away this place can be seen at all: the memory needs it for dark houses
		seen[id].from = snappedf(_far_in(w, h, w.from_plain(seen[id].at)), 0.1)
	out.seen = seen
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
	out.things = lying
	out.doors = h.doors.duplicate(true)
	out.at_hand = w.things.at_hand(w, h)
	out.orders = _orders(w, h, out.at_hand)
	out.goals = w.s.goals.duplicate(true)
	out.offers = []
	for o in w.s.offers:
		out.offers.append({"id": o.id, "label": o.label})
	out.choice = null
	if not h.choice.is_empty():
		out.choice = {"id": h.choice.id, "text": h.choice.text, "answers": h.choice.answers.duplicate(), "mine": true, "left": snappedf(h.choice.get("left", 0.0), 0.1)}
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
	if h.tired or h.breath < w.numbers.walk.tired:
		conditions.append("tired")
	if h.overshoes:
		conditions.append("overshoes")
	if h.torch:
		conditions.append("torch")
	var weapon := {"id": h.weapon.get("id", "hands"), "rounds": int(h.weapon.get("rounds", 0)), "spare": 0, "ways": [], "missing": "", "reloading": h.reload > 0.0}
	var data: Dictionary = w.weapons[weapon.id]
	if data.kind == "shot":
		weapon.clip = int(data.clip)
		weapon.spare = w.things.has(h, "pistol_rounds")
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
	return {"id": h.id, "name": h.name, "role": h.role, "at": w.plain(h.at), "facing": snappedf(h.facing, 0.001), "act": w.acting(h.id),
		"state": h.state, "left": snappedf(h.left, 0.1), "health": roundi(h.health), "most": roundi(w.hero.most(w, h)), "wounds": h.wounds, "breath": snappedf(h.breath, 0.01),
		"stance": h.stance, "traits": h.traits.duplicate(), "conditions": conditions, "weapon": weapon,
		"other": null if h.other.is_empty() else {"id": h.other.id, "rounds": int(h.other.get("rounds", 0))}, "bag": bag, "tag": false, "doing": doing,
		"sight": {"wide": snappedf(c.wide, 0.001), "far": c.far, "near": c.near}, "held": h.held.size(), "free": snappedf(h.free, 0.01),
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
				if up and h.bag.all(func(b): return b.is_empty()):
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
				if up and h.stance == "creep":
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
