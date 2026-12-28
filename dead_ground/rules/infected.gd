extends RefCounted
## Those who got up again. They stand until they hear or see something, go there, grab, and lose track.
## States: lying, rising, idle, come (to a noise or the last place), hunt (sees somebody), grab, linger, beat (a door), dead.


static func add(w, e: Dictionary) -> Dictionary:
	var kind: Dictionary = w.kinds[e.get("kind", "stander")]
	var at: Vector2 = w.from_plain(e.at)
	var look: Dictionary = e.get("look", {})
	var i := {
		"id": e.id, "kind": e.get("kind", "stander"), "look": look, "at": at, "facing": float(e.get("facing", 0.0)),
		"state": "dead" if e.get("dead", false) else ("lying" if e.get("lying", false) else "idle"), "doubt": e.get("dead", false), "health": float(kind.health), "ears": float(kind.ears),
		"home": at, "home_facing": float(e.get("facing", 0.0)), "inside": w.body.is_inside(at), "sits": look.get("sits", false),
		"left": 0.0, "wait": 0.0, "place": at, "target": "", "last": at, "lost": 0.0, "sure": 0.0, "reel": 0.0, "reach": 0.0,
		"groan": 1.0, "strong": 0.0, "drift": _between(w, kind.drift_every), "door": "", "quick": false, "tried": 0.0, "hunted": 0.0, "heard": 0.0, "pace": _between(w, kind.paces) * (w.numbers.fight.limps if look.get("limps", false) else 1.0)}
	w.s.infected[i.id] = i
	w.snow.begin(w, i.id, at, float(e.get("snow", 1.0)))
	w.body.put(i.id, "infected", at, i.facing, look)
	if i.state == "dead":
		i.health = 0.0
		w.act(i.id, "fall")
	else:
		w.act(i.id, "fall" if w.kinds[i.kind].has("mind") else "lie" if i.state == "lying" else ("sit" if i.sits else "stand"))
	return i


## The word a player may read from how somebody stands there.
static func shown(i: Dictionary) -> String:
	if i.kind == "liar" and i.state == "lying":
		return "dead"           # nobody is told that he isn't
	if i.kind == "tied" and i.state != "dead":
		return "lying"
	match i.state:
		"dead", "lying", "rising":
			return i.state
		"idle":
			return "stand"
		"grab":
			return "grab"
	return "awake"


static func type_shown(i: Dictionary) -> String:
	return "stander" if i.kind == "liar" else i.kind


static func is_awake(i: Dictionary) -> bool:
	return i.state in ["come", "hunt", "grab", "linger", "beat"]


static func rise(w, id: String) -> void:
	var i = w.s.infected.get(id)
	if i == null or i.state != "lying":
		return
	i.state = "rising"
	i.left = w.kinds[i.kind].rise
	w.act(id, "rise", i.left)
	w.noise.only_players(w, "cloth", i.at, 14.0, id)


static func hear(w, i: Dictionary, at: Vector2, far: float, loud: float, by: String) -> void:
	if i.state in ["lying", "rising", "grab", "dead"] or w.kinds[i.kind].has("mind"):
		return
	if i.state == "hunt" and i.lost < 0.8:
		return
	if i.state == "beat" and by == "door":
		return      # that is their own fist
	var strong := (loud - far) / loud * minf(loud, 40.0)
	if i.state != "idle" and i.strong > strong * 1.3:
		return
	i.strong = strong
	# the further away, the less it knows where
	i.place = at + Vector2.from_angle(w.rng.randf() * TAU) * far * w.numbers.hearing.off_share * w.rng.randf()
	i.quick = loud >= 60.0
	if i.state == "idle":
		if not may_wake(w):
			return
		wake(w, i)
		i.wait = w.rng.randf_range(0.4, 1.1)
	i.state = "come"
	i.tried = 0.0


## The course sends somebody somewhere, as if to a noise that nobody else heard: whoever stands or wanders, not whoever is after
## somebody or lies there. `heard`: how far their feet can be heard on the way. With a `door` they throw themselves against it for
## so many seconds, from whatever side they are on, and go back to where they stood. They learn nothing about the players by it.
static func send(w, id: String, to: Vector2, heard := 0.0, door := "", seconds := 8.0) -> void:
	var i = w.s.infected.get(id)
	if i == null or not i.state in ["idle", "come", "linger"] or w.kinds[i.kind].has("mind"):
		return
	if i.state == "idle":
		wake(w, i)
	i.state = "come"
	i.place = to
	i.tried = 0.0
	i.quick = false
	i.heard = heard
	i.wait = w.rng.randf_range(0.0, 1.5)      # never all with the same foot
	if w.s.doors.has(door) and not w.s.doors[door].open:
		i.state = "beat"
		i.door = door
		i.place = i.home
		i.left = seconds


## How many a noise or a look can have woken at once. A blow always wakes.
static func may_wake(w) -> bool:
	var most: int = int(w.lv("awake")) * w.players.size()
	return most >= 99 or w.s.infected.values().filter(func(i): return is_awake(i)).size() < most


static func wake(w, i: Dictionary) -> void:
	w.count.woken += 1
	i.state = "come"
	i.groan = w.rng.randf_range(0.2, 1.0)
	if i.sits:
		# out of the chair first
		i.sits = false
		i.reel = 1.8
		w.act(i.id, "rise", 1.8)


static func tick(w, i: Dictionary, dt: float, think: bool) -> void:
	match w.kinds[i.kind].get("mind", ""):
		"tied":
			return
		"liar":
			w.liar.tick(w, i, dt, think)
			return
	if i.state == "lying":
		return
	if i.state == "rising":
		i.left -= dt
		if i.left <= 0.0:
			w.count.woken += 1
			i.state = "linger"
			i.left = 6.0
			w.act(i.id, "stand")
		return
	if i.reel > 0.0:
		i.reel -= dt
		if i.reel <= 0.0:
			w.act(i.id, "stand")
			if i.state == "hunt" and i.target != "":
				i.reach = 0.0
		return
	if i.wait > 0.0:
		i.wait -= dt
		return
	if i.state == "hunt" and i.lost < 0.5:
		_grab(w, i, dt)
	elif i.state == "grab":
		var h = w.s.heroes.get(i.target)
		if h == null or h.state != "grabbed" or not i.id in h.held:
			i.state = "hunt"
		else:
			w.body.turn(i.id, (h.at - i.at).angle(), 6.0)
		return
	if is_awake(i):
		i.groan -= dt
		if i.groan <= 0.0:
			i.groan = w.numbers.loud.groan_every * w.rng.randf_range(0.7, 1.4)
			if i.heard > 0.0 and i.state == "come":
				w.noise.only_players(w, "shuffle", i.at, i.heard, i.id)
			else:
				w.noise.only_players(w, "groan", i.at, w.numbers.loud.groan, i.id)
	if think and i.state != "grab":
		_think(w, i, dt * 5.0)


static func _think(w, i: Dictionary, dt: float) -> void:
	var kind: Dictionary = w.kinds[i.kind]
	i.inside = w.body.is_inside(i.at)
	i.strong = maxf(0.0, i.strong - dt * 1.5)
	i.hunted = i.hunted + dt if i.state == "hunt" else maxf(0.0, i.hunted - dt)
	_find(w, i, kind, dt)
	match i.state:
		"idle":
			i.drift -= dt
			if i.drift <= 0.0 and not i.sits:
				i.drift = _between(w, kind.drift_every)
				# a few steps, so that the shaded picture can be wrong
				var to: Vector2 = i.at + Vector2.from_angle(w.rng.randf() * TAU) * _between(w, kind.drift)
				if w.body.clear(i.at, to) if w.body.has_method("clear") else w.body.sees(i.at, to):
					w.body.go(i.id, to, 0.5)
					w.act(i.id, "wander", 4.0)
					# to be heard in the dark, and it says that something isn't where it was
					w.noise.only_players(w, "shuffle", i.at, w.numbers.loud.shuffle, i.id)
		"hunt":
			# nobody is chased for ever: after a while a steady walk gets you away
			var speed: float = kind.hurry if i.hunted < kind.hurry_for else kind.trudge
			w.body.go(i.id, i.last, minf(speed * i.pace, w.lv("fast") if i.hunted < w.lv("fast_for") else w.lv("slow")))
			if kind.has("turn"):
				w.body.turn(i.id, (i.last - i.at).angle(), kind.turn)
			w.act(i.id, "hurry")
			if i.lost > kind.lose or (i.lost > 0.5 and not w.body.is_going(i.id)):
				if not _at_a_door(w, i, i.last):
					i.state = "come"
					i.place = i.last
					i.target = ""
			elif i.lost < 0.5 and i.at.distance_to(i.last) > w.numbers.fight.grab_reach and not w.body.is_going(i.id):
				# sees somebody through wire: beats at what is in the way
				_at_a_door(w, i, i.last)
		"come":
			w.body.go(i.id, i.place, kind.walk * i.pace * (1.35 if i.quick else 1.0))
			if w.body.is_going(i.id):
				w.act(i.id, "come")
				i.tried += dt
				if i.tried > 90.0:
					_linger(w, i, kind)
			elif (i.at.distance_to(i.place) < 2.5 and w.body.sees(i.at, i.place)) or not _at_a_door(w, i, i.place):
				_linger(w, i, kind)
		"linger":
			i.left -= dt
			w.act(i.id, "stand")
			if w.rng.randf() < dt * 0.4:
				w.body.turn(i.id, w.rng.randf() * TAU - PI, 1.6)
			if i.left <= 0.0:
				i.state = "idle"
				i.home = i.at
				i.home_facing = i.facing
				i.sure = 0.0
				i.strong = 0.0
				i.drift = _between(w, kind.drift_every)
		"beat":
			var d = w.s.doors.get(i.door)
			if d == null or d.open or i.left <= 0.0:
				i.state = "come"
				i.tried = 0.0
				i.strong = 0.0
				return
			i.left -= dt
			var to: Vector2 = w.doors.beside(w, i.door, i.at)
			if i.at.distance_to(to) > w.numbers.doors.beat_reach:
				w.body.go(i.id, to, kind.walk)
				w.act(i.id, "come")
				if not w.body.is_going(i.id):
					_linger(w, i, kind)
			else:
				w.body.turn(i.id, (d.at - i.at).angle(), 4.0)
				w.act(i.id, "hit")
				w.doors.beaten(w, i.door, dt)


static func _linger(w, i: Dictionary, kind: Dictionary) -> void:
	# where others beat at a door, one more joins in
	for id in w.s.doors:
		var d: Dictionary = w.s.doors[id]
		if not d.open and d.noise > 0.0 and i.at.distance_to(d.at) < 3.0:
			i.state = "beat"
			i.door = id
			i.place = d.at + (d.at - i.at).normalized() * 3.0
			i.left = 45.0
			return
	i.state = "linger"
	i.heard = 0.0
	i.left = _between(w, kind.linger)
	i.target = ""
	w.body.stop(i.id)


## Something shut lies between them and where they want to go.
static func _at_a_door(w, i: Dictionary, to: Vector2) -> bool:
	if i.at.distance_to(to) < 1.2:
		return false
	var id: String = w.doors.in_the_way(w, i.at, to)
	if id == "":
		return false
	i.state = "beat"
	i.door = id
	i.place = to
	i.left = 45.0
	return true


## Looks for somebody. Needs a moment to be sure, longer the further away.
static func _find(w, i: Dictionary, kind: Dictionary, dt: float) -> void:
	var best := ""
	var best_at := Vector2.ZERO
	var least := INF
	var idle: bool = i.state == "idle"
	var half := deg_to_rad(kind.see_wide) / 2.0
	var night: bool = w.light.is_night(w)
	for h in w.s.heroes.values():
		if h.state != "up" and h.state != "grabbed" or h.get("car", "") != "" or h.unseen > 0.0:
			continue        # in a car: the car itself is what they go for
		var d: Vector2 = h.at - i.at
		var far := d.length()
		var most: float = (kind.see_idle if idle else kind.see) * w.lv("see")
		if h.mode == "creep" or h.moved < 0.15:
			most *= 0.65
		elif h.mode == "run":
			most *= 1.35
		if night:
			most *= w.light.shows(w, h, i.at)
		elif h.torch:
			most *= 1.4
		if far > most or far >= least:
			continue
		if far > 0.8 and (h.state == "up" or far > 3.0) and absf(angle_difference(i.facing, d.angle())) > half:
			continue
		if not w.body.sees(i.at, h.at):
			continue
		# somebody who is held already interests the others less
		least = far + (3.0 if h.held.size() >= 2 else 0.0)
		best = h.id
		best_at = h.at
		i.see_share = 1.0 - far / most
	for g in w.guests:
		if g.has_method("prey"):
			for p in g.prey(w):
				var far: float = i.at.distance_to(p.at)
				# whoever screams seems nearer
				var seems: float = far / (1.0 + float(p.get("loud", 0.0)) / 14.0)
				if seems < least and far < (kind.see_idle if idle else kind.see) and absf(angle_difference(i.facing, (p.at - i.at).angle())) < half and w.body.sees(i.at, p.at):
					least = seems
					best = p.id
					best_at = p.at
					i.see_share = 0.5
	if best == "":
		i.sure = maxf(0.0, i.sure - dt * 0.5)
		i.lost += dt
		return
	if i.state == "hunt" or i.state == "beat":
		i.sure = 1.0
	else:
		i.sure += dt / (kind.notice * w.lv("notice")) * (0.5 + 1.5 * i.see_share)
	if i.sure < 1.0:
		return
	if idle:
		if not may_wake(w):
			return
		wake(w, i)
	if i.state == "beat" and best_at.distance_to(w.body.nearest(i.at, best_at)) > w.numbers.fight.grab_reach:
		i.place = best_at        # still behind the wire
		return
	i.state = "hunt"
	i.target = best
	i.last = best_at
	i.lost = 0.0


static func _grab(w, i: Dictionary, dt: float) -> void:
	var h = w.s.heroes.get(i.target)
	if h == null:
		for g in w.guests:
			if g.has_method("caught") and i.at.distance_to(w.body.where(i.target)) < w.numbers.fight.grab_reach + 0.1:
				i.reach += dt
				if i.reach > w.numbers.fight.aim_grab:
					i.reach = 0.0
					g.caught(w, i.target, i.id)
		return
	if h.state != "up" and h.state != "grabbed" or h.get("car", "") != "":
		i.target = ""
		i.lost = 99.0
		return
	if i.at.distance_to(h.at) > w.numbers.fight.grab_reach or h.rest > 0.0 or not w.body.sees(i.at, h.at):
		i.reach = maxf(0.0, i.reach - dt)
		return
	if w.kinds[i.kind].has("turn") and not is_covered(w, i, h.at):
		return      # somebody got round behind it
	# a moment to react, always
	i.reach += dt
	if i.reach < w.numbers.fight.aim_grab:
		return
	i.reach = 0.0
	if h.held.size() >= int(w.lv("holders")):
		return
	i.state = "grab"
	w.body.stop(i.id)
	w.act(i.id, "grab")
	w.fight.held(w, h, i.id)


## Whether `from` lies on the side that its plates cover.
static func is_covered(w, i: Dictionary, from: Vector2) -> bool:
	return absf(angle_difference(i.facing, (from - i.at).angle())) < deg_to_rad(w.kinds[i.kind].get("front_wide", 0.0)) / 2.0


static func hurt(w, i: Dictionary, harm: float, from: Vector2, by: String, stagger := 0.0, push := 0.0) -> void:
	var kind: Dictionary = w.kinds[i.kind]
	if i.state == "dead":
		i.doubt = false         # now they know
		w.tell_who_sees(i.at, {"kind": "blood", "at": w.plain(i.at)}, by)
		return
	if is_covered(w, i, from) and not i.state in ["lying", "rising"]:
		var h = w.s.heroes.get(by)
		if h != null and kind.has("front_says") and not h.told.has(kind.front_says):
			h.told[kind.front_says] = true
			w.tell(h.id, {"kind": "say", "who": "text", "name": "", "how": "text", "text": w.words.get("looked_at", {}).get(kind.front_says, ""), "seconds": 5.0, "at": w.plain(i.at), "off": 0.0})
		harm *= maxf(kind.front_takes, w.lv("front"))
		stagger *= kind.get("front_stagger", 1.0)
	else:
		harm *= kind.get("behind_takes", 1.0)
	i.health -= harm
	w.tell_who_sees(i.at, {"kind": "hit", "who": i.id, "at": w.plain(i.at), "by": by, "hard": harm > 10.0}, by)
	if i.health <= 0.0:
		die(w, i, by)
		return
	if harm > 10.0:
		w.tell_who_sees(i.at, {"kind": "blood", "at": w.plain(i.at)}, by)
	if kind.has("mind"):
		return
	if i.state in ["idle", "lying", "rising"]:
		if i.state == "idle":
			wake(w, i)
		else:
			w.count.woken += 1
	if stagger > 0.05:
		w.fight.loses(w, i)
		i.reel = maxf(i.reel, stagger)
		w.body.stop(i.id)
		w.body.shove(i.id, (i.at - from).normalized() * push)
		w.act(i.id, "hit", stagger)
	if i.state != "grab":
		i.state = "hunt"
		i.target = by
		i.last = from
		i.lost = 0.0
		i.sure = 1.0


static func die(w, i: Dictionary, by: String) -> void:
	w.fight.loses(w, i)
	i.state = "dead"
	i.health = 0.0
	w.count.killed += 1
	if w.s.heroes.has(by) or w.guests.any(func(g): return g.get("KIND") == "crew" and g.hired.m.has(by)):
		w.count.ours += 1
	w.body.stop(i.id)
	w.act(i.id, "fall", 1.0)
	w.noise.make(w, "fall", i.at, w.numbers.loud.fall, i.id)
	w.tell_who_sees(i.at, {"kind": "blood", "at": w.plain(i.at)}, by)


static func _between(w, a: Array) -> float:
	return w.rng.randf_range(a[0], a[1])
