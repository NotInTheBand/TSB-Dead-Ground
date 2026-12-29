extends SceneTree
## The mood of a player's people, and two of them who go for each other: when it may begin, what it costs, and that anybody can
## end it at any time. godot --headless --path . --script dev/tests/morale.gd

const ALL := ["amory", "dacre", "timur", "lyosha"]
var kit = load("res://dev/tests/kit.gd").new()
var w
var crew
var morale
var _all := []
var told := []


func _init() -> void:
	_try_words()
	_try_mood()
	_try_dice()
	_try_when_not()
	_try_parted_early()
	_try_parted_late()
	_try_left()
	_try_helper()
	_try_orders()
	_try_danger()
	_try_rest()
	_try_friends()
	_try_four()
	_try_saved()
	_try_time()
	_end()
	kit.done(self)


func _ok(what: String, yes: bool, seen := "") -> bool:
	kit.ok(what + ("" if yes or seen == "" else "   %s" % seen), yes)
	return yes


func _end() -> void:
	for i in range(_all.size() - 1, 0, -1):
		if _all[i] != null and _all[i].has_method("close"):
			_all[i].close()
	_all = []


func _start(with := {"p1": ALL}, players := 1, seed_ := 1) -> void:
	_end()
	told = []
	_all = kit.scene_with_all("try_camps", players, seed_, {}, {"course": []})
	w = _all[0]
	crew = _all[2]
	morale = crew.morale
	crew.listener = func(what, more): told.append([what, more, w.time])
	for p in with:
		for man in with[p]:
			crew.join(man, p)
	kit.run(w, 2.0)


func _run(seconds: float) -> void:
	kit.run(w, seconds)


func _told(is_: String) -> bool:
	return told.any(func(t): return t[0] == "quarrel" and t[1]["is"] == is_)


func _health(id: String) -> float:
	return crew.hired.m[id].health


func _until(seconds: float, what: Callable) -> float:
	return kit.until(w, seconds, what)


func _to_fists() -> void:
	_until(30.0, func(): return _told("fists"))


## This player walks to one of them and does what is at hand there, as a right click does.
func _go_between(hero: String, man: String) -> void:
	var at: Vector2 = crew.world.at(man)
	w.wish(hero, {"do": "go", "at": at})


func _try_words() -> void:
	_start()
	var d: Dictionary = morale.lines
	_ok("every reason for a quarrel has words", morale.data.felt.values().all(func(x): return not x.has("after") or d.before.any(func(b): return b.after == x.after)))
	_ok("every reason has a sentence", morale.data.felt.keys().all(func(x): return kit.lib.json("data/recruits_words").morale.why.has(x)))
	_ok("both sides speak in each", d.before.all(func(b): return b.lines.any(func(l): return l[0] == "west") and b.lines.any(func(l): return l[0] == "ru")))
	_ok("nobody but the fallen is named", RegEx.create_from_string("[{][a-z_]+[}]").search(JSON.stringify(d).replace("{fallen}", "")) == null)


func _try_mood() -> void:
	_start()
	_ok("they begin well", w.view("p1").me.mood["is"] == "good")
	morale.feels("p1", "left_behind", "kostya")
	morale.feels("p1", "recruit_died", "remizov")
	morale.feels("p1", "shot_at_a_camp")
	_run(1.0)
	var mood: Dictionary = w.view("p1").me.mood
	_ok("losses weigh", mood["is"] == "on_edge", str(mood))
	_ok("and it says why", mood.why.size() == 3 and mood.why[0][0] == "shot_at_a_camp", str(mood.why))
	_ok("the player hears of it", told.any(func(t): return t[0] == "mood" and t[1].worse))
	var was: float = morale.of("p1").is
	morale.feels("p1", "shot_at_a_camp")
	_ok("the same thing counts once for a while", morale.of("p1").is == was)
	w.s.heroes.p1.bag = w.s.heroes.p1.bag.slice(0, 1)
	crew.ate(w.s.heroes.p1)
	_ok("a meal lifts it", morale.of("p1").is == was + 10.0)
	_start({"p1": ["amory"]}, 2)
	_ok("whoever leads nobody has no mood to look after", not w.view("p2").me.has("mood"))
	morale.of("p1").ate = w.time - 5000.0
	morale.of("p1").slept = w.time - 5000.0
	_run(2.0)
	_ok("hunger and no sleep count", morale.of("p1").why.size() == 2, str(morale.of("p1").why))


## Straight to the end of a quiet stretch.
func _throw() -> void:
	morale.of("p1").quiet = float(morale.data.fight.every) - 0.4
	_run(1.0)


func _try_dice() -> void:
	var fights := {"good": 0, "tired": 0, "on_edge": 0, "blows": 0}
	_start()
	for band in fights:
		for i in 150:
			morale.m.fights = {}
			morale.of("p1").fight = -INF
			morale.of("p1").is = {"good": 80.0, "tired": 50.0, "on_edge": 30.0, "blows": 5.0}[band]
			morale.of("p1").quiet = 299.8
			morale._look_at("p1", morale.of("p1"))
			fights[band] += morale.m.fights.size()
	_ok("never in a good mood", fights.good == 0 and fights.tired == 0, str(fights))
	_ok("sometimes on edge", fights.on_edge > 4 and fights.on_edge < 32, str(fights))
	_ok("more often close to blows", fights.blows > 22 and fights.blows < 58, str(fights))


func _try_when_not() -> void:
	var one := func(what: String, change: Callable, with := ALL):
		_start({"p1": with})
		morale.of("p1").is = 0.0
		morale.data = morale.data.duplicate(true)
		morale.data.fight.blows = 1.0
		change.call()
		_throw()
		_ok(what, morale.m.fights.is_empty())
	one.call("only between the two armies", func(): pass, ["amory", "dacre", "polina"])
	one.call("Russians among themselves don't", func(): pass, ["timur", "lyosha"])
	one.call("not with an infected one near", func(): w.infected.add(w, {"id": "x", "kind": "stander", "at": w.s.heroes.p1.at + Vector2(0, 14), "facing": 0.0}))
	one.call("not again right after", func(): morale.of("p1").fight = w.time - 60.0)
	one.call("not with a badly hurt one", func(): for id in ["amory", "dacre"]: crew.hired.m[id].health = 30.0)
	one.call("not while a camp takes aim", func(): morale.tense = func(_h): return true)
	_start()
	morale.of("p1").is = 0.0
	morale.data = morale.data.duplicate(true)
	morale.data.fight.blows = 1.0
	_throw()
	_ok("but with all that well, it does", morale.m.fights.size() == 1)


func _try_parted_early() -> void:
	_start()
	morale.of("p1").is = 30.0
	_ok("it can begin", morale.begin("amory", "timur", "p1"))
	_run(3.0)
	var v: Dictionary = w.view("p1")
	_ok("the player hears it and where", v.me.get("quarrel", {}).get("step") == "words", str(v.me.get("quarrel")))
	_go_between("p1", "amory")
	var took := _until(6.0, func(): return morale.m.fights.is_empty())
	_ok("a right click on them ends it in the words", took < 6.0 and _told("parted") and not _told("fists"), str(took))
	_ok("nobody has a scratch", _health("amory") == 100.0 and _health("timur") == 100.0)
	_ok("and it did them good", morale.of("p1").is > 30.0)
	_run(4.0)
	_ok("they come along again", crew.hired.m.amory.order == "come" and not morale.taken("amory"))


func _try_parted_late() -> void:
	_start()
	morale.of("p1").is = 30.0
	morale.begin("amory", "timur", "p1", "recruit_died")
	_to_fists()
	_ok("words last ten to fifteen seconds", told[-1][2] - 2.0 > 9.0 and told[-1][2] - 2.0 < 17.0, str(told[-1][2] - 2.0))
	_ok("no rifle in their hands", crew.shown(w, "amory").look.weapon == "hands" and crew.shown(w, "dacre").look.weapon == "rifle")
	_ok("a long one hangs on the back", crew.shown(w, "amory").look.slung == "rifle", str(crew.shown(w, "amory").look))
	_run(0.2)
	_ok("fists up", w.acting("amory") == "guard" and w.acting("timur") == "guard", w.acting("amory"))
	_run(1.3)
	_ok("one strikes and the other reels", [w.acting("amory"), w.acting("timur")].all(func(a): return a in ["punch", "reel", "struggle", "guard"]))
	_go_between("p1", "timur")
	var first := _until(4.0, func(): return morale.share("p1") > 0.1)
	_ok("the player holds them apart", w.acting("p1") == "part", w.acting("p1"))
	var took := first + _until(8.0, func(): return morale.m.fights.is_empty())
	var hurt: float = 200.0 - _health("amory") - _health("timur")
	_ok("it takes two seconds between them", took >= 1.9 and took < 6.0, str(took))
	_ok("a scratch", hurt > 0.0 and hurt < 30.0, str(hurt))
	_ok("that somebody came does them good", morale.of("p1").is > 30.0)


func _try_left() -> void:
	for seed_ in [1, 2, 3, 4]:
		_start({"p1": ALL}, 1, seed_)
		morale.of("p1").is = 30.0
		for id in ["amory", "timur"]:
			crew.hired.m[id].health = 100.0 if id == "amory" else 42.0
		morale.begin("amory", "timur", "p1")
		_until(60.0, func(): return morale.m.fights.is_empty())
		if not _ok("it ends by itself", _told("left")) or not _ok("nobody goes down, at most a third is gone", _health("amory") >= 67.0 and _health("timur") >= 9.0 and crew.hired.m.timur.is == "up" and crew.world.men.timur.up, "%s %s" % [_health("amory"), _health("timur")]):
			break
	_ok("both are bruised", crew.hired.m.amory.get("bruised", false) and crew.hired.m.timur.get("bruised", false))
	_ok("the mood is worse", morale.of("p1").is < 30.0)
	_run(95.0)
	_ok("later they have a word for each other", morale.m.later.size() < 2 and morale.m.later.all(func(x): return x.line > 0), str(morale.m.later))
	_ok("they stand up straight again", w.acting("amory") in ["stand", "walk", "run", "creep"], w.acting("amory"))


func _try_helper() -> void:
	_start()
	morale.begin("amory", "timur", "p1")
	_to_fists()
	var said = w.wish("p1", {"do": "help", "who": "dacre", "target": "timur"})
	_ok("one of the others can be sent", morale.m.fights.values()[0].helper == "dacre", str(said))
	_ok("and parts them", _until(15.0, func(): return _told("parted")) < 15.0)
	_run(1.0)
	_ok("and is free again", not morale.taken("dacre"))
	_start()
	morale.begin("amory", "timur", "p1")
	_to_fists()
	w.wish("p1", {"do": "go", "who": "dacre", "at": crew.world.at("timur")})
	_ok("a right click with only him chosen means that, too", morale.m.fights.values()[0].helper == "dacre")


func _try_orders() -> void:
	_start()
	morale.begin("amory", "timur", "p1")
	_run(1.0)
	var said: String = str(w.wish("p1", {"do": "hold", "who": "amory"}))
	_ok("they hear no order", crew.hired.m.amory.order == "come" and "listen" in said, said)
	w.wish("p1", {"do": "hold", "who": "amory,dacre"})
	_ok("the others do", crew.hired.m.dacre.order == "hold" and crew.hired.m.amory.order == "come")


func _try_danger() -> void:
	_start()
	morale.begin("amory", "timur", "p1")
	_to_fists()
	w.infected.add(w, {"id": "x", "kind": "stander", "at": crew.world.at("amory") + Vector2(0, 12), "facing": 0.0})
	w.infected.wake(w, w.s.infected.x)
	_run(0.3)
	_ok("an infected one ends it at once", _told("danger") and morale.m.fights.is_empty())
	_start()
	morale.begin("amory", "timur", "p1")
	_to_fists()
	crew.hired.hurt("amory", 500.0)
	_run(0.3)
	_ok("so does one who goes down", morale.m.fights.is_empty())
	_start()
	morale.begin("amory", "timur", "p1")
	_run(2.0)
	crew.told("leaves", {"who": "timur", "to": "p1"})
	_run(1.0)
	_ok("and one who leaves", morale.m.fights.is_empty())


func _try_rest() -> void:
	_start()
	crew.hired.m.amory.bruised = true
	morale.of("p1").slept = w.time - 3000.0
	morale.of("p1").is = 30.0
	w.s.spots["st"] = {"id": "st", "kind": "stove", "at": w.s.heroes.p1.at, "searched": false, "holds": [], "label": "Stove"}
	w.s.stoves["st"] = true
	_run(45.0)
	_ok("a while at a stove is sleep", morale.of("p1").is >= 45.0, str(morale.of("p1").why))
	_ok("and heals a black eye", not crew.hired.m.amory.get("bruised", false))


func _try_friends() -> void:
	_start()
	morale.begin("amory", "timur", "p1")
	_until(60.0, func(): return morale.m.fights.is_empty())
	_put_beside("amory", "timur")
	crew.hired.m.amory.is = "up"
	morale.saved("amory")
	_ok("two who fought and saved each other are done with it", morale.m.fought["amory timur"].made_up)
	_ok("and aren't picked again", not "timur" in morale._pair("p1", ["amory", "timur"]))


func _put_beside(a: String, b: String) -> void:
	crew.world.men[a].at = crew.world.men[b].at + Vector2(1, 0)


func _try_four() -> void:
	_start({"p1": ["amory", "timur"], "p2": ["dacre", "lyosha"], "p3": ["kemp"], "p4": ["kostya"]}, 4)
	morale.feels("p2", "left_behind", "remizov")
	_ok("each squad has a mood of its own", morale.of("p1").is == 70.0 and morale.of("p2").is == 52.0)
	morale.begin("dacre", "lyosha", "p2")
	_run(3.0)
	var shape = kit.lib.of("together/shape")
	shape.learn(kit.lib)
	_ok("all four hear it", ["p1", "p2", "p3", "p4"].all(func(p): return w.view(p).me.get("quarrel", {}).get("who") == ["dacre", "lyosha"]))
	_ok("the view may be sent", ["p1", "p2", "p3", "p4"].all(func(p): return shape.fits(w.view(p).me, shape.VIEW.me)))
	_go_between("p3", "dacre")
	_ok("another player can part them", _until(8.0, func(): return _told("parted")) < 8.0)
	_ok("alone nobody of another player's is meant", morale._pair("p3", ["kemp"]).is_empty())
	w.s.spots["st"] = {"id": "st", "kind": "stove", "at": w.s.heroes.p3.at, "searched": false, "holds": [], "label": "Stove"}
	w.s.stoves["st"] = true
	_ok("at a shared fire it can be", morale._pair("p3", ["kemp"]).size() == 2)
	morale.begin("dacre", "lyosha", "p2")
	kit.lib.of("rules/coming").now(w, w.players.filter(func(p): return p.id != "p2"))
	_run(1.0)
	_ok("whoever leaves in the middle breaks nothing", not morale.m.squads.has("p2") and morale.m.fights.values().all(func(f): return f.hero == "p1"))


func _try_saved() -> void:
	var keeping = kit.lib.of("rules/keeping")
	_start({"p1": ["amory", "timur"], "p2": ["dacre", "lyosha"]}, 2)
	morale.feels("p1", "recruit_died", "kostya")
	morale.begin("amory", "timur", "p1")
	_to_fists()
	_run(2.0)
	var saved: String = keeping.to_text(keeping.save(w))
	var before: String = JSON.stringify(crew.morale.m)
	_run(3.0)
	var no = keeping.load_state(w, keeping.from_text(saved))
	_ok("a fight goes on after loading", JSON.stringify(crew.morale.m) == before, str(no))
	_until(40.0, func(): return morale.m.fights.is_empty())
	_ok("and ends", crew.morale.m.fights.is_empty())
	var good: Dictionary = morale.m.duplicate(true)
	_ok("what we keep is accepted", morale.wrong(good, crew.hired.m) == "")
	for bad in [{}, {"squads": 3}, good.merged({"squads": {"p1": {}}}, true), good.merged({"fights": {"1": {"west": "nobody"}}}, true), good.merged({"later": [{"at": "x"}]}, true), good.merged({"fought": {"x": {}}}, true), good.merged({"steps": {"p1": 4}}, true)]:
		_ok("what makes no sense isn't", morale.wrong(bad, crew.hired.m) != "")
	var kept: Dictionary = crew.keep()
	_ok("the next scene knows the mood and the black eyes", kept.moods.p1 == morale.of("p1").is and kept.men.amory.bruised)


func _try_time() -> void:
	_start({"p1": ["amory", "dacre", "timur", "lyosha", "kostya"], "p2": ["mayhew", "remizov", "kemp", "raisa", "yefim"], "p3": ["polina", "ives", "lund"], "p4": []}, 4)
	for p in ["p1", "p2", "p3"]:
		morale.of(p).is = 10.0
	morale.begin("amory", "timur", "p1")
	var from := Time.get_ticks_usec()
	for i in 1000:
		morale.tick(0.05)
	var each := (Time.get_ticks_usec() - from) / 1000000.0
	print("  morale: %.3f ms a tick" % each)
	_ok("it costs next to nothing", each < 0.4, str(each))
