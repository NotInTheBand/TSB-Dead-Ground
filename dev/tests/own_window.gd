extends SceneTree
## The host's own window behind a line (together/own_window.gd): it shows what the rules know, says what it wants in packets only,
## and nothing of the world itself gets through to it.
##   godot --headless --path . --script dev/tests/own_window.gd

var kit = load("res://dev/tests/kit.gd").new()
var own
var ground
var w


func _init() -> void:
	_alone(0)
	_alone(3)
	_friends()
	kit.done(self)


func _begin(scene: String, late: int) -> void:
	ground = null
	w = kit.scene_with_all(scene, 1, 3)[0]
	own = kit.lib.of("together/own_window").new()
	own.steps_late = late
	own.begin(kit.lib, w, w.body, scene, func(): _ground(own.window))


func _ground(side) -> void:
	ground = kit.lib.of("body_yard/ground").new()
	ground.setup(w.scene)
	side.ground = ground
	side.loaded(w.scene)


func _pass(seconds: float, until := Callable()) -> bool:
	for k in roundi(seconds / 0.05):
		if until.is_valid() and until.call():
			return true
		own.tick(0.05)
		if ground != null:
			ground.tick(0.05)
		own.window.tick(0.05)
	return until.is_valid() and until.call()


## What the window has, against what the rules say now. `done` is only for the line.
func _same() -> String:
	var wire = kit.lib.of("together/wire").new()
	var a: Dictionary = own.window._newest.duplicate()
	var b: Dictionary = wire.plain(w.view("p1"))
	a.erase("done")
	for k in b:
		if k != "time" and JSON.stringify(a.get(k)) != JSON.stringify(wire.read(wire.pack(b[k]), 0)):
			return "%s: %s, not %s" % [k, str(a.get(k)).left(150), str(b[k]).left(150)]
	return ""


func _alone(late: int) -> void:
	print("  alone, %d steps late" % late)
	_begin("echo_home", late)
	kit.ok("the first view comes quickly", _pass(1.0, func(): return own.window.has_view()))
	kit.ok("it is our person", own.window.me == "p1" and own.window.players[0].id == "p1")
	var crew = w.guests.filter(func(g): return g.get("KIND") == "crew")[0]
	crew.world.money("p1", "rub", 3000, "job")
	var c: Vector2 = crew.world.place("counter")
	own.window.wish("p1", {"do": "go", "at": [c.x, c.y], "run": true})
	kit.ok("walks to the counter", _pass(40.0, func(): return own.window.view("p1").me.get("counter") != null))
	own.window.wish("p1", {"do": "counter", "how": "pick", "target": "timur"})
	_pass(0.4)
	own.window.wish("p1", {"do": "counter", "how": "buy"})
	kit.ok("hires somebody", _pass(2.0, func(): return own.window.view("p1").me.get("men", []).any(func(m): return m.id == "timur")))
	_pass(2.0)
	own.window.wish("p1", {"do": "boot", "how": "open", "target": "timur"})
	kit.ok("and looks into their things", _pass(15.0, func(): return own.window.view("p1").me.get("boot") != null))
	own.window.wish("p1", {"do": "boot", "how": "shut"})
	own.window.wish("p1", {"do": "level", "to": "hard"})
	_pass(1.0)
	kit.ok("the level gets there", w.level == "hard")
	own.window.news("p1")
	own.window.wish("p1", {"do": "use", "target": "nothing_like_that", "how": ""})
	var heard := []
	_pass(1.0, func():
		heard.append_array(own.window.news("p1"))
		return false)
	kit.ok("a no comes back in words", heard.any(func(n): return n.kind == "no" and n.text != ""))
	var wrong := {}
	own.window.wish("p1", {"do": "go", "at": [30.0, 12.0], "run": true})
	_pass(12.0, func():
		if own.steps_late == 0 and _same() != "":
			wrong[_same().get_slice(":", 0)] = _same()
		return false)
	kit.ok("what it shows is what the rules know: %s" % [wrong.values()], wrong.is_empty())
	kit.ok("the picture of the own person goes with them, %.2f m off, %d jumps" % [own.window.told.far, own.window.told.snaps], own.window.told.far < 1.3 and own.window.told.snaps == 0)
	own.window._newest.me.health = -5
	own.window._newest.me.bag.append("mine")
	kit.ok("nothing in it belongs to the world", w.s.heroes.p1.health > 0 and not w.s.heroes.p1.bag.has("mine"))
	# a window that breaks and comes back
	var before: int = w.s.heroes.p1.rubles if w.s.heroes.p1.has("rubles") else 0
	var host = own.host
	own.window = kit.lib.of("together/guest").new()
	own.window.setup(kit.lib, "", "")
	own.window.send = func(bytes, _sure): own._carry(false, bytes)
	host.window(func(bytes, _sure): own._carry(true, bytes))
	_pass(0.8)
	kit.ok("a second window hears where the match is", own.window.stage == "match" and own.window.me == "p1")
	_ground(own.window)
	kit.ok("and gets a whole view, with the same people", _pass(1.0, func(): return own.window.has_view()) and own.window.view("p1").me.men.any(func(m): return m.id == "timur"))
	kit.ok("it is the same person", w.s.heroes.p1.get("rubles", 0) == before and w.s.heroes.size() == 1)
	for k in 60:
		own.window._raw("Q".to_ascii_buffer(), true)
		own.window._raw(PackedByteArray([200, 1, 2]), true)
	_pass(1.0)
	kit.ok("nonsense and a goodbye don't throw the host out", host.seats.size() == 1 and host.seats[0].id == "p1" and host.running)
	print("  %d packets, %d bytes to the window" % [host.told.packets, host.told.bytes])
	own.stop()


## A shared match: a friend on the usual line, the host's window on its own.
func _friends() -> void:
	print("  with a friend")
	var g = load("res://dev/tests/group.gd").new()
	g.whole = true
	var scene: Dictionary = kit.lib.json("data/scenes/echo_home")
	kit.ok("they begin", g.setup(kit, scene, ["driver", "medic"], 2))
	w = g.w
	own = kit.lib.of("together/own_window").new()
	own.world = w
	own.window = kit.lib.of("together/guest").new()
	own.window.setup(kit.lib, "", "")
	own.window.send = func(bytes, _sure): own._carry(false, bytes)
	own.host = g.host
	g.host.window(func(bytes, _sure): own._carry(true, bytes))
	own._arrive()
	_ground(own.window)
	var both := func(seconds: float) -> void:
		for k in roundi(seconds / 0.05):
			g.step()
			own._step += 1
			own._arrive()
			ground.tick(0.05)
			own.window.tick(0.05)
	both.call(1.5)
	kit.ok("the window is the host, the friend is themselves", own.window.me == "p1" and g.guests[0].me == "p2" and own.window.has_view() and g.guests[0].has_view())
	var from: Vector2 = w.s.heroes.p1.at
	var theirs: Vector2 = w.s.heroes.p2.at
	own.window.wish("p1", {"do": "go", "at": [from.x + 5.0, from.y]})
	both.call(4.0)
	kit.ok("an order of the window moves only the host's person", w.s.heroes.p1.at.distance_to(from) > 2.5 and w.s.heroes.p2.at.distance_to(theirs) < 0.5)
	kit.ok("the names are right in both", own.window.players.map(func(p): return p.name) == ["Host", "Friend 1"])
	g.guests[0].leave()
	both.call(1.0)
	kit.ok("the friend goes, the window stays", g.host.seats.size() == 1 and own.window.stage == "match" and own.window.players.size() == 1)
	g.host.leave()
	own._arrive()
	kit.ok("the end is told to the window", own.window.stage == "over")
	g.let_go()
