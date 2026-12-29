extends SceneTree
## Nobody leaves OP North without a loaded pistol, in map 1: from Amory after the book, called after whoever drives past,
## and from Marsh for whoever has none when the first ones come. And no living person can be aimed at.
##   godot --headless --path . --script dev/tests/pistols.gd

var kit
var w
var made: Array
var said := []


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_by_the_book()
	_driven_past()
	_without_one()
	kit.done(self)


func _start(players: int) -> void:
	made = kit.scene_with_all("first_night", players, 1)
	w = made[0]
	said = []


func _close() -> void:
	for k in range(made.size() - 1, 0, -1):
		if made[k] != null:
			made[k].close()


func _run(seconds: float, until := Callable()) -> bool:
	for k in roundi(seconds / 0.05):
		if until.is_valid() and until.call():
			return true
		w.body.tick(0.05)
		w.tick(0.05)
		for id in w.s.heroes:
			for n in w.news(id):
				if n.kind == "say":
					said.append(n.text)
	return not until.is_valid()


func _heard(text: String) -> bool:
	return said.any(func(t): return text in t)


func _set_down(id: String, at: Vector2) -> void:
	w.body.take(id)
	w.body.put(id, "hero", at, 0.0, {"role": "medic"})
	w.s.heroes[id].at = at


func _armed(id: String) -> bool:
	var h: Dictionary = w.s.heroes[id]
	return h.weapon.get("id", "") == "pistol" and int(h.weapon.rounds) == 8 and w.things.has(h, "pistol_rounds") == 8


func _by_the_book() -> void:
	_start(2)
	_run(1.0)
	kit.ok("nobody has a gun at first", not w.things.has_gun(w, w.s.heroes.p1) and not w.things.has_gun(w, w.s.heroes.p2))
	_set_down("p1", Vector2(-141, -487))
	_set_down("p2", Vector2(-143, -487))
	kit.ok("Amory hands them out after the book", _run(40.0, func(): return _heard("Sergeant's orders")))
	kit.ok("both have one, loaded, and 8 rounds more", _armed("p1") and _armed("p2"))
	_run(8.0)
	var asked: int = said.filter(func(t): return "Sergeant's orders" in t).size()
	_set_down("p1", Vector2(-150, -450))
	_run(6.0)
	kit.ok("nobody shouts after them", not _heard("signed for your pistol") and asked == 2)
	kit.ok("and nobody gets a second one", w.things.has(w.s.heroes.p1, "pistol") <= 1 and w.things.has(w.s.heroes.p1, "pistol_rounds") == 8)
	# in the square
	_set_down("p1", Vector2(195, 172))
	kit.ok("in the square somebody minds", _run(15.0, func(): return _heard("Уберите")))
	kit.ok("before the man speaks", not _heard("Don't touch me"))
	w.wish("p1", {"do": "look", "at": Vector2(195, 188)})
	_run(2.0)
	var who := "man"
	_run(10.0, func(): return w.s.heroes.p1.seen.has(who))
	kit.ok("a living person can't be aimed at: %s" % who, who != "" and w.wish("p1", {"do": "attack", "target": who}) != "" and w.s.heroes.p1.want.get("kind", "") != "attack")
	kit.ok("the man speaks all the same", _run(60.0, func(): return _heard("Don't touch me")))
	_close()


func _driven_past() -> void:
	_start(1)
	_run(1.0)
	_set_down("p1", Vector2(-150, -450))
	kit.ok("whoever goes by is called after", _run(5.0, func(): return _heard("signed for your pistol")))
	kit.ok("and has it, loaded", _armed("p1"))
	_set_down("p1", Vector2(-141, -487))
	_run(40.0)
	kit.ok("back at the gate nothing is handed out again", _heard("You exist") and not _heard("Sergeant's orders"))
	_close()


func _without_one() -> void:
	_start(1)
	_run(1.0)
	_set_down("p1", Vector2(445, 276))
	w.s.flags["at_echo"] = true
	_run(3.0)
	w.s.flags["dusk"] = true
	kit.ok("at Echo Marsh asks where it is", _run(60.0, func(): return _heard("Where's your gun?")))
	kit.ok("and gives one, loaded", w.s.heroes.p1.weapon.get("id", "") == "pistol" and int(w.s.heroes.p1.weapon.rounds) == 8 and w.things.has(w.s.heroes.p1, "pistol_rounds") == 16)
	_close()
