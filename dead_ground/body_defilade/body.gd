extends RefCounted
## The body in a battle of Defilade: answers what docs/BODY.md, "Body", asks, with the game's own soldiers, ways and
## houses. The rules can't tell it from the Yard's ground.
## The rules' places are places on the map less `offset`, so that a scene can be put anywhere.

signal places_changed(all)   # {place: its scene}, in a land. For whoever draws

const EYES := 1.55           # metres, somebody who stands
const MUZZLE := 1.3
const FINDS := 5             # new ways in one tick at most
const LOOKS := 8             # and as many looks whether the straight one is free, which costs, too, over a long way
const FOR_THEM := 2          # of the new ways, how many the infected get who are still far off
const SHARED_FOR := 4.0      # seconds that a way somebody found is good for others, who are
const SHARED_FROM := 12.0    # so near one of its bends
const SHARED_TO := 0.12      # and want to get as near its end as this share of what lies before them
const SHARED := 40           # so many are kept
const WAYS_LAST := 2000      # microseconds in one tick, after which they wait
const KEEP := 1.0            # seconds an answer about a way is good for
const OURS := ["infected", "person", "car", "soldier"]
const WALLS := 1             # the layer of everything that doesn't move
const SCREENS := 1 << 30     # a layer of our own: what hides somebody and stops no bullet, such as a fence of boards

var lib
var names
var game
var offset := Vector2.ZERO
var men := {}                # id -> man.gd
var doors := {}              # id -> {"from", "to", "open", "game": a door of the game or null}
var houses := []             # [id, Rect2]
var walls := []              # [from, to] of the scene's own walls, fences and doors
var short := []              # ids for which there was no soldier

var seats := {}              # the Box's role -> soldier
var sits := {}               # id of a hero -> such a role
var own_people := false      # everybody but the players is one of ours (walker.gd), with no soldier of the game below
var homes = null             # homes.gd: our own houses on the game's ground
var plan = null              # then the ways are the Yard's own (body_yard/ground.gd), because everything that stands there is ours, and the game only looks some 250 m around
var by_turns := false:        # as in body_yard/ground.gd, for `plan`. Before `build`
	set(v):
		by_turns = v
		if plan != null:
			plan.by_turns = v
var far := false             # on a friend's computer: the game moves everybody, and here they are only shown
var find_man := Callable()   # there: the number that somebody has on every computer -> soldier, or null

# What the crowd made dear (see `sees` and `is_inside`, which are asked for each of them). False: the old way, for whoever compares
var quick := true
const SQUARE := 8.0          # metres
var _doors_on := {}          # from which square to which -> [[id, door]] that may lie between them, in the order of `doors`
var _houses_on := {}         # square -> [[id, Rect2]] that reach into it, in the order of `houses`
var _known := Vector2i(-1, -1)      # how many doors and houses there were then
var _hills = null            # the game's script that knows how high the land is
var _ray: PhysicsRayQueryParameters3D
var _bodies = null           # those of `men` with a soldier of the game, or null: not known any more
var _bodies_of := -1

var _stands := {}
var _begun := false
var targets = null           # targets.gd: whom the game's own soldiers aim at
var _gave_up = null          # whether men could give themselves up before we came

var _parked = null           # parked.gd: our cars that stand, if there are any people of our own
var _free := {"infected": []}
var _out := []               # there: numbers of those who wait
var _fallen := {}            # id -> man.gd of somebody dead, because a scene that begins again puts them back
var _corpses := []           # all of them
var _put := {}               # what somebody was put here with
var _alone := {}             # heroes who have their own squad already
var _waiting := []           # spare soldiers
var _asleep := {}            # of those, who fights with the game's own AI once he is needed -> how he was
var _others := {}            # ids without a soldier: things and the like
var from_save := false       # set by match.gd: a save is about to be read, so the dead are dead already
var _finds := 0
var folk := []               # everybody who isn't one of the infected, once a tick, for the soldiers: twenty of them don't go through hundreds
var _looks := 0
var _spent := 0
var _took := 0
var _lately := []            # ways found in the last seconds: [{"from", "to", "way", "till"}]
var ways := {"looked": 0, "found": 0, "shared": 0, "wait": 0, "took": 0, "all": 0, "targets": 0, "rest": 0}      # of the last tick, for whoever measures: how many, and microseconds for ways, for everybody's step with them, for the unseen ones, for making room
var _queue := {}             # who waits for a way, and those who came while they waited
var _behind := {}
var _counted := []           # who lies, but not at this very moment: `count_who_lies`
var _answers := {}           # [a, b] -> [when, what], for `way` and `nearest`
var _now := 0.0


## heroes: {role: soldier}, places: {id: role}. infected: [soldiers], also the spare ones.
func setup(lib_, names_, game_, offset_: Vector2, heroes: Dictionary, places: Dictionary, infected: Array, scene: Dictionary) -> void:
	lib = lib_
	names = names_
	game = game_
	offset = offset_
	seats = heroes.duplicate()
	sits = places.duplicate()
	_free = {"infected": infected.duplicate()}
	if own_people:
		_parked = lib.of("body_defilade/parked").new()
	_free.soldiers = {}
	for h in scene.get("buildings", []):
		houses.append([h.id, Rect2(h.rect[0], h.rect[1], h.rect[2], h.rect[3])])
	for w in scene.get("walls", []) + scene.get("doors", []):
		walls.append([_v(w.from), _v(w.to)])
	for d in scene.get("doors", []):
		doors[d.id] = {"from": _v(d.from), "to": _v(d.to), "open": d.get("open", false), "game": null}


## Soldiers who fight with the game's own AI: {side: [soldiers]}, and those at whom they aim. After `setup`, before the rules begin.
func arm(led: Dictionary, aims: Array) -> void:
	if not own_people or far or aims.is_empty() or led.values().all(func(l): return l.is_empty()) or not names.can("soldiers"):
		return
	targets = lib.of("body_defilade/targets").new()
	targets.setup(self, aims)
	for side in led:
		_free.soldiers[side] = led[side].duplicate()
	var up = names.script("ai/surrender.gd")
	_gave_up = up.enabled
	up.enabled = false           # nobody puts his hands up before the dead


## Puts the scene's own houses there, after `setup`. How many of their parts found no place.
func build(scene: Dictionary) -> int:
	plan = lib.of("body_yard/ground").new()
	plan.by_turns = by_turns
	plan.setup(scene)
	homes = lib.of("body_defilade/homes").new()
	if far and scene.has("land"):        # here are no rules that say which place is awake, so it goes by the picture
		homes.also = plan.make_ready
		homes.came = func(id: String, place: Dictionary, ready) -> void:
			plan.wake(id, ready)
			stand(id, place)
		homes.went = sleep
	return homes.setup(lib, names, scene, offset, game)


# --- A land with places in it (docs/FAR.md): rules/places.gd calls these, on a friend's computer homes.gd does ----------------

func make_ready(place: Dictionary) -> Object:
	return plan.make_ready(place) if plan != null else null


func wake(id: String, ready: Object) -> void:
	if plan != null:
		plan.wake(id, ready)
		stand(id, ready.scene)


func stand(id: String, place: Dictionary) -> void:
	_stands[id] = place
	_known.x = -1
	for h in place.get("buildings", []):
		houses.append([h.id, Rect2(h.rect[0], h.rect[1], h.rect[2], h.rect[3])])
	for d in place.get("doors", []):
		var open: bool = d.get("open", false)
		if homes != null and homes._doors.has(d.id):
			open = homes._doors[d.id].open        # as it stood when the place fell asleep. Whoever wakes it says if it's different now
			plan.door(d.id, open)
		doors[d.id] = {"from": _v(d.from), "to": _v(d.to), "open": open, "game": null}
	if homes != null:
		homes.add(id, place)
		if not _begun:
			homes.work(1 << 40)          # nobody looks yet
	_other_walls()


func sleep(id: String) -> void:
	if not _stands.has(id):
		return
	if plan != null:
		plan.sleep(id)
	var place: Dictionary = _stands[id]
	_stands.erase(id)
	if homes != null:
		homes.asleep(id)
	var gone := {}
	for one in place.get("buildings", []) + place.get("doors", []):
		gone[one.id] = true
		doors.erase(one.id)
	houses = houses.filter(func(h): return not gone.has(h[0]))
	_known.x = -1
	_other_walls()


func _other_walls() -> void:
	_answers = {}
	_known.x = -1
	walls = []
	for place in _stands.values():
		for w in place.get("walls", []) + place.get("doors", []):
			walls.append([_v(w.from), _v(w.to)])
	places_changed.emit(_stands)
	for m in men.values():
		m.again()


# --- Places ------------------------------------------------------------------------------------

func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) - offset


func ground(p: Vector2, above := 0.0) -> Vector3:
	var at := Vector3(p.x + offset.x, 0.0, p.y + offset.y)
	if _hills == null or not quick:
		_hills = names.script("world/terraces.gd")
	at.y = _hills.y_at(at) + above
	return at


# --- The contract ------------------------------------------------------------------------------

func put(id: String, kind: String, at: Vector2, facing_: float, look: Dictionary) -> void:
	if kind == "soldier" and own_people:
		var free: Array = _free.soldiers.get(look.get("side", "west"), [])
		while not free.is_empty():
			var s = free.pop_front()
			if is_instance_valid(s) and not s.dead:
				_wake(s)
				var l = lib.of("body_defilade/led").new()
				l.setup(self, id, look, s)
				l.show(false)
				l.stand_at(at, facing_)
				men[id] = l
				_bodies = null
				return
	if own_people and kind in OURS:
		var w = lib.of("body_defilade/walker").new()
		w.setup(self, id, kind, look)
		w.stand_at(at, facing_)
		men[id] = w
		_bodies = null
		return
	if not kind in ["hero", "infected"]:
		_others[id] = {"at": at, "facing": facing_}
		return
	_put[id] = [kind, facing_, look]
	var m = _fallen.get(id)
	_fallen.erase(id)
	_bodies = null
	if m != null and m.body_of() != null and m.at.distance_to(at) < 2.0:
		men[id] = m              # they lie there still. If they shall live, `act` finds somebody else
		return
	_new(id, at)


func _new(id: String, at: Vector2) -> void:
	var kind: String = _put[id][0]
	var who = null
	var for_dead := false        # somebody alive lies there for a dead one whom the save left out
	if kind == "hero":
		who = seats.get(sits.get(id))
	elif from_save and _put[id][2].get("dead", false):
		who = _dead_at(at)
		for_dead = who == null
	if who == null and kind == "infected":
		while not _free.infected.is_empty() and who == null:
			var s = _free.infected.pop_front()
			if is_instance_valid(s) and not s.dead:
				who = s
	if who == null:
		short.append(id)
	var m = lib.of("body_defilade/man").new()
	men[id] = m
	_bodies = null
	m.for_dead = for_dead
	m.setup(self, id, kind, _put[id][2], who, lib.of("body_defilade/" + kind).new())
	m.show(kind == "hero")
	m.stand_at(at, _put[id][1])


## Who lies dead at this place since before the save, or null.
func _dead_at(at: Vector2) -> Variant:
	var alive: Array = everybody().filter(func(s) -> bool: return not s.dead)
	if alive.is_empty():
		return null
	var best = null
	for s in alive[0].get_parent().get_children():
		if not ("brain" in s and "downed" in s and "dead" in s) or not s.dead or men.values().any(func(m) -> bool: return m.soldier == s):
			continue
		if flat(s.global_position).distance_to(at) < 2.5 and (best == null or flat(s.global_position).distance_to(at) < flat(best.global_position).distance_to(at)):
			best = s
	return best


func take(id: String) -> void:
	_others.erase(id)
	var m = men.get(id)
	if m == null:
		return
	men.erase(id)
	_bodies = null
	var s = m.body_of()
	if s == null:
		return
	if "leads" in m:
		m.give_back()
		if s.dead:
			_corpses.append(m)
		else:
			_free.soldiers[m.look.get("side", "west")].append(s)
			_rest(s)
			_sleep(s)
		return
	if s.dead:
		_fallen[id] = m
		_corpses.append(m)
		return
	m._get_up(s)              # nobody waits lying down, or the scenario counts him as lost
	m.give_back()
	if m.kind == "hero":
		_rest(s)
	else:
		m.show(false)
		_free.infected.append(s)


func where(id: String) -> Vector2:
	return men[id].at if men.has(id) else _others.get(id, {}).get("at", Vector2.ZERO)


## Where all of them are, at once: for hundreds.
func read(infected: Dictionary) -> void:
	for i in infected.values():
		if i.state != "dead":
			var m = men.get(i.id)
			if m != null:
				i.at = m.at
				i.facing = m.facing


func facing(id: String) -> float:
	return men[id].facing if men.has(id) else _others.get(id, {}).get("facing", 0.0)


func go(id: String, to: Vector2, speed: float) -> void:
	if men.has(id):
		men[id].go(to, speed)


func drive(id: String, points: Array, speed: float) -> void:
	if men.has(id) and "wheels" in men[id]:
		men[id].drive(points, speed)


func pace(id: String, speed: float, hard := 0.0) -> void:
	if men.has(id) and "wheels" in men[id]:
		men[id].pace(speed, hard)


## A car stands at once.
func halt(id: String) -> void:
	stop(id)


## Somebody sits in a car and goes where it goes. `car` "": gets out at `at`.
func seat(id: String, car: String, at: Vector2) -> void:
	if not men.has(id):
		return
	men[id].stop()
	men[id].sits_in = car
	if car == "":
		men[id].stand_at(at, men[id].facing)
	else:
		men[id].at = at


func stop(id: String) -> void:
	if men.has(id):
		men[id].stop()


func is_going(id: String) -> bool:
	return men.has(id) and men[id].going


## Lets go of the last `turn`: whoever walks looks where the way goes.
func look_ahead(id: String) -> void:
	if men.has(id) and "_turning" in men[id]:
		men[id]._turning = false


func turn(id: String, angle: float, per_second: float) -> void:
	if men.has(id):
		men[id].turn(angle, per_second)


func act(id: String, movement: String, seconds: float) -> void:
	if not men.has(id):
		return
	if men[id] in _corpses and not movement in ["lie", "fall"]:
		_new(id, men[id].at)
	men[id].do(movement, seconds)


func acting(id: String) -> String:
	return men[id].act if men.has(id) else ""


func sees(a: Vector2, b: Vector2) -> bool:
	if a.distance_squared_to(b) < 0.04:
		return true
	if _door_between(a, b) != "" or _is_blocked(a, b, EYES, WALLS | SCREENS):
		return false
	return not names.can("smoke") or not game.smoke_blocks(ground(a, EYES), ground(b, EYES))


func shot(a: Vector2, b: Vector2) -> bool:
	return a.distance_squared_to(b) < 0.04 or _door_between(a, b) == "" and not _is_blocked(a, b, MUZZLE)


func way(a: Vector2, b: Vector2) -> float:
	if plan != null:
		return plan.way(a, b)
	if clear(a, b):
		return a.distance_to(b)
	var way_ := _asked(a, b)
	if way_.later:
		return a.distance_to(b) * 1.4        # an honest guess, asked again a moment later
	if way_.path.is_empty() or way_.end.distance_to(b) > 1.2:
		return INF
	var far := 0.0
	var last := a
	for p in way_.path:
		far += last.distance_to(flat(p))
		last = flat(p)
	return far


func nearest(from: Vector2, to: Vector2) -> Vector2:
	if plan != null:
		return plan.nearest(from, to)
	if clear(from, to):
		return to
	var way_ := _asked(from, to)
	return from if way_.later or way_.path.is_empty() else way_.end


func door(id: String, open: bool) -> void:
	var d = doors.get(id)
	if d == null or d.open == open:
		return
	d.open = open
	_answers = {}
	_lately = []
	_door_moved(id, open)
	if open and d.game != null and names.can("doors"):
		var all = names.script("world/village_doors.gd").current
		if is_instance_valid(all):
			d.leaf = _leaf_of(d, all)
			all.open(d.game, ground((d.from + d.to) / 2.0), false)
	for m in men.values():
		m.again()


func _door_moved(id: String, open: bool) -> void:
	if plan != null:
		plan.door(id, open)
	if homes != null:
		homes.door(id, open)


## How the leaf of a door hangs now, as [picture of all leaves, which one, how], or null.
func _leaf_of(d: Dictionary, all) -> Variant:
	if not names.can("leaves"):
		return null
	var leaves = all.leaf_mmi.get(d.game.key)
	if not leaves is MultiMeshInstance3D or leaves.multimesh == null or d.game.row < 0 or d.game.row >= leaves.multimesh.instance_count:
		return null
	return [leaves, d.game.row, all._drawn(d.game)]


## Doors that opened where the player doesn't look are drawn shut until they know better. `known`: the doors of a view.
func show_doors(known: Dictionary, all_of_them := false) -> void:
	for id in doors:
		var d: Dictionary = doors[id]
		if d.get("leaf") == null:
			continue
		if all_of_them or known.get(id, {}).get("open", false) or known.get(id, {}).get("broken", false):
			d.leaf = null
			var all = names.script("world/village_doors.gd").current
			if is_instance_valid(all):
				all._put(d.game)


## In every picture, after the game has moved its own.
func keep_doors() -> void:
	for d in doors.values():
		var leaf = d.get("leaf")
		if leaf == null:
			continue
		if is_instance_valid(leaf[0]) and leaf[1] < leaf[0].multimesh.instance_count:
			leaf[0].multimesh.set_instance_transform(leaf[1], leaf[2])
		else:
			d.leaf = null


func is_inside(at: Vector2) -> String:
	if quick:
		if _known.x != doors.size() or _known.y != houses.size():
			_forget_squares()
		var c := Vector2i((at / SQUARE).floor())
		var some = _houses_on.get(c)
		if some == null:
			var here := Rect2(Vector2(c) * SQUARE, Vector2(SQUARE, SQUARE)).grow(0.1)
			some = houses.filter(func(h): return here.intersects(h[1], true))
			_houses_on[c] = some
		for h in some:
			if h[1].has_point(at):
				return h[0]
		return ""
	for h in houses:
		if h[1].has_point(at):
			return h[0]
	return ""


func clear(a: Vector2, b: Vector2) -> bool:
	if plan != null:
		return plan.clear(a, b)          # standing cars are in there, too
	return (_parked == null or _parked.between(a, b) == "") and _no_wall(a, b)


func _no_wall(a: Vector2, b: Vector2) -> bool:
	return _door_between(a, b) == "" and game.map.walk_clear(ground(a), ground(b))


## May somebody of ours be put there?
func is_free(at: Vector2) -> bool:
	if plan != null:
		return plan.is_free(at)
	return clear(at, at + Vector2(0.05, 0.0)) and (_parked == null or not _parked.is_in(at))


func shove(id: String, by: Vector2) -> void:
	if men.has(id):
		men[id].shove(by)


func tick(dt: float) -> void:
	_lie_again()             # a save may be asked for in the middle of a step
	_now += dt
	_finds = 0
	_begun = true
	if homes != null:
		homes.work()
	_looks = 0
	_spent = maxi(0, _spent - WAYS_LAST)     # one long search is paid for by those who come after it, not by the picture
	_took = 0
	ways.shared = 0
	for id in _queue.keys():
		if not men.has(id) or not men[id].get("_plan_due"):      # dead, or called off: nobody waits for them
			_queue.erase(id)
	var from := Time.get_ticks_usec()
	if targets != null:
		folk = []
		for m in men.values():
			if m.kind != "infected" and m.kind != "car":
				folk.append(m)
	if plan != null:
		plan.rest()
	for m in men.values():
		m.tick(dt)
	ways.all = Time.get_ticks_usec() - from
	from = Time.get_ticks_usec()
	if targets != null:
		targets.tick(dt, folk.filter(func(m): return "leads" in m and not m.is_lying()).map(func(m): return m.at))
	ways.looked = _looks
	ways.found = _finds
	ways.wait = _queue.size() + _behind.size()
	ways.took = _took
	ways.targets = Time.get_ticks_usec() - from
	from = Time.get_ticks_usec()
	if own_people and not far:
		lib.of("body_defilade/walker").make_room(men, dt, roundi(_now / 0.05))
		_parked.tick(men, dt, plan)
		if _parked.changed:
			_parked.changed = false
			_answers = {}
			_lately = []
			for m in men.values():
				m.again()
	ways.rest = Time.get_ticks_usec() - from


# --- Further, for the stage --------------------------------------------------------------------

## Every step of the game's own clock.
func hold() -> void:
	for m in with_soldiers():
		m.hold()


## Without our own people, for whom there is nothing to do in most places (walker.gd).
func with_soldiers() -> Array:
	if not quick:
		return men.values()
	if _bodies == null or _bodies_of != men.size():
		_bodies = men.values().filter(func(m): return not "wheels" in m)
		_bodies_of = men.size()
	return _bodies


func frame(dt: float) -> void:
	if far and homes != null:
		_begun = true
		homes.work()
	for m in with_soldiers():
		if m.body_of() != null:
			if far:
				m.frame(dt)
			else:
				m.part.frame(m, dt)
	for n in _out:
		var s = find_man.call(n)
		if is_instance_valid(s) and names.can("hiding"):
			names.script("ui/fog_of_war.gd")._show_man(s, false)


## On the host: by which numbers a friend's computer finds our people. `number`: soldier -> number.
func numbers(number: Callable) -> Dictionary:
	var out := {}
	for id in men:
		var s = men[id].body_of()
		if s != null:
			out[id] = number.call(s)
	var waits: Array = _waiting.filter(func(s) -> bool: return is_instance_valid(s) and not men.values().any(func(m): return is_same(m.soldier, s)))
	if targets != null:
		waits += targets.all().filter(func(s) -> bool: return is_instance_valid(s))
	return {"men": out, "out": waits.map(number), "led": men.keys().filter(func(id): return "leads" in men[id])}


## On a friend's computer: these are our people now.
func know(about: Dictionary) -> void:
	_bodies = null
	var all: Dictionary = about.get("men", {})
	for id in men.keys():
		if men[id].number >= 0 and all.get(id) != men[id].number:
			men[id].give_back()
			men.erase(id)
	for id in all:
		if not men.has(id):
			var m = lib.of("body_defilade/far_man").new()
			var led: bool = about.get("led", []) is Array and id in about.get("led", [])
			var kind := "soldier" if led else "hero" if id.length() == 2 and id[0] == "p" else "infected"
			m.setup(self, id, kind, all[id], lib.of("body_defilade/walker").NoPart.new() if led else lib.of("body_defilade/" + kind).new())
			men[id] = m
	for n in _out:
		var s = find_man.call(n)
		if n not in about.get("out", []) and is_instance_valid(s) and names.can("hiding"):
			names.script("ui/fog_of_war.gd")._show_man(s, true)
	_out = about.get("out", [])


## There, with every view: what it says of those in sight, and which doors stand open.
func hear(view: Dictionary) -> void:
	_bodies = null
	for id in men.keys():
		if men[id].number < 0 and not view.seen.has(id):
			men.erase(id)
	for id in [view.me.id] + view.seen.keys():
		var kind: String = "" if id == view.me.id else view.seen[id].kind
		if own_people and kind in OURS and (not men.has(id) or men[id].number < 0):
			if not men.has(id):
				var w = lib.of("body_defilade/walker").new()
				w.setup(self, id, kind, view.seen[id].get("look", {}))
				men[id] = w
			men[id].stand_at(_v(view.seen[id].at), view.seen[id].facing)
			men[id].act = view.seen[id].get("act", "stand")
		elif men.has(id):
			var e: Dictionary = view.me if id == view.me.id else view.seen[id]
			men[id].facing = e.facing
			men[id].act = e.act
			if e.has("look"):
				men[id].look = e.look
	for id in view.doors:
		if doors.has(id):
			var open: bool = view.doors[id].open or view.doors[id].broken
			var d: Dictionary = doors[id]
			if d.open != open:
				d.open = open
				_answers = {}
				_lately = []
				_door_moved(id, open)
			# the game opens it in the picture for everybody, also for whoever doesn't look
			if not open and d.get("leaf") == null and d.get("shut_leaf") != null and not d.game.shut:
				d.leaf = d.shut_leaf


func _turn_of(who: String) -> bool:
	if _queue.is_empty():
		_queue = _behind
		_behind = {}
	if not _queue.is_empty() and not _queue.has(who):
		_behind[who] = true
		return false
	if _looks >= LOOKS or _finds >= FOR_THEM or _spent > WAYS_LAST:
		_queue[who] = true
		return false
	_queue.erase(who)
	return true


## A new way: {"path", "end", "later"}. Cut where a shut door is in it.
## With `who`, a person of ours who can wait: only so many of them in a tick, and whoever had to wait goes before the others.
func find(a: Vector2, b: Vector2, who := "", shares := false) -> Dictionary:
	if who != "":
		if not _turn_of(who):
			return {"path": PackedVector3Array(), "end": a, "later": true}
		_looks += 1
	var from := Time.get_ticks_usec()
	var out := _find(a, b, shares)
	from = Time.get_ticks_usec() - from
	_took += from
	if not by_turns or plan == null:         # there the cells count instead (`is_busy`), so that the same seed gives the same game
		_spent += from
	return out


## A crowd wants to the same place from the same side, and one way in the game can take milliseconds: longest where there is none.
## So whoever can walk straight onto a way that somebody found a moment ago takes that one, and nothing is asked twice in vain.
func _find(a: Vector2, b: Vector2, shares := true) -> Dictionary:
	if clear(a, b):
		return {"path": PackedVector3Array([ground(a), ground(b)]), "end": b, "later": false}
	if shares:
		var known := _shared(a, b)
		if not known.is_empty():
			return known
	var out := _search(a, b, shares)
	if not out.later:
		_lately.push_front({"from": a, "to": b, "way": out, "till": _now + SHARED_FOR})
		if _lately.size() > SHARED:
			_lately.pop_back()
	return out


func _shared(a: Vector2, b: Vector2) -> Dictionary:
	var off := clampf(a.distance_to(b) * SHARED_TO, 0.5, 5.0)
	var tries := 0
	for w in _lately:
		if w.till < _now or w.to.distance_to(b) > off:
			continue
		var path: PackedVector3Array = w.way.path
		if path.is_empty():
			if w.from.distance_to(a) < 2.0:
				return w.way
			continue
		# the furthest bend that can be reached straight from here
		for i in range(path.size() - 1, -1, -1):
			var bend := flat(path[i])
			if bend.distance_to(a) > SHARED_FROM or bend.distance_to(b) > a.distance_to(b) + 2.0:
				continue
			tries += 1
			if clear(a, bend):
				ways.shared += 1
				var mine := PackedVector3Array([ground(a)])
				mine.append_array(path.slice(i))
				return {"path": mine, "end": w.way.end, "later": false}
			if tries >= 3:
				return {}
	return {}


func _search(a: Vector2, b: Vector2, by_squares := false) -> Dictionary:
	if _finds >= FINDS or plan != null and plan.is_busy():
		return {"path": PackedVector3Array(), "end": a, "later": true}
	_finds += 1
	if plan != null:
		return _own_way(a, b, by_squares and by_turns)
	var path: PackedVector3Array = game.map.find_path(ground(a), ground(b))
	if path.is_empty() and game.map.last_path_deferred:
		return {"path": path, "end": a, "later": true}
	var out := PackedVector3Array()
	var last := a
	for p in path:
		var to := flat(p)
		var shut := _door_between(last, to)
		if shut != "":
			var d: Dictionary = doors[shut]
			var hit = Geometry2D.segment_intersects_segment(last, to, d.from, d.to)
			var stop_at: Vector2 = (hit if hit != null else to).move_toward(last, 0.7)
			out.append(ground(stop_at))
			last = stop_at
			break
		# where no way leads, the game goes as near as it can and then names the goal itself, through whatever is there
		if p == path[-1] and not game.map.walk_clear(ground(last), p):
			break
		out.append(p)
		last = to
	if _parked != null:
		return _around_cars(a, out)
	return {"path": out, "end": last, "later": false}


func _around_cars(a: Vector2, path: PackedVector3Array) -> Dictionary:
	var out := PackedVector3Array()
	var last := a
	for n in path.size():
		var to := flat(path[n])
		if _parked.is_in(to) and n < path.size() - 1:
			continue                 # a corner of the way lies below a car: straight on to the next one
		if _parked.between(last, to) == "":
			out.append(path[n])
			last = to
			continue
		var bit: Array = _parked.around(last, to, _no_wall)
		if bit.is_empty():
			break
		for p in bit:
			out.append(ground(p))
			last = p
	return {"path": out, "end": last, "later": false}


## The Yard's way, with a point only where it bends.
func _own_way(a: Vector2, b: Vector2, by_squares := false) -> Dictionary:
	var all: PackedVector2Array = plan._path(a, b, by_squares)
	var out := PackedVector3Array()
	var at := a
	var i := 0
	while i < all.size():
		for ahead in range(mini(i + 8, all.size() - 1), i, -1):
			if plan.clear(at, all[ahead]):
				i = ahead
				break
		at = all[i]
		out.append(ground(at))
		i += 1
	return {"path": out, "end": at, "later": false}


## Whoever isn't needed yet waits out of sight until somebody has to be put here again.
func hide_spare() -> void:
	for s in _free.infected:
		_rest(s)
	for side in _free.soldiers:
		for s in _free.soldiers[side]:
			_rest(s)
			_sleep(s)
	for place in seats:
		if not men.keys().any(func(id): return sits.get(id) == place):
			_rest(seats[place])


func _rest(s) -> void:
	if not is_instance_valid(s):
		return
	if is_instance_valid(s.brain):
		s.brain.suspended = true
	s.halt()
	if names.can("hiding"):
		names.script("ui/fog_of_war.gd")._show_man(s, false)
	if s not in _waiting:
		_waiting.append(s)


## Whoever waits to fight with the game's own AI is no target meanwhile, for nobody.
func _sleep(s) -> void:
	if not is_instance_valid(s) or s.dead or _asleep.has(s):
		return
	_asleep[s] = [s.collision_layer, s.concealed]
	s.set_physics_process(false)
	s.brain.set_physics_process(false)
	s.concealed = true
	s.spot_r = 0.0
	s.fired_ms = -100000
	s.collision_layer = 0
	for m in men.values():
		if "leads" in m and m.body_of() != null:
			m.forgets(s.get_instance_id())


func _wake(s) -> void:
	if not _asleep.has(s):
		return
	var was: Array = _asleep[s]
	_asleep.erase(s)
	s.set_physics_process(true)
	s.brain.set_physics_process(true)
	s.collision_layer = was[0]
	s.concealed = was[1]


## Who plays with whose soldier from now on: {id of a hero: role}. Whoever has another one now goes on in his place.
func sit(places: Dictionary) -> void:
	var anew := {}
	for id in men:
		var m = men[id]
		if m.kind != "hero" or places.get(id) == sits.get(id):
			continue
		var s = m.body_of()
		if s != null:
			m._get_up(s)
			m.give_back()
			m.soldier = null
			_rest(s)
		if places.has(id):
			anew[id] = [m.at, m.facing, m.act]
	sits = places.duplicate()
	for id in anew:
		_put[id][1] = anew[id][1]
		_new(id, anew[id][0])
		men[id].do(anew[id][2], 0.0)


## At the end: whoever still lies in wait, or lies there for a dead one, would count as lost on the closing screen.
func up_with_the_living() -> void:
	for m in men.values():
		var s = m.body_of()
		if m.kind == "infected" and s != null and s.downed and not s.dead and (m.act != "fall" or m.for_dead):
			m.for_dead = false
			m.act = "stand"
			m.show(false)
			m._get_up(s)


## Right before the Box notes how many there are, in the same moment: for it nobody who lies is there any more, and he would be gone
## after going on. So for this moment they count as on their feet.
func count_who_lies() -> void:
	for m in men.values():
		var s = m.body_of()
		if s != null and s.downed and not s.dead:
			s.downed = false
			_counted.append(s)
	_lie_again.call_deferred()


func _lie_again() -> void:
	for s in _counted:
		if is_instance_valid(s) and not s.dead:
			s.downed = true
	_counted = []


## The harm somebody took outside of our rules since the last call: {id: harm}.
func struck() -> Dictionary:
	var out := {}
	if own_people:               # only those who have a soldier below them can have been hit
		if targets != null:
			for id in targets.hit:
				if men.has(id):
					out[id] = men[id].part.struck
					men[id].part.struck = 0.0
			targets.hit = {}
		return out
	for id in men:
		if "struck" in men[id].part and men[id].part.struck > 0.0:
			out[id] = men[id].part.struck
			men[id].part.struck = 0.0
	return out


## Which soldier of ours harmed him last, "" if nobody knows.
func struck_by(id: String) -> String:
	return men[id].part.by if men.has(id) and "by" in men[id].part and men.has(men[id].part.by) else ""


# --- For rules/soldiers.gd ---------------------------------------------------------------------

func fights(id: String) -> bool:
	return men.has(id) and "leads" in men[id]


## How many wait unseen on that side.
func spare(side: String) -> int:
	return _free.soldiers.get(side, []).filter(func(s) -> bool: return is_instance_valid(s) and not s.dead).size()


## Whether he aims at somebody of the other side.
func aims(id: String) -> bool:
	return men[id].mind().get("aims", false)


func lead(id: String, what: String, at: Vector2, radius: float) -> void:
	if fights(id):
		men[id].lead(what, at, radius)


## His weapon stays on this place, and he doesn't fire. Vector2.INF: he does as he likes again.
func point_gun(id: String, at: Vector2) -> void:
	if fights(id):
		men[id].points_at = at


func gun(id: String) -> Dictionary:
	return men[id].gun()


func show_to_guns(seen: Dictionary) -> void:
	if targets != null:
		targets.show(seen)


## Every soldier that is under our rules, also those who wait and those who are dead.
func everybody() -> Array:
	if far:
		return men.values().map(func(m): return m.body_of()).filter(func(s) -> bool: return s != null) + _out.map(find_man).filter(func(s) -> bool: return is_instance_valid(s))
	var out: Array = _waiting + _free.infected + seats.values()
	for m in with_soldiers() + _corpses:
		out.append(m.body_of())
	for side in _free.get("soldiers", {}):
		out += _free.soldiers[side]
	if targets != null:
		out += targets.all()
	return out.filter(func(s) -> bool: return is_instance_valid(s))


## True the first time: whoever is put here again has his squad already.
func is_new(s) -> bool:
	var first: bool = not _alone.has(s)
	_alone[s] = true
	return first


## Everybody as they were before, on every way out.
func let_go() -> void:
	if homes != null:
		homes.let_go()
	homes = null
	if targets != null:
		targets.let_go()
		names.script("ai/surrender.gd").enabled = _gave_up
	targets = null
	show_doors({}, true)
	for m in men.values() + _corpses:
		m.give_back()
	men = {}
	_bodies = null
	_corpses = []
	_fallen = {}
	for s in _asleep.keys():
		if is_instance_valid(s):
			_wake(s)
	_asleep = {}
	for s in _waiting:
		if is_instance_valid(s):
			if is_instance_valid(s.brain):
				s.brain.suspended = false
			if names.can("hiding"):
				names.script("ui/fog_of_war.gd")._show_man(s, true)
	_waiting = []
	know({})
	lib.of("body_defilade/infected").forget()


func _asked(a: Vector2, b: Vector2) -> Dictionary:
	var key := [Vector2i((a * 2.0).round()), Vector2i((b * 2.0).round())]
	var had = _answers.get(key)
	if had != null and _now - had[0] < KEEP:
		return had[1]
	if _answers.size() > 400:
		_answers = {}
	var got := find(a, b)
	if not got.later:
		_answers[key] = [_now, got]
	return got


## A shut door of ours between two places, or "".
func _door_between(a: Vector2, b: Vector2) -> String:
	if quick:
		if _known.x != doors.size() or _known.y != houses.size():
			_forget_squares()
		var c := (a / SQUARE).floor()
		var e := (b / SQUARE).floor()
		var key := Vector4i(int(c.x), int(c.y), int(e.x), int(e.y))
		var some = _doors_on.get(key)
		if some == null:
			some = _doors_from(c, e)
			if _doors_on.size() > 20000:
				_doors_on = {}
			_doors_on[key] = some
		for d in some:
			if not d[1].open and Geometry2D.segment_intersects_segment(a, b, d[1].from, d[1].to) != null:
				return d[0]
		return ""
	for id in doors:
		var d: Dictionary = doors[id]
		if not d.open and Geometry2D.segment_intersects_segment(a, b, d.from, d.to) != null:
			return id
	return ""


## Every line from one square to the other stays within half their diagonal of the one between their middles.
func _doors_from(c: Vector2, e: Vector2) -> Array:
	var from := (c + Vector2(0.5, 0.5)) * SQUARE
	var to := (e + Vector2(0.5, 0.5)) * SQUARE
	var out := []
	for id in doors:
		var d: Dictionary = doors[id]
		var p := Geometry2D.get_closest_points_between_segments(from, to, d.from, d.to)
		if p[0].distance_to(p[1]) <= SQUARE * 0.7072 + 0.1:
			out.append([id, d])
	return out


func _forget_squares() -> void:
	_doors_on = {}
	_houses_on = {}
	_known = Vector2i(doors.size(), houses.size())


func _is_blocked(a: Vector2, b: Vector2, high: float, by := WALLS) -> bool:
	if quick:
		if _ray == null:
			_ray = PhysicsRayQueryParameters3D.new()
			_ray.hit_from_inside = false
		_ray.from = ground(a, high)
		_ray.to = ground(b, high)
		_ray.collision_mask = by
		return not game.get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()
	var ask := PhysicsRayQueryParameters3D.create(ground(a, high), ground(b, high), by)
	ask.hit_from_inside = false
	return not game.get_world_3d().direct_space_state.intersect_ray(ask).is_empty()


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
