extends RefCounted
## Buying at somebody who trades, and trading with a friend (`me.trade` in the view, rules/trade.gd). A table between two
## people: their things on red cloth at the left, one's own on olive cloth at the right, and in the middle what is on the
## counter. A click puts one of it there, a click there takes one back, with Ctrl (or Shift) all of it. Enter does the deal.
## After it lies a slip there, until the next thing comes onto the table.
## It decides nothing: prices, sums and the reason why not come with the view.

const STEPS := [1, 10, 100]
const GRID := 9             # so many things as pictures, more are a list

var s
var p
var k
var _was := {}              # what lay on the table last
var slip := {}              # what the last deal was: {"get": [...], "give": [...], "due", "pay", "name"}
var _slip_seen := false
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)


func it() -> Dictionary:
	return s.look.dict(s.me, "trade")


func is_open() -> bool:
	return not it().is_empty()


func top() -> float:
	return 418.0


func shut() -> void:
	s.wish({"do": "trade", "how": "close"})


func is_friend() -> bool:
	return it().get("friend") == true


## The one thing that Enter does here. True if there was something.
func enter() -> bool:
	if s.look.text(it(), "why") != "":
		return false
	if is_friend():
		s.wish({"do": "trade", "how": "no" if it().get("yes") == true else "yes"})
	else:
		s.wish({"do": "trade", "how": "deal"})
	return true


## What lies in the middle: [[id, thing, how many, what it costs all together], ...] for each side, money among it.
func _middle() -> Array:
	var look = s.look
	var t := it()
	var out := [[], []]
	if is_friend():
		var theirs: Dictionary = look.dict(t, "theirs")
		var gives: Dictionary = look.dict(theirs, "give")
		for thing in gives:
			out[0].append(["their." + str(thing), str(thing), int(look.num(gives, thing)), 0])
		for kind in ["rub", "usd"]:
			if look.num(theirs, kind) > 0:
				out[0].append(["their." + kind, kind, int(look.num(theirs, kind)), 0])
	for side in 2:
		if side == 0 and is_friend():
			continue
		for g in look.list(t, ["goods", "mine"][side]):
			if g is Dictionary and look.num(g, "on") > 0:
				var on := int(look.num(g, "on"))
				out[side].append(["back.%s.%s" % [["want", "give"][side], look.text(g, "thing")], look.text(g, "thing"), on * int(look.num(g, "lot", 1)), int(look.num(look.dict(g, "price"), look.text(t, "pay"))) * on])
	if is_friend():
		for kind in ["rub", "usd"]:
			if look.num(t, kind) > 0:
				out[1].append(["mymoney." + kind, kind, int(look.num(t, kind)), 0])
	return out


## The deal is done: from what lay there a moment ago comes the slip.
func dealt() -> void:
	if not _was.is_empty():
		slip = _was
		_slip_seen = false
		_last = []


func show(fresh: bool) -> void:
	var look = s.look
	if not is_open():
		p.close()
		_last = []
		slip = {}
		_was = {}
		return
	var t := it()
	var watcher := _watcher()
	var now := [t, p.hovered, look.dict(s.me, "money").get("rub"), look.dict(s.me, "money").get("usd"), watcher, slip]
	if not fresh and now == _last:
		return
	var middle := _middle()
	var empty: bool = middle[0].is_empty() and middle[1].is_empty()
	if not empty:
		if not is_friend():
			_was = {"get": middle[0], "give": middle[1], "due": int(look.num(t, "due")), "pay": look.text(t, "pay"), "name": look.tame(t.get("name"), 40)}
		if _slip_seen:
			slip = {}
			_slip_seen = false
	now[5] = slip
	_last = now.duplicate(true)
	k.begin(p)
	k.wood(top())
	_people(t, watcher)
	if is_friend():
		_money(t)
	else:
		_theirs(t)
	_mine(t)
	k.label("trade.get", 745, 434, [[look.say("trade.get_head"), true]], {"middle": true, "turn": 0.6})
	k.label("trade.give", 1225, 434, [[look.say("trade.you_give"), true]], {"middle": true, "turn": 0.6})
	if empty and not slip.is_empty():
		_slip_seen = true
		_slip()
	else:
		_lay("m0", middle[0], Rect2(500, 486, 470, 236))
		_lay("m1", middle[1], Rect2(985, 486, 470, 236))
		if empty and not is_friend():
			k.turn(-0.4, 1020, 645)
			k.paper(620, 570, 800, 152)
			k.text("trade.none", 640, 598, 760, 56, look.say("trade.none"), 32.0, {"bold": true, "a": "center"})
			k.text("trade.how", 640, 656, 760, 32, look.say("trade.how"), 20.0, {"a": "center"})
			k.turn(0)
		else:
			_deal(t, middle)
	k.foot("foot", [[look.say("kit.left"), look.say("trade.puts")], [look.say("trade.ctrl"), look.say("trade.all")], [look.say("keys.esc"), look.say("trade.close"), "shut"]], _over())
	p.done()


## Whoever of one's people stands near and trusts one least.
func _watcher() -> Dictionary:
	var best := {}
	for m in s.men():
		var trust: Dictionary = s.look.dict(m, "trust")
		if trust.is_empty() or s.look.text(m, "is") in ["down", "dead"] or s.look.place(m.get("at")).distance_to(s.look.place(s.me.get("at"))) > 15.0:
			continue
		if best.is_empty() or s.look.num(trust, "is") < s.look.num(best.trust, "is"):
			best = {"id": m.id, "name": s.look.tame(m.get("name"), 40), "trust": trust}
	return best


func _people(t: Dictionary, watcher: Dictionary) -> void:
	var look = s.look
	var x: float = k.beside(56)
	k.turn(-1.3, x + 222, 275)
	k.card(x, 150, 444, 250)
	k.photo(s.photo_of(look.text(t, "with")), x + 20, 172, 172, 206, {"turn": -2.0})
	k.text("trade.title", x + 212, 168, 216, 40, look.tame(t.get("name"), 40), 28.0, {"bold": true})
	if is_friend():
		k.text("trade.line", x + 212, 212, 216, 168, look.say("trade.friend"), 20.0, {"lines": 6})
	else:
		if look.text(t, "line") != "":
			k.text("trade.line", x + 212, 208, 216, 128, "“%s”" % look.tame(t.get("line"), 120), 20.0, {"lines": 4})
		k.text("trade.takes", x + 212, 344, 216, 30, look.say("trade.only", {"money": _kinds(look.list(t, "takes"))}), 20.0)
	k.turn(0)
	if watcher.is_empty():
		return
	var doubts: bool = look.text(watcher.trust, "band") in ["low", "gone"]
	k.turn(1.3, 1640, 275)
	k.card(1418, 150, 444, 250)
	k.text("watch.name", 1442, 168, 210, 40, look.say("trade.watches", {"name": watcher.name}), 24.0, {"bold": true})
	k.text("watch.trust", 1442, 212, 210, 56, look.say("squad.band." + look.text(watcher.trust, "band")), 20.0, {"bold": doubts, "lines": 2, "c": look.RED_INK if doubts else look.ON_PAPER})
	k.dots(1442, 284, s.bag.five(look.num(watcher.trust, "is")), 8.0, 22.0)
	k.photo(s.photo_of(watcher.id), 1672, 172, 168, 206, {"turn": 2.0})
	k.turn(0)


func _kinds(list: Array) -> String:
	return look_and(list.filter(func(q): return str(q) in ["rub", "usd"]).map(func(q): return s.look.say("trade.kinds." + str(q))))


## "a, b and c"
func look_and(list: Array) -> String:
	if list.size() < 2:
		return "" if list.is_empty() else str(list[0])
	return s.look.say("trade.and", {"a": ", ".join(list.slice(0, -1)), "b": str(list[-1])})


## Things on a piece of cloth or on the table, each [id, thing, name, [price...], can]. As pictures while there are few and
## the window is large enough to read what stands below them, or else as a list.
func _things(what: String, list: Array, place: Rect2, across: int, pictures: int, c: Color) -> void:
	if list.is_empty():
		return
	if list.size() <= pictures and k.u > 0.62 and s.larger() < 1.3:
		var pitch := Vector2(place.size.x / across, minf(160.0, place.size.y / ceili(list.size() / float(across))))
		for i in list.size():
			var q: Array = list[i]
			var x := place.position.x + pitch.x * (i % across + 0.5)
			var y := place.position.y + pitch.y * floori(i / float(across))
			var size := minf(pitch.y - 62.0, pitch.x * 0.68)
			k.thing(q[1], x, y + size * 0.5, size, {"high": size, "off": not q[4], "lit": q[4] and p.hovered == q[0]})
			k.small_label(what + str(i), x, y + size + 2, q[2], q[3], pitch.x - 6, {"on": q[4]})
			k.spot(q[0], x - pitch.x / 2.0 + 2, y, pitch.x - 4, pitch.y - 4)
		return
	var most := maxi(1, floori(place.size.y / maxf(26.0, 19.0 / k.u)))
	var columns := 1 if list.size() <= most else 2
	var per := maxi(1, ceili(list.size() / float(columns)))
	var high := minf(46.0, place.size.y / per)
	var wide: float = place.size.x / columns
	for i in list.size():
		var q: Array = list[i]
		var x := place.position.x + wide * floori(i / float(per))
		var y := place.position.y + high * (i % per)
		if q[4] and p.hovered == q[0]:
			k.patch(x, y, wide - 8, high, Color(1, 1, 1, 0.1))
		k.thing(q[1], x + high * 0.55, y + high / 2.0, high * 0.9, {"high": high * 0.86, "off": not q[4]})
		var price: String = " ".join(q[3].map(func(z): return z[0]))
		var pw: float = minf(k.wide(price, k.px(20.0, high), {"bold": true}) + 8, wide * 0.5)
		var ink := c if q[4] else Color(c, 0.62)
		k.text(what + str(i), x + high * 1.2, y, wide - high * 1.2 - pw - 16, high, q[2], 20.0, {"c": ink})
		k.text(what + str(i) + ".more", x + wide - pw - 10, y, pw, high, price, 20.0, {"bold": true, "a": "right", "c": ink})
		k.rule(x, y + high, wide - 8, Color(c, 0.25))
		k.spot(q[0], x, y, wide - 8, high)


func _theirs(t: Dictionary) -> void:
	var look = s.look
	k.ground("cloth_red", k.west(), 450, 466 - k.west(), 640, {"size": 640.0, "slack": 4.0, "low": 0.8})
	k.label("trade.goods", 46, 470, [[look.say("trade.goods"), true], [look.say("trade.for", {"money": look.say("trade.kinds." + look.text(t, "pay", "rub"))}), false]], {"turn": -1.0, "most": 400.0})
	var list := []
	for g in look.list(t, "goods"):
		if g is Dictionary:
			var left := int(look.num(g, "left") - look.num(g, "on"))
			var lot := int(look.num(g, "lot", 1))
			var price: Dictionary = look.dict(g, "price")
			var more := [[look.say("trade.all_taken" if look.num(g, "on") > 0 else "trade.gone"), false]]
			if left > 0:
				more = [[_price(price, t), true]]
			var name_: String = look.thing_name(look.text(g, "thing")) + (", %d" % lot if lot > 1 and left > 0 else "")		# so many for that price
			list.append(["want." + look.text(g, "thing"), look.text(g, "thing"), name_, more, left > 0])
	var takes: Array = look.list(t, "takes").filter(func(q): return str(q) in ["rub", "usd"])
	_things("goods.", list, Rect2(20, 516, 426, 490 if takes.size() < 2 else 430), 3, GRID, look.ON_CLOTH)
	if takes.size() > 1:
		for i in takes.size():
			var x := 60.0 + i * 170
			var w: float = k.label("pay.%s" % takes[i], x, 968, [[look.say("trade.kinds." + str(takes[i])), true]], {"spot": "pay." + str(takes[i])})
			if str(takes[i]) == look.text(t, "pay"):
				k.ring(x - 10, 960, w + 20, 50)


## In the money that is on the table now. What it costs only in the other kind says that one.
func _price(price: Dictionary, t: Dictionary) -> String:
	var pay: String = s.look.text(t, "pay")
	for kind in [pay, "rub", "usd"]:
		if price.has(kind):
			return s.purse.said(kind, int(s.look.num(price, kind)))
	return ""


func _mine(t: Dictionary) -> void:
	var look = s.look
	k.pouch(1472, 457, k.east() - 1472, 634, {"seam": false, "size": 640.0, "slack": 4.0})
	k.seam(1481, 464, maxf(100.0, k.east() - 1481 + 20), 640)
	k.label("trade.yours", 1500, 470, [[look.say("trade.yours"), true]], {"turn": 0.6})
	var list := []
	for g in look.list(t, "mine"):
		if not g is Dictionary:
			continue
		var lot := int(look.num(g, "lot", 1))
		var left := int(look.num(g, "count") - look.num(g, "on") * lot)
		var sells: bool = is_friend() or not look.dict(g, "price").is_empty()
		var more := []
		if not sells:
			more = [[look.say("trade.no_use"), false]]
		elif not is_friend():
			more = [[_price(look.dict(g, "price"), t), true]]
			if lot > 1:
				more.append([look.say("trade.lot", {"n": lot}), false])
			elif left > 1:
				more.append([look.say("trade.each"), false])
		var name_: String = look.thing_name(look.text(g, "thing"))
		list.append(["give." + look.text(g, "thing"), look.text(g, "thing"), name_ + (", %d" % left if left > 1 else ""), more, sells and left >= lot])
	if list.is_empty():
		k.text("mine.none", 1500, 520, 380, 34, look.say("trade.empty"), 20.0, {"c": look.LESS_ON_CLOTH})
	_things("mine.", list, Rect2(1488, 516, 420, 464), 3, GRID, look.ON_CLOTH)
	var money: Dictionary = look.dict(s.me, "money")
	var said := []
	var takes: Array = ["rub", "usd"] if is_friend() else look.list(t, "takes")
	for kind in ["rub", "usd"]:
		if kind in takes:
			said.append([s.purse.said(kind, int(look.num(money, kind))), true, look.ON_CLOTH])
	for kind in ["rub", "usd"]:
		if not kind in takes and look.num(money, kind) > 0:
			said.append([look.say("trade.not_taken", {"n": s.purse.said(kind, int(look.num(money, kind)))}), false, look.LESS_ON_CLOTH])
	k.parts("trade.money", 1500, 982, 34, said, 20.0, {"edge": true, "most": 400.0})


func _lay(what: String, list: Array, place: Rect2) -> void:
	var out := []
	for q in list:
		var money: bool = q[1] in ["rub", "usd"]
		var name_: String = s.purse.said(q[1], q[2]) if money else s.look.thing_name(q[1]) + (", %d" % q[2] if q[2] > 1 else "")
		out.append([q[0], q[1], name_, [[s.purse.said(s.look.text(it(), "pay"), q[3]), true]] if q[3] > 0 else [], true])
	var few := out.size() <= 3
	if few and k.u > 0.62 and not out.is_empty():		# large, in the middle of their side
		place.position.x += (3 - out.size()) * place.size.x / 6.0
		place.size.x *= out.size() / 3.0
	_things(what + ".", out, place, clampi(out.size(), 1, 3), 3, s.look.ON_CLOTH)


## What it comes to, and the word to say.
func _deal(t: Dictionary, middle: Array) -> void:
	var look = s.look
	var why: String = look.text(t, "why")
	k.turn(-0.4, 975, 870)
	k.paper(590, 742, 770, 262)
	if is_friend():
		var theirs: Dictionary = look.dict(t, "theirs")
		var agreed: bool = t.get("yes") == true
		var called: String = look.tame(t.get("name"), 40)
		var said: String = look.say("trade.waits", {"name": called}) if theirs.is_empty() else look.say("trade.they_agree" if theirs.get("yes") == true else "trade.they_think", {"name": called})
		k.text("trade.state", 620, 762, 710, 46, said, 28.0, {"bold": true, "a": "center"})
		k.text("trade.why", 620, 812, 710, 64, look.tame(why, 120) if why != "" and not theirs.is_empty() else look.say("trade.you_agreed" if agreed else "trade.any_change"), 20.0, {"a": "center", "lines": 2})
		_word(look.say("trade.agreed" if agreed else "trade.agree"), why == "")
		k.turn(0)
		return
	var pay: String = look.text(t, "pay")
	var due := int(look.num(t, "due"))
	var gives: Array = middle[1].map(_phrase)
	var gets: Array = middle[0].map(_phrase)
	if due > 0:
		gives.push_front(s.purse.said(pay, due))
	elif due < 0:
		gets.push_front(s.purse.said(pay, -due))
	k.text("trade.sum", 612, 752, 726, 38, look_and(gives) if not gives.is_empty() else look.say("kit.nothing"), 26.0, {"bold": true, "a": "center"})
	k.text("trade.sum2", 612, 788, 726, 38, look.say("trade.for", {"money": look_and(gets) if not gets.is_empty() else look.say("kit.nothing")}), 26.0, {"bold": true, "a": "center"})
	var have := int(look.num(look.dict(s.me, "money"), pay))
	k.row("trade.have", 622, 832, 330, look.say("trade.have"), s.purse.said(pay, have))
	k.row("trade.left", 996, 832, 330, look.say("trade.stays"), s.purse.said(pay, have - due), {"c": look.RED_INK if have < due else look.ON_PAPER})
	if why != "":
		k.text("trade.why", 622, 872, 704, 34, look.tame(why, 120), 22.0, {"bold": true, "a": "center", "c": look.RED_INK})
	_word(look.say("trade.deal"), why == "")
	k.turn(0)


func _word(said: String, on: bool) -> void:
	var n: int = k.px(32.0, 46.0)
	var w: float = k.wide(said, n, {"bold": true}) + (12.0 + k.wide(s.look.say("kit.enter"), k.px(20.0, 40.0), {"bold": true}) if on else 0.0)
	k.enter("go", 975 - w / 2.0, 928, said, {"on": on})


func _phrase(q: Array) -> String:
	var name_: String = s.look.thing_name(q[1]).to_lower()
	return name_ if q[2] < 2 else "%d × %s" % [q[2], name_]


## Money to a friend: a click adds, a right click takes back.
func _money(t: Dictionary) -> void:
	var look = s.look
	k.turn(-0.5, 240, 640)
	k.paper(36, 470, 410, 330)
	k.text("money.head", 60, 484, 360, 34, look.say("trade.your_money"), 22.0, {"bold": true})
	for i in 2:
		var kind: String = ["rub", "usd"][i]
		var y := 530.0 + i * 92
		k.text("money." + kind, 60, y, 360, 34, s.purse.said(kind, int(look.num(t, kind))), 24.0, {"bold": true})
		for j in 3:
			k.label("money.%s.%d" % [kind, STEPS[j]], 60 + j * 118, y + 40, [["+%d" % STEPS[j], true]], {"spot": "money.%s.%d" % [kind, STEPS[j]], "most": 110.0})
	k.text("money.how", 60, 718, 360, 64, look.say("trade.money_how"), 18.0, {"lines": 2})
	k.turn(0)


## Written by hand: what was dealt.
func _slip() -> void:
	var look = s.look
	k.turn(-2.0, 1000, 730)
	k.paper(740, 480, 520, 510, {"dark": 1.04})
	var y := 500.0
	var lines := []
	for part in ["get", "give"]:
		for q in slip[part]:
			lines.append([("" if part == "get" else "– ") + (_phrase(q) if q[2] > 1 else s.look.thing_name(q[1])), str(q[3]) if q[3] > 0 else ""])
	if lines.size() > 7:
		lines = lines.slice(0, 6) + [[look.say("trade.and_more", {"n": lines.size() - 6}), ""]]
	for i in lines.size():
		k.text("slip.%d" % i, 780, y, 330, 42, lines[i][0], 28.0, {"hand": true, "c": look.PENCIL})
		k.text("slip.%d.n" % i, 1110, y, 110, 42, lines[i][1], 28.0, {"hand": true, "c": look.PENCIL, "a": "right"})
		k.rule(780, y + 44, 440)
		y += 48
	var due: int = slip.due
	if due != 0:
		k.text("slip.paid", 780, 852, 200, 44, look.say("trade.paid" if due > 0 else "trade.got"), 30.0, {"hand": true, "c": look.PENCIL})
		k.text("slip.much", 980, 852, 240, 44, s.purse.said(slip.pay, absi(due)), 26.0, {"bold": true, "c": look.PENCIL, "a": "right"})
	k.text("slip.end", 780, 912, 220, 44, look.say("trade.slip_end"), 26.0, {"hand": true, "c": look.PENCIL})
	k.text("slip.name", 1000, 902, 220, 54, slip.name, 34.0, {"hand": true, "c": look.PENCIL, "a": "right"})
	k.turn(0)


## What lies under the pointer.
func _over() -> Array:
	var id: String = p.hovered
	var thing := id.get_slice(".", 2 if id.begins_with("back.") else 1)
	if not id.get_slice(".", 0) in ["want", "give", "back", "their"] or thing in ["rub", "usd", ""]:
		return []
	return [[s.look.thing_name(thing), true], [s.look.thing_hint(thing), false]]


func _on(list: String, thing: String) -> Dictionary:
	for g in s.look.list(it(), list):
		if g is Dictionary and s.look.text(g, "thing") == thing:
			return g
	return {}


## One more or one less of it on the counter, or all.
func change(what: String, thing: String, more: bool, all := false) -> void:
	var g := _on("goods" if what == "want" else "mine", thing)
	if g.is_empty():
		return
	var on := int(s.look.num(g, "on"))
	s.wish({"do": "trade", "how": what, "target": thing, "n": (99 if more else 0) if all else maxi(0, on + (1 if more else -1))})


func _pressed(id: String, button: int) -> void:
	if button != MOUSE_BUTTON_LEFT and button != MOUSE_BUTTON_RIGHT:
		return
	var left := button == MOUSE_BUTTON_LEFT
	var all := Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL)
	match id.get_slice(".", 0):
		"shut":
			shut()
		"go":
			enter()
		"pay":
			s.wish({"do": "trade", "how": "pay", "to": id.get_slice(".", 1)})
		"want", "give":
			change(id.get_slice(".", 0), id.get_slice(".", 1), true, all)
		"back":
			change(id.get_slice(".", 1), id.get_slice(".", 2), false, all)
		"mymoney":
			s.wish({"do": "trade", "how": "money", "target": id.get_slice(".", 1), "to": "0"})
		"money":
			var kind := id.get_slice(".", 1)
			var much := int(s.look.num(it(), kind)) + int(id.get_slice(".", 2)) * (1 if left else -1)
			s.wish({"do": "trade", "how": "money", "target": kind, "to": str(maxi(0, much))})
