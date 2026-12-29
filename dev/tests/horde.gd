extends SceneTree
## What hundreds of awake infected cost in the rules, part by part, and fingerprints of all that they did and of what the players were
## told: a change that is only quicker keeps both.
##   godot --headless --path . --script dev/tests/horde.gd                                short, for dev/check.py
##   ... -- [scenes=field,shots,street,soldiers] [count=400] [seconds=30] [seed=1] [parts] [by_turns] [off=name,name] [on=name,name:number]
## `flip`: every savings switch on and off again every 2.5 s, as a try in the game does it. `by_turns`: with the ways of body_yard/hops.gd. `parts` counts and times what is asked of the body, which makes everything slower.
## Milliseconds of this computer: compare versions with each other, they say nothing about the game. `off` and `on` switch savings of
## rules/infected.gd (its `saves`).

const SCENES := ["field", "shots", "street", "soldiers"]      # and "wide": the field, all of them far off at first
var kit
var args := {"scenes": "", "count": "400", "seconds": "30", "seed": "1", "off": "", "on": ""}
var parts := false
var flips := false


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var given := OS.get_cmdline_user_args()
	for a in given:
		if "=" in a:
			args[a.get_slice("=", 0)] = a.get_slice("=", 1)
		elif a == "parts":
			parts = true
		elif a == "flip":
			flips = true
		elif a == "by_turns":
			kit.by_turns = true
	var short := given.is_empty()
	if short:
		args.count = "120"
		args.seconds = "8"
	var infected = kit.lib.of("rules/infected")
	for s in ["off", "on"]:
		for n in args[s].split(",", false):
			infected.saves[n.get_slice(":", 0)] = float(n.get_slice(":", 1)) if ":" in n else s == "on"
	for name in SCENES if args.scenes == "" else Array(args.scenes.split(",")):
		var got := _play(name, int(args.count), float(args.seconds), int(args.seed))
		if short:
			kit.ok("%s: they are awake" % name, got.awake > 40)
			var again := _play(name, int(args.count), float(args.seconds), int(args.seed), false)
			kit.ok("%s: twice the same" % name, got.mark == again.mark)
	kit.done(self)


## The body, with a clock at each thing that the rules ask of it.
class Clocked extends "res://dead_ground/body_yard/ground.gd":
	var took := {}

	func _note(what: String, from: int) -> void:
		var t: Array = took.get_or_add(what, [0, 0])
		t[0] += 1
		t[1] += Time.get_ticks_usec() - from

	func sees(a: Vector2, b: Vector2) -> bool:
		var from := Time.get_ticks_usec()
		var out := super(a, b)
		_note("sees", from)
		return out

	func nearest(a: Vector2, b: Vector2) -> Vector2:
		var from := Time.get_ticks_usec()
		var out := super(a, b)
		_note("nearest", from)
		return out

	func way(a: Vector2, b: Vector2) -> float:
		var from := Time.get_ticks_usec()
		var out := super(a, b)
		_note("way", from)
		return out

	func go(id: String, to: Vector2, speed: float) -> void:
		var from := Time.get_ticks_usec()
		super(id, to, speed)
		_note("go", from)

	func is_inside(at: Vector2) -> String:
		var from := Time.get_ticks_usec()
		var out := super(at)
		_note("is_inside", from)
		return out


func _scene(name: String, count: int) -> Dictionary:
	var f: Dictionary
	var some := []
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	if name == "street":
		f = kit.street()
		var ground = kit.lib.of("body_yard/ground").new()
		ground.setup(f)
		while some.size() < count:
			var at := Vector2(dice.randf_range(-40.0, 40.0), dice.randf_range(-15.0, 205.0))
			if ground.is_free(at) and ground.is_inside(at) == "":
				some.append(at)
		f.start = [[0, 90, 1.57], [2, 120, -1.57], [-2, 92, 1.57], [3, 118, -1.57]]
	else:
		var more := {"size": [-120, -120, 120, 120], "light": {"hour": 1, "dark": 0.6, "night": true}, "start": [[0, 0, 0], [2, 0, 0], [0, 2, 0], [2, 2, 0]],
			"lights": [{"id": "lamp", "kind": "lamp", "at": [0, 0], "high": 4.6, "reach": 16}], "walls": []}
		for k in 9:           # nine walls, so that straight on isn't always the way
			var c := Vector2.from_angle(k * TAU / 9.0) * 22.0
			var on := Vector2.from_angle(k * TAU / 9.0 + PI / 2.0) * 5.0
			more.walls.append({"from": [c.x - on.x, c.y - on.y], "to": [c.x + on.x, c.y + on.y]})
		if name == "soldiers":
			var men := []
			for k in 20:
				var at := Vector2.from_angle(k * TAU / 20.0) * 5.0
				men.append({"id": "s%d" % k, "side": "west", "at": [at.x, at.y], "facing": at.angle(), "task": "defend"})
			more.soldiers = {"posts": [{"id": "post", "side": "west", "at": [0, 0], "radius": 8}], "men": men}
		f = kit.field(more)
		while some.size() < count:
			some.append(Vector2.from_angle(dice.randf() * TAU) * (dice.randf_range(14.0, 60.0) if name != "wide" else dice.randf_range(40.0, 115.0)))
	f.infected = []
	for k in count:
		f.infected.append({"id": "z%d" % k, "kind": "stander" if k % 12 else "stander_helmet", "at": [some[k].x, some[k].y], "facing": dice.randf() * TAU, "players": 1})
	return f


func _play(name: String, count: int, seconds: float, seed_: int, says := true) -> Dictionary:
	var f := _scene(name, count)
	var body = Clocked.new() if parts else kit.lib.of("body_yard/ground").new()
	body.library = kit.lib
	body.by_turns = kit.by_turns
	body.setup(f)
	var players := []
	for k in 4:
		players.append({"id": "p%d" % (k + 1), "name": "Player %d" % (k + 1), "role": ["driver", "medic", "scout", "signaller"][k]})
	var w = kit.lib.of("rules/world").new()
	w.setup(kit.lib, body, f, players, seed_)
	var guests: Dictionary = kit.lib.of("rules/guests").add(w, seed_)
	var steps := []
	var bodies := []
	var told := HashingContext.new()        # what the players see and hear of it
	told.start(HashingContext.HASH_MD5)
	var one := 0
	var awake := 0
	var thought := 0
	var most := 0
	var last := {}
	var waits := {true: [0], false: [0]}      # steps between two thoughts: of those who hunt close by, and of the others
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_ * 101
	var middle: Vector2 = w.s.heroes.p1.at
	for k in roundi(seconds / 0.05):
		if flips and k % 50 == 0:
			for n in ["turns", "ears"]:
				w.infected.saves[n] = k % 100 == 50
			body.by_turns = k % 100 == 50
		if k % 40 == 0:
			w.wish("p%d" % (k / 40 % 4 + 1), {"do": "go", "at": [middle.x + dice.randf_range(-4.0, 4.0) , middle.y + dice.randf_range(-12.0, 12.0)], "run": k % 80 == 0})
		for h in w.s.heroes.values():
			h.health = 100.0
		var makes := Time.get_ticks_usec()        # a noise is part of the rules, whoever makes it
		if k == 0 or k % 100 == 0:
			w.noise.make(w, "shot", middle, 90.0)       # everybody up
		if name == "shots" and k % 7 == 0:
			w.noise.make(w, "shot", middle + Vector2(k % 5, k % 3), 60.0)
		makes = Time.get_ticks_usec() - makes
		if body.get("took") != null and k == 20:
			body.took = {}
		var t := Time.get_ticks_usec()
		body.tick(0.05)
		var t2 := Time.get_ticks_usec()
		w.tick(0.05)
		var t3 := Time.get_ticks_usec()
		if k >= 20:
			bodies.append(t2 - t)
			steps.append(t3 - t2 + makes)
		if k % 10 == 9:
			for h in w.s.heroes.values():
				told.update(var_to_str([w.view(h.id), w.news(h.id)]).to_utf8_buffer())
		one = 0
		var now := 0
		for i in w.s.infected.values():
			one += int(w.infected.is_awake(i))
			if i.get("thought", -1) == w.turn:
				now += 1
				if last.has(i.id):
					var close: bool = i.state == "hunt" and i.at.distance_to(i.last) < 6.0
					waits[close].append(w.turn - last[i.id])
				last[i.id] = w.turn
		thought += now
		most = maxi(most, now if k > 20 else 0)
		awake += one
	var left := 0
	var states := {}
	for i in w.s.infected.values():
		left += int(i.state != "dead")
		states[i.state] = states.get(i.state, 0) + 1
	var all := [var_to_str(w.s.infected), w.rng.state]
	for id in w.s.infected:
		all.append(body.where(id))
	var mark := str(all).md5_text().left(10)
	var shown := told.finish().hex_encode().left(10)
	if says:
		var line := "%-9s %d awake on average, %d left. Rules %s | ways and walking %s | %s | told %s | %s" % [name, awake / roundi(seconds / 0.05), left, _ms(steps), _ms(bodies), mark, shown, states]
		if thought > 0:
			line += " | %.0f think in a step, %d at most" % [thought / (seconds * 20.0), most]
			for close in waits:
				waits[close].sort()
				line += ", %s each %d, at worst %d" % ["close hunters" if close else "others", waits[close][waits[close].size() / 2], waits[close][-1]]
		print(line)
		if parts:
			for n in body.took:
				print("      %-10s %7.1f a step, %6.3f ms a step" % [n, body.took[n][0] / float(steps.size()), body.took[n][1] / 1000.0 / steps.size()])
	kit.lib.of("rules/guests").close(guests)
	return {"mark": mark + shown, "awake": awake / roundi(seconds / 0.05), "rules": steps}


func _ms(a: Array) -> String:
	var sum := 0
	for x in a:
		sum += x
	a.sort()
	return "%.2f ms, 1 in 20 %.2f, worst %.2f" % [sum / 1000.0 / a.size(), a[a.size() * 95 / 100] / 1000.0, a[-1] / 1000.0]
