extends SceneTree
## Watches the infected and counts what looks stupid: who stands though it wants to go, slides, spins, walks in one line behind another,
## doesn't answer a blow, stands about in a heap after losing somebody.
##   godot --headless --path . --script dev/tests/watch_infected.gd                      small places, with limits, for dev/check.py
##   ... -- scenes [level=normal] [seeds=2] [minutes=5] [scene=cooper_street] [tell]     whole scenes with test players, without limits
##   ... -- places [level=hard] [tell] [only=gate]                                       the small places, only the numbers
##   ... [by_turns]                                                                      any of them with the ways of body_yard/hops.gd
## `on=far,turns:50` with either of them switches savings of rules/infected.gd on (its `saves`).
## The numbers are seconds, metres and shares. Same seeds, same numbers.

const SCENES := ["echo_eve", "cooper_street", "the_van", "front", "try_yard"]

var kit
var args := {"level": "", "seeds": "2", "minutes": "5", "scene": "", "only": "", "on": ""}
var tell := false


## Looks at every infected in every tick, from outside, and changes nothing.
class Watch:
	var w
	var on := {}            # id -> what was noticed about it
	var sum := {"awake": 0.0, "wants": 0.0, "stuck": 0.0, "stuck_hunting": 0.0, "hunts": 0.0, "slides": 0.0, "moves": 0.0, "spins": 0.0, "line": 0.0, "pressing": 0.0, "inside": 0.0,
		"jitter": 0, "blind": 0.0, "cannot": 0.0, "round": 0.0, "round_of": 0.0, "stands_after": 0.0, "after": 0.0, "heap": 0.0, "carried": 0.0, "beats": 0.0}
	var answers := []       # seconds from a blow until it comes or looks at whoever struck
	var starts := []        # seconds from waking until the first step
	var broke := []         # seconds until the first door broke, -1 if none did
	var lost := []          # {"stood", "went": metres while it searched, "off": how far from the place it got}
	var heroes := {}
	var worst := []         # [seconds, id, state, place, time] of those who stood longest

	func setup(world) -> void:
		w = world

	func tick() -> void:
		var up := []
		for h in w.s.heroes.values():
			var at: Vector2 = w.body.where(h.id)
			if heroes.has(h.id) and h.state == "up" and h.get("car", "") == "" and not w.body.is_going(h.id) and at.distance_to(heroes[h.id]) < 0.3:
				sum.carried += at.distance_to(heroes[h.id])
			heroes[h.id] = at
		for i in w.s.infected.values():
			if i.state in ["dead", "lying", "rising"] or w.kinds[i.kind].has("mind") or i.reel > 50.0:
				if on.has(i.id):
					_ends(on[i.id], i)
				on.erase(i.id)
				continue
			up.append(i)
		if broke.is_empty():
			broke.append(-1.0)
		if broke[0] < 0.0 and w.s.doors.values().any(func(d): return d.broken):
			broke[0] = snappedf(w.time, 1.0)
		for n in up.size():
			_one(up[n], up, n)
		if w.turn % 5 == 0:
			_around(up)

	func _one(i: Dictionary, up: Array, n: int) -> void:
		var at: Vector2 = w.body.where(i.id)
		if not on.has(i.id):
			on[i.id] = {"id": i.id, "was": [], "at": at, "facing": w.body.facing(i.id), "health": i.health, "state": i.state, "hit": -1.0, "woke": -1.0, "stood": 0.0, "stood_at": at, "stood_as": "", "way": Vector2.ZERO,
				"way_at": -9.0, "lost_at": Vector2.INF, "went": 0.0, "off": 0.0, "stands": 0.0, "since": 0.0, "blind": 0.0}
			return
		var m: Dictionary = on[i.id]
		var now: float = w.time
		var dt := 0.05
		var awake: bool = w.infected.is_awake(i)
		var step: Vector2 = at - m.at
		m.was.append(at)
		if m.was.size() > 11:
			m.was.pop_front()
		var fast: float = m.was[0].distance_to(at) / maxf(0.05, (m.was.size() - 1) * dt)       # over half a second
		var free: bool = i.reel <= 0.0 and i.wait <= 0.0
		var h = w.s.heroes.get(i.target)
		var there: Vector2 = h.at if h != null else i.last
		if awake:
			sum.awake += dt
		if i.state == "beat" and w.acting(i.id) == "hit":
			sum.beats += dt
		# in reach, or at the wire that nobody gets through
		var near: bool = i.state == "hunt" and (at.distance_to(there) < 1.5 or at.distance_to(w.body.nearest(at, there)) < 2.6 and w.body.nearest(at, there).distance_to(there) > 1.0)
		if free and i.state in ["hunt", "come"] and not near:
			sum.wants += dt
			if m.was.size() > 10 and fast < 0.1:
				sum.stuck += dt
				if i.state == "hunt":
					sum.stuck_hunting += dt
				if m.stood == 0.0:
					m.stood_at = at
					m.stood_as = i.state
				m.stood += dt
			else:
				_stood(m)
		else:
			_stood(m)
			if not free:
				m.was = [at]
		if i.state == "hunt" and free:
			sum.hunts += dt
		# feet and eyes
		if step.length() > 0.02 and free:
			sum.moves += dt
			var off := absf(angle_difference(w.body.facing(i.id), step.angle()))
			if off > 0.9:
				sum.slides += dt
			if m.way != Vector2.ZERO and now - m.way_at < 0.5 and absf(angle_difference(step.angle(), m.way.angle())) > PI / 2.0:
				sum.jitter += 1
				m.way = Vector2.ZERO
			elif m.way == Vector2.ZERO or now - m.way_at >= 0.4:
				m.way = step
				m.way_at = now
		if absf(angle_difference(m.facing, w.body.facing(i.id))) > deg_to_rad(230.0) * dt and free:
			sum.spins += dt
		# two in one
		for k in range(n + 1, up.size()):
			if at.distance_squared_to(w.body.where(up[k].id)) < 0.16:
				sum.inside += dt
		# after a blow
		if i.health < m.health - 0.5 and m.hit < 0.0:
			m.hit = now
		if m.hit >= 0.0 and i.state != "dead":
			var to: Vector2 = i.last - at        # whoever struck, a soldier too
			if i.state == "grab" or i.reel <= 0.0 and i.state == "hunt" and (absf(angle_difference(w.body.facing(i.id), to.angle())) < 0.8 or fast > 0.1 and step.dot(to) > 0.0):
				answers.append(now - m.hit)
				m.hit = -1.0
			elif now - m.hit > 10.0:
				answers.append(10.0)
				worst.append([10.0, i.id, "hit, no answer", at.round(), snappedf(now, 1.0)])
				m.hit = -1.0
		if awake and m.state == "idle":
			m.woke = now
		if m.woke >= 0.0 and (fast > 0.1 and m.was.size() > 3 or i.state in ["grab", "beat"] or now - m.woke > 10.0):
			starts.append(now - m.woke)
			m.woke = -1.0
		# lost somebody or came to where a noise was, and what then. It ends when it sees somebody, or after 40 s
		if i.state != "hunt" and m.state == "hunt" and i.state in ["come", "linger"] or i.state == "linger" and m.state == "come" and m.lost_at == Vector2.INF:
			m.lost_at = i.last if m.state == "hunt" else i.place
			m.went = 0.0
			m.off = 0.0
			m.stands = 0.0
			m.since = now
		if m.lost_at != Vector2.INF:
			if i.state in ["hunt", "grab", "beat"]:
				_ends(m, i)
			elif now - m.since < 40.0:
				m.went += step.length()
				m.off = maxf(m.off, at.distance_to(m.lost_at))
				sum.after += dt
				if fast < 0.1:
					m.stands += dt
					sum.stands_after += dt
				if up.any(func(o): return o.id != i.id and at.distance_squared_to(o.at) < 1.44):
					sum.heap += dt
			else:
				_ends(m, i)
		# somebody stands right there in the open, and it doesn't care
		var who = _nearest(at)
		if who != null and who.unseen <= 0.0 and at.distance_to(who.at) < 4.0 and i.state in ["idle", "come", "linger"] and free and w.body.sees(at, who.at) and (awake or absf(angle_difference(w.body.facing(i.id), (who.at - at).angle())) < 1.0):
			m.blind += dt
			if m.blind > 2.0:
				sum.blind += dt
		else:
			m.blind = 0.0
		m.at = at
		m.facing = w.body.facing(i.id)
		m.health = i.health
		m.state = i.state

	func _nearest(at: Vector2):
		var best = null
		for h in w.s.heroes.values():
			if h.state in ["up", "grabbed"] and (best == null or at.distance_to(h.at) < at.distance_to(best.at)):
				best = h
		return best

	func _stood(m: Dictionary) -> void:
		if m.stood > 1.5:
			worst.append([snappedf(m.stood, 0.1), m.id, m.stood_as, m.stood_at.round(), snappedf(w.time, 1.0)])
		m.stood = 0.0

	func _ends(m: Dictionary, _i) -> void:
		if m.lost_at != Vector2.INF:
			lost.append({"stood": m.stands, "went": m.went, "off": m.off})
		m.lost_at = Vector2.INF
		_stood(m)

	## Four times a second: who walks in the tracks of another, from how many sides they come, and who hunts what it can't reach.
	func _around(up: Array) -> void:
		var by := {}
		for i in up:
			if i.state == "hunt" and i.lost < 0.6 and i.reel <= 0.0:
				if not by.has(i.target):
					by[i.target] = []
				by[i.target].append(i)
			if i.state in ["hunt", "come"] and i.reel <= 0.0 and w.body.nearest(i.at, i.last if i.state == "hunt" else i.place).distance_to(i.last if i.state == "hunt" else i.place) > 1.5:
				sum.cannot += 0.25
		for id in by:
			var h = w.s.heroes.get(id)
			if h == null:
				continue
			var near: Array = by[id].filter(func(i): return i.at.distance_to(h.at) < 9.0)
			for i in near:
				var to: Vector2 = h.at - i.at
				if to.length() < 1.3 or near.size() < 2:
					continue
				sum.pressing += 0.25
				for o in near:
					var d: Vector2 = o.at - i.at
					if o.id != i.id and d.length() < 1.6 and to.length() > d.length() and absf(angle_difference(d.angle(), to.angle())) < 0.45:
						sum.line += 0.25
						break
			var close: Array = near.filter(func(i): return i.at.distance_to(h.at) < 3.5)
			if close.size() >= 3:
				var sides := {}
				for i in close:
					sides[int(floorf(fposmod((i.at - h.at).angle(), TAU) / (TAU / 6.0)))] = true
				sum["round"] += float(sides.size()) / mini(6, close.size()) * 0.25
				sum.round_of += 0.25

	func add(o) -> void:
		for k in sum:
			sum[k] += o.sum[k]
		for l in ["answers", "starts", "lost", "worst", "broke"]:
			get(l).append_array(o.get(l))

	static func mean(a: Array) -> float:
		return a.reduce(func(x, y): return x + y, 0.0) / a.size() if not a.is_empty() else 0.0

	func part(what: String, of: String) -> float:
		return 100.0 * sum[what] / maxf(0.25, sum[of])

	func says() -> String:
		answers.sort()
		starts.sort()
		return "awake %.0f s, hunting %.0f | stuck %.1f%% of the time they want to go (%.0f s, hunting %.0f) | slide %.1f%%, spin %.0f s, jitter %.1f a minute of walking | in a line %.0f%%, sides %.0f%%, one in another %.1f s | answer to a blow %.1f s (worst %.1f, %d) | first step %.1f s (worst %.1f, %d) | lost %d times: then stand %.0f%%, walk %.1f m, get %.1f m away, in a heap %.0f%% | after what can't be reached %.0f s | don't care %.0f s | the player is carried %.1f m | at doors %.0f s, first broke after %s s" % [
			sum.awake, sum.hunts, part("stuck", "wants"), sum.stuck, sum.stuck_hunting, part("slides", "moves"), sum.spins, sum.jitter / maxf(0.02, sum.moves / 60.0), part("line", "pressing"), part("round", "round_of"), sum.inside,
			mean(answers), 0.0 if answers.is_empty() else answers[-1], answers.size(), mean(starts), 0.0 if starts.is_empty() else starts[-1], starts.size(),
			lost.size(), part("stands_after", "after"), mean(lost.map(func(l): return l.went)), mean(lost.map(func(l): return l.off)), part("heap", "after"), sum.cannot, sum.blind, sum.carried, sum.beats, broke]


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var what := ""
	for a in OS.get_cmdline_user_args():
		if a == "tell":
			tell = true
		elif a == "by_turns":
			kit.by_turns = true
		elif a.contains("="):
			args[a.get_slice("=", 0)] = a.get_slice("=", 1)
		else:
			what = a
	for n in args.on.split(",", false):
		kit.lib.of("rules/infected").saves[n.get_slice(":", 0)] = float(n.get_slice(":", 1)) if ":" in n else true
	if what == "scenes":
		for id in SCENES:
			if args.scene == "" or args.scene == id:
				_scene(id)
		quit()
		return
	_places(what != "places")
	if what == "places":
		quit()
	else:
		kit.done(self)


# ---------------------------------------------------------------- whole scenes

func _scene(id: String) -> void:
	var all := Watch.new()
	var began := Time.get_ticks_msec()
	for s in int(args.seeds):
		var made: Array = kit.scene_with_all(id, 1, s + 1)
		var w = made[0]
		w.wish("p1", {"do": "level", "to": args.level if args.level != "" else "normal"})
		var one
		if id == "echo_eve":
			one = load("res://dev/tests/holder.gd").new()
			one.setup(kit.lib, "p1", "holder", s * 10 + 1, w.body.sees, "")
			one.side = "gate"
			one.given = []
		else:
			one = load("res://dev/tests/newcomer_player.gd").new()
			one.setup((s + 1) * 7)
		var eyes := Watch.new()
		eyes.setup(w)
		while w.over.is_empty() and w.time < float(args.minutes) * 60.0:
			w.body.tick(0.05)
			w.tick(0.05)
			eyes.tick()
			if w.turn % 4 == 0:
				one.think(w)
		if tell:
			eyes.worst.sort_custom(func(a, b): return a[0] > b[0])
			print("   seed %d, %.0f s, stood longest: %s" % [s + 1, w.time, eyes.worst.slice(0, 10)])
		all.add(eyes)
		for k in range(made.size() - 1, 0, -1):
			if made[k] != null and made[k].has_method("close"):
				made[k].close()
	print("%s (%.0f s): %s" % [id, (Time.get_ticks_msec() - began) / 1000.0, all.says()])


# ---------------------------------------------------------------- small places

func _dead(id: String, x: float, z: float, facing := 0.0, more := {}) -> Dictionary:
	var e := {"id": id, "kind": "stander", "at": [x, z], "facing": facing}
	e.merge(more, true)
	return e


## `each` is called in every tick with the world, for what the player does.
func _place(name: String, scene: Dictionary, seconds: float, each: Callable, seeds := 3) -> Watch:
	var all := Watch.new()
	if args.only != "" and args.only != name:
		return all
	for s in seeds:
		var w = kit.world(kit.field(scene), ["driver"], s + 1)
		w.s.level = args.level if args.level != "" else "hard"
		var eyes := Watch.new()
		eyes.setup(w)
		while w.time < seconds:
			each.call(w)
			w.body.tick(0.05)
			w.tick(0.05)
			eyes.tick()
			if tell and s == 0 and w.turn % 100 == 0:
				print("   %.0f s  " % w.time, w.s.infected.values().map(func(i): return [i.state, i.at.snappedf(0.1), i.place.snappedf(0.1) if i.state in ["come", "beat"] else ""]))
		if tell:
			print("   ", w.s.infected.values().map(func(i): return [i.id, i.state, i.at.snappedf(0.1)]))
			eyes.worst.sort_custom(func(a, b): return a[0] > b[0])
			print("   stood longest: ", eyes.worst.slice(0, 8))
		all.add(eyes)
	print("%s: %s" % [name, all.says()])
	return all


func _go(w, x: float, z: float, run := false) -> void:
	w.wish("p1", {"do": "go", "at": [x, z], "run": run})


func _strong(w) -> Dictionary:
	var h: Dictionary = w.s.heroes.p1
	h.health = 100.0
	h.breath = 1.0
	h.tired = false
	return h


func _places(limits: bool) -> void:
	# ten come through one gate at somebody who stands there
	var ten := []
	for k in 10:
		ten.append(_dead("z%d" % k, -12.0 - k % 3 * 1.2, -4.0 + k * 0.9))
	var gate := _place("gate", {"start": [[8, 0, PI]], "infected": ten, "walls": [{"from": [-4, -30], "to": [-4, -0.9], "height": 3, "hides": false}, {"from": [-4, 0.9], "to": [-4, 30], "height": 3, "hides": false}]}, 30.0,
		func(w):
			_strong(w).rest = 9.0
			if w.turn == 2:
				w.noise.make(w, "shot", Vector2(7, 0), 60.0))
	# the same in the open: do they come from more than one side
	var field := _place("field", {"start": [[8, 0, PI]], "infected": ten}, 25.0,
		func(w):
			_strong(w).rest = 9.0
			if w.turn == 2:
				w.noise.make(w, "shot", Vector2(7, 0), 60.0))
	# seen, then round a corner and quietly off
	var corner := _place("corner", {"start": [[0, 0, PI]], "infected": ten.slice(0, 5), "walls": [{"from": [4, -30], "to": [4, 6], "height": 3}, {"from": [4, 6], "to": [16, 6], "height": 3}]}, 70.0,
		func(w):
			_strong(w)
			if w.turn == 2:
				w.noise.make(w, "shot", Vector2(0, 0), 60.0)
			if w.turn == 80:
				_go(w, 7, 8.5, true)
			if w.time > 9.0:
				w.s.heroes.p1.unseen = 9.0           # gone, as if through a hedge
				_go(w, 28, 28, true))
	# in a house, the door shut
	var hut := {"buildings": [{"id": "hut", "name": "Hut", "rect": [6, -4, 10, 8], "enter": true}], "start": [[11, 0, PI]],
		"walls": [{"from": [6, -4], "to": [6, -0.6], "height": 3}, {"from": [6, 0.6], "to": [6, 4], "height": 3}, {"from": [6, -4], "to": [16, -4], "height": 3}, {"from": [6, 4], "to": [16, 4], "height": 3}, {"from": [16, -4], "to": [16, -0.6], "height": 3}, {"from": [16, 0.6], "to": [16, 4], "height": 3}],
		"doors": [{"id": "west", "from": [6, -0.6], "to": [6, 0.6], "locked": true}, {"id": "east", "from": [16, -0.6], "to": [16, 0.6], "locked": true}], "infected": ten.slice(0, 6).map(func(e): return e.merged({"at": [e.at[0] + 8.0, e.at[1]]}, true))}
	var shut := _place("shut_door", hut, 60.0,
		func(w):
			_strong(w).rest = 9.0
			if w.turn % 200 == 2:
				w.noise.make(w, "call", Vector2(11, 0), 40.0, "p1"), 8)      # turns hang on luck, so more plays
	# the same house with both doors open
	var both: Dictionary = hut.duplicate(true)
	for d in both.doors:
		d.locked = false
		d["open"] = true
	var two := _place("two_doors", both, 40.0,
		func(w):
			_strong(w).rest = 9.0
			if w.turn % 200 == 2:
				w.noise.make(w, "call", Vector2(11, 0), 40.0, "p1"))
	# round and round a car
	var car := _place("car", {"start": [[0, 2.2, 0]], "infected": [_dead("a", -7, 1), _dead("b", -7, 3), _dead("c", -8, 2)], "props": [{"id": "car", "kind": "car", "at": [0, 0], "size": [4.4, 1.9], "height": 1.0, "turn": 0.0, "blocks": "walk"}]}, 45.0,
		func(w):
			_strong(w).rest = 9.0
			if w.turn == 2:
				w.noise.make(w, "shot", Vector2(0, 2), 60.0)
			var h: Dictionary = w.s.heroes.p1
			if w.turn % 4 == 0 and w.time > 2.0:
				var a: float = h.at.angle() + 0.6
				_go(w, cos(a) * 3.6, sin(a) * 2.6, w.s.infected.values().any(func(i): return i.at.distance_to(h.at) < 2.0)))
	# behind wire that lets eyes through and has no gate
	var wire := _place("wire", {"start": [[8, 0, PI]], "infected": ten.slice(0, 5), "walls": [{"from": [4, -30], "to": [4, 30], "height": 3, "hides": false, "stops": false}]}, 40.0,
		func(w):
			_strong(w)
			if w.turn == 2:
				w.noise.make(w, "shot", Vector2(7, 0), 60.0))
	# one noise, nobody there
	var crowd := []
	for k in 8:
		crowd.append(_dead("n%d" % k, -14.0 + k % 4 * 1.5, -6.0 + k / 4 * 12.0))
	var noise := _place("noise", {"start": [[28, 28, 0]], "infected": crowd}, 60.0,
		func(w):
			if w.turn == 2:
				w.noise.make(w, "shot", Vector2(5, 0), 60.0))
	# steps along the other side of a wall
	var steps := _place("steps", {"start": [[-20, 3, 0]], "infected": [_dead("a", -14, -2), _dead("b", -8, -3), _dead("c", -4, -6)], "walls": [{"from": [-30, 0], "to": [20, 0], "height": 3}]}, 40.0,
		func(w):
			_strong(w)
			if w.turn == 2:
				_go(w, 18, 3, true))
	# a blow at each of them, in whatever they are doing
	var blow := _place("blow", {"start": [[0, 0, 0]], "infected": [_dead("a", 1.2, 0, 0), _dead("b", 0, 1.2, PI / 2), _dead("c", -1.2, 0, PI)]}, 12.0,
		func(w):
			_strong(w).rest = 9.0
			if w.turn == 2:
				w.noise.make(w, "door", Vector2(12, 12), 40.0)
			if w.turn == 12:
				for i in w.s.infected.values():
					w.infected.hurt(w, i, 20.0, w.s.heroes.p1.at, "p1", 0.3, 0.2))
	if not limits:
		return
	# far from what they do now, and further from what they did before 29 December 2026
	kit.ok("they come from most sides, in the open (%.0f%%), through a gate (%.0f%%) and into a house (%.0f%%)" % [field.part("round", "round_of"), gate.part("round", "round_of"), two.part("round", "round_of")],
		field.part("round", "round_of") > 75.0 and gate.part("round", "round_of") > 70.0 and two.part("round", "round_of") > 70.0)
	kit.ok("and don't queue in the open (%.0f%%)" % field.part("line", "pressing"), field.part("line", "pressing") < 62.0)
	kit.ok("a crowd doesn't carry a player off (%.1f m)" % (field.sum.carried + gate.sum.carried + two.sum.carried), field.sum.carried + gate.sum.carried + two.sum.carried < 3.0)
	for one in [["gate", gate], ["field", field], ["corner", corner], ["two_doors", two], ["car", car], ["noise", noise], ["steps", steps], ["shut_door", shut], ["wire", wire]]:
		kit.ok("%s: they get on (%.0f%% stuck)" % [one[0], one[1].part("stuck", "wants")], one[1].part("stuck", "wants") < 10.0)
		kit.ok("%s: they walk where they look (%.0f%% sideways)" % [one[0], one[1].part("slides", "moves")], one[1].part("slides", "moves") < 14.0)
		kit.ok("%s: nobody spins (%.0f s)" % [one[0], one[1].sum.spins], one[1].sum.spins < 3.0)
		kit.ok("%s: they know where they want to go (%.0f turns back a minute)" % [one[0], one[1].sum.jitter / maxf(0.02, one[1].sum.moves / 60.0)], one[1].sum.jitter / maxf(0.02, one[1].sum.moves / 60.0) < 22.0)
		kit.ok("%s: nobody stands in another (%.1f s)" % [one[0], one[1].sum.inside], one[1].sum.inside < 1.0)
	kit.ok("after a noise they look around apart from each other (%.0f%% beside another)" % noise.part("heap", "after"), noise.part("heap", "after") < 35.0)
	kit.ok("and after losing somebody, too (%.0f%%, %.1f m)" % [corner.part("heap", "after"), Watch.mean(corner.lost.map(func(l): return l.went))], corner.part("heap", "after") < 45.0 and Watch.mean(corner.lost.map(func(l): return l.went)) > 6.0)
	kit.ok("a shut door gives way when six want in (%s)" % [shut.broke], shut.broke.all(func(t): return t > 15.0 and t < 50.0))
	kit.ok("a blow is answered (%.1f s, at worst %.1f)" % [Watch.mean(blow.answers), blow.answers[-1]], blow.answers.size() == 9 and Watch.mean(blow.answers) < 0.75 and blow.answers[-1] < 1.0)
