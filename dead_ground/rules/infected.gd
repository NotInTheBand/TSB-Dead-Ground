extends RefCounted
## Those who got up again. They stand until they hear or see something, go there, spread out round whom they are after, grab, lose track, and search.
## States: lying, rising, idle, come (to a noise or the last place), hunt (sees somebody), grab, linger (searches round about), beat (a door), dead.

## Ways to think less that change what they do a little. Off: as without them. For measuring, and for tests. true, or a number in place of ours:
##   "turns"  no more than so many think in one step, whoever is about to reach somebody first
static var saves := {}
const TURNS := 30
const LONGEST := 20          # steps between two thoughts, at most
const AGES := 60             # so many steps too late, it wasn't asked at all


## What is the same for all of them while they take their turn, worked out once: numbers of the level, and how far each player can be seen.
## world.gd makes one before the first of them and drops it after the last, so no saved game and no change of level ever meets an old one.
## Nobody walks, turns a torch or moves a door in between. But one of them can grab somebody: ask `heroes` itself for everything else.
class Now:
	var heroes: Array = []
	var at := PackedVector2Array()
	var share := PackedFloat64Array()       # how much farther or less far one sees them for how they go
	var torch := PackedByteArray()
	var lit := PackedByteArray()            # 0 nobody asked yet, 1 light falls on them, 2 not
	var night := false
	var beam := 1.0                         # numbers.night
	var glow := 1.0
	var bright := 1.0
	var dark := 1.0
	var beam_half := 0.0
	var see := 1.0                          # numbers.levels
	var notice := 1.0
	var fast := 9.0
	var fast_for := 99.0
	var slow := 9.0
	var holders := 3
	var reach := 0.95                       # numbers.fight
	var side := 0.75
	var sides_from := 9.0
	var eyes := {}                          # kind -> Eyes
	var after := {}                         # whom they are after -> After. Empty until somebody asks
	var prey := -1                          # whether there is anybody else to go after. -1: nobody asked yet


## How far a kind sees now: [while it stands about, once it is awake].
class Eyes:
	var far := [0.0, 0.0]
	var most := [PackedFloat64Array(), PackedFloat64Array()]      # how far away each player can be seen, light left out
	var most2 := [PackedFloat64Array(), PackedFloat64Array()]     # nobody sees them from farther away than this, squared
	var half := 0.0
	var notice := 1.0


## Those who are after the same one, and where each stands, seen from there.
class After:
	var who: Array = []
	var from := Vector2.INF
	var far := PackedFloat64Array()
	var angle := PackedFloat64Array()


static func now(w) -> Now:
	var n := Now.new()
	var night: Dictionary = w.numbers.night
	n.night = w.light.is_night(w)
	n.beam = night.shows_beam
	n.glow = night.shows_torch
	n.bright = night.shows_lit
	n.dark = night.shows_dark
	n.beam_half = deg_to_rad(night.torch_wide) / 2.0
	n.see = w.lv("see")
	n.notice = w.lv("notice")
	n.fast = w.lv("fast")
	n.fast_for = w.lv("fast_for")
	n.slow = w.lv("slow")
	n.holders = int(w.lv("holders"))
	n.reach = w.numbers.fight.grab_reach
	n.side = w.numbers.fight.side
	n.sides_from = w.numbers.fight.sides_from
	n.heroes = w.s.heroes.values()
	for h in n.heroes:
		n.at.append(h.at)
		n.share.append(0.65 if h.mode == "creep" or h.moved < 0.15 else 1.35 if h.mode == "run" else 1.0)
		n.torch.append(1 if h.torch else 0)
		n.lit.append(0)
	return n


static func _eyes_of(w, n: Now, name: String) -> Eyes:
	var kind: Dictionary = w.kinds[name]
	var e := Eyes.new()
	e.far = [float(kind.see_idle), float(kind.see)]
	e.half = deg_to_rad(kind.see_wide) / 2.0
	e.notice = kind.notice * n.notice
	for k in 2:
		for h in n.heroes.size():
			var most: float = e.far[k] * n.see * n.share[h]
			var light := 1.0
			if n.night:
				light = maxf(n.beam, n.glow) if n.torch[h] else maxf(n.bright, n.dark)
			elif n.torch[h]:
				light = 1.4
			e.most[k].append(most)
			e.most2[k].append(most * light * most * light * 1.001)      # a little room, because the exact question comes afterwards
	n.eyes[name] = e
	return e


static func _all_after(w, n: Now, target: String) -> After:
	if n.after.is_empty():
		for o in w.s.infected.values():
			if o.state == "hunt" or o.state == "grab":
				_joins(n, o)
		if not n.after.has(target):
			n.after[target] = After.new()
	return n.after[target]


static func _joins(n: Now, i: Dictionary) -> void:
	var all: After = n.after.get(i.target)
	if all == null:
		all = After.new()
		n.after[i.target] = all
	all.who.append(i)


static func add(w, e: Dictionary) -> Dictionary:
	var kind: Dictionary = w.kinds[e.get("kind", "stander")]
	var at: Vector2 = w.from_plain(e.at)
	var look: Dictionary = e.get("look", {})
	var i := {
		"id": e.id, "kind": e.get("kind", "stander"), "look": look, "at": at, "facing": float(e.get("facing", 0.0)),
		"state": "dead" if e.get("dead", false) else ("lying" if e.get("lying", false) else "idle"), "doubt": e.get("dead", false), "health": float(kind.health), "ears": float(kind.ears),
		"home": at, "home_facing": float(e.get("facing", 0.0)), "inside": w.body.is_inside(at), "sits": look.get("sits", false),
		"left": 0.0, "wait": 0.0, "place": at, "target": "", "last": at, "lost": 0.0, "sure": 0.0, "reel": 0.0, "reach": 0.0,
		"groan": 1.0, "strong": 0.0, "drift": _between(w, kind.drift_every), "door": "", "quick": false, "tried": 0.0, "hunted": 0.0, "heard": 0.0, "went": Vector2.ZERO, "seek": at, "pause": 0.0, "off": 0.0, "pace": _between(w, kind.paces) * (w.numbers.fight.limps if look.get("limps", false) else 1.0)}
	if spares() and not kind.has("mind"):
		_first_turn(w, i, w.s.infected.size())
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
	var state: String = i.state
	return state == "come" or state == "hunt" or state == "grab" or state == "linger" or state == "beat"


static func rise(w, id: String) -> void:
	var i = w.s.infected.get(id)
	if i == null or i.state != "lying":
		return
	i.state = "rising"
	i.left = w.kinds[i.kind].rise
	w.act(id, "rise", i.left)
	w.noise.only_players(w, "cloth", i.at, 14.0, id)


## Whether a noise would change nothing, even if nothing lay between: before anybody looks for walls. `hear` decides the rest.
static func is_past_caring(_w, i: Dictionary, far: float, loud: float) -> bool:
	return i.state == "hunt" and i.lost < 0.8 or i.state != "idle" and i.strong > (loud - far) / loud * minf(loud, 40.0) * 1.3


static func hear(w, i: Dictionary, at: Vector2, far: float, loud: float, by: String) -> void:
	if i.state in ["lying", "rising", "grab", "dead"] or w.kinds[i.kind].has("mind"):
		return
	if i.state == "hunt" and i.lost < 0.8:
		return
	if i.state == "beat" and by == "door":
		return      # that is their own fist
	if i.state == "come" and w.s.infected.has(by):
		return      # one of them fell. Whoever is on the way somewhere goes on, or it would search beside the dead and forget the rest
	var strong := (loud - far) / loud * minf(loud, 40.0)
	if i.state != "idle" and i.strong > strong * 1.3:
		return
	if i.state == "beat" and at.distance_to(i.place) < 8.0:
		i.left = 45.0
		return      # still the same house: goes on at this door
	i.strong = strong
	# the further away, the less it knows where
	i.place = at + Vector2.from_angle(w.rng.randf() * TAU) * far * w.numbers.hearing.off_share * w.rng.randf()
	i.quick = loud >= 60.0
	i.went = Vector2.ZERO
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
	if most >= 99:
		return true
	# A noise asks this once for everybody who stands there. Nobody lies down, falls or stops without `act`, so until the next one
	# the answer is the same. After it, it's still too many as long as those who were counted last are up
	var all: Dictionary = w.s.infected
	var moment := Vector3i(w.turn, w.acts, all.size())
	if w.full_at == moment:
		return false
	var up: Array = w.up
	if up.size() >= most:
		var still := true
		for i in up:
			if not is_awake(i) or not is_same(all.get(i.id), i):
				still = false
				break
		if still:
			w.full_at = moment
			return false
	up = []
	for i in all.values():
		if is_awake(i):
			up.append(i)
			if up.size() >= most:
				break
	w.up = up
	if up.size() < most:
		return true
	w.full_at = moment
	return false


static func wake(w, i: Dictionary) -> void:
	w.count.woken += 1
	i.state = "come"
	if i.has("next"):
		i.next = mini(i.next, _next(w, i, 5))      # not half a second later than the others
	i.groan = w.rng.randf_range(0.2, 1.0)
	if i.sits:
		# out of the chair first
		i.sits = false
		i.reel = 1.8
		w.act(i.id, "rise", 1.8)


## Whether somebody else than the count of steps says who thinks when.
static func spares() -> bool:
	return bool(saves.get("turns", false))


static func _number(what: String, ours: float) -> float:
	var v = saves.get(what, false)
	return ours if v is bool and v else 0.0 if v is bool else float(v)


## All of them, for one step, in place of the count of steps in world.gd: with "turns". Each one knows itself when it thinks
## next (`next`) and when it did last (`thought`), so that times come out the same however long that was.
static func tick_all(w, dt: float) -> void:
	var due := []
	var n := 0
	var turn: int = w.turn
	for i in w.s.infected.values():
		n += 1
		var state: String = i.state
		if state == "dead":
			continue
		var next: int = i.get("next", -AGES - 1)
		if next > turn and next <= turn + LONGEST:
			if state == "hunt" or state == "grab" or state == "rising" or i.reel > 0.0:
				tick(w, i, dt, false, dt)
			continue
		if next < turn - AGES:
			if w.kinds[i.kind].has("mind"):
				tick(w, i, dt, (turn + n) % 5 == 0, dt * 5)
				continue
			_first_turn(w, i, n)      # out of an older save, or switched on just now
		due.append(i)
	var most := int(_number("turns", TURNS))
	if most > 0:
		most = maxi(most, n / 12)       # so that nobody waits longer than a second for it, however many there are
	if most > 0 and due.size() > most:
		due = _whose_turn(w, due, most, dt)
	for i in due:
		var since: float = clampi(w.turn - i.thought, 1, LONGEST) * dt
		i.thought = w.turn
		tick(w, i, dt if _is_quick(i) else since, true, since)
		i.next = w.turn + 5 if i.next < w.turn else _next(w, i, 5)


## In every step something of theirs goes on.
static func _is_quick(i: Dictionary) -> bool:
	return i.reel > 0.0 or i.state in ["hunt", "grab", "rising"]


static func _first_turn(w, i: Dictionary, n: int) -> void:
	i["slot"] = n % LONGEST        # not `i.slot`: a new key would be a StringName, and another one once it was saved
	i["next"] = _next(w, i, 5)
	i["thought"] = w.turn


## Its next step out of so many. Each keeps to a place in the row of its own, or all who heard one shot would think together from then on.
static func _next(w, i: Dictionary, often: int) -> int:
	return w.turn + 1 + posmod(int(i.slot) - w.turn - 1, often)


## More want to think than may. First whoever has thought of nothing for a second, then whoever is close to whom it is after, then those who
## have waited longest, hunters a little before the others. Who has to wait is asked again in the next step, and only does what goes on by itself.
static func _whose_turn(w, due: Array, most: int, dt: float) -> Array:
	var waits := []
	for k in 61:
		waits.append([])
	for i in due:
		var late: int = clampi(w.turn - i.next, 0, LONGEST)
		if late >= LONGEST - 5:
			late += 40
		elif i.state == "hunt" or i.state == "beat":
			late += 20 if i.at.distance_squared_to(i.last) < 36.0 else 5
		waits[late].append(i)
	var out := []
	for k in range(waits.size() - 1, -1, -1):
		for i in waits[k]:
			if out.size() < most:
				out.append(i)
			elif _is_quick(i):
				tick(w, i, dt, false, dt)
	return out


## `dt` since the last call, `since` since it last thought.
static func tick(w, i: Dictionary, dt: float, think: bool, since: float) -> void:
	var kind: Dictionary = w.kinds[i.kind]
	if kind.has("mind"):
		if kind.mind == "liar":
			w.liar.tick(w, i, dt, think)
			if i.state == "grab" and not w.now.after.is_empty():
				_joins(w.now, i)
			return
		if kind.mind == "tied":
			return
	var state: String = i.state
	if state == "lying":
		return
	if state == "rising":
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
	if state == "hunt" and i.lost < 0.5:
		_grab(w, i, dt)
	elif state == "grab":
		var h = w.s.heroes.get(i.target)
		if h == null or h.state != "grabbed" or not i.id in h.held:
			i.state = "hunt"
		else:
			w.body.turn(i.id, (h.at - i.at).angle(), 6.0)
		return
	if i.state != "idle":
		i.groan -= dt
		if i.groan <= 0.0:
			i.groan = w.numbers.loud.groan_every * w.rng.randf_range(0.7, 1.4)
			if i.heard > 0.0 and i.state == "come":
				w.noise.only_players(w, "shuffle", i.at, i.heard, i.id)
			else:
				w.noise.only_players(w, "groan", i.at, w.numbers.loud.groan, i.id)
	if think and i.state != "grab":
		_think(w, i, kind, since)


static func _think(w, i: Dictionary, kind: Dictionary, dt: float) -> void:
	if i.state == "idle":
		var known = w.insides.get(i.id)        # most of those who stand about have stood there the last time, too
		if known == null or known[0] != i.at:
			known = [i.at, w.body.is_inside(i.at)]
			w.insides[i.id] = known
		i.inside = known[1]
	else:
		i.inside = w.body.is_inside(i.at)
	i.strong = maxf(0.0, i.strong - dt * 1.5)
	i.hunted = i.hunted + dt if i.state == "hunt" else maxf(0.0, i.hunted - dt)
	_find(w, i, dt)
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
			var edge: Vector2 = w.body.nearest(i.at, i.last)
			# a body that is still looking for a way says "here". That counts only once they stand right before it
			var knows: bool = edge != i.at or i.at.distance_to(i.last) < 3.0 and not w.body.is_going(i.id)
			var shut: bool = i.lost < 0.5 and knows and edge.distance_to(i.last) > w.numbers.fight.grab_reach
			var to: Vector2 = _along(w, i, edge) if shut else _beside(w, i) if i.lost < 0.5 else i.last
			if shut and to == i.at:
				# sees somebody through wire: beats at what is in the way, or shakes it
				if _at_a_door(w, i, i.last):
					return
				_faces(w, i, kind)
				w.act(i.id, "hit")
				return
			if to == i.at:
				_faces(w, i, kind)
			else:
				w.body.go(i.id, to, minf(speed * i.pace, w.now.fast if i.hunted < w.now.fast_for else w.now.slow))
				if kind.has("turn"):
					w.body.turn(i.id, (i.last - i.at).angle(), kind.turn)
			w.act(i.id, "hurry")
			if i.lost > kind.lose or (i.lost > 0.5 and not w.body.is_going(i.id)):
				if not _at_a_door(w, i, i.last):
					i.state = "come"
					i.place = i.last
					i.target = ""
		"come":
			if i.tried == 0.0 and i.at.distance_to(i.place) < 14.0:
				var end: Vector2 = w.body.nearest(i.at, i.place)
				if end != i.at and end.distance_to(i.place) > 1.5 and _at_a_door(w, i, i.place):
					return      # behind something shut: to the door at once, not first to the nearest wall
			w.body.go(i.id, i.place, kind.walk * i.pace * (1.35 if i.quick else 1.0))
			if w.body.is_going(i.id):
				w.act(i.id, "come")
				i.tried += dt
				if i.tried > 90.0:
					_linger(w, i, kind)
				elif i.at.distance_to(i.place) < 1.3 and _others(w, i, 0.9) or i.at.distance_to(i.place) < 3.0 and _in_front(w, i, i.place):
					_linger(w, i, kind)      # somebody stands there already
			elif (i.at.distance_to(i.place) < 2.5 and w.body.sees(i.at, i.place)) or not _at_a_door(w, i, i.place):
				_linger(w, i, kind)
		"linger":
			# looks behind the next corner, stops, turns its head, goes on to where none of the others looks. Then it stays where it is
			i.left -= dt
			i.pause -= dt
			if w.body.is_going(i.id):
				w.act(i.id, "come")
			elif i.pause > 0.0:
				w.act(i.id, "stand")
				if w.rng.randf() < dt * 0.4:
					w.body.turn(i.id, i.facing + w.rng.randf_range(-1.8, 1.8), 1.6)
			elif i.left > 0.0 or i.left > -8.0 and _others(w, i, 1.6):
				i.place = _search(w, i)
				i.pause = i.at.distance_to(i.place) / kind.walk + w.rng.randf_range(0.8, 2.5)
				w.body.go(i.id, i.place, kind.walk * i.pace * 0.8)
			else:
				i.state = "idle"
				w.act(i.id, "stand")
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


## The way of somebody who hunts: straight on, or round to the next free side where others are already in front. Its own place if it
## has arrived, or if there is no room to get any nearer.
static func _beside(w, i: Dictionary) -> Vector2:
	var n: Now = w.now
	var last: Vector2 = i.last
	var off: Vector2 = i.at - last
	var far := off.length()
	if far < n.reach * 0.85:
		return i.at
	if far > n.sides_from or i.off > 0.2 and i.went.dot(off) < 0.0:
		return last         # somebody who walks off is followed, not gone round
	var all := _all_after(w, n, i.target)
	if all.from != last:
		all.from = last
		all.far.clear()
		all.angle.clear()
	for k in range(all.far.size(), all.who.size()):
		var d: Vector2 = all.who[k].at - last
		all.far.append(d.length())
		all.angle.append(d.angle())
	# who may stand nearer, and where, seen from whom they are after. Whether somebody really counts is asked only where it matters
	var some := PackedInt32Array()
	var taken := PackedFloat64Array()
	for k in all.far.size():
		if all.far[k] <= far:
			some.append(k)
			taken.append(all.angle[k])
	var mine := off.angle()
	var hand := -1.0 if i.pace * 1000.0 - floorf(i.pace * 1000.0) < 0.5 else 1.0      # some go left first, some right
	var room := n.side * 0.8
	for k: float in [0.0, 1.0, -1.0, 2.0, -2.0, 3.0, -3.0, 4.0]:
		var side: float = mine + k * hand * n.side
		var free := true
		for t in taken.size():
			if absf(angle_difference(taken[t], side)) < room and _is_nearer(i, all.who[some[t]], all.far[some[t]] == far):
				free = false
				break
		if not free:
			continue
		if k == 0.0:
			return last
		var to: Vector2 = last + Vector2.from_angle(side) * clampf(far * 0.8, n.reach * 0.8, 4.0)
		if w.body.sees(last, to) and w.body.nearest(i.at, to).distance_to(to) < 0.3:
			return to
	if far < 2.5:
		for k in some:         # one of them is right in front
			var o: Dictionary = all.who[k]
			if o.at.distance_to(i.at) < 0.8 and _is_nearer(i, o, all.far[k] == far) and absf(angle_difference((o.at - i.at).angle(), (-off).angle())) < 0.6:
				return i.at
	return last


## Whether this one, no farther away from whom `i` is after, is after the same one at this moment.
static func _is_nearer(i: Dictionary, o: Dictionary, level: bool) -> bool:
	return o.target == i.target and (o.state == "hunt" or o.state == "grab") and (not level or o.id < i.id)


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
	i.seek = i.place
	i.pause = w.rng.randf_range(0.6, 2.0)
	i.left = _between(w, kind.linger)
	i.target = ""
	w.body.stop(i.id)


## Stands and looks at whom it is after, without turning for every small step they take.
static func _faces(w, i: Dictionary, kind: Dictionary) -> void:
	if w.body.is_going(i.id):
		w.body.stop(i.id)
	if absf(angle_difference(i.facing, (i.last - i.at).angle())) > 0.2:
		w.body.turn(i.id, (i.last - i.at).angle(), kind.get("turn", w.numbers.fight.turns))


## Before something that nobody gets through they stand side by side, each at a place of its own. Its own place once it is there.
static func _along(w, i: Dictionary, edge: Vector2) -> Vector2:
	if i.at.distance_to(edge) > 4.0:
		return edge
	var line: Vector2 = (i.last - edge).normalized().orthogonal()
	var best: Vector2 = i.at
	var least := INF
	for k in [0, 1, -1, 2, -2, 3, -3]:
		var to: Vector2 = w.body.nearest(i.at, edge + line * 0.8 * k)
		var far: float = i.at.distance_to(to) + 0.5 * absf(k)
		if far < least and not _is_taken(w, i, to):
			least = far
			best = to
	return i.at if i.at.distance_to(best) < 0.35 else best


## Another one who hunts stands at this place.
static func _is_taken(w, i: Dictionary, to: Vector2) -> bool:
	for o in w.near_infected(to, 1.0):
		if o.at.distance_squared_to(to) < 0.37 and o.state == "hunt" and o.id != i.id and o.at.distance_to(to) < 0.6:
			return true
	return false


## Where to look next: first on in the direction in which somebody went, then round about, away from the others.
static func _search(w, i: Dictionary) -> Vector2:
	if i.went != Vector2.ZERO:
		var on: Vector2 = w.body.nearest(i.at, i.seek + i.went * w.rng.randf_range(3.0, 6.0))
		i.went = Vector2.ZERO
		if on.distance_to(i.at) > 1.0 and w.body.way(i.at, on) < 12.0:
			return on
	var best: Vector2 = i.at
	var most := -INF
	for k in 5:
		var to: Vector2 = w.body.nearest(i.at, i.seek + Vector2.from_angle(w.rng.randf() * TAU) * w.rng.randf_range(2.0, 6.0))
		var room := 5.0
		for o in w.near_infected(to, 11.0):       # whoever lingers looks for a place up to 6 metres from where he is
			if o.id != i.id and o.state != "dead":
				room = minf(room, minf(to.distance_to(o.at), to.distance_to(o.place) if o.state == "linger" else 5.0))
		if room > most and to.distance_to(i.at) > 1.0 and w.body.way(i.at, to) < 12.0:
			most = room
			best = to
	return best


static func _others(w, i: Dictionary, near: float) -> bool:
	var at: Vector2 = i.at
	for o in w.near_infected(at, near + 0.3):
		if o.at.distance_to(at) < near and o.id != i.id and o.state != "dead" and o.state != "lying":
			return true
	return false


## One of the others stands right in the way.
static func _in_front(w, i: Dictionary, to: Vector2) -> bool:
	for o in w.near_infected(i.at, 1.2):
		if o.at.distance_to(i.at) < 0.9 and o.id != i.id and o.state != "dead" and o.state != "lying" and not w.body.is_going(o.id) and absf(angle_difference((o.at - i.at).angle(), (to - i.at).angle())) < 0.7:
			return true
	return false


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
static func _find(w, i: Dictionary, dt: float) -> void:
	var n: Now = w.now
	var e: Eyes = n.eyes.get(i.kind)
	if e == null:
		e = _eyes_of(w, n, i.kind)
	var at: Vector2 = i.at
	var best := ""
	var best_at := Vector2.ZERO
	var least := INF
	var idle: bool = i.state == "idle"
	var awake := 0 if idle else 1
	var most2: PackedFloat64Array = e.most2[awake]
	for k in most2.size():
		var d := n.at[k] - at
		if d.length_squared() > most2[k]:
			continue
		var h: Dictionary = n.heroes[k]
		if h.state != "up" and h.state != "grabbed" or h.unseen > 0.0 or h.get("car", "") != "":
			continue        # in a car: the car itself is what they go for
		var far := d.length()
		if far >= least:
			continue
		var most: float = e.most[awake][k]
		if n.night:
			# as light.shows
			if n.torch[k]:
				most *= n.beam if absf(angle_difference(h.facing, (at - n.at[k]).angle())) < n.beam_half else n.glow
			else:
				if n.lit[k] == 0:
					n.lit[k] = 1 if w.light.is_lit(w, h.at) else 2
				most *= n.bright if n.lit[k] == 1 else n.dark
		elif n.torch[k]:
			most *= 1.4
		if far > most:
			continue
		if far > 0.8 and (h.state == "up" or far > 3.0) and absf(angle_difference(i.facing, d.angle())) > e.half:
			continue
		if not w.body.sees(at, h.at):
			continue
		# somebody who is held already interests the others less
		least = far + (3.0 if h.held.size() >= 2 else 0.0)
		best = h.id
		best_at = h.at
		i.see_share = 1.0 - far / most
	if n.prey < 0:
		n.prey = int(w.has_prey())
	if n.prey:
		var eyes: float = e.far[awake]
		var eyes2 := eyes * eyes * 1.001
		for p in w.near_prey(at, eyes):
			if at.distance_squared_to(p.at) > eyes2:
				continue
			var far: float = at.distance_to(p.at)
			if far >= eyes:
				continue
			# whoever screams seems nearer
			var seems: float = far / (1.0 + float(p.get("loud", 0.0)) / 14.0)
			if seems < least and absf(angle_difference(i.facing, (p.at - at).angle())) < e.half and w.body.sees(at, p.at):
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
		i.sure += dt / e.notice * (0.5 + 1.5 * i.see_share)
	if i.sure < 1.0:
		return
	if idle:
		if not may_wake(w):
			return
		wake(w, i)
	if i.state == "beat" and best_at.distance_to(w.body.nearest(i.at, best_at)) > n.reach:
		i.place = best_at        # still behind the wire
		return
	var same: bool = i.state == "hunt" and i.target == best
	i.off = i.last.distance_to(best_at) if same else 0.0
	if i.off > 0.1:
		i.went = (best_at - i.last).normalized()
	i.state = "hunt"
	i.target = best
	i.last = best_at
	i.lost = 0.0
	if not same and not n.after.is_empty():
		_joins(n, i)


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
	if i.at.distance_to(h.at) > w.now.reach or h.rest > 0.0 or not w.body.sees(i.at, h.at):
		i.reach = maxf(0.0, i.reach - dt)
		return
	if w.kinds[i.kind].has("turn") and not is_covered(w, i, h.at):
		return      # somebody got round behind it
	# a moment to react, always
	i.reach += dt
	if i.reach < w.numbers.fight.aim_grab:
		return
	i.reach = 0.0
	if h.held.size() >= w.now.holders:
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
	if not kind.has("turn"):
		i.wait = 0.0        # nobody finishes thinking first, apart from the heavy ones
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
		if not by in ["", "car"] and not kind.has("turn"):
			w.body.turn(i.id, (from - i.at).angle(), w.numbers.fight.turns)      # comes round while it reels. A heavy one doesn't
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
	for g in w.guests:
		if g.has_method("foe_fell"):
			g.foe_fell(i.at, by)
	w.body.stop(i.id)
	w.act(i.id, "fall", 1.0)
	w.noise.make(w, "fall", i.at, w.numbers.loud.fall, i.id)
	w.tell_who_sees(i.at, {"kind": "blood", "at": w.plain(i.at)}, by)


static func _between(w, a: Array) -> float:
	return w.rng.randf_range(a[0], a[1])
