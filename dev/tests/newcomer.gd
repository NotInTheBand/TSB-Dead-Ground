extends SceneTree
## Somebody who plays for the first time goes through a scene alone (newcomer_player.gd). No zip goes out without it.
##   godot --headless --path . --script dev/tests/newcomer.gd [-- level=easy seeds=24 scene=cooper_street from=1 programs=2 day tell]
## Without anything: a short version for dev/check.py, SEEDS plays of each level. Several levels: level=easy,normal,hard. Shares the work with two more
## programs, or as many as `programs` says. It fails if fewer get through than SHARE says. A play counts as given up after three new beginnings or 15 minutes.

const MINUTES := 15.0
const BACKS := 3
const PROGRAMS := 3          # programs=2 to leave more of the computer to others
# The aim on Normal is 16 of 24. If that is how good the level is, fewer than 12 of 24 come about once in thirty-five. Of six plays, two are nothing special.
const SEEDS := {"easy": 6, "normal": 24, "hard": 6}
const SHARE := {"easy": 0.95, "normal": 0.5, "hard": 0.0}

var args := {"level": "easy,normal", "seeds": "0", "scene": "cooper_street", "from": "1", "programs": str(PROGRAMS)}
var tell := false
var day := false            # the same without the night, to see what it changes


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "tell":
			tell = true
		elif a == "day":
			day = true
		elif a.contains("="):
			args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	var jobs := []
	for level in args.level.split(","):
		for s in int(args.seeds) if int(args.seeds) > 0 else SEEDS.get(level, 6):
			jobs.append([level, s + int(args.from)])
	if args.has("part"):
		var out := []
		for k in range(int(args.part), jobs.size(), int(args.programs)):
			out.append(_play(jobs[k][0], jobs[k][1]))
		var f := FileAccess.open(args.file, FileAccess.WRITE)
		f.store_string(var_to_str(out))
		f.close()
		quit()
		return
	var began := Time.get_ticks_msec()
	var running := []
	var files := []
	for k in int(args.programs):
		files.append(OS.get_temp_dir().path_join("dead_ground_newcomer_%d_%d.txt" % [OS.get_process_id(), k]))
		var with := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "dev/tests/newcomer.gd", "--", "part=%d" % k, "file=" + files[k]]
		for n in ["level", "seeds", "scene", "from", "programs"]:
			with.append("%s=%s" % [n, args[n]])
		if day:
			with.append("day")
		running.append(OS.create_process(OS.get_executable_path(), with))
	while running.any(func(p): return OS.is_process_running(p)):
		OS.delay_msec(100)
	var all := []
	for f in files:
		var got = str_to_var(FileAccess.get_file_as_string(f))
		if got is Array:
			all.append_array(got.filter(func(r): return r.has("level")))
		DirAccess.remove_absolute(f)
	var bad := all.size() != jobs.size()
	for level in args.level.split(","):
		var some := all.filter(func(r): return r.level == level)
		if some.is_empty():
			continue
		some.sort_custom(func(a, b): return a.seed < b.seed)
		if tell:
			for r in some:
				print(r)
		var good := some.filter(func(r): return r.how == "through")
		var mean := func(n: String) -> float: return some.reduce(func(a, r): return a + r[n], 0.0) / some.size()
		print("%-7s %d of %d through, %d without going down. Mean: %.1f minutes, %.1f grabs, %.1f times down, %.1f new beginnings, %.0f shots, weapon after %.0f s (latest %.0f), out of the yard after %.0f s"
			% [level, good.size(), some.size(), good.filter(func(r): return r.down == 0).size(), mean.call("minutes"), mean.call("grabs"), mean.call("down"), mean.call("back"), mean.call("shots"), mean.call("armed"), some.map(func(r): return r.armed).max(), mean.call("out")])
		var worn := some.filter(func(r): return r.wears >= 0.0)
		print("        a backpack on %d of %d backs, after %.0f s at the latest; %d had something in it, %d got something out" % [worn.size(), some.size(), some.map(func(r): return r.wears).max(), some.filter(func(r): return r.in_pack > 0).size(), some.filter(func(r): return r.from_pack > 0).size()])
		if args.scene == "cooper_street":
			# one in sixty misses it, whatever the infected do (29 December 2026), so one of six may
			bad = bad or worn.size() < floorf(some.size() * 0.9)
		bad = bad or good.size() < floorf(SHARE.get(level, 0.0) * some.size())
	print("%s %d plays of %s in %.0f s" % ["NOT ok:" if bad else "all ok:", all.size(), args.scene, (Time.get_ticks_msec() - began) / 1000.0])
	quit(1 if bad else 0)


func _play(level: String, seed_: int) -> Dictionary:
	var kit = load("res://dev/tests/kit.gd").new()
	var w = kit.scene_with_all(args.scene, 1, seed_, {}, {"light": {"hour": 17.5, "dark": 0.45}} if day else {})[0]
	w.wish("p1", {"do": "level", "to": level})
	var one = load("res://dev/tests/newcomer_player.gd").new()
	one.setup(seed_ * 7)
	var down := []
	while w.over.is_empty() and w.time < MINUTES * 60.0 and w.count.back < BACKS:
		var was: String = w.s.heroes.p1.state
		w.body.tick(0.05)
		w.tick(0.05)
		if was != "down" and w.s.heroes.p1.state == "down":
			down.append("%s at %.0f s" % [w.s.heroes.p1.at.round(), w.time])
		if w.turn % 4 == 0:
			one.think(w)
	var h: Dictionary = w.s.heroes.p1
	return {"level": level, "seed": seed_, "how": w.over.get("how", "given up" if w.count.back >= BACKS else "out of time"), "minutes": snappedf(w.time / 60.0, 0.1), "down": w.count.down.p1, "back": w.count.back,
		"grabs": one.log.grabs, "shots": w.count.shots, "killed": w.count.killed, "armed": one.log.armed, "out": one.log.out, "wears": one.log.wears, "in_pack": one.log.in_pack, "from_pack": one.log.from_pack, "at": h.at.round(), "goals": w.view("p1").goals.filter(func(g): return not g.done).map(func(g): return g.id), "where": down, "no": one.log.no}
