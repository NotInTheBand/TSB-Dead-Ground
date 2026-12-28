extends RefCounted
## What the tests for saving share: a match, and somebody who plays it.

var kit = load("res://dev/tests/kit.gd").new()


func world(scene: Dictionary, roles: Array, seed_: int, town: bool):
	var body = kit.lib.of("body_yard/ground").new()
	body.wheels = kit.lib.of("body_yard/wheels")
	body.setup(scene)
	var players := []
	for i in roles.size():
		players.append({"id": "p%d" % (i + 1), "name": "Zebedee %d" % (i + 1), "role": roles[i]})
	var w = kit.lib.of("rules/world").new()
	w.setup(kit.lib, body, scene, players, seed_)
	if town:
		kit.lib.of("rules/town").new().setup(w, seed_)
	return w


## Somebody who presses this and that. Only the dice and what they see decide, so two of them do the same.
func play(w, dice: RandomNumberGenerator, ticks: int) -> void:
	for k in ticks:
		w.body.tick(0.05)
		w.tick(0.05)
		if not w.over.is_empty():
			return
		if w.turn % 6 == 0:
			for h in w.s.heroes.values():
				var roll := dice.randf()
				var v: Dictionary = w.view(h.id)
				var there: Array = v.seen.keys().filter(func(id): return v.seen[id].kind == "infected")
				if h.state == "grabbed":
					w.wish(h.id, {"do": "attack"})
				elif not there.is_empty() and roll < 0.4:
					w.wish(h.id, {"do": "attack", "target": there[dice.randi() % there.size()]})
				elif v.at_hand != null and roll < 0.6:
					var verb: Dictionary = v.at_hand.verbs[dice.randi() % v.at_hand.verbs.size()] if not v.at_hand.verbs.is_empty() else {"how": ""}
					w.wish(h.id, {"do": "use", "target": v.at_hand.target, "how": verb.how})
				elif roll < 0.7:
					w.wish(h.id, {"do": "go", "at": [h.at.x + dice.randf_range(-12, 12), h.at.y + dice.randf_range(-6, 14)], "run": dice.randf() < 0.4})
				elif roll < 0.75:
					w.wish(h.id, {"do": "look", "at": [h.at.x + dice.randf_range(-12, 12), h.at.y + dice.randf_range(-12, 12)]})
				elif roll < 0.77:
					w.wish(h.id, {"do": ["call", "ability", "swap", "hold"][dice.randi() % 4]})
				elif v.choice != null and v.choice.mine:
					w.wish(h.id, {"do": "choose", "id": v.choice.id, "n": 0})


func square() -> Dictionary:
	var scene: Dictionary = kit.lib.json("data/scenes/square_try")
	scene.infected = [{"id": "first", "kind": "stander", "at": [20, -22], "facing": 0.0}]
	return scene


## The first place where two things differ, or "".
func differs(a, b, at := "", room := 0.0) -> String:
	if typeof(a) != typeof(b):
		return "%s: %s and %s" % [at, str(a).left(60), str(b).left(60)]
	if a is Dictionary:
		if a.keys().map(str) != b.keys().map(str):
			var odd: Array = a.keys().filter(func(k): return not b.has(k)) + b.keys().filter(func(k): return not a.has(k))
			return "%s: not the same keys %s" % [at, str(odd).left(200)]
		for k in a:
			var d := differs(a[k], b[k], "%s.%s" % [at, k], room)
			if d != "":
				return d
	elif a is Array:
		if a.size() != b.size():
			return "%s: %d and %d" % [at, a.size(), b.size()]
		for i in a.size():
			var d := differs(a[i], b[i], "%s[%d]" % [at, i], room)
			if d != "":
				return d
	elif a != b and not (a is float and absf(a - b) <= room):
		return "%s: %s and %s" % [at, str(a).left(80), str(b).left(80)]
	return ""
