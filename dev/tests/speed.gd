extends SceneTree
## How long a tick takes with 60 infected awake and 4 heroes. Says it, and complains only if it is far off, because
## computers differ.


func _init() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	var f: Dictionary = kit.street()
	f.infected = []
	for k in 60:
		f.infected.append({"id": "z%d" % k, "kind": "stander", "at": [-6.0 + (k % 9) * 1.5, 60.0 + (k / 9) * 9.0], "facing": 0, "players": 1})
	f.start = [[0, 40, 1.57], [2, 160, -1.57], [-4, 44, 1.57], [5, 165, -1.57]]
	var w = kit.world(f, ["driver", "medic", "scout", "signaller"])
	var ticks := []
	var bodies := []
	var views := []
	var awake := 0
	for k in 1200:
		if k % 60 == 0:
			for h in w.s.heroes.values():
				h.health = 100.0
				w.noise.make(w, "test", h.at, 60.0)
			w.wish("p%d" % (k / 60 % 4 + 1), {"do": "go", "at": [-5 + k % 11, 50 + k % 100], "run": true})
		var t := Time.get_ticks_usec()
		w.body.tick(0.05)
		var t2 := Time.get_ticks_usec()
		w.tick(0.05)
		var t3 := Time.get_ticks_usec()
		w.view("p1")
		views.append(Time.get_ticks_usec() - t3)
		bodies.append(t2 - t)
		ticks.append(t3 - t2)
		awake = maxi(awake, w.s.infected.values().filter(func(i): return w.infected.is_awake(i)).size())
	for l in [ticks, bodies, views]:
		l.sort()
	var mean: float = ticks.reduce(func(a, b): return a + b) / 1200.0
	var body_mean: float = bodies.reduce(func(a, b): return a + b) / 1200.0
	print("%d awake. Rules %.2f ms on average, %.2f at worst 1%%. Ground %.2f, %.2f. A view %.2f" % [awake, mean / 1000.0, ticks[1188] / 1000.0, body_mean / 1000.0, bodies[1188] / 1000.0, views[600] / 1000.0])
	kit.ok("60 awake", awake >= 50)
	kit.ok("under 10 ms", mean + body_mean < 10000.0)
	_five(kit, w)
	kit.done(self)


class Men:
	var men := []

	func eyes(player: String) -> Array:
		return men if player == "p1" else []


## One look with one pair of eyes and with five, among the 60.
func _five(kit, w) -> void:
	var h: Dictionary = w.s.heroes.p1
	var took := []
	for k in int(w.numbers.snow.most):
		w.snow._lay(w, h.at + Vector2.from_angle(k * 0.7) * (k % 40), 0.0, 0)      # as many tracks as there can be
	for n in [0, 4]:
		var g := Men.new()
		for k in n:
			g.men.append({"who": "m%d" % k, "x": h.at.x + k - 2.0, "z": h.at.y + 2.0, "look": k * 1.5, "width": 1.75, "far": 40.0, "ear": 3.0})
		w.guests = [g]
		var t := Time.get_ticks_usec()
		for k in 300:
			w.turn += 2
			h.look_round = -1.0 if k % 3 == 0 else INF      # spots and doors in every third look, as in a match
			w.sight.look(w, h)
		took.append((Time.get_ticks_usec() - t) / 300.0)
	w.guests = []
	h.look_round = -1.0
	print("a look with one pair of eyes %.2f ms, with five %.2f ms (every second tick for each player)" % [took[0] / 1000.0, took[1] / 1000.0])
	kit.ok("five pairs of eyes under 5 ms", took[1] < 5000.0)
