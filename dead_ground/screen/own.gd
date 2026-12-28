extends RefCounted
## One's own people: tabs that stand on the card, the own person first and then whoever was hired, always in the same order.
## None while one is alone. And if nobody is chosen, a thin strip in place of the card, with the way back.
## A click chooses, with Shift one more or one less, a double click lets the camera follow.

var s
var p
var _blink := 0.0           # until when the strip's edge is lit: somebody wanted to give an order
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(func(id: String, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			if id == "strip":       # as Space does: chosen, and the camera is back
				s.own_pressed.emit(s.my_id(), true, false)
			else:
				s.press_own(id.trim_prefix("own."), Input.is_key_pressed(KEY_SHIFT)))


## Nobody was chosen, and an order was wanted.
func blink() -> void:
	_blink = s.real + 1.2
	s.refresh()


## "down", "grabbed", "hurt" or "", and the time that is left. `one` is a man of the view, or `me`.
func state_of(one: Dictionary) -> String:
	var look = s.look
	var is_: String = look.text(one, "is", look.text(one, "state", "up"))
	if is_ in ["down", "grabbed", "dead"]:
		return is_
	return "hurt" if look.num(one, "health", 100.0) < look.num(one, "most_health", 100.0) * 0.5 else ""


func people() -> Array:
	var look = s.look
	var mine: Dictionary = s.me.duplicate()
	mine.most_health = maxf(1.0, look.num(s.me, "most", 100.0))
	return [mine] + s.men()


func show(fresh: bool) -> void:
	var look = s.look
	var none: bool = s.who_shows() == ""
	var tabs: bool = s.has_tabs()
	if not tabs and not none:
		p.close()
		_last = []
		return
	var blinks: bool = s.real < _blink
	var now := [none, blinks, p.hovered, s.chosen, s.follows]
	if tabs:
		for one in people():
			now.append([look.text(one, "id"), look.text(one, "name"), state_of(one), roundi(look.num(one, "health")), roundi(look.num(one, "left") * 2.0)])
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	var m: Dictionary = look.m
	var count: int = mini(people().size(), 5) if tabs else 0
	var wide: int = count * (m.ownw + 4) - 4
	var x: int = 2 * roundi((m.w - wide) / 4.0) if none else s.cx + m.pad + m.face + 6
	if none:
		var strip := _strip_size(count > 0)
		var left: int = 2 * roundi((m.w - strip.x) / 4.0)
		var up: int = m.H - strip.y
		var high: int = strip.y + (m.ownh + 4 if count > 0 else 0)
		p.begin(Rect2(mini(left, x) if count > 0 else left, m.H - high, maxi(strip.x, wide), high + 6))
		_strip(left, up, strip, count > 0, blinks)
		if count > 0:
			_tabs(x, up - m.ownh - 4, count)
	else:
		p.begin(Rect2(x, s.top - m.ownh - 4, wide, m.ownh + 10))
		_tabs(x, s.top - m.ownh - 4, count)
	p.done()


func _strip_size(with_tabs: bool) -> Vector2i:
	var look = s.look
	var m: Dictionary = look.m
	var fs: int = 0 if with_tabs else m.ownh - 8
	return Vector2i(4 + fs + 14 + look.wide(look.say("own.nobody"), m.name, true) + 22 + p.key("", 0, 0, look.say("keys.space"), {"measure": true}) + 8
		+ look.wide(look.say("own.choose"), m.body) + m.pad + 2, look.lh(m.key) + 16 if with_tabs else fs + 8)


func _strip(x: int, y: int, size: Vector2i, with_tabs: bool, blinks: bool) -> void:
	var look = s.look
	var m: Dictionary = look.m
	p.plate(x, y, size.x, size.y, look.CARD, look.CAN if blinks or p.hovered == "strip" else look.CARD_EDGE, {"tile": "metal"})
	var at := x + 4
	if not with_tabs:
		var fs: int = m.ownh - 8
		p.face(look.face_art(look.text(s.me, "role")), at, y + 4, fs, fs, "grey" if look.text(s.me, "state") in ["down", "dead"] else "")
		at += fs
	at += 14
	var said: String = look.say("own.nobody")
	var w: int = look.wide(said, m.name, true)
	p.text("strip.word", at, y, w, size.y, said, m.name, {"bold": true})
	at += w + 22
	at += 8 + p.key("strip.key", at, y + roundi((size.y - look.lh(m.key)) / 2.0), look.say("keys.space"), {"edge": look.CAN, "c": look.CAN})
	p.text("strip.you", at, y, look.wide(look.say("own.choose"), m.body), size.y, look.say("own.choose"), m.body)
	p.spot("strip", x, y, size.x, size.y)


func _tabs(x0: int, y: int, count: int) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var all := people()
	var w: int = m.ownw
	var h: int = m.ownh
	var fs := h - 8
	for i in count:
		var one: Dictionary = all[i]
		var who: String = look.text(one, "id")
		var id := "own." + who
		var n := "own.%d" % (i + 1)
		var x := x0 + i * (w + 4)
		var is_ := state_of(one)
		var bad: bool = is_ in ["down", "grabbed", "dead"]
		var on: bool = who in s.chosen
		var first: bool = who == s.who_shows()
		var near: bool = p.hovered == id
		p.plate(x, y, w, h, look.CAN_FILL if on else look.DOWN_FILL if bad else look.CARD, look.CAN if on or near else look.DOWN if bad else look.CARD_EDGE,
			{"line": 2 if on or bad else 1, "cut": roundi(m.cut * 0.5)})
		p.face(s.painted(who), x + 4, y + 4, fs, fs, "grey" if is_ in ["down", "dead"] else "")
		if is_ in ["down", "dead"]:
			p.icon("sign-down" if is_ == "down" else "sign-lost", x + 4 + roundi(fs * 0.14), y + 4 + roundi(fs * 0.14), roundi(fs * 0.72), look.DOWN)
		if s.follows == who:
			p.corners(x + 2, y + 2, fs + 4, fs + 4, 0.8 * m.H / 1080.0 if m.H > 900 else 0.7)
		var at := x + 4 + fs + 8
		var tw := x + w - 7 - at
		var bh: int = maxi(5 * m.one, roundi(m.bar * 0.45))
		var word: String = look.say("card.dead") if is_ == "dead" else look.say("own." + is_) if is_ != "" else ""
		var name_: String = look.say("own.you") if i == 0 else look.tame(one.get("name"), 40)
		var q := floori((h - 8 - bh - 2) / 2.0)
		var plain: int = y + roundi((h - m.LS - bh - 4) / 2.0)
		p.text(n + ".name", at, y + 3 if word != "" else plain, tw, q if word != "" else m.LS, name_, m.small, {"bold": first})
		if word != "":
			var c: Color = look.DOWN if bad else look.WARN
			var d: int = m.sign - 4 * m.one
			var room: bool = d + 4 + look.wide(word, m.small, true) <= tw
			if room:
				p.icon({"hurt": "sign-wound", "grabbed": "sign-hands"}.get(is_, "sign-down"), at, y + 3 + q + roundi((q - d) / 2.0), d, c)
			p.text(n + ".word", at + (d + 4 if room else 0), y + 3 + q, tw - (d + 4 if room else 0), q, word, m.small, {"bold": true, "c": c})
		var part: float = look.num(one, "left") / s.longest(id, look.num(one, "left")) if is_ == "down" else look.num(one, "health") / look.num(one, "most_health", 100.0)
		p.bar(at, y + h - 5 - bh if word != "" else plain + m.LS + 4, tw, bh, part, look.DOWN if is_ == "down" else look.WARN if look.num(one, "health") < look.num(one, "most_health", 100.0) * 0.5 else look.HEALTH, false)
		if first:                   # a small point down to the card that is theirs
			var t := roundi(m.sign * 0.9)
			var tx := x + 4 + roundi((fs - t) / 2.0)
			p.shape([Vector2(tx, y + h - 1), Vector2(tx + t, y + h - 1), Vector2(tx + t / 2.0, y + h + 5)], look.CAN)
		p.spot(id, x, y, w, h)
