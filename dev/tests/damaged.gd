extends SceneTree
## Saves that somebody has damaged: refused in words, or played without an error.

var kit
var keeping
var plays


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	keeping = kit.lib.of("rules/keeping")
	plays = load("res://dev/tests/plays.gd").new()
	var only := OS.get_cmdline_user_args()
	for t in [_harm_street, _harm_town]:
		if only.is_empty() or only == PackedStringArray(["tell"]) or t.get_method() in only:
			t.call()
	kit.done(self)


## Changes something somewhere, as a damaged disk or a joker would.
func _spoil(x, dice: RandomNumberGenerator, deep := 0) -> void:
	if not (x is Dictionary or x is Array):
		return
	var keys: Array = x.keys() if x is Dictionary else range(x.size())
	if keys.is_empty():
		return
	var k = keys[dice.randi() % keys.size()]
	if typeof(x[k]) in [TYPE_DICTIONARY, TYPE_ARRAY] and not x[k].is_empty() and dice.randf() < 0.9:
		return _spoil(x[k], dice, deep + 1)
	if x is Dictionary and dice.randf() < 0.25:
		x.erase(k)
		return
	x[k] = [null, "", "p1", "x".repeat(300), -1, 0, 99999999, 1e30, NAN, INF, [], [1], {}, {"a": 1}, true, Vector2(3, 80), Vector2(INF, 1), &"up"][dice.randi() % 18]


func _harm(town: bool, tries: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var refused := 0
	var played := 0
	var scene: Dictionary = plays.square() if town else kit.street()
	var roles := ["driver", "medic"]
	var w = plays.world(scene, roles, 3, town)
	var d2 := RandomNumberGenerator.new()
	d2.seed = 8
	plays.play(w, d2, 1500)
	var good: Dictionary = keeping.save(w)
	var slowest := 0
	for n in tries:
		var d := good.duplicate(true)
		var where: Array = [d, d.now, d.now.heroes.p1, d.now.infected, d.now.spots, d.now.doors, d.now.things, d.body.bodies, d.stove.heroes.p2, d.now.tide]
		if town:
			where += [d.guests.town.people.people, d.guests.town.traffic.cars, d.guests.town]
		_spoil(where[n % where.size()], dice)
		if n % 4 == 0 and d.get("now") is Dictionary:
			_spoil(d.now, dice)
		if "tell" in OS.get_cmdline_user_args():
			print("number %d: %s" % [n, plays.differs(good, d)])
		var began := Time.get_ticks_msec()
		var other = plays.world(scene, roles, 1, town)
		var why = keeping.load_state(other, d)
		if why != "":
			refused += 1
			continue
		played += 1
		plays.play(other, d2, 60)
		slowest = maxi(slowest, Time.get_ticks_msec() - began)
		if Time.get_ticks_msec() - began > 3000:
			kit.ok("number %d is quick: %s" % [n, plays.differs(good, d)], false)
	kit.ok("damaged saves: %d refused, %d played" % [refused, played], refused > tries / 5 and played > tries / 5)
	print("damaged: %d refused, %d played, the slowest %d ms" % [refused, played, slowest])


func _harm_street() -> void:
	_harm(false, 200)


func _harm_town() -> void:
	_harm(true, 80)
