extends SceneTree
## Cars: every rule by itself, a player at the wheel, then a town full of them.

var kit
var Try


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	Try = load("res://dev/tests/try_out.gd")
	_calm()
	_follow()
	_people_on_the_road()
	_crash_and_leave()
	_infected()
	_states()
	_player()
	_player_far()
	_drag()
	_jam()
	_flee()
	_other_body()
	_copy()
	_same()
	_long_drives()
	kit.done(self)


func _town(scene: Dictionary, seed_ := 1, body = null):
	var t = Try.new()
	t.setup(scene, seed_, body)
	return t


## A car on its way south, near the top of the road.
func _one(t, kind := "small_car", from := "north", goal := "south"):
	var c = t.traffic._put_on_road(false, kind, from, goal)
	while c == null:                    # the last one is still there
		t.tick()
		c = t.traffic._put_on_road(false, kind, from, goal)
	c.rash = false
	return c


func _calm() -> void:
	for sd in [1, 2]:
		var t = _town(Try.read("square_try"), sd)
		var s := {"in": 0, "off": 0, "moves": 0, "ticks": 0, "waits": 0.0, "bus": false}
		var stands := {}
		t.run(200.0, func():
			s.ticks += 1
			s.in += t.inside_each_other().size()
			for c in t.traffic.all:
				if c.mode != "drive":
					continue
				if c.park == "" and absf(c.at.x - 4.7) > 1.2 and absf(c.at.y - 14.7) > 1.2 and not (t.traffic.is_road(c.at) or t.traffic.is_road(c.at + c.nose.orthogonal() * 0.7) or t.traffic.is_road(c.at - c.nose.orthogonal() * 0.7)) and absf(c.at.x) < 68.0 and absf(c.at.y) < 68.0:
					s.off += 1
				s.moves += 1
				stands[c.id] = stands.get(c.id, 0.0) + 0.05 if c.speed < 0.1 else 0.0
				s.waits = maxf(s.waits, stands[c.id])
				if c.kind == "bus" and t.traffic.bus_at("square_stop") == c.id:
					s.bus = true)
		print("seed %d: %.1f cars on the way, %d through, longest wait %.0f s" % [sd, float(s.moves) / s.ticks, t.traffic.gone.left, s.waits])
		kit.ok("cars are on the way", float(s.moves) / s.ticks > 6.0 and t.traffic.gone.left > 10)
		kit.ok("none in another", s.in == 0)
		kit.ok("no crash, nobody hurt, nobody leaves a car", t.traffic.gone.crashes + t.traffic.gone.abandoned + t.traffic.gone.struck == 0)
		kit.ok("all stay on the road (%d)" % s.off, s.off == 0)
		kit.ok("nobody waits for ever (%.0f s)" % s.waits, s.waits < 45.0)
		kit.ok("the bus stops", s.bus)
		kit.ok("some park", t.traffic._parking.values().any(func(c): return c.begins_with("car_")))


func _follow() -> void:
	var t = _town(Try.bare())
	var a = _one(t, "truck")
	t.run(2.5)
	var b = _one(t, "small_car")
	var least := [INF]
	t.run(3.0)
	t.body.pace(a.id, 0.0, 9.0)
	a.slow_until = t.time + 8.0
	a.stop_until = t.time + 8.0
	t.run(7.0, func():
		t.body.pace(a.id, 0.0, 9.0)
		least[0] = minf(least[0], a.at.distance_to(b.at) - a.half - b.half))
	kit.ok("keeps its distance (%.1f m)" % least[0], least[0] > 0.8)
	kit.ok("and stops behind", b.speed < 0.1)
	kit.ok("honks after a while", t.until(20.0, func():
		t.body.pace(a.id, 0.0, 9.0)
		return t.noises.get("horn", 0) > 0) < 20.0)
	var way: float = t.until(60.0, func():
		return t.traffic.all.is_empty())
	kit.ok("and both drive on when the first one goes", way < 60.0)


func _people_on_the_road() -> void:
	var t = _town(Try.bare({"people": [{"id": "old", "at": [-1.75, -28], "facing": 0.0, "day": []}]}))
	var c = _one(t)
	t.run(9.0)
	kit.ok("a calm driver stops for somebody on the road", t.people.by_id.old.state == "up" and c.at.y + c.half < -28.0 and c.speed < 0.2)
	kit.ok("who then makes way", t.until(40.0, func(): return t.traffic.gone.left == 1) < 40.0 and t.traffic.gone.struck == 0)


func _crash_and_leave() -> void:
	var t = _town(Try.bare())
	var a = _one(t, "small_car")
	t.run(3.5)
	var b = _one(t, "estate")
	b.mode = "left"
	t.body.halt(b.id)
	t.traffic.hit(b.id, 0.0)
	a.slow_until = 0.0
	t.traffic._crash(a, b, 9.0)
	kit.ok("a crash is loud", t.noises.get("crash", 0) > 0)
	kit.ok("and hurts both", a.health < 100.0 and b.health < 100.0)
	t = _town(Try.bare())
	a = _one(t)
	t.run(3.0)
	var who: String = a.driver
	t.traffic._get_out(a)
	kit.ok("a driver who leaves stands beside the car", t.people.by_id[who].state == "up" and t.people.by_id[who].at.distance_to(a.at) < 3.5 and not t.people.by_id[who].at.distance_to(a.at) < 1.0)
	kit.ok("the doors stay open, and players may take it", a.doors and a.players and a.mode == "left")


func _infected() -> void:
	var t = _town(Try.bare())
	var c = _one(t)
	t.run(1.5)
	t.add("x", c.at + c.nose * 9.0)
	t.infected.x.up = true
	t.people.fright(c.driver, 100.0)
	t.run(3.0)
	kit.ok("a fast car throws one of them (%d)" % t.thrown, t.thrown == 1)
	kit.ok("and is hurt a little", c.health < 100.0 and c.health > 80.0)
	t = _town(Try.bare())
	c = _one(t)
	t.run(3.0)
	t.people.fright(c.driver, 80.0)
	for i in 6:
		t.add("x%d" % i, c.at + c.nose * (c.half + 0.7) + c.nose.orthogonal() * (i - 2.5) * 0.35)
	c.speed = 0.0
	t.body.halt(c.id)
	var slow := [0.0]
	var out: float = t.until(20.0, func():
		slow[0] = maxf(slow[0], c.speed)
		return c.driver == "")
	kit.ok("a crowd holds a slow one up (%.1f m/s)" % slow[0], slow[0] < 5.0)
	kit.ok("and gets the driver out (%.0f s)" % out, out < 20.0)


func _states() -> void:
	var t = _town(Try.bare({"cars": [{"id": "a", "kind": "small_car", "at": [20, 14.7], "facing": 0, "alarm": true, "players": true}]}))
	var c = t.traffic.cars.a
	t.traffic.bump("a")
	t.run(2.0)
	kit.ok("an alarm goes off and is seen", t.noises.get("alarm", 0) >= 1 and t.traffic.seen("a").alarm)
	kit.ok("it ends", t.until(60.0, func(): return not t.traffic.seen("a").alarm) < 60.0)
	t.traffic.hit("a", 50.0)
	kit.ok("damaged", c.state == "damaged")
	kit.ok("a damaged one starts slowly", t.traffic.start_seconds("a") > 5.0)
	t.traffic.hit("a", 60.0)
	kit.ok("burnt", c.state == "burnt")
	kit.ok("nobody drives a wreck", t.traffic.board("p1", "a", "drive") != "")


func _player() -> void:
	var t = _town(Try.bare({"cars": [
		{"id": "a", "kind": "small_car", "at": [4.7, -9], "facing": -1.571, "players": true},
		{"id": "locked", "kind": "small_car", "at": [31, 14.7], "facing": 0},
		{"id": "dry", "kind": "estate", "at": [20, 14.7], "facing": 0, "players": true, "fuel": false},
		{"id": "part", "kind": "estate", "at": [42, 14.7], "facing": 0, "players": true, "needs": "belt"}]}))
	var tr = t.traffic
	var c = tr.cars.a
	kit.ok("a locked one stays locked", tr.board("p1", "locked", "drive") != "")
	tr.board("p1", "dry", "drive")
	kit.ok("no fuel, no start", tr.start("p1") != "" and tr.cars.dry.mode == "off")
	tr.change("dry", {"fuel": true})
	kit.ok("with fuel it starts", tr.start("p1") == "")
	kit.ok("out again", tr.get_out("p1") != Vector2.INF and tr.sits_in("p1") == "")
	tr.board("p1", "part", "drive")
	kit.ok("one that lacks a part says which", "belt" in tr.start("p1"))
	tr.get_out("p1")
	kit.ok("at the wheel", tr.board("p1", "a", "drive") == "" and c.driver == "p1")
	kit.ok("only one drives", tr.board("p2", "a", "drive") != "")
	kit.ok("the others get in", tr.board("p2", "a", "ride") == "" and tr.board("p3", "a", "ride") == "" and tr.board("p4", "a", "ride") == "")
	kit.ok("until it is full", tr.board("p5", "a", "ride") != "")
	kit.ok("everybody sits somewhere", tr.sits_in("p4") == "a" and tr.seen("a").sits.size() == 4)
	kit.ok("the first click turns the key", tr.drive_to("p1", Vector2(2, -30)) == "" and c.mode == "starting")
	kit.ok("which everybody hears", t.noises.get("start", 0) >= 1)
	t.run(1.0)
	kit.ok("it takes its time", not c.engine)
	t.run(2.0)
	kit.ok("then it runs", c.engine and c.mode == "ready")
	kit.ok("there", tr.drive_to("p1", Vector2(1.75, -32)) == "")
	t.run(9.0)
	kit.ok("it drives to the click (%.1f m off)" % c.at.distance_to(Vector2(1.75, -32)), c.at.distance_to(Vector2(1.75, -32)) < 3.0 and c.speed < 0.2)
	var was: float = c.facing
	tr.drive_to("p1", c.at - c.nose * 7.0)
	t.run(6.0)
	kit.ok("backwards for a short way", c.at.y > -29.0 and absf(angle_difference(was, c.facing)) < 0.6)
	tr.drive_to("p1", Vector2(1.75, -60))
	t.run(2.5)
	var v: float = c.speed
	kit.ok("nobody jumps out of a fast car (%.1f m/s)" % v, v > 3.0 and tr.get_out("p2") == Vector2.INF)
	tr.brake("p1")
	t.run(3.0)
	kit.ok("brakes", c.speed < 0.1 and c.at.y > -58.0)
	tr.honk("p1")
	kit.ok("the horn", t.noises.get("horn", 0) == 1 and tr.seen("a").horn)
	kit.ok("the engine is heard", t.noises.get("engine", 0) > 3)
	tr.turn_off("p1")
	var n: int = t.noises.engine
	t.run(4.0)
	kit.ok("until it is turned off", t.noises.engine == n and not c.engine)
	var out: Vector2 = tr.get_out("p1")
	kit.ok("out beside it", out != Vector2.INF and out.distance_to(c.at) < 3.0)


func _player_far() -> void:
	var t = _town(Try.bare({"cars": [{"id": "a", "kind": "estate", "at": [4.7, -20.5], "facing": -1.571, "players": true}]}))
	var c = t.traffic.cars.a
	t.traffic.board("p1", "a", "drive")
	t.traffic.start("p1")
	t.run(3.0)
	for to: Vector2 in [Vector2(-55, 8.2), Vector2(-1.8, 50), Vector2(50, 11.8)]:
		var said: String = t.traffic.drive_to("p1", to)
		var took: float = t.until(55.0, func(): return c.at.distance_to(to) < 5.0 and c.speed < 0.2)
		kit.ok("by road to %s (%.0f s%s)" % [to, took, " " + said if said else ""], took < 55.0)
	kit.ok("without a scratch", c.health > 99.0)


func _drag() -> void:
	var t = _town(Try.bare({"cars": [{"id": "a", "kind": "small_car", "at": [4.7, -9], "facing": -1.571, "players": true}]}))
	t.traffic.board("p1", "a", "drive")
	t.heroes = [{"id": "p1", "at": Vector2(4.7, -9), "car": "a"}]
	t.add("x", Vector2(3.0, -9))
	t.add("y", Vector2(3.0, -8))
	kit.ok("they drag a player out who doesn't move", t.until(12.0, func():
		for i in ["x", "y"]:
			t.body.go(i, Vector2(4.7, -9), 1.0)
		return not t.dragged.is_empty()) < 12.0 and t.dragged[0][0] == "p1")


## Somebody leaves a car in the middle of the road. The others find a way round or leave theirs.
func _jam() -> void:
	for sd in [1, 2, 3]:
		var s: Dictionary = Try.read("square_try")
		s.people = []
		s.town.keep = 0
		var t = _town(s, sd)
		t.run(15.0)
		var c = null
		for o in t.traffic.all:
			if o.mode == "drive" and o.speed > 3.0 and absf(o.at.y) < 45.0 and absf(o.at.x) < 45.0:
				c = o
				break
		t.traffic._get_out(c)
		var through: int = t.traffic.gone.left
		var hurt := [0]
		t.run(100.0, func(): hurt[0] += t.inside_each_other(0.2).size())
		kit.ok("a car stands in the way: traffic finds its way round (%d through)" % (t.traffic.gone.left - through), t.traffic.gone.left - through >= 5)
		kit.ok("without driving through it", hurt[0] == 0)


func _flee() -> void:
	var fled := 0
	for sd in [1, 2, 3]:
		var t = _town(Try.read("square_try"), sd)
		t.run(15.0)
		t.people._it_is_real = true
		t.people.fright("all", 80.0, Vector2(0, -60))
		var most := [0]
		t.run(20.0)
		kit.ok("everybody leaves", t.traffic.broken)
		var to := 0
		for c in t.traffic.all:
			if c.mode == "drive" and c.goal == "south":
				to += 1
		var on: int = t.traffic.moving()
		kit.ok("by the same road (%d of %d)" % [to, on], to >= on * 0.8)
		t.run(150.0, func():
			for o in t.inside_each_other(0.35):
				most[0] += 1)
		var left: int = t.traffic.moving()
		print("seed %d: %d fled, %d crashes, %d left standing, %d struck, %d still on the way" % [sd, t.traffic.gone.fled, t.traffic.gone.crashes, t.traffic.gone.abandoned, t.traffic.gone.struck, left])
		kit.ok("the road empties", left <= 4)
		fled += t.traffic.gone.fled
		kit.ok("cars don't melt into each other (%d)" % most[0], most[0] == 0)
	# one crash in the wrong place shuts the road, so a single town says little
	kit.ok("some get away (%d from three towns)" % fled, fled >= 12)


func _other_body() -> void:
	var lib = load("res://dead_ground/lib.gd").new()
	var t = _town(Try.read("square_try"), 3, load("res://dev/tests/other_body.gd").new(lib))
	var deep := [0]
	t.run(120.0, func(): deep[0] += t.inside_each_other(0.4).size())
	print("another body: %d through, %d crashes, %d left standing" % [t.traffic.gone.left, t.traffic.gone.crashes, t.traffic.gone.abandoned])
	kit.ok("it works in a body that can only drive and stop", t.traffic.gone.left >= 15)
	kit.ok("cars keep apart there too (%d)" % deep[0], deep[0] == 0)


func _copy() -> void:
	var t = _town(Try.read("square_try"), 2)
	t.run(20.0)
	var p: Dictionary = t.people.save()
	var c: Dictionary = t.traffic.save()
	var at := {}
	for x in t.traffic.all:
		at[x.id] = x.at
	t.run(20.0)
	t.people.put_back(p)
	t.traffic.put_back(c)
	kit.ok("a copy brings all cars back", t.traffic.all.size() == at.size() and t.traffic.all.all(func(x): return at.has(x.id) and x.at.distance_to(at[x.id]) < 0.1))
	var had: int = t.traffic.gone.left
	t.run(60.0)
	kit.ok("and they drive on", t.traffic.gone.left > had and t.inside_each_other().is_empty())


func _same() -> void:
	var prints := []
	for sd in [7, 7, 8]:
		var t = _town(Try.read("square_try"), sd)
		t.run(40.0)
		prints.append(t.print_of())
	kit.ok("same seed, same traffic", prints[0] == prints[1] and prints[0] != prints[2])


# Over a large land cars are lines in a list, and real ones near a player. None comes or goes where somebody could see it.
func _long_drives() -> void:
	var points := {}
	var ways := []
	for k in 7:
		points["a%d" % k] = [k * 300, 0]
		if k > 0:
			ways.append({"from": "a%d" % (k - 1), "to": "a%d" % k, "speed": 13, "wide": 3.2, "main": true})
		if k in [2, 4]:
			points["b%d" % k] = [k * 300, 300]
			ways.append({"from": "a%d" % k, "to": "b%d" % k, "speed": 9, "wide": 2.8})
	points["b0"] = [0, 300]
	ways.append({"from": "a0", "to": "b0", "speed": 9, "wide": 2.8})
	ways.append({"from": "b0", "to": "b2", "speed": 9, "wide": 2.8})
	ways.append({"from": "b2", "to": "b4", "speed": 9, "wide": 2.8})
	var trips := {"count": 6, "every": [5, 10], "ways": [["a0", "a6"], ["a6", "a0"], ["a0", "a3"], ["b4", "a0"]], "lost": [[1300, -50, 1800, 50, 6.0]]}
	var scene: Dictionary = Try.bare({"size": [-50, -100, 1900, 400], "roads": {"points": points, "ways": ways, "trips": trips}, "buildings": [], "props": [], "walls": [], "doors": []})
	var t = _town(scene, 3)
	kit.ok("some are on their way from the beginning (%d)" % t.traffic.trips.size(), t.traffic.trips.size() >= 4)
	t.heroes = [{"id": "p1", "at": Vector2(30, 12), "car": ""}]
	var s := {"near": INF, "real": 0, "most": 0, "stranded": 0, "slow": 0, "last": {}}
	t.run(500.0, func():
		var now := {}
		for c in t.traffic.all:
			now[c.id] = c.at.distance_to(t.heroes[0].at)
			if not s.last.has(c.id):
				s.real += 1
				s.near = minf(s.near, now[c.id])
			if c.mode == "drive" and c.speed < 0.2 and now[c.id] < 140.0:
				s.slow += 1
		for id in s.last:
			if not now.has(id):
				s.near = minf(s.near, s.last[id])
		s.last = now
		s.most = maxi(s.most, now.size())
		s.stranded = maxi(s.stranded, t.traffic.stranded.size()))
	kit.ok("cars come by (%d)" % s.real, s.real >= 5)
	kit.ok("none turns up or vanishes near the player (%.0f m)" % s.near, s.near > 95.0)
	kit.ok("and they don't stand about (%d ticks)" % s.slow, s.slow < 200)
	kit.ok("in lost land some never arrive (%d), and not without end (%d cars)" % [s.stranded, s.most], s.stranded > 0 and s.stranded <= 8 and s.most <= 16)
	var kept: Dictionary = t.traffic.save(true)
	kit.ok("a save fits", t.traffic.unfit(kept, true) == "")
	for bad in [["lanes", [99999]], ["at", -1], ["kind", "tank"], ["goal", "moon"], ["s", INF]]:
		var broken := kept.duplicate(true)
		broken.trips[0][bad[0]] = bad[1]
		kit.ok("a wrong %s doesn't" % bad[0], t.traffic.unfit(broken, true) != "")
