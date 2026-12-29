extends RefCounted
## What is heard over the radio, what somebody says over a wire, and what the story tells. At the top in the middle,
## with whoever speaks. What people nearby say hangs above their heads, in the picture of the ground, not here.
## Above that: the one thing to do now. A key or a click on it shows all goals at the right.

const MOST := 2             # lines at a time
const STAYS := 14.0         # seconds until all goals fade
const SHINES := 2.0         # seconds: the edge of a new goal

var s
var p                       # talk
var g                       # all goals
var k                       # draws that
var what                    # what to do now, one line
var below := 0.0            # what else stands there at the top, such as the lines of the first minute, ends here
var t                       # short notes above the card: found, no
var o                       # offers, above the orders
var said := []              # [{"id", "how", "name", "text", "until"}]
var notes := []             # [[text, colour, until]]
var goals_kept := false
var _goals_until := 0.0
var _last_talk := []
var _last_goals := []
var _last_what := []
var _what := ""
var _place_raw := []
var _place := ""
var _raw := ""
var _tamed := ""
var _shines := 0.0
var _last_notes := []
var _last_offers := []
var _n := 0
var _seen_goals := {}


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	g = s.new_sheet()
	what = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	what.pressed.connect(func(_id: String, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			show_goals()
			s.refresh())
	t = s.new_sheet()
	o = s.new_sheet()
	for q in [p, g, t]:
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.pressed.connect(func(id: String, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			s.take_offer(id.trim_prefix("offer.")))


func hear(news: Dictionary) -> void:
	var look = s.look
	var text: String = look.tame(look.fill(str(news.get("text", "")), s.names()), 300)
	if text == "":
		return
	var seconds: float = look.num(news, "seconds")
	if seconds <= 0.0:
		seconds = 2.0 + text.length() / 14.0
	_n += 1
	said.append({"id": _n, "how": look.text(news, "how"), "name": look.tame(news.get("name"), 40), "who": look.text(news, "who"), "me": look.text(news, "who") in ["me", look.text(s.me, "id", "?")], "text": text, "until": s.now + clampf(seconds, 1.0, 30.0) + 0.6})
	# in a talk that everybody listens to, one line stands there at a time
	while said.size() > (1 if said[-1].how == "all" else MOST):
		said.pop_front()


func note(text: String, c: Color) -> void:
	text = s.look.tame(text, 160)
	if text == "":
		return
	for n in notes:
		if n[0] == text:
			n[2] = s.real + 3.0
			return
	notes.append([text, c, s.real + 3.0])
	while notes.size() > 3:
		notes.pop_front()


func show_goals() -> void:
	goals_kept = not goals_kept
	_goals_until = 0.0 if goals_kept else s.real


func show(fresh: bool) -> void:
	_now(fresh)
	_talk(fresh)
	_goals(fresh)
	_offers(fresh)
	_notes(fresh)


## The newest open goal, in the middle at the top. Its edge shines for a moment when it is new, nothing blinks.
func _now(fresh: bool) -> void:
	var look = s.look
	var raw: String = look.text(s.goal(), "text")
	if raw != _raw or fresh or raw.contains("{"):     # taming costs more than all the rest here
		_raw = raw
		_tamed = look.tame(look.fill(raw, s.names()), 140)
	var text := _tamed
	if text != _what:
		_shines = s.real + SHINES if text != "" and _what != "" else 0.0
		_what = text
	var here: Vector2 = look.place(s.me.get("at"))
	var there: Vector2 = look.place(s.goal().get("at"))
	var now := [text, s.real < _shines, what.hovered, rounded(here.distance_to(there) + look.num(s.goal(), "on")) if here.is_finite() and there.is_finite() else 0]
	if not fresh and now == _last_what:
		return
	_last_what = now
	if text == "":
		what.close()
		return
	k.begin(what, s.b)
	var up: float = k.north()
	var mid: float = s.size.x / s.b / 2.0
	var far := ""
	if now[3] > 0:
		far = look.say("goals.metres", {"n": now[3]})
	var most: float = 2.0 * (mid - s.friends.reach() / s.b - 10)
	var said_ := [[text, true, look.TEXT]]
	if far != "":
		said_.append([far, true, look.DOWN])
	var w := minf(k._parts_wide(said_, k.px(20.0, 38.0)) + 50, most)
	k.turn(-0.3, mid, up + 20)
	k.dark(mid - w / 2.0, up - 6, w, 52)
	k.turn(-0.3, mid, up + 20)
	var fw: float = k.wide(far, k.px(20.0, 38.0), {"bold": true}) + 12 if far != "" else 0.0
	k.text("goal.line", mid - w / 2.0 + 24, up + 3, w - 48 - fw, 38, text, 20.0, {"bold": true, "c": look.CAN if what.hovered != "" else look.TEXT})
	if far != "":
		k.text("goal.far", mid + w / 2.0 - 24 - fw + 10, up + 3, fw - 8, 38, far, 20.0, {"bold": true, "c": look.DOWN})
	if now[1]:
		k.stroke(mid - w / 2.0 + 22, up + 41, w - 44, look.GOAL)
	k.spot("goal", mid - w / 2.0, up, w, 46)
	k.turn(0)
	k.done()


## Metres as somebody would say them.
static func rounded(far: float) -> int:
	return maxi(1, roundi(far)) if far < 20.0 else roundi(far / 5.0) * 5 if far < 200.0 else roundi(far / 50.0) * 50


## Where the middle of the top is free again.
func under_goal() -> float:
	return 58.0 * s.b if what.visible else s.look.m.gap


func _talk(fresh: bool) -> void:
	said = said.filter(func(l: Dictionary) -> bool: return l.until > s.now)
	var y := roundi(maxf(maxf(under_goal(), maxf(below, maxf(s.camps.bottom, s.many.bottom()))), int(120 * s.b)))
	var now: Array = said.map(func(l: Dictionary) -> int: return l.id) + [y]
	if not fresh and now == _last_talk:
		return
	_last_talk = now
	if said.is_empty():
		p.close()
		return
	var look = s.look
	var m: Dictionary = look.m
	# between the friends on the left and the goals on the right
	var most: int = mini(m.w - 2 * roundi(maxf(s.friends.reach(), 380.0 * s.b if not s.men().is_empty() else 0.0) + 24), m.name * 42)
	p.begin(Rect2((m.w - most) / 2, y, most, m.H * 0.4))
	for i in said.size():
		var l: Dictionary = said[i]
		var story: bool = l.how == "text"
		var who: String = "" if story else look.say("talk.me") if l.me else l.name
		var signed: bool = l.how == "radio"
		var to_all: bool = l.how == "all"
		var fs: int = roundi(m.frh * 1.8) if to_all else m.frh - 8
		fs = fs if not story and s.face_of(l.who, fs) != null else 0
		var beside: int = fs + 10 if fs > 0 else 0      # the letters stand beside the face
		var inner: int = most - 2 * (m.pad + 4) - beside
		var letters: int = roundi(m.name * 1.35) if to_all else m.name
		var w := mini(inner, maxi(look.wide(l.text, letters), look.wide(who, m.small, true) + m.sign + 8))
		var head: int = m.LS + 2 if who != "" or signed else 0
		var th: int = mini(look.high(l.text, letters, w), look.high("a\na\na\na", letters, w))
		var x := roundi((m.w - w + beside) / 2.0)
		var h: int = maxi(head + th + m.pad, fs + 8 if fs > 0 else 0)
		p.plate(x - m.pad - 4 - beside, y, w + 2 * (m.pad + 4) + beside, h, Color(look.INK, 0.86), Color(look.CARD_EDGE, 0.6), {"line": 1, "cut": roundi(m.cut / 2.0), "which": "tr bl"})
		if fs > 0:
			p.photo(s.face_of(l.who, fs), x - m.pad - beside, y + 4, fs)
		if head > 0:
			var ix := x
			if signed:
				p.icon("sign-radio", x, y + roundi(m.pad / 2.0), m.LS, look.WARN)
				ix += m.LS + 6
			p.text("say.%d.who" % i, ix, y + roundi(m.pad / 2.0), x + w - ix, m.LS, who if who != "" else look.say("talk.radio"), m.small, {"bold": true, "c": look.WARN if signed else look.SOFT})
		p.lines("say.%d" % i, x, y + roundi(m.pad / 2.0) + head, w, l.text, letters, {"most": 4, "a": "center" if story else "left", "c": look.TEXT if i == said.size() - 1 else look.SOFT})
		y += h + 6
	p.done()


func _goals(fresh: bool) -> void:
	var look = s.look
	var goals: Array = look.list(s.view, "goals")
	var named := [s.view.get("place")]
	if fresh or _place_raw != named:		# taming costs more than the rest
		_place_raw = named		# in a list, because two kinds of value can't be compared by themselves
		_place = look.tame(named[0], 60)
	var place := _place
	var now := [goals, place]
	if goals.is_empty() and place == "":
		g.close()
		return
	var other := now != _last_goals
	var open: bool = goals_kept or s.real < _goals_until
	if open and (fresh or other or not g.visible):
		_last_goals = now.duplicate(true)
		_draw_goals(goals, place)
	elif not open and s.real > _goals_until + 1.0:
		g.close()


## Called in each picture: fading costs nothing but one number.
func fade() -> void:
	if g.visible:
		var a := 1.0 if goals_kept else clampf(_goals_until - s.real + 1.0, 0.0, 1.0)
		if not is_equal_approx(g.modulate.a, a):
			g.modulate.a = a


func _draw_goals(goals: Array, place: String) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var most := roundi(m.frw * 1.45)
	var rows := []
	var open := goals.filter(func(q) -> bool: return q is Dictionary and not (q.get("done") is bool and q.done))
	var over := goals.filter(func(q) -> bool: return q is Dictionary and q.get("done") is bool and q.done)
	for q in open.slice(0, 1) + open.slice(1).slice(-4):		# the way on is always there
		rows.append([look.tame(look.fill(str(q.get("text", "")), s.names()), 140), false])
	for q in over.slice(-2):
		rows.append([look.tame(look.fill(str(q.get("text", "")), s.names()), 140), true])
	if rows.is_empty() and place == "":
		g.close()
		return
	var d: int = m.sign - 4 * m.one
	var inner: int = most - 2 * m.pad
	var kh: int = look.lh(m.key)
	var h: int = m.pad + maxi(m.LS, kh)
	for r in rows:
		r.append(mini(look.high(r[0], m.small, inner - d - 8), look.high("a\na\na", m.small, inner)))
		h += r[2] + 4
	h += roundi(m.pad / 2.0)
	var x: int = m.w - most - (roundi(362 * s.b) if s.own.p.visible and not s.men().is_empty() else 0)		# beside the list of one's people
	var y: int = maxi(roundi(120 * s.b), roundi(s.purse.bottom()) + 8)
	g.begin(Rect2(x, y, most, h))
	g.plate(x, y, most, h, Color(look.CARD, 0.92), look.CARD_EDGE, {"line": 1, "cut": roundi(m.cut * 0.66), "which": "tl bl", "tile": "metal"})
	x += m.pad
	y += roundi(m.pad / 2.0)
	var k: int = g.key("goals.key", x, y + roundi((maxi(m.LS, kh) - kh) / 2.0), s.key_name("goals"))
	g.text("goals.place", x + k + 8, y, inner - k - 8, maxi(m.LS, kh), place if place != "" else look.say("goals.title"), m.small, {"bold": true, "c": look.SOFT})
	y += maxi(m.LS, kh) + 4
	for i in rows.size():
		var done: bool = rows[i][1]
		if done:
			g.icon("sign-have", x, y + roundi((m.LS - d) / 2.0), d, look.HEALTH)
		else:
			g.frame(x + 1, y + roundi((m.LS - d) / 2.0) + 1, d - 2, d - 2, look.SOFT, 2)
		g.lines("goal.%d" % i, x + d + 8, y, inner - d - 8, rows[i][0], m.small, {"most": 3, "c": look.OFF if done else look.TEXT})
		y += rows[i][2] + 4
	g.done()


func _offers(fresh: bool) -> void:
	var look = s.look
	var rows: Array = s.offers()
	var hidden: bool = s.tip.p.visible and not s.tip.above_card
	# they stand over the hints, and over whatever stands there
	var under: int = s.orders.top()
	var now := [rows, hidden, under, s.men().is_empty()]
	if not fresh and now == _last_offers:
		return
	_last_offers = now.duplicate(true)
	if rows.is_empty() or hidden:
		o.close()
		return
	var m: Dictionary = look.m
	var k: int = o.key("", 0, 0, s.key_name("offer"), {"measure": true})
	var w: int = s.ow
	var tw: int = w - 2 * m.pad - k - 10
	var h: int = 0
	var highs := []
	for r in rows:
		highs.append(maxi(look.lh(m.key), mini(look.high(r.label, m.body, tw), look.high("a\na", m.body, tw))) + m.pad)
		h += highs[-1] + 4
	var y: int = under - 6 - h
	var left: int = s.ox - (roundi(362 * s.b) if not s.men().is_empty() else 8)		# beside the list of one's people
	o.begin(Rect2(left, y, w, h))
	for i in rows.size():
		o.plate(left, y, w, highs[i], Color(look.CARD, 0.95), look.CAN if i == 0 else look.CARD_EDGE, {"line": 1})
		if i == 0:
			o.key("offer.key", left + m.pad, y + roundi((highs[i] - look.lh(m.key)) / 2.0), s.key_name("offer"), {"edge": look.CAN, "c": look.CAN})
		o.lines("offer.%d" % i, left + m.pad + k + 10, y + roundi(m.pad / 2.0), tw, rows[i].label, m.body, {"most": 2})
		o.spot("offer." + rows[i].id, left, y, w, highs[i])
		y += highs[i] + 4
	o.done()


func _notes(fresh: bool) -> void:
	notes = notes.filter(func(n: Array) -> bool: return n[2] > s.real)
	var up: int = s.window.top - 6
	if s.tip.p.visible and s.tip.above_card:
		up = mini(up, int(s.tip.p.position.y) - 6)
	if s.window.kind == "":
		up = mini(up, mini(s.roof, s.fy) - 4)
	var now := [notes.map(func(n: Array) -> String: return n[0]), up]
	if not fresh and now == _last_notes:
		return
	_last_notes = now
	if notes.is_empty():
		t.close()
		return
	var look = s.look
	var m: Dictionary = look.m
	var most: int = s.px + s.pw - s.cx
	var h: int = m.L + 8
	var y: int = up - notes.size() * (h + 4)
	t.begin(Rect2(s.cx, y, most, notes.size() * (h + 4)))
	for i in notes.size():
		var w := mini(most, look.wide(notes[i][0], m.body) + 2 * m.pad)
		var x: int = s.cx + roundi((most - w) / 2.0)
		t.plate(x, y, w, h, Color(look.INK, 0.9), Color(notes[i][1], 0.7), {"line": 1, "cut": roundi(m.cut / 2.0), "open": true})
		t.text("note.%d" % i, x + m.pad, y, w - 2 * m.pad, h, notes[i][0], m.body, {"c": notes[i][1], "a": "center"})
		y += h + 4
	t.done()
