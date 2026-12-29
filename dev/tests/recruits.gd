extends SceneTree
## The twenty: who goes with whom, what they think of it, two kinds of money, and what the dead have on them. Everything goes
## through the world of the rules, as players do it. godot --headless --path . --script dev/tests/recruits.gd

const SCENE := "echo_home"

var kit = load("res://dev/tests/kit.gd").new()
var w
var crew
var _all := []
var _ids := []


func _init() -> void:
	_try_purse()
	_try_sharing()
	_try_the_list()
	_try_leaving()
	_try_the_counter()
	_try_loyalty()
	_try_bodies()
	_try_going_on()
	kit.done(self)


func _start(players := 1, seed_ := 1) -> void:
	_end()
	_all = kit.scene_with_all(SCENE, players, seed_)
	w = _all[0]
	crew = _all[2]
	_ids = crew.men_data().keys()


func _end() -> void:
	for i in range(_all.size() - 1, 0, -1):
		if _all[i] != null and _all[i].has_method("close"):
			_all[i].close()
	_all = []


func _numbers() -> Array:
	return w.players.map(func(p): return crew.hiring.men_of(p.id).size())


func _news(player: String, kind: String) -> Array:
	return w.news(player).filter(func(n): return n.kind == kind)


func _try_purse() -> void:
	var p = kit.lib.of("rules/purse")
	kit.ok("what can't be shared goes to the host", p.shares(100, ["a", "b", "c"]) == {"a": 34, "b": 33, "c": 33})
	kit.ok("all pay the same", p.costs(500, {"a": 900, "b": 900}) == {"a": 250, "b": 250})
	kit.ok("whoever has less gives what they have", p.costs(500, {"a": 900, "b": 100}) == {"a": 400, "b": 100})
	kit.ok("nobody pays what isn't there", p.costs(500, {"a": 300, "b": 100}).is_empty())
	for i in 200:		# whatever they have
		var has := {"a": randi() % 400, "b": randi() % 400, "c": randi() % 400}
		var total := randi() % 900
		var each: Dictionary = p.costs(total, has)
		var sum: int = has.a + has.b + has.c
		if each.is_empty() != (sum < total) or not each.is_empty() and (each.a + each.b + each.c != total or ["a", "b", "c"].any(func(x): return each[x] < 0 or each[x] > has[x])):
			kit.ok("%d of %s: %s" % [total, has, each], total == 0 and each.values().all(func(x): return x == 0))
	var purse: Dictionary = p.fresh()
	kit.ok("no debts", not p.change(purse, "usd", -1, "hire", "", 0.0) and purse.usd == 0)
	for i in 30:
		p.change(purse, "rub", 10, "found", "", i)
	kit.ok("the last twenty, the newest first", purse.last.size() == 20 and purse.last[0].at == 29.0 and purse.rub == 300 and purse.usd == 0)
	# never one kind in place of the other
	kit.ok("dollars don't pay a price in rubles", not p.holds({"rub": 10, "usd": 9000}, {"rub": 500}))


func _try_sharing() -> void:
	for players in [1, 2, 3, 4]:
		for many in [20, 18, 7, 3]:
			_start(players)
			for i in many:
				crew.join(_ids[i], w.players[(i * i) % players].id)
			var was: Dictionary = crew.hiring.m.hired.duplicate()
			kit.ok("%d come along" % many, crew.hiring.living().size() == many)
			w.wish("p1", {"do": "squad", "how": "even"})
			var now := _numbers()
			kit.ok("%d for %d: %s" % [many, players, now], now.max() - now.min() <= 1 and now[0] == now.max() and now.reduce(func(a, b): return a + b) == many)
			for skill in crew.hiring.SPREAD:
				var each: Array = w.players.map(func(p): return crew.hiring.men_of(p.id).filter(func(id): return crew.men_data()[id].skill == skill).size())
				kit.ok("%s for all of them: %s" % [skill, each], each.max() - each.min() <= 1)
			# nobody has to move for nothing: never more than the numbers and skills ask for
			var told: Array = _news("p%d" % players, "handed").filter(func(n): return n.from != "")
			var moved: Array = was.keys().filter(func(id): return crew.hiring.m.hired[id] != was[id])
			kit.ok("everybody hears who goes with whom now (%d of %d)" % [told.size(), moved.size()], told.size() == moved.size())
			w.wish("p1", {"do": "squad", "how": "even"})
			kit.ok("once more changes nothing", crew.hiring.m.hired.keys().all(func(id): return crew.hiring.m.hired[id] in w.players.map(func(p): return p.id)) and _news("p1", "handed").filter(func(n): return n.from != "").size() == moved.size())
	_start(1)
	for id in _ids:
		crew.join(id, "p1")
	kit.ok("one player leads all twenty", crew.hiring.men_of("p1").size() == 20 and crew.hiring.room() == 0)
	kit.run(w, 5.0)
	kit.ok("they are all in the view", w.view("p1").me.men.size() == 20)
	var from := Time.get_ticks_usec()
	kit.run(w, 10.0)
	print("  twenty of them: %.2f ms a tick" % ((Time.get_ticks_usec() - from) / 200000.0))


func _try_the_list() -> void:
	_start(3)
	for i in 6:
		crew.join(_ids[i], ["p1", "p2"][i % 2])
	kit.ok("not there before somebody opens it", not w.view("p2").me.has("squad"))
	w.wish("p1", {"do": "squad", "how": "open"})
	w.wish("p2", {"do": "squad", "how": "open"})
	var host: Dictionary = w.view("p1").me.squad
	var other: Dictionary = w.view("p2").me.squad
	kit.ok("all six, for both", host.people.size() == 6 and other.people.size() == 6 and host.most == 20)
	kit.ok("the host reads where they are and how they feel", host.people.all(func(x): return x.has("at") and x.has("trust")))
	kit.ok("the others only of their own", other.people.all(func(x): return x.has("at") == (x.to == "p2")))
	kit.ok("only the host moves people", w.wish("p2", {"do": "squad", "how": "move", "target": _ids[0], "to": "p2"}) != "" and crew.hiring.m.hired[_ids[0]] == "p1")
	kit.ok("and doesn't divide them either", w.wish("p3", {"do": "squad", "how": "even"}) != "")
	kit.ok("the host does", w.wish("p1", {"do": "squad", "how": "move", "target": _ids[0], "to": "p3"}) == "" and crew.hiring.m.hired[_ids[0]] == "p3")
	kit.ok("%s hears it" % "p3", _news("p3", "handed").any(func(n): return n.who == _ids[0] and n.to == "p3" and n.from == "p1"))
	for wrong in [{"target": "nobody", "to": "p1"}, {"target": _ids[0], "to": "p9"}, {"target": "", "to": ""}, {"target": _ids[19], "to": "p2"}, {}]:
		kit.ok("refused: %s" % [wrong], w.wish("p1", {"do": "squad", "how": "move"}.merged(wrong)) != "")
	# whoever is too far away to hear waits
	w.s.heroes.p3.at = Vector2(-30, -4)
	crew.world.men[_ids[1]].at = Vector2(30, 12)
	w.wish("p1", {"do": "squad", "how": "move", "target": _ids[1], "to": "p3"})
	kit.ok("whoever is far away waits there", crew.hired.m[_ids[1]].order == "hold")
	w.wish("p1", {"do": "squad", "how": "close"})
	kit.ok("closed again", not w.view("p1").me.has("squad") and w.view("p2").me.has("squad"))


func _try_leaving() -> void:
	_start(4)
	for i in 8:
		crew.join(_ids[i], "p%d" % (i % 4 + 1))
	w.s.heroes.p1.at = Vector2(-30, -4)
	var his: Array = crew.hiring.men_of("p3")
	crew.left(w, w.s.heroes.p3)
	kit.ok("the people of whoever leaves are the host's", his.all(func(id): return crew.hiring.m.hired[id] == "p1") and _numbers() == [4, 2, 0, 2])
	kit.ok("nobody is lost over it", crew.hiring.living().size() == 8)


## Hiring with purses that aren't the same.
func _try_the_counter() -> void:
	_start(3)
	crew.jobs.earn(100)
	kit.ok("pay is for all, the rest for the host", ["p1", "p2", "p3"].map(func(p): return w.s.heroes[p].purse.rub) == [34, 33, 33])
	w.money(w.s.heroes.p1, "rub", 700, "found")
	w.money(w.s.heroes.p2, "usd", 900, "found")
	w.s.heroes.p1.at = crew.world.place("counter")
	w.wish("p1", {"do": "pick_up"})
	w.wish("p1", {"do": "counter", "how": "pick", "target": "timur"})
	var see: Dictionary = crew.hiring.view()
	kit.ok("the counter says who pays how much: %s" % [see.pays], see.draft == {"timur": "p1"} and see.pays == {"rub": {"p1": 434, "p2": 33, "p3": 33}} and see.has == {"rub": 800, "usd": 900})
	kit.ok("not a second one, whatever lies there in dollars", w.wish("p1", {"do": "counter", "how": "pick", "target": "kostya"}) != "")
	kit.ok("bought", w.wish("p1", {"do": "counter", "how": "buy"}) == "" and crew.hiring.m.hired == {"timur": "p1"})
	kit.ok("paid, and the dollars are still there", w.s.heroes.p1.purse.rub == 300 and w.s.heroes.p2.purse.rub == 0 and w.s.heroes.p2.purse.usd == 900)
	kit.ok("it stands in the purse what for", w.s.heroes.p1.purse.last[0].why == "hire" and w.s.heroes.p1.purse.last[0].more == -434)
	kit.ok("only those with a price can be hired", crew.hiring.waiting().size() == 3)
	_start(1)
	w.money(w.s.heroes.p1, "rub", 2000, "found")
	for id in _ids.filter(func(id): return not crew.men_data()[id].has("price")):
		crew.join(id, "p1")
	for id in crew.hiring.waiting():
		crew.hiring.pick("p1", id, true)
	kit.ok("never more than twenty", crew.hiring.m.draft.size() == 20 - 16)


func _try_loyalty() -> void:
	_start(2)
	var by := func(side): return _ids.filter(func(id): return crew.men_data()[id].faction == side)
	var ru: String = by.call("ru")[0]
	var west: String = by.call("west")[0]
	var town: String = by.call("town")[0]
	for id in [ru, west, town]:
		crew.join(id, "p1")
	var l = crew.loyalty
	kit.ok("begins in the middle", l.of(ru).is == 60.0 and l.view(ru).band == "fine")
	l.felt("looted_town", "p1", "", [ru, west, town])
	kit.ok("a townsperson minds most, a Western least: %s" % [[l.of(town).is, l.of(ru).is, l.of(west).is]], l.of(town).is < l.of(ru).is and l.of(ru).is < l.of(west).is)
	kit.ok("and says why", l.view(town).why[0][0] == "looted_town")
	var was: float = l.of(town).is
	l.felt("looted_town", "p1", "", [town])
	kit.ok("the same at once doesn't count twice", l.of(town).is == was)
	_start(2)
	crew.join(ru, "p1")
	l = crew.loyalty
	l.felt("recruit_died", "p2", west)
	var other: float = 60.0 - l.of(ru).is
	_start(2)
	crew.join(ru, "p1")
	l = crew.loyalty
	l.felt("recruit_died", "p1", west)
	kit.ok("what another player does counts half (%.1f, %.1f)" % [other, 60.0 - l.of(ru).is], other > 0.0 and is_equal_approx(other * 2.0, 60.0 - l.of(ru).is))
	for what in l.data.felt:
		kit.ok("%s never takes more than %d" % [what, l.data.most_down], _ids.all(func(id): return l.would(id, what, "p1", ru) >= -float(l.data.most_down)))
	for i in 12:
		l.felt("left_behind", "p1", west)
	kit.ok("never below nothing", l.of(ru).is == 0.0)
	# nobody just vanishes: first uneasy, then they say it, then they stay with their own people
	_start(1)
	crew.join(ru, "p1")
	w.s.heroes.p1.at = crew.world.place("ru_tents")
	crew.world.men[ru].at = w.s.heroes.p1.at + Vector2(1, 0)
	crew.loyalty.of(ru).is = 10.0
	var said := kit.until(w, 60.0, func(): return crew.loyalty.view(ru).leaves) as float
	kit.ok("says it first (%.0f s)" % said, said < 60.0 and crew.hiring.m.hired.has(ru))
	var gone := kit.until(w, 200.0, func(): return not crew.hiring.m.hired.has(ru)) as float
	kit.ok("and stays with their own, %.0f s later" % gone, gone >= float(crew.loyalty.data.stays_after) - 1.0 and gone < 200.0)
	kit.ok("still stands there, as one of them", crew.world.men.has(ru) and crew.world.men[ru].up and not crew.hired.m.has(ru))
	kit.ok("the player was told", _news("p1", "handed").any(func(n): return n.who == ru and n.to == ""))
	kit.ok("can be won over again", crew.join(ru, "p1") == "")
	# and whoever is treated well again stays
	_start(1)
	crew.join(ru, "p1")
	crew.loyalty.of(ru).is = 10.0
	kit.until(w, 60.0, func(): return crew.loyalty.view(ru).leaves)
	crew.loyalty.felt("saved_me", "", "", [ru])
	w.s.heroes.p1.at = crew.world.place("ru_tents")
	kit.run(w, 110.0)
	kit.ok("one good thing in time, and they stay", crew.hiring.m.hired.has(ru))


func _try_bodies() -> void:
	var loot = kit.lib.of("rules/loot")
	var scene: Dictionary = kit.field({"infected": range(400).map(func(i): return {"id": "z%d" % i, "kind": "stander", "at": [i % 20, i / 20], "facing": 0.0, "dead": true, "look": {"clothes": ["work_blue", "soldier", "soldier_east", "coat_grey"][i % 4]}})})
	var w1 = kit.world(scene, ["driver", "medic"])
	for i in w1.s.infected.values():
		i.doubt = false
	var count := {}
	for id in w1.s.infected:
		var of: String = loot.whose(w1, id)
		for x in loot.inside(w1, id):
			count[of + " " + x.thing] = int(count.get(of + " " + x.thing, 0)) + 1
	kit.ok("rubles far more often than dollars: %s" % [count], count.get("town rub", 0) in range(65, 116) and count.get("town usd", 0) < 15 and count.get("west usd", 0) > count.get("west rub", 0))
	var h: Dictionary = w1.s.heroes.p1
	var rich := ""
	for id in w1.s.infected:
		if rich == "" and loot.inside(w1, id).any(func(x): return x.thing == "rub"):
			rich = id
	var many: int = loot.inside(w1, rich).filter(func(x): return x.thing == "rub")[0].count
	kit.ok("always the same for the same one", loot.inside(w1, rich) == loot.inside(w1, rich))
	h.at = w1.s.infected[rich].at + Vector2(0.5, 0)
	w1.s.heroes.p2.at = h.at + Vector2(0, 0.8)
	kit.ok("opens like a boot", w1.wish("p1", {"do": "use", "target": rich, "how": "boot"}) == "")
	kit.ok("after a while", kit.until(w1, 8.0, func(): return h.boot == rich) < 8.0)
	var see: Dictionary = w1.view("p1").me.boot
	kit.ok("and is a body", see.get("body", false) and see.holds.any(func(x): return x != null and x.thing == "rub" and x.count == many))
	var slot: int = range(see.holds.size()).filter(func(i): return see.holds[i] != null and see.holds[i].thing == "rub")[0]
	kit.ok("taken: %s" % w1.wish("p1", {"do": "boot", "n": 40 + slot}), h.purse.rub == many)
	w1.wish("p1", {"do": "boot", "how": "all"})
	kit.ok("nothing can be put there", w1.wish("p1", {"do": "boot", "n": 0}) != "")
	w1.wish("p1", {"do": "boot", "how": "shut"})
	kit.run(w1, 0.5)
	kit.ok("who has nothing left isn't opened again", w1.wish("p2", {"do": "use", "target": rich, "how": "boot"}) != "" and w1.boots.is_empty(w1, rich))


## Saved in the middle, also by a version that knew neither purses nor twenty.
func _try_going_on() -> void:
	_start(2)
	for i in 6:
		crew.join(_ids[i], "p%d" % (i % 2 + 1))
	crew.jobs.earn(301)
	crew.loyalty.felt("recruit_died", "p1", _ids[7])
	kit.run(w, 2.0)
	var keeping = kit.lib.of("rules/keeping")
	var text: String = keeping.to_text(keeping.save(w))
	var was: Dictionary = crew.hiring.m.hired.duplicate()
	var thinks: Dictionary = crew.loyalty.view(_ids[0])
	var purses: Array = w.s.heroes.values().map(func(h): return h.purse.duplicate(true))
	_start(2, 9)
	kit.ok("goes on: %s" % keeping.load_state(w, keeping.from_text(text)), crew.hiring.m.hired == was)
	kit.ok("with what they think and why", crew.loyalty.view(_ids[0]) == thinks and thinks.why.size() == 1)
	kit.ok("and what lies in each purse", w.s.heroes.values().map(func(h): return h.purse) == purses and purses[0].rub == 151 and purses[1].rub == 150)
	kit.run(w, 2.0)
	# as it was before: one purse for all, nobody gone, nothing about loyalty, no purses, nobody's list
	var old: Dictionary = keeping.from_text(text)
	old.now.crew.jobs.rubles = 301
	old.now.crew.hiring.erase("gone")
	for name in ["loyalty", "at_list"]:
		old.now.crew.erase(name)
	old.now.erase("salt")
	for h in old.now.heroes.values():
		for name in ["purse", "book"]:
			h.erase(name)
	_start(2, 9)
	kit.ok("so does an older one: %s" % keeping.load_state(w, old), crew.hiring.m.hired == was)
	kit.ok("its rubles are shared out", w.s.heroes.values().map(func(h): return h.purse.rub) == [151, 150])
	kit.ok("everybody begins anew with what they think", crew.loyalty.of(_ids[0]).is == 60.0)
	kit.run(w, 2.0)
	# and one that somebody has made up
	for bad in [{"timur": {"is": "a lot"}}, {"timur": []}, {"nobody": {"is": 5.0}}, {"timur": {"is": 1e12, "why": [[1, 2, 3], "x"], "last": 4, "band": "best", "leaves": NAN}}, 7]:
		var broken: Dictionary = keeping.from_text(text)
		broken.now.crew.loyalty = bad
		_start(2, 9)
		var no: String = keeping.load_state(w, broken)
		if no == "":
			kit.run(w, 1.5)
		kit.ok("made up, %s: %s" % [bad, no], no != "" or crew.loyalty.m.values().all(func(x): return x.is >= 0.0 and x.is <= 100.0))
	_end()
