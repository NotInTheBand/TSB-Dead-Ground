extends RefCounted
## What the crew's rules (jobs, hiring, hired, barks, chatter, posts, ice) ask, answered from the world and its body. They know
## nothing of either, so each can be tried in a small made-up world (dev/tests/small_world.gd), which answers the same.
## Whoever belongs to the crew (soldiers of both armies, hired men, the woman to be walked across) stands in `men`.

const SIGNS := ["stand", "kneel", "halt", "warn", "lower", "wave_off", "beckon", "hands_up"]  ## what somebody tells others without a word
const TRAIL := 60  ## points a player leaves behind, half a metre apart
const REACHES := {"whisper": 8.0, "say": 22.0, "shout": 45.0}

var w
var crew
var time: float:
	get:
		return w.time
var men: Dictionary:  ## id -> {at, facing, side, up, health, speed, goal, look, name}
	get:
		return w.s.crew.men
var _points := {}  ## name -> Vector2
var _seats := {}  ## man -> the car he sits in. Found anew from the cars whenever it is lost
var _reach := {}  ## who -> [until, to, yes]: ways are dear, so an answer counts for a second


func setup(world, crew_) -> void:
	w = world
	crew = crew_
	for name in w.scene.crew.get("points", {}):
		_points[name] = w.from_plain(w.scene.crew.points[name])


## Somebody new, or the same one put there again.
func put(id: String, e: Dictionary) -> void:
	var at_: Vector2 = w.from_plain(e.at)
	men[id] = {"at": at_, "facing": float(e.get("facing", 0.0)), "side": e.get("side", ""), "up": true, "health": 100.0, "speed": 0.0,
		"goal": at_, "look": e.get("look", {}), "name": e.get("name", "")}
	w.body.put(id, "person", at_, men[id].facing, men[id].look)


## Before anybody thinks: where everybody is now.
func tick(dt: float) -> void:
	_look_into_cars()
	for id in men:
		var man: Dictionary = men[id]
		var now: Vector2 = w.body.where(id)
		man.speed = now.distance_to(man.at) / dt
		man.at = now
		man.facing = w.body.facing(id)
	for h in w.s.heroes.values():
		var trail_: Array = w.s.crew.trails.get_or_add(h.id, [])
		if trail_.is_empty() or trail_.back().distance_to(h.at) > 0.5:
			if not trail_.is_empty():
				w.s.crew.ways[h.id] = (h.at - trail_.back()).angle()
			trail_.append(h.at)
			if trail_.size() > TRAIL:
				trail_.pop_front()


func _hero(id: String) -> Variant:
	return w.s.heroes.get(id)


## ---- Who and where

## What differs by level (numbers.json, `levels`).
func lv(what: String):
	return w.lv(what)


func roll() -> float:
	return w.rng.randf()


## ---- Money (rules/purse.gd)

var purse:
	get:
		return w.purse


func purse_of(hero: String) -> Dictionary:
	return w.s.heroes[hero].purse


func money(hero: String, kind: String, more: int, why: String, from := "") -> bool:
	return w.money(w.s.heroes[hero], kind, more, why, crew.words.jobs.get(from, from) if why == "job" else from)


func has_place(name: String) -> bool:
	return _points.has(name)


func place(name: String) -> Vector2:
	return _points[name]


func heroes() -> Array:
	return w.s.heroes.keys()


func host() -> String:
	return str(w.players[0].id)


## ---- Soldiers who live by themselves (rules/soldiers.gd) and stand in a camp. In Defilade they are the game's own.

func _soldier(id: String) -> Variant:
	return w.s.soldiers.men.get(id) if w.s.has("soldiers") else null


func _soldiers():
	for g in w.guests:
		if g.get("KIND") == "soldiers":
			return g
	return null


func is_soldier(id: String) -> bool:
	return _soldier(id) != null


func is_against(id: String) -> bool:
	var m = _soldier(id)
	return m != null and _soldiers().is_against(m)


## Weapons up at this place, or down again with INF.
func aims(id: String, at_: Vector2) -> void:
	if at_.is_finite():
		_soldiers().raise([id], at_)
	else:
		_soldiers().lower([id])


## They become enemies, and stay it. Never somebody whom a player leads. false: they can't.
func turn_against(ids: Array) -> bool:
	return _soldiers().turn_against(ids.filter(func(id): return not crew.hired.m.has(id)))


func is_turning(id: String) -> bool:
	var m = _soldier(id)
	return m != null and m.turns >= 0.0


func is_there(id: String) -> bool:
	return is_soldier(id) or men.has(id) or w.s.heroes.has(id) or w.s.infected.has(id)


func is_up(id: String) -> bool:
	if is_soldier(id):
		return _soldier(id).up
	if men.has(id):
		return men[id].up
	var h = _hero(id)
	return h != null and h.state == "up"


## Whether somebody can still tell others what to do.
func can_speak(id: String) -> bool:
	var h = _hero(id)
	return h != null and h.state != "dead"


func needs_help(id: String) -> bool:
	var h = _hero(id)
	return h != null and h.state == "down"


## Somebody kneels beside a player who is down, for so long already. True once the player is up.
func help(by: String, id: String, seconds: float) -> bool:
	var h = _hero(id)
	h.left = maxf(h.left, 0.5)  # nobody bleeds away under his hands
	w.act(by, "kneel")
	if seconds < w.numbers.down.help_hired:
		return false
	w.act(by, "stand")
	w.hero.get_up(w, h, 100.0 * w.numbers.down.back_with, by)
	return true


func at(id: String) -> Vector2:
	if is_soldier(id):
		return _soldier(id).at
	for part in [men, w.s.heroes, w.s.infected]:
		if part.has(id):
			return part[id].at
	return Vector2.ZERO


func look(id: String) -> float:
	if is_soldier(id):
		return _soldier(id).facing
	for part in [men, w.s.heroes, w.s.infected]:
		if part.has(id):
			return part[id].facing
	return 0.0


## Where somebody is walking to, or looking if they stand.
func heading(id: String) -> float:
	return w.s.crew.ways.get(id, look(id))


## Whether somebody sits by a stove that keeps them safe.
func by_stove(id: String, near: float) -> bool:
	return w.s.stoves.keys().any(func(x): return w.s.spots.has(x) and w.s.spots[x].at.distance_to(at(id)) <= near)


func pace(id: String) -> float:
	if men.has(id):
		return men[id].speed
	var h = _hero(id)
	return h.moved if h != null else 0.0


## Which army somebody is seen to belong to: "west", "ru" or "" for neither.
func side(id: String) -> String:
	if w.s.heroes.has(id):
		return "west"
	if is_soldier(id):
		return "ru" if _soldier(id).side == "east" else "west"
	return men[id].side if men.has(id) and men[id].side in ["west", "ru"] else ""


## The same, with "town" for whoever belongs to neither army.
func faction(id: String) -> String:
	var of := side(id)
	return of if of != "" else "town"


## How somebody stands who has nothing else to do. "": as always.
## `how`: one of SIGNS, "" for just standing there.
func pose(id: String, how: String) -> void:
	if men.has(id) and men[id].up and not w.body.is_going(id) and w.acting(id) in SIGNS and w.acting(id) != ("stand" if how == "" else how):
		w.act(id, "stand" if how == "" else how)


func acting(id: String) -> String:
	return w.acting(id)


## A movement for a moment, or for good without `seconds`.
func does(id: String, what: String, seconds := 0.0) -> void:
	if is_up(id):
		w.act(id, what, seconds)


## Players and the men they lead.
func party() -> Array:
	return heroes() + crew.hired.m.keys().filter(is_there)


func name_of(id: String) -> String:
	var h = _hero(id)
	return h.name if h != null else str(_soldier(id).name if is_soldier(id) else men.get(id, {}).get("name", ""))


func carries(id: String, what: String) -> bool:
	var h = _hero(id)
	return h != null and w.things.has(h, what) > 0


func trail(id: String, back: float) -> Vector2:
	var points: Array = w.s.crew.trails.get(id, [])
	var left := back
	var last := at(id)
	for i in range(points.size() - 1, -1, -1):
		left -= last.distance_to(points[i])
		last = points[i]
		if left <= 0.0:
			break
	return last


## ---- Moving

func turn(id: String, to: float, _dt: float) -> void:
	if is_soldier(id) and (not _soldier(id).knows.is_empty() or w.body.is_going(id)):
		return      # he has something better to look at
	w.body.turn(id, to, deg_to_rad(240.0))


func walk(id: String, to: Vector2, speed: float) -> void:
	if not men.has(id):
		return
	var man: Dictionary = men[id]
	# A goal that moves a little isn't worth a new way in every tick
	if man.goal.distance_to(to) > 0.6 or not w.body.is_going(id):
		man.goal = to
	w.body.go(id, man.goal, speed)
	w.act(id, "run" if speed > 2.6 else ("creep" if speed < 1.1 else "walk"))


func stop(id: String) -> void:
	if men.has(id):
		if w.body.is_going(id):
			w.body.stop(id)
		if men[id].up and w.acting(id) in ["run", "creep", "walk"]:
			w.act(id, "stand")
		return
	var h = _hero(id)
	if h != null:
		h.want = {}
		w.body.stop(id)


func can_reach(id: String, to: Vector2) -> bool:
	var from := at(id)
	if from.distance_to(to) < 1.0 or w.body.clear(from, to):
		return true
	var known: Array = _reach.get(id, [-1.0, to, true])
	if w.time > known[0] or known[1].distance_to(to) > 3.0:
		known = [w.time + 1.0, to, is_finite(w.body.way(from, to))]
		_reach[id] = known
	return known[2]


func way_free(from: Vector2, to: Vector2) -> bool:
	return w.body.clear(from, to)


func nearest_free(p: Vector2) -> Vector2:
	for ring in 8:
		for i in 8:
			var q := p + Vector2.from_angle(i * TAU / 8.0) * ring * 0.6
			if w.body.is_free(q):
				return q
	return p


## ---- In cars. Which man sits in which car lies in the car itself (traffic.gd), and so a save has it.

func _traffic():
	for g in w.guests:
		if g.get("traffic") != null:
			return g.traffic
	return null


func rides(id: String) -> bool:
	return _seats.has(id)


func sits_with(id: String, hero_id: String) -> bool:
	var h = _hero(hero_id)
	return h != null and h.get("car", "") == _seats.get(id, "")


## A man whose player sits in a car goes to it and gets in, if there is a seat left. false: he can't, or needn't.
func board(id: String, hero_id: String) -> bool:
	var h = _hero(hero_id)
	var traffic = _traffic()
	if h == null or traffic == null or h.get("car", "") == "":
		return false
	var c = traffic.cars.get(h.car)
	if c == null or absf(c.speed) > 0.5 or c.riders.size() >= c.seats - 1:
		return false
	var door: Vector2 = traffic.door(c.id)
	if at(id).distance_to(door) > 1.6 and at(id).distance_to(c.at) > c.wide + 1.5:
		if at(id).distance_to(door) > 25.0 or not can_reach(id, door):
			return false
		walk(id, door, 3.6)
		return true
	if traffic.board(id, c.id, "in") != "":
		return false
	_sit(id, c)
	return true


func _sit(id: String, c) -> void:
	_seats[id] = c.id
	w.body.stop(id)
	if w.body.has_method("seat"):
		w.body.seat(id, c.id, c.at)
	w.act(id, "sit")


## Gets out, if the car lets him. false: it goes too fast.
func alight(id: String) -> bool:
	var traffic = _traffic()
	var c = traffic.cars.get(_seats.get(id, "")) if traffic != null else null
	var to: Vector2 = men[id].at
	if traffic != null and traffic.sits_in(id) != "":
		to = traffic.get_out(id)
		if to == Vector2.INF:
			return false
	elif c != null:
		to = traffic.door(c.id)
	_seats.erase(id)
	if w.body.has_method("seat"):
		w.body.seat(id, "", to)
	men[id].at = to
	w.act(id, "stand")
	return true


## Whoever sits in a car by its own word sits there, also after a save; whoever was thrown out of it stands beside it.
func _look_into_cars() -> void:
	var traffic = _traffic()
	if traffic == null:
		return
	var now := {}
	for c in traffic.all:
		for id in c.riders:
			if men.has(id):
				now[id] = true
				if _seats.get(id, "") != c.id:
					_sit(id, c)
	for id in _seats.keys():
		if not now.has(id):
			if men.has(id):
				alight(id)
			_seats.erase(id)


## ---- Seeing

func wall_between(a: Vector2, b: Vector2) -> bool:
	return not w.body.sees(a, b)


func sees(id: String, look_: float, other: String, reach: float, wide: float) -> bool:
	if not is_there(other):
		return false
	var from := at(id)
	var d := at(other) - from
	if d.length() > reach or not is_light_enough(from, other) or (d.length() > 2.0 and absf(angle_difference(look_, d.angle())) > deg_to_rad(wide / 2.0)):
		return false
	return w.body.sees(from, from + d)


## Without light nobody shoots at what is far off.
func is_light_enough(from: Vector2, other: String) -> bool:
	return not w.light.is_night(w) or from.distance_to(at(other)) < w.numbers.night.men or w.light.is_lit(w, at(other))


## Somebody infected who is on their feet. Whoever lies there or only gets up isn't one yet.
func is_foe(id: String) -> bool:
	return w.s.infected.has(id) and not w.s.infected[id].state in ["dead", "lying"]


## Whoever lies there: dead, or one who only seems so. Nobody can tell from afar.
func is_body(id: String) -> bool:
	return w.s.infected.has(id) and w.s.infected[id].state in ["dead", "lying"]


## Who has hold of this player, the nearest to `from`. "": nobody.
func holder(id: String, from: Vector2) -> String:
	var h = _hero(id)
	if h == null or h.state != "grabbed" or h.held.is_empty():
		return ""
	var all: Array = h.held.duplicate()
	all.sort_custom(func(a, b): return at(a).distance_squared_to(from) < at(b).distance_squared_to(from))
	return all[0]


func is_after(id: String) -> bool:
	return w.infected.is_awake(w.s.infected[id])


func foes_near(p: Vector2, reach: float) -> Array:
	var out := []
	var most := reach * reach
	for id in w.s.infected:
		var i: Dictionary = w.s.infected[id]
		if i.at.distance_squared_to(p) <= most and i.state != "dead" and i.state != "lying":
			out.append(id)
	return out


## The same as `foes_near` and then `sees` for each, once for the eyes and once for the ears (all around, `ear` metres). With hundreds about,
## asking one by one was the dearest thing that hired men did.
func foes_seen(id: String, look_: float, reach: float, wide: float, ear: float) -> Array:
	var out := []
	var from := at(id)
	var half := deg_to_rad(wide / 2.0)
	var bright: float = w.numbers.night.men if w.light.is_night(w) else INF      # as in `is_light_enough`
	for foe in w.s.infected:
		var i: Dictionary = w.s.infected[foe]
		var d: Vector2 = i.at - from
		var far := d.length()
		if far > reach or i.state == "dead" or i.state == "lying":
			continue
		if far > ear and far > 2.0 and absf(angle_difference(look_, d.angle())) > half:
			continue
		if (far < bright or w.light.is_lit(w, i.at)) and w.body.sees(from, from + d):
			out.append(foe)
	return out


## Whether one of these is a foe and nearer than that.
func is_one_within(ids: Dictionary, p: Vector2, reach: float) -> bool:
	var all: Dictionary = w.s.infected
	for id in ids:
		var i = all.get(id)
		if i != null and i.at.distance_to(p) < reach and i.state != "dead" and i.state != "lying":
			return true
	return false


## Whom of these somebody at `from` shoots at: whoever is close and coming counts most, then whoever is close to the player he belongs to,
## and before all whoever he was sent against. "": nobody.
func worst_foe(ids: Array, from: Vector2, leader: String, target: String) -> String:
	var best := ""
	var best_worth := -INF
	var all: Dictionary = w.s.infected
	var by: Vector2 = at(leader) if leader != "" else Vector2.INF
	for foe in ids:
		var i = all.get(foe)
		if i == null:
			continue
		var worth: float = -from.distance_to(i.at) + (200.0 if foe == target else 0.0)
		if worth + 35.0 <= best_worth or i.state == "dead" or i.state == "lying":		# most are too far off to be it, whatever else they do
			continue
		if w.infected.is_awake(i):
			worth += 15.0
		if leader != "" and i.at.distance_to(by) < 6.0:
			worth += 20.0
		if worth > best_worth:
			best = foe
			best_worth = worth
	return best


func friends_near(p: Vector2, reach: float) -> Array:
	return (men.keys() + heroes()).filter(func(id): return at(id).distance_squared_to(p) <= reach * reach)


func danger(p: Vector2, reach: float) -> bool:
	return not foes_near(p, reach).is_empty()


## Whether there is anything going on that ends small talk.
func alarmed() -> bool:
	return w.s.infected.values().any(func(i): return w.infected.is_awake(i))


## ---- Doing

func noise(p: Vector2, reach: float, kind: String, by: String) -> void:
	w.noise.make(w, kind, p, reach, by, kind != "voice")


## A shot to look at. The noise and the wound are extra.
func shows(by: String, target: String, to: Vector2, does: bool, burst := 1) -> void:
	w.shot(by, at(by), target, to, does, burst)


func hit(id: String, damage: float, by: String) -> void:
	if w.s.infected.has(id):
		w.infected.hurt(w, w.s.infected[id], damage, at(by) if by != "" else at(id), by, 0.45, 0.25)
	else:
		harm(id, damage, by)


## A bullet hits whoever it is, by the rules for them. Plates stop some of it: whatever isn't a bullet doesn't come this way.
func harm(id: String, damage: float, by: String) -> void:
	var h = _hero(id)
	if h != null:
		w.hero.hurt(w, h, w.vest.stops(w, h, damage, at(by)) if by != "" else damage, by)
	elif men.has(id):
		crew.hurt(id, _through_plates(id, damage, at(by)) if by != "" else damage)
	elif w.s.infected.has(id):
		hit(id, damage, by)


func _through_plates(id: String, damage: float, from: Vector2) -> float:
	if crew.gear != null and crew.gear.m.has(id):
		return crew.gear.stops(id, damage, heading(id), at(id), from)
	return w.vest.stops_man(w, id, damage, heading(id), at(id), from)


func say(id: String, words: String, small: String, how: String, _pause := 0.9) -> void:
	var from := at(id)
	var far: float = REACHES.get(how, 22.0)
	var seconds: float = w.numbers.talk.seconds + w.numbers.talk.each_letter * maxi(words.length(), small.length())
	for h in w.s.heroes.values():
		if h.state == "dead" or h.at.distance_to(from) > far:
			continue
		var g: Dictionary = w.noise.guess(w, h, from, far)
		w.tell(h.id, {"kind": "say", "who": id, "name": name_of(id), "how": "shout" if how == "shout" else "near", "text": words, "under": small,
			"seconds": snappedf(seconds, 0.1), "at": w.plain(g.at), "off": snappedf(g.off, 0.1), "answers": crew.hired != null and crew.hired.m.has(id)})


func tell(what: String, more: Dictionary) -> void:
	crew.told(what, more)
