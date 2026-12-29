extends RefCounted
## Everybody who comes along, and with whom (`me.squad` in the view): a paper for each player on the table. The host clicks
## people, then the player who gets them, or drags them there, or presses that player's number; Enter divides all evenly.
## The others read it. A right click on somebody opens their sheet: who they are, what they need, what they remember.

const ROW := 66.0
const NEEDS := ["gun", "empty", "low", "plate"]
const MOODS := ["good", "tired", "on_edge", "blows"]
const HURT := 60.0
const GUN := {"sniper": "rifle_sniper", "gunner": "machine_gun", "rifleman": "rifle", "hunter": "hunting_rifle"}

var s
var p
var k
var picked := []            # ids, in the order in which they were clicked
var _wanted := ""
var sheet := ""             # whose sheet lies open, "" for the list
var _columns := {}          # player -> Rect2 in the window
var _last := []
var _answer := ""          # what came of the last thing done here, on the paper below, for a while
var _answer_until := 0.0


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)
	p.let_go.connect(_let_go)


func is_open() -> bool:
	return s.me.get("squad") is Dictionary


## Straight to the sheet of one of them, from the street.
func open_sheet(who: String) -> void:
	_wanted = who
	if not is_open():
		press()
	else:
		s.refresh()


func top() -> float:
	return 84.0


func press() -> void:
	s.wish({"do": "squad", "how": "close" if is_open() else "open"})


## Esc: first the sheet, then what is picked, then the list.
func back() -> void:
	if sheet != "":
		sheet = ""
	elif not picked.is_empty():
		picked = []
	else:
		press()
		return
	s.refresh()


## A word says it, too.
func mood_colour(mood: String) -> Color:
	return s.look.WARN if mood == "on_edge" else s.look.DOWN if mood == "blows" else s.look.TEXT


func people() -> Array:
	return s.look.list(s.look.dict(s.me, "squad"), "people").filter(func(x) -> bool: return x is Dictionary and s.look.text(x, "id") != "").slice(0, 20)


func is_host() -> bool:
	return s.look.text(s.look.dict(s.me, "squad"), "host") == s.my_id()


## The players in the order of their papers: oneself, then the friends.
func players() -> Array:
	var names: Dictionary = s.names()
	names.erase("me")
	return names.keys()


func of(player: String) -> Array:
	return people().filter(func(x): return s.look.text(x, "to") == player)


func may_even() -> bool:
	return is_host() and not people().is_empty() and players().size() > 1


## True if there was something for Enter to do.
func enter() -> bool:
	if sheet != "" or not may_even():
		return false
	picked = []
	s.wish({"do": "squad", "how": "even"})
	return true


## 1 to 6: the picked ones go to this player; on a sheet the next one of the same player.
func number(n: int) -> void:
	if sheet != "":
		var his := of(s.look.text(_one(sheet), "to"))
		if n < his.size():
			sheet = his[n].id
			s.refresh()
	elif n < players().size():
		send(players()[n])


## On a sheet: the one before or after.
func turn_page(by: int) -> void:
	var his := of(s.look.text(_one(sheet), "to"))
	var at := range(his.size()).filter(func(i): return his[i].id == sheet)
	if not at.is_empty():
		sheet = his[posmod(at[0] + by, his.size())].id
		s.refresh()


func show(fresh: bool) -> void:
	var look = s.look
	if not is_open():
		p.close()
		_last = []
		picked = []
		sheet = ""
		_answer = ""
		return
	if s.real > _answer_until:
		_answer = ""
	var names: Dictionary = s.names()
	names.erase("me")
	var now := [s.me.squad, s.me.get("mood"), names, picked, p.hovered, sheet, _wanted, s.boot.is_open(), _answer]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	var all := people()
	picked = picked.filter(func(id): return all.any(func(x): return x.id == id))
	if _wanted != "":
		sheet = _wanted
		_wanted = ""
	if sheet != "" and _one(sheet).is_empty():
		sheet = ""
	k.begin(p)
	k.wood(top())
	_columns = {}
	if sheet != "":
		_sheet(_one(sheet), names)
	else:
		_list(all, names)
	p.done()


# ---------- the list

func _list(all: Array, names: Dictionary) -> void:
	var look = s.look
	var mine := of(s.my_id()).size()
	var said := [[look.say("squad.title"), true], [look.say("squad.count", {"n": all.size(), "most": int(look.num(s.me.squad, "most", 20)), "mine": mine}), false]]
	if not picked.is_empty():
		said.append([look.say("squad.picked", {"n": picked.size()}), true])
	elif not is_host():
		said.append([look.say("squad.host", {"name": names.get(look.text(s.me.squad, "host"), "?")}), true])
	k.label("squad.title", 40, 100, said, {"turn": -0.4, "size": 22.0, "high": 40.0, "most": 1500.0})
	var order := players()
	var pitch := 1866.0 / order.size()
	var to: String = p.hovered.get_slice(".", 1) if p.hovered.begins_with("to.") else _one(p.hovered.trim_prefix("man.")).get("to", "") if p.hovered.begins_with("man.") else ""
	for i in order.size():
		_paper(order[i], i, 42 + i * pitch, pitch - 40, names[order[i]], to)
	if may_even():
		k.turn(0.2, 385, 940)
		k.paper(40, 884, 690, 112)
		k.enter("even", 70, 898, look.say("squad.even"))
		k.text("squad.even_how", 70, 952, 640, 34, _shares(all.size(), order.size()), 20.0)
		k.turn(0)
	_word(all)
	var keys := []
	if may_even():
		keys = [[look.say("squad.key_send", {"n": order.size()}), look.say("squad.sends")], [look.say("squad.click"), look.say("squad.picks")]]
	keys.append([look.say("kit.right"), look.say("squad.opens")])
	keys.append([look.say("keys.esc"), look.say("squad.close"), "close"])
	k.foot("foot", keys)


func _paper(player: String, i: int, x: float, w: float, called: String, to: String) -> void:
	var look = s.look
	var his := of(player)
	var goes := picked.filter(func(id): return _one(id).get("to") != player).size() if to == player else 0
	var loses := picked.filter(func(id): return _one(id).get("to") == player).size() if to != "" and to != player else 0
	k.turn([-0.3, 0.25, -0.2, 0.35][i % 4], x + w / 2.0, 516)
	k.paper(x, 163, w, 706, {"dark": 1.05 if goes > 0 else 1.0})
	k.spot("to.%s.%d" % [player, i], x, 163, w, 706)
	_columns[player] = p.spots["to.%s.%d" % [player, i]]
	var friend: Dictionary = s.me
	for f in look.list(s.view, "friends"):
		if f is Dictionary and look.text(f, "id") == player:
			friend = f
	k.photo(look.face_art(look.text(friend, "role")), x + 14, 178, 94, 110, {"turn": -2.0})
	var tx := x + 124
	var place: int = look.list(s.view, "friends").find(friend)
	if place >= 0:
		var c: Vector2 = k.at(tx, 187)
		p.icon("patch-" + look.PATCHES[place], c.x, c.y, 22 * k.u)
	k.parts("lead." + player, tx + (28 if place >= 0 else 0), 180, 36, [[look.say("squad.you") if player == s.my_id() else called, true]] + ([[look.say("squad.is_host"), false]] if player == look.text(s.me.squad, "host") else []), 24.0, {"most": w - 134 - (28 if place >= 0 else 0)})
	var nw: float = k.parts("lead.%s.n" % player, tx, 222, 56, [[str(his.size()), true]], 42.0)
	k.text("lead.%s.people" % player, tx + nw + 8, 236, 90, 34, look.say("squad.person" if his.size() == 1 else "squad.people"), 20.0)
	if goes + loses > 0:
		k.text("lead.%s.then" % player, tx + nw + 104, 230, w - nw - 240, 40, look.say("squad.then", {"n": his.size() + goes - loses}), 27.0, {"hand": true, "c": look.PENCIL})
	# as many below each other as can be read, then a second row beside the first
	var two: float = 2.0 * 14.0 * 1.3 / k.u
	var across := clampi(floori(w / 420.0), 1, 4)
	var fits_ := floori(560.0 / maxf(46.0, two))
	var lines := 2
	if his.size() > fits_ * across:
		across = maxi(across, 2)
	if his.size() > fits_ * across:
		lines = 1
	var per := maxi(1, maxi(ceili(his.size() / float(across)), mini(his.size(), 6)))
	var high := minf(ROW, 560.0 / per)
	var cw := (w - 32.0) / across
	for j in his.size():
		_row(his[j], x + 16 + cw * floori(j / float(per)), 300 + high * (j % per), cw - (12 if across > 1 else 0), high, lines, to, across > 1 and cw < 300)
	if goes > 0 and per * high < 520:
		k.text("lead.%s.go" % player, x + 20, 306 + high * (per if not his.is_empty() else 0), w - 40, 40, look.say("squad.go_here", {"n": goes}), 27.0, {"hand": true, "c": look.PENCIL})
	k.turn(0)


## "5, 5, 5 and 5. ...": what dividing evenly would come to, the host first.
func _shares(n: int, among: int) -> String:
	var each := range(among).map(func(i): return str(floori(n / float(among)) + int(i < n % among)))
	return s.look.say("squad.even_how", {"n": s.look.say("trade.and", {"a": ", ".join(each.slice(0, -1)), "b": each[-1]})})


func _one(id: String) -> Dictionary:
	for one in people():
		if one.id == id:
			return one
	return {}


func _kind(id: String) -> String:
	return s.look.text(s.look.dict(s.kinds, id), "kind", "rifleman")


## What is wrong with somebody, in a few words, or "".
func trouble(one: Dictionary) -> String:
	var look = s.look
	var is_: String = look.text(one, "is")
	if is_ in ["down", "dead"]:
		return look.say("squad.is." + is_)
	if look.text(one, "needs") in NEEDS:
		return look.say("gear.needs." + look.text(one, "needs"))
	if one.has("health") and look.num(one, "health") < HURT:
		return look.say("squad.health", {"n": ceili(look.num(one, "health"))})
	return look.say("morale.bruised_short") if one.get("bruised") == true else ""


func _row(one: Dictionary, x: float, y: float, w: float, h: float, lines: int, to: String, narrow: bool) -> void:
	var look = s.look
	var id: String = one.id
	var is_picked := id in picked
	if p.hovered == "man." + id:
		k.patch(x - 6, y + 1, w + 12, h - 2, Color(0.1, 0.12, 0.13, 0.08))
	var tx := x
	if not narrow and w > 150:
		var kind := _kind(id)
		if GUN.has(kind) and look.text(one, "needs") != "gun":
			k.thing(GUN[kind], x + 26, y + h / 2.0, 50, {"high": 40})
		tx += 60
	var bad := trouble(one)
	var goes: bool = is_picked and to != "" and to != look.text(one, "to")
	var half := h / 2.0
	var right := (w - (tx - x)) * 0.5
	var name_: String = look.tame(one.get("name"), 40)
	var said: String = look.say("own.kinds." + _kind(id)) if look.text(one, "is") != "" or not one.has("is") else ""
	if lines == 2:
		k.text("man.%s.name" % id, tx, y + 3, w - (tx - x) - (right if bad != "" and not narrow else 0.0), half - 3, name_, 22.0, {"bold": true})
		if narrow and bad != "":
			k.text("man.%s.bad" % id, tx, y + half, w - (tx - x), half - 3, bad, 18.0, {"bold": true, "c": look.RED_INK})
		else:
			k.text("man.%s.skill" % id, tx, y + half, w - (tx - x) - (right if goes else 0.0), half - 3, said, 18.0)
			if bad != "":
				k.text("man.%s.bad" % id, x + w - right, y + 3, right, half - 3, bad, 18.0, {"bold": true, "a": "right", "c": look.RED_INK})
		if goes and not narrow:
			k.text("man.%s.to" % id, x + w - right, y + half - 4, right, half + 2, look.say("squad.to", {"name": s.names().get(to, "?") if to != s.my_id() else look.say("squad.you").to_lower()}), 26.0, {"hand": true, "a": "right", "c": look.PENCIL})
	else:
		k.text("man.%s.name" % id, tx, y, w - (tx - x), h, name_, 20.0, {"bold": true, "c": look.RED_INK if bad != "" else look.ON_PAPER})
	if is_picked:
		var nw: float = minf(k.wide(name_, k.px(22.0, half), {"bold": true}), w)
		k.ring(tx - 12, y - 1, nw + 24, half + 6 if lines == 2 else h)
	k.rule(x, y + h, w)
	k.spot("man." + id, x - 6, y, w + 12, h)


## Said on the paper below, beside the button, and not at the upper edge.
func answer(text: String) -> void:
	_answer = s.look.tame(text, 200)
	_answer_until = s.real + 6.0
	s.refresh()


## At the right below the papers: what somebody under the pointer thinks and why, or how all of one's own are together.
func _word(all: Array) -> void:
	var look = s.look
	var x := 770.0 if may_even() else 40.0
	var one := _one(p.hovered.trim_prefix("man.") if p.hovered.begins_with("man.") else "")
	var trust: Dictionary = look.dict(one, "trust")
	var mood: Dictionary = look.dict(s.me, "mood")
	if all.is_empty():
		k.label("why.how", x, 920, [[look.say("squad.nobody"), false]], {"turn": 0.3})
	elif not trust.is_empty():
		var band: String = look.text(trust, "band", "fine")
		_said("why", x, "%s: %s" % [look.tame(one.get("name"), 40), look.say("squad.band." + band)], look.RED_INK if band in ["low", "gone"] else look.ON_PAPER, _reasons(trust, "felt.", 3))
		k.dots(x + 720, 910, s.bag.five(look.num(trust, "is")), 9.0, 26.0)
	elif _answer != "":
		var parts := _answer.split(": ", true, 1)
		_said("answer", x, parts[0], look.ON_PAPER, [parts[1]] if parts.size() > 1 else [])
	elif look.text(mood, "is") in MOODS and not of(s.my_id()).is_empty():
		_said("mood", x, look.say("morale.line", {"word": look.say("morale." + mood.is)}), look.RED_INK if mood.is in ["on_edge", "blows"] else look.ON_PAPER, _reasons(mood, "morale.why.", 4))
	if not of(s.my_id()).is_empty():
		k.label("share", 1885, 896, [[look.say("gear.share"), true]], {"spot": "share", "right": true, "turn": -0.4})


func _said(id: String, x: float, head: String, c: Color, why: Array) -> void:
	k.turn(-0.2, x + 430, 940)
	k.paper(x, 884, 880, 112)
	k.text(id + ".name", x + 24, 892, 670, 38, head, 22.0, {"bold": true, "c": c})
	k.text(id + ".why" if id == "mood" else id + ".last", x + 24, 930, 832, 60, ".  ".join(why), 18.0, {"lines": 2})
	k.turn(0)


func _reasons(from: Dictionary, words: String, most: int) -> Array:
	var out := []
	for r in s.look.list(from, "why").slice(0, most):
		if r is Array and r.size() == 3 and s.look.has(words + str(r[0])):
			out.append("%s (%s)" % [s.look.say(words + str(r[0]), {"who": s.look.tame(r[1], 40)}), "+" if float(r[2]) > 0 else "–"])
	return out


# ---------- somebody's sheet

func _sheet(one: Dictionary, names: Dictionary) -> void:
	var look = s.look
	var id: String = one.id
	var name_: String = look.tame(one.get("name"), 40)
	var lead: String = look.text(one, "to")
	var trust: Dictionary = look.dict(one, "trust")
	k.turn(-0.3, 510, 530)
	k.paper(60, 120, 900, 820)
	k.photo(s.photo_of(id), 92, 158, 398, 500, {"turn": -1.4, "dead": look.text(one, "is") == "dead"})
	k.text("sheet.book", 534, 148, 380, 34, look.say("kit.book"), 20.0, {"bold": true})
	k.text("sheet.name", 534, 188, 390, 66, name_, 48.0, {"bold": true})
	k.text("sheet.kind", 534, 258, 390, 32, look.say("own.kinds." + _kind(id)) + ", " + look.say("squad.faction." + look.text(one, "side", "town")), 20.0)
	k.row("sheet.led", 534, 312, 382, look.say("squad.led_by"), look.say("squad.you") if lead == s.my_id() else str(names.get(lead, "?")), {"high": 38.0})
	if one.has("health"):
		var bad: bool = look.text(one, "is") == "down" or look.num(one, "health") < HURT
		k.row("sheet.state", 534, 358, 382, look.say("squad.state"), look.say("squad.is.down") if look.text(one, "is") == "down" else look.say("squad.health", {"n": ceili(look.num(one, "health"))}), {"high": 38.0, "c": look.RED_INK if bad else look.ON_PAPER})
	var help := _help(one, trust)
	if not help.is_empty():
		k.text("sheet.help", 534, 430, 380, 34, look.say("squad.help_head"), 20.0, {"bold": true})
		for i in help.size():
			k.text("sheet.help.%d" % i, 534, 466 + i * 34, 390, 34, help[i], 20.0)
	if not trust.is_empty():
		var band: String = look.text(trust, "band", "fine")
		var n: int = s.bag.five(look.num(trust, "is"))
		k.text("sheet.trust", 98, 684, 820, 52, look.say("squad.trusts." + band, {"name": name_}), 34.0, {"bold": true})
		k.dots(98, 758, n, 12.0, 36.0)
		k.text("sheet.of", 296, 740, 300, 36, look.say("squad.of_five", {"n": n}), 20.0, {"bold": true})
		if band in ["low", "gone"]:
			k.text("sheet.worse", 98, 784, 820, 60, look.say("squad.if_" + band, {"name": name_}), 20.0, {"lines": 2, "c": look.ON_PAPER})
	else:
		k.text("sheet.unknown", 98, 690, 820, 60, look.say("squad.unknown", {"name": name_, "lead": str(names.get(lead, "?"))}), 20.0, {"lines": 2})
	k.turn(0)
	if not trust.is_empty():
		k.turn(0.4, 1420, 380)
		k.paper(1020, 126, 800, 500)
		k.text("sheet.mind", 1056, 140, 730, 44, look.say("squad.remembers" if lead == s.my_id() else "squad.remembers_other", {"name": name_, "lead": str(names.get(lead, "?"))}), 24.0, {"bold": true})
		var rows := []
		for r in look.list(trust, "why").slice(0, 7):
			if r is Array and r.size() == 3 and look.has("felt." + str(r[0])):
				rows.append([look.say("felt." + str(r[0]), {"who": look.tame(r[1], 40)}) + ".", float(r[2]) > 0])
		for i in rows.size():
			var y := 196 + i * minf(68.0, 420.0 / rows.size())
			k.text("sheet.mind.%d.sign" % i, 1056, y, 30, 46, "+" if rows[i][1] else "–", 28.0, {"bold": true, "c": look.ON_PAPER if rows[i][1] else look.RED_INK})
			k.text("sheet.mind.%d" % i, 1094, y, 700, 46, rows[i][0], 32.0, {"hand": true, "c": look.PENCIL})
		if rows.is_empty():
			k.text("sheet.mind.none", 1056, 200, 700, 40, look.say("squad.nothing_yet"), 20.0)
		k.turn(0)
	var m: Dictionary = s.man(id)
	if lead == s.my_id() and not m.is_empty():
		var gun: String = look.text(m, "gun")
		k.label("sheet.carries", 1030, 652, [[look.say("squad.carries"), true], [(look.say("weapons.%s.name" % gun) + ", " if look.WEAPONS.has(gun) else "") + look.say("squad.rounds", {"n": int(look.num(m, "rounds"))}), false]], {"turn": -0.5, "most": 760.0})
		k.label("sheet.look", 1030, 700, [[look.say("squad.look_in"), true]], {"turn": 0.4, "spot": "look_in"})
	elif lead != s.my_id():
		k.label("sheet.carries", 1030, 652, [[look.say("squad.carries"), true], [look.say("squad.only", {"name": str(names.get(lead, "?"))}), false]], {"turn": -0.5, "most": 760.0})
	var his := of(lead)
	if his.size() > 1:
		var at: int = range(his.size()).filter(func(i): return his[i].id == id)[0]
		for q in [["before", -1, 250.0, "‹ %s"], ["after", 1, 680.0, "%s ›"]]:
			k.label(q[0], q[2], 962, [[q[3] % look.tame(his[posmod(at + q[1], his.size())].get("name"), 30), true]], {"spot": q[0]})
	var keys := []
	if his.size() > 1:
		keys.append([look.say("squad.key_other", {"n": mini(6, his.size())}), look.say("squad.other_yours") if lead == s.my_id() else look.say("squad.other", {"name": str(names.get(lead, "?"))})])
	keys.append([s.key_name("people"), look.say("squad.title").to_lower(), "list"])
	keys.append([look.say("keys.esc"), look.say("squad.back"), "list"])
	k.foot("foot", keys)


## Up to three things that would do them good, from what they lack and what they remember.
func _help(one: Dictionary, trust: Dictionary) -> Array:
	var out := []
	var needs: String = s.look.text(one, "needs")
	if needs in NEEDS:
		out.append(needs)
	if s.look.text(one, "is") == "down":
		out.append("down")
	elif one.has("health") and s.look.num(one, "health") < HURT:
		out.append("hurt")
	for r in s.look.list(trust, "why"):
		if r is Array and r.size() == 3 and float(r[2]) < 0:
			var what := "eyes" if str(r[0]).begins_with("looted") or str(r[0]) == "took_from_ours" else "left" if str(r[0]) == "left_behind" else ""
			if what != "" and not what in out:
				out.append(what)
	if s.look.text(trust, "band") in ["low", "gone"] and out.size() < 3:
		out.append("food")
	return out.slice(0, 3).map(func(q): return s.look.say("squad.help." + q))


# ---------- what is done

func send(player: String) -> void:
	for id in picked.duplicate():
		_move(id, player)
	picked = []
	s.refresh()


func _move(id: String, to: String) -> void:
	if is_host() and not _one(id).is_empty() and _one(id).get("to") != to:
		s.wish({"do": "squad", "how": "move", "target": id, "to": to})


func _pressed(id: String, button: int) -> void:
	var man := id.trim_prefix("man.") if id.begins_with("man.") else ""
	if button == MOUSE_BUTTON_RIGHT:
		if man != "":
			sheet = man
			s.refresh()
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	match id.get_slice(".", 0):
		"close": press()
		"list":
			sheet = ""
		"share": s.wish({"do": "squad", "how": "share"})
		"even": enter()
		"before": turn_page(-1)
		"after": turn_page(1)
		"look_in":
			var who := sheet
			press()
			s.press_own(who)
			s.wish({"do": "boot", "how": "open", "target": who})
		"man":
			if not may_even():
				sheet = man
			elif not picked.is_empty() and picked.all(func(q): return _one(q).get("to") != _one(man).get("to")):
				send(_one(man).to)			# anywhere on that paper
			elif man in picked:
				picked.erase(man)
			else:
				picked.append(man)
		"to":
			send(id.get_slice(".", 1))
	s.refresh()


## Dragged onto another paper, with everybody who is picked if they are one of those.
func _let_go(id: String, _button_: int, at: Vector2) -> void:
	if not id.begins_with("man."):
		return
	var man := id.trim_prefix("man.")
	for player in _columns:
		if _columns[player].has_point(at) and _one(man).get("to") != player:
			if not man in picked:
				picked = [man]
			send(player)
			return
	s.refresh()
