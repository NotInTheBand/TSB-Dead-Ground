extends SceneTree
## A test player at Echo's safehouse who knows only what the screen shows: goes to the yellow signs, presses the first button
## beside them, answers questions, and buys the first man they can pay for. Tells how long that takes and what was refused.
##   godot --headless --path . --script dev/tests/curious.gd [-- seeds=3 tell all]      all: does every job and hires nobody

const MINUTES := 9.0
var all := false


func _init() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	var args := {"seeds": "2"}
	all = "all" in OS.get_cmdline_user_args()
	var tell := "tell" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.contains("="):
			args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	for k in int(args.seeds):
		var got := _play(kit, k + 1, tell)
		print("seed %d: %s" % [k + 1, got])
		if all:
			kit.ok("no job leads nowhere", got.stuck == [] and got.done.size() >= 6)
		else:
			kit.ok("a man is hired by whoever only follows the signs", got.hired > 0)
	kit.done(self)


func _play(kit, seed_: int, tell: bool) -> Dictionary:
	var made: Array = kit.scene_with_all("echo_home", 1, seed_)
	var w = made[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var next := 0.0
	var no := {}
	var log := []
	var last_hand := ""
	var stuck := []
	var was := ""
	var tired_of := {}		# signs that led nowhere
	var since := 0.0
	var paid := 0
	var first := -1.0
	while w.over.is_empty() and w.time < MINUTES * 60.0:
		w.body.tick(0.05)
		w.tick(0.05)
		if w.time < next:
			continue
		next = w.time + rng.randf_range(0.6, 1.1)
		var v: Dictionary = w.view("p1")
		var me: Dictionary = v.me
		if int(me.get("money", {}).get("rub", 0)) != paid:
			paid = int(me.get("money", {}).get("rub", 0))
			first = w.time if first < 0.0 else first
			log.append("%d s: %d rubles" % [w.time, paid])
		if not me.get("men", []).is_empty():
			break
		if v.choice != null and v.choice.mine:
			w.wish("p1", {"do": "choose", "id": v.choice.id, "n": 0})
			continue
		if me.state != "up" or me.doing != null and me.doing.what != "guard":
			continue
		var counter = me.get("counter")
		if counter != null:
			if not all and paid >= 500 and not counter.men.is_empty():
				_wish(w, no, {"do": "counter", "how": "pick", "target": counter.men[0]})
				_wish(w, no, {"do": "counter", "how": "buy"})
			else:
				_wish(w, no, {"do": "counter", "how": "close"})
				tired_of["Men for hire"] = w.time + 120.0
			continue
		var at := Vector2(me.at[0], me.at[1])
		var best = null
		var least := INF
		for s in me.get("signs", []):
			var key: String = s[1]
			if all and key == "Men for hire":
				continue
			if w.time < float(tired_of.get(key, 0.0)):
				continue
			var far: float = at.distance_to(Vector2(s[0][0], s[0][1])) + (0.0 if s[2] else 500.0) - (1000.0 if key == "Men for hire" and paid >= 500 else -1000.0 if key == "Men for hire" else 0.0)
			if far < least:
				least = far
				best = s
		if best == null:
			continue
		var name := str(best[1])
		if name != was:
			was = name
			since = w.time
			log.append("%d s: to \"%s\"" % [w.time, name])
		elif w.time > since + 150.0:
			tired_of[name] = w.time + 9999.0
			stuck.append(name)
			log.append("%d s: gave up on \"%s\", hand %s" % [w.time, name, str(v.get("at_hand")).left(160)])
			was = ""
			continue
		var to := Vector2(best[0][0], best[0][1])
		var keys: Array = [] if v.get("at_hand") == null else v.at_hand.verbs.filter(func(x): return x.can and not x.get("only_click", false) and not (all and x.how == "counter"))
		if at.distance_to(to) < 3.2 and not keys.is_empty():
			_wish(w, no, {"do": "use", "target": v.at_hand.target, "how": keys[0].how})
			if keys[0].how != last_hand:
				last_hand = keys[0].how
				log.append("%d s: %s (%s)" % [w.time, keys[0].label, last_hand])
		elif at.distance_to(to) > 1.2:
			_wish(w, no, {"do": "go", "at": best[0], "run": true})
	if tell:
		for l in log:
			print("   ", l)
	var out := {"minutes": snappedf(w.time / 60.0, 0.1), "first pay": snappedf(first / 60.0, 0.1), "rubles": paid, "hired": w.view("p1").me.get("men", []).size(), "refused": no, "stuck": stuck,
		"done": w.s.crew.jobs.jobs.keys().filter(func(j): return w.s.crew.jobs.jobs[j].is == "done")}
	for k in range(made.size() - 1, 0, -1):
		if made[k] != null:
			made[k].close()
	return out


func _wish(w, no: Dictionary, what: Dictionary) -> void:
	var said = w.wish("p1", what)
	if said is String and said != "":
		no[said] = no.get(said, 0) + 1
