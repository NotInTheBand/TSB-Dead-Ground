extends RefCounted
## Grown townspeople. They go about their day until they see or hear something. Fear is one number, 0 to 100, from
## which the mood follows. It jumps from one to the next by sight and by noise, and wears off slowly.
## Who is bitten falls and gets up later in the same clothes.

const CALM := 0
const UNEASY := 1
const AFRAID := 2
const PANIC := 3
const EVERY := 3                       # each person thinks in every third tick, looks about in every sixth
const FAR := 130.0                     # metres. Whoever is calm and so far from every player rests: thinks a fifth as often
const RESTS := 5
const AT_THE_WINDOW := 4.0
const RESTS_AT_HOME := 45.0            # the same for whoever is at home behind walls

class Person:
	var id := ""
	var name := ""
	var look := {}
	var at := Vector2.ZERO
	var way := Vector2.RIGHT           # where they walk
	var speed := 0.0
	var state := "up"                  # up held down car inside
	var act := ""
	var act_until := 0.0
	var keep := false                  # a name in the story: the outcome is kept
	var born := 0.0
	# Mind
	var fear := 0.0
	var mood := 0
	var floor_ := 0.0                  # never calmer than that again
	var zone := ""                     # the part of the scene they are in, with a mood and words of its own
	var nerve := 1.0                   # below 1 is easily frightened
	var knows := false                 # has seen what they do
	var threat := Vector2.INF
	var threat_at := -99.0
	var health := 100.0
	var family := ""
	var car := ""
	var home := ""
	var lines: Array = []
	# What they are about
	var day: Array = []
	var step := -1
	var plan := "day"                  # day home away car family kneel check gather cower knock story flee soldiers
	var until := 0.0
	var goal := Vector2.INF
	var there := false
	var target := ""
	var goes := false                  # was sent, and the body should be going
	var last := Vector2.ZERO
	var still := 0.0
	var pause := 0.0                   # waits at the kerb until then
	var paused := false
	var waited := 0.0
	var fallen := 0.0
	var place := ""                    # a place in a queue or on a bench
	var next_say := 0.0
	var next_scream := 0.0
	var next_plan := 0.0
	var loud := 0.0
	var loud_until := 0.0
	var holder := ""
	var held_until := 0.0
	var bitten := false
	var falls_at := 0.0
	var rises_at := 0.0
	var steps_n := 0
	var rest := 0.0

var all: Array[Person] = []
var by_id := {}
var time := 0.0
var fates := {}                        # who isn't here any more: id -> away | infected | dead
var count := {"bitten": 0, "risen": 0, "away": 0, "dead": 0, "falls": 0, "screams": 0, "lines": 0}

var dwellers                           # rules/dwellers.gd on a land with cities: who has a home there. null everywhere else

var _parts := {}
var _body
var _d := {}
var _words := {}
var _dice := RandomNumberGenerator.new()
var _n := 0
var _made := 0
var _places := {}
var _homes := {}
var _queues := {}
var _away: Array = []
var _walks := INF                      # metres. Nobody goes further than that for a place or a home, so that a large scene isn't crossed on foot
var _days := {}
var _want := 0                         # as many as this live here while the town is quiet
var _next_come := 0.0
var _infected := {}
var _heroes: Array = []
var _said := {}
var _shown: Array = []                 # when the last lines were shown
var _next_scream := 0.0
var _mood_n := [0, 0, 0, 0]
var _alarmed := 0.0
var _it_is_real := false               # somebody here has seen what they do
var _taken := {}                       # place -> who
var _zones := {}                       # name -> {at, reach, floor, words}
var _silent := {}                      # zone -> until when nobody there says a word


## `kept`: what keep() gave at the end of an earlier scene.
func setup(lib, parts: Dictionary, scene: Dictionary, seed_: int, kept := {}) -> void:
	_parts = parts
	_body = parts.body
	_dice.seed = seed_ * 17 + 3
	_d = lib.json("data/people")
	_words = lib.json("data/people_words")
	var town: Dictionary = scene.get("town", {})
	for n in town.get("places", {}):
		var p: Array = town.places[n]
		_places[n] = [_v(p)] if not p[0] is Array else p.map(_v)
	for h in town.get("homes", []):
		_homes[h.id] = {"id": h.id, "at": _v(h.at), "door": h.get("door", ""), "room": int(h.get("room", 6)), "in": [], "barred": false,
				"facing": float(h.get("facing", 0.0)), "shop": h.get("shop", false)}
	for q in town.get("queues", []):
		_queues[q.id] = {"at": _v(q.at), "along": _v(q.along).normalized(), "gap": float(q.get("gap", 1.0)),
				"serve": q.get("serve", [8, 14]), "who": [], "next": 0.0}
	_walks = float(town.get("walks", INF))
	for a in town.get("away", []):
		_away.append(_v(a))
	for z in town.get("zones", []):
		_zones[z.name] = {"at": _v(z.at), "reach": float(z.reach), "floor": float(z.get("floor", 0.0)), "words": z.get("words", z.name)}
	_days = _d.days.duplicate(true)
	_days.merge(town.get("days", {}), true)
	parts["people"] = self
	for e in scene.get("people", []):
		for i in int(e.get("count", 1)):
			_from_scene(e, i, kept)
	_want = int(town.get("keep", 0))
	for p in all:
		p.fear = maxf(p.fear, float(town.get("tension", 0)))
		p.floor_ = maxf(p.floor_, float(town.get("tension", 0)))
		p.mood = _mood(p)


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])


func _between(a: Array) -> float:
	return _dice.randf_range(a[0], a[1])


func _pick(a: Array):
	return a[_dice.randi() % a.size()]


# --- Making people ---------------------------------------------------------------------------------------------------

func _from_scene(e: Dictionary, i: int, kept: Dictionary) -> void:
	var id: String = e.get("id", "")
	if id != "" and kept.get(id, "") in ["infected", "dead"]:
		return                          # the scene has them as an infected, or not at all
	var at := _v(e.at) if e.has("at") else Vector2.INF
	if int(e.get("count", 1)) > 1:
		id = ""
		if at != Vector2.INF:
			at = _beside(at, 4.0)
	if at == Vector2.INF:
		at = _pick(_spread())
	var p := _new(id, at, e.get("look", {}))
	p.name = e.get("name", "")
	p.keep = e.get("keep", p.name != "")
	p.family = e.get("family", "")
	p.home = e.get("home", "")
	p.car = e.get("car", "")
	p.lines = e.get("lines", [])
	p.fear = float(e.get("fear", 0.0))
	p.nerve = float(e.get("nerve", p.nerve))
	_give_day(p, e.get("day", ""))
	if e.has("step"):
		p.step = int(e.step) - 1
	elif p.day.size() > 1 and not e.has("at"):
		p.step = _dice.randi_range(-1, p.day.size() - 3) if p.day.size() > 2 else -1
	_show(p, float(e.get("facing", _dice.randf_range(-PI, PI))))


## Some way off, but not inside a house or behind a wall.
func _beside(at: Vector2, far: float) -> Vector2:
	for i in 12:
		var to := at + Vector2(_dice.randf_range(-far, far), _dice.randf_range(-far, far))
		if not _body.has_method("is_free") or _body.is_free(to) and _body.sees(at, to):
			return to
	return at


## Places where people may stand when the scene begins.
func _spread() -> Array:
	var out := []
	for n in _places:
		out.append_array(_places[n])
	return out if not out.is_empty() else [Vector2.ZERO]


func _new(id: String, at: Vector2, look := {}) -> Person:
	var p := Person.new()
	if id == "" or by_id.has(id):
		_made += 1
		id = "p_%d" % _made  # never "p1": players are called that
	p.id = id
	p.at = at
	p.last = at
	p.born = time
	p.nerve = _dice.randf_range(0.75, 1.3)
	var m: String = _pick(_d.models.keys())
	p.look = {"model": m, "coat": _pick(_d.models[m].coats), "legs": _pick(_d.models[m].legs), "hat": _pick(_d.models[m].hats)}
	p.look.merge(look, true)
	p.next_say = time + _dice.randf_range(0.0, 8.0)
	all.append(p)
	by_id[p.id] = p
	return p


func _show(p: Person, facing: float) -> void:
	p.state = "up"
	p.act = ""
	p.speed = 0.0
	p.last = p.at
	p.goes = false
	_body.put(p.id, "person", p.at, facing, p.look)


func _give_day(p: Person, day) -> void:
	if day is String:
		var pool := _days.keys().filter(func(k): return not _days[k][0].get("rare", false))
		if day == "":
			day = _pick(pool) if not pool.is_empty() else []
		p.day = _days.get(day, []) if day is String else day
	else:
		p.day = day
	p.step = -1
	p.plan = "day"
	p.until = 0.0


## Somebody who lives there (rules/dwellers.gd). They have known since yesterday what goes about outside.
func settle(id: String, at: Vector2, home: String, day: Array, family := "", look := {}) -> void:
	var was := _dice.state
	_dice.seed = hash(id)                # the same person each time
	var p := _new(id, at, look)
	p.home = home
	p.family = family
	p.knows = true
	p.day = day
	p.step = -1
	_show(p, _dice.randf_range(-PI, PI))
	_dice.state = was


func unsettle(id: String) -> void:
	var p: Person = by_id.get(id)
	if p == null:
		return
	_leave_place(p)
	if p.state != "inside" and p.state != "car":
		_body.take(id)
	by_id.erase(id)
	all.erase(p)


func _dwells(p: Person) -> bool:
	return dwellers != null and dwellers.homes.has(p.home)


## At home and nobody has got in: whoever is so keeps quiet, whatever goes on outside.
func _is_home(p: Person) -> bool:
	if not _dwells(p):
		return false
	var r: Rect2 = dwellers.homes[p.home].house
	return r.has_point(p.at) and not (p.threat != Vector2.INF and time - p.threat_at < 4.0 and r.has_point(p.threat))


## A door that was in the way is open now.
func again(p: Person) -> void:
	p.still = 0.0
	_body.go(p.id, p.goal, _pace(p))


## A person who sits in a car. The car's rules call it.
func in_car(car: String, at: Vector2, id := "") -> String:
	var p := _new(id, at)
	p.state = "car"
	p.target = car
	p.keep = id != ""
	return p.id


func gets_name(id: String, name: String) -> void:
	var p: Person = by_id.get(id)
	if p == null or by_id.has(name) or fates.has(name):
		return
	by_id.erase(id)
	p.id = name
	p.keep = true
	by_id[name] = p
	_parts.traffic.cars[p.target].driver = name


func out_of_car(id: String, at: Vector2, why := "") -> void:
	var p: Person = by_id.get(id)
	if p == null:
		return
	p.at = at
	var from := p.target
	p.target = ""
	_show(p, _dice.randf_range(-PI, PI))
	if why == "parked":
		p.car = from
		_give_day(p, "parked" if _days.has("parked") else "")
	elif why == "off_the_bus":
		_give_day(p, "")
	else:
		_give_day(p, "leave")
		p.fear = maxf(p.fear, 60.0 if p.fear > _d.fear.up[1] else 0.0)
	p.next_plan = 0.0


func left_by_car(id: String) -> void:
	var p: Person = by_id.get(id)
	if p:
		_forget(p, "away")


func _forget(p: Person, fate: String) -> void:
	_leave_place(p)
	if p.keep:
		fates[p.id] = fate
	if count.has(fate):
		count[fate] += 1
	by_id.erase(p.id)
	all.erase(p)


# --- Every tick ------------------------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	time += dt
	_n += 1
	if _n % 4 == 1:
		if _parts.has("infected"):
			_infected = _parts.infected.call()
		if _parts.has("heroes"):
			_heroes = _parts.heroes.call()
	if _n % 20 == 0:
		_town()
	for i in range(all.size() - 1, -1, -1):
		if i >= all.size():
			continue
		var p := all[i]
		var turn := i + _n
		if turn % EVERY == 0:
			if p.state == "up" or p.state == "held":
				p.at = _body.where(p.id)
				var step := p.at - p.last
				p.speed = step.length() / (dt * EVERY)
				if p.speed > 0.2:
					p.way = step.normalized()
				p.last = p.at
			elif p.state == "car":
				var c = _parts.traffic.cars.get(p.target)
				if c:
					p.at = c.at
					p.way = c.nose
			if p.mood == 0 and p.state != "held" and p.plan != "story" and not _heroes.is_empty() and not _heroes_near(p.at, FAR if not _dwells(p) else RESTS_AT_HOME):
				if turn % (EVERY * RESTS) == 0:
					_live(p, dt * EVERY * RESTS, true)
			else:
				_live(p, dt * EVERY, turn % (EVERY * 2 if p.mood >= AFRAID or not _dwells(p) else EVERY * 6) == 0)


func _live(p: Person, dt: float, looks: bool) -> void:
	if p.state == "down":
		if p.rises_at > 0.0 and time >= p.rises_at:
			_rise(p)
		return
	if p.bitten and p.falls_at > 0.0 and time >= p.falls_at:
		_fall(p, true)
		return
	if p.state == "held":
		if time >= p.held_until:
			_fall_or_tear(p)
		return
	if looks and p.state != "inside":
		_look(p)
		p.zone = _zone(p.at)
	var least: float = maxf(p.floor_, _zones[p.zone].floor) if p.zone != "" else p.floor_
	p.fear = maxf(p.fear, least)
	# Fear wears off
	if time - p.threat_at > _d.fear.holds and p.fear > least:
		p.fear = maxf(least, p.fear - _d.fear.wears_off * dt * (0.5 if p.bitten else 1.0))
	var mood := _mood(p)
	if mood != p.mood:
		_changes(p, mood)
	if p.state == "car":
		return
	if p.state == "inside":
		_inside(p)
		return
	if p.fallen > 0.0:
		if time < p.fallen:
			return
		p.fallen = 0.0
		p.goes = false
	_think(p, dt)


## The first zone that holds a place. Smaller ones stand before larger ones in the scene.
func _zone(at: Vector2) -> String:
	for n in _zones:
		if at.distance_squared_to(_zones[n].at) < _zones[n].reach * _zones[n].reach:
			return n
	return ""


## For so long nobody in that zone speaks by themselves. What the scene has them say goes on.
func silence(zone: String, seconds: float) -> void:
	_silent[zone] = time + seconds


## With a step between up and down, so that nobody flickers from one mood to the other.
func _mood(p: Person) -> int:
	var m := p.mood
	while m < 3 and p.fear >= _d.fear.up[m]:
		m += 1
	while m > 0 and p.fear < _d.fear.down[m - 1]:
		m -= 1
	return m


func _changes(p: Person, mood: int) -> void:
	var was := p.mood
	p.mood = mood
	if mood > was:
		p.next_plan = minf(p.next_plan, time + _dice.randf_range(0.0, 0.4))
		if mood >= AFRAID and p.plan != "story":
			_leave_place(p)
			p.plan = ""
			p.goes = false
		if mood == PANIC:
			p.next_scream = time + _dice.randf_range(0.0, 1.5)
		if p.state != "inside":
			says(p.id, ["", "uneasy", "afraid", "panic"][mood], true)
	elif mood <= UNEASY and was >= AFRAID and p.goes and p.plan in ["home", "away"] and not _dwells(p):
		# Nobody stops one step before their own door because they feel better
		if p.plan == "away":
			p.target = ""
		p.plan = "home"
		_go(p, p.goal)
	elif mood <= UNEASY and was >= AFRAID and p.plan != "story":
		p.plan = "day"
		p.goes = false
		p.until = 0.0


# --- What they see and hear ------------------------------------------------------------------------------------------

func _look(p: Person) -> void:
	var f: Dictionary = _d.fear
	var far: float = f.sees_afraid if p.mood >= AFRAID else f.sees
	var here := p.at
	# The nearest of them
	var best := far * far
	var got := ""
	for id in _infected:
		var e: Dictionary = _infected[id]
		var d: float = here.distance_squared_to(e.at)
		if d >= best or not e.get("up", true):
			continue
		if d > 25.0 and p.mood < AFRAID and p.way.dot(e.at - here) < -0.35 * sqrt(d):
			continue                    # behind their back
		best = d
		got = id
	if got != "" and _body.sees(here, _infected[got].at):
		var e: Dictionary = _infected[got]
		var d := sqrt(best)
		var wild: bool = e.get("wild", false)       # holds or hits somebody
		if wild or p.knows:
			p.knows = p.knows or wild and d < 16.0
			_it_is_real = _it_is_real or p.knows
			_frighten(p, lerpf(f.near, f.far, clampf((d - 4.0) / 24.0, 0.0, 1.0)), e.at)
		else:
			# Somebody who stands about strangely. Most look, a few go and ask.
			_frighten(p, f.odd if d > 5.0 else f.odd_near, e.at)
			if p.plan == "day" and d > 3.0 and d < 14.0 and time > p.next_plan and _dice.randf() < f.asks and p.state == "up":
				p.plan = "check"
				p.target = got
				p.until = time + 12.0
				p.goes = false
	# The most frightened face around
	var most := 0.0
	var who: Person = null
	var reach: float = f.faces * f.faces
	for q: Person in (all if not _is_home(p) else dwellers.homes[p.home].who.map(func(id): return by_id.get(id)).filter(func(q): return q != null)):
		if q == p or q.state == "inside" or q.state == "car" and q.mood < PANIC:
			continue
		var w := q.fear
		if q.state == "held":
			w = 130.0
		elif q.state == "down":
			w = 112.0 if time - q.threat_at < 6.0 else 0.0
		if w <= p.fear + 8.0 or w <= most or w < _d.fear.up[0]:
			continue
		if here.distance_squared_to(q.at) < reach:
			most = w
			who = q
	if who and _body.sees(here, who.at):
		if most > 105.0:
			p.knows = true
			_it_is_real = true
			p.floor_ = maxf(p.floor_, f.never_calm)
			_frighten(p, f.sees_bite, who.at)
		else:
			# Second hand it is always less, so that a street further on is only uneasy,
			# and who only sees frightened people doesn't run yet.
			var to := minf(p.fear + (most - p.fear) * f.catches / maxf(p.nerve, 0.5), most - f.second_hand)
			if most < f.up[2]:
				to = minf(to, f.up[1] - 1.0)
			_frighten(p, to, who.threat if who.threat != Vector2.INF else who.at, false)


func _frighten(p: Person, to: float, from: Vector2, own := true) -> void:
	if own:
		to /= p.nerve
	if not p.knows and not _it_is_real:
		to = minf(to, 68.0)                # nobody has seen one yet: afraid at most
	to = minf(to, 100.0)
	if to > _d.fear.up[1] - 1.0 and _is_home(p) and p.at.distance_to(from) > AT_THE_WINDOW and not (dwellers.homes[p.home].house as Rect2).has_point(from):
		to = _d.fear.up[1] - 1.0          # behind their own walls: they look out and keep quiet
	if to > p.fear:
		p.fear = to
	if to > 25.0:
		p.threat_at = time
		if own or p.threat == Vector2.INF:
			p.threat = from


## A noise of the core, whoever made it. `loud` is how far it carries, in metres.
func heard(kind: String, at: Vector2, loud: float, by := "") -> void:
	var much: Array = _d.fear.noises.get(kind, [])
	if much.is_empty() or loud <= 0.0:
		return
	for p in all:
		if p.id == by or p.state == "down" or p.state == "held":
			continue
		var d := p.at.distance_to(at)
		var carries := loud * (0.6 if p.state == "inside" or _is_home(p) else 1.0)
		if d > carries:
			continue
		if kind == "shot":
			_it_is_real = true
		var to := lerpf(much[0], much[1], d / carries)
		if much.size() > 2 and p.fear < much[2]:
			to = minf(to, 40.0)            # a scream or a shot alone doesn't yet make a calm person run
		_frighten(p, to, at)


## Something bad happened there: whoever sees the place is at least so frightened.
func witness(at: Vector2, much: float, far: float) -> void:
	for p in all:
		if p.state == "up" and p.fear < much and p.at.distance_squared_to(at) < far * far and _body.sees(p.at, at):
			_frighten(p, much, at)


## Adds to somebody's fear. `who`: an id, or "all".
func fright(who: String, much: float, from := Vector2.INF) -> void:
	for p in (all if who == "all" else [by_id.get(who)]):
		if p:
			p.fear = clampf(p.fear + much, 0.0, 100.0)
			p.threat_at = time
			if from != Vector2.INF:
				p.threat = from


# --- What they do about it -------------------------------------------------------------------------------------------

func _think(p: Person, dt: float) -> void:
	if p.mood == PANIC:
		_scream(p)
	# On the way
	if p.goes:
		if p.pause > 0.0:
			if time < p.pause and _parts.traffic.comes(p.at, p.way):
				return
			p.pause = 0.0
			p.waited = time + 2.0
			_body.go(p.id, p.goal, _pace(p))
			_do(p, _gait(p))
		elif p.mood < PANIC and time > p.waited and p.speed > 0.3 and _parts.has("traffic") and not _parts.traffic.is_road(p.at) and _parts.traffic.comes(p.at, p.way):
			# Waits at the kerb. Who is on the road already goes on.
			p.pause = time + _dice.randf_range(4.0, 7.0)
			_body.stop(p.id)
			_do(p, "stand")
			return
		if p.mood == PANIC and p.speed > 3.0 and _dice.randf() < _d.panic.falls * dt:
			count.falls += 1
			p.fallen = time + _between(_d.panic.falls_for)
			_body.stop(p.id)
			_do(p, "fall", p.fallen - time)
			return
		if p.speed < 0.15 and p.pause == 0.0:
			p.still += dt
			if not _body.is_going(p.id):
				p.goes = false
				p.there = p.at.distance_to(p.goal) < 1.8
				p.still = 0.0
			elif p.still > 2.5 or p.still > 0.4 and p.at.distance_to(p.goal) < 0.7:
				# Somebody stands where they want to be: near enough
				p.goes = false
				p.there = p.at.distance_to(p.goal) < 1.8
				_body.stop(p.id)
				p.still = 0.0
		else:
			p.still = maxf(0.0, p.still - dt)
			if p.speed > 0.3:
				_loud(p, 14.0 if p.mood == PANIC else 4.0, 0.4)
			if not _body.is_going(p.id):
				p.goes = false
				p.there = p.at.distance_to(p.goal) < 1.8
	if p.plan == "story":
		return
	match p.mood:
		PANIC, AFRAID:
			_get_away(p)
		_:
			if p.plan == "check":
				_check(p)
			elif p.plan == "gather" or p.plan == "home":
				_unsettled(p)
			else:
				if p.mood == UNEASY:
					_grow_uneasy(p, dt)
				if p.plan == "day" or p.plan == "":
					_day(p)


func _go(p: Person, to: Vector2) -> void:
	p.goal = to
	p.goes = true
	p.there = false
	p.still = 0.0
	p.pause = 0.0
	_body.go(p.id, to, _pace(p))
	_do(p, _gait(p))


func _pace(p: Person) -> float:
	var v: float = _d.speeds[p.mood] * lerpf(0.9, 1.12, fposmod(p.nerve * 7.3, 1.0))
	return minf(v, 1.7) if p.bitten and p.falls_at - time < 15.0 else v


func _gait(p: Person) -> String:
	if p.bitten and p.mood < PANIC:
		return "limp"
	if p.day.size() > 0 and p.look.get("carries", false) and p.mood < AFRAID:
		return "carry"
	return ["walk", "walk", "hurry", "run"][p.mood]


func _do(p: Person, act: String, seconds := 0.0) -> void:
	if p.act != act or seconds > 0.0:
		p.act = act
		_body.act(p.id, act, seconds)


func _face(p: Person, at: Vector2) -> void:
	if at.distance_squared_to(p.at) > 0.01:
		p.way = (at - p.at).normalized()
		_body.turn(p.id, p.way.angle(), 4.0)


func _loud(p: Person, metres: float, seconds: float) -> void:
	if metres >= p.loud or time > p.loud_until:
		p.loud = metres
		p.loud_until = time + seconds


func _scream(p: Person) -> void:
	if _is_home(p):
		return
	if time < p.next_scream or time < _next_scream or p.fallen > 0.0:
		return
	p.next_scream = time + _between(_d.panic.screams_again)
	_next_scream = time + 0.5
	count.screams += 1
	_loud(p, _d.loud.scream, 2.0)
	_noise("scream", p.at, _d.loud.scream, p.id)
	says(p.id, "panic")


func _noise(kind: String, at: Vector2, loud: float, by: String) -> void:
	if _parts.has("noise"):
		_parts.noise.call(kind, at, loud, by)


# Calm: the day ---------------------------------------------------------------

func _day(p: Person) -> void:
	if time < p.rest and not p.goes:
		return
	if p.day.is_empty():
		if not p.goes:
			_do(p, "stand")
			_chat(p)
		return
	if p.step < 0 or time >= p.until and not p.goes and p.until > 0.0:
		_next_step(p)
		return
	if p.goes:
		return
	var s: Dictionary = p.day[p.step % p.day.size()]
	if not p.there and p.goal != Vector2.INF and not p.look.get("sits", false):
		# Didn't get there. Once more, then something else.
		p.steps_n += 1
		if p.steps_n > 3:
			_next_step(p)
			p.rest = time + 8.0             # looking for a way that isn't there costs much
		else:
			_go(p, p.goal)
		return
	if p.until <= 0.0:
		_begin_step(p, s)
	match s.do:
		"queue" when _queues.has(s.at):
			_stand_in_queue(p, s)
		"bus":
			_wait_for_bus(p, s)
		"talk":
			_chat(p, s.get("where", ""))
		"sit":
			_chat(p, "bench")
		"stand", "wait":
			_chat(p, s.get("where", ""))
			if p.mood == UNEASY and _dice.randf() < 0.1:
				_look_round(p)


func _next_step(p: Person) -> void:
	_leave_place(p)
	p.look.erase("carries")
	p.step = (p.step + 1) % p.day.size()
	p.until = 0.0
	p.steps_n = 0
	p.goal = Vector2.INF
	var s: Dictionary = p.day[p.step]
	match s.do:
		"queue":
			if not _queues.has(s.at):
				p.until = time + 0.1
				return
			var q: Dictionary = _queues[s.at]
			if q.who.size() >= 9:
				p.until = time + 0.1
				return
			q.who.append(p.id)
			p.place = s.at
			_go(p, q.at + q.along * q.gap * (q.who.size() - 1))
		"shop", "in":
			var h := _some_home(p, s.get("at", ""), s.do == "shop")
			if h == "":
				p.until = time + 0.1
				return
			p.target = h
			_go(p, _homes[h].at)
		"car":
			var c: String = _parts.traffic.car_of(p.id) if _parts.has("traffic") else ""
			if c == "":
				p.until = time + 0.1
				return
			p.target = c
			_go(p, _parts.traffic.door(c))
		"leave":
			_go(p, _far_away(p))
		"bus":
			_go(p, _spot(p, s.at) + Vector2(_dice.randf_range(-1.8, 1.8), _dice.randf_range(-0.7, 0.7)))
		_:
			if s.get("carry", false):
				p.look["carries"] = true
			_go(p, _spot(p, s.get("at", "")))


## A place by name. Of several the first that nobody has, so that no two sit on one spot.
func _spot(p: Person, n) -> Vector2:
	if n is Array:
		return _v(n)
	if not _places.has(n):
		return p.at
	var from: Array = _places[n] if _walks == INF else _places[n].filter(func(a): return a.distance_to(p.at) <= _walks)
	if from.is_empty():
		return p.at
	if from.size() == 1:
		return from[0] + Vector2(_dice.randf_range(-1, 1), _dice.randf_range(-1, 1)) * (0.0 if n == "" else 0.8)
	var start := _dice.randi() % from.size()
	for i in from.size():
		var k := "%s/%d" % [n, _places[n].find(from[(start + i) % from.size()])]
		if not _taken.has(k):
			_taken[k] = p.id
			p.place = k
			return from[(start + i) % from.size()]
	return from[start] + Vector2(_dice.randf_range(-1.2, 1.2), _dice.randf_range(-1.2, 1.2))


func _leave_place(p: Person) -> void:
	if p.place == "":
		return
	if _queues.has(p.place):
		_queues[p.place].who.erase(p.id)
	elif _taken.get(p.place, "") == p.id:
		_taken.erase(p.place)
	p.place = ""


func _begin_step(p: Person, s: Dictionary) -> void:
	p.until = time + _between(s.get("seconds", [6, 16]))
	match s.do:
		"walk":
			p.until = time + 0.05
		"talk":
			_do(p, "talk")
			_face(p, _nearest_person(p, 4.0))
		"sit":
			_do(p, "sit")
			if s.has("facing"):
				_body.turn(p.id, float(s.facing), 4.0)
		"look":
			_do(p, "look")
		"load":
			_do(p, "search")
		"shop", "in":
			_enter(p, p.target)
		"leave":
			_vanish(p)
		"car":
			var c = _parts.traffic.cars.get(p.target)
			if c and c.at.distance_to(p.at) < c.half + 2.5:
				_get_in(p, p.target)
		"queue", "bus":
			p.until = time + 90.0
			_do(p, "stand")
		_:
			_do(p, "stand")


func _nearest_person(p: Person, far: float) -> Vector2:
	var best := far * far
	var at := p.at + p.way
	for q in all:
		if q != p and q.state == "up":
			var d := q.at.distance_squared_to(p.at)
			if d < best and d > 0.01:
				best = d
				at = q.at
	return at


func _stand_in_queue(p: Person, s: Dictionary) -> void:
	var q: Dictionary = _queues[s.at]
	var n: int = q.who.find(p.id)
	if n < 0:
		p.until = time
		return
	var mine: Vector2 = q.at + q.along * q.gap * n
	if mine.distance_to(p.at) > 0.75:
		var was := p.until
		_go(p, mine)
		p.until = was
		return
	_do(p, "stand")
	_face(p, p.at - q.along)
	if n == 0:
		if q.next == 0.0:
			q.next = time + _between(q.serve)
		elif time >= q.next:
			q.next = 0.0
			p.until = time
			_next_step(p)
			p.look["carries"] = true
			return
	_chat(p, "queue")


func _wait_for_bus(p: Person, s: Dictionary) -> void:
	_chat(p, "stop")
	_do(p, "stand")
	var bus: String = _parts.traffic.bus_at(s.at) if _parts.has("traffic") else ""
	if bus == "":
		return
	var door: Vector2 = _parts.traffic.door(bus)
	if door.distance_to(p.at) < 1.6:
		if _parts.traffic.board(p.id, bus, "in", false) == "":
			_sit_down(p, bus)
		return
	var was := p.until
	_go(p, door)
	p.until = was


## Whether anybody still wants to get on.
func is_boarding(stop: String) -> bool:
	for p in all:
		if p.state == "up" and p.mood < AFRAID and p.plan == "day" and p.step >= 0 and p.step < p.day.size():
			var s: Dictionary = p.day[p.step]
			if s.do == "bus" and s.at == stop and p.goal != Vector2.INF and p.at.distance_to(p.goal) < 9.0:
				return true
	return false


func _sit_down(p: Person, car: String) -> void:
	_leave_place(p)
	p.state = "car"
	p.target = car
	p.goes = false
	_body.take(p.id)


func _get_in(p: Person, car: String) -> bool:
	if _parts.traffic.board(p.id, car, "drive", false) != "":
		return false
	_sit_down(p, car)
	return true


func _vanish(p: Person) -> void:
	_body.take(p.id)
	_forget(p, "away")


func _far_away(p: Person) -> Vector2:
	if _away.is_empty():
		return p.at
	var near := _away.filter(func(a): return a.distance_to(p.at) <= _walks)
	if near.is_empty():
		near = _away.duplicate()
		near.sort_custom(func(a, b): return a.distance_squared_to(p.at) < b.distance_squared_to(p.at))
		return near[0]
	return _pick(near)


func _some_home(p: Person, n: String, shop: bool) -> String:
	if _homes.has(n):
		return n
	if p.home != "" and _homes.has(p.home) and not shop:
		return p.home
	var good := []
	for id in _homes:
		if _homes[id].shop == shop and _homes[id].in.size() < _homes[id].room and not _homes[id].barred and _homes[id].at.distance_to(p.at) <= _walks:
			good.append(id)
	return _pick(good) if not good.is_empty() else ""


# Uneasy ----------------------------------------------------------------------

func _grow_uneasy(p: Person, dt: float) -> void:
	if time < p.next_plan:
		return
	p.next_plan = time + _dice.randf_range(3.0, 8.0)
	if _dwells(p):
		if not p.goes:
			_look_round(p)
		return
	var roll := _dice.randf()
	if roll < 0.35:
		if not p.goes:
			_look_round(p)
	elif roll < 0.6:
		var near := _nearest_person(p, 16.0)
		if near.distance_to(p.at) > 2.0:
			_leave_place(p)
			p.plan = "gather"
			_go(p, near + (p.at - near).normalized() * 1.2)
			p.until = time + _dice.randf_range(8.0, 16.0)
	elif roll < 0.6 + _d.uneasy_goes_home:
		_leave_place(p)
		p.plan = "home"
		p.target = _some_home(p, "", false)
		_go(p, _homes[p.target].at if p.target != "" else _far_away(p))


func _look_round(p: Person) -> void:
	_do(p, "look", 2.0)
	_body.turn(p.id, _dice.randf_range(-PI, PI) if p.threat == Vector2.INF or _dice.randf() < 0.4 else (p.threat - p.at).angle(), 3.5)


func _unsettled(p: Person) -> void:
	if p.goes:
		return
	if _dwells(p):
		p.plan = "day"
		p.until = 0.0
		return
	if p.plan == "gather":
		if time >= p.until:
			p.plan = "day"
			p.until = 0.0
			p.step = maxi(-1, p.step - 1)
			return
		_do(p, "talk")
		_face(p, _nearest_person(p, 4.0))
		_chat(p, "any")
	elif p.there and p.target != "":
		if not _enter(p, p.target):
			p.plan = "day"
	elif p.there:
		_vanish(p)
	else:
		p.plan = "day"


## Walks up to somebody who behaves strangely. That is how it begins.
func _check(p: Person) -> void:
	var e = _infected.get(p.target)
	if e == null or time > p.until:
		p.plan = "day"
		p.until = 0.0
		p.goes = false
		p.step = maxi(-1, p.step - 1)
		p.next_plan = time + 20.0
		return
	if p.at.distance_to(e.at) > 1.8:
		if not p.goes or p.goal.distance_to(e.at) > 2.0:
			_go(p, e.at + (p.at - e.at).normalized() * 1.4)
	else:
		_body.stop(p.id)
		p.goes = false
		_do(p, "talk")
		_face(p, e.at)
		says(p.id, "check")


# Afraid and in panic ---------------------------------------------------------

## Whoever lives here goes into the farthest corner and keeps still. Only if one of them is in the same house do they run, to the
## neighbours if they can, and stay with them. False if they have nowhere to go.
func _hides_at_home(p: Person) -> bool:
	var h: Dictionary = dwellers.homes[p.home]
	var hunted: bool = p.threat != Vector2.INF and time - p.threat_at < 4.0 and p.at.distance_to(p.threat) < 14.0
	if hunted and h.house.grow(0.3).has_point(p.threat) or hunted and not h.house.has_point(p.at) and _toward(p, h.hide) > 0.6:
		if p.goes and time < p.next_plan:
			return true
		var best := 90.0
		var to := ""
		for id in dwellers.homes:
			var o: Dictionary = dwellers.homes[id]
			if id == p.home or o.house == h.house:
				continue
			var cost: float = p.at.distance_to(o.hide) + 45.0 * _toward(p, o.hide)
			if cost < best:
				best = cost
				to = id
		if to == "":
			return false
		dwellers.moved(p.id, to)
		p.home = to
		h = dwellers.homes[to]
		p.day = dwellers.day(h)
		p.step = -1
		p.goes = false
	p.next_plan = time + _dice.randf_range(3.0, 6.0)
	if p.at.distance_to(h.hide) > 1.6 and not (p.plan == "home" and p.there and p.goal == h.hide):
		if not p.goes:
			p.steps_n += 1
			if p.steps_n > 14:                 # no way there
				p.steps_n = 0
				return false
			p.plan = "home"
			p.target = ""
			_go(p, dwellers.on_the_way(p, h))
		return true
	p.steps_n = 0
	if p.plan != "cower":
		p.plan = "cower"
		p.goes = false
		p.until = time + _dice.randf_range(8.0, 16.0)
		_body.stop(p.id)
		_do(p, "cower")
	return true


func _get_away(p: Person) -> void:
	if _dwells(p) and _hides_at_home(p):
		return
	var near := p.threat != Vector2.INF and time - p.threat_at < 4.0
	if p.goes and time < p.next_plan:
		if p.plan == "family":
			var q: Person = by_id.get(p.family)
			if q and q.state == "up" and q.at.distance_to(p.at) < 2.5:
				p.goes = false
				p.there = true
				says(p.id, "together", true)
			elif q == null:
				p.next_plan = 0.0
		return
	if p.plan == "kneel":
		if time < p.until and p.fear < 99.0:
			_do(p, "kneel")
			return
		p.family = ""
	if p.plan == "cower" and time < p.until:
		return
	if p.there and not p.goes:
		match p.plan:
			"home":
				if _enter(p, p.target):
					return
				# Barred from inside
				if _knock(p):
					return
			"away":
				_vanish(p)
				return
			"soldiers":
				p.plan = "cower"
				p.until = time + _dice.randf_range(5.0, 10.0)
				_body.stop(p.id)
				_do(p, "cower")
				return
			"car":
				if _get_in(p, p.target):
					return
			"family":
				var q: Person = by_id.get(p.family)
				if q and q.state == "down":
					p.plan = "kneel"
					p.until = time + _dice.randf_range(3.0, 7.0)
					says(p.id, "over_the_fallen", true)
					_do(p, "kneel")
					return
				if q and q.home == "" and p.home != "":
					q.home = p.home
				p.family = ""
				if q and q.family == p.id:
					q.family = ""
	_choose_refuge(p, near)


func _choose_refuge(p: Person, near: bool) -> void:
	p.next_plan = time + _dice.randf_range(3.0, 6.0) if p.mood == PANIC else time + _dice.randf_range(5.0, 9.0)
	p.there = false
	# First whoever they belong to
	if p.family != "":
		var q: Person = by_id.get(p.family)
		if q == null or q.state in ["car", "inside"]:
			p.family = ""
		elif q.at.distance_to(p.at) < (_d.panic.family_far if p.mood == PANIC else 60.0) and not (near and _toward(p, q.at) > 0.75):
			if p.plan != "family":
				says(p.id, "family", true)
			p.plan = "family"
			p.next_plan = time + 1.5
			_go(p, q.at)
			return
	if near and p.mood == PANIC and p.plan == "" and _dice.randf() < _d.panic.freezes:
		p.plan = "cower"
		p.goes = false
		p.until = time + _dice.randf_range(1.5, 3.5)
		p.next_plan = p.until
		_body.stop(p.id)
		_do(p, "cower")
		return
	# With one right behind them only away from it
	if near and p.at.distance_to(p.threat) < _d.panic.too_near:
		var out := (p.at - p.threat).normalized()
		for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
			var to := p.at + out.rotated(turn) * 9.0
			if _body.has_method("is_free") and not (_body.is_free(to) and _body.sees(p.at, to)):
				continue
			p.plan = "flee"
			p.next_plan = time + _dice.randf_range(1.0, 1.8)
			_go(p, to)
			return
	var best := INF
	var plan := ""
	var to := Vector2.INF
	var target := ""
	for id in _homes:
		var h: Dictionary = _homes[id]
		if h.in.size() >= h.room or h.barred and p.target == id:
			continue
		var c := p.at.distance_to(h.at) + 45.0 * _toward(p, h.at) + _dice.randf_range(0.0, 34.0) - (30.0 if id == p.home else 0.0)
		if c < best:
			best = c
			plan = "home"
			to = h.at
			target = id
	if _parts.has("traffic"):
		var c: String = _parts.traffic.car_of(p.id)
		if c != "":
			var at: Vector2 = _parts.traffic.door(c)
			var cost := p.at.distance_to(at) + 45.0 * _toward(p, at) - 30.0
			if cost < best:
				best = cost
				plan = "car"
				to = at
				target = c
	for a: Vector2 in _away:
		var cost := p.at.distance_to(a) * 0.55 + 45.0 * _toward(p, a) + _dice.randf_range(0.0, 14.0)
		if cost < best:
			best = cost
			plan = "away"
			to = a
			target = ""
	for a: Vector2 in (_parts.havens.call() if _parts.has("havens") else []):
		# with soldiers it is safe, but not right before their guns
		var cost := p.at.distance_to(a) * 0.8 + 45.0 * _toward(p, a) + _dice.randf_range(0.0, 14.0)
		if cost < best and p.at.distance_to(a) < 60.0:
			best = cost
			plan = "soldiers"
			to = a + ((a - p.threat).normalized() if p.threat != Vector2.INF else Vector2.from_angle(_dice.randf() * TAU)).rotated(_dice.randf_range(-0.6, 0.6)) * _dice.randf_range(2.0, 4.0)
			target = ""
	p.steps_n += 1
	if plan == "" or p.steps_n > 12:
		p.steps_n = 0
		p.plan = "cower"
		p.goes = false
		p.until = time + _dice.randf_range(4.0, 9.0)
		_body.stop(p.id)
		_do(p, "cower")
		says(p.id, "cower")
		return
	p.plan = plan
	p.target = target
	if not p.goes or p.goal.distance_to(to) > 0.5:
		_go(p, to)
	else:
		_body.go(p.id, to, _pace(p))
		_do(p, _gait(p))


## 1 if the way there leads right to what they fear, 0 if it leads away.
func _toward(p: Person, to: Vector2) -> float:
	if p.threat == Vector2.INF or time - p.threat_at > 15.0:
		return 0.0
	var d := p.threat - p.at
	var far := d.length()
	if far < 0.1 or far > p.at.distance_to(to) + 8.0:
		return 0.0
	return clampf(d.dot((to - p.at).normalized()) / far * 1.3, 0.0, 1.0) * clampf(30.0 / far, 0.3, 1.0)


# --- Doors -----------------------------------------------------------------------------------------------------------

## False if somebody has barred it.
func _enter(p: Person, home: String) -> bool:
	var h = _homes.get(home)
	if h == null or h.barred or h.in.size() >= h.room:
		return false
	_leave_place(p)
	h.in.append(p.id)
	p.state = "inside"
	p.goes = false
	p.target = home
	p.look.erase("carries")
	p.plan = "in"
	p.until = time + (_between(_d.inside_for) if p.mood < AFRAID else _between(_d.hides_for))
	_body.take(p.id)
	if p.mood >= AFRAID:
		_noise("door", h.at, _d.loud.door, p.id)
		if (p.mood == PANIC or _dice.randf() < 0.5) and not _more_come(home, h.at):
			_bar(h, true, p.id)
	return true


## Whether somebody else runs for the same door and is nearly there: then it stays open for them.
func _more_come(home: String, at: Vector2) -> bool:
	return all.any(func(q: Person) -> bool: return q.state == "up" and q.goes and q.plan == "home" and q.target == home and q.at.distance_to(at) < _d.waits_for)


func _bar(h: Dictionary, on: bool, by: String) -> void:
	if h.barred == on:
		return
	h.barred = on
	if h.door != "" and _parts.has("bar"):
		_parts.bar.call(h.door, on, by)


## At a barred door. True as long as they stay there.
func _knock(p: Person) -> bool:
	var h = _homes.get(p.target)
	if h == null or not h.barred:
		return false
	if p.act != "knock":
		_do(p, "knock")
		p.until = time + _dice.randf_range(2.0, 3.5)
		_face(p, h.at + Vector2.from_angle(h.facing + PI) * 2.0)
		_noise("knock", p.at, _d.loud.knock, p.id)
		_loud(p, _d.loud.knock, 2.0)
		says(p.id, "knock", true)
		return true
	if time < p.until and not (p.threat != Vector2.INF and time - p.threat_at < 1.0 and p.threat.distance_to(p.at) < 4.0):
		return true
	_do(p, "stand")
	# Somebody inside may take heart
	if (p.threat == Vector2.INF or p.threat.distance_to(p.at) > 10.0) and _dice.randf() < _d.lets_in:
		_bar(h, false, p.id)
		return _enter(p, p.target)
	if not h.in.is_empty() and _heroes_near(h.at, 18.0):
		says(h.in[0], "shut", true, h.at)
	return false


func _inside(p: Person) -> void:
	if time < p.until:
		return
	var h = _homes.get(p.target)
	if h == null:
		p.until = time + 10.0
		return
	# Once it is real they only come out after a long while
	if _it_is_real and time < _alarmed + _d.stays_in_after:
		p.until = time + 12.0
		return
	if p.mood >= UNEASY and (p.mood >= AFRAID or p.knows or _dice.randf() < 0.7) or _alarmed > time or h.shop and p.mood >= UNEASY:
		p.until = time + 8.0
		return
	_come_out(p, h)


func _come_out(p: Person, h: Dictionary) -> void:
	h.in.erase(p.id)
	if h.in.is_empty() or h.barred and p.mood < AFRAID:
		_bar(h, false, p.id)
	p.at = h.at
	_show(p, h.facing)
	p.plan = "day"
	if _parts.has("traffic") and _parts.traffic.broken:
		_give_day(p, "leave")            # nobody goes on as before
		p.floor_ = maxf(p.floor_, _d.fear.never_calm)
	else:
		p.until = 0.01                  # on with the next thing
	p.goal = Vector2.INF


# --- Bitten ----------------------------------------------------------------------------------------------------------

## An infected has got hold of somebody. False if there is nobody to hold.
func grab(id: String, by: String) -> bool:
	var p: Person = by_id.get(id)
	if p == null or p.state != "up":
		return p != null and p.state == "held"
	_leave_place(p)
	p.state = "held"
	p.holder = by
	p.goes = false
	p.held_until = time + _between(_d.bitten.held)
	p.fear = 100.0
	p.mood = PANIC
	p.knows = true
	_it_is_real = true
	p.threat = p.at
	p.threat_at = time
	p.speed = 0.0
	_body.stop(id)
	_do(p, "struggle")
	_loud(p, _d.loud.scream, 3.0)
	_noise("scream", p.at, _d.loud.scream, id)
	count.screams += 1
	says(id, "bitten", true)
	return true


## Whoever held them was shot, thrown or called away.
func let_go(id: String) -> void:
	var p: Person = by_id.get(id)
	if p and p.state == "held":
		p.state = "up"
		p.bitten = p.bitten or _dice.randf() < 0.5
		if p.bitten:
			p.falls_at = time + _between(_d.bitten.torn_falls)
		p.plan = ""
		p.next_plan = 0.0


func _fall_or_tear(p: Person) -> void:
	count.bitten += 1
	p.bitten = true
	if _dice.randf() < _d.bitten.tears_free:
		p.state = "up"
		p.falls_at = time + _between(_d.bitten.torn_falls)
		p.plan = ""
		p.next_plan = 0.0
		p.holder = ""
	else:
		_fall(p, true)


func _fall(p: Person, rises: bool) -> void:
	if p.state == "inside":
		# He falls among those who hid with him. The door doesn't stay shut.
		var h: Dictionary = _homes[p.target]
		for id in h.in.duplicate():
			var q: Person = by_id.get(id)
			if q and q != p:
				q.fear = 100.0
				q.mood = PANIC
				q.knows = true
				q.threat = h.at
				q.threat_at = time
				_come_out(q, h)
				q.plan = ""
		_come_out(p, h)
	if p.state == "car":
		p.falls_at = time + 5.0
		return
	p.state = "down"
	p.threat_at = time
	p.goes = false
	p.speed = 0.0
	p.holder = ""
	p.rises_at = time + _between(_d.bitten.rises) if rises else -1.0
	_leave_place(p)
	_body.stop(p.id)
	_do(p, "fall", 0.8)
	p.act = "lie"
	_body.act(p.id, "lie", 0.0)
	if not rises:
		count.dead += 1
		if p.keep:
			fates[p.id] = "dead"


func _rise(p: Person) -> void:
	count.risen += 1
	_body.take(p.id)
	var limps: bool = _dice.randf() < _d.bitten.limps
	if p.keep:
		fates[p.id] = "infected"
	by_id.erase(p.id)
	all.erase(p)
	if _parts.has("rise"):
		_parts.rise.call({"id": p.id, "at": p.at, "facing": p.way.angle(), "look": p.look, "limps": limps, "name": p.name})


## Hurt by a round, a blow or an infected (`rises`).
func hurt(id: String, much: float, rises := false) -> void:
	var p: Person = by_id.get(id)
	if p == null or p.state == "down":
		return
	p.health -= much
	p.bitten = p.bitten or rises
	fright(id, 60.0)
	if p.health <= 0.0:
		_fall(p, p.bitten)


## Hit by a car.
func struck(id: String, speed: float, way: Vector2) -> void:
	var p: Person = by_id.get(id)
	if p == null or p.state == "down":
		return
	if _body.has_method("shove"):
		_body.shove(id, way * speed * 0.18)
	p.at = _body.where(id)
	p.fear = 100.0
	p.health -= speed * _d.car_hurts
	if p.health <= 0.0:
		_fall(p, p.bitten)
	else:
		p.fallen = time + 3.0
		p.goes = false
		p.plan = ""
		_body.stop(id)
		_do(p, "fall", 3.0)


# --- For the infected ------------------------------------------------------------------------------------------------

## Whom they can go for: id -> {"at", "loud": how far this one is heard right now, "kind"}
func prey() -> Dictionary:
	var out := {}
	for p in all:
		if p.state == "up":
			out[p.id] = {"at": p.at, "loud": p.loud if time < p.loud_until else 2.0, "kind": "person"}
	return out


## Whom one of them goes for: the nearest, and what is loud counts as nearer. `from` keeps to `now` unless somebody
## is clearly better, `prey` may hold everybody: townspeople, players, cars. "" if nobody can be seen or heard.
func choose(from: Vector2, prey_: Dictionary, now := "", far := 28.0) -> String:
	var ids := []
	for id in prey_:
		var e: Dictionary = prey_[id]
		var d: float = from.distance_to(e.at)
		if d < far or d < e.loud:
			var cost: float = d / (1.0 + e.loud / _d.loud.draws)
			ids.append([cost * (0.6 if id == now else 1.0), id, d])
	ids.sort_custom(func(a, b): return a[0] < b[0] or a[0] == b[0] and a[1] < b[1])
	for i in mini(ids.size(), 4):
		var e: Dictionary = prey_[ids[i][1]]
		if ids[i][2] < e.loud or _body.sees(from, e.at):
			return ids[i][1]
	return ""


# --- The town as a whole ---------------------------------------------------------------------------------------------

func _town() -> void:
	_mood_n = [0, 0, 0, 0]
	for p in all:
		if p.state != "down":
			_mood_n[p.mood] += 1
	if _mood_n[PANIC] > 0:
		_alarmed = time + _d.stays_in
	if all.size() < _want and time >= _next_come and _mood_n[AFRAID] + _mood_n[PANIC] == 0 and not _away.is_empty():
		var out := 0
		for p in all:
			if p.state != "car":
				out += 1
		if out < _want:
			_next_come = time + _dice.randf_range(2.0, 6.0)
			var p := _new("", _pick(_away))
			_give_day(p, "")
			_show(p, 0.0)


## How much of the town is afraid. Nobody leaves for good over a rumour, so 0 as long as nobody has seen one of them.
func share_afraid() -> float:
	if not _it_is_real:
		return 0.0
	var n: int = _mood_n[0] + _mood_n[1] + _mood_n[2] + _mood_n[3]
	return float(_mood_n[AFRAID] + _mood_n[PANIC]) / n if n >= 5 else 0.0


func mood_of(id: String) -> int:
	var p: Person = by_id.get(id)
	return p.mood if p else 0


## For the view: what somebody sees who looks at this person.
func seen(id: String) -> Dictionary:
	var p: Person = by_id.get(id)
	if p == null or p.state in ["car", "inside"]:
		return {}
	return {"kind": "person", "look": p.look, "at": p.at, "act": p.act, "state": p.state, "mood": p.mood, "name": p.name, "carries": p.look.get("carries", false)}


## How the named ones came through, for the next scene.
func keep() -> Dictionary:
	var out := fates.duplicate()
	for p in all:
		if p.keep and not out.has(p.id):
			out[p.id] = "infected" if p.bitten else "well"
	return out


## A horn: whoever stands in the road goes aside.
func make_way(at: Vector2, nose: Vector2) -> void:
	for p in all:
		if p.state == "up" and p.speed < 0.5 and p.fallen == 0.0 and p.at.distance_squared_to(at) < 25.0 and absf(nose.cross(p.at - at)) < 2.2:
			var side := signf(nose.cross(p.at - at))
			var right := Vector2(-nose.y, nose.x) * (side if side != 0.0 else 1.0)
			_go(p, p.at + right * 3.0)


# --- A copy, for when a stretch begins again -------------------------------------------------------------------------

const KEPT := ["time", "fates", "count", "_n", "_made", "_homes", "_queues", "_next_come", "_said", "_shown", "_next_scream", "_mood_n", "_alarmed", "_it_is_real", "_taken", "_silent"]


static var _fields := {}               # script -> the names of its fields: asking takes longer than copying


## The fields of a person or a car as plain values.
static func copy_of(o: Object) -> Dictionary:
	var script: int = o.get_script().get_instance_id()
	if not _fields.has(script):
		var all_ := o.get_property_list().filter(func(v): return v.usage & PROPERTY_USAGE_SCRIPT_VARIABLE)
		_fields[script] = all_.map(func(v): return v.name)
	var out := {}
	for k in _fields[script]:
		var x = o.get(k)
		out[k] = x.duplicate(true) if x is Dictionary or x is Array else x
	return out


static func fill(o: Object, from: Dictionary) -> void:
	for k in from:
		var x = from[k]
		o.set(k, x.duplicate(true) if x is Dictionary or x is Array else x)


## What is wrong with a save, "" for nothing.
func unfit(from: Dictionary, exact: bool) -> String:
	return _unfit(self, from, "people", Person.new(), exact)


static var library                # lib.gd, which puts itself here


static func _unfit(rule, from: Dictionary, list: String, model: Object, exact: bool) -> String:
	var shape = library.of("rules/shape")
	var no: String = shape.wrong(from, rule.save(exact), [list])
	if no != "":
		return no
	if from[list].size() > 500:
		return "too many"
	var like := copy_of(model)
	var known := {}
	for e in from[list]:
		no = shape.wrong(e, like)
		if no == "" and (known.has(e.id) or e.size() != like.size()):
			no = "twice, or with other fields"
		if no != "":
			return no
		known[e.id] = true
	return ""


func save(exact := false) -> Dictionary:
	var out := {"dice": _dice.state, "people": all.map(func(p): return copy_of(p))}
	for k in KEPT:
		var v = get(k)
		out[k] = v.duplicate(true) if v is Dictionary or v is Array else v
	if exact:
		out.infected = _infected.duplicate(true)
		out.heroes = _heroes.duplicate(true)
	return out


## `exact`: for a match that was saved in the middle. Everything goes on in the middle of a step, and the body puts itself back.
func put_back(from: Dictionary, exact := false) -> void:
	for p in all:
		if not exact and p.state != "car" and p.state != "inside":
			_body.take(p.id)
	all = []
	by_id = {}
	_dice.state = from.dice
	for k in KEPT:
		var v = from[k]
		set(k, v.duplicate(true) if v is Dictionary or v is Array else v)
	if exact:
		_infected = from.infected.duplicate(true)
		_heroes = from.heroes.duplicate(true)
	for e in from.people:
		var p := Person.new()
		fill(p, e)
		all.append(p)
		by_id[p.id] = p
		if exact:
			continue
		if p.state == "held":
			p.state = "up"
		if p.state in ["up", "down"]:
			_body.put(p.id, "person", p.at, p.way.angle(), p.look)
			_body.act(p.id, p.act, 0.0)
			if p.goes:
				_body.go(p.id, p.goal, _pace(p))


# --- For the scene's course ------------------------------------------------------------------------------------------

## `near`: [x, z, metres], only those there. {"walk": place, "fear": 0..100, "floor": 0..100, "day": name, "says": [Russian, English], "act": movement, "falls": seconds}
func tell(who: String, what: Dictionary, near := []) -> void:
	for p: Person in all.duplicate():
		if who != "all" and p.id != who or not near.is_empty() and p.at.distance_to(Vector2(near[0], near[1])) > near[2]:
			continue
		if what.has("floor"):
			p.floor_ = float(what.floor)
			p.fear = maxf(p.fear, p.floor_)
		if what.has("fear"):
			p.fear = float(what.fear)
			p.threat_at = time
		if what.has("walk") and p.state == "up":
			_leave_place(p)
			p.plan = "story"
			_go(p, _spot(p, what.walk))
		if what.has("act") and p.state == "up":
			p.plan = "story"
			p.goes = false
			_body.stop(p.id)
			_do(p, what.act)
		if what.get("calm", false):
			p.fear = p.floor_
			p.mood = CALM
		if what.has("day"):
			_give_day(p, what.day)
		if what.has("says"):
			_say(p, what.says)
		if what.has("falls"):
			p.bitten = true
			p.falls_at = time + float(what.falls)


## So many more, who come from `at` and do `day`: refugees on the road.
func bring(n: int, at, day: String, fear := 0.0) -> Array:
	var ids := []
	for i in n:
		var from: Vector2 = _pick(_places[at]) if at is String and _places.has(at) else _v(at)
		var p := _new("", _beside(from, 2.0))
		p.fear = fear
		p.floor_ = fear * 0.6
		p.mood = _mood(p)
		_give_day(p, day)
		_show(p, 0.0)
		ids.append(p.id)
	return ids


# --- Words above heads -----------------------------------------------------------------------------------------------

func _chat(p: Person, where := "") -> void:
	if time < p.next_say or p.speed > 0.4 or time < _silent.get(p.zone, 0.0):
		return
	p.next_say = time + _between(_d.words.again[p.mood])
	_loud(p, _d.loud.talk, 1.5)
	if not p.lines.is_empty() and _dice.randf() < 0.5:
		if _heroes_near(p.at, _d.words.far):
			_say(p, _pick(p.lines))
		return
	var pools = _words.get(["calm", "uneasy", "afraid", "panic"][p.mood], {})
	if pools is Array:
		pools = {"any": pools}
	if p.zone != "" and pools.has(_zones[p.zone].words) and not pools.has(where):
		where = _zones[p.zone].words
	_from(p, pools.get(where, pools.get("any", [])) if _dice.randf() < 0.65 else pools.get("any", []))


## A line for a moment: "knock", "bitten", "driver"... Only near a player, and not too many at once.
func says(id: String, pool: String, sure := false, at := Vector2.INF) -> void:
	var p: Person = by_id.get(id)
	if p == null or not sure and time < p.next_say or time < _silent.get(p.zone, 0.0) and p.mood < PANIC:
		return
	p.next_say = time + _between(_d.words.again[p.mood])
	var from = _words.get(pool, [])
	if from is Dictionary:
		from = from.get("any", [])
	_from(p, from, at)


func _from(p: Person, pool: Array, at := Vector2.INF) -> void:
	if pool.is_empty() or not _heroes_near(p.at if at == Vector2.INF else at, _d.words.far):
		return
	while not _shown.is_empty() and _shown[0] < time - _d.words.within:
		_shown.pop_front()
	if _shown.size() >= int(_d.words.most):
		return
	var start := _dice.randi() % pool.size()
	for i in pool.size():
		var line: Array = pool[(start + i) % pool.size()]
		if _said.get(line[0], -999.0) < time - _d.words.same_again:
			_said[line[0]] = time
			_say(p, line, at)
			return


## [Russian, English]
func _say(p: Person, line: Array, at := Vector2.INF) -> void:
	count.lines += 1
	_shown.append(time)
	if _parts.has("say"):
		var how := "shout" if p.mood == PANIC else "near"
		_parts.say.call({"kind": "say", "who": p.id, "name": p.name, "how": how, "text": line[0], "under": line[1] if line.size() > 1 else "",
				"seconds": clampf(1.6 + line[0].length() * 0.06, 2.0, 5.0), "at": p.at if at == Vector2.INF else at})


func _heroes_near(at: Vector2, far: float) -> bool:
	for h in _heroes:
		if h.at.distance_squared_to(at) < far * far:
			return true
	return false
