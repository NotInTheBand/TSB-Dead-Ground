extends RefCounted
## A host and up to three friends in one program, with real packets between them over made-up lines. A tool for the tests.
##   setup(kit, scene, roles, seed, line)     line: {"delay", "jitter", "loss"}
##   pass_time(seconds, each)      add(name, role, line, seed): somebody more, also in the middle of a match. `who`: as whom, "" somebody new

var kit
var host
var guests: Array = []
var there: Array = []		# lines to the host
var back: Array = []		# lines to the guests
var grounds: Array = []
var w						# the host's world
var scene := {}
var town := false			# with people and cars
var parts := {}				# all that the scene asks for (rules/guests.gd), if `whole`
var whole := false


func setup(kit_, scene_: Dictionary, roles: Array, seed_ := 1, line := {}) -> bool:
	kit = kit_
	scene = scene_
	host = kit.lib.of("together/host").new()
	host.setup(kit.lib, "Host", roles[0], mark_at("host"))
	host.send = func(to, bytes, sure): back[to].send(bytes, sure)
	for i in range(1, roles.size()):
		add("Friend %d" % i, roles[i], line, seed_ + i)
	pass_time(1.5)
	for g in guests:
		g.seat(g._role, true)
	pass_time(1.0)
	if not host.all_ready() or host.seats.size() != roles.size():
		return false
	w = make(scene, host.players(), seed_)
	host.begin(w, scene.id)
	pass_time(1.0)
	return true


func add(name_: String, role: String, line: Dictionary, seed_: int, who := "") -> int:
	var n := guests.size()
	var g = kit.lib.of("together/guest").new()
	g.setup(kit.lib, name_, role, mark_at(who if who != "" else str(n)))
	for all in [there, back]:
		var l = load("res://dev/tests/line.gd").new()
		l.delay = line.get("delay", 0.0)
		l.jitter = line.get("jitter", 0.0)
		l.loss = line.get("loss", 0.0)
		l.rng.seed = seed_ * 7 + all.size()
		all.append(l)
	g.send = there[n].send
	guests.append(g)
	grounds.append(null)
	g.begins.connect(func(_id, _players):
		var body = kit.lib.of("body_yard/ground").new()
		body.setup(scene)
		grounds[n] = body
		g.ground = body
		g.loaded(scene))
	g.made_up = [scene.id]
	g.hello()
	return n


## Whose computer is off or whose cable is out: nothing gets through any more.
func cut(n: int) -> void:
	there[n].cut = true
	back[n].cut = true


## The guest who plays this person now.
func guest_of(id: String):
	for g in guests:
		if g.me == id and g.stage == "match" and host.seats.any(func(s): return s.id == id):
			return g
	return null


func mark_at(who: String) -> String:
	return "user://tries/group_%s/mark" % who


func make(place: Dictionary, players: Array, seed_: int):
	var body = kit.lib.of("body_yard/ground").new()
	if town or whole:
		body.wheels = kit.lib.of("body_yard/wheels")
	body.setup(place)
	var world = kit.lib.of("rules/world").new()
	world.setup(kit.lib, body, place, players, seed_)
	if whole:
		kit.lib.of("rules/guests").close(parts)
		parts = kit.lib.of("rules/guests").add(world, seed_)
	elif town:
		kit.lib.of("rules/town").new().setup(world, seed_)
	return world


func step() -> void:
	for n in guests.size():
		for b in there[n].take(0.05):
			host.came(n, b)
	if w != null and host.running:
		w.body.tick(0.05)
		w.tick(0.05)
	host.tick(0.05)
	for n in guests.size():
		for b in back[n].take(0.05):
			guests[n].came(b)
		if grounds[n] != null:
			grounds[n].tick(0.05)
		guests[n].tick(0.05)


func pass_time(seconds: float, each := Callable()) -> void:
	for k in roundi(seconds / 0.05):
		step()
		if each.is_valid():
			each.call()


func until(seconds: float, what: Callable) -> float:
	for k in roundi(seconds / 0.05):
		if what.call():
			return k * 0.05
		step()
	return INF


## The functions handed over hold on to everything otherwise.
func let_go() -> void:
	if host == null:
		return
	kit.lib.of("rules/guests").close(parts)
	host.send = Callable()
	host.drop = Callable()
	for n in guests.size():
		guests[n].send = Callable()
		for c in guests[n].begins.get_connections():
			guests[n].begins.disconnect(c.callable)
		back[n].listen = Callable()
	guests = []
	host = null
