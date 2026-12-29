extends SceneTree
## The lines that teach, in map 1 (body_yard/first_minute.gd): each when it can be done, one at a time, gone once done.
##   godot --headless --path . --script dev/tests/lessons.gd

var kit
var w
var made: Array
var first
var did := {}
var stood := []			# the lines in the order in which they stood there
var said := []


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	made = kit.scene_with_all("first_night", 1, 1)
	w = made[0]
	first = load("res://dead_ground/body_yard/first_minute.gd").new()
	first.begin("", 0.0, w.scene)
	_start()
	_echo()
	_off()
	first.free()
	for k in range(made.size() - 1, 0, -1):
		if made[k] != null:
			made[k].close()
	kit.done(self)


func _run(seconds: float, until := Callable()) -> bool:
	for k in roundi(seconds / 0.05):
		if until.is_valid() and until.call():
			return true
		w.body.tick(0.05)
		w.tick(0.05)
		var news: Array = w.news("p1")
		for n in news:
			if n.kind == "say":
				said.append(n.text)
		first.hear(w.view("p1"), news, 0.05, did)
		if first.now != "" and (stood.is_empty() or stood[-1] != first.now):
			stood.append(first.now)
	return not until.is_valid()


func _start() -> void:
	var h: Dictionary = w.s.heroes.p1
	kit.ok("nobody is chosen at first", first.begins_unchosen())
	kit.ok("first: choose yourself", _run(2.0, func(): return first.now == "choose") and first.visible)
	did.chosen = true
	kit.ok("then: walk", _run(9.0, func(): return first.now == "walk"))
	w.wish("p1", {"do": "use", "target": "spades"})
	kit.ok("then F, at the spade", _run(14.0, func(): return first.done.has("walk") and first.done.has("do")))
	_run(4.0, func(): return not h.weapon.is_empty())
	kit.ok("a spade in hand: %s %s" % [h.weapon, h.other], h.weapon.get("id", "") == "spade")
	_run(8.0)
	kit.ok("nothing about looking yet", not "alt" in stood)
	w.wish("p1", {"do": "choose", "id": "radio_off"})
	kit.ok("after the radio: look there", _run(9.0, func(): return first.now == "alt"))
	kit.ok("nobody said that it was snow", not "Only snow." in said)
	did.alt = 1.2
	w.wish("p1", {"do": "look", "at": h.at + Vector2(-10, -10)})
	_run(1.5)
	kit.ok("looking elsewhere isn't it", not first.done.has("alt"))
	w.wish("p1", {"do": "look", "at": Vector2(-385, -460.9)})
	kit.ok("only snow", _run(3.0, func(): return "Only snow." in said) and first.done.has("alt"))
	w.wish("p1", {"do": "look"})
	kit.ok("in the car: how one drives", w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"}) == "" and _run(30.0, func(): return first.now == "drive"))
	w.wish("p1", {"do": "go", "at": Vector2(-300, -478)})
	kit.ok("driven", _run(25.0, func(): return first.done.has("drive")))
	w.wish("p1", {"do": "hold"})
	kit.ok("one after the other: %s" % [stood], stood == ["choose", "walk", "do", "alt", "drive"] or stood == ["choose", "walk", "alt", "drive"])


func _echo() -> void:
	var h: Dictionary = w.s.heroes.p1
	_run(3.0)
	w.wish("p1", {"do": "use", "target": "patrol", "how": "out"})
	_run(4.0)
	var o: Array = w.scene.parts.op_echo.at
	var at := Vector2(o[0], o[1])
	w.body.take("p1")
	w.body.put("p1", "hero", at + Vector2(-9.6, 3.2), 0.0, {"role": "medic"})
	h.at = at + Vector2(-9.6, 3.2)
	w.s.flags["at_echo"] = true
	_run(3.0)
	kit.ok("nothing about shooting yet", not "aim" in stood)
	w.wish("p1", {"do": "use", "target": "arms_table"})
	kit.ok("a pistol from the table", _run(12.0, func(): return "pistol" in [h.weapon.get("id", ""), h.other.get("id", "")]))
	if h.weapon.get("id", "") != "pistol":
		w.wish("p1", {"do": "swap"})
	kit.ok("three tins, one each", _run(40.0, func(): return said.any(func(t): return "Three tins" in t)))
	kit.ok("and how", _run(40.0, func(): return first.now == "aim"))
	var tin: Dictionary = w.s.spots.tin_1
	kit.ok("they stand there", w.view("p1").spots.has("tin_1") and not w.view("p1").spots.tin_1.searched)
	var n := 0
	while tin.portions > 0 and n < 6:
		n += 1
		w.wish("p1", {"do": "attack", "at": tin.at})
		_run(2.5)
	kit.ok("it falls (%d shots)" % n, tin.portions <= 0 and w.view("p1").spots.tin_1.searched and first.done.has("aim"))
	kit.ok("you've still got a spade", _run(30.0, func(): return said.any(func(t): return "still got a spade" in t)))
	kit.ok("Tab", _run(20.0, func(): return first.now == "swap" or first.done.has("swap")))
	h.health = 40.0
	h.quiet_for = 0.0
	for list in [h.bag, h.pack.get("holds", [])]:
		for k in list.size():
			if list[k].get("thing", "") in ["dressing", "tin"]:
				list[k] = {}
	kit.ok("hurt, and nothing to use: where it is", _run(26.0, func(): h.health = 40.0; return first.now == "heal") and "tent" in first.text)


func _off() -> void:
	first.on = false
	_run(0.2)
	kit.ok("switched off nothing stands there", not first.visible)
