extends SceneTree
## Boots of cars: searching and opening are one thing, two at one boot, saves, the next scene. And the bag at the beginning,
## and a gun that is handed over. godot --headless --path . --script dev/tests/boots.gd

var kit = load("res://dev/tests/kit.gd").new()
var lib = kit.lib


func _init() -> void:
	_spot()
	_car()
	_strange()
	_saved()
	_onward()
	_arms()
	kit.done(self)


func _all(w) -> Dictionary:
	var out := {}
	var lists := []
	for h in w.s.heroes.values():
		lists += [h.bag, h.pack.get("holds", [])]
		for x in [h.weapon, h.other]:
			if not x.is_empty():
				out[x.id] = out.get(x.id, 0) + 1
	for b in w.s.boots.values():
		lists.append(b.holds)
	for t in w.s.things.values():
		out[t.thing] = out.get(t.thing, 0) + t.count
	for l in lists:
		for b in l:
			if not b.is_empty():
				out[b.thing] = out.get(b.thing, 0) + b.count
	out.erase("")
	for k in out.keys():
		if out[k] == 0:
			out.erase(k)
	return out


func _close(all: Array) -> void:
	for n in range(all.size() - 1, 0, -1):
		if all[n] != null and all[n].has_method("close"):
			all[n].close()


func _boot_field(holds: Array) -> Dictionary:
	return kit.field({"pack": "satchel", "spots": [{"id": "car", "kind": "search", "boot": 6, "at": [2, 0], "label": "Boot of the car", "seconds": 4, "loud": 5, "holds": holds}],
		"course": [{"id": "x", "when": {"done": "car"}, "do": [{"flag": "opened"}]}]})


func _spot() -> void:
	var w = kit.world(_boot_field([{"thing": "tin", "count": 2}, {"thing": "crowbar", "count": 1}]), ["driver", "medic"])
	var h: Dictionary = w.s.heroes.p1
	kit.ok("everybody begins with a satchel", h.pack.thing == "satchel" and h.pack.holds.size() == 3)
	kit.ok("a boot far away isn't open", w.wish("p1", {"do": "boot", "n": 40}) != "")
	kit.run(w, 0.3)
	kit.ok("offers to open it", w.view("p1").spots.car.kind == "boot" and w.wish("p1", {"do": "use", "target": "car", "how": ""}) == "")
	kit.until(w, 6.0, func(): return h.boot != "")
	kit.run(w, 0.1)
	var v: Dictionary = w.view("p1")
	kit.ok("it is open", h.boot == "car" and v.me.boot.holds[0].thing == "tin" and v.me.boot.name == "Boot of the car" and w.s.flags.has("opened"))
	var shape = lib.of("together/shape")
	kit.ok("fits what travels", shape.fits(v.me, shape.VIEW.me))
	kit.ok("one click", w.wish("p1", {"do": "boot", "n": 40}) == "" and w.things.has(h, "tin") == 2 and w.s.boots.car.holds[0].is_empty())
	kit.ok("twice is too often", w.wish("p1", {"do": "boot", "n": 40}) != "")
	kit.ok("and back into a certain place", w.wish("p1", {"do": "boot", "n": 0, "into": 45}) == "" and w.s.boots.car.holds[5].thing == "tin" and w.things.has(h, "tin") == 0)
	h.bag[0] = {"thing": "battery", "count": 1}
	h.bag[1] = {"thing": "battery", "count": 0}
	kit.ok("what the way on needs stays with you", w.wish("p1", {"do": "boot", "n": 0}) != "" and w.things.has(h, "battery") == 1)
	h.bag[0] = {}
	h.bag[1] = {}
	# both reach for it in the same moment
	w.wish("p2", {"do": "use", "target": "car", "how": "boot"})
	kit.until(w, 8.0, func(): return w.s.heroes.p2.boot != "")
	kit.ok("two at one boot", w.s.heroes.p2.boot == "car" and h.boot == "car")
	var a: String = w.wish("p1", {"do": "boot", "n": 45})
	var b: String = w.wish("p2", {"do": "boot", "n": 45})
	kit.ok("only one gets it", a == "" and b != "" and w.things.has(h, "tin") == 2 and w.things.has(w.s.heroes.p2, "tin") == 0)
	kit.ok("everything at once", w.wish("p2", {"do": "boot", "how": "all"}) == "" and w.s.heroes.p2.weapon.id == "crowbar" and w.boots.is_empty(w, "car"))
	kit.ok("it shows that nothing is in it", w.view("p2").spots.car.searched)
	w.wish("p1", {"do": "go", "at": [-12, 0]})
	kit.run(w, 4.0)
	kit.ok("shuts when one walks off", h.boot == "" and w.view("p1").me.boot == null)


func _car() -> void:
	var all: Array = kit.scene_with_all("day_before", 2)
	var w = all[0]
	var town = all[1]
	var h: Dictionary = w.s.heroes.p1
	h.at = town.traffic.door("patrol")
	w.body.put("p1", "hero", h.at, 0.0, {"role": h.role})
	kit.run(w, 0.4)
	kit.ok("walks there and opens it", w.wish("p1", {"do": "use", "target": "patrol", "how": "boot"}) == "")
	kit.until(w, 6.0, func(): return h.boot != "")
	kit.ok("their own car is empty and theirs", h.boot == "patrol" and w.boots.is_empty(w, "patrol") and w.s.boots.patrol.holds.size() == 9)
	h.bag[2] = {"thing": "tin", "count": 2}
	kit.ok("something goes in", w.wish("p1", {"do": "boot", "n": 2}) == "" and w.s.boots.patrol.ours)
	w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
	kit.until(w, 8.0, func(): return h.get("car", "") != "")
	kit.run(w, 0.2)
	w.wish("p1", {"do": "boot", "how": "shut"})
	kit.run(w, 0.1)
	var hand = w.view("p1").at_hand
	kit.ok("from the seat, too", hand != null and hand.verbs.any(func(v): return v.how == "boot") and w.wish("p1", {"do": "use", "target": "patrol", "how": "boot"}) == "" and h.boot == "patrol")
	kit.ok("and out of it", w.wish("p1", {"do": "boot", "n": 40}) == "" and w.things.has(h, "tin") == 2)
	w.wish("p1", {"do": "boot", "n": h.bag.find_custom(func(b): return b.get("thing", "") == "tin")})
	var kept: Dictionary = lib.of("rules/onward").keep(w)
	kit.ok("goes along", kept.boot.size() == 1 and kept.boot[0].thing == "tin")
	town.traffic.cars.patrol.state = "burnt"
	kit.run(w, 0.1)
	kit.ok("gone with a burnt car", h.boot == "" and lib.of("rules/onward").keep(w).boot.is_empty())
	_close(all)


## Wishes at random: nothing is ever lost or made.
func _strange() -> void:
	var dice := RandomNumberGenerator.new()
	var good := true
	for round_ in 12:
		dice.seed = round_
		var w = kit.world(_boot_field([{"thing": "tin", "count": 2}, {"thing": "crowbar", "count": 1}, {"thing": "battery", "count": 1}, {"thing": "pistol", "count": 1}]), ["driver", "medic"])
		for h in w.s.heroes.values():
			for n in 6:
				h.bag[n] = [{}, {"thing": "tin", "count": 1}, {"thing": "bottle", "count": 2}, {"thing": "crowbar", "count": 1}][dice.randi() % 4]
		w.boots.of(w, "car")
		var before := _all(w)
		for k in 300:
			var p := "p%d" % (1 + dice.randi() % 2)
			if dice.randi() % 3 == 0:
				w.s.heroes[p].at = Vector2(1, 0)
				w.body.put(p, "hero", Vector2(1, 0), 0.0, {"role": "driver"})
				w.s.heroes[p].boot = "car"
			w.wish(p, [{"do": "boot", "n": dice.randi_range(-2, 50)}, {"do": "boot", "n": dice.randi_range(0, 48), "into": dice.randi_range(-2, 50)}, {"do": "boot", "how": "all"} if dice.randi() % 6 == 0 else {"do": "swap"}, {"do": "pack", "n": dice.randi_range(0, 9)}, {"do": "drop", "n": dice.randi_range(0, 9)}][dice.randi() % 5])
			if dice.randi() % 4 == 0:
				kit.run(w, 0.1)
		if _all(w) != before:
			good = false
			print(round_, before, _all(w))
	kit.ok("300 wishes at random, 12 times: nothing lost, nothing made", good)


func _saved() -> void:
	var w = kit.world(_boot_field([{"thing": "tin", "count": 2}]))
	w.boots.of(w, "car").holds[3] = {"thing": "pistol", "count": 1, "rounds": 3}
	var keeping = lib.of("rules/keeping")
	var d: Dictionary = keeping.save(w)
	var v = kit.world(_boot_field([{"thing": "tin", "count": 2}]))
	kit.ok("a save has them", keeping.load_state(v, d) == "" and v.s.boots.car.holds[3].rounds == 3)
	var old: Dictionary = d.duplicate(true)
	for n in ["now", "stove"]:
		old[n].erase("boots")
		old[n].heroes.p1.erase("boot")
	v = kit.world(_boot_field([{"thing": "tin", "count": 2}]))
	kit.ok("one from before there were any goes on", keeping.load_state(v, old) == "" and v.s.boots.is_empty())
	var bad: Dictionary = d.duplicate(true)
	bad.now.boots.car.holds[0] = {"thing": "nothing", "count": 5}
	kit.ok("a damaged one doesn't", keeping.load_state(kit.world(_boot_field([])), bad) != "")


func _onward() -> void:
	var on = lib.of("rules/onward")
	var kept := {"next": "field", "heroes": {}, "crew": {}, "boot": [{"thing": "tin", "count": 2}, {"thing": "rucksack", "count": 1}, {"thing": "nothing", "count": 1}, {"thing": "pistol", "count": 1, "rounds": 2}]}
	var w = kit.world(kit.field({"pack": "satchel"}))
	var whole: Dictionary = on.whole(w, kept)
	kit.ok("only what can be true", whole.boot.size() == 2)
	on.bring(w, whole)
	var box: String = w.s.boots.keys()[0]
	kit.ok("a scene without a car has a box", w.s.things[box].thing == "car_box" and w.s.boots[box].holds[1].rounds == 2)
	kit.run(w, 0.3)
	w.wish("p1", {"do": "use", "target": box, "how": ""})
	kit.until(w, 5.0, func(): return w.s.heroes.p1.boot != "")
	kit.ok("which one looks into", w.s.heroes.p1.boot == box and w.wish("p1", {"do": "boot", "how": "all"}) == "" and w.things.has(w.s.heroes.p1, "tin") == 2)
	var all: Array = kit.scene_with_all("the_van", 1, 1)
	on.bring(all[0], whole)
	kit.ok("one with a car has it in there", all[0].s.boots.post_van.holds[0].thing == "tin")
	_close(all)


func _arms() -> void:
	# somebody who comes with both hands and every pocket full
	var w = kit.world(kit.field({"pack": "satchel"}))
	var h: Dictionary = w.s.heroes.p1
	h.weapon = {"id": "spade", "rounds": 0}
	h.other = {"id": "crowbar", "rounds": 0}
	for list in [h.bag, h.pack.holds]:
		for n in list.size():
			list[n] = {"thing": "bottle", "count": 2}
	w.news("p1")
	w.things.hand_out(w, h, [["pistol", 1], ["pistol_rounds", 16]], true)
	var told: Array = w.news("p1")
	kit.ok("the gun is in the hand", h.weapon.id == "pistol" and h.weapon.rounds == 8 and h.other.id == "spade")
	kit.ok("the rest lies there", w.s.things.values().any(func(t): return t.thing == "crowbar") and w.s.things.values().any(func(t): return t.thing == "pistol_rounds" and t.count == 16))
	kit.ok("and they hear of it", told.any(func(e): return e.kind == "found" and e.thing == "pistol") and told.any(func(e): return e.kind == "no"))
	w.things.hand_out(w, h, [["pistol", 1]], true)
	kit.ok("no second one", w.things.has(h, "pistol") == 1)
	h.weapon.id = "pistol_quiet"
	w.things.hand_out(w, h, [["pistol", 1], ["spade", 1]])
	kit.ok("also not beside the muffled one", h.weapon.id == "pistol_quiet" and w.things.has(h, "pistol") == 0 and w.things.has(h, "spade") == 1)
	var home: Array = kit.scene_with_all("echo_home")
	kit.ok("the Safehouse started by itself gives one", home[0].s.heroes.p1.weapon.id == "pistol" and home[0].things.has(home[0].s.heroes.p1, "pistol_rounds") == 24)
	var kept: Dictionary = lib.of("rules/onward").keep(home[0])
	_close(home)
	kept.heroes.p1.weapon = {"id": "spade", "rounds": 0}
	kept.heroes.p1.other = {"id": "pistol_long", "rounds": 5}
	home = kit.scene_with_all("echo_home")
	lib.of("rules/onward").bring(home[0], kept)
	kit.ok("nobody gets a second one there", home[0].things.has(home[0].s.heroes.p1, "pistol") == 0 and home[0].s.heroes.p1.other.id == "pistol_long")
	_close(home)
