extends RefCounted
## Buying, selling, and trading between players. Static, and `w` is the world.
## Somebody who trades is named in the scene: "traders": {who: which of data/traders.json}. Each has goods in lots, a price for
## each kind of money they take, and says what they pay for one's own things. A thing without a price in a kind can't be had for
## it: nothing here ever turns one kind into the other.
## `h.trade` is {} or what this player has on the counter:
##   {"with": who, "want": {thing: lots}, "give": {thing: lots}, "pay": kind}                        at somebody who trades
##   {"with": player, "give": {thing: how many}, "rub": n, "usd": n, "yes": false}                   with a friend
## Wishes: {"do": "trade", "how": "open", "target"}, "close",
##   "want" | "give" with `target` (a thing) and `n` (how many there shall be), "pay" with `to` (a kind),
##   "money" with `target` (a kind) and `to` (so much, as text), "deal", "yes" | "no"
## A deal is done at once and as a whole, or not at all. `w.s.stock` has what is left: {who: {"left": {thing: lots}, "due": {thing: time}, "rub", "usd"}}

const NEAR := 3.5
const MOST := 99


static func traders(w) -> Dictionary:
	return w.scene.get("traders", {})


static func data(w, id: String) -> Dictionary:
	return w.lib.json("data/traders").get(traders(w).get(id, ""), {})


## Whether they stand there and can do business.
static func is_open(w, id: String) -> bool:
	if not traders(w).has(id) or data(w, id).is_empty():
		return false
	for g in w.guests:
		if g.has_method("shown"):
			var e: Dictionary = g.shown(w, id)
			if not e.is_empty():
				return not e.get("state", "") in ["dead", "down"]
	return false


## Who trades and is in reach of this player. "" for nobody.
static func near(w, h: Dictionary) -> String:
	for id in traders(w):
		if is_open(w, id) and w.body.where(id).distance_to(h.at) < NEAR - 0.5 and w.body.sees(h.at, w.body.where(id)):
			return id
	return ""


static func stock(w, id: String) -> Dictionary:
	if not w.s.stock.has(id):
		var d := data(w, id)
		var one := {"left": {}, "due": {}, "rub": int(d.purse.get("rub", 0)), "usd": int(d.purse.get("usd", 0))}
		for g in d.goods:
			one.left[g.thing] = int(g.most)
			one.due[g.thing] = 0.0
		w.s.stock[id] = one
	return w.s.stock[id]


static func is_with_friend(w, h: Dictionary) -> bool:
	return not h.trade.is_empty() and w.s.heroes.has(h.trade.with)


## The other one, once both have said that they want to.
static func _other(w, h: Dictionary) -> Dictionary:
	if not is_with_friend(w, h):
		return {}
	var o: Dictionary = w.s.heroes[h.trade.with]
	return o if o.trade.get("with", "") == h.id else {}


## A camp that is on edge sells nothing to those it is afraid of.
static func shut_to(w, h: Dictionary, id: String) -> String:
	for g in w.guests:
		if g.get("camps") != null and g.camps.home_of(id) != "" and g.camps.why_shut(g.camps.home_of(id), h.id) != "":
			return "They don't trade with you like this"
	return ""


## In every tick: goods come back, and whoever walks away has left the counter.
static func tick(w) -> void:
	for h in w.s.heroes.values():
		if not h.trade.is_empty() and not _can_stay(w, h):
			close(w, h)
	if w.turn % 20 != 0:
		return
	for id in w.s.stock:
		var now: Dictionary = w.s.stock[id]
		for g in data(w, id).get("goods", []):
			if now.left.get(g.thing, 0) < int(g.most) and w.time >= float(now.due[g.thing]):
				now.left[g.thing] += 1
				now.due[g.thing] = w.time + float(g.back)


static func _can_stay(w, h: Dictionary) -> bool:
	if h.state != "up" or h.get("car", "") != "":
		return false
	if is_with_friend(w, h):
		var o: Dictionary = w.s.heroes[h.trade.with]
		return o.state == "up" and o.at.distance_to(h.at) < NEAR
	return is_open(w, h.trade.with) and shut_to(w, h, h.trade.with) == "" and w.body.where(h.trade.with).distance_to(h.at) < NEAR


static func close(w, h: Dictionary) -> void:
	var o := _other(w, h)
	h.trade = {}
	if not o.is_empty():
		o.trade = {}
		w.tell(o.id, {"kind": "no", "text": "%s has stopped trading" % h.name})


static func open(w, h: Dictionary, id: String) -> String:
	if h.state != "up" or h.get("car", "") != "":
		return "Not now"
	if h.trade.get("with", "") == id:
		return ""
	if w.s.heroes.has(id) and id != h.id:
		var o: Dictionary = w.s.heroes[id]
		if o.state != "up" or o.at.distance_to(h.at) >= NEAR:
			return "Go closer to trade"
		if is_with_friend(w, o) and o.trade.with != h.id and not _other(w, o).is_empty():
			return "They are trading with somebody else"
		close(w, h)
		h.trade = {"with": id, "give": {}, "rub": 0, "usd": 0, "yes": false}
		return ""
	if not is_open(w, id):
		return "Nobody trades there"
	if w.body.where(id).distance_to(h.at) >= NEAR:
		return "Go closer to trade"
	if shut_to(w, h, id) != "":
		return shut_to(w, h, id)
	close(w, h)
	stock(w, id)
	h.trade = {"with": id, "want": {}, "give": {}, "pay": takes(w, id)[0]}
	return ""


## The kinds of money for which there is anything to have here. Usually one.
static func takes(w, id: String) -> Array:
	var d := data(w, id)
	return w.purse.KINDS.filter(func(k): return d.goods.any(func(g): return g.price.has(k)))


## Those who asked this player, for the offers in the view.
static func asked(w, h: Dictionary) -> Array:
	return w.s.heroes.values().filter(func(o): return o.id != h.id and o.trade.get("with", "") == h.id and h.trade.get("with", "") != o.id and h.state == "up").map(func(o): return {"id": "trade." + o.id, "label": "Trade with %s" % o.name})


# ---------------------------------------------------------------- what somebody has

## What they could put on the counter: {thing: how many}. What is in the hand stays there, and so does what the way on needs.
static func has(w, h: Dictionary) -> Dictionary:
	var out := {}
	for list in w.things._all(h):
		for b in list:
			if not b.is_empty() and b.count > 0 and not w.boots._stays(w, b.thing) and not w.purse.is_money(b.thing):
				out[b.thing] = int(out.get(b.thing, 0)) + int(b.count)
	return out


static func _good(w, id: String, thing: String) -> Dictionary:
	for g in data(w, id).goods:
		if g.thing == thing:
			return g
	return {}


static func _bought(w, id: String, thing: String) -> Dictionary:
	for g in data(w, id).buys:
		if g.thing == thing:
			return g
	return {}


## What they want for all of it, and what they'd give for one's own, in the money that was chosen.
static func sums(w, h: Dictionary) -> Dictionary:
	var t: Dictionary = h.trade
	var cost := 0
	var worth := 0
	for thing in t.want:
		cost += int(_good(w, t.with, thing).price[t.pay]) * int(t.want[thing])
	for thing in t.give:
		worth += int(_bought(w, t.with, thing).price[t.pay]) * int(t.give[thing])
	return {"cost": cost, "worth": worth, "due": cost - worth}


## Why it can't be done as it lies there. "" if it can.
static func why_not(w, h: Dictionary) -> String:
	var t: Dictionary = h.trade
	if is_with_friend(w, h):
		var o := _other(w, h)
		if o.is_empty():
			return "%s hasn't answered yet" % w.s.heroes[t.with].name
		var all := [t, o.trade]
		if all.all(func(x): return x.give.is_empty() and x.rub == 0 and x.usd == 0):
			return "Nothing is on the table"
		return ""
	if t.want.is_empty() and t.give.is_empty():
		return "Nothing is on the counter"
	var due: int = sums(w, h).due
	if due > int(h.purse[t.pay]):
		return "You are short of money"
	if -due > int(stock(w, t.with)[t.pay]):
		return "They can't pay that much"
	return "" if not _after(w, h, _lots(w, t.with, t.give, true), _pieces(w, t)).is_empty() else "You have no room for it"


static func _lots(w, id: String, things: Dictionary, bought: bool) -> Dictionary:
	var out := {}
	for thing in things:
		out[thing] = int((_bought(w, id, thing) if bought else _good(w, id, thing)).get("lot", 1)) * int(things[thing])
	return out


static func _pieces(w, t: Dictionary) -> Array:
	var lots := _lots(w, t.with, t.want, false)
	return lots.keys().map(func(thing): return {"thing": thing, "count": lots[thing]})


## The bag, backpack and pouches as they'd be without `out` ({thing: how many}) and with `comes` ([{thing, count, rounds}]).
## {} if it doesn't fit. Changes nothing. "went" has what was taken out, piece by piece, so that rounds stay in a gun.
static func _after(w, h: Dictionary, out: Dictionary, comes: Array) -> Dictionary:
	var lists: Array = w.things._all(h).map(func(l): return l.duplicate(true))
	var went := []
	for thing in out:
		var left: int = out[thing]
		for list in lists:
			for n in list.size():
				if left > 0 and list[n].get("thing", "") == thing and list[n].count > 0:
					var now := mini(left, list[n].count)
					var one: Dictionary = list[n].duplicate()
					one.count = now
					went.append(one)
					left -= now
					list[n].count -= now
					if list[n].count == 0:
						if w.pack._is_heavy(w, thing):
							for k in list.size():
								if list[k].get("thing", "") == thing:
									list[k] = {}
						list[n] = {}
		if left > 0:
			return {}
	var worn := []
	var pouches: bool = lists.size() > w.things._lists(h).size()
	for one in comes:
		if one.count == 1 and (w.pack.places_of(w, one.thing) > 0 or w.vest.pouches_of(w, one.thing) > 0):
			worn.append(one.thing)			# those are worn, or lie beside them if they have a better one
			continue
		var left: int = one.count
		for i in lists.size():
			if i > 0 or not pouches or w.vest.is_ammo(w, one.thing):
				left = w.things.put(w, lists[i], one.thing, left, one.get("rounds", int(w.weapons[one.thing].get("starts", 0)) if w.weapons.has(one.thing) else -1))
		if left > 0:
			return {}
	return {"lists": lists, "went": went, "worn": worn}


static func _take_over(w, h: Dictionary, now: Dictionary) -> void:
	var lists: Array = w.things._all(h)
	for i in lists.size():
		lists[i].assign(now.lists[i])
	for thing in now.worn:
		w.things._found(w, h, thing, 1)
	w.boots._look(w, h)


# ---------------------------------------------------------------- wishes

static func wish(w, h: Dictionary, what: Dictionary) -> String:
	var how := str(what.get("how", ""))
	if how == "open":
		return open(w, h, str(what.get("target", "")))
	if h.trade.is_empty():
		return "" if how == "close" else "You aren't trading"
	var t: Dictionary = h.trade
	var friend := is_with_friend(w, h)
	var thing := str(what.get("target", ""))
	var n := clampi(int(what.get("n", 0)), 0, MOST)
	match how:
		"close":
			close(w, h)
			return ""
		"give":
			var most: int = has(w, h).get(thing, 0)
			if not friend:
				var b := _bought(w, t.with, thing)
				if not b.get("price", {}).has(t.pay):
					return "Nobody wants that here"
				most = floori(most / float(b.get("lot", 1)))
			_lay(t.give, thing, mini(n, most))
		"want":
			if friend or not _good(w, t.with, thing).get("price", {}).has(t.pay):
				return "That isn't for sale"
			_lay(t.want, thing, mini(n, stock(w, t.with).left[thing]))
		"pay":
			var kind := str(what.get("to", ""))
			if friend or kind not in takes(w, t.with):
				return "They don't take that"
			t.pay = kind
			for x in t.want.keys():		# what has no price in that kind goes back
				if not _good(w, t.with, x).price.has(kind):
					t.want.erase(x)
			for x in t.give.keys():
				if not _bought(w, t.with, x).price.has(kind):
					t.give.erase(x)
		"money":
			if not friend or thing not in w.purse.KINDS or not str(what.get("to", "")).is_valid_int():
				return "That doesn't work"
			t[thing] = clampi(int(str(what.to).left(9)), 0, int(h.purse[thing]))
		"deal":
			return "That doesn't work" if friend else _deal(w, h)
		"yes", "no":
			if not friend:
				return "That doesn't work"
			var no := why_not(w, h) if how == "yes" else ""
			t.yes = how == "yes" and no == ""
			var o := _other(w, h)
			return _swap(w, h, o) if t.yes and o.trade.yes else no
		_:
			return "That doesn't work"
	if friend:		# whatever changes, both look at it again
		t.yes = false
		if not _other(w, h).is_empty():
			_other(w, h).trade.yes = false
	return ""


static func _lay(list: Dictionary, thing: String, n: int) -> void:
	if n > 0:
		list[thing] = n
	else:
		list.erase(thing)


static func _deal(w, h: Dictionary) -> String:
	var t: Dictionary = h.trade
	var now := stock(w, t.with)
	# since it was put there, somebody else can have bought it, and one can have used up one's own
	for thing in t.want.keys():
		if t.want[thing] > now.left[thing]:
			_lay(t.want, thing, now.left[thing])
			return "Somebody else was quicker"
	var mine := has(w, h)
	var gives := _lots(w, t.with, t.give, true)
	for thing in gives:
		if gives[thing] > mine.get(thing, 0):
			t.give.erase(thing)
			return "You don't have that any more"
	var no := why_not(w, h)
	if no != "":
		return no
	var after := _after(w, h, gives, _pieces(w, t))
	var due: int = sums(w, h).due
	var from: String = data(w, t.with).name
	if due != 0 and not w.money(h, t.pay, -due, "bought" if due > 0 else "sold", from):
		return "You are short of money"
	now[t.pay] = clampi(now[t.pay] + due, 0, w.purse.RICHEST)
	for thing in t.want:
		if now.left[thing] == int(_good(w, t.with, thing).most):
			now.due[thing] = w.time + float(_good(w, t.with, thing).back)
		now.left[thing] -= t.want[thing]
	_take_over(w, h, after)
	t.want = {}
	t.give = {}
	w.tell(h.id, {"kind": "dealt", "with": t.with})
	return ""


static func _swap(w, a: Dictionary, b: Dictionary) -> String:
	var no := ""
	for h in [a, b]:
		var mine := has(w, h)
		if h.trade.give.keys().any(func(x): return h.trade.give[x] > mine.get(x, 0)) or not w.purse.holds(h.purse, h.trade):
			no = "%s doesn't have that any more" % h.name
	var out := []
	if no == "":
		var went := [_after(w, a, a.trade.give, []).went, _after(w, b, b.trade.give, []).went]
		out = [_after(w, a, a.trade.give, went[1]), _after(w, b, b.trade.give, went[0])]
		for i in 2:
			if out[i].is_empty():
				no = "%s has no room for it" % [a, b][i].name
	if no != "":
		a.trade.yes = false
		b.trade.yes = false
		w.tell(b.id, {"kind": "no", "text": no})
		return no
	for i in 2:
		_take_over(w, [a, b][i], out[i])
	for kind in w.purse.KINDS:
		var more := int(b.trade[kind]) - int(a.trade[kind])
		if more != 0:		# whoever pays goes first, so that nobody has it twice
			var pays: Dictionary = a if more < 0 else b
			var gets: Dictionary = b if more < 0 else a
			if w.money(pays, kind, -absi(more), "traded", gets.name if pays.name != "" else ""):
				w.money(gets, kind, absi(more), "traded", pays.name)
	for h in [a, b]:
		h.trade = {"with": h.trade.with, "give": {}, "rub": 0, "usd": 0, "yes": false}
		w.tell(h.id, {"kind": "dealt", "with": h.trade.with})
	return ""


# ---------------------------------------------------------------- for the view

static func seen(w, h: Dictionary):
	if h.trade.is_empty():
		return null
	var t: Dictionary = h.trade
	var mine := has(w, h)
	var out := {"with": t.with, "why": why_not(w, h), "friend": is_with_friend(w, h), "mine": []}
	if out.friend:
		var o := _other(w, h)
		out.name = w.s.heroes[t.with].name
		for thing in mine:
			out.mine.append({"thing": thing, "count": mine[thing], "lot": 1, "on": int(t.give.get(thing, 0))})
		out.rub = t.rub
		out.usd = t.usd
		out.yes = t.yes
		if not o.is_empty():
			out.theirs = {"give": o.trade.give.duplicate(), "rub": o.trade.rub, "usd": o.trade.usd, "yes": o.trade.yes}
		return out
	var d := data(w, t.with)
	var now := stock(w, t.with)
	out.name = d.name
	out.line = d.get("line", "")
	out.pay = t.pay
	out.takes = takes(w, t.with)
	out.has = {"rub": now.rub, "usd": now.usd}
	out.goods = []
	for g in d.goods:
		out.goods.append({"thing": g.thing, "lot": int(g.get("lot", 1)), "left": now.left[g.thing], "price": g.price.duplicate(), "on": int(t.want.get(g.thing, 0))})
	for thing in mine:
		var b := _bought(w, t.with, thing)
		out.mine.append({"thing": thing, "count": mine[thing], "lot": int(b.get("lot", 1)), "price": b.get("price", {}).duplicate(), "on": int(t.give.get(thing, 0))})
	out.merge(sums(w, h))
	return out


# ---------------------------------------------------------------- after loading

## What is left at those who trade, if it can be true. {} for anything else: then they begin with what they usually have.
static func whole(w, from) -> Dictionary:
	var out := {}
	if not from is Dictionary:
		return out
	for id in from:
		if not id is String or not traders(w).has(id) or not from[id] is Dictionary:
			continue
		var d := data(w, id)
		var x: Dictionary = from[id]
		if not x.get("left") is Dictionary or not x.get("due") is Dictionary or not ["rub", "usd"].all(func(k): return x.get(k) is int and x[k] >= 0 and x[k] <= w.purse.RICHEST):
			continue
		var one := {"left": {}, "due": {}, "rub": x.rub, "usd": x.usd}
		for g in d.goods:
			var n = x.left.get(g.thing)
			var due = x.due.get(g.thing)
			one.left[g.thing] = clampi(n, 0, int(g.most)) if n is int else int(g.most)
			one.due[g.thing] = float(due) if (due is float or due is int) and is_finite(due) else 0.0
		out[id] = one
	return out
