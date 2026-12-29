extends SceneTree
## What nobody may miss (data/important.json): skipping the beginning, coming hours later, missing something there, and the store.
##   godot --headless --path . --script dev/tests/important.gd

var kit = load("res://dev/tests/kit.gd").new()
var lib = kit.lib


func _init() -> void:
	_skipped()
	_played()
	_late()
	_store()
	_from_file()
	kit.done(self)


func _begin(players: int, kept := {}) -> Array:
	return _scene("echo_home", players, kept)


## As a match begins it, with everything that comes along.
func _scene(id: String, players: int, kept: Dictionary) -> Array:
	var scene: Dictionary = lib.json("data/scenes/" + id)
	var body = lib.of("body_yard/ground").new()
	body.wheels = lib.of("body_yard/wheels")
	body.setup(scene)
	var w = lib.of("rules/world").new()
	w.setup(lib, body, scene, range(players).map(func(n): return {"id": "p%d" % (n + 1), "name": "Player %d" % (n + 1), "role": ["medic", "driver", "scout", "signaller"][n]}), 1)
	return [w] + lib.of("rules/onward").guests(w, 1, kept).values()


func _close(made: Array) -> void:
	for k in range(made.size() - 1, 0, -1):
		if made[k] != null and made[k].has_method("close"):
			made[k].close()


func _in_store(w, thing: String) -> int:
	return w.boots.of(w, "store").holds.reduce(func(n, b): return n + (b.count if b.get("thing", "") == thing else 0), 0)


func _skipped() -> void:
	var made := _begin(4)
	var w = made[0]
	var all = lib.of("rules/important")
	for h in w.s.heroes.values():
		kit.ok("%s lacks nothing: %s" % [h.id, all.lacks(w, h)], all.lacks(w, h).is_empty())
		kit.ok("whole plates", h.vest.plates == [3, 3])
	kit.ok("the group's own lies in the store", _in_store(w, "plate") == 2 and _in_store(w, "tin") == 4 and _in_store(w, "dressing") == 4)
	var before: String = str(w.s.boots.store)
	all.comes(w, w.s.heroes.p1)
	kit.ok("nothing twice", str(w.s.boots.store) == before)
	_close(made)


func _played() -> void:
	var made := _begin(1)
	var w = made[0]
	var h: Dictionary = w.s.heroes.p1
	# as somebody who missed gun, torch and carrier, and has a crowbar instead of a spade
	h.weapon = {"id": "crowbar", "rounds": 0}
	h.other = {}
	h.vest = {}
	h.torch = false
	for list in [h.bag, h.pack.holds]:
		for n in list.size():
			list[n] = {}
	w.s.boots.clear()
	w.scene = w.scene.duplicate()
	w.scene.next = "echo_home"
	var kept: Dictionary = lib.of("rules/onward").keep(w)
	_close(made)
	made = _begin(1, kept)
	w = made[0]
	h = w.s.heroes.p1
	kit.ok("they keep what they carry", h.weapon.id == "crowbar" and h.vest.is_empty() and h.other.is_empty())
	kit.ok("what they lack lies in the store", _in_store(w, "pistol") == 1 and _in_store(w, "torch") == 1 and _in_store(w, "pistol_rounds") == 24 and _in_store(w, "triage_kit") == 1)
	kit.ok("a crowbar is as good as a spade", _in_store(w, "spade") == 0)
	var lies: Array = w.s.things.values().filter(func(t): return t.thing == "carrier")
	kit.ok("the plate carrier lies beside it", lies.size() == 1 and lies[0].at.distance_to(w.s.spots.store.at) < 2.5 and lies[0].plates == [3, 3])
	kit.ok("and a line says so", w.news("p1").any(func(n): return "in the store" in str(n.get("text", ""))))
	_close(made)


func _late() -> void:
	var made := _begin(1)
	var w = made[0]
	kit.run(w, 0.5)
	w.coming.now(w, [w.players[0], {"id": "p2", "role": "driver"}])
	kit.run(w, 0.5)
	kit.ok("a friend who comes later gets it all", w.s.heroes.has("p2") and lib.of("rules/important").lacks(w, w.s.heroes.p2).is_empty())
	kit.ok("and only their own part goes into the store", _in_store(w, "plate") == 2 and _in_store(w, "tin") == 2)
	w.coming.now(w, [w.players[0]])
	kit.run(w, 0.5)
	w.coming.now(w, [w.players[0], {"id": "p2", "role": "driver"}])
	kit.run(w, 0.5)
	kit.ok("coming back gives nothing twice", _in_store(w, "tin") == 2)
	_close(made)


func _store() -> void:
	var made := _begin(1)
	var w = made[0]
	var h: Dictionary = w.s.heroes.p1
	kit.ok("48 places", w.boots.places_of(w, "store") == 48)
	w.wish("p1", {"do": "use", "target": "store", "how": "boot"})
	kit.ok("one opens it", kit.until(w, 30.0, func(): return h.boot == "store"))
	kit.ok("it has its name", w.view("p1").me.boot.name == "The store")
	var had: int = w.things.has(h, "tin")
	kit.ok("and takes a tin", w.wish("p1", {"do": "boot", "n": 40 + _place(w, "tin")}) == "" and w.things.has(h, "tin") == had + 1)
	# on to a scene without a store, and back
	var on = lib.of("rules/onward")
	var kept: Dictionary = on.keep(w)
	kit.ok("the store isn't carried in the boot", kept.boot.is_empty() and kept.store.size() > 0)
	var street: Array = _scene("cooper_street", 1, kept)
	kit.ok("the street doesn't have it", not street[0].s.things.values().any(func(t): return t.thing == "car_box"))
	street[0].scene = street[0].scene.duplicate()
	street[0].scene.next = "echo_home"
	var back: Dictionary = on.keep(street[0])
	_close(street)
	_close(made)
	made = _begin(1, back)
	kit.ok("back at Echo it is all there", _in_store(made[0], "plate") == 2 and _in_store(made[0], "tin") == 1)
	_close(made)


func _place(w, thing: String) -> int:
	for n in w.s.boots.store.holds.size():
		if w.s.boots.store.holds[n].get("thing", "") == thing:
			return n
	return -1


func _from_file() -> void:
	var made := _begin(2)
	var w = made[0]
	var kept := {"next": "echo_home", "heroes": {}, "crew": {}, "store": [{"thing": "nonsense", "count": 2}, {"thing": "tin", "count": 2}, {"thing": "satchel", "count": 1}, 7, {"thing": "tin", "count": -3}]}
	var good: Dictionary = lib.of("rules/onward").whole(w, kept)
	kit.ok("only what can be true comes out of a file", good.store == [{"thing": "tin", "count": 2}])
	_close(made)
