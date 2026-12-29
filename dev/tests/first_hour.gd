extends SceneTree
## Somebody who plays the large land for the first time goes from Echo to the far side of Ostrel, alone (newcomer_player.gd). It says where they
## were, what they had to go for, what they found and what it cost them, minute by minute.
##   godot --headless --path . --script dev/tests/first_hour.gd [-- seed=1 level=easy minutes=60 to=1735 foot tell]

const BACKS := 6

var args := {"seed": "1", "level": "easy", "minutes": "60", "to": "1735"}
var has := []


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.contains("="):
			args[a.get_slice("=", 0)] = a.get_slice("=", 1)
		else:
			has.append(a)
	_go.call_deferred()


func _go() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	var made: Array = kit.scene_with_all("map_2", 1, int(args.seed))
	var w = made[0]
	w.wish("p1", {"do": "level", "to": args.level})
	var one = load("res://dev/tests/newcomer_player.gd").new()
	one.setup(int(args.seed) * 7)
	one.drives = not has.has("foot")
	var h: Dictionary = w.s.heroes.p1
	var empty := 0.0           # seconds without anything to go for
	var alone := 0.0           # seconds without anybody of the infected or the living in sight
	var least := 100.0
	var next := 60.0
	var was_down := 0
	var walked := 0.0
	var last: Vector2 = h.at
	var from := {"killed": 0, "shots": 0}
	while w.over.is_empty() and w.time < float(args.minutes) * 60.0 and w.count.back < BACKS and w.s.heroes.p1.at.y < float(args.to):
		if not w.places._jobs.is_empty():
			OS.delay_msec(5)
		w.body.tick(0.05)
		w.tick(0.05)
		h = w.s.heroes.p1
		walked += h.at.distance_to(last) if h.at.distance_to(last) < 5.0 else 0.0
		last = h.at
		least = minf(least, h.health)
		if w.turn % 4 == 0:
			one.think(w)
			var v: Dictionary = w.view("p1")
			if not v.goals.any(func(g): return not g.done):
				empty += 0.2
			if not v.seen.values().any(func(e): return e.kind not in ["thing", "car", "hero"]):
				alone += 0.2
		if w.count.down.p1 > was_down:
			was_down = w.count.down.p1
			print("      down at %s after %.1f min" % [h.at.round(), w.time / 60.0])
		if w.time >= next:
			next += 60.0
			var v: Dictionary = w.view("p1")
			var goals: Array = v.goals.filter(func(g): return not g.done).map(func(g): return g.id)
			print("%3d min  %-14s %-8s walked %4d m  health %3d (least %3d)  %-10s %2d+%-3d rounds  killed %3d (+%d)  shots +%d  infected near %d  nothing to go for %d s  nobody in sight %d s  %s" % [
				roundi(w.time / 60.0), str(h.at.round()), "in a car" if h.get("car", "") != "" else h.state, walked, h.health, least, v.me.weapon.id, v.me.weapon.get("rounds", 0), v.me.weapon.get("spare", 0),
				w.count.killed, w.count.killed - from.killed, w.count.shots - from.shots, w.s.infected.values().filter(func(i): return i.state != "dead" and i.at.distance_to(h.at) < 60.0).size(), empty, alone, goals])
			if has.has("tell") and v.me.get("car") != null:
				for g in w.guests:
					var t = g.get("traffic") if g.get("traffic") != null else g
					var c = t.cars.get(h.car) if "cars" in t else null
					if c != null:
						print("         %s at %s, %s, %s, drives: %s, health %d, engine %s, fuel %s, needs '%s', way of %d points, why '%s' by '%s', tries %d, wait %.0f, asked to drive: '%s'" % [h.car, c.at.round(), c.mode, c.state, c.driver, c.health, c.engine, c.fuel, c.needs, c.path.size(), c.why, c.by, c.tries, c.wait, w.wish("p1", {"do": "go", "at": v.goals.filter(func(q): return not q.done and q.has("at")).back().at, "run": true})])
			if has.has("tell"):
				print("         bag %s  pack %s" % [v.me.bag.map(func(b): return "" if b == null else "%s %s" % [b.thing, b.get("count", 1)]), [] if v.me.pack == null else v.me.pack.holds.map(func(b): return "" if b == null else "%s %s" % [b.thing, b.get("count", 1)])])
			from = {"killed": w.count.killed, "shots": w.count.shots}
			walked = 0.0
			empty = 0.0
			alone = 0.0
			least = h.health
	print("%s after %.1f minutes at %s: down %d times, begun again %d times, killed %d, shots %d, grabs %d, refused: %s" % [
		"on the far side" if h.at.y >= float(args.to) else "over: %s" % w.over if not w.over.is_empty() else "given up" if w.count.back >= BACKS else "out of time",
		w.time / 60.0, h.at.round(), w.count.down.p1, w.count.back, w.count.killed, w.count.shots, one.log.grabs, one.log.no])
	quit()
