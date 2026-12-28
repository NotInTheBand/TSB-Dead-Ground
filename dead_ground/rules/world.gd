extends RefCounted
## Everything that is true in a scene, and in which order it happens. docs/BODY.md says how to use it.
## All that can change lies in `s`, as plain data, so that a safe place can keep a copy and put it back. The parts beside
## this file hold nothing themselves: they are functions that get this world handed over.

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
var doors
var course
var safe
var tide
var snow

var s := {}
var scene_is := ""          # a print of the scene, so that a save finds out whether it was changed since
var saved := {}             # `s` as it was at the last stove
var over := {}
var count := {}             # what the last page tells. Stays when a stretch begins again
var guests: Array = []      # further parts, such as people and traffic. See "Further parts" in docs/BODY.md
var time := 0.0
var away := {}              # players whose computer isn't there. Not in `s`: it has nothing to do with the match that is kept
var turn := 0               # which tick this is

var _news := {}             # player -> events
var _all_tracks := {}       # who has to be told all tracks they know once more, because their screen begins anew
var _acts := {}             # who does which movement, so that the body hears only of changes


func setup(lib_, body_, scene_: Dictionary, players_: Array, seed_: int) -> void:
	lib = lib_
	body = body_
	scene = scene_
	scene_is = lib.of("rules/saving").print_of(scene)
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
	doors = lib.of("rules/doors")
	course = lib.of("rules/course")
	safe = lib.of("rules/safe")
	tide = lib.of("rules/tide")
	snow = lib.of("rules/snow")
	count = {"seconds": 0.0, "woken": 0, "shots": 0, "killed": 0, "found": 0, "back": 0, "down": {}, "ups": {}}
	s = {"heroes": {}, "infected": {}, "next": 1}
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
	for h in s.heroes.values():
		sight.look(self, h)
	safe.keep(self, "")


## The match as it is now, for JSON. Any moment between two ticks will do, also in a fight.
func save() -> Dictionary:
	return lib.of("rules/saving").save(self)


## Instead of `setup`: goes on where save() was called, with `body` fresh from its own setup. Gives "" or a sentence why
## it can't. `players` as in `setup`, with the same ids; without them the names stay empty.
func setup_saved(lib_, body_, scene_: Dictionary, from: Dictionary, players_ := []) -> String:
	var saving: GDScript = lib_.of("rules/saving")
	var no: String = saving.why_not(from, scene_)
	if no != "":
		return no
	var got: Dictionary = saving.open(from)
	if got.is_empty() or not got.get("s") is Dictionary or not got.s.get("heroes") is Dictionary or got.s.heroes.is_empty():
		return "This saved match is damaged."
	var who := []
	for h in got.s.heroes.values():
		if not h is Dictionary or not h.get("id") is String or not h.get("role") is String:
			return "This saved match is damaged."
		var called := players_.filter(func(p): return p.id == h.id)
		if called.is_empty() and not players_.is_empty():
			return "Another number of players was in this match."
		who.append({"id": h.id, "role": h.role, "name": called[0].get("name", "") if called.size() else ""})
	if players_.size() > who.size():
		return "Another number of players was in this match."
	setup(lib_, body_, scene_, who, 0)
	return saving.load_into(self, got)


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
	for i in s.infected.values():
		if i.state != "dead":
			i.at = body.where(i.id)
			i.facing = body.facing(i.id)
	for h in s.heroes.values():
		hero.tick(self, h, dt)
	var n := 0
	for i in s.infected.values():
		if i.state != "dead":
			infected.tick(self, i, dt, (turn + n) % 5 == 0)
		n += 1
	for g in guests:
		if g.has_method("tick"):
			g.tick(self, dt)
	doors.tick(self, dt)
	things.tick(self, dt)
	tide.tick(self, dt)
	snow.tick(self, dt)
	course.tick(self, dt)
	n = 0
	for h in s.heroes.values():
		if (turn + n) % 2 == 0:
			sight.look(self, h)
		n += 1
	safe.tick(self)


func wish(player: String, what: Dictionary) -> String:
	if not over.is_empty():
		return "It is over"
	if not s.heroes.has(player):
		return "Nobody by that name"
	return hero.wish(self, s.heroes[player], _clean(what))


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
		elif k == "run":
			out.run = v is bool and v
		elif k is String and (v is String or v is StringName):
			out[k] = str(v).left(200)
	return out


## Somebody's line is gone. Their person sits it out: nobody goes for them, nobody has to wait for them, and they come along to
## every stove that the others reach.
func set_away(player: String, yes: bool) -> void:
	if not s.heroes.has(player):
		return
	if not yes:
		away.erase(player)
		return
	away[player] = true
	var h: Dictionary = s.heroes[player]
	if h.state == "up" or h.state == "grabbed":
		if h.state == "grabbed":
			fight.let_go(self, h)
			h.state = "up"
		hero.wish(self, h, {"do": "hold"})
	h.look = null


func view(player: String) -> Dictionary:
	return sight.view(self, s.heroes[player])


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


## For everybody who has this place in sight, and for `also`.
func tell_who_sees(at: Vector2, what: Dictionary, also := "") -> void:
	for h in s.heroes.values():
		if h.id == also or (h.state != "dead" and sight.is_in_sight(self, h, at)):
			tell(h.id, what)


func act(id: String, movement: String, seconds := 0.0) -> void:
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
