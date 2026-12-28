extends RefCounted
## What the tries for people and cars share: a town with a stand-in for the rest of the rules. Its infected know only
## how to go for whoever is nearest and loudest, hold them, and wander.

var lib
var scene := {}
var body
var people
var traffic
var time := 0.0
var infected := {}               # id -> {at, up, wild, prey, until, held, look, limps}
var heroes: Array = []
var noises := {}
var said: Array = []
var risen: Array = []
var thrown := 0
var dragged: Array = []
var bars := {}
var spent := 0.0                 # seconds in the rules alone
var worst := 0.0
var _dice := RandomNumberGenerator.new()


func setup(scene_: Dictionary, seed_: int, body_ = null, kept := {}) -> void:
	lib = load("res://dead_ground/lib.gd").new()
	scene = scene_
	_dice.seed = seed_
	if body_:
		body = body_
	else:
		body = lib.of("body_yard/ground").new()
		body.wheels = lib.of("body_yard/wheels")
	body.setup(scene)
	var parts := {
		"body": body,
		"noise": _noise,
		"infected": func(): return infected,
		"heroes": func(): return heroes,
		"rise": _rise,
		"say": func(e): said.append(e),
		"struck": _struck,
		"dragged": func(who, car, by): dragged.append([who, car, by]),
		"bar": func(door, on, _by): bars[door] = on,
	}
	people = lib.of("rules/people").new()
	people.setup(lib, parts, scene, seed_, kept)
	traffic = lib.of("rules/traffic").new()
	traffic.setup(lib, parts, scene, seed_)


static func read(n: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://dead_ground/data/scenes/%s.json" % n))


## An empty place with a crossroads, for one rule at a time.
static func bare(more := {}) -> Dictionary:
	var s := read("square_try")
	s.people = []
	s.cars = []
	s.infected = []
	s.town.keep = 0
	s.roads.moving = 0
	s.roads.lines = []
	s.merge(more, true)
	return s


func add(id: String, at: Vector2, to := Vector2.INF) -> void:
	infected[id] = {"at": at, "up": true, "wild": false, "prey": "", "until": 0.0, "looks": 0.0, "to": to, "limps": false}
	body.put(id, "infected", at, 0.0, {})


func _rise(e: Dictionary) -> void:
	risen.append(e.id)
	add(e.id, e.at)
	infected[e.id].limps = e.limps


func _noise(kind: String, at: Vector2, loud: float, by: String) -> void:
	noises[kind] = noises.get(kind, 0) + 1
	people.heard(kind, at, loud, by)
	for id in infected:
		var i: Dictionary = infected[id]
		if i.prey == "" and i.at.distance_to(at) < loud and kind != "engine":
			i.to = at
			i.until = 0.0


func _struck(id: String, speed: float, way: Vector2) -> void:
	thrown += 1
	body.shove(id, way * speed * 0.2)
	infected[id].up = speed < 9.0
	infected[id].until = time + 4.0
	body.stop(id)


func tick(dt := 0.05) -> void:
	time += dt
	body.tick(dt)
	_minds(dt)
	var t := Time.get_ticks_usec()
	people.tick(dt)
	traffic.tick(dt)
	var took := (Time.get_ticks_usec() - t) / 1000000.0
	spent += took
	worst = maxf(worst, took)


func _minds(_dt: float) -> void:
	var prey := {}
	for id in infected:
		var i: Dictionary = infected[id]
		i.at = body.where(id)
		if not i.up:
			continue
		if i.prey != "" and people.by_id.has(i.prey) and people.by_id[i.prey].state == "held":
			continue
		if time < i.until:
			continue
		if time >= i.looks:
			i.looks = time + 0.5
			if prey.is_empty():
				prey = people.prey()
				prey.merge(traffic.prey())
				for h in heroes:
					prey[h.id] = {"at": h.at, "loud": h.get("loud", 4.0), "kind": "hero"}
			i.prey = people.choose(i.at, prey, i.prey, 14.0)
			i.wild = false
			if i.prey != "":
				body.go(id, prey[i.prey].at, 1.6 if i.limps else 2.6)
			elif i.to != Vector2.INF:
				body.go(id, i.to, 1.1)
				if i.at.distance_to(i.to) < 2.0:
					i.to = Vector2.INF
			elif not body.is_going(id):
				body.go(id, i.at + Vector2.from_angle(_dice.randf() * TAU) * 6.0, 0.9)
		if i.prey != "" and people.by_id.has(i.prey):
			if i.at.distance_to(people.by_id[i.prey].at) < 1.0 and people.grab(i.prey, id):
				body.stop(id)
				i.until = time + 0.5
				i.wild = true


func until(seconds: float, what: Callable) -> float:
	for n in int(seconds * 20.0):
		if what.call():
			return n * 0.05
		tick()
	return INF


func run(seconds: float, each := Callable()) -> void:
	for n in int(seconds * 20.0):
		tick()
		if each.is_valid():
			each.call()


## Everything that can be told apart, to compare two runs.
func print_of() -> String:
	var out := ""
	for p in people.all:
		out += "%s %s %.3f %.3f %.2f|" % [p.id, p.state, p.at.x, p.at.y, p.fear]
	for c in traffic.all:
		out += "%s %s %.3f %.3f|" % [c.id, c.mode, c.at.x, c.at.y]
	return out.md5_text()


## Pairs of cars whose boxes lie in each other by more than `most` metres.
func inside_each_other(most := 0.12) -> Array:
	var out := []
	for i in traffic.all.size():
		for k in range(i + 1, traffic.all.size()):
			var a = traffic.all[i]
			var b = traffic.all[k]
			if a.at.distance_to(b.at) < a.half + b.half and _deep(a, b) > most:
				out.append([a.id, b.id, snappedf(_deep(a, b), 0.01)])
	return out


func _deep(a, b) -> float:
	var least := INF
	for axis: Vector2 in [a.nose, a.nose.orthogonal(), b.nose, b.nose.orthogonal()]:
		var ra: float = a.half * absf(a.nose.dot(axis)) + a.wide * absf(a.nose.cross(axis))
		var rb: float = b.half * absf(b.nose.dot(axis)) + b.wide * absf(b.nose.cross(axis))
		least = minf(least, ra + rb - absf((b.at - a.at).dot(axis)))
	return least
