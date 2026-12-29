extends SceneTree
## Townspeople: every rule by itself, then a whole town that breaks.

var kit
var Try


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	Try = load("res://dev/tests/try_out.gd")
	_words()
	_calm()
	_sight()
	_noise()
	_mood()
	_family()
	_doors()
	_bitten()
	_named()
	_choose()
	_ends()
	_same()
	_cost()
	kit.done(self)


func _town(scene: Dictionary, seed_ := 1, kept := {}):
	var t = Try.new()
	t.setup(scene, seed_, null, kept)
	return t


func _one(id: String, at: Vector2, more := {}) -> Dictionary:
	var e := {"id": id, "at": [at.x, at.y], "facing": 0.0, "nerve": 1.0, "day": []}
	e.merge(more, true)
	return e


func _words() -> void:
	var words: Dictionary = kit.lib.json("data/people_words")
	var lines := []
	for k in words:
		if words[k] is Dictionary:
			for p in words[k]:
				lines.append_array(words[k][p])
		elif words[k] is Array:
			lines.append_array(words[k])
	kit.ok("there are lines enough (%d)" % lines.size(), lines.size() > 60)
	kit.ok("every line is said in Russian and in English", lines.all(func(l): return l.size() == 2 and l[0] != "" and l[1] != ""))
	kit.ok("nobody knows the word", lines.all(func(l): return not "zombie" in l[1].to_lower() and not "зомби" in l[0].to_lower()))
	kit.ok("short", lines.all(func(l): return l[0].length() <= 46 and l[1].length() <= 52))


func _calm() -> void:
	var t = _town(Try.read("square_try"), 5)
	t.heroes = [{"id": "p1", "at": Vector2(14, -20)}]
	var worst := {"stuck": 0.0, "few": 99, "many": 0, "queue": 0, "lines": 0}
	var stands := {}
	var served := {}
	var bus := [0]
	t.run(170.0, func():
		var out := 0
		for p in t.people.all:
			if p.state in ["up", "inside"]:
				out += 1
			if p.state == "up" and p.goes and p.pause == 0.0 and p.speed < 0.1:
				stands[p.id] = stands.get(p.id, 0.0) + 0.05
				worst.stuck = maxf(worst.stuck, stands[p.id])
			else:
				stands[p.id] = 0.0
			if p.look.get("carries", false):
				served[p.id] = true
			if p.state == "car" and t.traffic.cars.has(p.target) and t.traffic.cars[p.target].kind == "bus":
				bus[0] = maxi(bus[0], t.traffic.cars[p.target].riders.size())
		worst.few = mini(worst.few, out)
		worst.many = maxi(worst.many, out)
		worst.queue = maxi(worst.queue, t.people._queues.bread.who.size())
		worst.lines = maxi(worst.lines, t.people._shown.size()))
	kit.ok("nobody is afraid on an ordinary day", t.people._mood_n[2] + t.people._mood_n[3] == 0 and t.people.count.screams == 0)
	kit.ok("nobody is run over", t.traffic.gone.struck == 0)
	kit.ok("the town stays full (%d to %d)" % [worst.few, worst.many], worst.few >= 25 and worst.many <= 45)
	kit.ok("nobody gets stuck (%.1f s)" % worst.stuck, worst.stuck < 5.0)
	kit.ok("people queue (%d) and get served (%d)" % [worst.queue, served.size()], worst.queue >= 3 and served.size() >= 4)
	kit.ok("some ride the bus (%d)" % bus[0], bus[0] > 0)
	kit.ok("they talk (%d), but never all at once (%d)" % [t.said.size(), worst.lines], t.said.size() > 15 and worst.lines <= 5)
	var last := {}
	var again := false
	for l in t.said:
		again = again or last.has(l.text) and l.name == ""
		last[l.text] = true
	kit.ok("both languages come along", t.said.all(func(l): return l.under != ""))
	var u = _town(Try.read("square_try"), 5)
	u.run(30.0)
	kit.ok("nobody speaks where no player is", u.said.is_empty())


func _sight() -> void:
	# b stands behind house no_3, seen from a
	var t = _town(Try.bare({"people": [_one("a", Vector2(20, -24)), _one("far", Vector2(-20, 4)), _one("near", Vector2(24, -24))]}))
	t.people.by_id.a.knows = true
	t.people.fright("a", 100.0, Vector2(18, -28))
	t.run(2.0)
	kit.ok("fear is seen in a face (%.0f)" % t.people.by_id.near.fear, t.people.by_id.near.mood >= 2)
	kit.ok("but not through houses", t.people.by_id.far.fear < 5.0)
	t = _town(Try.bare({"people": [_one("a", Vector2(20, -24))]}))
	t.infected["x"] = {"at": Vector2(30, -24), "up": true, "wild": false, "prey": "", "until": 1e9, "looks": 0.0, "to": Vector2.INF, "limps": false}
	t.body.put("x", "infected", Vector2(30, -24), 0.0, {})
	t.run(2.0)
	kit.ok("somebody strange only makes uneasy", t.people.by_id.a.mood == 1)
	t.infected.x.wild = true
	t.run(1.0)
	kit.ok("what he does to others makes them run", t.people.by_id.a.mood == 3)
	var from: float = t.people.by_id.a.at.distance_to(Vector2(30, -24))
	t.run(4.0)
	kit.ok("away from him", not t.people.by_id.has("a") or t.people.by_id.a.state == "inside" or t.people.by_id.a.at.distance_to(Vector2(30, -24)) > from + 4.0)


func _noise() -> void:
	var t = _town(Try.bare({"people": [_one("near", Vector2(20, -24)), _one("far", Vector2(-20, 64))]}))
	t.people.heard("shot", Vector2(24, -24), 60.0)
	t.run(1.0)
	kit.ok("a shot nearby: panic", t.people.by_id.near.mood == 3)
	kit.ok("out of earshot: nothing", t.people.by_id.far.fear == 0.0)
	t.run(4.0)
	kit.ok("panic is loud", t.noises.get("scream", 0) > 0)
	t = _town(Try.bare({"people": [_one("near", Vector2(20, -24))]}))
	t.people.heard("horn", Vector2(24, -24), 55.0)
	t.run(1.0)
	kit.ok("a horn: nothing much", t.people.by_id.near.mood == 0)


func _mood() -> void:
	var t = _town(Try.bare({"people": [_one("a", Vector2(20, -24)), _one("b", Vector2(-20, 64))]}))
	t.people.fright("b", 50.0, Vector2(-20, 60))
	t.run(0.5)
	kit.ok("50 is afraid", t.people.by_id.b.mood == 2)
	var calm: float = t.until(60.0, func(): return not t.people.by_id.has("b") or t.people.by_id.b.mood == 0)
	kit.ok("it wears off slowly (%.0f s)" % calm, calm > 10.0 and calm < 60.0)
	t.people.tell("a", {"floor": 30})
	t.run(30.0)
	kit.ok("a scene can keep them uneasy", t.people.by_id.a.mood == 1)
	t.people.tell("a", {"walk": [30, -30]})
	t.run(12.0)
	kit.ok("and send them somewhere", t.people.by_id.a.at.distance_to(Vector2(30, -30)) < 1.5)
	t.people.bring(6, Vector2(5, 60), "leave", 50.0)
	kit.ok("and bring more", t.people.all.size() == 7 or t.people.all.size() == 8)
	kit.ok("who are afraid already", t.people.all[-1].mood == 2)


func _family() -> void:
	var t = _town(Try.bare({"people": [_one("a", Vector2(12, -30), {"family": "b", "home": "no_1a"}), _one("b", Vector2(36, -4), {"family": "a", "home": "no_1a"})]}))
	t.people.fright("all", 50.0)
	var met: float = t.until(20.0, func(): return t.people.by_id.a.at.distance_to(t.people.by_id.b.at) < 2.6)
	kit.ok("they look for each other first (%.1f s)" % met, met < 20.0)
	var home: float = t.until(40.0, func(): return t.people._homes.no_1a.in.size() == 2)
	kit.ok("then they go home (%.1f s)" % home, home < 40.0)


func _doors() -> void:
	var scene := Try.bare({"people": [_one("a", Vector2(44, -26), {"home": "no_1a"}), _one("b", Vector2(30, -26), {"home": "no_1a"})]}) as Dictionary
	scene.town.away = []
	scene.town.homes = scene.town.homes.filter(func(h): return h.id == "no_1a")
	var t = _town(scene)
	t.people.fates = {}
	t.people._it_is_real = true
	t.people.fright("all", 100.0, Vector2(10, -26))
	t.run(4.0)
	var h: Dictionary = t.people._homes.no_1a
	kit.ok("the first one is inside and has barred the door", h.in == ["a"] and h.barred)
	var knocked: float = t.until(12.0, func(): return t.noises.get("knock", 0) > 0)
	kit.ok("the second one knocks", knocked < 12.0)
	kit.ok("inside nobody is seen", t.people.seen("a").is_empty())
	var out: float = t.until(600.0, func(): return t.people.by_id.a.state == "up" and t.people.by_id.a.mood == 0)
	kit.ok("they come out when it is quiet (%.0f s)" % out, out < 600.0)
	kit.ok("the door isn't barred any more", not h.barred)


func _bitten() -> void:
	var fell := 0
	var tore := 0
	for sd in 12:
		var t = _town(Try.bare({"people": [_one("a", Vector2(20, -24), {"look": {"coat": "#123456"}}), _one("b", Vector2(26, -24))]}), sd)
		t.infected["x"] = {"at": Vector2(21, -24), "up": true, "wild": true, "prey": "a", "until": 1e9, "looks": 0.0, "to": Vector2.INF, "limps": false}
		t.body.put("x", "infected", Vector2(21, -24), 0.0, {})
		if sd == 0:
			kit.ok("held", t.people.grab("a", "x") and t.people.by_id.a.state == "held")
			t.run(0.5)
			kit.ok("nobody else can be held twice", t.people.prey().has("b") and not t.people.prey().has("a"))
		else:
			t.people.grab("a", "x")
		t.run(4.0)
		if not t.people.by_id.has("a"):
			continue
		if t.people.by_id.a.state == "down":
			fell += 1
			var rose: float = t.until(30.0, func(): return t.risen.has("a"))
			if sd < 3:
				kit.ok("gets up again (%.0f s)" % rose, rose < 30.0 and not t.people.by_id.has("a"))
		else:
			tore += 1
			var later: float = t.until(120.0, func(): return t.risen.has("a") or not t.people.by_id.has("a"))
			kit.ok("who tore free falls later or gets away (%.0f s)" % later, later < 120.0)
	kit.ok("most fall (%d), some tear free (%d)" % [fell, tore], fell > tore and tore > 0)
	var u = _town(Try.bare({"people": [_one("a", Vector2(20, -24))]}))
	var got := []
	u.people._parts.rise = func(e): got.append(e)
	u.people.by_id.a.look.coat = "#123456"
	u.people.hurt("a", 200.0, true)
	u.run(40.0)
	kit.ok("in the same clothes, where they fell", got.size() == 1 and got[0].look.coat == "#123456" and got[0].at.distance_to(Vector2(20, -24)) < 1.0)
	u = _town(Try.bare({"people": [_one("a", Vector2(20, -24))]}))
	u.people._parts.rise = func(e): got.append(e)
	u.people.hurt("a", 200.0)
	u.run(40.0)
	kit.ok("who wasn't bitten stays down", got.size() == 1 and u.people.by_id.a.state == "down")


func _named() -> void:
	var scene: Dictionary = Try.read("square_try")
	var t = _town(scene, 2)
	t.people.hurt("semyon", 200.0, true)
	t.run(45.0)
	var kept: Dictionary = t.people.keep()
	kit.ok("the next scene knows what became of them", kept.semyon == "infected" and kept.has("ivan") and kept.size() >= 3)
	var u = _town(scene, 2, kept)
	kit.ok("and doesn't have them alive", not u.people.by_id.has("semyon") and u.people.by_id.has("ivan"))


func _choose() -> void:
	var t = _town(Try.bare())
	var near := {"a": {"at": Vector2(20, -20), "loud": 2.0}, "b": {"at": Vector2(27, -20), "loud": 2.0}}
	kit.ok("the nearest", t.people.choose(Vector2(16, -20), near) == "a")
	near.b.loud = 42.0
	kit.ok("unless somebody further off screams", t.people.choose(Vector2(16, -20), near) == "b")
	kit.ok("nobody behind a wall who is quiet", t.people.choose(Vector2(-20, 4), {"a": {"at": Vector2(-20, -14), "loud": 2.0}}) == "")
	kit.ok("but somebody who screams there", t.people.choose(Vector2(-20, 4), {"a": {"at": Vector2(-20, -14), "loud": 42.0}}) == "a")


func _ends() -> void:
	var bitten := 0
	var risen := 0
	var good := {"slow": 0, "breaks": 0}  # each run goes its own way, so these only have to be true for most
	for sd in [1, 2, 3, 4, 5]:
		var t = _town(Try.read("square_try"), sd)
		t.heroes = [{"id": "p1", "at": Vector2(14, -20)}]
		t.run(20.0)
		t.add("first", Vector2(6, -66), Vector2(20, -22))
		var stands := {}
		var s := {"stuck": 0.0, "uneasy": 0.0, "afraid": 0.0, "most": 0, "lost": 0}
		t.run(220.0, func():
			var n: Array = t.people._mood_n
			if s.uneasy == 0.0 and n[1] + n[2] + n[3] >= 8:
				s.uneasy = t.time - 20.0
			if s.afraid == 0.0 and n[2] + n[3] >= 20:
				s.afraid = t.time - 20.0
			s.most = maxi(s.most, n[2] + n[3])
			for p in t.people.all:
				if is_nan(p.at.x) or absf(p.at.x) > 90.0 or absf(p.at.y) > 90.0:
					s.lost += 1
				if p.state == "up" and p.goes and p.pause == 0.0 and p.fallen == 0.0 and p.speed < 0.1:
					stands[p.id] = stands.get(p.id, 0.0) + 0.05
					s.stuck = maxf(s.stuck, stands[p.id])
				else:
					stands[p.id] = 0.0)
		var up := 0
		for p in t.people.all:
			if p.state == "up" and p.mood >= 2:
				up += 1
		bitten += t.people.count.bitten
		risen += t.people.count.risen
		print("seed %d: uneasy after %.0f s, afraid after %.0f s, %d afraid at most, %d bitten, %d up again, %d still run about at the end" % [sd, s.uneasy, s.afraid, s.most, t.people.count.bitten, t.people.count.risen, up])
		kit.ok("uneasy, not at once", s.uneasy > 5.0)
		if s.afraid == 0.0 or s.afraid > s.uneasy + 5.0:
			good.slow += 1
		if t.traffic.broken and s.most >= 18:
			good.breaks += 1
			kit.ok("and empties", up < 12 and t.traffic.moving() < 5)
		# somebody whose way is shut tries it four times, 2.5 s each
		kit.ok("nobody runs on the spot (%.1f s)" % s.stuck, s.stuck < 12.0)
		kit.ok("nobody is lost outside the map", s.lost == 0)
	# 16 of 24 other runs do (29 December 2026), so three of these five would fail one time in five
	kit.ok("fear often comes a good while after unease (%d of 5)" % good.slow, good.slow >= 2)
	kit.ok("mostly the town breaks (%d of 5)" % good.breaks, good.breaks >= 3)
	kit.ok("some are bitten (%d) and get up (%d)" % [bitten, risen], bitten > 1 and risen > 0)


func _same() -> void:
	var prints := []
	for sd in [7, 7, 8]:
		var t = _town(Try.read("square_try"), sd)
		t.add("first", Vector2(6, -66), Vector2(20, -22))
		t.run(60.0)
		prints.append(t.print_of())
	kit.ok("same seed, same town", prints[0] == prints[1])
	kit.ok("another seed, another one", prints[0] != prints[2])


func _cost() -> void:
	var t = _town(Try.read("square_try"), 4)
	t.heroes = [{"id": "p1", "at": Vector2(14, -20)}]
	t.run(5.0)
	for i in 25:
		t.add("i%d" % i, Vector2(8 + (i % 5) * 0.8, -66 + i / 5))
	t.spent = 0.0
	t.run(20.0)
	var each: float = t.spent / 400.0 * 1000.0
	print("%d people, %d cars on the way, 25 infected: %.2f ms a tick" % [t.people.all.size(), t.traffic.moving(), each])
	kit.ok("quick enough (%.2f ms)" % each, each < 1.5)
