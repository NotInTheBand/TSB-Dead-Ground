extends RefCounted
## The upper right corner: rubles and dollars, each counted for itself (`me.money` in the view), and how many people come along.
## A click on the money opens what came and went last, a click on the people the list of them (screen/squad.gd).

const FLIES := 2.5          # s for which a change stands there

var s
var p
var _last := []
var _was := {}
var _end := 0.0
var _more := {}             # kind -> [how much came or went, until when it is shown]


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(_pressed)


func is_open() -> bool:
	return s.look.dict(s.me, "money").get("last") is Array


## Where the list of one's people may begin, in the window's pixels: the book of what came and went lies over it.
func bottom() -> float:
	return p.position.y + _end if p.visible else 0.0


func press() -> void:
	s.wish({"do": "purse", "how": "close" if is_open() else "open"})


## What came or went, for a moment. Several changes at once are one number.
func change(kind: String, more: int) -> void:
	var now: Array = _more.get(kind, [0, 0.0])
	_more[kind] = [more + (now[0] if now[1] > s.real else 0), s.real + FLIES]


## The number of a change with its sign. There is no other way to write money, so that it always says which one it is.
func said(kind: String, much: int, signed := false) -> String:
	var number := str(absi(much))
	if number.length() > 3:
		number = number.left(-3) + " " + number.right(3)
	var before := "-" if much < 0 else "+" if signed else ""
	return before + (s.look.sign_of(kind) + number if kind == "usd" else number + " " + s.look.sign_of(kind))


func show(fresh: bool) -> void:
	var look = s.look
	var money: Dictionary = look.dict(s.me, "money")
	if money.is_empty():
		p.close()
		_last = []
		return
	var moves := {}
	for kind in _more:
		if _more[kind][1] > s.real:
			moves[kind] = _more[kind][0]
	var now := [money, moves, p.hovered, s.men().size(), s.my_id(), look.dict(s.me, "mood").get("is"), s.squad.is_open()]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	var m: Dictionary = look.m
	var lh: int = look.lh(m.body)
	var pad: int = m.pad
	var parts := ["rub", "usd"].map(func(k): return said(k, int(look.num(money, k))))
	var wide := pad * 2 + 18
	for part in parts:
		wide += look.wide(part, m.body, true)
	var people: int = 0 if s.squad.is_open() else s.men().size()		# the list itself says more, and would cover half of it
	var mood: String = look.text(look.dict(s.me, "mood"), "is")
	var told: String = look.say("squad.button", {"n": people}) if not mood in s.squad.MOODS else look.say("morale.button", {"n": people, "word": look.say("morale." + mood)})
	var kw: int = p.key("", 0, 0, s.key_name("people"), {"measure": true})
	var pw: int = pad * 2 + kw + 8 + look.wide(told, m.small) if people > 0 else 0
	var open := is_open()
	var full: int = maxi(maxi(wide, pw), roundi(m.frw * 2.2) if open else 0)
	var x: int = m.w - full
	p.begin(Rect2(x, 0, full, m.H * 0.75))
	var h := lh + 10
	var lit: bool = p.hovered == "money" or open
	p.plate(m.w - wide, 0, wide, h, look.CARD, look.CAN if lit else look.CARD_EDGE, {"which": "bl", "line": 1, "tile": "metal"})
	var at: int = m.w - wide + pad
	for i in 2:
		var kind: String = ["rub", "usd"][i]
		var w: int = look.wide(parts[i], m.body, true)
		p.text("money." + kind, at, 5, w + 2, lh, parts[i], m.body, {"bold": true, "c": look.TEXT if int(look.num(money, kind)) > 0 else look.SOFT})
		at += w + 18
	p.spot("money", m.w - wide, 0, wide, h)
	var y := h + 4
	if people > 0:
		p.plate(m.w - pw, y, pw, h, look.CARD, look.CAN if p.hovered == "people" else look.CARD_EDGE, {"which": "bl", "line": 1})
		p.key("people.key", m.w - pw + pad, y + roundi((h - look.lh(m.key)) / 2.0), s.key_name("people"), {"edge": look.CAN, "c": look.CAN})
		p.text("people.n", m.w - pw + pad + kw + 8, y, pw - pad - kw - 8, h, told, m.small, {"c": s.squad.mood_colour(mood)})
		p.spot("people", m.w - pw, y, pw, h)
		y += h + 4
	_end = y
	for kind in moves:
		var text := said(kind, moves[kind], true)
		var w: int = look.wide(text, m.name, true) + 2 * pad
		p.plate(m.w - w, y, w, look.lh(m.name) + 6, look.CARD, look.CARD_EDGE, {"which": "bl", "line": 1})
		p.text("more." + kind, m.w - w + pad, y + 3, w - pad, look.lh(m.name), text, m.name, {"bold": true, "c": look.HEALTH if moves[kind] > 0 else look.TEXT})
		y += look.lh(m.name) + 10
	if open:
		_book(m.w - full, y, full, money.last)
	p.done()


func _book(x: int, y: int, w: int, last: Array) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var lh: int = look.lh(m.small)
	var most: int = clampi(floori((m.H * 0.75 - y - 3 * m.pad - lh) / lh), 3, last.size() if last.size() > 3 else 3)
	var rows := last.slice(0, most)
	p.plate(x, y, w, 2 * m.pad + lh * (maxi(rows.size(), 1) + 1) + 4, look.CARD, look.CAN, {"which": "bl", "line": 1})
	y += m.pad
	p.text("book.title", x + m.pad, y, w - 2 * m.pad, lh, look.say("money.title"), m.small, {"bold": true})
	y += lh + 4
	if rows.is_empty():
		p.text("book.none", x + m.pad, y, w - 2 * m.pad, lh, look.say("money.none"), m.small, {"c": look.SOFT})
	for i in rows.size():
		var one: Dictionary = rows[i] if rows[i] is Dictionary else {}
		var much := said("usd" if look.text(one, "kind") == "usd" else "rub", int(look.num(one, "more")), true)
		var mw: int = look.wide("+000 000 ₽", m.small, true)
		p.text("book.%d.much" % i, x + m.pad, y, mw, lh, much, m.small, {"bold": true, "a": "right", "c": look.HEALTH if look.num(one, "more") > 0 else look.TEXT})
		p.text("book.%d.why" % i, x + m.pad + mw + 10, y, w - 2 * m.pad - mw - 10, lh, look.say("money.why." + look.text(one, "why", "found"), {"from": look.tame(one.get("from"), 60)}).trim_suffix(": "), m.small)
		y += lh


func _pressed(id: String, button: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		if id == "money":
			press()
		elif id == "people":
			s.squad.press()
