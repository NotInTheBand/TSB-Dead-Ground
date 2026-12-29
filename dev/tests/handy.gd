extends SceneTree
## What one key or one click does with what somebody carries: heal, throw, draw, use out of a boot, hold fire.

var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	for t in [_heals, _heals_deep, _heals_with, _throws, _draws, _boot, _holds_fire]:
		t.call()
	kit.done(self)


func _one(things := {}):
	var w = kit.world(kit.field({"things": []}))
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "rucksack", 1)
	h.bag = h.bag.map(func(_b): return {})
	for n in things:
		if n < 6:
			h.bag[n] = things[n]
		else:
			h.pack.holds[n - 6] = things[n]
	return w


func _hands(w) -> float:
	var from: float = w.time
	kit.until(w, 12.0, func(): return w.s.heroes.p1.doing.is_empty())
	return w.time - from


func _heals() -> void:
	var w = _one({2: {"thing": "dressing", "count": 1}, 3: {"thing": "tin", "count": 1}})
	var h: Dictionary = w.s.heroes.p1
	kit.ok("nothing to heal", w.wish("p1", {"do": "heal"}) != "" and h.doing.is_empty())
	h.health = 85.0
	kit.ok("one press", w.wish("p1", {"do": "heal"}) == "")
	_hands(w)
	kit.ok("a small wound takes the tin", w.things.has(h, "tin") == 0 and w.things.has(h, "dressing") == 1 and h.health > 95.0)
	h.health = 30.0
	w.wish("p1", {"do": "heal"})
	kit.ok("pressed again it just goes on", w.wish("p1", {"do": "heal"}) == "" and h.doing.how == "bandage")
	_hands(w)
	kit.ok("a large one the dressing", w.things.has(h, "dressing") == 0 and h.health > 60.0)
	kit.ok("without anything it says so", "no dressing" in w.wish("p1", {"do": "heal"}))


func _heals_deep() -> void:
	var a = _one({0: {"thing": "dressing", "count": 1}})
	var b = _one({8: {"thing": "dressing", "count": 1}})
	var took := []
	for w in [a, b]:
		w.s.heroes.p1.health = 30.0
		w.wish("p1", {"do": "heal"})
		took.append(_hands(w))
	kit.ok("out of the backpack, too", b.s.heroes.p1.health > 60.0 and b.things.has(b.s.heroes.p1, "dressing") == 0)
	kit.ok("only a little slower", absf(took[1] - took[0] - 1.5) < 0.15)


func _heals_with() -> void:
	var w = _one({7: {"thing": "stim", "count": 1}})
	var h: Dictionary = w.s.heroes.p1
	w.hero.hurt(w, h, 500.0, "")
	if h.state != "down":
		h.state = "down"
		h.left = 30.0
	kit.ok("down, it is the stim", w.wish("p1", {"do": "heal"}) == "")
	_hands(w)
	kit.ok("and they are up", h.state == "up")


func _throws() -> void:
	var w = _one({9: {"thing": "bottle", "count": 2}})
	kit.ok("a bottle flies out of the backpack", w.wish("p1", {"do": "pocket", "n": 9, "at": [6, 0]}) == "" and w.s.flying.size() == 1 and w.things.has(w.s.heroes.p1, "bottle") == 1)


func _draws() -> void:
	var w = _one({6: {"thing": "pistol", "count": 1, "rounds": 5}})
	var h: Dictionary = w.s.heroes.p1
	h.weapon = {"id": "crowbar", "rounds": 0}
	h.other = {"id": "spade", "rounds": 0}
	kit.ok("a click on a weapon in the backpack", w.wish("p1", {"do": "pocket", "n": 6}) == "")
	_hands(w)
	kit.ok("brings it into the hands", h.weapon == {"id": "pistol", "rounds": 5} and h.other.id == "spade")
	kit.ok("and the other one back there", h.pack.holds[0].get("thing", "") == "crowbar")


func _boot() -> void:
	var w = kit.world(kit.field({"things": [{"thing": "car_box", "at": [1.2, 0], "holds": [{"thing": "tin", "count": 1}, {"thing": "parts", "count": 1}]}]}))
	var h: Dictionary = w.s.heroes.p1
	kit.run(w, 0.3)
	h.health = 50.0
	var id: String = w.s.things.keys()[0]
	w.s.boots[id] = {"holds": [{"thing": "tin", "count": 1}, {"thing": "parts", "count": 1}], "ours": true}
	h.boot = id
	kit.ok("a click on a tin in the boot", w.wish("p1", {"do": "pocket", "n": 40}) == "" and h.doing.get("how", "") == "eat")
	_hands(w)
	kit.ok("eats it", h.health > 60.0 and w.things.has(h, "tin") == 0)
	h.boot = id
	kit.ok("a click on parts takes them", w.wish("p1", {"do": "pocket", "n": 41}) == "" and w.things.has(h, "parts") == 1)


func _holds_fire() -> void:
	for hold in [false, true]:
		var w = kit.world(kit.field({"infected": [{"id": "a", "at": [6.5, 0], "kind": "stander", "facing": PI, "state": "stand"}]}))
		w.s.level = "normal"
		var h: Dictionary = w.s.heroes.p1
		h.weapon = {"id": "pistol", "rounds": 8}
		if hold:
			w.wish("p1", {"do": "hold_fire"})
		var i: Dictionary = w.s.infected.values()[0]
		w.wish("p1", {"do": "look", "at": [7, 0]})
		for n in 40:
			if n == 0:
				w.infected.wake(w, i)
				i.last = h.at
			kit.run(w, 0.05)
		kit.ok("told to hold fire they don't shoot" if hold else "by themselves they shoot", (h.weapon.rounds == 8) == hold)
		kit.ok("the view says so", w.view("p1").me.holds_fire == hold)
