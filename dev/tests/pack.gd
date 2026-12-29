extends SceneTree
## The backpack: found, worn, filled, dug in, changed, dropped, shared, saved and taken along.

var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	for t in [_worn, _no_better, _filled, _moved, _changed, _dropped, _shared, _two_at_once, _down, _laden, _kept, _onward, _heavy, _strange]:
		t.call()
	kit.done(self)


func _field(things := [], more := {}) -> Dictionary:
	var f := {"things": things}
	f.merge(more)
	return kit.field(f)


func _hands(w, id := "p1") -> void:
	kit.until(w, 8.0, func(): return w.s.heroes[id].doing.is_empty() and w.s.heroes[id].want.is_empty())


func _lies(w, thing: String) -> String:
	for id in w.s.things:
		if w.s.things[id].thing == thing:
			return id
	return ""


func _fill(w, h: Dictionary) -> void:
	for n in h.bag.size():
		h.bag[n] = {"thing": ["overshoes", "crowbar", "spade", "torch", "stim", "bottle"][n], "count": 1 if n < 5 else 2}


func _worn() -> void:
	var w = kit.world(_field([{"thing": "satchel", "at": [3, 0]}]))
	var h: Dictionary = w.s.heroes.p1
	kit.ok("none at the beginning", w.view("p1").me.pack == null and w.wish("p1", {"do": "pack", "n": 0}) != "")
	kit.run(w, 0.5)
	var id := _lies(w, "satchel")
	kit.ok("a right click on it", w.wish("p1", {"do": "use", "target": id, "how": ""}) == "")
	kit.until(w, 5.0, func(): return not h.pack.is_empty())
	kit.ok("puts it on", h.pack.thing == "satchel" and h.pack.holds.size() == 3 and w.s.things.is_empty())
	kit.ok("in a place of its own", h.bag.size() == 6 and w.view("p1").me.pack.holds == [null, null, null])
	kit.ok("counts as something they have", w.things.has(h, "satchel") == 1)


## The key for what is beside you never changes one bag for another that holds no more. A click on it still does.
func _no_better() -> void:
	for kind in [["satchel", true], ["satchel", false]]:
		var w = kit.world(_field([{"thing": "satchel", "at": [0.5, 0.0]}]))
		var h: Dictionary = w.s.heroes.p1
		w.pack.put_on(w, h, "satchel", [])
		kit.run(w, 0.3)
		var id := _lies(w, "satchel")
		if kind[1]:
			w.s.things[id].holds = [{"thing": "tin", "count": 1}, {}, {}]
		var hand = w.things.at_hand(w, h)
		if kind[1]:
			kit.ok("the key takes what is in a bag no better", hand != null and hand.target == id and hand.verbs.all(func(x): return x.how != "take"))
		else:
			kit.ok("and doesn't offer an empty one", hand == null or hand.target != id)
			kit.ok("a click on it still can", w.things.verbs(w, h, id).any(func(x): return x.how == "take"))


func _filled() -> void:
	var w = kit.world(_field())
	var h: Dictionary = w.s.heroes.p1
	_fill(w, h)
	kit.ok("full without one", w.things.give(w, h, "tin", 1) == 1)
	w.things.give(w, h, "rucksack", 1)
	w.news("p1")
	w.things._found(w, h, "tin", 2)
	kit.ok("then it goes into the backpack", w.things.has(h, "tin") == 2 and h.pack.holds[0].thing == "tin")
	kit.ok("and the note says so", w.news("p1").any(func(n): return n.kind == "found" and n.get("pack", false)))
	h.bag[5] = {}
	w.things._found(w, h, "parts", 1)
	kit.ok("pockets first", h.bag[5].get("thing", "") == "parts" and not w.news("p1").any(func(n): return n.get("pack", false)))
	kit.ok("a key in it opens a door as well", w.things.give(w, h, "chemist_key", 1) == 0 and w.things.has(h, "chemist_key") == 1 and w.things._dig(w, h, "chemist_key") > 1.0)
	w.things.spend(h, "tin", 2)
	kit.ok("used up from there", w.things.has(h, "tin") == 0 and h.pack.holds[0].is_empty())
	h.weapon = {"id": "pistol", "rounds": 3}
	h.other = {"id": "spade", "rounds": 0}
	w.things.give(w, h, "pistol", 1, 5)
	kit.ok("a weapon keeps its rounds", h.pack.holds.any(func(b): return b.get("thing", "") == "pistol" and b.get("rounds", 0) == 5))


func _moved() -> void:
	var w = kit.world(_field())
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "rucksack", 1)
	h.bag[0] = {"thing": "tin", "count": 2}
	kit.ok("into it", w.wish("p1", {"do": "pack", "n": 0}) == "")
	_hands(w)
	kit.ok("it is in there", h.bag[0].is_empty() and h.pack.holds[0].thing == "tin")
	kit.ok("out again", w.wish("p1", {"do": "pack", "n": 6}) == "" and w.view("p1").me.doing.what == "pack_out")
	kit.run(w, 1.0)
	kit.ok("that takes a moment", not h.pack.holds[0].is_empty())
	_hands(w)
	kit.ok("then it is in a pocket", h.bag[0].thing == "tin" and h.pack.holds[0].is_empty())
	w.wish("p1", {"do": "pack", "n": 0})
	kit.run(w, 0.2)
	w.wish("p1", {"do": "go", "at": [3, 0]})
	kit.run(w, 1.0)
	kit.ok("an order breaks it off", h.bag[0].thing == "tin")
	_fill(w, h)
	h.pack.holds[2] = {"thing": "dressing", "count": 1}
	kit.ok("full pockets say no", w.wish("p1", {"do": "pack", "n": 8}) != "")
	kit.ok("but two can change places", w.wish("p1", {"do": "pack", "n": 8, "into": 1}) == "")
	_hands(w)
	kit.ok("and did", h.bag[1].thing == "dressing" and h.pack.holds[2].thing == "crowbar")
	kit.ok("the same thing goes on top", h.bag[1].count == 1)
	h.pack.holds[4] = {"thing": "dressing", "count": 2}
	w.wish("p1", {"do": "pack", "n": 10, "into": 1})
	_hands(w)
	kit.ok("as much as fits, the rest stays", h.bag[1].count == 2 and h.pack.holds[4].count == 1)
	kit.ok("something can be thrown out of it", w.wish("p1", {"do": "drop", "n": 8}) == "" and h.pack.holds[2].is_empty() and _lies(w, "crowbar") != "")


func _changed() -> void:
	var w = kit.world(_field([{"thing": "rucksack", "at": [2, 0]}]))
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "satchel", 1)
	h.pack.holds = [{"thing": "tin", "count": 2}, {"thing": "bottle", "count": 1}, {}]
	kit.run(w, 0.5)
	w.wish("p1", {"do": "use", "target": _lies(w, "rucksack"), "how": ""})
	_hands(w)
	kit.ok("a better one takes everything over", h.pack.thing == "rucksack" and w.things.has(h, "tin") == 2 and w.things.has(h, "bottle") == 1 and h.pack.holds.size() == 6)
	kit.ok("the old one stays there, empty", w.s.things[_lies(w, "satchel")].at.distance_to(Vector2(2, 0)) < 0.1 and w.pack.is_empty(w.s.things[_lies(w, "satchel")]))
	# five things, a key and rounds in it, and one pocket free
	_fill(w, h)
	h.bag[5] = {}
	h.pack.holds = [{"thing": "bottle", "count": 2}, {"thing": "tin", "count": 1}, {"thing": "chemist_key", "count": 1}, {"thing": "pistol", "count": 1, "rounds": 4}, {"thing": "pistol_rounds", "count": 20}, {"thing": "parts", "count": 1}]
	h.weapon = {"id": "pistol", "rounds": 7}
	kit.run(w, 0.5)
	w.news("p1")
	var before: int = w.s.things.size()
	w.wish("p1", {"do": "use", "target": _lies(w, "satchel"), "how": ""})
	_hands(w)
	kit.ok("a smaller one is put on at once", h.pack.thing == "satchel" and h.pack.holds.size() == 3)
	kit.ok("what matters most is still there", ["chemist_key", "pistol", "pistol_rounds"].all(func(t): return h.pack.holds.any(func(b): return b.get("thing", "") == t)))
	kit.ok("the free pocket is used first", h.bag[5].get("thing", "") == "tin")
	kit.ok("the weapon in the hands stays", h.weapon == {"id": "pistol", "rounds": 7})
	var lies: Array = w.s.things.values().filter(func(t): return t.thing in ["bottle", "parts"])
	kit.ok("the rest lies at their feet", lies.size() == 2 and lies.all(func(t): return t.at.distance_to(h.at) < 1.2) and lies[0].at.distance_to(lies[1].at) > 0.4)
	kit.ok("with nothing lost", w.s.things.values().any(func(t): return t.thing == "bottle" and t.count == 2) and w.s.things.size() == before + 2)
	kit.ok("the old one is empty", w.pack.is_empty(w.s.things[_lies(w, "rucksack")]))
	kit.ok("and a line says what fell", w.news("p1").any(func(n): return "On the ground" in str(n.get("text", "")) and "bottle" in str(n.text) and "Parts" in str(n.text)))
	kit.run(w, 0.3)
	kit.ok("they see it lying there", w.view("p1").things.values().any(func(t): return t.thing == "parts"))
	h.pack.holds = [{"thing": "crowbar", "count": 1}, {}, {}]
	h.bag[1] = {}
	var had: int = w.s.things.size()
	w.pack.found(w, h, "satchel")
	kit.ok("one that is no better isn't worn by itself", h.pack.holds[0].thing == "crowbar" and w.s.things.size() == had + 1)
	w.pack.found(w, h, "mountain_pack")
	kit.ok("a better one is", h.pack.thing == "mountain_pack" and w.things.has(h, "crowbar") == 1)


func _dropped() -> void:
	var w = kit.world(_field())
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "rucksack", 1)
	h.pack.holds[3] = {"thing": "pistol", "count": 1, "rounds": 4}
	kit.ok("off the back", w.wish("p1", {"do": "pack", "how": "drop"}) == "" and h.pack.is_empty())
	kit.run(w, 0.5)
	var id := _lies(w, "rucksack")
	kit.ok("it lies there, and is known as one's own", w.view("p1").things[id].get("mine", false) and w.view("p1").things[id].get("full", false))
	w.wish("p1", {"do": "go", "at": [10, 0]})
	kit.run(w, 6.0)
	w.wish("p1", {"do": "use", "target": id, "how": ""})
	_hands(w)
	kit.ok("taken up again as it was", h.pack.holds[3] == {"thing": "pistol", "count": 1, "rounds": 4})


func _shared() -> void:
	var w = kit.world(_field(), ["driver", "medic"])
	var a: Dictionary = w.s.heroes.p1
	var b: Dictionary = w.s.heroes.p2
	w.things.give(w, a, "satchel", 1)
	a.pack.holds[0] = {"thing": "tin", "count": 2}
	a.pack.holds[1] = {"thing": "stim", "count": 1}
	kit.run(w, 0.5)
	kit.ok("others see it on them", w.view("p2").seen.p1.look.get("pack", "") == "satchel")
	w.hero.fall(w, a)
	kit.run(w, 0.3)
	var verbs: Array = w.things.verbs(w, b, "p1").map(func(v): return v.how)
	kit.ok("getting them up comes first", verbs[0] == "help" and "from_pack" in verbs)
	w.wish("p2", {"do": "use", "target": "p1", "how": "from_pack"})
	kit.until(w, 6.0, func(): return not b.choice.is_empty())
	kit.ok("one can take something out", w.view("p2").choice.answers == ["All of it", "Tin of peaches", "Stim"])
	w.wish("p2", {"do": "choose", "id": b.choice.id, "n": 2})
	kit.ok("it changes hands", w.things.has(b, "stim") >= 1 and w.things.has(a, "stim") == 0 and b.choice.answers.size() == 2)
	w.wish("p2", {"do": "choose", "id": b.choice.id, "n": 0})
	kit.ok("all of it, and it is over", w.things.has(b, "tin") == 2 and b.choice.is_empty() and w.pack.is_empty(a.pack))


func _two_at_once() -> void:
	var w = kit.world(_field([{"thing": "satchel", "at": [2, 1]}]), ["driver", "medic"])
	var a: Dictionary = w.s.heroes.p1
	var b: Dictionary = w.s.heroes.p2
	kit.run(w, 0.5)
	var id := _lies(w, "satchel")
	for p in ["p1", "p2"]:
		w.wish(p, {"do": "use", "target": id, "how": ""})
	kit.run(w, 5.0)
	kit.ok("only one gets it", int(a.pack.is_empty()) + int(b.pack.is_empty()) == 1 and w.s.things.is_empty())
	# both reach into the same one
	var c = kit.world(_field([{"thing": "rucksack", "at": [2, 1]}]), ["driver", "medic"])
	a = c.s.heroes.p1
	b = c.s.heroes.p2
	id = _lies(c, "rucksack")
	c.s.things[id].holds = [{"thing": "tin", "count": 1}, {}, {}, {}, {}, {}]
	for h in [a, b]:
		c.things.give(c, h, "satchel", 1)
	kit.run(c, 0.5)
	for p in ["p1", "p2"]:
		c.wish(p, {"do": "use", "target": id, "how": "from_pack"})
	kit.until(c, 6.0, func(): return not a.choice.is_empty() and not b.choice.is_empty())
	kit.ok("the first one gets it", c.wish("p1", {"do": "choose", "id": a.choice.id, "n": 1}) == "")
	kit.ok("the second one hears that it is gone", c.wish("p2", {"do": "choose", "id": b.choice.id, "n": 1}) != "")
	kit.ok("and there is still one of it", c.things.has(a, "tin") + c.things.has(b, "tin") == 1 and b.choice.is_empty())


func _down() -> void:
	var w = kit.world(_field(), ["driver", "medic"])
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "satchel", 1)
	h.pack.holds[0] = {"thing": "stim", "count": 1}
	w.hero.fall(w, h)
	kit.ok("it stays on whoever falls", h.pack.thing == "satchel")
	kit.ok("nothing else out of it then", w.wish("p1", {"do": "pack", "n": 6}) != "" and w.wish("p1", {"do": "pack", "how": "drop"}) != "")
	kit.ok("but a stim, only later", w.wish("p1", {"do": "pocket", "n": 6}) == "" and h.doing.seconds > w.numbers.down.stim + 1.0)
	kit.until(w, 6.0, func(): return h.state == "up")
	kit.ok("up again", h.state == "up" and h.pack.holds[0].is_empty())


func _laden() -> void:
	for level in ["easy", "hard"]:
		var far := []
		for n in [3, 4]:
			var w = kit.world(_field())
			var h: Dictionary = w.s.heroes.p1
			w.s.level = level
			w.things.give(w, h, "rucksack", 1)
			for k in n:
				h.pack.holds[k] = {"thing": "crowbar", "count": 1}
			w.wish("p1", {"do": "go", "at": [40, 0], "run": true})
			kit.run(w, 3.0)
			far.append(h.at.x)
			if n == 4:
				kit.ok("%s: the card says it only where it matters" % level, ("laden" in w.view("p1").me.conditions) == (level == "hard"))
		kit.ok("%s: a full one %s" % [level, "makes no difference" if level == "easy" else "makes one slower"], absf(far[0] - far[1]) < 0.05 if level == "easy" else far[1] < far[0] * 0.93)


func _kept() -> void:
	var keep = kit.lib.of("rules/keeping")
	var f := _field([{"thing": "mountain_pack", "at": [2, 0]}])
	var w = kit.world(f)
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "satchel", 1)
	h.pack.holds[1] = {"thing": "pistol", "count": 1, "rounds": 2}
	w.things.lay(w, "rucksack", 1, Vector2(1, 1), {"holds": [{}, {"thing": "tin", "count": 1}, {}, {}, {}, {}], "owner": "p1"})
	kit.run(w, 0.5)
	var d: Dictionary = JSON.parse_string(JSON.stringify(1)) if false else {}
	d = keep.save(w)
	var v = kit.world(f)
	kit.ok("a save goes on", keep.load_state(v, d) == "")
	kit.ok("with everything in it", v.s.heroes.p1.pack == h.pack and v.s.things[_lies(v, "rucksack")].holds[1].thing == "tin")
	for who in [d.now.heroes, d.stove.heroes]:
		for x in who.values():
			x.erase("pack")
	v = kit.world(f)
	kit.ok("an old one without any, too", keep.load_state(v, d) == "" and v.s.heroes.p1.pack == {})
	for bad in [{"thing": "tin", "holds": []}, {"thing": "satchel", "holds": [{}, {}]}, {"thing": "satchel", "holds": [{}, {}, {"thing": "rucksack", "count": 1}]}, {"thing": 5, "holds": []}, {"thing": "satchel"}, {"thing": "satchel", "holds": [{}, {}, {"thing": "nothing", "count": 1}]}]:
		d = keep.save(w)
		d.now.heroes.p1.pack = bad
		v = kit.world(f)
		kit.ok("a wrong one is refused: %s" % [bad], keep.load_state(v, d) != "")


func _onward() -> void:
	var on = kit.lib.of("rules/onward")
	var w = kit.world(_field())
	w.things.give(w, w.s.heroes.p1, "rucksack", 1)
	w.s.heroes.p1.pack.holds[0] = {"thing": "tin", "count": 2}
	var kept: Dictionary = on.keep(w)
	var v = kit.world(_field())
	on.bring(v, kept)
	kit.ok("goes along into the next scene", v.s.heroes.p1.pack.thing == "rucksack" and v.things.has(v.s.heroes.p1, "tin") == 2)
	w.wish("p1", {"do": "pack", "how": "drop"})
	v = kit.world(_field())
	on.bring(v, on.keep(w))
	kit.ok("also one that was left lying", v.s.heroes.p1.pack.get("thing", "") == "rucksack" and v.things.has(v.s.heroes.p1, "tin") == 2)
	kept.heroes.p1.erase("pack")
	v = kit.world(_field())
	on.bring(v, kept)
	kit.ok("and what was kept before there were any", v.s.heroes.p1.pack == {})


func _heavy() -> void:
	var w = kit.world(_field())
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "satchel", 1)
	for n in 5:
		h.bag[n] = {"thing": "tin", "count": 2}
	kit.ok("a battery goes into the backpack whole", w.things.give(w, h, "battery", 1) == 0 and h.pack.holds.filter(func(b): return b.get("thing", "") == "battery").size() == 2)
	kit.ok("not into one free pocket", w.wish("p1", {"do": "pack", "n": 6}) != "" and w.things.has(h, "battery") == 1)
	h.bag[0] = {}
	w.wish("p1", {"do": "pack", "n": 7})
	_hands(w)
	kit.ok("into two", w.pack.is_empty(h.pack) and w.things.has(h, "battery") == 1 and h.bag.filter(func(b): return b.get("thing", "") == "battery").size() == 2)
	kit.ok("only one at a time", w.things.give(w, h, "battery", 1) == 1)


## Wishes at random: nothing is ever lost or made.
func _strange() -> void:
	var dice := RandomNumberGenerator.new()
	var good := true
	for round_ in 12:
		dice.seed = round_
		var w = kit.world(_field([{"thing": "satchel", "at": [1, 0]}, {"thing": "rucksack", "at": [0, 1]}, {"thing": "mountain_pack", "at": [1, 1]}]), ["driver", "medic"])
		for h in w.s.heroes.values():
			for n in 6:
				h.bag[n] = [{}, {"thing": "tin", "count": 1}, {"thing": "bottle", "count": 2}, {"thing": "crowbar", "count": 1}][dice.randi() % 4]
		var before := _all(w)
		for k in 400:
			var p := "p%d" % (1 + dice.randi() % 2)
			var h: Dictionary = w.s.heroes[p]
			var all: Array = w.s.things.keys() + ["p1", "p2", ""]
			w.wish(p, [{"do": "pack", "n": dice.randi_range(-2, 17)}, {"do": "pack", "n": dice.randi_range(0, 14), "into": dice.randi_range(-1, 16)}, {"do": "pack", "how": "drop"},
				{"do": "use", "target": all[dice.randi() % all.size()], "how": ["", "take", "from_pack"][dice.randi() % 3]}, {"do": "drop", "n": dice.randi_range(0, 14)},
				{"do": "choose", "id": h.choice.get("id", ""), "n": dice.randi_range(0, 5)}][dice.randi() % 6])
			kit.run(w, dice.randf_range(0.1, 2.5))
		if _all(w) != before:
			good = false
			print(round_, " ", before, " ", _all(w))
	kit.ok("whatever is pressed, nothing is lost and nothing is made", good)


func _all(w) -> Dictionary:
	var out := {}
	var add := func(thing: String, count: int): out[thing] = out.get(thing, 0) + count
	for h in w.s.heroes.values():
		for b in h.bag + h.pack.get("holds", []):
			if not b.is_empty():
				add.call(b.thing, b.count)
		for x in [h.weapon, h.other]:
			if not x.is_empty():
				add.call(x.id, 1)
		if not h.pack.is_empty():
			add.call(h.pack.thing, 1)
	for t in w.s.things.values():
		add.call(t.thing, t.count)
		for b in t.get("holds", []):
			if not b.is_empty():
				add.call(b.thing, b.count)
	var keys := out.keys()
	keys.sort()
	var sorted := {}
	for k in keys:
		sorted[k] = out[k]
	return sorted
