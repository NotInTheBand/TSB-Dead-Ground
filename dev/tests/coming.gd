extends SceneTree
## Players who go and come: in the middle of a match, and between a save and going on with it.

var kit
var keeping
var coming
var plays


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	keeping = kit.lib.of("rules/keeping")
	coming = kit.lib.of("rules/coming")
	plays = load("res://dev/tests/plays.gd").new()
	var only := OS.get_cmdline_user_args()
	for t in [_seats, _marks, _go_and_come, _held_and_dragged, _drives, _a_stove_before, _from_a_save, _crew, _at_random]:
		if only.is_empty() or t.get_method() in only:
			t.call()
	kit.done(self)


func _who(ids: Array) -> Array:
	var roles := {"p1": "driver", "p2": "medic", "p3": "scout", "p4": "signaller"}
	return ids.map(func(id): return {"id": id, "name": "Now " + id, "role": roles.get(id, "driver")})


func _mark(n: int) -> String:
	return ("player %d" % n).sha256_text().left(32)


func _seats() -> void:
	var s = kit.lib.of("together/seats").new()
	kit.ok("the host sits first", s.enter(_mark(1), "scout", true) == {"seat": "p1", "role": "scout", "how": "new"})
	kit.ok("a wish that is taken gives another role", s.enter(_mark(2), "scout") == {"seat": "p2", "role": "driver", "how": "new"})
	s.enter(_mark(3))
	s.enter(_mark(4))
	kit.ok("four, each another role", s.players().map(func(p): return p.role).size() == 4 and s.here == ["p1", "p2", "p3", "p4"])
	kit.ok("a fifth hears why not", s.enter(_mark(5)).has("no") and not s.known.has("p5"))
	kit.ok("somebody goes", s.leave(_mark(2)) == "p2" and s.leave(_mark(2)) == "" and s.leave(_mark(9)) == "")
	kit.ok("a new one never gets an old person", s.enter(_mark(5)) == {"seat": "p5", "role": "driver", "how": "new"})
	s.leave(_mark(3))
	kit.ok("who comes back gets their own", s.enter(_mark(2), "scout") == {"seat": "p2", "role": "driver", "how": "back"})
	var d = kit.lib.of("rules/keep").new().from_text(kit.lib.of("rules/keep").new().to_text({"s": s.save()})).s
	var t = kit.lib.of("together/seats").new()
	kit.ok("a save of the seats", t.load_state(d) and t.here == [])
	kit.ok("the host's save on another computer", t.enter(_mark(77), "", true).seat == "p1")
	kit.ok("the others are known", t.enter(_mark(3)).seat == "p3" and t.enter(_mark(5)).seat == "p5")
	kit.ok("the names are only handed on", t.players({"p1": "Ann"})[0].name == "Ann" and not "Ann" in str(t.save()))
	for bad in [null, {}, {"known": {}, "n": "x"}, {"known": {"p9": {}}, "n": 1}, {"known": {"p1": {"mark": "x", "role": "scout", "last": 1}}, "n": 1}, {"known": {"p1": {"mark": _mark(1), "role": "king", "last": 1}}, "n": 1},
			{"known": {"p1": {"mark": _mark(1), "role": "scout", "last": 1}, "p2": {"mark": _mark(1), "role": "scout", "last": 1}}, "n": 1}]:
		kit.ok("a damaged one is refused", not t.load_state(bad))
	kit.ok("no mark, no seat", t.enter("").has("no") and t.enter("z".repeat(32)).has("no"))
	# many who come and go: always free seats, the host keeps theirs
	for n in range(100, 130):
		var got: Dictionary = t.enter(_mark(n))
		kit.ok("somebody new finds a seat", got.get("how", "") == "new" and got.seat != "p1" and t.known.size() <= 8)
		t.leave(_mark(n))


func _marks() -> void:
	var mark = kit.lib.of("together/mark")
	var a := "user://tries/a/mark"
	var b := "user://tries/b/mark"
	var m: String = mark.new_match()
	kit.ok("the same player, the same match", mark.of(m, a) == mark.of(m, a) and mark.of(m, a).length() == 32)
	kit.ok("another match", mark.of(m, a) != mark.of(mark.new_match(), a))
	kit.ok("another player", mark.of(m, a) != mark.of(m, b))
	kit.ok("no match", mark.of("", a) == "")


func _go_and_come() -> void:
	var w = plays.world(kit.street(), ["driver", "medic", "scout"], 3, false)
	kit.run(w, 5.0)
	w.things.give(w, w.s.heroes.p2, "dressing", 2)
	w.things.give(w, w.s.heroes.p2, "chemist_key", 1)
	coming.now(w, _who(["p1", "p3"]))
	kit.ok("two are left", w.s.heroes.keys() == ["p1", "p3"] and w.s.away.keys() == ["p2"])
	kit.ok("nothing of them stands there", not w.body.bodies.has("p2") and w.view("p2") == {} and w.wish("p2", {"do": "hold"}) != "")
	kit.ok("the key stays with the others", w.s.things.values().any(func(t): return t.thing == "chemist_key") and w.things.has(w.s.away.p2, "chemist_key") == 0)
	kit.ok("no name is kept", w.s.away.p2.name == "")
	kit.ok("the others hear of it", w.news("p1").any(func(n): return n.kind == "left" and n.who == "p2"))
	kit.run(w, 5.0)
	coming.now(w, _who(["p1", "p2", "p3"]))
	kit.ok("back beside a friend, with their things", w.s.heroes.p2.at.distance_to(w.s.heroes.p1.at) < 4.0 and w.things.has(w.s.heroes.p2, "dressing") == 2 and w.s.away.is_empty())
	kit.ok("with the name of now", w.s.heroes.p2.name == "Now p2" and w.s.heroes.keys() == ["p1", "p2", "p3"])
	coming.now(w, _who(["p1", "p5"]))
	kit.ok("somebody new is a new person", w.s.heroes.keys() == ["p1", "p5"] and w.s.heroes.p5.health == 100.0 and w.things.has(w.s.heroes.p5, "dressing") == 0)
	kit.run(w, 5.0)
	kit.ok("they see and hear", w.view("p5").has("me") and w.news("p5") is Array)
	coming.now(w, [])
	kit.ok("never nobody", w.s.heroes.size() == 2)
	coming.now(w, _who(["p3"]))
	kit.ok("another one alone", w.s.heroes.keys() == ["p3"] and w.s.away.size() == 3)
	kit.run(w, 5.0)


func _held_and_dragged() -> void:
	var w = plays.world(kit.field(), ["driver", "medic", "scout"], 3, false)
	var i: Dictionary = {}
	w.infected.add(w, {"id": "z", "kind": "stander", "at": [1.0, 1.0]})
	i = w.s.infected.z
	i.state = "grab"
	i.target = "p2"
	w.fight.held(w, w.s.heroes.p2, "z")
	kit.ok("somebody holds them", w.s.heroes.p2.state == "grabbed")
	w.s.heroes.p1.want = {"kind": "use", "target": "p2", "how": "help"}
	w.s.heroes.p3.drags = "p2"
	w.s.question = {"id": "q", "text": "", "answers": ["a"], "does": [[]], "who": "p2", "left": 5.0, "nobody": 0}
	coming.now(w, _who(["p1", "p3"]))
	kit.ok("they are let go, and nobody helps or drags nobody", i.target == "" and i.state != "grab" and w.s.heroes.p1.want.is_empty() and w.s.heroes.p3.drags == "")
	kit.ok("somebody else answers", w.s.question.who == "p1")
	kit.run(w, 3.0)
	w.hero.fall(w, w.s.heroes.p1)
	coming.now(w, _who(["p3"]))
	coming.now(w, _who(["p1", "p3"]))
	kit.ok("who was down comes back on their feet, hurt", w.s.heroes.p1.state == "up" and w.s.heroes.p1.health == 30.0)
	w.s.heroes.p1.state = "dead"
	coming.now(w, _who(["p3"]))
	coming.now(w, _who(["p1", "p3"]))
	kit.ok("the dead stay dead until a friend reaches a stove", w.s.heroes.p1.state == "dead")
	kit.run(w, 3.0)


func _drives() -> void:
	var made: Array = kit.scene_with_all("day_before", 2, 3)
	var w = made[0]
	kit.run(w, 1.0)
	w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
	kit.run(w, 8.0)
	kit.ok("somebody drives", w.s.heroes.p1.get("car", "") == "patrol")
	w.wish("p1", {"do": "go", "at": w.s.heroes.p1.at + Vector2(0, 60)})
	kit.run(w, 3.0)
	coming.now(w, _who(["p2"]))
	var c = made[1].traffic.cars.patrol
	kit.ok("the car stops and is free", c.driver == "" and c.speed == 0.0 and not c.hero)
	kit.run(w, 5.0)
	coming.now(w, _who(["p1", "p2"]))
	kit.ok("back on foot", w.s.heroes.p1.get("car", "") == "" and w.s.heroes.p1.state == "up")
	kit.run(w, 5.0)
	for k in [3, 2, 1]:
		if made[k] != null:
			made[k].close()


## The copy of the last stove has others in it than now.
func _a_stove_before() -> void:
	var w = plays.world(kit.street(), ["driver", "medic"], 3, false)
	kit.run(w, 2.0)
	w.safe.keep(w, "")
	coming.now(w, _who(["p1", "p5"]))
	kit.run(w, 2.0)
	w.safe.back(w)
	kit.ok("the stove has the old ones", w.s.heroes.keys() == ["p1", "p2"])
	kit.run(w, 0.05)
	kit.ok("one step later it is those who play", w.s.heroes.keys() == ["p1", "p5"] and w.s.away.keys() == ["p2"])
	kit.run(w, 3.0)
	# the seat of somebody who was at that stove went to somebody new
	w.s.away.p2.health = 41.0
	w.saved.heroes.p2.health = 42.0
	coming.forget(w, "p2")
	coming.now(w, _who(["p1", "p2"]))
	kit.ok("a seat used again: a new person", w.s.heroes.p2.health == 100.0)
	w.safe.back(w)
	kit.run(w, 0.05)
	kit.ok("also back at the stove", w.s.heroes.keys() == ["p1", "p2"] and w.s.heroes.p2.health == 100.0)


func _from_a_save() -> void:
	var w = plays.world(kit.street(), ["driver", "medic", "scout", "signaller"], 3, false)
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	plays.play(w, dice, 400)
	coming.now(w, _who(["p1", "p2", "p4"]))
	plays.play(w, dice, 200)
	var text: String = keeping.to_text(keeping.save(w))
	for ids in [["p1"], ["p2"], ["p1", "p3"], ["p1", "p2", "p3", "p4"], ["p1", "p5"], ["p6"]]:
		var d: Dictionary = keeping.from_text(text)
		var other = plays.world(kit.street(), keeping.seats(d).map(func(x): return x.role), 1, false)
		other.players = keeping.seats(d)
		var why: String = keeping.load_state(other, d)
		coming.now(other, _who(ids))
		kit.ok("a save of four goes on with %s (%s)" % [ids, why], why == "" and other.s.heroes.keys() == ids and other.players.map(func(p): return p.id) == ids)
		kit.ok("everybody has the name of now", other.s.heroes.values().all(func(h): return h.name == "Now " + h.id))
		plays.play(other, dice, 200)
		kit.ok("and can be saved again", keeping.why_not(keeping.from_text(keeping.to_text(keeping.save(other))), other.scene) == "")


func _crew() -> void:
	var made: Array = kit.scene_with_all("echo_eve", 2, 4)
	var w = made[0]
	var crew = made[2]
	kit.run(w, 5.0)
	crew.jobs.found(1000)
	var man: String = crew.hiring.men.keys()[0]
	crew.hiring.pick("p1", man, true)
	crew.hiring.give("p1", man, "p2")
	for one in crew.hiring.buy("p1"):
		crew.hired.join(one)
	coming.now(w, _who(["p1"]))
	kit.ok("the men of somebody who left follow the others", crew.hiring.m.hired[man] == "p1")
	kit.run(w, 5.0)
	coming.now(w, _who(["p2", "p1"]))
	kit.ok("the host is whoever is first", crew.world.host() == "p2")
	kit.run(w, 5.0)
	for k in [3, 2, 1]:
		if made[k] != null:
			made[k].close()


func _at_random() -> void:
	var dice := RandomNumberGenerator.new()
	for seed_ in 6:
		dice.seed = seed_
		var w = plays.world(kit.street() if seed_ % 2 else plays.square(), ["driver", "medic"], seed_, seed_ % 2 == 0)
		for n in 40:
			var ids := []
			for k in 1 + dice.randi() % 4:
				var id := "p%d" % (1 + dice.randi() % 8)
				if id not in ids:
					ids.append(id)
			coming.now(w, _who(ids))
			ids.sort()
			if w.s.heroes.keys() != ids:
				kit.ok("seed %d: %s are there" % [seed_, ids], false)
			plays.play(w, dice, 30)
			if n % 13 == 5:
				w.safe.back(w)
		kit.ok("seed %d: coming and going forty times" % seed_, w.s.away.size() <= 8)
