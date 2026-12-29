extends SceneTree
## How a crowd that heard a shot gets to a player, seen from there: when the first and when half of them are there, from how many sides, how wide they
## come, from how far off they begin to hunt, and how long they still follow somebody who is gone. For whoever changes how they think.
##   godot --headless --path . --script dev/tests/hunt.gd                                 short, with limits, for dev/check.py
##   ... -- [places=open,ring,street] [count=200] [seeds=4] [level=hard] [on=far,herds:15,turns:50]      only the numbers
## open: all of them from one side, 35 to 75 metres off. ring: from all around, 20 to 100. street: down Cooper Street. Same seeds, same numbers.

const PLACES := ["open", "ring", "street"]
const COMES := 90.0          # seconds in which they come, then the player is gone
const GONE := 25.0
var kit
var args := {"places": "", "count": "200", "seeds": "4", "level": "hard", "on": ""}


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	var short := OS.get_cmdline_user_args().is_empty()
	if short:
		args.count = "60"
		args.seeds = "1"
	for n in args.on.split(",", false):
		kit.lib.of("rules/infected").saves[n.get_slice(":", 0)] = float(n.get_slice(":", 1)) if ":" in n else true
	for name in PLACES if args.places == "" else Array(args.places.split(",")):
		var all := {}
		for s in int(args.seeds):
			var one := _play(name, int(args.count), s + 1)
			for k in one:
				all[k] = all.get(k, []) + [one[k]]
		var line := "%-7s" % name
		for k in all:
			line += " | %s %.*f" % [k, 0 if _mean(all[k]) >= 100.0 else 1, _mean(all[k])]
		print(line)
		if short:
			kit.ok("%s: somebody gets there (%.0f s)" % [name, _mean(all["first after"])], _mean(all["first after"]) < 60.0)
			kit.ok("%s: nobody hunts for long whom they can't see" % name, _mean(all["last lets go after"]) < 9.0)
	kit.done(self)


func _mean(a: Array) -> float:
	return a.reduce(func(x, y): return x + y, 0.0) / a.size() if not a.is_empty() else 0.0


func _scene(name: String, count: int, seed_: int) -> Dictionary:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7 + seed_
	var some := []
	var f: Dictionary
	if name == "street":
		f = kit.street()
		var ground = kit.lib.of("body_yard/ground").new()
		ground.setup(f)
		while some.size() < count:
			var at := Vector2(dice.randf_range(-40.0, 40.0), dice.randf_range(-10.0, 205.0))
			if ground.is_free(at) and ground.is_inside(at) == "" and at.distance_to(Vector2(0, 100)) > 18.0:
				some.append(at)
		f.start = [[0, 100, 1.57]]
	else:
		var more := {"size": [-120, -120, 120, 120], "start": [[0, 0, 0]], "light": {"hour": 1, "dark": 0.6, "night": true}, "lights": [{"id": "lamp", "kind": "lamp", "at": [0, 0], "high": 4.6, "reach": 16}], "walls": []}
		for k in 9:
			var c := Vector2.from_angle(k * TAU / 9.0) * 22.0
			var on := Vector2.from_angle(k * TAU / 9.0 + PI / 2.0) * 5.0
			more.walls.append({"from": [c.x - on.x, c.y - on.y], "to": [c.x + on.x, c.y + on.y]})
		f = kit.field(more)
		while some.size() < count:
			some.append(Vector2.from_angle(dice.randf_range(-0.35, 0.35)) * dice.randf_range(35.0, 75.0) if name == "open" else Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(20.0, 100.0))
	f.infected = []
	for k in count:
		f.infected.append({"id": "z%d" % k, "kind": "stander" if k % 12 else "stander_helmet", "at": [some[k].x, some[k].y], "facing": dice.randf() * TAU, "players": 1})
	return f


func _play(name: String, count: int, seed_: int) -> Dictionary:
	var w = kit.world(_scene(name, count, seed_), ["driver"], seed_)
	w.s.level = args.level
	var h: Dictionary = w.s.heroes.p1
	var came := {}               # id -> [when within 8 metres, from which side]
	var there := {}              # id -> when it could nearly touch
	var began := []              # metres from which they began to hunt
	var was := {}
	var wide := []
	var line := [0, 0]
	var before := {}             # id -> where it was half a second ago, and which way it had come then
	var walks := [0, 0, 0]       # looks at hunters 2 to 8 metres off, who of them stood, who had turned round
	var let_go := []
	var hunts := {}
	var gone := -1.0
	while w.time < COMES + GONE:
		h.health = 100.0
		h.rest = 9.0
		if w.turn < 1200 and w.turn % 200 == 2:
			w.noise.make(w, "shot", h.at, 110.0)
		if gone < 0.0 and w.time >= COMES:
			gone = w.time
			for i in w.s.infected.values():
				if i.state == "hunt" and i.lost < 0.5:
					hunts[i.id] = true
		if gone >= 0.0:
			h.unseen = 9.0            # as if through a hedge
		w.body.tick(0.05)
		w.tick(0.05)
		var on_the_way := []
		for i in w.s.infected.values():
			var far: float = i.at.distance_to(h.at)
			if gone < 0.0:
				if far < 8.0 and not came.has(i.id):
					came[i.id] = [w.time, (i.at - h.at).angle()]
				if far < 2.0 and not there.has(i.id):
					there[i.id] = w.time
				if i.state == "hunt" and was.get(i.id, "") in ["come", "idle", "linger"]:
					began.append(far)
				if i.state == "come" and far > 12.0:
					on_the_way.append(i)
			elif hunts.has(i.id) and i.state != "hunt":
				let_go.append(w.time - gone)
				hunts.erase(i.id)
			was[i.id] = i.state
		if w.turn % 10 == 0:
			for i in w.s.infected.values():
				var was_at: Array = before.get(i.id, [i.at, Vector2.ZERO])
				var step: Vector2 = i.at - was_at[0]
				var far: float = i.at.distance_to(h.at)
				if gone < 0.0 and i.state == "hunt" and i.reel <= 0.0 and far > 2.0 and far < 8.0:
					walks[0] += 1
					walks[1] += int(step.length() < 0.05)
					walks[2] += int(step.length() >= 0.05 and was_at[1].length() >= 0.05 and step.dot(was_at[1]) < 0.0)
				before[i.id] = [i.at, step]
		if w.turn % 40 == 0 and on_the_way.size() > 8:
			wide.append(_wide(on_the_way, h.at))
			for i in on_the_way:
				line[1] += 1
				var to: Vector2 = h.at - i.at
				for o in w.near_infected(i.at, 1.6):
					var d: Vector2 = o.at - i.at
					if o.id != i.id and o.state == "come" and d.length() < 1.6 and absf(angle_difference(d.angle(), to.angle())) < 0.45:
						line[0] += 1
						break
	var times: Array = came.values().map(func(c): return c[0])
	times.sort()
	var close: Array = there.values()
	close.sort()
	var half: int = count / 2
	return {"first after": close[0] if not close.is_empty() else COMES, "half within 8 m after": times[half - 1] if times.size() >= half else COMES, "came within 8 m": float(came.size()), "sides": _sides(came.values().map(func(c): return c[1])),
		"metres wide on the way": _mean(wide), "% behind another": 100.0 * line[0] / maxi(1, line[1]), "% of the close who stand": 100.0 * walks[1] / maxi(1, walks[0]), "who turn back a minute": 120.0 * walks[2] / maxi(1, walks[0]), "hunt from metres": _mean(began), "let go after": _mean(let_go), "last lets go after": let_go[-1] if not let_go.is_empty() else 0.0, "thought better of it": float(hunts.size())}


## How far a crowd reaches across the way it goes: from the first to the last tenth, for each quarter of the sky by itself.
func _wide(all: Array, to: Vector2) -> float:
	var parts := {}
	for i in all:
		var d: Vector2 = i.at - to
		var part := posmod(roundi(d.angle() / (PI / 2.0)), 4)
		parts.get_or_add(part, []).append(d.dot(Vector2.from_angle(part * PI / 2.0 + PI / 2.0)))
	var out := []
	for some in parts.values():
		if some.size() > 4:
			some.sort()
			out.append(some[some.size() * 9 / 10] - some[some.size() / 10])
	return _mean(out)


## From how many sides out of twelve, if they were equally many from each.
func _sides(angles: Array) -> float:
	var n := {}
	for a in angles:
		var k := int(floorf(fposmod(a, TAU) / (TAU / 12.0)))
		n[k] = n.get(k, 0) + 1
	var sum := 0.0
	for k in n:
		sum -= n[k] / float(angles.size()) * log(n[k] / float(angles.size()))
	return exp(sum)
