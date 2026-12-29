extends SceneTree
## Scene 2, the van, with test players: godot ... --script dev/tests/van.gd [-- habit players seed]
## They say whether it can be played through and what comes of each way, not whether it is fun.

const MOST := 900.0
const TRIES := 4

var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var a := OS.get_cmdline_user_args()
	if a.size() == 3:
		_play(a[0], int(a[1]), int(a[2]), true)
	else:
		if a.is_empty() or a[0] == "play":
			var one := _play("strikes", 1, 1, false)
			kit.ok("alone, with whoever calls silenced, it can be driven out at the first go", one.how == "through" and one.back == 0)
			kit.ok("and not in the first four minutes", one.seconds > 200.0)
			var four := _play("torch", 4, 1, false)
			kit.ok("four get out together", four.how == "through")
			var not_ := _play("leaves", 1, 2, false)
			kit.ok("whoever lets him call has far more to do", not_.back > 0 and not_.most > one.most)
		if a.is_empty() or a[0] == "parts":
			_led()
			_battery()
			_tied()
			_liar()
	kit.done(self)


func _play(habit: String, players: int, seed_: int, tell: bool) -> Dictionary:
	var made: Array = kit.scene_with_all("the_van", players, seed_)
	var w = made[0]
	var bots := []
	for k in players:
		var b = load("res://dev/tests/driver.gd").new()
		b.setup(kit.lib, "p%d" % (k + 1), habit if k == 0 else "friend", seed_ * 10 + k, w.body.sees, "")
		bots.append(b)
	var seen := {}
	var most := 0
	var grabs := 0
	var was := {}
	while w.over.is_empty() and w.s.clock < MOST and w.count.back < TRIES:
		w.body.tick(0.05)
		w.tick(0.05)
		for id in ["liar_1", "liar_2"]:
			var state: String = w.s.infected.get(id, {}).get("state", "")
			if state != was.get(id, "") and state in ["grab", "dead"]:
				grabs += 1 if state == "grab" else 0
				if tell: print("%4.0f s  %s %s" % [w.s.clock, id, state])
			was[id] = state
		for h in w.s.heroes.values():
			if h.state != was.get(h.id, "up") and h.state in ["down", "dead"] and tell:
				print("%4.0f s  %s %s: %s" % [w.s.clock, h.id, h.state, _state(w)])
			was[h.id] = h.state
		if w.turn % 4 == 0:
			for b in bots:
				b.think(w)
			for id in w.s.course:
				if not seen.has(id):
					seen[id] = w.s.clock
					if tell: print("%4.0f s  %-8s %s" % [w.s.clock, id, _state(w)])
			most = maxi(most, w.s.infected.values().filter(func(i): return w.infected.is_awake(i)).size())
			if tell and OS.has_environment("ALL") and w.turn % 200 == 0:
				print("%4.0f s  %s  now %s  hand %s doing %s want %s" % [w.s.clock, _state(w), bots[0].now, w.view("p1").at_hand, w.s.heroes.p1.doing, w.s.heroes.p1.want])
	if tell:
		print("%4.0f s  end: %s, most awake %d, grabs by liars %d, skipped %s" % [w.s.clock, w.over, most, grabs, bots[0].log.skipped])
		print(_state(w))
	var out := {"how": w.over.get("how", ""), "back": w.count.back, "seconds": w.s.clock, "most": most, "grabs": grabs, "seen": seen}
	for k in range(made.size() - 1, 0, -1):
		if made[k] != null:
			made[k].close()
	return out


func _state(w) -> String:
	return "awake %d, killed %d, tide %d, tied %s, players %s, back %d" % [w.s.infected.values().filter(func(i): return w.infected.is_awake(i)).size(), w.count.killed, w.s.tide.left, w.s.tied.is,
		w.s.heroes.values().map(func(h): return "%s %d at %s%s" % [h.state, h.health, h.at.round(), " in the van" if h.get("car", "") != "" else ""]), w.count.back]


func _alone(more := {}) -> Array:
	var made: Array = kit.scene_with_all("the_van", 1, 3)
	made[0].s.infected = made[0].s.infected.duplicate()
	for id in made[0].s.infected.keys():
		if not id in ["tied", "liar_1", "body_1"]:
			made[0].body.take(id)
			made[0].s.infected.erase(id)
	return made


func _put(w, at: Vector2, look: Vector2) -> void:
	w.wish("p1", {"do": "hold"})
	w.s.heroes.p1.at = at
	w.body.seat("p1", "", at)
	w.wish("p1", {"do": "look", "at": [look.x, look.y]})
	kit.run(w, 1.0)


func _close(made: Array) -> void:
	for k in range(made.size() - 1, 0, -1):
		if made[k] != null:
			made[k].close()


func _led() -> void:
	var made := _alone()
	var w = made[0]
	var mark := func() -> Array: return w.view("p1").goals[0].at
	kit.run(w, 0.3)
	_put(w, Vector2(-26, 172), Vector2(-20, 172))
	kit.ok("the mark goes on to the cellar's door", mark.call() == [-21.5, 173.0])
	_put(w, Vector2(-20.6, 178), Vector2(-20, 170))
	var inside: bool = w.body.sees(w.s.heroes.p1.at, Vector2(-16.5, 178))
	kit.ok("no place on the way is passed through a wall", inside or mark.call() != [-12.4, 157.9])
	_put(w, Vector2(-16.5, 178), Vector2(-16, 170))
	kit.ok("inside, it stands at the battery", mark.call() == [-12.4, 157.9])
	_put(w, Vector2(-26, 172), Vector2(-20, 172))
	kit.ok("and whoever comes out again is led in once more", mark.call() == [-21.5, 173.0])
	_close(made)


func _battery() -> void:
	var made := _alone()
	var w = made[0]
	var h: Dictionary = w.s.heroes.p1
	var car = made[1].traffic.cars.post_van
	h.pack = {}                  # here it is about the pockets
	_put(w, Vector2(1.9, 206.5), Vector2(0, 206.5))
	var hand = w.view("p1").at_hand
	kit.ok("the van says what it lacks", hand != null and hand.target == "post_van" and hand.verbs[0].how == "fit" and not hand.verbs[0].can and hand.verbs[0].why == "No battery.")
	kit.ok("and can't be started", w.wish("p1", {"do": "use", "target": "post_van", "how": "fit"}) == "No battery.")
	kit.ok("a battery fits into the bag", w.things.give(w, h, "battery", 1) == 0)
	kit.ok("and takes two places", h.bag.filter(func(b): return b.get("thing", "") == "battery").size() == 2 and w.things.has(h, "battery") == 1)
	kit.ok("a second one doesn't", w.things.give(w, h, "battery", 1) == 1)
	var second: int = h.bag.find_custom(func(b): return b.get("thing", "") == "battery" and b.count == 0)
	kit.ok("dropped by either place", w.things.drop(w, h, second) == "" and h.bag.all(func(b): return b.get("thing", "") != "battery") and w.s.things.values().filter(func(t): return t.thing == "battery").size() == 1)
	w.s.things = {}
	for list in [h.bag, h.pack.get("holds", [])]:
		for n in list.size():
			if list[n].is_empty() and not (list == h.bag and n == second):
				list[n] = {"thing": "tin", "count": 1}
	kit.ok("with one place left it doesn't fit", w.things.give(w, h, "battery", 1) == 1)
	for n in h.bag.size():
		h.bag[n] = {}
	w.things.give(w, h, "battery", 1)
	w.wish("p1", {"do": "use", "target": "post_van"})		# a plain click
	kit.run(w, 5.0)
	kit.ok("four seconds and it is in", car.needs == "" and w.things.has(h, "battery") == 0 and h.bag.all(func(b): return b.is_empty()))
	w.doors.swing(w, "yard_gate", false, "")
	w.wish("p1", {"do": "use", "target": "post_van", "how": "in"})
	kit.run(w, 3.0)
	kit.ok("somebody else's seat isn't the wheel", h.get("car", "") == "post_van" and car.driver == "")
	w.wish("p1", {"do": "go", "at": [0, 300]})
	kit.run(w, 1.0)
	kit.ok("whoever wants to go somewhere takes it", car.driver == "p1")
	kit.run(w, 2.0)
	kit.ok("the cold engine turns over", h.get("car", "") == "post_van" and car.mode == "starting")
	var took: float = kit.until(w, 40.0, func(): return car.engine)
	kit.ok("for twenty seconds", took > 12.0 and took < 21.0)
	w.wish("p1", {"do": "go", "at": [0, 300]})
	kit.run(w, 12.0)
	kit.ok("and a shut gate doesn't stop it", w.s.doors.yard_gate.broken and car.at.y > 225.0)
	kit.ok("which costs it something", car.health < 100.0)
	_close(made)


func _tied() -> void:
	var made := _alone()
	var w = made[0]
	var h: Dictionary = w.s.heroes.p1
	_put(w, Vector2(-12.2, 159.4), Vector2(-13.4, 159.4))
	kit.ok("he lies there and the lamp is on", w.s.lit.has("no_15") and w.view("p1").seen.get("tied", {}).get("state", "") == "lying" and w.s.tied.is == "looks")
	w.wish("p1", {"do": "use", "target": "battery"})
	kit.run(w, 5.0)
	kit.ok("without its battery the lamp is out, and he calls", w.things.has(h, "battery") == 1 and not w.s.lit.has("no_15") and w.s.tied.is == "calls")
	kit.run(w, 20.0)
	kit.ok("they come because of it", w.s.tied.brought >= 3)
	_put(w, Vector2(-12.2, 159.4), Vector2(-13.4, 159.4))
	var hand = w.view("p1").at_hand
	kit.ok("one may leave him the torch", hand != null and hand.target == "tied" and hand.verbs[0].can)
	w.wish("p1", {"do": "use", "target": "tied", "how": "leave_torch"})
	kit.run(w, 2.0)
	var brought: int = w.s.tied.brought
	kit.run(w, 15.0)
	kit.ok("he falls quiet, and the torch is gone", w.s.tied.is == "torch" and w.s.tied.brought == brought and w.things.has(h, "torch") == 0)
	_close(made)


func _liar() -> void:
	var made := _alone()
	var w = made[0]
	var i: Dictionary = w.s.infected.liar_1
	var from: Vector2 = i.at
	_put(w, from + Vector2(0, 14), from)
	from = i.at
	kit.run(w, 6.0)
	var v: Dictionary = w.view("p1")
	kit.ok("looked at, he lies like any dead one", i.at.distance_to(from) < 0.1 and v.seen.liar_1.state == "dead")
	var other: Dictionary = v.seen.get("body_3", v.seen.liar_1)
	kit.ok("and nobody is told what he is", v.seen.liar_1.type == "stander" and v.seen.liar_1.act == other.act and v.seen.liar_1.get("doubt") == true and not str(v).contains('"liar"'))
	w.wish("p1", {"do": "look", "at": [from.x, from.y + 40]})
	kit.run(w, 5.0)
	kit.ok("not looked at, he crawls", i.at.distance_to(from) > 3.0)
	w.wish("p1", {"do": "look", "at": [from.x, from.y]})
	kit.run(w, 0.8)
	var now: Vector2 = i.at
	kit.run(w, 3.0)
	kit.ok("and stops when somebody turns round", i.at.distance_to(now) < 0.1)
	w.wish("p1", {"do": "look", "at": [from.x, from.y + 40]})
	var near: float = kit.until(w, 20.0, func(): return w.s.heroes.p1.seen.has("liar_1"))
	var held: float = kit.until(w, 20.0, func(): return w.s.heroes.p1.state == "grabbed")
	kit.ok("close by one notices him, a moment before he holds on", near < 20.0 and held > 1.0 and held < 20.0)
	w.infected.hurt(w, i, 40.0, w.s.heroes.p1.at, "p1", 0.5, 0.3)
	kit.run(w, 0.3)
	kit.ok("one blow ends it", i.state == "dead" and w.s.heroes.p1.state == "up")
	# a real dead one, struck to be sure
	var body: Dictionary = w.s.infected.body_1
	_put(w, body.at + Vector2(1.2, 0), body.at)
	kit.ok("one may strike the dead", w.view("p1").seen.body_1.get("doubt") == true and w.wish("p1", {"do": "attack", "target": "body_1"}) == "")
	kit.run(w, 4.0)
	kit.ok("once, and then knows", not body.doubt and w.s.heroes.p1.want.is_empty() and not w.view("p1").seen.body_1.has("doubt"))
	_close(made)
