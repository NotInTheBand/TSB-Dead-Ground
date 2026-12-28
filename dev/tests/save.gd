extends SceneTree
## Saving in the middle: a match is saved at random moments, sent through JSON as text, loaded into a new world, and both
## are played on with the same wishes. They have to stay the same in every tick, to the last digit.
##   godot --headless --path . --script dev/tests/save.gd [-- seeds=1 only=square]

const ON := 30.0            # seconds that both go on side by side

var kit = load("res://dev/tests/kit.gd").new()
var rng := RandomNumberGenerator.new()


## What a test player talks to: the match, and every loaded one beside it.
class Both:
	var w
	var beside: Array = []      # {"w", "from", "until"}
	var other := ""

	func view(id: String) -> Dictionary:
		return w.view(id)

	func news(id: String) -> Array:
		return w.news(id)

	func wish(id: String, what: Dictionary) -> String:
		var no: String = w.wish(id, what)
		for b in beside:
			if b.w.wish(id, what) != no and other == "":
				other = "%s got another answer to %s" % [id, what]
		return no


func _init() -> void:
	var seeds := 1
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seeds="):
			seeds = int(a.get_slice("=", 1))
		elif a.begins_with("only="):
			only = a.get_slice("=", 1)
	rng.seed = 7
	for s in seeds:
		if only != "square":
			_street(s + 1, ["driver"], "loud")
			_street(s + 1, ["medic", "scout"], "greedy")
		if only != "street":
			_square(s + 1)
	_back_at_the_stove()
	_damaged()
	_other_body()
	_shade()
	kit.done(self)


func _through_text(saved: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(saved))


func _new_body(scene: Dictionary):
	var body = kit.lib.of("body_yard/ground").new()
	body.wheels = kit.lib.of("body_yard/wheels")
	body.setup(scene)
	return body


func _again(w, scene: Dictionary) -> Array:
	var saved := _through_text(w.save())
	var o = kit.lib.of("rules/world").new()
	return [o, o.setup_saved(kit.lib, _new_body(scene), scene.duplicate(true), saved, w.players)]


## Everything there is, as one number. `whole` false: without what only people and drivers think, which takes long to gather.
func _all(w, whole := true) -> int:
	var out := [w.s, w.saved, w.over, w.count, w.time, w.turn, w.rng.state, w._acts, w.body._root, w.body._full]
	for b in w.body.bodies.values():
		out.append(w.body._fields(b))
		if b.wheels:
			out.append(w.body._fields(b.wheels))
	for g in w.guests:
		if whole:
			out.append(g.save())
		out.append(g.people._dice.state)
		out.append(g.traffic._dice.state)
	return hash(var_to_bytes(out))


func _where_they_differ(a, b, at := "") -> String:
	if typeof(a) != typeof(b):
		return "%s: %s, %s" % [at, a, b]
	if a is Dictionary:
		if a.keys() != b.keys():
			return "%s has other keys" % at
		for k in a:
			var no := _where_they_differ(a[k], b[k], "%s.%s" % [at, k])
			if no != "":
				return no
	elif a is Array:
		if a.size() != b.size():
			return "%s is longer" % at
		for k in a.size():
			var no := _where_they_differ(a[k], b[k], "%s[%d]" % [at, k])
			if no != "":
				return no
	elif a != b:
		return "%s: %s, %s" % [at, a, b]
	return ""


func _differ(a, b) -> String:
	var no := _where_they_differ(a.s, b.s, "s")
	for g in a.guests.size():
		if no == "":
			no = _where_they_differ(a.guests[g].save(), b.guests[g].save(), "town")
	if no == "":
		no = _where_they_differ(_bodies(a), _bodies(b), "body")
	if no == "":
		no = _where_they_differ(a._acts, b._acts, "acts")
	if no == "":
		var parts := [a, b].map(func(w): return {"s": w.s, "saved": w.saved, "over": w.over, "count": w.count, "time": w.time, "turn": w.turn, "dice": w.rng.state, "acts": w._acts, "town": w.guests.map(func(g): return g.save()), "body": _bodies(w)})
		no = _bytes_differ(parts[0], parts[1], "")
	return no if no != "" else "something else"


## The same values, but of another kind, such as 0.0 and -0.0.
func _bytes_differ(a, b, at: String) -> String:
	if var_to_bytes(a) == var_to_bytes(b):
		return ""
	if a is Dictionary or a is Array:
		for k in (a.keys() if a is Dictionary else range(a.size())):
			var no := _bytes_differ(a[k], b[k], "%s.%s" % [at, k])
			if no != "":
				return no
	return "%s: %s, %s, not of the same kind" % [at, str(a).left(200), str(b).left(200)]


func _bodies(w) -> Dictionary:
	var out := {"cells": Array(w.body._full), "pieces": Array(w.body._root)}
	for b in w.body.bodies.values():
		out[b.id] = w.body._fields(b)
		out[b.id].wheels = w.body._fields(b.wheels) if b.wheels else {}
	return out


## Plays with `both`, loads at some moments, and compares. `each` runs every fifth of a second.
func _play(called: String, both: Both, scene: Dictionary, minutes: float, saves: int, each: Callable) -> void:
	var w = both.w
	var when := []
	for k in saves:
		when.append(int(rng.randf_range(2.0, minutes * 60.0 - 5.0) * 20))
	var bad := ""
	var loads := 0
	var compared := 0
	var most := 0
	var long := 0
	var busy := {}
	for k in int(minutes * 1200):
		if k in when:
			var before := _all(w)
			var t := Time.get_ticks_usec()
			var saved: Dictionary = w.save()
			most = maxi(most, Time.get_ticks_usec() - t)
			long = maxi(long, JSON.stringify(saved).length())
			if _all(w) != before:
				bad = "saving changed something: "
			var got := _again(w, scene)
			if got[1] != "":
				bad = got[1]
			else:
				loads += 1
				both.beside.append({"w": got[0], "until": k + int(ON * 20)})
				if _all(got[0]) != before:
					bad += "not the same after loading: " + _differ(w, got[0])
			for h in w.s.heroes.values():
				busy["in a car" if h.get("car", "") != "" else "down" if h.state == "down" else h.want.get("kind", "stands")] = true
			for i in w.s.infected.values():
				busy[i.state] = true
		w.body.tick(0.05)
		w.tick(0.05)
		if not both.beside.is_empty():
			var whole: bool = k % 40 == 0
			var now := _all(w, whole)
			for b in both.beside:
				b.w.body.tick(0.05)
				b.w.tick(0.05)
				compared += 1
				if _all(b.w, whole) != now and bad == "":
					bad = "%.2f s after loading at %.1f s: %s" % [ON - (b.until - k) / 20.0, b.until / 20.0 - ON, _differ(w, b.w)]
			both.beside = both.beside.filter(func(b): return b.until > k)
		if w.turn % 4 == 0:
			each.call()
		if bad != "" or not w.over.is_empty():
			break
	if both.other != "" and bad == "":
		bad = both.other
	kit.ok("%s: loaded %d times, the same in %d ticks. %s" % [called, loads, compared, bad], bad == "" and loads > 0)
	print("%s: %d loads, %d ticks compared, saving took %.1f ms at most, %d KB, meanwhile: %s" % [called, loads, compared, most / 1000.0, long / 1024, ", ".join(busy.keys())])


func _street(seed_: int, roles: Array, habit: String) -> void:
	var scene: Dictionary = kit.street()
	var both := Both.new()
	both.w = kit.world(scene, roles, seed_)
	var bots := []
	for k in roles.size():
		var b = load("res://dev/tests/bot.gd").new()
		b.setup(kit.lib, "p%d" % (k + 1), habit if k == 0 else "follower", seed_ * 10 + k, both.w.body.sees, "" if k == 0 else "p1")
		bots.append(b)
	_play("street, %d, %s" % [roles.size(), habit], both, scene, 7.0, 7, func():
		for b in bots:
			b.think(both))


## People, traffic, an outbreak, and two players, one of whom takes a car.
func _square(seed_: int) -> void:
	var scene: Dictionary = kit.lib.json("data/scenes/square_try")
	scene.start = [[8, -18, 3.14], [8, -20, 3.14], [8, -22, 3.14], [8, -24, 3.14]]
	var both := Both.new()
	var players := [{"id": "p1", "name": "One", "role": "driver"}, {"id": "p2", "name": "Two", "role": "medic"}]
	both.w = kit.lib.of("rules/world").new()
	both.w.setup(kit.lib, _new_body(scene), scene, players, seed_)
	kit.lib.of("rules/town").new().setup(both.w, seed_)
	var w = both.w
	# the outbreak begins by the scene's course, so that a loaded match has it as well
	var step := [0]
	_play("square with people and cars", both, scene, 3.0, 6, func():
		step[0] += 1
		var n: int = step[0]
		if n == 60:
			for m in [w] + both.beside.map(func(b): return b.w):
				m.infected.add(m, {"id": "first", "kind": "stander", "at": [20, -22], "facing": 0.0})
				m.infected.wake(m, m.s.infected.first)
		if n % 3 == 0 and n > 5:
			both.wish("p1", {"do": "use", "target": "beige_car", "how": "drive"}) if n < 200 else both.wish("p1", {"do": "go", "at": [rng.randf_range(-30, 30), rng.randf_range(-50, 40)]})
			if n % 15 == 0:
				both.wish("p2", {"do": "go", "at": [rng.randf_range(-40, 40), rng.randf_range(-50, 40)], "run": rng.randf() < 0.5}))


## The copy from the last stove is part of it: whoever falls after loading begins there again.
func _back_at_the_stove() -> void:
	var scene: Dictionary = kit.street()
	var w = kit.world(scene, ["driver"], 3)
	kit.run(w, 3.0)
	w.safe.keep(w, "")
	kit.run(w, 2.0)
	var got := _again(w, scene)
	var o = got[0]
	kit.ok("loads: " + got[1], got[1] == "")
	kit.ok("the name is there again, and not in the save", o.s.heroes.p1.name == "Player 1" and not JSON.stringify(w.save()).contains("Player 1"))
	for m in [w, o]:
		m.safe.back(m)
		kit.run(m, 5.0)
	kit.ok("back at the stove both are the same", _all(w) == _all(o))
	kit.ok("the print beside it can be read", w.save().scene == "cooper_street" and w.save().players[0].role == "driver")


func _damaged() -> void:
	var scene: Dictionary = kit.street()
	var w = kit.world(scene, ["driver", "medic"], 3)
	kit.run(w, 3.0)
	var good := _through_text(w.save())
	var said := {}
	var open: Dictionary = kit.lib.of("rules/saving").open(good)
	var tries := [["nothing", {}], ["a newer version", good.merged({"version": 99}, true)], ["an older version", good.merged({"version": 0}, true)], ["text as version", good.merged({"version": "1"}, true)], ["another scene", good.merged({"scene": "field"}, true)],
		["a changed scene", good.merged({"scene_is": "x"}, true)], ["half of it", good.merged({"state": good.state.left(good.state.length() / 2)}, true)], ["a wrong length", good.merged({"long": 1e9}, true)],
		["a huge length", good.merged({"long": 1e300}, true)], ["no state", good.merged({"state": 5}, true)]]
	for how in [["no dice", func(d): d.erase("dice")], ["no heroes", func(d): d.s.heroes = {}], ["one hero", func(d): d.s.heroes.erase("p2")], ["hero without a bag", func(d): d.s.heroes.p1.erase("bag")],
			["an unknown weapon", func(d): d.s.heroes.p1.weapon = {"id": "tank"}], ["an unknown role", func(d): d.s.heroes.p1.role = "x"], ["an unknown thing", func(d): d.s.heroes.p1.bag[5] = {"thing": "x", "count": 1}],
			["a place that is none", func(d): d.s.heroes.p1.at = Vector2(NAN, 0)], ["an unknown infected", func(d): d.s.infected.values()[0].kind = "x"], ["text for health", func(d): d.s.infected.values()[0].health = "much"],
			["a script of its own", func(d): d.guests = {"../../evil": {}}], ["a door too many", func(d): d.s.doors.more = {}], ["a way that ends early", func(d): d.body.bodies[0].going = true; d.body.bodies[0].step = 9],
			["the copy damaged", func(d): d.saved = {}]]:
		var d: Dictionary = open.duplicate(true)
		how[1].call(d)
		tries.append([how[0], _packed(good, d)])
	for t in tries:
		var o = kit.lib.of("rules/world").new()
		var no: String = o.setup_saved(kit.lib, _new_body(scene), scene, t[1], [])
		said[no] = true
		kit.ok("refuses %s" % t[0], no != "")
	kit.ok("another number of players is refused", kit.lib.of("rules/world").new().setup_saved(kit.lib, _new_body(scene), scene, good, [w.players[0]]) != "")
	print("why not: ", said.keys())


func _packed(good: Dictionary, d: Dictionary) -> Dictionary:
	var raw := var_to_bytes(d)
	return good.merged({"long": raw.size(), "sum": kit.lib.of("rules/saving")._sum(raw), "state": Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_DEFLATE))}, true)


## A body that has no save of its own, as in a battle: they stand where they were and go on from there.
func _other_body() -> void:
	var scene: Dictionary = kit.lib.json("data/scenes/square_try")
	var w = kit.lib.of("rules/world").new()
	w.setup(kit.lib, _new_body(scene), scene, [{"id": "p1", "name": "One", "role": "driver"}], 2)
	kit.lib.of("rules/town").new().setup(w, 2)
	w.wish("p1", {"do": "go", "at": [w.s.heroes.p1.at.x + 9, w.s.heroes.p1.at.y]})
	kit.run(w, 2.0)
	var open: Dictionary = kit.lib.of("rules/saving").open(w.save())
	open.body = null
	var o = kit.lib.of("rules/world").new()
	var no: String = o.setup_saved(kit.lib, _new_body(scene), scene, _packed(w.save(), open), w.players)
	kit.ok("without the body's own part: %s" % no, no == "" and o.s.heroes.p1.at.distance_to(o.body.where("p1")) < 0.01)
	kit.ok("everybody is there (%d, %d)" % [o.body.bodies.size(), w.body.bodies.size()], o.body.bodies.size() == w.body.bodies.size())
	kit.run(w, 6.0)
	kit.run(o, 6.0)
	kit.ok("the player gets there all the same (%.1f m apart)" % w.s.heroes.p1.at.distance_to(o.s.heroes.p1.at), w.s.heroes.p1.at.distance_to(o.s.heroes.p1.at) < 1.0)


func _shade() -> void:
	var w = kit.world(kit.field({"infected": [{"id": "a", "kind": "stander", "at": [6, 0], "facing": 0.0}]}), ["driver"], 1)
	var m = kit.lib.of("rules/memory").new()
	kit.run(w, 1.0)
	m.keep(w.view("p1"), w.body.sees)
	w.s.heroes.p1.facing += PI
	var o = kit.lib.of("rules/memory").new()
	o.load(_through_text(m.save()))
	kit.ok("what a screen remembers comes along (%d)" % o._kept.size(), o._kept.size() > 0 and JSON.stringify(o.save()) == JSON.stringify(m.save()))
