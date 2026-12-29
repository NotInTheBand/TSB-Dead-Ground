extends SceneTree
## Saves a match in the middle, loads it into a scene set up anew, and plays on with the same input: the same, tick by tick.
## Then damaged saves: refused whole, or played on without anything that hangs.
##   godot --headless --path . --script dev/tests/whole.gd [-- day_before or day_before_damaged]

const HOW := {  # scene: [players, seconds before, seconds after]
	"cooper_street": [2, [20, 75], 25], "day_before": [2, [12, 60], 25], "echo_home": [4, [30, 65], 30], "echo_eve": [2, [55, 215], 30], "first_night": [2, [40, 90], 25], "the_van": [2, [25, 40], 30], "front": [2, [95, 160], 25]}

var kit
var keeping
var made := []


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	keeping = kit.lib.of("rules/keeping")
	var only := OS.get_cmdline_user_args()
	for scene in HOW:
		if only.is_empty() or only[0].trim_suffix("_damaged") == scene:
			for when in HOW[scene][1] if only.is_empty() or only[0] == scene else []:
				_twice(scene, HOW[scene][0], when, HOW[scene][2])
			if only.is_empty() or only[0] != scene:
				_damaged(scene)
	if only.is_empty() or only[0] == "forgetful":
		_forgetful()
	_close()
	kit.done(self)


func _start(scene: String, players: int, seed_: int) -> Object:
	_close()
	made = kit.scene_with_all(scene, players, seed_, {"rubles": 120, "men": {"kostya": {"player": "p1", "health": 70}, "timur": {"player": "p2", "health": 100}}} if scene == "front" else {})
	return made[0]


func _put(w, text: String) -> String:
	return keeping.load_state(w, keeping.from_text(text))


func _close() -> void:
	for i in range(made.size() - 1, 0, -1):
		if made[i] != null:
			made[i].close()
	made = []


## The same input for the same tick: they wander along the course, look, open, take, shoot, speak and use what is at hand.
func _act(w, dice: RandomNumberGenerator, goals: Array) -> void:
	for h in w.s.heroes.values():
		if (w.turn + h.id.unicode_at(1) * 7) % 23 != 0:
			continue
		var roll := dice.randi() % 10
		var goal: Vector2 = goals[mini(int(w.time / 25.0), goals.size() - 1)]
		if roll < 5:
			w.wish(h.id, {"do": "go", "at": goal + Vector2(dice.randf_range(-9, 9), dice.randf_range(-9, 9)), "run": roll == 0})
		elif roll < 8:
			var hand = w.view(h.id).at_hand
			if hand != null and not hand.verbs.is_empty():
				w.wish(h.id, {"do": "use", "target": hand.target, "how": hand.verbs[dice.randi() % hand.verbs.size()].how})
		elif roll == 8:
			var foes: Array = w.s.infected.keys()
			if not foes.is_empty():
				w.wish(h.id, {"do": "attack", "target": foes[dice.randi() % foes.size()]})
		else:
			w.wish(h.id, {"do": "say", "text": "Here"})


func _goals(w) -> Array:
	var out := [Vector2(w.scene.start[0][0], w.scene.start[0][1])]
	for p in w.scene.places.values():
		out.append(Vector2(p.at[0], p.at[1]) if p.has("at") else Vector2(p.rect[0] + p.rect[2] / 2.0, p.rect[1] + p.rect[3] / 2.0))
	return out


func _twice(scene: String, players: int, before: float, after: float) -> void:
	var what := "%s at %d s" % [scene, before]
	var w = _start(scene, players, 5)
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var goals := _goals(w)
	if scene == "day_before" and before > 30:
		kit.run(w, 1.0)
		w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
		kit.run(w, 8.0)
		kit.ok("somebody drives", w.s.heroes.p1.get("car", "") == "patrol")
	if scene == "the_van":
		# the lamp is out, or the van is being started with a battery in somebody else's bag
		w.s.did.battery = "p1"
		if before > 30:
			w.things.give(w, w.s.heroes.p2, "battery", 1)
			made[1].do(w, {"car": "post_van", "change": {"needs": ""}}, "")
			w.s.heroes.p1.at = Vector2(1.9, 206.5)
			w.body.seat("p1", "", Vector2(1.9, 206.5))
			w.wish("p1", {"do": "look", "at": [0, 206.5]})
			kit.run(w, 1.0)
			w.wish("p1", {"do": "use", "target": "post_van", "how": "drive"})
			kit.run(w, 6.0)
			kit.ok("somebody starts the van", made[1].traffic.cars.post_van.mode == "starting")
	for k in roundi(before / 0.05):
		_act(w, dice, goals)
		w.body.tick(0.05)
		w.tick(0.05)
	var keep = kit.lib.of("rules/keep").new()
	var odd: String = keep.odd(keep.plainly(keeping.save(w)))
	kit.ok(what + ": plain data " + odd, odd == "")
	var from := Time.get_ticks_usec()
	var text: String = keeping.to_text(keeping.save(w))
	print("  %s: %d kB, %d ms, %d infected, over %s" % [what, text.length() / 1024, (Time.get_ticks_usec() - from) / 1000, w.s.infected.size(), w.over])
	kit.ok(what + ": no name in it", not "Player 1" in var_to_str(keep.from_text(text)))
	var at_save := dice.state
	var course := []
	for k in roundi(after / 0.05):
		_act(w, dice, goals)
		w.body.tick(0.05)
		w.tick(0.05)
		if k % 10 == 0 or k < 5:
			course.append(keep.plainly(keeping.save(w)))
	w = _start(scene, players, 99)
	kit.run(w, 3.0)
	var no: String = _put(w, text)
	kit.ok(what + ": taken " + no, no == "")
	if no != "":
		return
	kit.ok(what + ": the name is back", w.s.heroes.p1.name == "Player 1")
	dice.state = at_save
	var i := 0
	for k in roundi(after / 0.05):
		_act(w, dice, goals)
		w.body.tick(0.05)
		w.tick(0.05)
		if k % 10 == 0 or k < 5:
			var other := _differs(keep.plainly(keeping.save(w)), course[i], "")
			i += 1
			if other != "":
				kit.ok("%s: the same tick by tick, but at %d %s" % [what, k, other], false)
				return
	kit.ok(what + ": the same tick by tick", true)


func _differs(a, b, path: String) -> String:
	if typeof(a) != typeof(b):
		return "%s is %s, was %s" % [path, str(a).left(80), str(b).left(80)]
	if a is Dictionary:
		if a.keys() != b.keys():
			return "%s has %s, had %s" % [path, str(a.keys()).left(300), str(b.keys()).left(300)]
		for k in a:
			var there := _differs(a[k], b[k], "%s.%s" % [path, k])
			if there != "":
				return there
		return ""
	if a is Array:
		if a.size() != b.size():
			return "%s has %d, had %d" % [path, a.size(), b.size()]
		for i in a.size():
			var there := _differs(a[i], b[i], "%s[%d]" % [path, i])
			if there != "":
				return there
		return ""
	return "" if var_to_bytes(a) == var_to_bytes(b) else "%s is %s, was %s" % [path, str(a).left(80), str(b).left(80)]


## A body that remembers nothing, as another game's: the match goes on from the same places, if not tick by tick.
func _forgetful() -> void:
	for scene in ["day_before", "front"]:
		var w = _start(scene, 2, 5)
		kit.run(w, 30.0)
		var text: String = keeping.to_text(keeping.save(w))
		var was: Dictionary = {}
		for id in w.s.heroes:
			was[id] = w.s.heroes[id].at
		for p in made[1].people.all:
			was[p.id] = p.at
		w = _start(scene, 2, 6)
		kit.run(w, 1.0)
		var ground = w.body
		w.body = Forgetful.new(ground)
		made[1].people._body = w.body
		made[1].traffic._body = w.body
		var no := _put(w, text)
		kit.ok(scene + ": taken without the body " + no, no == "")
		var fine := true
		for id in was:
			fine = fine and (w.body.where(id).distance_to(was[id]) < 0.1 or w.body.where(id) == Vector2.ZERO)
		kit.ok(scene + ": everybody stands where they were", fine and w.body.where("p1") == was.p1)
		kit.run(w, 10.0)
		kit.ok(scene + ": it goes on", w.time > 39.5)


class Forgetful:
	var inner
	var bodies: Dictionary:
		get: return inner.bodies

	func _init(ground) -> void:
		inner = ground

	func setup(s): inner.setup(s)
	func put(a, b, c, d, e): inner.put(a, b, c, d, e)
	func take(a): inner.take(a)
	func where(a): return inner.where(a)
	func facing(a): return inner.facing(a)
	func acting(a): return inner.acting(a)
	func act(a, b, c): inner.act(a, b, c)
	func is_going(a): return inner.is_going(a)
	func stop(a): inner.stop(a)
	func turn(a, b, c): inner.turn(a, b, c)
	func go(a, b, c): inner.go(a, b, c)
	func drive(a, b, c): inner.drive(a, b, c)
	func pace(a, b, c := 0.0): inner.pace(a, b, c)
	func halt(a): inner.halt(a)
	func seat(a, b, c): inner.seat(a, b, c)
	func shove(a, b): inner.shove(a, b)
	func tick(a): inner.tick(a)
	func is_free(a): return inner.is_free(a)
	func clear(a, b): return inner.clear(a, b)
	func way(a, b): return inner.way(a, b)
	func nearest(a, b): return inner.nearest(a, b)
	func door(a, b): inner.door(a, b)
	func is_open(a): return inner.is_open(a)
	func is_inside(a): return inner.is_inside(a)
	func sees(a, b): return inner.sees(a, b)
	func shot(a, b): return inner.shot(a, b)
	func look_around(a, b, c, d, e := 360): return inner.look_around(a, b, c, d, e)


## Values of another kind, missing ones, huge ones, in random places.
func _damaged(scene: String) -> void:
	var keep = kit.lib.of("rules/keep").new()
	var w = _start(scene, 2, 3)
	kit.run(w, 20.0)
	var whole: Dictionary = keep.plainly(keeping.save(w))
	kit.ok(scene + ": nonsense is refused", _put(w, "") != "" and _put(w, "DG1:99:abcd") != "" and _put(w, keep.to_text({"version": 1})) != "")
	var dice := RandomNumberGenerator.new()
	dice.seed = 21
	var refused := 0
	var from := Time.get_ticks_msec()
	var tries := 40
	for t in tries:
		var bad: Dictionary = whole.duplicate(true)
		for n in 1 + dice.randi() % 3:
			_damage(bad, dice)
		var print_before := hash(var_to_bytes(keep.plainly(w.s)))
		if _put(w, keep.to_text(bad)) != "":
			refused += 1
			if hash(var_to_bytes(keep.plainly(w.s))) != print_before:
				kit.ok(scene + ": a refused save changes nothing", false)
		else:
			kit.run(w, 1.0)
			w = _start(scene, 2, 3)
	print("  %s: %d of %d damaged saves refused, %d ms each" % [scene, refused, tries, (Time.get_ticks_msec() - from) / tries])
	kit.ok(scene + ": damaged saves are refused or do no harm", true)


func _damage(at, dice: RandomNumberGenerator) -> void:
	while true:
		if at.is_empty():
			return
		var key = at.keys()[dice.randi() % at.size()] if at is Dictionary else dice.randi() % at.size()
		if (at[key] is Dictionary or at[key] is Array) and dice.randf() < 0.9:
			at = at[key]
			continue
		match dice.randi() % 5:
			0:
				at[key] = "x"
			1:
				at[key] = NAN
			2:
				at[key] = {}
			3:
				at[key] = 1.0e30
			4:
				if at is Dictionary:
					at.erase(key)
				else:
					at.remove_at(key)
		return
