extends SceneTree
## What each recruit carries: by the rules of a player's things, used up for real, handed over, picked up, shared out, taken from
## the dead, kept and saved. godot --headless --path . --script dev/tests/gear.gd

const ALL := ["amory", "dacre", "timur", "lyosha", "zakhar", "vera"]
var kit = load("res://dev/tests/kit.gd").new()
var w
var crew
var gear
var h
var _all := []
var told := []


func _init() -> void:
	for t in [_try_begin, _try_window, _try_guns, _try_worn, _try_loads, _try_by_themselves, _try_bullets, _try_other_gun, _try_come_over, _try_pick_up, _try_share, _try_dead, _try_kept, _try_older, _try_broken, _try_four, _try_whole_fight, _try_cost]:
		t.call()
	_end()
	kit.done(self)


func _ok(what: String, yes: bool, seen: Variant = "") -> bool:
	kit.ok(what + ("" if yes else "   %s" % [seen]), yes)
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
	gear = crew.gear
	h = w.s.heroes.p1
	for p in with:
		for man in with[p]:
			crew.join(man, p)
	kit.run(w, 4.0)


## Beside the player, and standing there.
func _beside(man: String, who := "p1") -> Dictionary:
	var at: Vector2 = w.s.heroes[who].at + Vector2(1.2, 0.0)
	w.body.put(man, "person", at, 0.0, {})
	crew.world.men[man].at = at
	return gear.m[man]


func _open(man: String) -> Dictionary:
	_beside(man)
	w.wish("p1", {"do": "boot", "how": "open", "target": man})
	return gear.m[man]


func _wish(what: Dictionary) -> String:
	return w.wish("p1", {"do": "boot"}.merged(what))


## How many of a thing there are in the whole world, in guns too.
func _sum(thing: String) -> int:
	var n := 0
	for k in w.s.heroes.values() + gear.m.values():
		n += w.things.has(k, thing)
		for g in [k.weapon, k.other]:
			if not g.is_empty() and gear.is_gun(g.id) and gear.ammo_of(g.id) == thing:
				n += int(g.rounds)
		for list in w.things._lists(k):
			for b in list:
				if not b.is_empty() and gear.is_gun(b.thing) and gear.ammo_of(b.thing) == thing:
					n += int(b.get("rounds", 0))
		if thing == "plate" and not k.vest.is_empty():
			n += k.vest.plates.count(3)
	for t in w.s.things.values():
		if t.thing == thing:
			n += t.count
		for b in t.get("holds", []):
			if b.get("thing", "") == thing:
				n += b.count
	return n


func _try_begin() -> void:
	_start()
	var a: Dictionary = gear.m.amory
	_ok("a rifleman has a rifle, rounds in it and in his pouches", a.weapon == {"id": "rifle", "rounds": 10} and gear.spare("amory") == 50 and a.vest.holds[0].get("thing", "") == "rifle_rounds", a)
	_ok("as many as before", ALL.all(func(id): return crew.hired.m[id].rounds == int(crew.hired.kind(id).rounds)), crew.hired.m.keys().map(func(id): return [id, crew.hired.m[id].rounds]))
	_ok("soldiers wear plates, somebody from the town none", a.vest.plates == [3, 3] and gear.m.vera.vest.is_empty())
	_ok("each has what is their own", not is_same(gear.m.amory.bag, gear.m.dacre.bag) and not is_same(gear.m.amory.vest.holds, gear.m.dacre.vest.holds))
	var shape = kit.lib.of("together/shape")
	var v: Dictionary = w.view("p1")
	_ok("the view fits what travels", shape.fits(v.me, shape.VIEW.me))
	var one: Dictionary = v.me.men.filter(func(x): return x.id == "amory")[0]
	_ok("rounds in the gun and beside it", one.rounds == 10 and one.most == 50 and one.gun == "rifle" and one.needs == "", one)


func _try_window() -> void:
	_start()
	var k := _open("amory")
	var v = w.view("p1").me.boot
	_ok("his things are open", h.boot == "amory" and v is Dictionary and v.name != "" and v.holds.size() == 13, v)
	var shape = kit.lib.of("together/shape")
	_ok("and travel", shape.fits(w.view("p1").me, shape.VIEW.me))
	_ok("the places: gun, carrier, plates, no backpack", v.holds[0].thing == "rifle" and v.holds[1].thing == "carrier" and v.holds[2].thing == "plate" and v.holds[4] == null and v.kit.plates == [3, 3], v)
	var before := _sum("rifle_rounds")
	var pouch: int = 40 + 5 + 4
	_ok("rounds out of his pouch into my pocket", _wish({"n": pouch}) == "" and w.things.has(h, "rifle_rounds") == 30 and gear.spare("amory") == 20)
	var mine := range(6).filter(func(n): return h.bag[n].get("thing", "") == "rifle_rounds")
	_ok("and back again", _wish({"n": mine[0]}) == "" and gear.spare("amory") == 50 and w.things.has(h, "rifle_rounds") == 0, [mine, h.bag])
	_ok("nothing lost, nothing twice", _sum("rifle_rounds") == before)
	_ok("the number that others read follows", crew.hired.m.amory.rounds == 60)
	k.weapon.rounds = 4
	_ok("told to load", _wish({"how": "use", "n": pouch}) == "" and gear.is_busy("amory"))
	kit.run(w, 4.0)
	_ok("and does", k.weapon.rounds == 10 and _sum("rifle_rounds") == before - 6)
	before = _sum("rifle_rounds")
	w.things.put(w, h.bag, "tin", 1)
	var tin: int = range(6).filter(func(n): return h.bag[n].get("thing", "") == "tin")[0]
	_ok("no tin into a pouch", _wish({"n": tin, "into": pouch}) != "" and w.things.has(h, "tin") == 1)
	_ok("but into this pocket", _wish({"n": tin, "into": 40 + 5 + 2}) == "" and k.bag[2].get("thing", "") == "tin", k.bag)
	_ok("a whole plate can be taken out", _wish({"n": 42}) == "" and k.vest.plates == [-1, 3] and w.things.has(h, "plate") == 1)
	_ok("used from outside it stays his too", w.wish("p1", {"do": "pocket", "n": 40 + 5 + 2}) != "" and w.things.has(h, "tin") == 0 and k.bag[2].get("thing", "") == "tin")
	k.vest.plates[1] = 1
	_ok("a cracked one can't", _wish({"n": 43}) != "" and k.vest.plates[1] == 1)
	_ok("nobody empties the living", _wish({"how": "all"}) != "" and gear.spare("amory") == 44)
	for bad in [{"n": -1}, {"n": 99}, {"n": 40 + 30}, {}, {"n": 20}, {"how": "use"}, {"how": "use", "n": 99}, {"how": "use", "n": 40}, {"how": "use", "n": 42}, {"how": "mine", "n": 99}, {"how": "mine"}, {"how": "nonsense"}, {"how": "open"}, {"how": "open", "target": "nobody"}, {"n": 3, "into": 40 + 60}]:
		_wish(bad)
	_ok("nonsense changes nothing", _sum("rifle_rounds") == before)
	_ok("shut", _wish({"how": "shut"}) == "" and h.boot == "")


func _try_guns() -> void:
	_start()
	var k := _open("amory")
	h.weapon = {"id": "spade", "rounds": 0}
	h.other = {}
	_ok("his rifle into my hands, with its rounds", _wish({"n": 40}) == "" and h.other == {"id": "rifle", "rounds": 10} and k.weapon.is_empty(), [h.weapon, h.other])
	_ok("he has no gun", gear.needs("amory") == "gun" and crew.hired.kind("amory").reach == 1.5)
	w.wish("p1", {"do": "swap"})
	kit.run(w, 0.5)
	_ok("I hold it", h.weapon.id == "rifle" and h.boot == "amory", [h.weapon, h.boot])
	_ok("my gun to him", _wish({"how": "mine", "n": 40}) == "" and k.weapon == {"id": "rifle", "rounds": 10} and h.weapon.is_empty())
	h.weapon = {"id": "pistol", "rounds": 8}
	_ok("one against the other", _wish({"how": "mine", "n": 40}) == "" and k.weapon.id == "pistol" and h.weapon.id == "rifle")
	_ok("with a pistol he is good for less", crew.hired.kind("amory").reach < 25.0 and gear.needs("amory") in ["low", "empty"], crew.hired.kind("amory"))
	w.things.give(w, h, "rifle_rounds", 20)
	h.weapon.rounds = 3
	kit.run(w, 0.2)
	w.fight.reload(w, h)
	_ok("I can load it", h.reload > 0.0)
	kit.run(w, 4.0)
	_ok("from rifle rounds", int(h.weapon.rounds) == 10 and w.things.has(h, "rifle_rounds") == 13, [h.weapon, w.things.has(h, "rifle_rounds")])
	_ok("the card says so", w.view("p1").me.weapon.spare == 13 and w.view("p1").me.weapon.clip == 10)


func _try_worn() -> void:
	_start()
	var k := _open("amory")
	h.pack = {}
	w.pack.put_on(w, h, "rucksack", [{"thing": "tin", "count": 2}])
	h.vest = {}
	_ok("no carrier to give", _wish({"how": "mine", "n": 41}) != "")
	_ok("my backpack to him, with what is in it", _wish({"how": "mine", "n": 44}) == "" and k.pack.thing == "rucksack" and k.pack.holds[0].count == 2 and h.pack.is_empty())
	_ok("his window has more places", w.view("p1").me.boot.holds.size() == 19 and w.view("p1").me.boot.kit.pack == 6)
	_ok("the carrier shows, too", crew.shown(w, "amory").look.get("vest", "") == "carrier")
	_ok("it shows on his back", crew.shown(w, "amory").look.get("pack", "") == "rucksack")
	_ok("his carrier to me", _wish({"n": 41}) == "" and h.vest.thing == "carrier" and k.vest.is_empty() and w.view("p1").me.boot.holds.size() == 15)
	_ok("no longer on their chest", not crew.shown(w, "amory").look.has("vest"))
	_ok("and back", _wish({"how": "mine", "n": 41}) == "" and h.vest.is_empty() and k.vest.plates == [3, 3])
	w.pack.put_on(w, h, "satchel", [])
	h.pack.holds[0] = {"thing": "chemist_key", "count": 1}
	_ok("what the way on needs stays with me", _wish({"how": "mine", "n": 44}) == "" and w.things.has(h, "chemist_key") == 1 and w.things.has(k, "chemist_key") == 0 and h.pack.thing == "rucksack")


func _try_loads() -> void:
	_start({"p1": ["amory"]})
	var k: Dictionary = gear.m.amory
	k.weapon.rounds = 0
	kit.run(w, 0.6)
	_ok("loads by himself", gear.is_busy("amory") and crew.hired.m.amory.rounds in [50, 60], [k.busy, crew.hired.m.amory.rounds])
	kit.run(w, 3.0)
	_ok("from what he has", int(k.weapon.rounds) == 10 and gear.spare("amory") == 40)
	w.things.spend(k, "rifle_rounds", 40)
	k.weapon.rounds = 0
	kit.run(w, 4.0)
	_ok("without rounds there is nothing to load", int(k.weapon.rounds) == 0 and gear.needs("amory") == "empty")


func _try_by_themselves() -> void:
	_start({"p1": ["amory"]})
	var k: Dictionary = gear.m.amory
	w.wish("p1", {"do": "hold", "who": "amory"})
	k.vest.plates = [0, 2]
	_ok("a broken plate is known", gear.needs("amory") == "plate")
	kit.run(w, 6.0)
	_ok("and stays without a spare one", k.vest.plates == [0, 2])
	gear.take_in(k, "plate", 1)
	_ok("he has one now", gear.needs("amory") == "")
	kit.run(w, 9.0)
	_ok("and puts it in when it is quiet", k.vest.plates == [3, 2] and w.things.has(k, "plate") == 0, [k.vest.plates, k.busy, crew.hired.m.amory.still])
	crew.hired.m.amory.health = 40.0
	kit.run(w, 9.0)
	_ok("a dressing for himself", crew.hired.m.amory.health >= 80.0 and w.things.has(k, "dressing") == 0, crew.hired.m.amory.health)


func _try_bullets() -> void:
	_start({"p1": ["amory", "vera"]})
	var front: Vector2 = crew.world.at("amory") + Vector2.from_angle(crew.world.heading("amory")) * 5.0
	var got: float = crew.world._through_plates("amory", 50.0, front)
	_ok("his own plate stops it", got < 6.0 and gear.m.amory.vest.plates == [2, 3])
	_ok("nobody else's", crew.world._through_plates("vera", 50.0, front) == 50.0)
	gear.m.amory.vest = {}
	_ok("without a carrier it goes through", crew.world._through_plates("amory", 50.0, front) == 50.0)


func _try_other_gun() -> void:
	_start({"p1": ["vera"]})
	var k: Dictionary = gear.m.vera
	k.bag = [{"thing": "rifle", "count": 1, "rounds": 7}, {}, {}, {}]
	k.weapon.rounds = 0
	kit.run(w, 1.0)
	_ok("an empty gun goes away for another one", k.weapon == {"id": "rifle", "rounds": 7} and k.bag[0].thing == "carbine", k)
	_ok("it reaches further, but isn't her own", crew.hired.kind("vera").reach == 32 and crew.hired.kind("vera").aim < 0.85)


func _try_come_over() -> void:
	_start()
	w.wish("p1", {"do": "hold", "who": "lyosha"})
	kit.run(w, 1.0)
	var free: Vector2 = crew.world.nearest_free(h.at + Vector2(9.0, 0.0))
	w.body.put("lyosha", "person", free, 0.0, {})
	crew.hired.m.lyosha.at = free
	kit.run(w, 0.5)
	_ok("far off he is asked over", _wish({"how": "open", "target": "lyosha"}) == "" and h.boot == "" and gear.m.lyosha.calls == "p1")
	var took: float = kit.until(w, 12.0, func(): return h.boot == "lyosha")
	_ok("he comes, and it opens (%.1f s)" % took, h.boot == "lyosha", [crew.world.at("lyosha"), h.at])
	kit.run(w, 3.0)
	_ok("he stays as long as it is open", h.boot == "lyosha")
	_wish({"how": "shut"})
	kit.run(w, 8.0)
	_ok("then he goes back to his place", crew.world.at("lyosha").distance_to(free) < 1.5, crew.world.at("lyosha").distance_to(free))
	_open("amory")
	w.wish("p1", {"do": "go", "at": h.at + Vector2(-8, 0)})
	kit.run(w, 5.0)
	_ok("whoever walks off shuts it", h.boot == "")


func _try_pick_up() -> void:
	_start()
	var at: Vector2 = crew.world.nearest_free(h.at + Vector2(2.0, 2.0))
	var rounds: String = w.things.lay(w, "belt", 80, at)
	var pack: String = w.things.lay(w, "mountain_pack", 1, crew.world.nearest_free(at + Vector2(0.8, 0)))
	kit.run(w, 0.5)
	_ok("sent for a thing", w.wish("p1", {"do": "use", "target": rounds, "how": "take", "who": "timur"}) == "", h.things)
	kit.until(w, 10.0, func(): return not w.s.things.has(rounds))
	_ok("he has it", gear.spare("timur") == 180, gear.spare("timur"))
	_ok("a backpack, too", w.wish("p1", {"do": "use", "target": pack, "how": "take", "who": "timur"}) == "")
	kit.until(w, 10.0, func(): return not w.s.things.has(pack))
	_ok("the larger one, with all he had", gear.m.timur.pack.get("thing", "") == "mountain_pack" and gear.spare("timur") == 180, gear.m.timur)
	_ok("the old one stays there", w.s.things.values().any(func(t): return t.thing == "satchel"))
	var again: String = w.things.lay(w, "satchel", 1, at)
	kit.run(w, 0.5)
	_ok("not one that is smaller", w.wish("p1", {"do": "use", "target": again, "how": "take", "who": "timur"}) != "")


func _try_share() -> void:
	_start()
	w.things.spend(gear.m.dacre, "rifle_rounds", 50)
	gear.m.lyosha.vest.plates = [0, 1]
	h.bag = range(6).map(func(_n): return {})
	h.weapon = {"id": "pistol", "rounds": 8}
	w.things.put(w, h.bag, "rifle_rounds", 60)
	w.things.put(w, h.bag, "pistol_rounds", 20)
	gear.take_in(gear.m.amory, "plate", 2)
	var before := ["rifle_rounds", "belt", "pistol_rounds", "plate", "dressing"].map(_sum)
	_ok("shared out", w.wish("p1", {"do": "squad", "how": "share"}) == "")
	_ok("nothing lost, nothing twice", ["rifle_rounds", "belt", "pistol_rounds", "plate", "dressing"].map(_sum) == before, [before, ["rifle_rounds", "belt", "pistol_rounds", "plate", "dressing"].map(_sum)])
	var spare := ["amory", "dacre", "lyosha"].map(func(id): return gear.spare(id))
	_ok("riflemen have the same (%s)" % [spare], spare.max() - spare.min() <= 1 and spare.min() > 40)
	_ok("what I carried for them went along", w.things.has(h, "rifle_rounds") == 0)
	_ok("my own rounds are mine", w.things.has(h, "pistol_rounds") == 20)
	_ok("the plates go to him who lost his", w.things.has(gear.m.lyosha, "plate") >= 1, ALL.map(func(id): return [id, w.things.has(gear.m[id], "plate")]))
	var was := ALL.map(func(id): return gear.places(id))
	w.wish("p1", {"do": "squad", "how": "share"})
	_ok("twice changes nothing more", ["rifle_rounds", "plate", "dressing"].map(_sum) == [before[0], before[3], before[4]] and ALL.map(func(id): return gear.spare(id)).size() == was.size())


func _try_dead() -> void:
	_start()
	var k := _beside("dacre")
	kit.run(w, 0.3)
	crew.hired.hurt("dacre", 200.0)
	crew.hired.m.dacre.left = 0.1
	kit.run(w, 1.0)
	_ok("he is dead", crew.hired.m.dacre.is == "dead")
	var verbs: Array = w.things.verbs(w, h, "dacre")
	_ok("he has his name", w.loot.name_of(w, "dacre") == w.view("p1").at_hand.get("label", "") and w.loot.name_of(w, "dacre") == crew.world.name_of("dacre"))
	_ok("his eyes first, then what is left", verbs.map(func(v): return v.how) == ["farewell", "boot"], verbs)
	var trust: float = crew.loyalty.m.amory.is if crew.loyalty.m.has("amory") else 60.0
	w.boots.opened(w, h, "dacre")
	_ok("who sees it is named", w.view("p1").me.boot.get("watched", []).size() > 0)
	_ok("taken without a word", _wish({"n": 40 + 5 + 4}) == "" and w.things.has(h, "rifle_rounds") == 30)
	_ok("the others mind", crew.loyalty.of("amory").is < trust - 3.0, [trust, crew.loyalty.of("amory").is])
	var now: float = crew.loyalty.of("amory").is
	_ok("but once", _wish({"how": "all"}) == "" and crew.loyalty.of("amory").is == now)
	_ok("nothing can be put there", _wish({"n": 0}) != "" and _wish({"how": "mine", "n": 44}) != "")
	_ok("nobody else dies for it", k.mourned)
	_start()
	_beside("dacre")
	crew.hired.hurt("dacre", 200.0)
	crew.hired.m.dacre.left = 0.1
	kit.run(w, 1.0)
	now = crew.loyalty.of("amory").is
	w.wish("p1", {"do": "use", "target": "dacre", "how": "farewell"})
	kit.run(w, 4.5)
	_ok("eyes closed", gear.m.dacre.mourned and crew.loyalty.of("amory").is > now, [gear.m.dacre.mourned, h.doing, now, crew.loyalty.of("amory").is])
	now = crew.loyalty.of("amory").is
	w.wish("p1", {"do": "use", "target": "dacre", "how": "boot"})
	kit.run(w, 2.0)
	_ok("then his things cost nothing", h.boot == "dacre" and _wish({"how": "all"}) == "" and crew.loyalty.of("amory").is == now, h.boot)


func _try_kept() -> void:
	_start()
	_open("amory")
	_wish({"n": 40 + 5 + 4})
	gear.m.timur.vest.plates = [1, 0]
	_wish({"how": "open", "target": "zakhar"})
	var keeping = kit.lib.of("rules/keeping")
	var text: String = keeping.to_text(keeping.save(w))
	var was: Dictionary = gear.m.duplicate(true)
	_wish({"n": 40 + 5 + 5})
	var no: String = keeping.load_state(w, keeping.from_text(text))
	_ok("goes on from a save", no == "" and var_to_str(crew.gear.m) == var_to_str(was), no)
	kit.run(w, 1.0)
	var kept: Dictionary = crew.keep()
	was = crew.gear.m.duplicate(true)
	for i in range(_all.size() - 1, 0, -1):
		if _all[i] != null and _all[i].has_method("close"):
			_all[i].close()
	_all = kit.scene_with_all("try_camps", 1, 2, kept, {"course": []})
	var there: Dictionary = _all[2].gear.m
	_ok("goes along into the next scene", there.size() == was.size() and there.keys().all(func(id): return var_to_str([there[id].bag, there[id].pack, there[id].vest, there[id].weapon]) == var_to_str([was[id].bag, was[id].pack, was[id].vest, was[id].weapon])), there.keys())
	print("   a save has %d kB, of it %d for six people" % [text.length() / 1024, var_to_str(was).length() / 1024])


func _try_older() -> void:
	_start()
	crew.hired.m.amory.rounds = 23
	var keeping = kit.lib.of("rules/keeping")
	var s: Dictionary = keeping.from_text(keeping.to_text(keeping.save(w)))
	s.now.crew.erase("gear")
	s.now.crew.hired.amory.rounds = 23
	var no: String = keeping.load_state(w, s)
	_ok("a save from before has his rounds", no == "" and gear.loaded("amory") + gear.spare("amory") == 23, [no, gear.m.get("amory")])


func _try_broken() -> void:
	_start({"p1": ["amory"]})
	var good: Dictionary = gear.m.amory
	var bad := 0
	var ways := [["bag", []], ["bag", 3], ["bag", [{}, {}, {}, {"thing": "satchel", "count": 1}]], ["bag", [{}, {}, {}, {"thing": "tin", "count": -4}]], ["vest", {"thing": "carrier"}], ["vest", {"thing": "carrier", "plates": [9, 9], "holds": [{}, {}, {}, {}]}],
		["pack", {"thing": "tin", "holds": []}], ["pack", {"thing": "satchel", "holds": [{}]}], ["weapon", {"id": "spade", "rounds": 0}], ["weapon", {"id": "rifle", "rounds": 9999}], ["weapon", {"id": "rifle"}], ["weapon", null], ["weapon", {"id": 5, "rounds": 1}]]
	for x in ways:
		var k := good.duplicate(true)
		k[x[0]] = x[1]
		if gear.whole("amory", k) == null:
			bad += 1
	_ok("nothing impossible comes in", bad == ways.size() and gear.whole("amory", good) != null and gear.whole("nobody", good) == null and gear.whole("amory", 5) == null, bad)


func _try_four() -> void:
	_start({"p1": ["amory", "timur"], "p2": ["dacre", "lyosha"], "p3": ["zakhar"], "p4": ["vera"]}, 4)
	_beside("dacre", "p1")
	_ok("nobody reaches into another's people", w.wish("p1", {"do": "boot", "how": "open", "target": "dacre"}) != "" and h.boot == "")
	_beside("dacre", "p2")
	_ok("their own player does", w.wish("p2", {"do": "boot", "how": "open", "target": "dacre"}) == "" and w.s.heroes.p2.boot == "dacre")
	w.wish("p1", {"do": "squad", "how": "move", "target": "dacre", "to": "p1"})
	kit.run(w, 0.2)
	_ok("handed on, it shuts for the one before", w.s.heroes.p2.boot == "")
	var shape = kit.lib.of("together/shape")
	_ok("all four views travel", w.s.heroes.keys().all(func(id): return shape.fits(w.view(id).me, shape.VIEW.me)))
	var clean: Dictionary = kit.lib.of("together/host").WISHES
	_ok("a friend's wish can name him", "target" in clean.boot and "how" in clean.boot)
	w.wish("p1", {"do": "squad", "how": "open"})
	w.wish("p4", {"do": "squad", "how": "open"})
	var list: Array = w.view("p4").me.squad.people
	_ok("others' things are nobody's business", list.all(func(x): return x.has("needs") == (x.to == "p4")), list)


## Against a crowd: they load as they go, and every round that is gone was shot.
func _try_whole_fight() -> void:
	_start({"p1": ["amory", "timur", "zakhar", "lyosha"]})
	w.wish("p1", {"do": "hold", "who": "amory,timur,zakhar,lyosha"})
	var before := _sum("rifle_rounds")
	gear.m.amory.weapon.rounds = 1
	before -= 9
	for i in 8:
		w.infected.add(w, {"id": "x%d" % i, "kind": "stander", "at": crew.world.nearest_free(h.at + Vector2.from_angle(i * TAU / 8.0) * 12.0), "facing": 0.0})
		w.infected.wake(w, w.s.infected["x%d" % i])
	kit.run(w, 25.0)
	var dead: int = w.s.infected.values().filter(func(i): return i.state == "dead").size()
	_ok("they fight and load (%d of 8 down, %d rounds)" % [dead, before - _sum("rifle_rounds")], dead >= 5 and _sum("rifle_rounds") < before)
	_ok("the number that others read is right", gear.m.keys().all(func(id): return crew.hired.m[id].rounds == gear.loaded(id) + gear.spare(id)))


func _try_cost() -> void:
	_start({"p1": kit.lib.json("data/hired").men.keys()})
	var from := Time.get_ticks_usec()
	for i in 400:
		gear.tick(0.05)
	var each := (Time.get_ticks_usec() - from) / 400000.0
	for i in 200:
		gear.needs("amory")
	from = Time.get_ticks_usec()
	for i in 50:
		w.view("p1")
	print("   twenty people: %.3f ms a tick, a view %.2f ms" % [each, (Time.get_ticks_usec() - from) / 50000.0])
	_ok("cheap", each < 0.3)
	var keeping = kit.lib.of("rules/keeping")
	print("   what they carry in a save: %d kB of %d" % [var_to_str(gear.m).length() / 1024, keeping.to_text(keeping.save(w)).length() / 1024])
