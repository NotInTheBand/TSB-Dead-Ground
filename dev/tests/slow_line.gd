extends SceneTree
## A crowd, four players and twenty recruits: what the views cost, and what a friend with a narrow line still sees.
##   godot --headless --path . --script dev/tests/slow_line.gd [-- crowd=100,200,400 seconds=20]

var kit = load("res://dev/tests/kit.gd").new()
var args := {"crowd": "100", "seconds": "8"}


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.contains("="):
			args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	for n in args.crowd.split(","):
		_crowd(int(n), 0.0)
	_crowd(int(args.crowd.get_slice(",", 0)), 6000.0)
	_recovers()
	kit.done(self)


func _group(roles: Array):
	var g = load("res://dev/tests/group.gd").new()
	g.whole = true
	if not g.setup(kit, kit.lib.json("data/scenes/echo_home"), roles, 1, {"delay": 0.05}):
		kit.ok("they begin", false)
	return g


## Everybody stays alive and awake, so that it is the same fight all the time.
func _hold(w) -> void:
	for h in w.s.heroes.values():
		h.health = 100.0
		h.state = "up"
	for i in w.s.infected.values():
		if str(i.id).begins_with("crowd"):
			i.health = 1e6
			i.state = "awake"


func _crowd(n: int, speed: float) -> void:
	var g = _group(["driver", "medic", "scout", "signaller"])
	var w = g.w
	var crew = w.guests.filter(func(x): return x.get("KIND") == "crew")[0]
	var who: Array = crew.men_data().keys().slice(0, 20)
	for k in who.size():
		crew.join(who[k], "p%d" % (k % 4 + 1))
	var led: int = crew.hiring.living().size()
	var from: Vector2 = w.s.heroes.p1.at
	for k in n:
		var at: Vector2 = w.body.nearest(from, from + Vector2.from_angle(k * 2.4) * (12.0 + 38.0 * sqrt(float(k) / n)))
		w.infected.add(w, {"id": "crowd_%d" % k, "kind": "stander", "at": [at.x, at.y]})
	g.pass_time(1.0, func(): _hold(w))
	if speed > 0.0:
		g.back[0].speed = speed
	var sent: Array = g.back.map(func(l): return l.sent)
	var worst := [0, 0, 0]
	var lately := []
	var ages := [0.0]
	var seen := [0]
	var took := [0]
	var t := float(args.seconds)
	g.pass_time(t, func():
		_hold(w)
		lately.append(g.back.map(func(l): return l.sent))
		if lately.size() > 20:
			var was: Array = lately.pop_front()
			for k in 3:
				worst[k] = maxi(worst[k], g.back[k].sent - was[k])
		ages[0] = maxf(ages[0], w.time - g.guests[0]._newest.time)
		seen[0] = maxi(seen[0], g.guests[0]._newest.seen.size()))
	for k in 3:
		sent[k] = (g.back[k].sent - sent[k]) / t / 1000.0
	print("  %d infected, %d recruits%s: KB a second %s, the worst second %s, largest packet %d, up to %d in sight, the picture is %.2f s old at most, %d views spared" % [n, led, "" if speed == 0.0 else ", the first friend gets %d KB a second" % (speed / 1000.0),
		sent.slice(0, 3).map(func(x): return snappedf(x, 0.1)), worst.map(func(x): return snappedf(x / 1000.0, 0.1)), g.back.map(func(l): return l.most).max(), seen[0], ages[0], g.host.told.spared])
	kit.ok("everybody is there", led == 20 and g.host.seats.size() == 4)
	if speed > 0.0:
		kit.ok("a narrow line doesn't pile up old pictures", ages[0] < 3.0)
	else:
		kit.ok("a good line gets every view", g.host.told.spared == 0)
	g.let_go()


## Nothing gets through for a while, then it does: the next picture is there soon, and news in between aren't lost.
func _recovers() -> void:
	var g = _group(["driver", "medic"])
	g.host.is_free = func(_from): return not g.back[0].cut
	g.back[0].cut = true
	var before: int = g.back[0].packets
	g.w.tell("p2", {"kind": "no", "text": "while nothing got through"})
	var n: int = g.host.seats[1].n
	g.pass_time(3.0)
	kit.ok("no view is made for whom something still waits", g.host.seats[1].n == n and g.host.told.spared > 10)
	g.back[0].cut = false
	g.pass_time(0.6)
	kit.ok("afterwards the picture is new at once", g.w.time - g.guests[0]._newest.time < 0.3 and g.back[0].packets > before)
	g.let_go()
