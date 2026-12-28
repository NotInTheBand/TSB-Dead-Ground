extends SceneTree
## A match saved in the middle and gone on with has to come out exactly like one that was never interrupted, tick by tick.
## Here with a small made-up street and town. dev/tests/whole.gd does the same with the scenes.

var kit
var keeping
var plays


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	keeping = kit.lib.of("rules/keeping")
	plays = load("res://dev/tests/plays.gd").new()
	var only := OS.get_cmdline_user_args()
	for t in [_street_goes_on, _town_goes_on]:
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
