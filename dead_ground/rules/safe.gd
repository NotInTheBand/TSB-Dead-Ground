extends RefCounted
## Stoves are safe places. Reaching one brings the dead back, and the first time it keeps a copy of everything. When nobody is left, that copy
## is put back.


static func tick(w) -> void:
	if w.turn % 10 == 0:
		var waits := false
		for h in w.s.heroes.values():
			h.dead_for = h.get("dead_for", 0.0) + 0.5 if h.state == "dead" else 0.0
			waits = waits or h.dead_for >= w.numbers.down.dead_least
		for x in w.s.spots.values():
			if x.kind == "stove" and w.s.stoves.has(x.id):
				# an old stove brings somebody back, too, or a friend would sit there until the next one
				if waits and _reached(w, x):
					_bring_back(w, x)
			elif x.kind == "stove" and _reached(w, x):
				w.s.stoves[x.id] = true
				w.s.stove = x.id
				w.s.ups = 0
				_bring_back(w, x)
				w.tell_all({"kind": "safe", "what": x.id, "at": w.plain(x.at)})
				keep(w, x.id)
		_note_place(w)
	var again := comes_round(w)
	var lost := true
	for h in w.s.heroes.values():
		if h.state == "up" or h.state == "grabbed":
			lost = false
		elif h.state == "down" and w.things.has(h, "stim") > 0 and not again:
			lost = false
	if lost:
		w.s.lost = w.s.get("lost", 0.0) + 0.05
		if again:
			if w.s.lost > w.numbers.up_again.after:
				up_again(w)
		elif w.s.lost > 4.0:
			back(w)
	else:
		w.s.lost = 0.0


## The last place with a name that somebody came to in peace. From there one goes on after a new beginning on the lower levels.
static func _note_place(w) -> void:
	for h in w.on_their_feet():
		if h.state != "up" or h.calm < 3.0:
			continue
		var place: String = w.sight._place(w, h.at)
		if place != "" and place != w.s.reached_name:
			if not w.s.infected.values().any(func(i): return i.state != "dead" and i.state != "lying" and i.at.distance_to(h.at) < 12.0):
				w.s.reached_name = place
				w.s.reached = h.at
		return


static func comes_round(w) -> bool:
	return w.lv("ups") < 0 or w.s.ups < w.lv("ups") or w.lv("from_here")


## Nobody is on their feet, but the level says that this isn't the end: they come round where they lie, and those around them
## have lost interest. If that has happened too often since the last stove, they come round at the last place they reached.
static func up_again(w) -> void:
	var here: bool = w.lv("ups") < 0 or w.s.ups < w.lv("ups")
	w.s.ups = w.s.ups + 1 if here else 0
	w.s.lost = 0.0
	if not here:
		w.count.back += 1
	var n := 0
	for h in w.s.heroes.values():
		if h.state != "down" and not (h.state == "dead" and not here):
			continue
		var wounds: int = h.wounds
		if not here:
			var to: Vector2 = w.s.reached if w.s.reached is Vector2 else Vector2(w.scene.start[0][0], w.scene.start[0][1])
			h.at = w.body.nearest(to, to + Vector2.from_angle(n * 1.6) * (0.0 if n == 0 else 1.6))
			h.from = h.at
			w.body.take(h.id)
			w.body.put(h.id, "hero", h.at, h.facing, {"role": h.role})
			w._all_tracks[h.id] = true
		n += 1
		w.hero.get_up(w, h, 100.0 * w.numbers.up_again.with, h.id)
		h.wounds = wounds
		h.unseen = w.numbers.up_again.unseen
		h.rest = w.numbers.up_again.unseen
		for i in w.s.infected.values():
			if not w.infected.is_awake(i):
				continue
			i.target = ""
			i.sure = 0.0
			i.strong = 0.0
			i.reel = 0.0
			i.tried = 0.0
			var off: Vector2 = i.at - h.at
			i.state = "come"
			i.place = i.home if i.home.distance_to(h.at) > 8.0 else w.body.nearest(i.at, h.at + (off.normalized() if off.length() > 0.1 else Vector2.RIGHT) * 12.0)
	if not here:
		w.tell_all({"kind": "back", "what": "place", "text": w.words.get("back", {}).get("place", "You come round further back. What you carry is still there.")})


static func _reached(w, x: Dictionary) -> bool:
	var house: String = w.body.is_inside(x.at)
	var there := false
	for h in w.s.heroes.values():
		if h.state == "up" and h.at.distance_to(x.at) < 9.0 and w.body.is_inside(h.at) == house:
			there = true
	if not there:
		return false
	# not while somebody is after you in here
	for i in w.s.infected.values():
		if w.infected.is_awake(i) and i.at.distance_to(x.at) < w.numbers.care.stove_quiet:
			return false
	return true


static func _bring_back(w, x: Dictionary) -> void:
	var n := 0
	for h in w.s.heroes.values():
		if h.state != "dead":
			continue
		n += 1
		var at: Vector2 = w.body.nearest(w.on_their_feet()[0].at, x.at + Vector2.from_angle(n * 1.6) * 1.6)
		# every second thing in the pockets stays where they fell. The backpack comes along as it is
		var odd := false
		for k in h.bag.size():
			if not h.bag[k].is_empty():
				odd = not odd
				if odd:
					h.bag[k] = {}
		h.overshoes = h.overshoes and w.things.has(h, "overshoes") > 0
		h.torch = h.torch and w.things.has(h, "torch") > 0
		h.at = at
		h.from = at
		h.state = "up"
		h.health = 100.0 * w.numbers.down.dead_health
		h.wounds = 0
		h.dead_for = 0.0
		h.want = {}
		h.doing = {}
		h.mode = "walk"
		w.body.take(h.id)
		w.body.put(h.id, "hero", at, h.facing, {"role": h.role})
		w.act(h.id, "stand")
		w.tell_all({"kind": "up", "who": h.id})
		w.course.do(w, [{"talk": "krohn"}], h.id)


static func keep(w, id: String) -> void:
	if not w.s.has("stoves"):
		w.s.stoves = {}
		w.s.stove = ""
	w.s.lost = 0.0
	w.saved = w.s.duplicate(true)


## Everybody fell. All is as it was at the last stove, but whoever was up and after them stands where they were.
static func back(w) -> void:
	w.count.back += 1
	var keep_next: int = w.s.next
	for id in w.s.heroes.keys() + w.s.infected.keys():
		w.body.take(id)
	w.s = w.saved.duplicate(true)
	w.s.next = keep_next
	w.forget_acts()
	if w.places:
		w.places.settle(w, w.s)
	for id in w.s.doors:
		w.body.door(id, w.s.doors[id].open)
	for h in w.s.heroes.values():
		h.state = "up"
		h.health = maxf(h.health, 60.0)
		h.held = []
		h.want = {}
		h.doing = {}
		h.choice = {}
		h.drags = ""
		h.look = null
		h.seen = {}
		h.by = {}
		w._all_tracks[h.id] = true
		h.heard = {}
		h.look_round = -1.0
		h.rest = 2.0
		h.breath = 1.0
		w.body.put(h.id, "hero", h.at, h.facing, {"role": h.role})
		w.act(h.id, "rise", 1.5)
	for i in w.s.infected.values():
		if w.infected.is_awake(i):
			i.state = "idle"
			i.at = i.home
			i.facing = i.home_facing
			i.sits = i.look.get("sits", false)
			i.sure = 0.0
			i.reel = 0.0
			i.strong = 0.0
			i.target = ""
		w.body.put(i.id, "infected", i.at, i.facing, i.look)
		w.act(i.id, {"dead": "lie", "lying": "lie", "rising": "rise"}.get(i.state, "sit" if i.sits else "stand"), i.left if i.state == "rising" else 0.0)
	w.tell_all({"kind": "back", "what": w.s.stove, "text": w.words.get("back", {}).get("all", "")})
