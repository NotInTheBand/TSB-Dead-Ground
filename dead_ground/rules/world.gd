extends RefCounted
## Everything that is true in a scene, and in which order it happens. docs/BODY.md says how to use it.
## All that can change lies in `s`, as plain data, so that a safe place can keep a copy and put it back. The parts beside
## this file hold nothing themselves: they are functions that get this world handed over.

const FLASH_SEEN := 90.0		# metres from which a shot in the open is a flash in the dark

var lib
var body
var scene := {}
var words := {}
var numbers := {}
var things_data := {}
var weapons := {}
var roles := {}
var kinds := {}
var players: Array = []
var rng := RandomNumberGenerator.new()

var hero
var sight
var noise
var infected
var fight
var things
var purse
var loot
var trade
var pack
var boots
var vest
var doors
var course
var safe
var tide
var snow
var liar
var coming
var light
var places                 # rules/places.gd, only for a scene with a "land"

var level: String:          # "easy" | "normal" | "hard". Lies in `s`, so that it is saved and can change in a match
	get:
		return s.level if s.get("level") in LEVELS else "hard"
const SLOW := 5             # every how many ticks somebody thinks. Whoever only stands or walks somewhere needs no more than that at all
const LEVELS := ["easy", "normal", "hard"]

var s := {}
var saved := {}             # `s` as it was at the last stove
var over := {}
var count := {}             # what the last page tells. Stays when a stretch begins again
var guests: Array = []      # further parts, such as people and traffic. See "Further parts" in docs/BODY.md
var time := 0.0
var turn := 0               # which tick this is

var now = null              # infected.gd, "Now": only while the infected take their turn
var up: Array = []          # who of them was awake when somebody last counted, for infected.may_wake
var full_at := Vector3i(-1, 0, 0)      # [turn, acts, how many]: the moment in which that was too many
var acts := 0               # how often somebody was told to move otherwise
var insides := {}           # who of them -> [where that was asked, in which house that is]. Emptied when houses come or go

var _near := {}             # "infected" | "prey" -> [near.gd, turn, how many, whose `s`]
var _news := {}             # player -> events
var _all_tracks := {}       # who has to be told all tracks they know once more, because their screen begins anew
var _acts := {}             # who does which movement, so that the body hears only of changes


func setup(lib_, body_, scene_: Dictionary, players_: Array, seed_: int, level_ := "hard") -> void:
	lib = lib_
	body = body_
	scene = scene_
	players = players_
	rng.seed = seed_
	numbers = lib.json("data/numbers")
	things_data = lib.json("data/things")
	weapons = lib.json("data/weapons")
	roles = lib.json("data/roles")
	kinds = lib.json("data/infected")
	words = lib.json("data/scenes/%s.words" % scene.id)
	if not words.has("talks"):
		words.talks = {}
	hero = lib.of("rules/hero")
	sight = lib.of("rules/sight")
	noise = lib.of("rules/noise")
	infected = lib.of("rules/infected")
	fight = lib.of("rules/fight")
	things = lib.of("rules/things")
	purse = lib.of("rules/purse")
	loot = lib.of("rules/loot")
	trade = lib.of("rules/trade")
	pack = lib.of("rules/pack")
	boots = lib.of("rules/boots")
	vest = lib.of("rules/vest")
	doors = lib.of("rules/doors")
	course = lib.of("rules/course")
	safe = lib.of("rules/safe")
	tide = lib.of("rules/tide")
	snow = lib.of("rules/snow")
	liar = lib.of("rules/liar")
	coming = lib.of("rules/coming")
	light = lib.of("rules/light")
	count = {"seconds": 0.0, "woken": 0, "shots": 0, "killed": 0, "ours": 0, "earned": 0, "earned_usd": 0, "hired": 0, "found": 0, "back": 0, "down": {}, "ups": {}}
	s = {"heroes": {}, "infected": {}, "boots": {}, "stock": {}, "next": 1, "level": level_, "ups": 0, "reached": Vector2(scene.start[0][0], scene.start[0][1]), "reached_name": "", "salt": posmod(seed_, 100003)}
	for p in players:
		_news[p.id] = []
		count.down[p.id] = 0
		count.ups[p.id] = 0
	things.setup(self)
	doors.setup(self)
	snow.setup(self)
	for i in players.size():
		hero.add(self, players[i], scene.start[i % scene.start.size()])
	for i in scene.get("infected", []):
		if int(i.get("players", 1)) <= players.size():
			infected.add(self, i)
	course.setup(self)
	tide.setup(self)
	if scene.has("land"):
		places = lib.of("rules/places").new()
		places.setup(self)
	for h in s.heroes.values():
		sight.look(self, h)
	safe.keep(self, "")


## Always 0.05 s. Whoever drives the rules calls body.tick(dt) just before.
func tick(dt: float) -> void:
	if not over.is_empty():
		return
	time += dt
	turn += 1
	count.seconds = time
	for h in s.heroes.values():
		h.at = body.where(h.id)
		h.facing = body.facing(h.id)
	if body.has_method("read"):
		body.read(s.infected)
	else:
		for i in s.infected.values():
			if i.state != "dead":
				i.at = body.where(i.id)
				i.facing = body.facing(i.id)
	if places:
		places.tick(self)
	noise.tick(self)
	for h in s.heroes.values():
		hero.tick(self, h, dt)
		boots.tick(self, h)
	var n := 0
	now = infected.now(self)
	var minds := kinds.keys().filter(func(k): return k is String and kinds[k] is Dictionary and kinds[k].has("mind"))
	if infected.spares():
		infected.tick_all(self, dt)
	for i in s.infected.values() if not infected.spares() else []:
		var state: String = i.state
		if state != "dead":
			var due: bool = (turn + n) % SLOW == 0
			var quick: bool = state == "hunt" or state == "grab" or state == "rising" or i.reel > 0.0 or minds.has(i.kind)
			if due or quick:
				infected.tick(self, i, dt if quick else dt * SLOW, due, dt * SLOW)
		n += 1
	now = null
	for g in guests:
		if g.has_method("tick"):
			g.tick(self, dt)
	coming.tick(self)
	doors.tick(self, dt)
	things.tick(self, dt)
	trade.tick(self)
	tide.tick(self, dt)
	snow.tick(self, dt)
	course.tick(self, dt)
	n = 0
	for h in s.heroes.values():
		if (turn + n) % 2 == 0:
			sight.look(self, h)
		n += 1
	safe.tick(self)


## Those of the infected within `far` metres, and some beyond. Filled once a tick: an older net would make a loaded game go on in another way.
func near_infected(at: Vector2, far: float) -> Array:
	var all = _near.get("infected")
	if all == null or all[1] != turn or all[2] != s.infected.size() or not is_same(all[3], s):
		var net = lib.of("rules/near").new()
		net.fill(s.infected.values(), 4.0)
		all = [net, turn, s.infected.size(), s]
		_near.infected = all
	return all[0].around(at, far)


## The same for whomever they go after, players left out: people, soldiers, cars, as [{"id", "at", "loud"}].
func near_prey(at: Vector2, far: float) -> Array:
	var all = _near.get("prey")
	if all == null or all[1] != turn or all[2] != guests.size() or not is_same(all[3], s):
		var list := []
		for g in guests:
			if g.has_method("prey"):
				list.append_array(g.prey(self))
		var net = lib.of("rules/near").new()
		net.fill(list, 28.0)
		all = [net, turn, guests.size(), s]
		_near.prey = all
	return all[0].around(at, far)


## Whether there is anybody at all for near_prey.
func has_prey() -> bool:
	near_prey(Vector2.ZERO, 0.0)
	return not _near.prey[0].is_empty()


func wish(player: String, what: Dictionary) -> String:
	if not over.is_empty():
		return "It is over"
	if not s.heroes.has(player):
		return "Nobody by that name"
	if what.get("do") is String and what.do == "level":
		return _change_level(player, str(what.get("to", "")))
	return hero.wish(self, s.heroes[player], _clean(what))


## Whoever was just told to walk begins now and not with the next step, so that a click is answered at once.
func at_once(player: String) -> void:
	if over.is_empty() and s.heroes.has(player):
		hero.set_off(self, s.heroes[player])


## The first of the players says how hard it is, at any time. The copy at the stove follows, or falling would bring the old level back.
func _change_level(player: String, to: String) -> String:
	if player != players[0].id:
		return "Whoever opened the match chooses that"
	if to not in LEVELS:
		return "There is no such level"
	s.level = to
	saved.level = to
	return ""


## What a number is at this level (`levels` in data/numbers.json). Never keep the answer: the level can change at any time.
func lv(what: String):
	return hero.lv(self, what)


## Wishes may come from another computer, so only the shapes that docs/BODY.md names get through.
func _clean(what: Dictionary) -> Dictionary:
	var out := {}
	for k in what:
		var v = what[k]
		if k == "at":
			if v is Vector2:
				v = [v.x, v.y]
			if v is Array and v.size() == 2 and (v[0] is float or v[0] is int) and (v[1] is float or v[1] is int) and is_finite(v[0]) and is_finite(v[1]):
				var size: Array = scene.size
				out.at = Vector2(clampf(v[0], size[0], size[2]), clampf(v[1], size[1], size[3]))
		elif k == "n":
			if v is int or v is float and is_finite(v):
				out.n = clampi(int(v), -1, 99)
		elif k == "into":
			if v is int or v is float and is_finite(v):
				out.into = clampi(int(v), -1, 99)
		elif k == "run":
			out.run = v is bool and v
		elif k == "keep":
			out.keep = v is bool and v
		elif (k is String or k is StringName) and (v is String or v is StringName):		# `w.who = x` makes a StringName
			out[str(k)] = str(v).left(200)
	return out


func view(player: String) -> Dictionary:
	return sight.view(self, s.heroes[player]) if s.heroes.has(player) else {}


func news(player: String) -> Array:
	var out: Array = _news.get(player, [])
	_news[player] = []
	return out


# ---------------------------------------------------------------- for the parts

func tell(player: String, what: Dictionary) -> void:
	if _news.has(player):
		_news[player].append(what)


func tell_all(what: Dictionary) -> void:
	for p in _news:
		_news[p].append(what)


## Money comes into somebody's purse, or goes out of it. False, and nothing changed, if it isn't there. Only they hear of it.
func money(h: Dictionary, kind: String, more: int, why: String, from := "") -> bool:
	if not purse.change(h.purse, kind, more, why, from.left(60), time):
		return false
	if more > 0 and why in ["job", "found"]:
		var what := "earned" if kind == "rub" else "earned_usd"
		count[what] = int(count.get(what, 0)) + more
	tell(h.id, {"kind": "money", "money": kind, "more": more, "why": why, "from": from.left(60)})
	return true


## For everybody who has this place in sight, and for `also`.
func tell_who_sees(at: Vector2, what: Dictionary, also := "") -> void:
	for h in s.heroes.values():
		if h.id == also or (h.state != "dead" and sight.is_in_sight(self, h, at)):
			tell(h.id, what)


## Somebody has fired. Whoever sees the shooter or whom it is meant for sees the shot itself. Whoever looks elsewhere, with
## nothing in between, still gets the flash. Only for the picture: noise and wounds are the business of whoever calls this.
func shot(by: String, from: Vector2, target: String, to: Vector2, hit: bool, burst := 1) -> void:
	if not hit:
		# past them and on. Not from the dice, or what is only to be looked at would change the match
		var n := hash([by, turn])
		to += (to - from).normalized().rotated(((n % 100) / 50.0 - 1.0) * 0.5) * (1.0 + (n / 100 % 100) / 40.0)
	var e := {"kind": "shot", "who": by, "from": plain(from), "to": plain(to), "hit": hit}
	if burst > 1:
		e.n = burst
	if s.heroes.has(target) or guests.any(func(g): return g.get("KIND") == "crew" and g.hired.m.has(target)):
		e.foe = true
	for h in s.heroes.values():
		if h.state == "dead" and h.id != by:
			continue
		if h.id == by or sight.is_in_sight(self, h, from) or sight.is_in_sight(self, h, to):
			tell(h.id, e)
		elif h.at.distance_to(from) < FLASH_SEEN and body.sees(h.at, from):
			tell(h.id, {"kind": "flash", "at": plain(from)})


func act(id: String, movement: String, seconds := 0.0) -> void:
	acts += 1
	if seconds > 0.0 or _acts.get(id, "") != movement:
		_acts[id] = movement
		body.act(id, movement, seconds)


func acting(id: String) -> String:
	return _acts.get(id, "stand")


func forget_acts() -> void:
	_acts = {}


func new_id(what: String) -> String:
	s.next += 1
	return "%s_%d" % [what, s.next]


## Heroes who can be caught or can act.
func on_their_feet() -> Array:
	return s.heroes.values().filter(func(h): return h.state == "up" or h.state == "grabbed")


func is_in(place, at: Vector2) -> bool:
	if place is String:
		place = scene.get("places", {}).get(place, {})
	if place.has("rect"):
		var r: Array = place.rect
		return at.x >= r[0] and at.y >= r[1] and at.x <= r[0] + r[2] and at.y <= r[1] + r[3]
	if place.has("at"):
		return at.distance_to(Vector2(place.at[0], place.at[1])) <= place.get("radius", 3.0)
	return false


func plain(at: Vector2) -> Array:
	return [snappedf(at.x, 0.01), snappedf(at.y, 0.01)]


static func from_plain(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
