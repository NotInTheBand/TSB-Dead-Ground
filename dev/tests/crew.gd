extends SceneTree
## Echo's safehouse in the real world of the rules: jobs, rubles, hiring, orders, being down, stoves. Everything goes through
## wishes and views, as the screen does it.

var kit
var crew
var w


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	for method in get_method_list():
		if method.name.begins_with("_try_"):
			call(method.name)
			crew.close()
	kit.done(self)


func _start(players := 1, seed_ := 1, change := {}) -> void:
	var scene: Dictionary = kit.lib.json("data/scenes/echo_home")
	scene.merge(change, true)
	w = kit.world(scene, ["medic", "driver", "scout", "signaller"].slice(0, players), seed_)
	crew = kit.lib.of("rules/crew").new()
	crew.setup(w)


## Walks there by wishes. True if it was reached.
func _go(player: String, to: Vector2, near := 1.0) -> bool:
	w.wish(player, {"do": "go", "at": to})
	return kit.until(w, 90.0, func(): return w.s.heroes[player].at.distance_to(to) < near) < INF


func _leaves(player: String) -> bool:
	var asked := func(): return w.view(player).offers.any(func(o): return o.id == "leave")
	return kit.until(w, 60.0, asked) < INF and w.wish(player, {"do": "choose", "id": "leave"}) == ""


func _verbs(player: String) -> Array:
	var hand = w.view(player).at_hand
	return hand.verbs.map(func(v): return v.how) if hand != null else []


func _do(player: String, how: String, target := "crew") -> bool:
	return how in _verbs(player) and w.wish(player, {"do": "use", "target": target, "how": how}) == ""


func _hire(men: Array, to := {}) -> void:
	crew.jobs.found(500 * men.size())
	for man in men:
		crew.hiring.pick("p1", man, true)
	for man in to:
		crew.hiring.give("p1", man, to[man])
	for man in crew.hiring.buy("p1"):
		crew.hired.join(man)


func _try_soup_and_hiring() -> void:
	_start()
	kit.run(w, 0.2)
	kit.ok("the view is plain data", JSON.parse_string(JSON.stringify(w.view("p1"))) is Dictionary)
	kit.ok("reaches the cook", _go("p1", Vector2(-13.5, -4), 0.6))
	kit.ok("asks: %s" % [_verbs("p1")], _do("p1", "ask soup"))
	kit.ok("the cook says it", w.news("p1").any(func(n): return n.kind == "say" and n.who == "cook"))
	kit.ok("takes it on", _do("p1", "take soup"))
	kit.ok("it stands among the goals", w.view("p1").goals.any(func(g): return g.id == "job_soup"))
	kit.ok("takes the pot", _do("p1", "lift soup"))
	w.wish("p1", {"do": "go", "at": crew.world.place("ru_tents"), "run": true})
	kit.run(w, 3.0)
	kit.ok("nobody runs with it (%.1f m/s)" % w.s.heroes.p1.moved, w.s.heroes.p1.moved < 2.5 and w.view("p1").me.hands == "pot")
	kit.ok("carries it across", _go("p1", crew.world.place("ru_tents")))
	kit.run(w, 0.3)
	kit.ok("paid", w.view("p1").me.get("rubles", 0) == 100 and w.view("p1").goals.any(func(g): return g.id == "job_soup" and g.done))
	crew.jobs.found(500)
	kit.ok("to the counter", _go("p1", crew.world.place("counter")) and kit.until(w, 3.0, func(): return w.view("p1").me.has("counter")) < INF)
	kit.ok("sees who is there", w.view("p1").me.counter.men.size() == 4)
	kit.ok("chooses", w.wish("p1", {"do": "counter", "how": "pick", "target": "timur"}) == "" and w.view("p1").me.counter.draft == {"timur": "p1"})
	kit.ok("pays", w.wish("p1", {"do": "counter", "how": "buy"}) == "")
	kit.ok("he is on the plate", w.view("p1").me.men.map(func(x): return x.id) == ["timur"] and not w.view("p1").me.has("counter"))
	kit.ok("walks out and is through", _go("p1", Vector2(30, 12), 1.0))
	kit.run(w, 6.0)
	kit.ok("he came along (%.1f m)" % crew.world.at("timur").distance_to(w.s.heroes.p1.at), crew.world.at("timur").distance_to(w.s.heroes.p1.at) < 8.0)
	w.wish("p1", {"do": "go", "at": Vector2(37, 12)})
	kit.ok("asked at the gate, says yes", _leaves("p1"))
	kit.ok("and it goes on", kit.until(w, 20.0, func(): return not w.over.is_empty()) < INF)


## The way out never asks for anything.
func _try_skip_it_all() -> void:
	_start(2)
	for p in ["p1", "p2"]:
		w.wish(p, {"do": "go", "at": Vector2(36, 12)})
	kit.ok("one of them says yes at the gate", _leaves("p2"))
	kit.ok("straight through (%d s)" % w.time, kit.until(w, 60.0, func(): return not w.over.is_empty()) < INF)


func _try_orders_and_fight() -> void:
	_start(2)
	_hire(["timur", "zakhar"], {"timur": "p1", "zakhar": "p2"})
	kit.run(w, 15.0)
	kit.ok("both come (%.1f, %.1f)" % [crew.world.at("timur").distance_to(w.s.heroes.p1.at), crew.world.at("zakhar").distance_to(w.s.heroes.p2.at)],
		crew.world.at("timur").distance_to(w.s.heroes.p1.at) < 6.0 and crew.world.at("zakhar").distance_to(w.s.heroes.p2.at) < 6.0)
	kit.ok("eyes only for their own player", crew.eyes("p1").map(func(e): return e.who) == ["timur"] and crew.eyes("p2").map(func(e): return e.who) == ["zakhar"])
	kit.ok("an order", w.wish("p1", {"do": "go", "who": "timur", "at": Vector2(-6, 8)}) == "")
	kit.run(w, 8.0)
	kit.ok("he holds there", crew.world.at("timur").distance_to(Vector2(-6, 8)) < 1.5)
	w.wish("p1", {"do": "look", "who": "timur", "at": Vector2(-30, 8)})
	kit.run(w, 2.0)
	kit.ok("and watches", absf(angle_difference(crew.world.look("timur"), PI)) < 0.2)
	w.wish("p2", {"do": "follow", "who": "timur"})
	kit.ok("nobody else orders him", crew.hired.m.timur.order == "hold")
	w.light.switch(w, "echo", true)		# he is to shoot, not to look for them in the dark
	for i in 3:
		w.infected.add(w, {"id": "x%d" % i, "kind": "stander", "at": [-26, 4 + 2 * i], "facing": 0.0})
		w.infected.wake(w, w.s.infected["x%d" % i])
	kit.run(w, 25.0)
	kit.ok("the gun stops them (%s)" % [w.s.infected.values().map(func(i): return i.state)], w.s.infected.values().filter(func(i): return i.state == "dead").size() >= 2)


## One order for several, as the window sends it for everybody who was chosen.
func _try_orders_for_several() -> void:
	_start(2)
	_hire(["timur", "kostya", "zakhar"], {"timur": "p1", "kostya": "p1", "zakhar": "p2"})
	kit.run(w, 15.0)
	var to: Vector2 = w.s.heroes.p1.at + Vector2(-9, 0)
	var at := func(id): return w.s.heroes[id].at if w.s.heroes.has(id) else crew.world.at(id)
	kit.ok("one order for three", w.wish("p1", {"do": "go", "at": to, "run": true, "who": "p1,timur,kostya,zakhar"}) == "")
	kit.ok("the view says where to", w.view("p1").me.men.filter(func(x): return x.to != null).size() == 2)
	kit.run(w, 9.0)
	var there := ["p1", "timur", "kostya"].map(at)
	kit.ok("the first one stands where the click was (%.1f m)" % there[0].distance_to(to), there[0].distance_to(to) < 0.8)
	kit.ok("the others beside (%.1f, %.1f m)" % [there[1].distance_to(to), there[2].distance_to(to)], there[1].distance_to(to) < 3.6 and there[2].distance_to(to) < 3.6)
	kit.ok("nobody on the place of another", there[1].distance_to(there[0]) > 0.8 and there[2].distance_to(there[0]) > 0.8 and there[1].distance_to(there[2]) > 0.8)
	kit.ok("another one's man doesn't listen", crew.hired.m.zakhar.order == "come")
	var stays: Vector2 = w.s.heroes.p1.at
	kit.ok("two men without one's own person", w.wish("p1", {"do": "go", "at": to + Vector2(0, -7), "who": "kostya,timur"}) == "")
	kit.run(w, 8.0)
	kit.ok("the first of them stands there, oneself stays (%.1f m)" % crew.world.at("kostya").distance_to(to + Vector2(0, -7)), crew.world.at("kostya").distance_to(to + Vector2(0, -7)) < 1.1 and w.s.heroes.p1.at.distance_to(stays) < 0.5)
	kit.ok("they look where Look sends them", w.wish("p1", {"do": "look", "at": to + Vector2(30, -7), "who": "timur"}) == "")
	kit.run(w, 2.0)
	kit.ok("so he does, and oneself doesn't", absf(crew.world.look("timur")) < 0.3 and w.s.heroes.p1.look == null)
	var hand = w.lib.of("screen/hand").new()		# as the window sends it, not as a test would write it
	hand.begin("p1")
	hand.own(["p1", "timur"])
	hand.click("timur")
	var was: Vector2 = w.s.heroes.p1.at
	kit.ok("an order through the hand", w.wish("p1", hand.order({"do": "go", "at": [to.x, to.y - 4.0], "run": false})) == "" and crew.hired.m.timur.at.distance_to(to + Vector2(0, -4)) < 1.5)
	kit.wait(w, 1.0) if kit.has_method("wait") else null
	kit.ok("and only the man who was chosen goes", w.s.heroes.p1.at.distance_to(was) < 0.1)
	w.wish("p1", {"do": "hold", "who": "timur"})
	kit.ok("no shooting", w.wish("p1", {"do": "hold_fire", "who": "timur,kostya"}) == "" and not crew.hired.m.timur.fire)
	kit.ok("back to me", w.wish("p1", {"do": "follow", "who": "timur,kostya"}) == "" and crew.hired.m.kostya.order == "come")
	kit.ok("nobody else's", w.wish("p1", {"do": "follow", "who": "zakhar,somebody,"}) != "")
	kit.run(w, 6.0)
	# a target, first with the butt
	w.infected.add(w, {"id": "x", "kind": "stander", "at": [to.x - 12, to.y], "facing": PI})
	kit.run(w, 1.0)
	kit.ok("attacks one of them", w.wish("p1", {"do": "attack", "target": "x", "who": "kostya"}) == "")
	kit.until(w, 20.0, func(): return w.s.infected.x.state == "dead")
	kit.ok("without a shot (%d rounds)" % crew.hired.m.kostya.rounds, w.s.infected.x.state == "dead" and crew.hired.m.kostya.rounds == 60)
	kit.run(w, 0.3)
	kit.ok("and stays there", crew.hired.m.kostya.order == "hold")
	w.wish("p1", {"do": "fire", "who": "kostya,timur"})
	w.wish("p1", {"do": "follow", "who": "kostya,timur"})
	kit.run(w, 8.0)
	# somebody who is down is helped up by his men
	w.hero.hurt(w, w.s.heroes.p1, 500.0, "")
	kit.ok("down", w.s.heroes.p1.state == "down")
	kit.ok("up again through one of them", kit.until(w, 20.0, func(): return w.s.heroes.p1.state == "up") < INF)
	w.hero.hurt(w, w.s.heroes.p2, 500.0, "")
	w.wish("p2", {"do": "hold", "who": "zakhar"})
	w.wish("p1", {"do": "help", "target": "p2", "who": "timur,kostya"})
	kit.ok("one of them goes to a friend, too", ["timur", "kostya"].filter(func(id): return crew.hired.m[id].order == "help").size() == 1)
	kit.ok("the friend is up", kit.until(w, 40.0, func(): return w.s.heroes.p2.state == "up") < INF)
	kit.run(w, 0.3)
	w.wish("p1", {"do": "attack", "at": to, "who": "timur,p1"})
	kit.ok("all of it can be kept", w.lib.of("rules/keeping").save(w) is Dictionary)


func _try_down_and_up() -> void:
	_start()
	_hire(["kostya"])
	kit.run(w, 25.0)
	crew.hurt("kostya", 200.0)
	kit.run(w, 0.2)
	kit.ok("he lies there", not crew.world.is_up("kostya") and w.view("p1").me.men[0]["is"] == "down")
	kit.ok("to him", _go("p1", crew.world.at("kostya") + Vector2(1, 0), 0.6))
	for i in 6:
		w.s.heroes.p1.bag[i] = {}
	kit.ok("not without a triage kit", not w.view("p1").at_hand.verbs[0].can)
	w.things.give(w, w.s.heroes.p1, "triage_kit", 1)
	kit.ok("dresses his wounds", w.wish("p1", {"do": "use", "target": "kostya", "how": "triage"}) == "")
	kit.run(w, 5.5)
	kit.ok("he is up", crew.world.is_up("kostya") and w.things.has(w.s.heroes.p1, "triage_kit") == 0)


func _try_held() -> void:
	_start()
	w.infected.add(w, {"id": "x", "kind": "stander", "at": [-9, -10], "facing": 2.4})
	w.infected.wake(w, w.s.infected.x)
	w.s.infected.x.health = 400.0
	for id in crew.world.men:
		w.s.crew.guards[id] = INF  # nobody shoots at first
	var t: float = kit.until(w, 40.0, func(): return not w.s.crew.holds.is_empty())
	kit.ok("somebody at the base can be caught, too (%.1f s)" % t, t < INF)
	w.s.crew.guards = {}
	t = kit.until(w, 40.0, func(): return w.s.infected.x.state == "dead")
	kit.ok("and the others help (%.1f s)" % t, t < INF)
	kit.ok("so nobody died", crew.world.men.values().all(func(x): return x.up))


## A player who is held by one of the infected: the hired man runs there and hits, although he may not shoot past them.
func _try_player_is_held() -> void:
	_start()
	_hire(["timur"])
	kit.run(w, 15.0)
	var h: Dictionary = w.s.heroes.p1
	var to: Vector2 = h.at + (h.at - crew.world.at("timur")).normalized() * 0.9
	for id in crew.world.men:
		if id != "timur":
			w.s.crew.guards[id] = INF		# the others have no eyes for it
	w.infected.add(w, {"id": "x", "kind": "stander", "at": [to.x, to.y], "facing": 0.0})
	w.infected.wake(w, w.s.infected.x)
	w.s.infected.x.health = 400.0
	w.s.infected.x.target = "p1"
	w.s.infected.x.state = "grab"
	w.fight.held(w, h, "x")
	kit.ok("one of them gets the player", h.state == "grabbed")
	var t: float = kit.until(w, 12.0, func(): return h.state != "grabbed")
	kit.ok("and the hired man gets them free (%.1f s, health %d)" % [t, h.health], t > 0.2 and t < 4.0 and h.state == "up")
	kit.run(w, 6.0)
	w.infected.add(w, {"id": "lies", "kind": "stander", "at": [h.at.x + 5.0, h.at.y], "facing": 0.0, "dead": true})
	w.s.heroes.p1.seen.lies = {}
	var no: String = w.wish("p1", {"do": "attack", "who": "timur", "target": "lies"})
	t = kit.until(w, 15.0, func(): return not w.s.infected.lies.doubt)
	kit.ok("sent to somebody who lies there he makes sure (%s, %.1f s)" % [no, t], no == "" and t < INF)
	kit.run(w, 0.2)
	kit.ok("and stays there", crew.hired.m.timur.order == "hold")


func _try_pay_is_kept() -> void:
	_start()
	crew.jobs.found(300)
	kit.run(w, 2.0)
	crew.jobs.found(200)
	w.safe.back(w)
	kit.run(w, 0.1)
	kit.ok("what was earned while all was calm is kept, not only at a stove", crew.jobs.m.rubles == 300)


func _try_stove_puts_it_back() -> void:
	_start()
	_hire(["kostya"])
	kit.run(w, 1.0)
	w.safe.keep(w, "stove")
	kit.run(w, 0.1)
	var at: Vector2 = crew.world.at("kostya")
	crew.hurt("kostya", 200.0)
	crew.jobs.found(300)
	kit.run(w, 70.0)
	kit.ok("he died", crew.hired.m.kostya.is == "dead")
	w.safe.back(w)
	kit.run(w, 0.1)
	kit.ok("back at the stove he lives", crew.world.is_up("kostya") and crew.hired.m.kostya.is == "up" and crew.world.at("kostya").distance_to(at) < 1.0)
	kit.ok("and the purse is as it was", crew.jobs.m.rubles == 0)
	kit.run(w, 20.0)
	kit.ok("and he comes along again", crew.world.at("kostya").distance_to(w.s.heroes.p1.at) < 6.0)


func _try_rough() -> void:
	_start(2, 3)
	_hire(["kostya", "lyosha"])
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var words := ["use", "counter", "follow", "look", "fire", "help", "go", "hold", "attack", ""]
	var hows := ["", "ask soup", "take soup", "lift soup", "counter", "pick", "buy", "give", "watch", "come", "hold", "post raise", "nonsense"]
	var ids := ["crew", "kostya", "p1", "p2", "", "x", "zakhar", "kostya,lyosha"]
	for i in 3000:
		var what := {"do": words[dice.randi() % words.size()], "how": hows[dice.randi() % hows.size()], "target": ids[dice.randi() % ids.size()], "who": ids[dice.randi() % ids.size()], "to": ids[dice.randi() % ids.size()]}
		if dice.randf() < 0.5:
			what.at = [dice.randf_range(-90, 99), dice.randf_range(-60, 60)]
		w.wish(["p1", "p2"][i % 2], what)
		if i % 6 == 0:
			kit.run(w, 0.05)
			w.view("p1")
	kit.ok("rough wishes do no harm", true)


func _try_cost() -> void:
	_start(4)
	_hire(["kostya", "lyosha", "timur", "zakhar"], {"kostya": "p1", "lyosha": "p2", "timur": "p3", "zakhar": "p4"})
	for i in 20:
		w.infected.add(w, {"id": "x%d" % i, "kind": "stander", "at": [-60 + i, 30], "facing": 0.0})
	kit.run(w, 5.0)
	var took := 0
	for i in 200:
		w.body.tick(0.05)
		var from := Time.get_ticks_usec()
		crew.tick(w, 0.05)
		took += Time.get_ticks_usec() - from
	print("the crew: %.2f ms a tick" % (took / 200000.0))
	kit.ok("quick enough", took / 200000.0 < 1.5)


## Hired men get in with their player, ride along, and get out with them. Nobody gets at them in there.
func _try_ride() -> void:
	var scene: Dictionary = kit.lib.json("data/scenes/echo_eve")
	var cars := [{"id": "ours", "kind": "small_car", "at": [-46, 6], "facing": PI, "players": true}]
	var made: Array = kit.scene_with_all("echo_eve", 1, 1, {}, {"cars": cars, "course": [], "folk": {}})
	w = made[0]
	crew = made[2]
	for man in ["timur", "zakhar"]:
		crew.world.put(man, {"at": [-40, 9], "side": "ru", "look": {}})
		crew.hiring.m.hired[man] = "p1"
		crew.hired.join(man)
	var h: Dictionary = w.s.heroes.p1
	w.body.take("p1")
	w.body.put("p1", "hero", Vector2(-43, 8), 0.0, {})
	kit.run(w, 1.0)
	var car = made[1].traffic.cars.ours
	kit.ok("the player goes to the car", w.wish("p1", {"do": "use", "target": "ours", "how": "drive"}) == "")
	kit.run(w, 8.0)
	kit.ok("at the wheel", car.driver == "p1")
	kit.ok("both men sit in it %s" % [car.riders], car.riders.size() == 2 and crew.world.rides("timur") and crew.world.rides("zakhar"))
	kit.ok("nobody can get at them", crew.prey(w).all(func(e): return not e.id in ["timur", "zakhar"]))
	kit.ok("they are no figures beside it", not "timur" in crew.ids())
	var from: Vector2 = car.at
	w.wish("p1", {"do": "go", "at": [-90, -4]})
	kit.run(w, 9.0)
	kit.ok("they go where the car goes (%.0f m)" % car.at.distance_to(from), car.at.distance_to(from) > 12.0 and crew.world.at("timur").distance_to(car.at) < 2.0)
	w.wish("p1", {"do": "hold"})
	kit.run(w, 5.0)
	w.wish("p1", {"do": "use", "target": "ours", "how": "out"})
	kit.run(w, 3.0)
	kit.ok("and get out with their player", car.riders.is_empty() and not crew.world.rides("timur") and crew.world.at("timur").distance_to(h.at) < 8.0)
	w.wish("p1", {"do": "use", "target": "ours", "how": "in"})
	kit.run(w, 7.0)
	kit.ok("in once more", car.riders.size() == 3)
	# saved in the car, they sit in it again
	var keeping = kit.lib.of("rules/keeping")
	var text: String = keeping.to_text(keeping.save(w))
	crew.world.alight("timur")
	kit.run(w, 0.5)
	kit.ok("the save goes back in", keeping.load_state(w, keeping.from_text(text)) == "")
	kit.run(w, 0.5)
	car = made[1].traffic.cars.ours
	kit.ok("all three sit as they did", car.riders.size() == 3 and crew.world.rides("timur") and crew.world.at("timur").distance_to(car.at) < 2.0)
	kit.ok("one may be sent out alone", w.wish("p1", {"do": "go", "at": w.plain(car.at + Vector2(0, 8)), "who": "zakhar"}) == "")
	kit.run(w, 6.0)
	kit.ok("the other one stays in", not crew.world.rides("zakhar") and crew.world.rides("timur"))
	made[1].close()
