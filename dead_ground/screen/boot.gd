extends RefCounted
## The open boot of a car, beside the backpack and the pockets on the cloth (screen/bag.gd): `me.boot` in the view. A left click uses a thing, a right click brings it over to them,
## a right click on a pocket or the backpack puts one in here, and dragging works both ways. Everybody uses the same boot, so
## a thing can be gone in the same moment. Places are counted on from FROM, as in rules/boots.gd.
## The things of one of one's own people open here, too (`kit` in it, rules/gear.gd): what he wears in a row of its own, his
## pockets and pouches, his backpack. A left click has him use a thing, or changes what he wears for one's own; a right click
## hands it over. With his card in front it is his window that key B opens.

const FROM := 40
const FIRST := 5  # the first place that isn't worn

var s
var p
var k
var _was := ""
var _opened := false        # the bag was shut before this lay open, so it shuts with it
var _last := []
var _asked := ""
var _left := 0				# how many things the dead one had in the last view


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)
	p.let_go.connect(func(id: String, button: int, at: Vector2) -> void: s.pockets.let_go(id, button, at))


func id() -> String:
	return s.look.text(s.look.dict(s.me, "boot"), "id")


func kit() -> Dictionary:
	return s.look.dict(s.look.dict(s.me, "boot"), "kit")


func is_dead() -> bool:
	return s.look.dict(s.me, "boot").get("body") == true


## Whether the things of this one lie open. The living only: a dead one has no card.
func is_his(man: String) -> bool:
	return man != "" and id() == man and not kit().is_empty() and not is_dead()


## He comes over with his things.
func ask_for(man: String) -> void:
	_asked = man
	if s.look.text(s.man(man), "is") == "down":
		s.tell(s.look.say("gear.down"))
		return
	s.wish({"do": "boot", "how": "open", "target": man})


func is_open() -> bool:
	return s.look.text(s.look.dict(s.me, "boot"), "id") != "" and s.bag_shows()


func holds() -> Array:
	return s.look.list(s.look.dict(s.me, "boot"), "holds").slice(0, 54)


func count() -> int:
	return holds().filter(func(b) -> bool: return s.look.text(b, "thing") != "").size()


func shut() -> void:
	s.wish({"do": "boot", "how": "shut"})


## Before everything else in a refresh. Whoever opens a boot wants to see the backpack, too.
func look_after() -> void:
	# another one of them chosen while one's things lie open: that one's instead
	if not kit().is_empty() and not is_dead() and s.who_shows() != id() and s.who_shows() != s.my_id() and s.who_shows() != _asked and not s.man(s.who_shows()).is_empty():
		ask_for(s.who_shows())
	var now_: String = id() if is_open() else ""
	if now_ != _was:
		if now_ != "" and _was == "":
			_opened = not s.pack.open
		_was = now_
		if now_ != "":
			s.pack.open = s.pack.can_open()
		elif _opened:
			s.pack.open = false
	if id() == "":
		_asked = ""
	# whoever has taken the last thing from the dead is done here: the window goes, or it would keep every click from the ground
	var left := count() if is_dead() else 0
	if is_dead() and left == 0 and _left > 0 and farewell_at() < 0:
		shut()
	_left = left


func show(fresh: bool) -> void:
	if not is_open():
		p.close()
		_last = []
		return
	var is_: String = s.bag.mode()
	var now := [is_, s.me.get("boot"), p.hovered, s.asking, s.pockets.is_dragged(), s.look.dict(s.view, "at_hand"), s.men(), s.me.get("bag"), s.me.get("pack"), s.me.get("vest"), s.me.get("weapon")]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	k.begin(p)
	match is_:
		"boot": _boot()
		"kit": _kit()
		"dead": _dead()
		"store": _store()
	k.done()


## The boot of a car: a rubber mat in a painted rim.
func _boot() -> void:
	var look = s.look
	var all := holds()
	var free := all.size() - count()
	k.label("boot.name", 1322, 408, [[look.text(look.dict(s.me, "boot"), "name"), true], [look.say("kit.full" if free < 1 else "kit.free_one" if free == 1 else "kit.free", {"n": free}), false]], {"turn": -0.5, "most": 560.0})
	var rim := Color("d9a321") if look.text(look.dict(s.me, "boot"), "kind") == "post_van" else Color("7f8c8f")
	k.patch(1296, 452, 590, 560, Color(0, 0, 0, 0.35), 26.0)
	k.patch(1296, 448, 590, 558, rim.darkened(0.25), 24.0)
	k.patch(1296, 448, 590, 550, rim, 24.0)
	k.solid(1296, 448, 590, 558)
	k.patch(1316, 468, 550, 514, Color("0c1014"), 12.0)
	k.patch(1320, 472, 542, 506, Color("161b21"), 10.0)
	for i in 27:			# the ribs of the mat
		k.patch(1328 + i * 20, 474, 8, 502, Color(1, 1, 1, 0.022))
	var across := 4 if all.size() > 6 else 3
	var rows := maxi(2, ceili(all.size() / float(across)))
	var w := 530.0 / across
	var h := minf(166.0, 496.0 / rows)
	for i in all.size():
		var it: Dictionary = all[i] if all[i] is Dictionary else {}
		var spot := "boot.%d" % i
		s.pockets.lay(k, spot, 1326 + (i % across) * w, 476 + (i / across) * h, w, h, it, {"lit": p.hovered == spot and not it.is_empty()})


## The things of one of one's people: gun, carrier, pockets, backpack, and the paper for sharing out ammunition.
func _kit() -> void:
	var look = s.look
	var all := holds()
	var info := kit()
	var name_: String = look.text(look.dict(s.me, "boot"), "name")
	var get_ := func(n: int) -> Dictionary: return all[n] if n < all.size() and all[n] is Dictionary else {}
	# the gun
	var gun: Dictionary = get_.call(0)
	k.solid(50, 344, 500, 160)
	if gun.is_empty():
		k.label("gear.none", 80, 410, [[look.say("gear.no_gun"), true, look.RED_INK]], {"turn": -0.6})
	else:
		s.pockets.lay(k, "boot.0", 54, 348, 490, 130, gun, {"lit": p.hovered == "boot.0", "bare": true})
		var rounds := int(look.num(info, "rounds", -1))
		if rounds >= 0:
			k.label("gear.0", 300, 474, [[look.say("kit.no_rounds") if rounds == 0 else look.say("kit.in_it", {"n": rounds}), true, look.RED_INK if rounds == 0 else look.ON_LABEL]], {"turn": -2.0})
	k.spot("boot.0", 50, 344, 500, 160)
	# the carrier
	var bag := int(look.num(info, "bag"))
	var pack := int(look.num(info, "pack"))
	var first := FIRST + bag + pack
	var pouches := int(look.num(info, "vest"))
	k.solid(60, 540, 357, 400)
	if get_.call(1).is_empty():
		k.label("gear.1", 66, 560, [[look.say("vest.none"), true]], {"turn": -0.6})
		k.spot("boot.1", 60, 540, 357, 200)
	else:
		k.spot("boot.1", 60, 560, 357, 378)
		var plates: Array = look.list(info, "plates")
		s.vest.carrier(k, p, 60, 560, 0.92, range(2).map(func(i): return s.vest.how(plates[i] if i < plates.size() else -1)), range(pouches).map(func(i): return get_.call(first + i)), "boot.2", "boot.3", range(pouches).map(func(i): return "boot.%d" % (first + i)))
	# pockets
	var used := range(bag).filter(func(i): return not get_.call(FIRST + i).is_empty()).size()
	k.label("gear.bag", 474, 590, [[look.say("kit.his_pockets", {"name": name_}), true], [look.say("kit.n_free", {"n": bag - used}), false]], {"turn": -0.5, "most": 350.0})
	_cells(474, 642, 326, 130, FIRST, bag, maxi(bag, 1), {})
	# backpack
	var worn: Dictionary = get_.call(4)
	if worn.is_empty():
		k.label("gear.4", 474, 792, [[look.say("pack.none"), true]], {"turn": 0.4})
		k.spot("boot.4", 474, 792, 200, 40)
		k.solid(474, 792, 200, 40)
	else:
		var full := range(pack).filter(func(i): return not get_.call(FIRST + bag + i).is_empty()).size()
		k.label("gear.4", 474, 790, [[look.thing_name(look.text(worn, "thing")), true], [look.say("kit.n_free", {"n": pack - full}), false]], {"turn": 0.4, "most": 350.0})
		s.pockets.lay(k, "boot.4", 466, 838, 150, 170, worn, {"lit": p.hovered == "boot.4", "count": false})
		k.solid(466, 838, 150, 170)
		_cells(620, 838, 222, 166 if pack > 3 else 100, FIRST + bag, pack, 3, {"round": 16.0})
	# the paper
	var mine := {}
	for n in range(6) + range(6, 6 + s.pack.holds().size()):
		var it = s.pockets._at(n)
		if it is Dictionary and look.dict(look.things, look.text(it, "thing")).get("ammo") == true:
			mine[it.thing] = mine.get(it.thing, 0) + int(look.num(it, "count", 1))
	k.turn(0.8, 1757, 724)
	k.paper(1628, 560, 262, 330)
	k.text("share.title", 1650, 574, 220, 30, look.say("kit.share"), 20.0, {"bold": true})
	var y := 612.0
	for thing in mine:
		k.row("share." + thing, 1650, y, 218, look.thing_name(thing), str(mine[thing]))
		y += 36
	if mine.is_empty():
		k.text("share.none", 1650, y, 218, 60, look.say("kit.share_none"), 20.0, {"lines": 3})
	else:
		k.text("share.how", 1650, y + 10, 218, 78, look.say("kit.share_how"), 20.0, {"lines": 3})
		k.ring(1640, 818, 240, 54)
		k.parts("boot.share", 1660, 830, 30, [[look.say("kit.enter"), true], [look.say("kit.shares"), false]], 20.0, {"most": 206.0, "c": look.ON_PAPER})
		k.spot("boot.share", 1636, 814, 248, 62)
	k.turn(0)


## Some of his places on one piece of cloth.
func _cells(x: float, y: float, w: float, h: float, first: int, n: int, across: int, o: Dictionary) -> void:
	k.pouch(x, y, w, h, o)
	var rows := maxi(1, ceili(n / float(across)))
	var cw := (w - 20) / across
	var ch := (h - 20) / rows
	var all := holds()
	for i in n:
		var spot := "boot.%d" % (first + i)
		var it: Dictionary = all[first + i] if first + i < all.size() and all[first + i] is Dictionary else {}
		s.pockets.lay(k, spot, x + 10 + (i % across) * cw, y + 10 + (i / across) * ch, cw, ch, it, {"lit": p.hovered == spot and not it.is_empty()})


## Whoever lies here: what they have, with names. What the others think of it stands beside, before one takes something.
func _dead() -> void:
	var look = s.look
	var name_: String = look.text(look.dict(s.me, "boot"), "name")
	k.label("boot.name", k.beside(62), 322, [[name_, true]], {"turn": -0.5, "size": 28.0, "high": 44.0, "most": 800.0})
	k.label("boot.dead", k.beside(62), 376, [[look.say("kit.dead"), false]], {"turn": 0.3})
	var there := range(holds().size()).filter(func(i): return holds()[i] is Dictionary and look.text(holds()[i], "thing") != "")
	k.label("boot.full", 104, 480, [[look.say("kit.on_them"), true], [look.say("kit.empty") if there.is_empty() else look.say("kit.one_thing") if there.size() == 1 else look.say("kit.things", {"n": there.size()}), false]], {"turn": -0.6})
	k.turn(-0.4, 380, 740)
	k.pouch(102, 522, 558, 436)
	var across := 2 if there.size() <= 4 else 3 if there.size() <= 9 else 4 if there.size() <= 16 else 6
	var rows := maxi(2, ceili(there.size() / float(across)))
	var w := 530.0 / across
	var h := 412.0 / rows
	for i in there.size():
		var n: int = there[i]
		var it: Dictionary = holds()[n]
		var spot := "boot.%d" % n
		var x := 116 + (i % across) * w
		var y := 534 + (i / across) * h
		var thing: String = look.text(it, "thing")
		var tall := 0.0 if h <= 90 else 52.0 if h > 170 else 34.0
		s.pockets.lay(k, spot, x, y, w, h - tall, it, {"lit": p.hovered == spot, "count": false})
		var count_ := int(look.num(it, "count", 1))
		var called: String = s.purse.said(thing, count_) if thing in ["rub", "usd"] else look.thing_name(thing)
		if tall > 0.0:
			k.small_label("%s.name" % spot, x + w / 2.0, y + h - tall, called, [["× %d" % count_, false]] if count_ > 1 and not look.WEAPONS.has(thing) and thing not in ["rub", "usd"] else [], w - 6)
	k.turn(0)
	# the eyes first
	var on := farewell_at() >= 0
	if on:
		k.thing("white_cloth", 973, 628, 220)
		k.turn(-0.4, 984, 855)
		k.paper(716, 752, 536, 206)
		k.enter("close_eyes", 760, 774, look.say("kit.close_eyes"), {"most": 390.0})
		k.text("close_eyes.more", 760, 846, 460, 90, look.say("kit.close_eyes_more"), 20.0, {"lines": 3})
		k.turn(0)
	# who sees it
	var who: Array = look.list(look.dict(s.me, "boot"), "watched")
	if not who.is_empty():
		var one := {}
		for m in s.men():
			if look.text(m, "name") == who[0]:
				one = m
		k.turn(0.4, 1595, 716)
		k.paper(1310, 480, 572, 340 if on else 300)
		k.photo(s.photo_of(look.text(one, "id", "man")) if not one.is_empty() else "man", 1334, 504, 140, 168, {"turn": -1.6})
		k.text("boot.watched", 1500, 506, 356, 36, look.say("kit.watches", {"who": look.tame(who[0], 40)}), 26.0, {"bold": true})
		if who.size() > 1:
			k.text("boot.watched_more", 1500, 546, 356, 28, look.say("kit.watch_more", {"n": who.size() - 1}), 20.0)
		k.text("boot.minds", 1334, 694, 524, 58, look.say("kit.minds"), 20.0, {"bold": true, "c": look.RED_INK, "lines": 2})
		k.turn(0)


## Which verb beside one closes the eyes of whoever lies here, -1 for none.
func farewell_at() -> int:
	var hand: Dictionary = s.look.dict(s.view, "at_hand")
	var verbs: Array = s.look.list(hand, "verbs")
	for i in verbs.size():
		if verbs[i] is Dictionary and s.look.text(verbs[i], "how") == "farewell" and not (verbs[i].get("can") is bool and not verbs[i].can):
			return i
	return -1


func farewell() -> void:
	if farewell_at() >= 0:
		s.do_verb(farewell_at())


# ---------- a store

const PARTS := [["weapons", []], ["rounds", ["pistol_rounds", "rifle_rounds", "belt"]], ["plates", ["plate", "carrier"]], ["medicine", ["dressing", "stim", "triage_kit", "white_cloth"]], ["food", ["tin"]]]


## What lies here, each kind once: [[title, [[thing, how many, first place], ...]], ...].
func _kinds() -> Array:
	var look = s.look
	var got := {}
	var all := holds()
	for i in all.size():
		var thing: String = look.text(all[i], "thing")
		if thing != "":
			if not got.has(thing):
				got[thing] = [thing, 0, i]
			got[thing][1] += 1 if look.WEAPONS.has(thing) else int(look.num(all[i], "count", 1))
	var out := []
	for part in PARTS:
		var rows := []
		for thing in got.keys():
			if thing in part[1] or part[0] == "weapons" and look.WEAPONS.has(thing):
				rows.append(got[thing])
				got.erase(thing)
		if not rows.is_empty():
			out.append([part[0], rows])
	if not got.is_empty():
		out.append(["other", got.values()])
	return out


func _have(thing: String) -> int:
	var n := 0
	for i in range(6 + s.pack.holds().size()) + range(s.vest.POUCH, s.vest.POUCH + s.vest.holds().size()):
		if s.pockets.thing(i) == thing:
			n += int(s.look.num(s.pockets._at(i), "count", 1))
	return n


## What one is short of and what lies here: [[thing, how many, place], ...].
func short_of() -> Array:
	var look = s.look
	var out := []
	var gun: String = look.text(look.dict(s.me, "weapon"), "id")
	var arm: Dictionary = look.dict(s._lib.json_kept("data/weapons"), gun)
	var rounds: String = look.text(arm, "ammo", "pistol_rounds" if look.text(arm, "kind") == "shot" else "")
	var want := {"dressing": 2, "stim": 1}
	if rounds != "":
		want[rounds] = 2 * int(look.num(look.dict(look.things, rounds), "stack", 30))
	if s.vest.worn() != "" and s.vest.plates().any(func(x): return x != "whole"):
		want.plate = 1
	for kind in _kinds():
		for r in kind[1]:
			if want.has(r[0]) and _have(r[0]) < want[r[0]]:
				out.append([r[0], mini(r[1], want[r[0]] - _have(r[0])), r[2]])
	return out


func fill_up() -> void:
	for r in short_of():
		s.wish({"do": "boot", "n": FROM + r[2]})


func _store() -> void:
	var look = s.look
	k.patch(28, 114, 1316, 884, Color("23271f"), 4.0)
	k.paper(38, 104, 1294, 880, {"slack": 0.0})
	var free := holds().size() - count()
	k.parts("boot.name", 75, 124, 40, [[look.text(look.dict(s.me, "boot"), "name").to_upper(), true]], 26.0, {"most": 560.0})
	k.text("boot.free", 700, 128, 584, 34, look.say("kit.shared") + (" " + look.say("kit.free", {"n": free}) if free > 0 else " " + look.say("kit.full")), 20.0, {"a": "right"})
	var kinds := _kinds()
	# two columns, about as long as each other
	var lines := 0.0
	for kind in kinds:
		lines += 1.2 + kind[1].size()
	var columns := [[], []]
	var filled := 0.0
	for kind in kinds:
		var here := 0 if filled + (1.2 + kind[1].size()) / 2.0 <= lines / 2.0 or columns[0].is_empty() else 1
		columns[here].append(kind)
		filled += 1.2 + kind[1].size()
	var longs := columns.map(func(c): return c.reduce(func(sum, kind): return sum + 1.2 + kind[1].size(), 0.0))
	var longest := maxf(1.0, longs.max())
	var row := minf(48.0, 760.0 / longest)
	k.rule(685, 180, 0)
	k.patch(684, 180, 2, 770, Color(0.1, 0.12, 0.13, 0.4))
	for c in 2:
		var x := 75.0 + 640 * c
		var y := 180.0
		for kind in columns[c]:
			k.text("store.%s" % kind[0], x, y + row * 0.2, 260, row * 0.9, look.say("kit.store." + kind[0]).to_upper(), 20.0, {"bold": true})
			k.text("store.%s.here" % kind[0], x + 316, y + row * 0.2, 100, row * 0.9, look.say("kit.store.here"), 20.0, {"a": "right"})
			k.text("store.%s.have" % kind[0], x + 440, y + row * 0.2, 130, row * 0.9, look.say("kit.store.have"), 20.0, {"a": "right"})
			y += row * 1.2
			for r in kind[1]:
				var spot := "boot.%d" % r[2]
				if p.hovered == spot:
					k.patch(x - 14, y + 2, 598, row - 3, Color(0.86, 0.62, 0.3, 0.3), 4.0)
				k.thing(r[0], x + 30, y + row / 2.0, 62 if look.WEAPONS.has(r[0]) else row * 0.86, {"high": row * 0.86})
				k.text(spot + ".name", x + 74, y, 300, row, look.thing_name(r[0]), 20.0)
				k.text(spot + ".here", x + 330, y, 86, row, str(r[1]), 20.0, {"bold": true, "a": "right"})
				var have := _have(r[0])
				k.text(spot + ".have", x + 440, y, 130, row, str(have) if have > 0 else "", 20.0, {"a": "right"})
				k.rule(x, y + row - 1, 570)
				k.spot(spot, x - 14, y, 598, row)
				y += row
	if kinds.is_empty():
		k.text("store.empty", 75, 200, 560, 40, look.say("kit.empty"), 20.0)
	var short_one := 0 if longs[0] < longs[1] else 1
	if longs[short_one] * row < 690.0:
		k.text("store.line", 75 + 640 * short_one, 890, 560, 60, look.say("kit.store.line"), 36.0, {"hand": true, "c": look.PENCIL})
	# fill up
	var short := short_of()
	k.turn(0.3, 1640, 896)
	k.paper(1396, 796, 490, 200)
	k.enter("boot.fill", 1428, 812, look.say("kit.fill_up"), {"on": not short.is_empty()})
	k.text("fill.more", 1428, 872, 430, 28, look.say("kit.fill_more" if not short.is_empty() else "kit.fill_none"), 20.0)
	for i in mini(short.size(), 3):
		k.row("fill.%d" % i, 1428, 900 + i * 30, 430, look.thing_name(short[i][0]), str(short[i][1]), {"high": 28.0})
	k.turn(0)


## Enter does the one thing with the ring. True if there is one.
func enter() -> bool:
	match s.bag.mode():
		"kit": s.wish({"do": "squad", "how": "share"})
		"dead":
			if farewell_at() < 0:
				return false
			farewell()
		"store": fill_up()
		_: return false
	return true


func _pressed(id: String, button: int) -> void:
	match id:
		"boot.fill":
			fill_up()
		"close_eyes":
			farewell()
		"boot.share":
			s.wish({"do": "squad", "how": "share"})
		_:
			var n := FROM + int(id.get_slice(".", 1))
			if button == MOUSE_BUTTON_LEFT:
				s.pockets.hold(n)
			elif button == MOUSE_BUTTON_RIGHT:
				take(n)


func click(n: int) -> void:
	if kit().is_empty() or is_dead():
		take(n)
	elif n - FROM in [0, 1, 4]:
		s.wish({"do": "boot", "how": "mine", "n": n})
	elif s.pockets.thing(n) != "" or n - FROM in [2, 3]:
		s.wish({"do": "boot", "how": "use", "n": n})


func take(n: int, into := -1) -> void:
	if s.pockets.thing(n) != "":
		s.wish({"do": "boot", "n": n, "into": into} if into >= 0 else {"do": "boot", "n": n})


## Out of a pocket or the backpack.
func put(n: int, into := -1) -> void:
	if s.pockets.thing(n) != "":
		s.wish({"do": "boot", "n": n, "into": FROM + into} if into >= 0 else {"do": "boot", "n": n})
