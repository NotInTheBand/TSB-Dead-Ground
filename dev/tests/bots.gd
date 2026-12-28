extends SceneTree
## Test players go through the whole scene from start to end and see only what a player sees.
##   godot --headless --path . --script dev/tests/bots.gd [-- seeds=4 habit=careful players=1 tell]
## They say whether the scene can be played and how numbers change it. They don't say whether it is fun.

const MOST_MINUTES := 16.0
const LIVES := 3            # times that everybody may fall before a try counts as given up

var jobs := []
var out := []
var tell := false
var part := -1
var parts := 1
var of := 0


func _init() -> void:
	var seeds := 3
	var only := ""
	var people := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seeds="):
			seeds = int(a.get_slice("=", 1))
		elif a.begins_with("habit="):
			only = a.get_slice("=", 1)
		elif a.begins_with("players="):
			people = int(a.get_slice("=", 1))
		elif a.begins_with("part="):
			part = int(a.get_slice("=", 1).get_slice("/", 0))
			parts = int(a.get_slice("/", 1))
			of = int(a.get_slice("/", 2))
		elif a == "tell":
			tell = true
	for players in ([1, 2] if people < 3 else [people]):
		for habit in ["careful", "loud", "greedy", "skipper"]:
			if (only == "" or only == habit) and (people == 0 or people == players):
				for s in seeds:
					jobs.append({"habit": habit, "players": players, "seed": s + 1})
	var began := Time.get_ticks_msec()
	jobs.sort_custom(func(a, b): return a.seed < b.seed)
	if part >= 0:
		# one of several programs that share the work: threads of one program only got into each other's way
		var until := began + 42000
		for k in range(part, jobs.size(), parts):
			if Time.get_ticks_msec() < until:
				out.append(_play(jobs[k]))
		var f := FileAccess.open(_file(part), FileAccess.WRITE)
		f.store_string(var_to_str(out))
		f.close()
		quit()
		return
	parts = mini(clampi(OS.get_processor_count(), 1, 6), jobs.size())
	var running := []
	for k in parts:
		var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "dev/tests/bots.gd", "--"]
		args.append_array(OS.get_cmdline_user_args())
		args.append("part=%d/%d/%d" % [k, parts, OS.get_process_id()])
		running.append(OS.create_process(OS.get_executable_path(), args))
	while running.any(func(p): return OS.is_process_running(p)):
		OS.delay_msec(100)
	of = OS.get_process_id()
	for k in parts:
		var got = str_to_var(FileAccess.get_file_as_string(_file(k)))
		if got is Array:
			out.append_array(got)
		DirAccess.remove_absolute(_file(k))
	_say(Time.get_ticks_msec() - began)
	quit(0 if _fair() else 1)


func _file(k: int) -> String:
	return OS.get_temp_dir().path_join("dead_ground_bots_%d_%d.txt" % [of, k])


func _play(job: Dictionary) -> Dictionary:
	var kit = load("res://dev/tests/kit.gd").new()
	var roles := ["scout", "driver", "medic", "signaller"]
	var roles_now := []
	for k in job.players:
		roles_now.append(roles[(job.seed + k) % 4])
	var w = kit.world(kit.street(), roles_now, job.seed)
	var bots := []
	for k in job.players:
		var b = load("res://dev/tests/bot.gd").new()
		b.setup(kit.lib, "p%d" % (k + 1), job.habit if k == 0 else "follower", job.seed * 10 + k, w.body.sees, "" if k == 0 else "p1")
		bots.append(b)
	var where_down := []
	var first_back := -1.0
	while w.over.is_empty() and w.time < MOST_MINUTES * 60.0 and w.count.back < LIVES:
		w.body.tick(0.05)
		w.tick(0.05)
		if w.turn % 4 == 0:
			for b in bots:
				var before: String = w.s.heroes[b.id].state
				b.think(w)
				if w.s.heroes[b.id].state == "down" and b.get_meta("was", "") != "down":
					where_down.append("%s at %s, %.0f s" % [b.id, w.s.heroes[b.id].at.round(), w.time])
				b.set_meta("was", w.s.heroes[b.id].state)
	var r := {"job": job, "how": "through" if w.over.get("how", "") == "through" else ("given up" if w.count.back >= LIVES else "out of time"), "minutes": w.time / 60.0, "back": w.count.back, "woken": w.count.woken,
		"killed": w.count.killed, "shots": w.count.shots, "down": 0, "lowest": 100, "quiet": 0.0, "pressure": 0.0, "where": where_down, "skipped": [], "at": w.s.heroes.p1.at, "now": bots[0].now, "found": w.count.found}
	for n in w.count.down.values():
		r.down += n
	for b in bots:
		r.lowest = mini(r.lowest, b.log.lowest)
		r.where.append("%s quiet %.0f s at %s; pressed %.0f s at %s" % [b.id, b.log.quiet, b.log.get("quiet_at", ""), b.log.pressure, b.log.get("pressure_at", "")])
		r.quiet = maxf(r.quiet, b.log.quiet)
		r.pressure = maxf(r.pressure, b.log.pressure)
	r.skipped = bots[0].log.skipped
	return r


func _say(msec: int) -> void:
	out.sort_custom(func(a, b): return [a.job.players, a.job.habit, a.job.seed] < [b.job.players, b.job.habit, b.job.seed])
	var groups := {}
	for r in out:
		var k := "%-8s %d" % [r.job.habit, r.job.players]
		if not groups.has(k):
			groups[k] = []
		groups[k].append(r)
		if tell:
			print("%s seed %d: %s, %.1f min, back %d, down %d, lowest %d, woken %d, killed %d, shots %d, quiet %.0f, pressed %.0f" % [k, r.job.seed, r.how, r.minutes, r.back, r.down, r.lowest, r.woken, r.killed, r.shots, r.quiet, r.pressure])
			print("      down: %s" % [r.where])
			print("      left out: %s" % [r.skipped])
			if r.how != "through":
				print("      ended at %s with %s" % [r.at, r.now])
	print("habit  people | through | without a new beginning | minutes | down | lowest health | woken | killed | shots | quiet s | pressed s")
	for k in groups:
		var g: Array = groups[k]
		var mean := func(f: String) -> float: return g.reduce(func(a, r): return a + r[f], 0.0) / g.size()
		print("%s     | %2d of %2d |  %2d of %2d | %4.1f | %.1f | %3.0f | %4.1f | %4.1f | %4.1f | %3.0f | %3.0f" % [k, g.filter(func(r): return r.how == "through").size(), g.size(),
			g.filter(func(r): return r.how == "through" and r.back == 0).size(), g.size(), mean.call("minutes"), mean.call("down"), mean.call("lowest"), mean.call("woken"), mean.call("killed"), mean.call("shots"), mean.call("quiet"), mean.call("pressure")])
	print("%d plays in %.0f s%s" % [out.size(), msec / 1000.0, "" if jobs.size() == out.size() else ", no time for %d more" % (jobs.size() - out.size())])


## Fails only if the scene can't be played any more, not over a number that has moved a little.
func _fair() -> bool:
	var through := out.filter(func(r): return r.how == "through").size()
	var careful := out.filter(func(r): return r.job.habit == "careful")
	var good: bool = through * 2 >= out.size() and (careful.is_empty() or careful.filter(func(r): return r.how == "through").size() * 10 >= careful.size() * 6)
	print("all %d ok" % out.size() if good else "NOT ok: too few get through (%d of %d)" % [through, out.size()])
	return good
