extends RefCounted
## The table at which people are hired (`me.counter` in the view, rules/hiring.gd): a paper for each who waits, and beside
## them what it comes to and who pays how much. Everybody sees it, only the host can choose. It decides nothing.
## A click or 1 to 6 chooses somebody or lets them go, a click on "goes with" gives them to the next player, Enter hires.

var s
var p
var k
var words := {}             # names and lines of the people in this scene
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)


func set_scene(scene: Dictionary) -> void:
	words = s._lib.of("rules/crew").words_of(s._lib, scene.crew) if scene.get("crew") is Dictionary else {}


func it() -> Dictionary:
	return s.look.dict(s.me, "counter")


func is_open() -> bool:
	return s.me.get("counter") is Dictionary


func top() -> float:
	return 250.0


func shut() -> void:
	s.wish({"do": "counter", "how": "close"})


func is_host() -> bool:
	return s.look.text(it(), "host") == s.my_id()


func waiting() -> Array:
	return s.look.list(it(), "men").filter(func(id): return id is String and s.kinds.has(id)).slice(0, 20)


func name_of(id: String) -> String:
	var both = words.get("names", {}).get(id)
	return s.look.tame(both[1], 40) if both is Array and both.size() == 2 else s.look.tame(id, 40).capitalize()


func enter() -> bool:
	if not is_host() or it().get("ready") != true:
		return false
	s.wish({"do": "counter", "how": "buy"})
	return true


func number(n: int) -> void:
	if n < _order().size():
		_choose(_order()[n])


## Rubles first, then dollars, as they lie on the table.
func _order() -> Array:
	return waiting().filter(func(id): return _money_of(id) == "rub") + waiting().filter(func(id): return _money_of(id) == "usd")


func _money_of(id: String) -> String:
	return "usd" if s.look.text(s.kinds[id], "money") == "usd" else "rub"


func _choose(id: String) -> void:
	if is_host():
		s.wish({"do": "counter", "how": "drop" if s.look.dict(it(), "draft").has(id) else "pick", "target": id, "to": ""})


func show(fresh: bool) -> void:
	var look = s.look
	if not is_open():
		p.close()
		_last = []
		return
	var names: Dictionary = s.names()
	names.erase("me")
	var now := [it(), names, p.hovered, s.me.get("money"), s.men().size()]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	k.begin(p)
	k.wood(top())
	k.label("hire.title", k.beside(30), 150, [[look.say("hire.title"), true]], {"turn": -0.5, "size": 28.0, "high": 46.0})
	k.label("hire.bring", k.beside(30), 205, [[look.say("hire.bring"), false]], {"turn": 0.3})
	var order := _order()
	var gap := 40.0 if order.any(func(id): return _money_of(id) == "usd") and order.any(func(id): return _money_of(id) == "rub") else 0.0
	var pitch := minf(234.0, (1410.0 - gap) / maxi(1, order.size()))
	var x := 28.0
	var kind := ""
	for i in order.size():
		var id: String = order[i]
		if _money_of(id) != kind:
			x += gap if kind != "" else 0.0
			kind = _money_of(id)
			var same := order.filter(func(q): return _money_of(q) == kind)
			var prices := same.map(func(q): return int(look.num(s.kinds[q], "price")))
			var said := [[look.say("trade.kinds_for." + kind), true]]
			if prices.min() == prices.max():
				said.append([look.say("hire.each", {"n": s.purse.said(kind, prices[0])}), false])
			k.label("hire.for." + kind, x + 8, 288, said, {"turn": 0.4})
		_paper(id, i, x, pitch - 12, names, order.any(func(q): return _money_of(q) == kind and s.kinds[q].get("price") != s.kinds[id].get("price")))
		x += pitch
	if order.is_empty():
		k.label("hire.nobody", 60, 420, [[look.say("hire.nobody"), false]], {})
	_sum(names)
	var keys := []
	if is_host() and not order.is_empty():
		keys.append([look.say("hire.keys", {"n": mini(6, order.size())}), look.say("hire.chooses")])
	keys.append([look.say("keys.esc"), look.say("trade.close"), "shut"])
	k.foot("foot", keys)
	p.done()


func _paper(id: String, i: int, x: float, w: float, names: Dictionary, own_price: bool) -> void:
	var look = s.look
	var draft: Dictionary = look.dict(it(), "draft")
	var picked: bool = draft.has(id)
	var one: Dictionary = s.kinds[id]
	var kind: String = look.text(one, "kind", "rifleman")
	var data: Dictionary = look.dict(look.dict(s._lib.json("data/hired"), "kinds"), kind)
	var gear: Dictionary = look.dict(data, "gear")
	var mid := x + w / 2.0
	k.turn([-0.3, 0.25, -0.15, 0.3][i % 4], mid, 664)
	k.paper(x, 344, w, 640, {"dark": 1.05 if picked or p.hovered == "man." + id else 1.0})
	k.spot("man." + id, x, 344, w, 640)
	var pw := minf(186.0, w - 28)
	k.photo(id, mid - pw / 2.0, 362, pw, pw * 1.19, {"turn": [-1.6, 1.4, -1.0, 1.8][i % 4]})
	var name_ := name_of(id)
	k.text("hire.%s.name" % id, x + 8, 594, w - 16, 38, name_, 25.0, {"bold": true, "a": "center"})
	k.text("hire.%s.kind" % id, x + 8, 632, w - 16, 30, look.say("own.kinds." + kind), 20.0, {"a": "center"})
	if picked:
		var nw: float = minf(k.wide(name_, k.px(25.0, 38.0), {"bold": true}), w - 20)
		k.ring(mid - nw / 2.0 - 20, 590, nw + 40, 44)
	var vest: bool = look.text(one, "faction") in look.list(gear, "vest_of")
	k.thing(look.text(gear, "gun"), x + w * 0.31, 742, w * 0.54, {"high": 80})
	var first: Array = look.list(gear, "holds")[0] if not look.list(gear, "holds").is_empty() else ["", 0]
	k.thing(str(first[0]), x + w * 0.79, 742, minf(68.0, w * 0.32), {"high": 72})
	k.text("hire.%s.gun" % id, x + 6, 806, w - 12, 28, look.say("weapons.%s.name" % look.text(gear, "gun")) + ",", 20.0, {"a": "center"})
	k.text("hire.%s.rounds" % id, x + 6, 832, w - 12, 28, look.say("squad.rounds", {"n": int(look.num(data, "rounds"))}), 20.0, {"a": "center"})
	k.text("hire.%s.more" % id, x + 6, 858, w - 12, 28, look.thing_name("carrier") if vest else look.thing_name(look.text(gear, "pack")) if gear.has("pack") else look.say("hire.no_vest"), 20.0, {"a": "center"})
	k.rule(x + 18, 892, w - 36)
	var money := _money_of(id)
	var price := int(look.num(one, "price"))
	var left := int(look.num(look.dict(it(), "has"), money) - look.num(look.dict(it(), "price"), money))
	if picked and names.size() > 1:
		var to: String = str(draft[id])
		k.text("hire.%s.to" % id, x + 6, 902, w - 12, 40, look.say("hire.with", {"name": names.get(to, "?") if to != s.my_id() else look.say("squad.you").to_lower()}), 26.0, {"hand": true, "a": "center", "c": look.PENCIL})
		if is_host():
			k.text("hire.%s.next" % id, x + 6, 942, w - 12, 28, look.say("hire.next"), 18.0, {"a": "center"})
			k.spot("give." + id, x + 6, 896, w - 12, 84)
	elif not picked:
		var no: String = look.say("hire.full") if look.num(it(), "room") < 1 else look.say("hire.short", {"n": s.purse.said(money, price - left)}) if left < price else ""
		if no != "":
			k.text("hire.%s.no" % id, x + 6, 902, w - 12, 60, no, 20.0, {"bold": true, "lines": 2, "a": "center", "c": look.RED_INK})
		elif own_price:
			k.text("hire.%s.price" % id, x + 6, 904, w - 12, 40, s.purse.said(money, price), 24.0, {"bold": true, "a": "center"})
	k.turn(0)


## What it comes to for each, and the word to say.
func _sum(names: Dictionary) -> void:
	var look = s.look
	var draft: Array = look.dict(it(), "draft").keys().filter(func(id): return id in waiting())
	var rows := []
	var pays: Dictionary = look.dict(it(), "pays")
	var both := ["rub", "usd"].filter(func(q): return look.num(look.dict(it(), "price"), q) > 0)
	for hero in names:
		var each: Array = both.filter(func(q): return look.num(look.dict(pays, q), hero) > 0).map(func(q): return s.purse.said(q, int(look.num(look.dict(pays, q), hero))))
		if not each.is_empty() and names.size() > 1:
			rows.append([look.say("hire.from_you") if hero == s.my_id() else look.say("hire.from", {"name": names[hero]}), " + ".join(each), false])
	var money: Dictionary = look.dict(s.me, "money")
	for q in both:
		var have := int(look.num(money, q))
		var mine := int(look.num(look.dict(pays, q), s.my_id()))
		rows.append([look.say("trade.have"), s.purse.said(q, have), false])
		rows.append([look.say("hire.then"), s.purse.said(q, have - mine), have < mine])
	var high := 170.0 + 42.0 * rows.size() + 84.0
	var y := 984.0 - high
	k.turn(0.4, 1676, y + high / 2.0)
	k.paper(1466, y, 420, high)
	if draft.is_empty():
		k.text("hire.go", 1496, y + 18, 366, 84, look.say("hire.pick") if is_host() else look.say("squad.host", {"name": names.get(look.text(it(), "host"), "?")}), 24.0, {"bold": true, "lines": 2})
	elif is_host():
		var who: String = name_of(draft[0]) if draft.size() == 1 else look.say("hire.many", {"n": draft.size()})
		k.enter("go", 1500, y + 22, look.say("hire.go", {"who": who}), {"on": it().get("ready") == true, "most": 260.0})
	else:
		k.text("hire.go", 1496, y + 18, 366, 84, look.say("hire.would", {"name": names.get(look.text(it(), "host"), "?"), "who": s.trade.look_and(draft.map(name_of))}), 22.0, {"bold": true, "lines": 2})
	for i in rows.size():
		k.row("hire.row.%d" % i, 1500, y + 104 + i * 42, 352, rows[i][0], rows[i][1], {"high": 38.0, "c": look.RED_INK if rows[i][2] else look.ON_PAPER})
	var led: int = s.men().size()
	k.text("hire.led", 1500, y + high - 124, 356, 30, look.say("hire.you_lead" if led > 0 else "hire.you_lead_none", {"n": led}), 20.0)
	k.text("hire.most", 1500, y + high - 92, 356, 30, look.say("hire.most", {"n": 20}), 20.0)
	k.turn(0)


func _pressed(id: String, button: int) -> void:
	if button != MOUSE_BUTTON_LEFT:
		return
	match id.get_slice(".", 0):
		"shut": shut()
		"go": enter()
		"man": _choose(id.trim_prefix("man."))
		"give":
			var names: Dictionary = s.names()
			names.erase("me")
			var all := names.keys()
			var man := id.trim_prefix("give.")
			s.wish({"do": "counter", "how": "give", "target": man, "to": all[(all.find(s.look.dict(it(), "draft").get(man, "")) + 1) % all.size()]})
