extends SceneTree
## Buying and selling at somebody who trades, and trading between players: nothing is ever lost or doubled, and no kind of
## money turns into the other. godot --headless --path . --script dev/tests/trade.gd

var kit = load("res://dev/tests/kit.gd").new()
var w
var crew
var _all := []


func _init() -> void:
	_try_data()
	_try_merchant()
	_try_friends()
	_try_at_random()
	_try_saved()
	_end()
	kit.done(self)


func _start(players := 2, seed_ := 1) -> void:
	_end()
	_all = kit.scene_with_all("echo_home", players, seed_)
	w = _all[0]
	crew = _all[2]


func _end() -> void:
	for i in range(_all.size() - 1, 0, -1):
		if _all[i] != null and _all[i].has_method("close"):
			_all[i].close()
	_all = []


func _to(player: String, id: String) -> void:
	var at: Vector2 = w.body.where(id)
	_put(player, w.body.nearest(at, at + Vector2(1.3, 0.3)))


## Stands there at once.
func _put(player: String, at: Vector2) -> void:
	w.body.bodies[player].at = at
	w.s.heroes[player].at = at


func _wish(player: String, how: String, target := "", n := 0, to := "") -> String:
	return w.wish(player, {"do": "trade", "how": how, "target": target, "n": n, "to": to})


func _bag(player: String, things: Array) -> void:
	var h: Dictionary = w.s.heroes[player]
	h.pack = {}		# whoever begins at Echo has a satchel and a carrier with things in them (rules/important.gd)
	h.vest = {}
	for i in h.bag.size():
		h.bag[i] = {}
	for i in things.size():
		h.bag[i] = {"thing": things[i][0], "count": things[i][1]}


func _try_data() -> void:
	var data: Dictionary = kit.lib.json("data/traders")
	var things: Dictionary = kit.lib.json("data/things")
	for id in data:
		if id == "note":
			continue
		for g in data[id].goods + data[id].buys:
			kit.ok("%s: %s is a thing with a price" % [id, g.thing], things.has(g.thing) and not g.price.is_empty() and g.price.keys().all(func(k): return k in ["rub", "usd"]))
		for g in data[id].goods:		# nobody gets rich by going to and fro
			for b in data[id].buys:
				if g.thing == b.thing:
					for k in b.price:
						kit.ok("%s sells %s for more than they give" % [id, g.thing], not g.price.has(k) or g.price[k] / float(g.get("lot", 1)) > b.price[k] / float(b.get("lot", 1)))


func _try_merchant() -> void:
	_start()
	var h: Dictionary = w.s.heroes.p1
	kit.ok("not from afar", _wish("p1", "open", "lapin") != "")
	_to("p1", "lapin")
	kit.run(w, 0.2)
	var hand = w.view("p1").at_hand
	kit.ok("it is at hand: %s" % [hand], hand != null and hand.verbs.any(func(v): return v.how == "trade lapin"))
	kit.ok("open", w.wish("p1", {"do": "use", "target": "crew", "how": "trade lapin"}) == "" and w.view("p1").me.trade != null)
	_bag("p1", [["tin", 2]])
	var see: Dictionary = w.view("p1").me.trade
	kit.ok("rubles only, and says so", see.takes == ["rub"] and see.line.contains("Dollars") and see.why != "")
	w.money(h, "usd", 900, "found")
	kit.ok("chosen", _wish("p1", "want", "dressing", 1) == "" and w.view("p1").me.trade.cost == 60)
	kit.ok("dollars are nothing here", w.view("p1").me.trade.why != "" and _wish("p1", "deal") != "" and _wish("p1", "pay", "", 0, "usd") != "")
	w.money(h, "rub", 20, "found")
	kit.ok("two tins for part of it", _wish("p1", "give", "tin", 2) == "")
	see = w.view("p1").me.trade
	kit.ok("60 less 50: %s" % [see.due], see.due == 10 and see.why == "")
	kit.ok("the deal", _wish("p1", "deal") == "" and h.purse.rub == 10 and h.purse.usd == 900 and w.trade.has(w, h) == {"dressing": 1})
	kit.ok("one less there, ten more for him", w.s.stock.lapin.left.dressing == 2 and w.s.stock.lapin.rub == 610)
	kit.ok("the counter is empty again", w.view("p1").me.trade.goods.all(func(g): return g.on == 0))
	kit.ok("in the purse stands with whom", h.purse.last[0].why == "bought" and h.purse.last[0].from == "Lapin")
	# selling alone
	_bag("p1", [["parts", 2]])
	_wish("p1", "give", "parts", 9)
	kit.ok("no more than one has", w.view("p1").me.trade.worth == 120)
	kit.ok("sold", _wish("p1", "deal") == "" and h.purse.rub == 130)
	_bag("p1", [["bottle", 1]])
	kit.ok("what nobody wants", _wish("p1", "give", "bottle", 1) != "")
	# no room
	_bag("p1", range(h.bag.size()).map(func(_i): return ["crowbar", 1]))
	h.pack = {}
	_wish("p1", "want", "dressing", 1)
	kit.ok("no room: %s" % w.view("p1").me.trade.why, _wish("p1", "deal") != "" and h.purse.rub == 130)
	_wish("p1", "give", "crowbar", 1)
	kit.ok("room comes from what one gives", _wish("p1", "deal") == "" and h.purse.rub == 100)
	# two at one counter
	_to("p2", "lapin")
	kit.run(w, 0.1)
	_bag("p1", [])
	_bag("p2", [])
	w.money(h, "rub", 500, "found")
	w.money(w.s.heroes.p2, "rub", 500, "found")
	_wish("p2", "open", "lapin")
	_wish("p1", "want", "overshoes", 1)
	_wish("p2", "want", "overshoes", 1)
	kit.ok("the first one gets the only pair", _wish("p2", "deal") == "" and _wish("p1", "deal") == "Somebody else was quicker" and w.trade.has(w, h).is_empty())
	kit.ok("nobody pays for nothing", h.purse.rub == 600)
	var left: int = w.s.stock.lapin.left.dressing
	kit.run(w, 1.0)
	w.s.stock.lapin.due.overshoes = w.time + 1.0
	kit.run(w, 3.0)
	kit.ok("goods come back", w.s.stock.lapin.left.overshoes == 1)
	_wish("p1", "want", "rucksack", 1)
	kit.ok("a rucksack goes on the back: %s" % _wish("p1", "deal"), h.pack.get("thing", "") == "rucksack")
	h.at += Vector2(20, 0)
	w.trade.tick(w)
	kit.ok("walked away", h.trade.is_empty())
	for wrong in [{"how": "want", "target": "nothing"}, {"how": "deal"}, {"how": "open", "target": "p1"}, {"how": "open", "target": "nobody"}, {}]:
		kit.ok("refused %s" % [wrong], w.wish("p1", {"do": "trade"}.merged(wrong)) != "")


func _beside() -> void:
	_put("p1", Vector2(-13.5, -4))
	_put("p2", Vector2(-12.3, -4))


func _try_friends() -> void:
	_start(3)
	_beside()
	var a: Dictionary = w.s.heroes.p1
	var b: Dictionary = w.s.heroes.p2
	_bag("p1", [["tin", 2], ["dressing", 1]])
	_bag("p2", [["pistol_rounds", 20]])
	b.bag[1] = {"thing": "pistol_quiet", "count": 1, "rounds": 5}
	w.money(a, "rub", 100, "found")
	w.money(b, "usd", 30, "found")
	kit.ok("asks", _wish("p1", "open", "p2") == "")
	kit.ok("the other one can answer", w.view("p2").offers.any(func(o): return o.id == "trade.p1") and w.view("p3").offers.is_empty())
	_wish("p1", "give", "tin", 1)
	kit.ok("nothing alone: %s" % w.view("p1").me.trade.why, _wish("p1", "yes") != "")
	kit.ok("yes, let's", w.wish("p2", {"do": "choose", "id": "trade.p1", "n": 0}) == "")
	_wish("p1", "money", "rub", 0, "40")
	_wish("p2", "give", "pistol_quiet", 1)
	_wish("p2", "money", "usd", 0, "12")
	kit.ok("both see everything", w.view("p1").me.trade.theirs == {"give": {"pistol_quiet": 1}, "rub": 0, "usd": 12, "yes": false} and w.view("p2").me.trade.theirs.rub == 40)
	kit.ok("one yes isn't enough", _wish("p1", "yes") == "" and a.purse.rub == 100 and w.view("p2").me.trade.theirs.yes)
	_wish("p2", "money", "usd", 0, "10")
	kit.ok("a change takes it back", not a.trade.yes)
	_wish("p1", "yes")
	kit.ok("both yes", _wish("p2", "yes") == "")
	kit.ok("exchanged", a.purse == {"rub": 60, "usd": 10, "last": a.purse.last} and b.purse.rub == 40 and b.purse.usd == 20 and w.trade.has(w, a) == {"tin": 1, "dressing": 1, "pistol_quiet": 1} and w.trade.has(w, b) == {"pistol_rounds": 20, "tin": 1})
	kit.ok("the pistol is as it was", a.bag.any(func(x): return x.get("thing", "") == "pistol_quiet" and x.get("rounds", 0) == 5))
	kit.ok("both hear of it", w.news("p1").any(func(n): return n.kind == "dealt") and w.news("p2").any(func(n): return n.kind == "dealt"))
	# used up meanwhile
	_wish("p1", "give", "tin", 1)
	_wish("p2", "yes")
	a.bag[0] = {}
	for i in a.bag.size():
		if a.bag[i].get("thing", "") == "tin":
			a.bag[i] = {}
	kit.ok("what is gone isn't given", _wish("p1", "yes") != "" and w.trade.has(w, b) == {"pistol_rounds": 20, "tin": 1})
	for much in ["-5", "1e9", "x", "", "99999999999999999999"]:
		_wish("p1", "money", "rub", 0, much)
		kit.ok("money %s: %s" % [much, a.trade.rub], a.trade.rub >= 0 and a.trade.rub <= a.purse.rub)
	kit.ok("not with a third one meanwhile", _wish("p3", "open", "p1") != "")
	b.state = "down"
	w.trade.tick(w)
	kit.ok("over when one falls", a.trade.is_empty() and b.trade.is_empty())


func _sum() -> Dictionary:
	var out := {}
	for h in w.s.heroes.values():
		for list in w.things._all(h):
			for x in list:
				if not x.is_empty():
					out[x.thing] = out.get(x.thing, 0) + x.count
		for k in ["rub", "usd"]:
			out[k] = out.get(k, 0) + h.purse[k]
	return out


## Two who press anything at any time: all that both have together stays the same.
func _try_at_random() -> void:
	_start(2)
	_beside()
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var things := ["tin", "dressing", "bottle", "pistol_rounds", "crowbar", "parts", "stim"]
	for p in ["p1", "p2"]:
		w.s.heroes[p].vest = {}
		_bag(p, range(4).map(func(_i): return [things[dice.randi() % 7], 1]))
		w.money(w.s.heroes[p], "rub", 100, "found")
		w.money(w.s.heroes[p], "usd", 100, "found")
	var was := _sum()
	var done := 0
	for i in 4000:
		var p: String = ["p1", "p2"][dice.randi() % 2]
		match dice.randi() % 6:
			0: _wish(p, "open", "p2" if p == "p1" else "p1")
			1, 2: _wish(p, "give", things[dice.randi() % 7], dice.randi() % 4)
			3: _wish(p, "money", ["rub", "usd"][dice.randi() % 2], 0, str(dice.randi() % 60))
			_: _wish(p, "yes")
		done += w.news(p).filter(func(n): return n.kind == "dealt").size()
		if _sum() != was:
			kit.ok("after %d: %s, not %s" % [i, _sum(), was], false)
			return
	kit.ok("%d deals, nothing lost and nothing doubled" % done, done > 50)


func _try_saved() -> void:
	_start(2)
	_to("p1", "lapin")
	w.money(w.s.heroes.p1, "rub", 500, "found")
	_bag("p1", [])
	_wish("p1", "open", "lapin")
	_wish("p1", "want", "dressing", 2)
	kit.ok("bought", _wish("p1", "deal") == "")
	var keeping = kit.lib.of("rules/keeping")
	var text: String = keeping.to_text(keeping.save(w))
	var left: Dictionary = w.s.stock.duplicate(true)
	_start(2, 7)
	kit.ok("what is left there is kept: %s" % keeping.load_state(w, keeping.from_text(text)), w.s.stock == left and w.s.heroes.p1.trade.is_empty())
	for bad in [7, {"lapin": 3}, {"lapin": {"left": {"dressing": 1e9}, "due": {}, "rub": -4, "usd": 0}}, {"nobody": {}}]:
		var broken: Dictionary = keeping.from_text(text)
		broken.now.stock = bad
		_start(2, 7)
		var no: String = keeping.load_state(w, broken)
		kit.ok("made up %s: %s" % [bad, no], no != "" or w.s.stock.is_empty())
