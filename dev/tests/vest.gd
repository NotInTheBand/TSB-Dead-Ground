extends SceneTree
## The plate carrier: plates stop bullets from their side and nothing else, a new one goes in, pouches take ammunition only,
## friends, saves, the next scene. godot --headless --path . --script dev/tests/vest.gd

var kit = load("res://dev/tests/kit.gd").new()
var lib = kit.lib


func _init() -> void:
	_wear()
	_shots()
	_fit()
	_pouches()
	_friends()
	_saved()
	kit.done(self)


func _field(things := []) -> Dictionary:
	return kit.field({"pack": "satchel", "things": things})


func _wear() -> void:
	var w = kit.world(_field([{"thing": "carrier", "at": [1.5, 0]}]), ["driver", "medic"])
	var h: Dictionary = w.s.heroes.p1
	kit.run(w, 0.3)
	var id: String = w.s.things.keys()[0]
	w.things.give(w, h, "pistol_rounds", 40)
	kit.ok("nobody begins with one", h.vest.is_empty() and w.view("p1").me.vest == null)
	var fast: float = w.hero._speed(w, h, Vector2(50, 0), true)
	kit.ok("a click puts it on", w.wish("p1", {"do": "use", "target": id, "how": ""}) == "")
	kit.until(w, 6.0, func(): return not h.vest.is_empty())
	kit.ok("worn, with both plates and four pouches", h.vest.get("plates") == [3, 3] and h.vest.holds.size() == 4)
	kit.ok("loose rounds go into its pouches", h.bag.all(func(b): return b.get("thing", "") != "pistol_rounds") and w.things.has(h, "pistol_rounds") == 40)
	kit.ok("it takes no pocket and no hand", w.things.has(h, "carrier") == 1 and h.bag.all(func(b): return b.is_empty()))
	kit.ok("somewhat slower at a run", w.hero._speed(w, h, Vector2(50, 0), true) < fast)
	var v: Dictionary = w.view("p1")
	var shape = lib.of("together/shape")
	shape.learn(lib)
	kit.ok("fits what travels", v.me.vest.plates == [3, 3] and shape.fits(v.me, shape.VIEW.me))
	kit.ok("comes off with all that is in it", w.wish("p1", {"do": "vest", "how": "drop"}) == "" and h.vest.is_empty())
	kit.run(w, 0.3)
	kit.ok("lies there", w.s.things.values().any(func(t): return t.thing == "carrier" and t.owner == "p1" and t.holds[0].count == 32))
	id = w.s.things.keys().filter(func(k): return w.s.things[k].thing == "carrier")[0]
	w.wish("p1", {"do": "use", "target": id, "how": ""})
	kit.until(w, 6.0, func(): return not h.vest.is_empty())
	kit.ok("and on again", w.things.has(h, "pistol_rounds") == 40)


func _one(roles := ["driver"]) -> Array:
	var w = kit.world(_field(), roles)
	var h: Dictionary = w.s.heroes.p1
	w.vest.put_on(w, h, "carrier")
	h.facing = 0.0
	return [w, h]


func _shots() -> void:
	var all := _one()
	var w = all[0]
	var h: Dictionary = all[1]
	var before: Vector2 = h.at + Vector2(20, 0)
	var behind: Vector2 = h.at - Vector2(20, 0)
	kit.ok("a whole plate lets nearly nothing through", w.vest.stops(w, h, 50.0, before) < 6.0 and h.vest.plates == [2, 3])
	kit.ok("a cracked one about half", is_equal_approx(w.vest.stops(w, h, 50.0, before), 25.0) and h.vest.plates[0] < 2)
	w.vest.stops(w, h, 50.0, before)
	kit.ok("two or three break it", h.vest.plates[0] == 0 and w.vest.stops(w, h, 50.0, before) == 50.0)
	kit.ok("the one behind is still whole", h.vest.plates[1] == 3 and w.vest.stops(w, h, 50.0, behind) < 6.0 and h.vest.plates == [0, 2])
	kit.ok("from the side the front one", w.vest.through(w, [3, 3], 0.0, Vector2.ZERO, Vector2(1, 20)).side == 0 and w.vest.through(w, [3, 3], 0.0, Vector2.ZERO, Vector2(-1, 20)).side == 1)
	h.vest.plates = [3, 3]
	h.health = 100.0
	w.hero.hurt(w, h, 30.0, "")
	kit.ok("a bite goes past it", h.health == 70.0 and h.vest.plates == [3, 3])


func _fit() -> void:
	var all := _one()
	var w = all[0]
	var h: Dictionary = all[1]
	kit.ok("nothing to mend", w.wish("p1", {"do": "vest", "how": "fit"}) == "Both plates are whole")
	h.vest.plates = [2, 0]
	kit.ok("without a spare one it says so", w.wish("p1", {"do": "vest", "how": "fit"}) == "You have no spare plate")
	w.things.give(w, h, "plate", 2)
	kit.ok("each takes a place", h.bag.filter(func(b): return b.get("thing", "") == "plate").size() == 2)
	kit.ok("a click on it begins", w.wish("p1", {"do": "pocket", "n": 0}) == "" and h.doing.how == "fit")
	kit.run(w, 2.0)
	w.wish("p1", {"do": "go", "at": [h.at.x + 3, h.at.y]})
	kit.run(w, 3.0)
	kit.ok("moving stops it at no cost", w.things.has(h, "plate") == 2 and h.vest.plates == [2, 0])
	w.wish("p1", {"do": "vest", "how": "fit"})
	kit.run(w, 4.3)
	kit.ok("the worse one first", h.vest.plates == [2, 3] and w.things.has(h, "plate") == 1)
	w.wish("p1", {"do": "vest", "how": "fit"})
	kit.run(w, 4.3)
	kit.ok("then the other", h.vest.plates == [3, 3] and w.things.has(h, "plate") == 0)


func _pouches() -> void:
	var all := _one()
	var w = all[0]
	var h: Dictionary = all[1]
	w.things.give(w, h, "tin", 1)
	kit.ok("no tin in a pouch", w.wish("p1", {"do": "vest", "n": 0}) == "Only ammunition goes into the pouches")
	w.things.give(w, h, "pistol_rounds", 32 * 4 + 10)
	kit.ok("rounds fill the pouches first", h.vest.holds.all(func(b): return b.count == 32) and h.bag.any(func(b): return b.get("thing", "") == "pistol_rounds" and b.count == 10))
	var at: int = h.bag.find_custom(func(b): return b.get("thing", "") == "pistol_rounds")
	kit.ok("full ones take no more", w.wish("p1", {"do": "vest", "n": at}) == "The pouches are full")
	kit.ok("out into a pocket", w.wish("p1", {"do": "vest", "n": 31, "into": 4}) == "" and h.bag[4].count == 32 and h.vest.holds[1].is_empty())
	kit.ok("and in again", w.wish("p1", {"do": "vest", "n": 4}) == "" and h.bag[4].is_empty() and w.things.has(h, "pistol_rounds") == 138)
	kit.ok("strange numbers do nothing", w.wish("p1", {"do": "vest", "n": 99, "into": -7}) != "" and w.wish("p1", {"do": "vest", "n": 30, "into": 77}) != "" and w.things.has(h, "pistol_rounds") == 138)
	h.weapon = {"id": "pistol", "rounds": 0}
	w.fight.reload(w, h)
	var quick: float = h.reload
	h.reload = 0.0
	h.vest = {}
	w.fight.reload(w, h)
	kit.ok("reloading out of them is quicker", quick < h.reload)


func _friends() -> void:
	var all := _one(["driver", "medic"])
	var w = all[0]
	var h: Dictionary = all[1]
	var o: Dictionary = w.s.heroes.p2
	kit.run(w, 0.5)
	h.vest.plates = [0, 3]
	w.things.give(w, o, "plate", 1)
	kit.ok("a friend can do it", w.wish("p2", {"do": "use", "target": "p1", "how": "fit"}) == "")
	var took: float = kit.until(w, 8.0, func(): return h.vest.plates == [3, 3])
	kit.ok("and is quicker", h.vest.plates == [3, 3] and w.things.has(o, "plate") == 0 and took < 5.0)
	w.things.give(w, h, "pistol_rounds", 20)
	h.vest.plates = [1, 3]
	h.pack.holds = [{}, {}, {}]
	w.hero.hurt(w, h, 500.0, "")
	kit.run(w, 0.3)
	kit.ok("whoever is down has something to take", w.things.verbs(w, o, "p1").any(func(v): return v.how == "from_pack"))
	w.pack.offer(w, o, "p1")
	kit.ok("rounds and the whole plate, not the cracked one", o.choice.things == ["", "pistol_rounds", "plate"])
	o.at = h.at + Vector2(1, 0)
	w.pack.chosen(w, o, 2)
	kit.ok("the plate changes over", h.vest.plates == [1, -1] and w.things.has(o, "plate") == 1)
	w.pack.chosen(w, o, 0)
	kit.ok("and the rounds", w.things.has(o, "pistol_rounds") == 20 and w.things.has(h, "pistol_rounds") == 0 and o.choice.is_empty())


func _saved() -> void:
	var all := _one()
	var w = all[0]
	var h: Dictionary = all[1]
	w.things.give(w, h, "pistol_rounds", 40)
	h.vest.plates = [1, -1]
	var keeping = lib.of("rules/keeping")
	var same = keeping.hero(w, h.duplicate(true))
	kit.ok("saved as it is", same != null and same.vest == h.vest)
	var old: Dictionary = h.duplicate(true)
	old.erase("vest")
	kit.ok("an old save has none", keeping.hero(w, old) != null and keeping.hero(w, old).vest == {})
	for bad in [{"thing": "satchel", "plates": [3, 3], "holds": [{}, {}, {}, {}]}, {"thing": "carrier", "plates": [9, 3], "holds": [{}, {}, {}, {}]}, {"thing": "carrier", "plates": [3], "holds": []}, {"thing": "carrier", "plates": [3, 3], "holds": [{"thing": "tin", "count": 1}, {}, {}, {}]}]:
		var x: Dictionary = h.duplicate(true)
		x.vest = bad
		kit.ok("a wrong one is refused", keeping.hero(w, x) == null)
	w.scene.next = "echo_home"
	var kept: Dictionary = lib.of("rules/onward").keep(w)
	kit.ok("goes along to the next map", kept.heroes.p1.vest == h.vest)
	w.wish("p1", {"do": "vest", "how": "drop"})
	kept = lib.of("rules/onward").keep(w)
	kit.ok("also when it was left lying", kept.heroes.p1.vest.plates == [1, -1] and kept.heroes.p1.pack.thing == "satchel")
	var next = kit.world(_field())
	lib.of("rules/onward").bring(next, kept)
	kit.ok("and is worn there", next.s.heroes.p1.vest.holds[0].count == 32 and next.s.heroes.p1.vest.plates == [1, -1])
