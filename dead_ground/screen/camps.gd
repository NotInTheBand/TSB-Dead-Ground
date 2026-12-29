extends RefCounted
## What the nearest camp thinks of one's group (`me.camps`, rules/camps.gd), above in the middle: its name, a sign and a word, and
## why. Before they have seen anybody it says what the whole group would get, so that nobody is surprised. It decides nothing.

const MARKS := {"wary": "!", "on_edge": "!!"}

var s
var p
var bottom := 0.0  ## where the middle of the top is free again below us
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()


func colour(word: String) -> Color:
	return s.look.HEALTH if word == "open" else s.look.WARN if word == "wary" else s.look.DOWN


## What stands there: [[text, colour]], the first is the heading.
func told(c: Dictionary) -> Array:
	var look = s.look
	var now: String = look.text(c, "is")
	var would: String = look.text(c, "would")
	var out := []
	var word := func(w: String): return look.say("camps." + ("shut" if w == "on_edge" and c.get("shoots") == false else w))
	if now == "":
		out.append([look.say("camps.unseen", {"word": word.call(would)}), look.TEXT])
		out.append([look.say("camps." + look.text(c, "would_why", "own")), look.SOFT])
	else:
		out.append([look.say("camps." + look.text(c, "why", "own")), look.TEXT])
		if now == "on_edge" and c.get("shoots") == true:
			out.append([look.say("camps.aims"), look.WARN])
	if (would if now == "" else now) != "open":
		var by: String = look.text(c, "speaker")
		if by != "" and now != "" and _name(by) != "?":
			out.append([look.say("camps.speaks_you" if by == s.my_id() else "camps.speaks", {"name": _name(by), "far": 26}), look.SOFT])
		else:
			out.append([look.say("camps.leave"), look.SOFT])
	return out


func _name(id: String) -> String:
	for m in s.men():
		if m.get("id") == id:
			return s.look.tame(m.get("name"), 30)
	return str(s.names().get(id, "?"))


func show(fresh: bool) -> void:
	var look = s.look
	var all: Array = look.list(s.me, "camps").filter(func(c): return c is Dictionary)
	var y: int = roundi(maxf(s.talk.under_goal(), s.talk.below))
	if all.is_empty() or s.squad.is_open() or s.trade.is_open():
		p.close()
		bottom = 0.0
		_last = []
		return
	var c: Dictionary = all[0]
	var now := [c, y]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	var m: Dictionary = look.m
	var word: String = look.text(c, "is") if look.text(c, "is") != "" else look.text(c, "would", "open")
	var rows := told(c)
	var lh: int = look.lh(m.small)
	var d: int = look.lh(m.name)
	var name_: String = look.say("camps.now", {"name": look.tame(c.get("name"), 40), "word": look.say("camps." + ("shut" if word == "on_edge" and c.get("shoots") == false else word))}) if look.text(c, "is") != "" else look.tame(c.get("name"), 40)
	var most: int = m.w - 2 * roundi(s.friends.reach() + 24)
	var w: int = look.wide(name_, m.name, true) + d + 10
	for r in rows:
		w = maxi(w, look.wide(r[0], m.small) + 4)
	w = mini(w, most - 2 * m.pad)
	var h: int = d + 4 + rows.size() * lh + 2 * roundi(m.pad / 2.0) + 4
	var x := roundi((m.w - w) / 2.0)
	p.begin(Rect2(x - m.pad, y, w + 2 * m.pad, h))
	p.plate(x - m.pad, y, w + 2 * m.pad, h, look.CARD, colour(word) if look.text(c, "is") != "" else look.CARD_EDGE, {"line": 1, "cut": roundi(m.cut / 2.0), "which": "tr bl"})
	y += roundi(m.pad / 2.0)
	if word == "open":
		p.icon("sign-have", x, y + 2, d - 4, look.HEALTH)
	else:
		p.text("camp.mark", x, y, d - 2, d, MARKS.get(word, "!"), m.name, {"bold": true, "a": "center", "c": colour(word)})
	p.text("camp.name", x + d + 6, y, w - d - 6, d, name_, m.name, {"bold": true, "c": colour(word) if look.text(c, "is") != "" else look.TEXT})
	y += d + 4
	for i in rows.size():
		p.text("camp.%d" % i, x, y, w, lh, rows[i][0], m.small, {"c": rows[i][1]})
		y += lh
	p.done()
	bottom = y + m.pad + 4
