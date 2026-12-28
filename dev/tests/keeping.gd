extends SceneTree
## A match saved in the middle and gone on with has to come out exactly like one that was never interrupted, tick by tick.

var kit
var keeping
var plays


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	keeping = kit.lib.of("rules/keeping")
	plays = load("res://dev/tests/plays.gd").new()
	var only := OS.get_cmdline_user_args()
	for t in [_street_goes_on, _numbers_come_back, _town_goes_on, _echo_goes_on]:
		if only.is_empty() or only == PackedStringArray(["tell"]) or t.get_method() in only:
			t.call()
	kit.done(self)


func _goes_on(what: String, scene: Dictionary, roles: Array, seed_: int, town: bool, before: int, after: int) -> void:
	var w = plays.world(scene, roles, seed_, town)
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_ * 7
	plays.play(w, dice, before)
	if not w.over.is_empty():
		return
	var d: Dictionary = keeping.save(w)
	kit.ok("%s: no player's name in it" % what, not var_to_str(d).contains("Zebedee"))
	# as it lies on the disk: through text and back
	var text: String = keeping.to_text(d)
	var again: Dictionary = keeping.from_text(text)
	var size := text.length()
	var other = plays.world(scene, roles, seed_ + 1000, town)
	var why: String = keeping.load_state(other, bytes_to_var(var_to_bytes(d)))
	kit.ok("%s: can be loaded (%s)" % [what, why], why == "")
	if why != "":
		return
	kit.ok("%s: the names are back" % what, other.s.heroes.values().all(func(h): return h.name.begins_with("Zebedee")))
	var same: String = plays.differs(d, keeping.save(other))
	kit.ok("%s: what was loaded is what was saved (%s)" % [what, same], same == "")
	var by_text = plays.world(scene, roles, seed_ + 2000, town)
	why = keeping.load_state(by_text, again)
	kit.ok("%s: also through text (%s)" % [what, why], why == "")
	var dice_2 := RandomNumberGenerator.new()
	dice_2.seed = dice.seed
	dice_2.state = dice.state
	for part in 8:
		plays.play(w, dice, after / 8)
		plays.play(other, dice_2, after / 8)
		same = plays.differs(keeping.save(w), keeping.save(other))
		if same != "":
			kit.ok("%s: the same %d ticks later (%s)" % [what, (part + 1) * after / 8, same], false)
			return
	kit.ok("%s: the same for %d ticks" % [what, after], true)
	plays.play(by_text, dice_2, 100)
	print("%s: %d letters, states %s, back %d" % [what, size, w.s.heroes.values().map(func(h): return h.state), w.count.back])


func _street_goes_on() -> void:
	for s in 6:
		_goes_on("street, seed %d" % s, kit.street(), [["driver"], ["scout", "medic"], ["driver", "medic", "scout", "signaller"]][s % 3], s, false, 900 + s * 700, 800)


func _town_goes_on() -> void:
	for s in 3:
		_goes_on("town, seed %d" % s, plays.square(), ["driver", "medic"], s, true, 700 + s * 1100, 800)


func _numbers_come_back() -> void:
	var dice := RandomNumberGenerator.new()
	var d := {"a": [], "far": INF, "at": Vector2(0.1, INF), "all": {}}
	for i in 5000:
		d.a.append(dice.randf() * pow(10.0, dice.randi() % 6))
		d.all[i] = Vector2(dice.randf(), dice.randf() * 1000.0)
	kit.ok("numbers come back to the last digit", keeping.from_text(keeping.to_text(d)) == d)
	kit.ok("a number that is none", keeping.from_text('{"type":"Dictionary","args":["s:a","sn:#000000000000f8ff"]}').get("a") == null)


## Everything at once: townspeople, cars, the safehouse with its jobs and hired men, refugees at the gate.
func _echo_goes_on() -> void:
	for players in [1, 3]:
		var made: Array = kit.scene_with_all("echo_eve", players, 4)
		var w = made[0]
		var dice := RandomNumberGenerator.new()
		dice.seed = 5
		plays.play(w, dice, 900)
		# somebody was hired, so there are men who follow
		made[2].jobs.found(1000)
		for man in made[2].hiring.men.keys().slice(0, 2):
			made[2].hiring.pick("p1", man, true)
		for man in made[2].hiring.m.draft.keys():
			made[2].hiring.give("p1", man, "p%d" % players)
		var hired: Dictionary = made[2].hiring.buy("p1")
		kit.ok("two men are hired (%s)" % [hired], hired.size() == 2)
		for man in hired:
			made[2].hired.join(man)
		plays.play(w, dice, 300)
		var d: Dictionary = keeping.from_text(keeping.to_text(keeping.save(w)))
		var again: Array = kit.scene_with_all("echo_eve", players, 99)
		var why: String = keeping.load_state(again[0], d)
		kit.ok("Echo with %d: can be loaded (%s)" % [players, why], why == "")
		var dice_2 := RandomNumberGenerator.new()
		dice_2.seed = dice.seed
		dice_2.state = dice.state
		var same := ""
		for part in 6:
			plays.play(w, dice, 100)
			plays.play(again[0], dice_2, 100)
			same = plays.differs(keeping.save(w), keeping.save(again[0]))
			if same != "":
				same = "%d ticks later: %s" % [(part + 1) * 100, same]
				break
		kit.ok("Echo with %d: the same (%s)" % [players, same], same == "")
		print("Echo with %d: %d letters, hired %s" % [players, keeping.to_text(d).length(), w.s.crew.hired.keys()])
		for all in [made, again]:
			for i in [3, 2, 1]:
				if all[i] != null:
					all[i].close()
