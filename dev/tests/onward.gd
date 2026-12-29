extends SceneTree
## One player goes from the first scene to the last in one go, with everything they have on them and two hired men, as the
## button "Go on" does it (rules/onward.gd).
##   godot --headless --path . --script dev/tests/onward.gd [-- play seed=1 level=easy players=1 from=day_before tell]
## Without `play` only what goes along is tried, which is quick.

const MINUTES := 15.0
const MEN := ["kostya", "timur"]

var kit
var args := {"seed": "1", "level": "easy", "from": "day_before", "players": "1"}
var tell := false


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var play := false
	for a in OS.get_cmdline_user_args():
		play = play or a == "play"
		tell = tell or a == "tell"
		if a.contains("="):
			args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_try_the_way()
	_try_what_goes_along()
	if play:
		_play()
	kit.done(self)


func _close(all: Array) -> void:
	for n in range(all.size() - 1, 0, -1):
		if all[n] != null:
			all[n].close()


func _next(id: String, kept: Dictionary, seed_: int, players := 1) -> Array:
	if kept.is_empty():
		return kit.scene_with_all(id, players, seed_)
	var all: Array = kit.scene_with_all(id, players, seed_, kept.get("crew", {}), {"important": false})
	kit.lib.of("rules/onward").bring(all[0], kept)
	all[0].scene.important = kit.lib.json("data/scenes/" + id).get("important", false)
	kit.lib.of("rules/important").begins(all[0], kept)
	return all


## Every scene leads into one that is there, and none into itself.
func _try_the_way() -> void:
	var been := ["day_before"]
	while true:
		var next: String = kit.lib.json("data/scenes/" + been.back()).get("next", "")
		if next == "" or next in been:
			kit.ok("the way ends at the front: " + ", ".join(been), next == "" and been.back() == "front" and been.size() == 6)
			return
		been.append(next)


func _try_what_goes_along() -> void:
	var all := _next("echo_home", {}, 1)
	var w = all[0]
	var h: Dictionary = w.s.heroes.p1
	kit.ok("everybody begins with a pistol", h.weapon.get("id", "") == "pistol" and h.other.get("id", "") == "spade")
	h.weapon.rounds = 5		# the pistol that everybody gets there
	w.things.give(w, h, "dressing", 2)
	h.health = 12.0
	_hire(all[2])
	kit.run(w, 0.2)
	all[2].jobs.earn(70)
	var kept: Dictionary = kit.lib.of("rules/onward").keep(w)
	kit.ok("plain data", JSON.parse_string(JSON.stringify(kept)) is Dictionary and kept.next == "cooper_street")
	_close(all)
	all = _next("cooper_street", kept, 2)
	w = all[0]
	h = w.s.heroes.p1
	kit.ok("the pistol with its rounds", [h.weapon, h.other].any(func(x): return x.get("id", "") == "pistol" and x.rounds == 5))
	kit.ok("the dressings", w.things.has(h, "dressing") >= 2)
	kit.ok("rested a little", h.health == 70.0)
	kit.ok("two men and 70 rubles", w.view("p1").me.men.size() == 2 and w.view("p1").me.money.rub == 70)
	h.health = 3.0
	w.safe.back(w)
	kit.run(w, 0.1)
	kit.ok("and also after everybody fell", w.things.has(w.s.heroes.p1, "dressing") >= 2 and w.view("p1").me.men.size() == 2)
	kept = kit.lib.of("rules/onward").keep(w)
	_close(all)
	all = _next("the_van", kept, 3)
	h = all[0].s.heroes.p1
	kit.ok("one pistol, not a second one", ["pistol", "torch", "spade"].map(func(x): return all[0].things.has(h, x)) == [1, 1, 1])
	_close(all)


func _hire(crew) -> void:
	crew.jobs.earn(500 * MEN.size())
	var players: Array = crew._w.s.heroes.keys()
	for i in MEN.size():
		crew.hiring.pick("p1", MEN[i], true)
		crew.hiring.give("p1", MEN[i], players[i % players.size()])
	for man in crew.hiring.buy("p1"):
		crew.hired.join(man)


func _play() -> void:
	var kept := {}
	var id: String = args.from
	while id != "":
		var began := Time.get_ticks_msec()
		var all := _next(id, kept, int(args.seed), int(args.players))
		var w = all[0]
		w.wish("p1", {"do": "level", "to": args.level})
		if id == "echo_home":
			_hire(all[2])
		var they := []
		for h in w.s.heroes:
			they.append(load("res://dev/tests/newcomer_player.gd").new())
			they.back().setup(int(args.seed) * 7 + they.size())
			they.back().id = h
		while w.over.is_empty() and w.time < MINUTES * 60.0 and w.count.back < 3:
			w.body.tick(0.05)
			w.tick(0.05)
			if w.turn % 4 == 0:
				for one in they:
					one.think(w)
			if tell and w.time > 780.0 and w.turn % 1200 == 0:
				for one in they:
					var now: Dictionary = w.view(one.id)
					var at_: Dictionary = w.s.heroes[one.id]
					print("   %d s: %s %s at %s, goes to %s, wants %s, in reach %s" % [w.time, one.id, at_.state, at_.at.round(), one._to, at_.want, now.at_hand.label if now.at_hand != null else "-"])
		var h: Dictionary = w.s.heroes.p1
		var men := []
		for p in w.s.heroes:
			men.append_array(w.view(p).me.get("men", []))
		if tell:
			print("%s: %s after %.1f min, at %s, down %s, back %d, %s, men %s, %d s to work out" % [id, w.over.get("how", "stuck"), w.time / 60.0, h.at.round(), w.count.down.values(), w.count.back,
				w.view("p1").me.money.rub, men.map(func(m): return "%s %s %d, %d m away" % [m.id, m.get("is"), m.health, all[2].world.at(m.id).distance_to(h.at)] if all[2] != null else m.id), (Time.get_ticks_msec() - began) / 1000])
		kit.ok(id + " to its end", w.over.get("how", "") == "through")
		if w.over.get("how", "") != "through":
			_close(all)
			return
		kept = kit.lib.of("rules/onward").keep(w)
		_close(all)
		id = kept.next
