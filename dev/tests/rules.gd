extends SceneTree
## One try for each rule, mostly on an empty field. Numbers come from the data, so tuning doesn't break them.

var kit
var P := Vector2.ZERO


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	for t in [_walking, _breath, _sight, _night, _hearing, _many_ears, _seen_by_them, _grab, _friend_frees, _helmet, _chase, _quiet_end, _pistol, _down, _back_at_stove, _everybody_down,
			_stim, _search, _table, _doors, _bar_and_beating, _bench, _roles, _throw, _talks, _handset, _tide, _memory, _eyes, _snow, _tracks, _limping, _levels, _same_again]:
		t.call()
	kit.done(self)


func _dead(id: String, x: float, z: float, facing := 0.0, more := {}) -> Dictionary:
	var d := {"id": id, "kind": "stander", "at": [x, z], "facing": facing, "players": 1}
	d.merge(more, true)
	return d


func _state(w, id: String) -> String:
	return w.s.infected[id].state


func _walking() -> void:
	var n: Dictionary = kit.lib.json("data/numbers").walk
	for how in ["walk", "creep", "run"]:
		var w = kit.world(kit.field())
		w.wish("p1", {"do": "stance", "to": "creep" if how == "creep" else "walk"})
		w.wish("p1", {"do": "go", "at": [20, 0], "run": how == "run"})
		kit.run(w, 3.0)
		kit.ok("%s is as fast as it says" % how, absf(w.s.heroes.p1.at.x - n[how] * 3.0) < n[how] * 0.25)
	var w = kit.world(kit.field())
	w.wish("p1", {"do": "look", "at": [-20, 0]})
	w.wish("p1", {"do": "go", "at": [20, 0]})
	kit.run(w, 4.0)
	kit.ok("backwards is slower", w.s.heroes.p1.at.x < n.walk * 4.0 * 0.8)
	kit.ok("and still looks there", absf(angle_difference(w.s.heroes.p1.facing, PI)) < 0.1)


func _breath() -> void:
	var w = kit.world(kit.field({"size": [-60, -30, 60, 30]}))
	w.wish("p1", {"do": "go", "at": [55, 0], "run": true})
	var t: float = kit.until(w, 14.0, func(): return w.s.heroes.p1.tired)
	kit.ok("breath runs out (%.1f s)" % t, t > 6.0 and t < 10.0)
	kit.run(w, 0.5)
	kit.ok("then they walk", w.s.heroes.p1.moved < 2.0)


## At night: how far one sees without light, with a torch, and into the light of a lamp that hangs on something.
func _night() -> void:
	var f: Dictionary = kit.field({"size": [-60, -30, 60, 30], "light": {"night": true}, "lights": [{"id": "lamp", "kind": "lamp", "at": [33, 0], "reach": 5, "from": "engine"}]})
	f.infected = [_dead("near", 18, 0, 0), _dead("off", 27, 0, 0), _dead("under_it", 33, 0, 0)]
	var w = kit.world(f)
	w.s.heroes.p1.at = Vector2.ZERO
	var sees := func() -> Array:
		w.wish("p1", {"do": "look", "at": [50, 0]})
		kit.run(w, 0.6)
		var ids: Array = w.view("p1").seen.keys()
		ids.sort()
		return ids
	var got: Array = sees.call()
	kit.ok("near ones, and whoever stands under the lamp %s" % [got], got == ["near", "under_it"])
	w.s.heroes.p1.torch = true
	got = sees.call()
	kit.ok("with the torch all of them %s" % [got], got == ["near", "off", "under_it"])
	w.s.heroes.p1.torch = false
	w.course.do(w, [{"lights_out": "engine"}], "")
	got = sees.call()
	kit.ok("the lamp is out %s" % [got], got == ["near"] and w.view("p1").dark == ["engine"] and w.course._all(w, {"dark": "engine"}, {}))
	var keeping = kit.lib.of("rules/keeping")
	var other = kit.world(f)
	kit.ok("that is kept", keeping.load_state(other, keeping.from_text(keeping.to_text(keeping.save(w)))) == "" and other.s.dark == {"engine": true})
	var light = w.light
	var h: Dictionary = w.s.heroes.p1
	var dark: float = light.shows(w, h, Vector2(10, 0))
	h.torch = true
	h.facing = 0.0
	kit.ok("a torch in the face shows twice as far", light.shows(w, h, Vector2(10, 0)) == 2.0 and light.shows(w, h, Vector2(-10, 0)) < 2.0 and dark < 1.0)


func _sight() -> void:
	var house := {"walls": [{"from": [-20, 10], "to": [-10, 10], "height": 3}, {"from": [-10, 10], "to": [-10, 20], "height": 3}, {"from": [-20, 20], "to": [-10, 20], "height": 3}, {"from": [-20, 10], "to": [-20, 14], "height": 3}, {"from": [-20, 16], "to": [-20, 20], "height": 3}],
		"buildings": [{"id": "hut", "name": "Hut", "rect": [-20, 10, 10, 10], "enter": true}]}
	var f: Dictionary = kit.field(house)
	f.infected = [_dead("ahead", 15, 0, 0), _dead("behind", -8, 0, PI), _dead("near_behind", -2.4, 0, PI), _dead("far", 0, 0), _dead("in_hut", -12, 15), ]
	f.infected[3].at = [29, -13.5]
	var w = kit.world(f)
	kit.run(w, 0.3)
	var seen: Dictionary = w.view("p1").seen
	kit.ok("sees ahead", seen.has("ahead"))
	kit.ok("not behind", not seen.has("behind"))
	kit.ok("but what is close behind", seen.has("near_behind"))
	kit.ok("sees 32 m far", seen.has("far") == (Vector2(29, 13.5).length() < 32.0))
	w.wish("p1", {"do": "look", "at": [-20, 0]})
	kit.run(w, 1.5)
	seen = w.view("p1").seen
	kit.ok("turns round", seen.has("behind") and not seen.has("ahead"))
	kit.ok("not through walls", not seen.has("in_hut"))
	w.body.shove("p1", Vector2(-22, 0))
	w.body.bodies.p1.at = Vector2(-24, 15)
	w.wish("p1", {"do": "look", "at": [-12, 15]})
	kit.run(w, 1.5)
	kit.ok("dark houses hide what is far inside", not w.view("p1").seen.has("in_hut"))
	w.body.bodies.p1.at = Vector2(-19, 15)
	kit.run(w, 0.3)
	kit.ok("until one is near", w.view("p1").seen.has("in_hut"))


## With `saves.ears` a shot reaches a crowd bit by bit: the nearest first, in the end everybody, and a save in between knows who still waits.
func _many_ears() -> void:
	var f: Dictionary = kit.field({"size": [-60, -60, 60, 60]})
	f.infected = []
	for k in 200:
		var at := Vector2.from_angle(k * 2.4) * (15.0 + k * 0.2)
		f.infected.append(_dead("z%d" % k, at.x, at.y, at.angle()))
	var awake := func(w) -> Array: return w.s.infected.values().filter(func(i): return i.state != "idle").map(func(i): return i.id)
	var w = kit.world(f)
	var saves: Dictionary = w.infected.saves
	var was: Dictionary = saves.duplicate()
	saves.ears = true
	w.noise.make(w, "shot", Vector2.ZERO, 90.0)
	kit.run(w, 0.05)
	var first: Array = awake.call(w)
	kit.ok("the nearest hear a shot first (%d)" % first.size(), first.size() == 60 and first.all(func(id): return int(id.substr(1)) < 70))
	w.noise.make(w, "shot", Vector2(1, 0), 90.0)
	kit.run(w, 0.05)
	kit.ok("steady fire reaches those behind them", awake.call(w).size() == 120)
	var keeping = kit.lib.of("rules/keeping")
	var other = kit.world(f)
	var why: String = keeping.load_state(other, keeping.from_text(keeping.to_text(keeping.save(w))))
	kit.ok("kept in the middle of it (%s)" % why, why == "" and var_to_str(other.s.sounding) == var_to_str(w.s.sounding))
	kit.run(w, 0.5)
	kit.run(other, 0.5)
	kit.ok("in the end all have heard it, and nobody waits any more", awake.call(w).size() == 200 and not w.s.has("sounding"))
	kit.ok("after loading it goes the same way", var_to_str(other.s.infected) == var_to_str(w.s.infected))
	var d: Dictionary = keeping.save(w)
	d.now.sounding = [{"at": Vector2.ZERO, "loud": "very"}, 5]
	kit.ok("what can't be is left out", keeping.load_state(kit.world(f), d) == "")
	saves.clear()
	saves.merge(was)


func _hearing() -> void:
	var n: Dictionary = kit.lib.json("data/numbers").loud
	# they look away, so that only ears count
	for case in [["walk", n.walk - 1.0, true], ["walk", n.walk + 1.5, false], ["creep", 2.0, false], ["run", n.run - 2.0, true], ["run", n.run + 2.0, false]]:
		var w = kit.world(kit.field({"infected": [_dead("a", 5, case[1], PI / 2)], "start": [[2, 0, 0]]}))
		w.wish("p1", {"do": "stance", "to": "creep" if case[0] == "creep" else "walk"})
		w.wish("p1", {"do": "go", "at": [9, 0], "run": case[0] == "run"})
		kit.run(w, 5.0)
		kit.ok("%s at %.1f m: %s" % [case[0], case[1], "heard" if case[2] else "not heard"], (_state(w, "a") != "idle") == case[2])
	var f: Dictionary = kit.field({"infected": [_dead("a", 0, -20, -PI / 2), _dead("b", 0, 20, PI / 2)], "walls": [{"from": [-30, -10], "to": [30, -10], "height": 3}]})
	var w = kit.world(f)
	w.noise.make(w, "test", Vector2.ZERO, 25.0)
	kit.ok("a wall takes off some of it", _state(w, "a") == "idle" and _state(w, "b") != "idle")
	kit.run(w, 30.0)
	kit.ok("it goes there", w.s.infected.b.at.length() < 6.0)
	kit.run(w, 25.0)
	kit.ok("and calms down", _state(w, "b") == "idle")
	w = kit.world(kit.field(), ["driver", "driver"])
	w.wish("p2", {"do": "look", "at": [0, 30]})
	kit.run(w, 1.0)
	w.news("p2")
	w.wish("p1", {"do": "call"})
	var e: Array = w.news("p2").filter(func(x): return x.kind == "noise" and x.what == "call")
	kit.ok("others hear a call, but not where exactly", e.size() == 1 and e[0].off >= 0.0)
	w.body.bodies.p1.at = Vector2(0, -15)
	kit.run(w, 1.2)
	w.wish("p1", {"do": "call"})
	e = w.news("p2").filter(func(x): return x.kind == "noise" and x.what == "call")
	kit.ok("unseen: at least 3 m wrong", e.size() == 1 and e[0].off >= 3.0)
	kit.ok("and the friend is marked as heard", w.view("p2").friends[0].heard != null and not w.view("p2").friends[0].has("at"))

	# one falls beside another that is on its way: it goes on. One that only stands there looks what it was
	w = kit.world(kit.field({"size": [-60, -60, 60, 60], "start": [[0, 55, 0]], "infected": [_dead("a", 20, 0, PI), _dead("b", 18, 0, PI), _dead("c", 18, 2)]}), ["scout"])
	w.infected.send(w, "a", Vector2(-30, 0))
	kit.run(w, 0.1)
	w.noise.make(w, "fall", w.s.infected.b.at, w.numbers.loud.fall, "b")
	kit.ok("one on its way isn't held up by one that falls", w.s.infected.a.state == "come" and w.s.infected.a.place == Vector2(-30, 0))
	kit.ok("one that stands there goes to look", w.s.infected.c.state == "come")


func _seen_by_them() -> void:
	var w = kit.world(kit.field({"infected": [_dead("a", 3.2, 0, PI), _dead("b", 0, 12, -PI / 2)]}))
	kit.ok("one who stands 3 m before you gets sure of it", kit.until(w, 6.0, func(): return _state(w, "a") == "hunt") < 6.0)
	kit.ok("one 12 m away doesn't", _state(w, "b") == "idle")
	w = kit.world(kit.field({"infected": [_dead("a", 4.0, 0, 0)]}))
	kit.run(w, 10.0)
	kit.ok("one who looks away doesn't", _state(w, "a") == "idle")
	# loses track behind a wall
	w = kit.world(kit.field({"infected": [_dead("a", 12, 0, PI)], "walls": [{"from": [3, 4], "to": [3, 30], "height": 3}]}))
	w.noise.make(w, "test", Vector2(6, 0), 20.0)
	kit.run(w, 4.0)
	w.wish("p1", {"do": "go", "at": [-20, 20], "run": true})
	kit.run(w, 45.0)
	kit.ok("loses track in the end", _state(w, "a") in ["linger", "idle", "come"])


func _grab() -> void:
	var lost := []
	for pulls in [false, true]:
		var w = kit.world(kit.field({"infected": [_dead("a", 2.5, 0, PI)]}))
		w.wish("p1", {"do": "look", "at": [-9, 0]})
		var t: float = kit.until(w, 10.0, func(): return w.s.heroes.p1.state == "grabbed")
		kit.ok("somebody unarmed gets caught", t < 10.0)
		kit.ok("who is held can't walk", w.wish("p1", {"do": "go", "at": [9, 9]}) != "")
		var held: float = 0.0
		while w.s.heroes.p1.state == "grabbed" and held < 9.0:
			if pulls:
				w.wish("p1", {"do": "attack"})
			kit.run(w, 0.05)
			held += 0.05
		lost.append(100.0 - w.s.heroes.p1.health)
		kit.ok("gets free (%.1f s, %.0f lost)" % [held, lost[-1]], held < 5.0)
	kit.ok("pulling helps %s" % [lost], lost[1] < lost[0] * 0.75)


func _friend_frees() -> void:
	var w = kit.world(kit.field({"infected": [_dead("a", 1.5, 0, PI)], "start": [[0, 0, PI], [1.5, 1.6, -PI / 2]]}), ["driver", "driver"])
	w.things.give(w, w.s.heroes.p2, "spade", 1)
	kit.until(w, 10.0, func(): return w.s.heroes.p1.state == "grabbed")
	w.s.infected.a.health = 500.0
	w.wish("p2", {"do": "attack", "target": "a"})
	var t: float = kit.until(w, 9.0, func(): return w.s.heroes.p1.state == "up")
	kit.ok("a friend's blow frees at once (%.1f s)" % t, t < 2.4)


func _helmet() -> void:
	for front in [true, false]:
		var w = kit.world(kit.field({"infected": [_dead("a", 1.4, 0, PI if front else 0.0, {"kind": "stander_helmet"})]}))
		w.things.give(w, w.s.heroes.p1, "spade", 1)
		w.wish("p1", {"do": "attack", "target": "a"})
		kit.until(w, 3.0, func(): return w.s.infected.a.health < 114.9)
		var lost: float = w.kinds.stander_helmet.health - w.s.infected.a.health
		kit.ok("Helmet hit from %s: %.0f" % ["the front" if front else "behind", lost], lost < 20.0 if front else lost > 60.0)


	# awake and in front of somebody alone: a step round it, and two blows
	var w = kit.world(kit.field({"infected": [_dead("a", 1.6, 0, PI, {"kind": "stander_helmet"})]}))
	w.things.give(w, w.s.heroes.p1, "spade", 1)
	w.noise.make(w, "test", Vector2.ZERO, 9.0)
	kit.until(w, 5.0, func(): return _state(w, "a") == "hunt")
	w.body.bodies.p1.at = w.s.infected.a.at + Vector2.from_angle(w.s.infected.a.facing + PI) * 1.3
	w.wish("p1", {"do": "look", "at": w.s.infected.a.at})
	kit.run(w, 0.3)
	w.wish("p1", {"do": "attack", "target": "a"})
	kit.run(w, 0.8)
	var after: float = w.s.infected.a.health
	kit.ok("it turns slowly, so that a blow from behind lands (%.0f left)" % after, after < 75.0)
	w = kit.world(kit.field({"infected": [_dead("a", 1.4, 0, 0.0, {"kind": "stander_helmet"})]}))
	w.things.give(w, w.s.heroes.p1, "spade", 1)
	w.wish("p1", {"do": "attack", "target": "a"})
	kit.run(w, 1.2)
	kit.ok("one blow from behind ends one that knows nothing", _state(w, "a") == "dead")


func _chase() -> void:
	var n: Dictionary = kit.lib.json("data/numbers").walk
	var kind: Dictionary = kit.lib.json("data/infected").stander
	kit.ok("whoever walks on gets away in the end", kind.trudge * kind.paces[0] < n.walk and kind.trudge < n.walk and kind.hurry > n.walk)
	var w = kit.world(kit.field({"infected": [_dead("a", 1.3, 0, 0)]}))
	w.things.give(w, w.s.heroes.p1, "spade", 1)
	w.s.infected.a.state = "come"
	w.s.infected.a.place = Vector2(20, 0)
	kit.run(w, 0.3)
	w.wish("p1", {"do": "attack", "target": "a"})
	kit.run(w, 1.2)
	kit.ok("one that goes to a noise doesn't expect a blow from behind", _state(w, "a") == "dead")


func _quiet_end() -> void:
	var w = kit.world(kit.field({"infected": [_dead("a", 1.3, 0, 0, {"lying": true}), _dead("b", 1.3, 9, 0)]}))
	w.things.give(w, w.s.heroes.p1, "spade", 1)
	w.infected.rise(w, "a")
	kit.run(w, 2.0)
	w.wish("p1", {"do": "attack", "target": "a"})
	kit.run(w, 1.0)
	kit.ok("one blow ends it while it rises", _state(w, "a") == "dead")
	kit.ok("the others heard nothing", _state(w, "b") == "idle")
	w = kit.world(kit.field({"infected": [_dead("a", 5, 0, 0, {"lying": true})]}))
	w.infected.rise(w, "a")
	kit.run(w, w.kinds.stander.rise - 0.5)
	kit.ok("it needs its time to rise", _state(w, "a") == "rising")
	kit.run(w, 1.0)
	kit.ok("then it is up", w.infected.is_awake(w.s.infected.a))


func _pistol() -> void:
	var w = kit.world(kit.field({"infected": [_dead("a", 12, 0, 0), _dead("b", -25, 0, PI)]}))
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "pistol", 1)
	w.things.give(w, h, "pistol_rounds", 10)
	kit.ok("so many rounds in it", h.weapon.rounds == w.weapons.pistol.starts)
	w.wish("p1", {"do": "attack", "target": "a"})
	kit.until(w, 5.0, func(): return w.count.shots == 1)
	kit.ok("one round less", h.weapon.rounds == w.weapons.pistol.starts - 1)
	kit.ok("everybody around heard it", _state(w, "b") != "idle")
	kit.until(w, 30.0, func(): return _state(w, "a") == "dead")
	kit.ok("it falls in the end", _state(w, "a") == "dead")
	var far: Dictionary = {"at": Vector2(26, 0), "inside": "", "state": "idle", "reel": 0.0}
	var near: Dictionary = {"at": Vector2(4, 0), "inside": "", "state": "idle", "reel": 0.0}
	kit.ok("near is surer than far", w.fight.chance(w, h, near, w.weapons.pistol) > w.fight.chance(w, h, far, w.weapons.pistol) + 0.3)
	kit.ok("the long one is surer far away", w.fight.chance(w, h, far, w.weapons.pistol_long) > w.fight.chance(w, h, far, w.weapons.pistol) + 0.15)
	h.weapon.rounds = 0
	w.wish("p1", {"do": "pocket", "n": 0})
	kit.run(w, 3.0)
	kit.ok("loads from the bag", h.weapon.rounds > 0 and w.things.has(h, "pistol_rounds") < 10)


func _down() -> void:
	var w = kit.world(kit.field(), ["driver", "driver"])
	var a: Dictionary = w.s.heroes.p1
	var b: Dictionary = w.s.heroes.p2
	w.hero.hurt(w, a, 200, "")
	kit.ok("down, not dead", a.state == "down" and w.view("p1").me.state == "down")
	kit.run(w, 0.3)
	kit.ok("sees only a little", w.view("p1").me.sight.far <= 5.0)
	w.wish("p1", {"do": "go", "at": [0, -9]})
	kit.run(w, 2.0)
	kit.ok("crawls", a.at.y < -0.4 and a.at.y > -1.2)
	w.wish("p2", {"do": "help", "target": "p1"})
	kit.until(w, 9.0, func(): return not b.doing.is_empty())
	var t: float = kit.until(w, 9.0, func(): return a.state == "up")
	kit.ok("a friend needs %.1f s" % t, absf(t - w.numbers.down.help) < 0.3)
	kit.ok("one wound more, little health", a.wounds == 1 and a.health == 30.0)
	w.hero.hurt(w, a, 200, "")
	kit.ok("each wound leaves less time", a.left <= w.numbers.down.seconds - w.numbers.down.each_wound)
	w.things.give(w, b, "dressing", 1)
	w.wish("p2", {"do": "help", "target": "p1"})
	kit.until(w, 9.0, func(): return not b.doing.is_empty())
	t = kit.until(w, 9.0, func(): return a.state == "up")
	kit.ok("quicker with a dressing (%.1f s)" % t, absf(t - w.numbers.down.help_dressing) < 0.3 and w.things.has(b, "dressing") == 0)


const STOVE := {"buildings": [{"id": "hut", "name": "Hut", "rect": [10, -5, 10, 10], "enter": true}],
	"props": [{"id": "s", "kind": "stove", "at": [18, 0], "size": [1, 1], "height": 1, "blocks": "walk", "light": true}],
	"spots": [{"id": "stove", "kind": "stove", "at": [18, 0], "label": "Stove", "seconds": 5, "holds": []}]}


func _back_at_stove() -> void:
	var w = kit.world(kit.field(STOVE), ["driver", "driver"])
	var a: Dictionary = w.s.heroes.p1
	for t in ["tin", "torch", "stim", "bottle"]:
		w.things.give(w, a, t, 1)
	w.things.spend(a, "stim", 1)
	w.hero.hurt(w, a, 200, "")
	a.left = 0.2
	kit.run(w, 1.0)
	kit.ok("too late: dead", a.state == "dead" and w.wish("p1", {"do": "go", "at": [1, 1]}) != "")
	w.wish("p2", {"do": "go", "at": [15, 0]})
	kit.until(w, 20.0, func(): return a.state == "up")
	kit.ok("the others reach a stove and bring them back", a.state == "up" and a.at.distance_to(Vector2(18, 0)) < 4.0)
	kit.ok("without half of what they had", a.bag.filter(func(b): return not b.is_empty()).size() == 1)
	w.hero.hurt(w, a, 200, "")
	a.left = 0.2
	var t: float = kit.until(w, 40.0, func(): return a.state == "up")
	kit.ok("an old stove does it, too, after a while (%.0f s)" % t, t > w.numbers.down.dead_least - 1.0 and t < 30.0)


func _everybody_down() -> void:
	var f: Dictionary = kit.field(STOVE)
	f.infected = [_dead("a", -20, 0, PI), _dead("b", -20, 9, PI)]
	f.doors = [{"id": "d", "from": [-10, -1], "to": [-10, 1], "open": false}]
	var w = kit.world(f)
	var a: Dictionary = w.s.heroes.p1
	w.infected.hurt(w, w.s.infected.b, 500.0, Vector2.ZERO, "p1")
	w.wish("p1", {"do": "go", "at": [15, 0]})
	kit.run(w, 12.0)
	kit.ok("kept at the stove", w.s.stove == "stove")
	w.things.give(w, a, "tin", 1)
	w.wish("p1", {"do": "go", "at": [-10.8, 0]})
	kit.run(w, 16.0)
	w.doors.swing(w, "d", true, "p1")
	w.infected.hurt(w, w.s.infected.a, 500.0, Vector2.ZERO, "p1")
	w.hero.hurt(w, a, 200, "")
	kit.run(w, 6.0)
	a = w.s.heroes.p1
	kit.ok("back at the stove", a.state == "up" and a.at.x > 9.0 and w.body.where("p1").x > 9.0)
	kit.ok("with what was in the bag there", w.things.has(a, "tin") == 0)
	kit.ok("doors, too", not w.s.doors.d.open and not w.body.is_open("d"))
	kit.ok("who fell since stands again, who fell before doesn't", _state(w, "a") == "idle" and _state(w, "b") == "dead")
	kit.ok("the count knows", w.count.back == 1)
	kit.ok("and the player is told", w.news("p1").any(func(e): return e.kind == "back"))
	w.wish("p1", {"do": "go", "at": [5, 5]})
	kit.run(w, 9.0)
	kit.ok("it goes on from there", a.at.distance_to(Vector2(5, 5)) < 1.0)


func _stim() -> void:
	var w = kit.world(kit.field(), ["medic"])
	var a: Dictionary = w.s.heroes.p1
	kit.ok("a medic alone has a stim", w.things.has(a, "stim") == 1)
	w.hero.hurt(w, a, 200, "")
	kit.run(w, 8.0)
	kit.ok("alone with a stim it isn't over yet", a.state == "down" and w.count.back == 0)
	w.wish("p1", {"do": "pocket", "n": 0})
	kit.run(w, 2.5)
	kit.ok("up by oneself, once", a.state == "up" and w.things.has(a, "stim") == 0)


func _search() -> void:
	var f: Dictionary = kit.field({"spots": [
		{"id": "box", "kind": "search", "at": [4, 0], "label": "Box", "seconds": 3, "holds": [{"thing": "tin", "count": 1}, {"thing": "parts", "count": 1}]},
		{"id": "guns", "kind": "search", "at": [4, 6], "label": "Guns", "seconds": 1, "holds": [{"thing": "pistol", "count": 1}], "for_each_two": true}]})
	var w = kit.world(f, ["scout", "scout", "scout"])
	var a: Dictionary = w.s.heroes.p1
	for k in 5:
		w.things.give(w, a, "torch", 1)
	kit.run(w, 0.5)
	kit.ok("known once seen", w.view("p1").spots.has("box"))
	w.wish("p1", {"do": "use", "target": "box", "how": "search"})
	kit.until(w, 5.0, func(): return not a.doing.is_empty())
	kit.ok("shows what they do", w.view("p1").me.doing != null and w.view("p1").me.doing.what == "search")
	w.wish("p1", {"do": "look", "at": [-20, 0]})
	kit.run(w, 1.0)
	kit.ok("eyes on the box", absf(a.facing) < 0.3)
	var t: float = kit.until(w, 5.0, func(): return a.doing.is_empty())
	kit.ok("takes its time", absf(t + 1.0 - 3.0) < 0.3)
	kit.ok("one fits, the other lies there", w.things.has(a, "tin") == 1 and w.things.has(a, "parts") == 0 and w.s.things.size() == 1)
	kit.run(w, 0.5)
	kit.ok("and can be seen lying there", w.view("p1").things.size() == 1)
	kit.ok("empty now", w.view("p1").spots.box.searched and w.wish("p1", {"do": "use", "target": "box", "how": "search"}) != "")
	kit.ok("two pistols for three", w.s.spots.guns.portions == 2)
	w.wish("p1", {"do": "drop", "n": 0})
	kit.ok("something can be put down", a.bag[0].is_empty() and w.s.things.size() == 2)


func _table() -> void:
	var w = kit.world(kit.street())
	var h: Dictionary = w.s.heroes.p1
	w.body.bodies.p1.at = Vector2(8.5, 7.2)
	w.wish("p1", {"do": "look", "at": [9, 6]})
	kit.run(w, 1.0)
	kit.ok("the table can be used", w.wish("p1", {"do": "use", "target": "pockets", "how": "search"}) == "")
	kit.until(w, 6.0, func(): return not h.choice.is_empty())
	var c = w.view("p1").choice
	kit.ok("offers what lies there", c != null and c.mine and c.answers.size() == 5)
	w.wish("p1", {"do": "choose", "id": "pockets", "n": 1})
	w.wish("p1", {"do": "choose", "id": "pockets", "n": 1})
	kit.ok("two things, then it is over", h.choice.is_empty() and w.view("p1").me.bag.filter(func(b): return b != null).size() == 2)
	kit.ok("and not again", w.wish("p1", {"do": "use", "target": "pockets", "how": "search"}) != "")


func _door_field(d: Dictionary) -> Dictionary:
	var e := {"id": "d", "from": [5, -0.7], "to": [5, 0.7], "open": false}
	e.merge(d, true)
	return kit.field({"doors": [e], "walls": [{"from": [5, -30], "to": [5, -0.7], "height": 3}, {"from": [5, 0.7], "to": [5, 30], "height": 3}]})


func _doors() -> void:
	var w = kit.world(_door_field({}))
	kit.run(w, 0.5)
	kit.ok("a shut door is known", w.view("p1").doors.has("d"))
	w.wish("p1", {"do": "use", "target": "d", "how": "open"})
	kit.run(w, 4.0)
	kit.ok("opens", w.s.doors.d.open and w.body.sees(Vector2(4, 0), Vector2(8, 0)))
	w.wish("p1", {"do": "use", "target": "d", "how": "close"})
	kit.run(w, 1.0)
	kit.ok("shuts", not w.s.doors.d.open)
	w = kit.world(_door_field({"locked": true, "key": "chemist_key"}))
	var h: Dictionary = w.s.heroes.p1
	kit.run(w, 0.5)
	kit.ok("locked: not without a key", w.wish("p1", {"do": "use", "target": "d", "how": "key"}) != "" and w.wish("p1", {"do": "use", "target": "d", "how": "force"}) != "")
	w.things.give(w, h, "chemist_key", 1)
	w.wish("p1", {"do": "use", "target": "d", "how": "key"})
	kit.run(w, 5.0)
	kit.ok("the key fits", w.s.doors.d.open)
	for case in [["driver", "pick", false], ["scout", "force", true]]:
		var f := _door_field({"locked": true})
		f.infected = [_dead("a", 0, 16, PI / 2)]
		w = kit.world(f, [case[0]])
		w.things.give(w, w.s.heroes.p1, "crowbar", 1)
		w.wish("p1", {"do": "stance", "to": "creep"})
		kit.run(w, 0.5)
		if case[1] == "pick":
			w.wish("p1", {"do": "ability", "target": "d"})
		else:
			w.wish("p1", {"do": "use", "target": "d", "how": "force"})
		var t: float = kit.until(w, 20.0, func(): return w.s.doors.d.open)
		kit.ok("%s opens it (%.0f s), %s" % [case[0], t, "loudly" if case[2] else "quietly"], t < 20.0 and (_state(w, "a") != "idle") == case[2])
	w = kit.world(_door_field({"kind": "wedged"}))
	kit.run(w, 0.5)
	w.wish("p1", {"do": "use", "target": "d"})
	kit.run(w, 6.0)
	kit.ok("the chair can be taken away", w.s.doors.d.open)


func _bar_and_beating() -> void:
	var times := []
	for barred in [false, true]:
		var f := _door_field({"bar": true, "open": true})
		f.buildings = [{"id": "hut", "name": "Hut", "rect": [-20, -20, 25, 40], "enter": true}]
		for k in 4:
			f.infected.append(_dead("a%d" % k, 12, k * 2, 0))
		var w = kit.world(f)
		kit.run(w, 0.5)
		w.wish("p1", {"do": "use", "target": "d", "how": "bar" if barred else "close"})
		kit.run(w, 7.0)
		kit.ok("shut%s" % (" and barred" if barred else ""), not w.s.doors.d.open and w.s.doors.d.barred == barred)
		w.noise.make(w, "test", Vector2(3, 0), 60.0)
		times.append(kit.until(w, 150.0, func(): return w.s.doors.d.open))
	kit.ok("four break a door in %.0f s, a barred one in %.0f s" % times, times[0] < 30.0 and times[1] > 50.0 and times[1] < 110.0)


func _bench() -> void:
	var f: Dictionary = kit.field({"spots": [{"id": "bench", "kind": "bench", "at": [3, 0], "label": "Bench", "seconds": 6, "holds": []}]})
	var w = kit.world(f)
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "pistol", 1)
	kit.run(w, 0.5)
	kit.ok("not without parts", w.wish("p1", {"do": "use", "target": "bench", "how": "pistol_quiet"}) != "")
	w.things.give(w, h, "parts", 1)
	w.wish("p1", {"do": "use", "target": "bench", "how": "pistol_quiet"})
	kit.run(w, 10.0)
	kit.ok("for good", h.weapon.id == "pistol_quiet" and h.weapon.rounds == w.weapons.pistol.starts and w.things.has(h, "parts") == 0 and w.view("p1").me.weapon.ways.is_empty())
	kit.ok("a third as loud", w.weapons.pistol_quiet.loud <= w.weapons.pistol.loud * 0.4)


func _roles() -> void:
	var w = kit.world(kit.field({"infected": [_dead("a", 0, 20, PI / 2)]}), ["signaller"])
	w.wish("p1", {"do": "ability", "at": [1, 0]})
	kit.ok("the set lies there", w.s.things.size() == 1)
	kit.run(w, 2.0)
	kit.ok("they come to it", _state(w, "a") != "idle")
	w.wish("p1", {"do": "ability"})
	kit.ok("off from afar", not w.s.things.values()[0].on)
	w.wish("p1", {"do": "use", "target": w.s.things.keys()[0], "how": "fetch"})
	kit.run(w, 3.0)
	kit.ok("taken up again", w.s.things.is_empty() and w.view("p1").me.ability.state == "can")
	w = kit.world(kit.field({"size": [-30, -30, 80, 30], "infected": [_dead("a", 50, 0, 0)]}), ["scout"])
	kit.run(w, 0.3)
	kit.ok("too far for bare eyes", not w.view("p1").seen.has("a"))
	w.wish("p1", {"do": "ability"})
	kit.run(w, 0.3)
	var v: Dictionary = w.view("p1")
	kit.ok("not for the scope, but narrow", v.seen.has("a") and v.me.sight.wide < 0.8)
	w.wish("p1", {"do": "go", "at": [3, 0]})
	kit.run(w, 0.3)
	kit.ok("walking ends it", not w.view("p1").seen.has("a"))
	w = kit.world(kit.field(), ["medic", "scout"])
	w.hero.hurt(w, w.s.heroes.p2, 200, "")
	w.wish("p1", {"do": "ability", "target": "p2"})
	kit.run(w, 3.0)
	w.wish("p1", {"do": "go", "at": [12, 0]})
	kit.run(w, 6.0)
	kit.ok("the medic pulls a friend along", w.s.heroes.p2.at.x > 3.0)
	kit.until(w, 9.0, func(): return w.s.heroes.p2.state == "up")
	kit.ok("and works on them meanwhile", w.s.heroes.p2.state == "up")


func _throw() -> void:
	var w = kit.world(kit.field({"infected": [_dead("a", 12, 18, 0)], "walls": [{"from": [-30, -8], "to": [30, -8], "height": 3}]}))
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "bottle", 2)
	w.wish("p1", {"do": "pocket", "n": 0, "at": [12, 0]})
	kit.run(w, 2.0)
	kit.ok("they go where it breaks", _state(w, "a") == "come" and w.s.infected.a.place.distance_to(Vector2(12, 0)) < 5.0)
	w.wish("p1", {"do": "pocket", "n": 0, "at": [0, -17]})
	kit.ok("it breaks at the first wall", w.s.flying[0].at.y > -8.1)


func _talks() -> void:
	var f: Dictionary = kit.street()
	var w = kit.world(f, ["scout", "medic"])
	w.players[0].name = "{p2}"
	w.s.heroes.p1.name = "{p2}"
	kit.ok("a name that looks like ours stays as it is", w.course.fill(w, "{me} {p1} {p2} {number} {x}", w.s.heroes.p1) == "{p2} {p2} Player 2 31 {x}")
	kit.run(w, 12.0)
	var said: Array = w.news("p1").filter(func(e): return e.kind == "say")
	kit.ok("the first talk is heard", said.size() >= 2 and said[0].text.begins_with("A cart"))
	kit.run(w, 31.0)
	kit.ok("after 40 s the sheet moves", _state(w, "number_35") == "rising")


func _handset() -> void:
	var f: Dictionary = kit.street()
	f.start = [[0, 186, 1.57]]
	var w = kit.world(f)
	w.wish("p1", {"do": "go", "at": [0, 196]})
	kit.run(w, 5.0)
	kit.ok("no handset before the roll", not w.view("p1").spots.has("handset"))
	var t: float = kit.until(w, 90.0, func(): return w.s.flags.has("roll_over"))
	kit.ok("the roll is read (%.0f s)" % t, t < 60.0)
	kit.ok("the stove brought them to a safe place", w.s.stove == "stove_2")
	w.wish("p1", {"do": "look", "at": [0, 199]})
	kit.run(w, 1.0)
	w.wish("p1", {"do": "use", "target": "handset"})
	kit.until(w, 8.0, func(): return not w.s.question.is_empty())
	var c = w.view("p1").choice
	kit.ok("two answers for whoever never met Lidia", c != null and c.answers.size() == 2 and c.mine)
	w.wish("p1", {"do": "choose", "id": "question", "n": 0})
	t = kit.until(w, 60.0, func(): return not w.over.is_empty())
	kit.ok("through", w.over.get("how", "") == "through" and w.view("p1").over.count.has("minutes"))


func _tide() -> void:
	var f: Dictionary = kit.field({"tide": {"budget": 20, "awake_most": 6, "from": [[28, 28], [-28, -28], [10, 0]], "pause": [1, 2]}})
	var w = kit.world(f)
	var most := 0
	var in_sight := 0
	var known := {}
	for k in 1200:
		kit.run(w, 0.05)
		w.s.heroes.p1.health = 100.0
		var awake := 0
		for i in w.s.infected.values():
			if w.infected.is_awake(i):
				awake += 1
			if not known.has(i.id):
				known[i.id] = true
				if i.at.distance_to(w.s.heroes.p1.at) < 12.0:
					in_sight += 1
		most = maxi(most, awake)
	kit.ok("the tide comes (%d), at most 6 awake (%d)" % [known.size(), most], known.size() >= 6 and most <= 6)
	kit.ok("nobody appears beside a player", in_sight == 0)
	w = kit.world(kit.field())
	kit.run(w, 20.0)
	kit.ok("without a budget nobody comes", w.s.infected.is_empty())


func _memory() -> void:
	var w = kit.world(kit.field({"infected": [_dead("a", 10, 0, 0)]}))
	var m = kit.lib.of("rules/memory").new()
	kit.run(w, 0.3)
	m.keep(w.view("p1"), w.body.sees)
	kit.ok("in sight: nothing in shade", m.stale().is_empty())
	w.wish("p1", {"do": "look", "at": [-10, 0]})
	kit.run(w, 2.0)
	m.keep(w.view("p1"), w.body.sees)
	kit.ok("out of sight: a copy, with its age", m.stale().has("a") and m.stale().a.age > 0.5)
	w.body.bodies.a.at = Vector2(10, 25)
	kit.run(w, 0.3)
	m.keep(w.view("p1"), w.body.sees)
	kit.ok("the copy doesn't move", m.stale().a.at[1] == 0.0)
	w.wish("p1", {"do": "look", "at": [10, -3]})
	kit.run(w, 2.0)
	m.keep(w.view("p1"), w.body.sees)
	kit.ok("it goes once somebody looks", m.stale().is_empty())


## Somebody hired, as far as seeing goes: a further part that lends its eyes.
class Men:
	var men := []       # {"who", "x", "z", "look", "width", "far", "ear", "owner", "sight"}

	func eyes(player: String) -> Array:
		return men.filter(func(m): return m.owner == player or m.sight == "everyone")


func _eyes() -> void:
	var wall := {"walls": [{"from": [-30, 10], "to": [30, 10], "height": 3}], "infected": [_dead("a", 0, 20), _dead("b", 12, 0)]}
	var w = kit.world(kit.field(wall), ["driver", "medic"])
	kit.run(w, 0.3)
	kit.ok("alone: one pair of eyes, their own", w.view("p1").eyes.size() == 1 and w.view("p1").eyes[0].who == "p1" and is_equal_approx(w.view("p1").eyes[0].width, w.view("p1").me.sight.wide))
	kit.ok("players' own persons don't share", not w.view("p1").seen.has("a") and not w.view("p2").seen.has("a"))
	var g := Men.new()
	g.men = [{"who": "man", "x": 0.0, "z": 12.0, "look": PI / 2, "width": 1.5, "far": 30.0, "ear": 3.0, "owner": "p1", "sight": "owner"}]
	w.guests.append(g)
	kit.run(w, 0.4)
	var v: Dictionary = w.view("p1")
	kit.ok("his man sees over there for him", v.seen.has("a") and v.seen.a.by == "man" and v.eyes.size() == 2 and v.eyes[1].who == "man")
	kit.ok("and for nobody else", not w.view("p2").seen.has("a") and w.view("p2").eyes.size() == 1)
	kit.ok("what they see themselves says nothing of it", v.seen.has("b") and not v.seen.b.has("by"))
	kit.ok("it stays JSON", JSON.parse_string(JSON.stringify(v)) is Dictionary)
	var m = kit.lib.of("rules/memory").new()
	m.keep(v, w.body.sees)
	w.body.bodies.a.at = Vector2(25, 28)
	kit.run(w, 0.4)
	m.keep(w.view("p1"), w.body.sees)
	kit.ok("no shade where his man looks", not w.view("p1").seen.has("a") and m.stale().is_empty())
	w.body.bodies.a.at = Vector2(0, 20)
	g.men[0].sight = "everyone"
	kit.run(w, 0.4)
	kit.ok("the scene may share him with all", w.view("p1").seen.has("a") and w.view("p2").seen.has("a"))
	g.men = []
	kit.run(w, 0.4)
	kit.ok("without him it is gone", not w.view("p1").seen.has("a") and w.view("p1").eyes.size() == 1)
	# nobody shoots what only a friend sees
	w = kit.world(kit.field({"walls": [{"from": [4, -3], "to": [4, 3], "height": 3, "stops": false}], "infected": [_dead("a", 12, 0)]}))
	g = Men.new()
	g.men = [{"who": "man", "x": 8.0, "z": 0.0, "look": 0.0, "width": 1.5, "far": 30.0, "ear": 3.0, "owner": "p1", "sight": "owner"}]
	w.guests.append(g)
	w.s.heroes.p1.weapon = {"id": "pistol", "rounds": 9}
	kit.run(w, 0.4)
	kit.ok("an order to attack goes through a friend's eyes", w.wish("p1", {"do": "attack", "target": "a"}) == "")
	var at: float = kit.until(w, 12.0, func(): return w.count.shots > 0)
	kit.ok("but nobody shoots before they see it themselves (%.1f s)" % at, at < 12.0 and not w.s.heroes.p1.by.has("a"))
	for k in 7:
		g.men.append(g.men[0])
	kit.ok("five pairs at most", w.view("p1").eyes.size() == 5)


func _snow() -> void:
	var hut := {"buildings": [{"id": "hut", "name": "Hut", "rect": [10, 10, 10, 10], "enter": true}], "infected": [_dead("out", -14, 5, PI), _dead("in", 15, 15, 0)], "start": [[0, 0, 0], [15, 12, 0]]}
	var w = kit.world(kit.field(hut), ["driver", "medic"])
	kit.ok("who stood there before has snow, in a house nobody", w.snow.on(w, "out") == 1.0 and w.snow.on(w, "in") == 0.0)
	kit.run(w, 62.0)
	kit.ok("it settles on a player who stands still (%.2f)" % w.view("p1").me.snow, w.view("p1").me.snow > 0.2 and w.view("p1").me.snow < 0.35)
	kit.ok("not under a roof", w.view("p2").me.snow == 0.0)
	w.wish("p1", {"do": "go", "at": [6, 0]})
	kit.run(w, 4.0)
	kit.ok("the living shake it off", w.view("p1").me.snow == 0.0)
	w.infected.hear(w, w.s.infected.out, Vector2(-14, -5), 5.0, 30.0, "p1")
	kit.run(w, 6.0)
	kit.ok("the dead keep it when they walk", w.s.infected.out.at.y < 3.0 and w.snow.on(w, "out") == 1.0)
	w.wish("p1", {"do": "look", "at": [-14, 0]})
	kit.run(w, 1.0)
	kit.ok("it is in the view", w.view("p1").seen.get("out", {}).get("snow", 0.0) == 1.0)
	w = kit.world(kit.field({"snow": {"falls": 0}, "infected": [_dead("a", 5, 0)]}))
	w.wish("p1", {"do": "go", "at": [6, 9]})
	kit.run(w, 5.0)
	kit.ok("a scene without snow has none, and no tracks", w.snow.on(w, "a") == 0.0 and w.s.tracks.n == 0)


func _told(w, id: String, known := {}) -> Dictionary:
	for e in w.news(id):
		if e.kind == "tracks":
			if e.get("all", false):
				known.clear()
			for p in e.points:
				known[p[0]] = p
	return known


func _tracks() -> void:
	var old := [[-13, 7], [-10, 7], [-7, 7]]
	var w = kit.world(kit.field({"start": [[-10, 0, PI / 2], [0, 25, PI / 2]], "walls": [{"from": [-30, 15], "to": [30, 15], "height": 3}], "infected": [_dead("a", -12, 5, PI, {"look": {"limps": true}})],
		"tracks": [{"what": "car", "points": old, "age": 300}]}), ["driver", "medic"])
	w.s.infected.a.ears = 0.01
	w.s.infected.a.drift = 999.0
	w.body.go("a", Vector2(-4, 6), 1.0)
	kit.run(w, 9.0)
	var mine := _told(w, "p1")
	var all: Array = mine.values()
	kit.ok("tracks where he looks (%d)" % all.size(), all.size() >= 6)
	kit.ok("those of a car from the start, which way they go, half full by now", all.any(func(p): return p[4] == "car" and absf(p[3]) < 0.01 and p[5] < 0.8))
	kit.ok("somebody limped here, seen only after a while", all.any(func(p): return p[7] == "limps") and all.any(func(p): return p[4] == "steps" and p[7] == ""))
	kit.ok("longer still says how long ago", all.any(func(p): return p[4] == "car" and p[8] == 300))
	kit.ok("the friend behind the wall isn't told", _told(w, "p2").is_empty())
	kit.ok("plain JSON", JSON.parse_string(JSON.stringify(all)) is Array)
	kit.run(w, 5.0)
	kit.ok("each only when there is something new about it", _told(w, "p1").size() < all.size())
	var n: int = w.s.tracks.n
	w.safe.keep(w, "")
	w.wish("p1", {"do": "go", "at": [10, 0]})
	kit.run(w, 6.0)
	kit.ok("walking leaves more", w.s.tracks.n > n + 6 and w.saved.tracks.at.size() < w.s.tracks.at.size())
	w.safe.back(w)
	kit.ok("a new beginning has the old ones", w.s.tracks.n == n and w.s.tracks.at.size() == n)
	kit.run(w, 1.0)
	mine = _told(w, "p1", {-1: true})
	kit.ok("and the screen is told anew what he knows", not mine.has(-1) and mine.size() >= 6)
	w.numbers.snow.most = 20
	w = kit.world(kit.field({}))
	w.numbers.snow.most = 20
	w.wish("p1", {"do": "go", "at": [28, 0]})
	w.wish("p1", {"do": "look", "at": [-30, 0]})
	kit.run(w, 40.0)
	kit.ok("old ones make room (%d of %d)" % [w.s.tracks.at.size(), w.s.tracks.n], w.s.tracks.at.size() == 20 and w.s.tracks.n > 20 and w.s.heroes.p1.tracks.size() <= 20)
	w = kit.world(kit.field({"start": [[-10, 0, 0]], "tracks": [{"what": "steps", "points": old, "age": 895}]}))
	w.wish("p1", {"do": "look", "at": [-10, 9]})
	kit.run(w, 8.0)
	kit.ok("full ones are gone", w.snow._told(w, 0, 1)[5] == 0.0)


func _limping() -> void:
	var w = kit.world(kit.field({"start": [[-25, 0, PI]], "infected": [_dead("a", -20, 10, 0), _dead("b", -20, 20, 0, {"look": {"limps": true}})]}))
	for id in ["a", "b"]:
		w.infected.hear(w, w.s.infected[id], w.s.infected[id].at + Vector2(40, 0), 1.0, 30.0, "p1")
	w.s.infected.b.pace = w.s.infected.a.pace * w.numbers.fight.limps if w.s.infected.b.pace < 0.85 else 9.0
	kit.run(w, 10.0)
	var a: float = w.s.infected.a.at.x + 20.0
	var b: float = w.s.infected.b.at.x + 20.0
	kit.ok("who limps is slower (%.1f m, %.1f m)" % [b, a], b > 2.0 and b < a * 0.85)


func _on(level: String, scene: Dictionary, roles := ["driver"]):
	var w = kit.world(scene, roles)
	kit.ok("the host sets %s" % level, w.wish("p1", {"do": "level", "to": level}) == "" and w.view("p1").level == level)
	return w


func _levels() -> void:
	# held, and nobody presses anything
	var free := {}
	for level in ["easy", "normal", "hard"]:
		var w = _on(level, kit.field({"infected": [_dead("a", 0.7, 0, PI)]}))
		w.s.infected.a.state = "grab"
		w.s.infected.a.target = "p1"
		w.fight.held(w, w.s.heroes.p1, "a")
		free[level] = kit.until(w, 12.0, func(): return w.s.heroes.p1.state != "grabbed")
		free[level + " health"] = w.s.heroes.p1.health
	kit.ok("a grip loosens by itself on easy (%.1f s, health %.0f)" % [free.easy, free["easy health"]], absf(free.easy - 4.0) < 0.3 and free["easy health"] > 80.0)
	kit.ok("later on normal (%.1f s, health %.0f)" % [free.normal, free["normal health"]], absf(free.normal - 8.0) < 0.5 and free["normal health"] < 55.0)
	# one with a spade who does nothing but walk past, and one who creeps
	# (now and then the first blow misses and they are held, which ends the order. So several tries)
	for level in ["easy", "normal"]:
		var struck := 0
		var there := 0
		for seed_ in 12:
			var w = kit.world(kit.field({"infected": [_dead("a", 6, 1, 0)]}), ["driver"], seed_ + 1)
			w.wish("p1", {"do": "level", "to": level})
			w.things.give(w, w.s.heroes.p1, "spade", 1)
			w.wish("p1", {"do": "go", "at": [16, 0]})
			there += int(kit.until(w, 20.0, func(): return w.s.heroes.p1.at.x > 15.0) < 20.0)
			struck += int(w.s.infected.a.health < 100.0)
		kit.ok("strikes on the way, and gets there (%s, %d and %d of 12)" % [level, struck, there], struck >= 11 and there >= (12 if level == "easy" else 8))
	var quiet = _on("easy", kit.field({"infected": [_dead("a", 6, 1, 0)]}))
	quiet.things.give(quiet, quiet.s.heroes.p1, "spade", 1)
	quiet.wish("p1", {"do": "stance", "to": "creep"})
	quiet.wish("p1", {"do": "go", "at": [12, 0]})
	kit.run(quiet, 14.0)
	kit.ok("whoever creeps strikes nobody", quiet.s.infected.a.health == 100.0)
	# a pistol against somebody who comes, from behind
	var gun = _on("easy", kit.field({"infected": [_dead("a", -12, 0, 0)]}))
	gun.things.give(gun, gun.s.heroes.p1, "pistol", 1)
	gun.infected.hear(gun, gun.s.infected.a, Vector2.ZERO, 1.0, 60.0, "p1")
	gun.wish("p1", {"do": "look", "at": [-20, 0]})
	kit.run(gun, 10.0)
	kit.ok("shoots by itself at who comes close (%d shots)" % gun.count.shots, gun.count.shots > 0 and gun.s.infected.a.state == "dead")
	# down and alone
	var w = _on("easy", kit.field({"infected": [_dead("a", 3, 0, PI)]}))
	w.infected.wake(w, w.s.infected.a)
	w.hero.fall(w, w.s.heroes.p1)
	kit.run(w, 6.0)
	kit.ok("gets up again on easy", w.s.heroes.p1.state == "up" and w.s.heroes.p1.health >= 50.0 and w.s.heroes.p1.wounds == 0)
	kit.run(w, 4.0)
	kit.ok("and they have lost them", w.s.heroes.p1.state == "up" and w.s.infected.a.target == "")
	w = _on("normal", kit.field())
	w.things.give(w, w.s.heroes.p1, "tin", 1)
	for k in 2:
		w.hero.fall(w, w.s.heroes.p1)
		kit.run(w, 7.0)
		kit.ok("up again on normal, each time further back, with everything", w.s.heroes.p1.state == "up" and w.count.back == k + 1 and w.things.has(w.s.heroes.p1, "tin") == 1)
	w.s.heroes.p1.health = 10.0
	kit.run(w, 20.0)
	kit.ok("health comes back to 30 on normal (%.0f)" % w.s.heroes.p1.health, absf(w.s.heroes.p1.health - 30.0) < 0.1)
	# who may say it, and what a stove brings back
	w = kit.world(kit.field(), ["driver", "scout"])
	kit.ok("only the first player changes it", w.wish("p2", {"do": "level", "to": "easy"}) != "" and w.wish("p1", {"do": "level", "to": "silly"}) != "" and w.level == "hard")
	# one breaks a search off
	w = _on("normal", kit.field({"spots": [{"id": "box", "kind": "search", "at": [1, 0], "label": "Box", "seconds": 6, "holds": [{"thing": "tin", "count": 1}]}]}))
	kit.run(w, 0.5)
	w.wish("p1", {"do": "use", "target": "box", "how": "search"})
	kit.run(w, 1.5)
	w.wish("p1", {"do": "go", "at": [0, 1]})
	kit.run(w, 1.0)
	w.wish("p1", {"do": "use", "target": "box", "how": "search"})
	kit.ok("goes on where they broke off", kit.until(w, 5.0, func(): return w.things.has(w.s.heroes.p1, "tin") == 1) < 1.6)
	# the first goal of the street
	w = _on("easy", kit.street())
	kit.run(w, 55.0)
	kit.ok("first something to hold, and nobody rises before", w.view("p1").goals[0].id == "get_up" and not w.view("p1").goals[0].done and w.s.infected.number_35.state == "lying")
	w.s.heroes.p1.spots.erase("spade_wall")
	kit.ok("nobody says where before it was in sight", not w.view("p1").goals[0].has("at"))
	kit.run(w, 70.0)
	kit.ok("later the mark is there", w.view("p1").goals[0].has("at") and absf(w.view("p1").goals[0].at[0] + 14.2) < 0.1)
	w.things.give(w, w.s.heroes.p1, "spade", 1)
	kit.run(w, 0.2)
	kit.ok("then on to the south", w.view("p1").goals[0].done and w.view("p1").goals[1].get("at") is Array and w.s.infected.number_35.state == "rising")
	# a gate that only has to be pushed doesn't stop whoever wants to get past it
	for level in ["easy", "hard"]:
		w = _on(level, kit.street())
		w.things.give(w, w.s.heroes.p1, "spade", 1)
		w.wish("p1", {"do": "go", "at": [0, 24]})
		var there: float = kit.until(w, 40.0, func(): return w.s.heroes.p1.at.distance_to(Vector2(0, 24)) < 1.0)
		kit.ok("the gate opens on the way, but not on hard (%s, %s)" % [level, w.s.heroes.p1.at], (there < 40.0) == (level == "easy"))


func _same_again() -> void:
	var out := []
	for k in 2:
		var w = kit.world(kit.street(), ["scout", "driver"], 7)
		w.doors.swing(w, "yard_gate", true, "p1")
		w.wish("p1", {"do": "go", "at": [0, 60], "run": true})
		w.wish("p2", {"do": "go", "at": [0, 40]})
		kit.run(w, 40.0)
		out.append(JSON.stringify([w.view("p1"), w.view("p2"), w.news("p1")]))
	kit.ok("same seed and wishes, same result", out[0] == out[1])
