extends RefCounted
## The card in the middle: face, name, role, health, breath, conditions, and on its right half the weapon, the car's
## seats, or what can be done while lying on the ground.

var s                       # screen.gd
var p                       # the sheet
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(_pressed)


func show(fresh: bool) -> void:
	var me: Dictionary = s.me
	var look = s.look
	var now := [me.get("name"), me.get("role"), me.get("traits"), roundi(look.num(me, "health")), me.get("most"), me.get("wounds"), snappedf(look.num(me, "breath", 1.0), 0.02),
		me.get("state"), ceili(look.num(me, "left")), me.get("conditions"), me.get("weapon"), me.get("other"), me.get("car"), me.get("ability"), s.stim_at(), s.hurt, s.me_chosen, s.chosen.is_empty(), s.asking == "ability", p.hovered == "ability"]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	_fill()


func _fill() -> void:
	var look = s.look
	var m: Dictionary = look.m
	var me: Dictionary = s.me
	var state: String = look.text(me, "state", "up")
	var down := state == "down"
	var dead := state == "dead"
	var car: Dictionary = look.dict(me, "car")
	var top: int = s.top
	var cx: int = s.cx
	var P: int = m.pad
	p.begin(Rect2(cx, top - m.up, s.cw, m.h + m.up))
	p.plate(cx, top, s.cw, m.h, look.CARD, look.CARD_EDGE, {"tile": "metal", "lit": look.CARD_LIT, "which": "tl tr"})

	# the face, a photo that stands out above the card
	var fy: int = top - m.up
	var fh: int = m.h + m.up - P
	p.plate(cx + P, fy, m.face, fh, look.PHOTO, look.TAPE_INK, {"line": 1, "cut": 0, "tile": "paper"})
	p.face(look.face_art(look.text(me, "role")), cx + P + 4, fy + 4, m.face - 8, fh - 8, "grey" if down or dead else "")
	if down or dead:
		var d := roundi(m.face * 0.3)
		p.block(cx + P + 4, fy + fh - d - 12, m.face - 8, d + 8, look.DOWN_FILL)
		p.icon("sign-lost" if dead else "sign-down", cx + P + roundi((m.face - d) / 2.0), fy + fh - d - 8, d, look.DOWN)
	if s.hurt or state == "grabbed":
		p.frame(cx + P, fy, m.face, fh, look.DOWN, 4)
	elif s.me_chosen:
		p.frame(cx + P, fy, m.face, fh, look.CAN, 2)
	if not s.me_chosen:			# an order would go to somebody else, or to nobody
		var says: String = look.say("card.nobody" if s.chosen.is_empty() else "card.not_chosen")
		p.block(cx + P, fy, m.face, m.LS + 6, look.INK)
		p.text("chosen", cx + P + 2, fy + 3, m.face - 4, m.LS, says, m.small, {"bold": true, "a": "center", "c": look.WARN})
	p.spot("face", cx + P, fy, m.face, fh)

	# name and role
	var x1: int = cx + P + m.face + 16
	var y0: int = top + P
	var tag_w := roundi(m.tape * 0.78)
	p.plate(x1, y0, m.c1 - tag_w - 8, m.tape, look.TAPE, Color("5a5842"), {"line": 1, "cut": 0, "tile": "canvas"})
	var called: String = look.tame(me.get("name"), 60)
	p.text("name", x1 + 8, y0, m.c1 - tag_w - 24, m.tape, called, m.name, {"bold": true, "c": look.TAPE_INK})
	if look.wide(called, m.name, true) > m.c1 - tag_w - 24:
		p.spot("name", x1, y0, m.c1 - tag_w - 8, m.tape)
	var tag_h := tag_w * 36.0 / 28.0
	p.picture("tag", Rect2(0, 0, 28, 36), x1 + m.c1 - tag_w, y0, tag_w, m.tape, {"middle": true})
	p.spot("tag", x1 + m.c1 - tag_w, y0, tag_w, maxf(m.tape, tag_h))
	var y: int = y0 + m.tape + (6 if look.tall_one else 4)
	# the four traits: a sign each and what of four steps it has
	var step := floori((m.sign - 2 * m.one) / 4.0)
	var each: int = maxi(m.sign, 4 * step + 3 * m.one)
	var gap := roundi(m.sign * 0.78)
	var tx: int = x1 + m.c1 - 4 * each - 3 * gap
	var traits: Dictionary = look.dict(me, "traits")
	if not traits.is_empty():
		var ty: int = y - (0 if look.worded else 2)
		for i in 4:
			var at_x: int = tx + i * (each + gap)
			p.icon("sign-" + look.TRAITS[i], at_x + floori((each - m.sign) / 2.0), ty, m.sign, look.TEXT)
			p.steps(at_x + floori((each - 4 * step - 3 * m.one) / 2.0), ty + m.sign + (3 if look.worded else 2) * m.one, step, maxi(4 * m.one, roundi(m.sign / 4.0)), roundi(look.num(traits, look.TRAITS[i])))
		p.spot("traits", tx, ty, x1 + m.c1 - tx, m.L + 8)
	else:
		tx = x1 + m.c1 + 8
	var role: String = look.text(me, "role")
	if role != "":
		# a click does what only this role can, as its key does
		var lit: bool = s.asking == "ability" or look.text(look.dict(me, "ability"), "state") == "on" or p.hovered == "ability"
		p.text("role", x1, y, tx - x1 - 8, m.L, look.say("roles.%s.name" % role), m.body, {"bold": true, "c": look.CAN if lit and not dead and not down else look.TEXT})
		if not dead:
			p.spot("ability", x1, y, tx - x1 - 8, m.L)

	# health, or the time that is left
	var ch: int = maxi(m.sign, m.L) + 4
	var cy: int = m.H - P - ch
	var by: int = cy - (8 if look.small_one else 10) - m.bar
	var hh: int = look.lh(m.big)
	var hy: int = by - hh - (0 if look.small_one else 2)
	if dead:
		p.text("bleed.word", x1, hy, m.c1, hh, look.say("card.dead"), m.body, {"bold": true, "c": look.DOWN})
		p.bar(x1, by, m.c1, m.bar, 0.0, look.DOWN)
	elif down:
		p.icon("sign-wound", x1, hy + roundi((hh - m.sign) / 2.0), m.sign, look.DOWN)
		var time: String = look.clock(look.num(me, "left"))
		var tw: int = look.wide(time, m.big, true)
		p.text("bleed.word", x1 + m.sign + 8, hy, m.c1 - m.sign - 14 - tw, hh, look.say("card.down"), m.body, {"bold": true, "c": look.DOWN})
		p.text("bleed.time", x1 + m.c1 - tw, hy, tw, hh, time, m.big, {"bold": true, "a": "right"})
		p.bar(x1, by, m.c1, m.bar, look.num(me, "left") / s.longest("me", look.num(me, "left")), look.DOWN)
	else:
		var most := maxf(1.0, look.num(me, "most", 100.0))
		var has := clampf(look.num(me, "health"), 0.0, most)
		var now := str(ceili(has))
		var of: String = look.say("card.of", {"most": roundi(most)})
		var w2: int = look.wide(of, m.body)
		var w1: int = look.wide(now, m.big, true)
		p.icon("sign-heart", x1, hy + roundi((hh - m.sign) / 2.0), m.sign, look.HEALTH)
		p.text("health.word", x1 + m.sign + 8, hy, m.c1 - m.sign - 16 - w1 - w2, hh, look.say("card.health"), m.body, {"c": look.SOFT})
		p.text("health.now", x1 + m.c1 - w2 - w1 - 4, hy, w1, hh, now, m.big, {"bold": true, "a": "right"})
		p.text("health.most", x1 + m.c1 - w2, hy + roundi(m.big * 0.12), w2, hh, of, m.body, {"c": look.SOFT, "a": "right"})
		p.bar(x1, by, m.c1, m.bar, has / most, look.HEALTH)
		# Breath: a thin line without a number, always there.
		var bh: int = (4 if m.bar >= 12 * m.one else 3) * m.one
		var b_y: int = by + m.bar + 3 * m.one
		p.block(x1, b_y, m.c1, bh, look.HEALTH_OFF)
		p.block(x1, b_y, roundf(m.c1 * clampf(look.num(me, "breath", 1.0), 0.0, 1.0)), bh, look.BREATH)

	# conditions, the worst first, as many as fit
	var state_list := []
	var wounds := int(look.num(me, "wounds"))
	if wounds > 0:
		state_list.append(["wound", look.say("card.wound") if wounds == 1 else look.say("card.wounds", {"n": wounds})])
	if not down and not dead:
		if state == "grabbed":
			state_list.push_front(["held", look.say("conditions.grabbed")])
		for k in ["bleeding", "wounded", "slow", "tired", "bandaged"]:
			if k in look.list(me, "conditions") and not (k == "wounded" and wounds > 0):
				state_list.append([look.CONDITIONS[k], look.say("conditions." + k)])
		for k in look.list(me, "conditions"):
			if k is String and not look.CONDITIONS.has(k):
				state_list.append([k, look.say("conditions." + k)])
	var sx: int = x1
	for i in state_list.size():
		var w: int = look.wide(state_list[i][1], m.small)
		var rest := state_list.size() - i
		var more: String = look.say("card.more", {"n": rest})
		var keep: int = 0 if rest == 1 else look.wide(more, m.small) + 14
		if i >= 2 or sx + m.sign + 6 + w + keep > x1 + m.c1:
			if i > 0:
				p.text("state.more", sx, cy, x1 + m.c1 - sx, ch, more, m.small, {"c": look.SOFT})
				break
			w = m.c1 - m.sign - 6 - keep
		var ill: String = state_list[i][0]
		if look.WORN.has(ill):
			p.icon("thing-" + look.WORN[ill], sx, cy + roundi((ch - m.sign) / 2.0), m.sign, Color.WHITE, 48.0)
		else:
			p.icon("sign-" + ill if ill in look.CONDITIONS.values() else "sign-wound", sx, cy + roundi((ch - m.sign) / 2.0), m.sign, look.DOWN if ill == "held" or ill == "wound" and (down or dead) else look.WARN)
		p.text("state.%d" % i, sx + m.sign + 6, cy, w, ch, state_list[i][1], m.small)
		sx += m.sign + 6 + w + 14 if not look.small_one else m.sign + 6 + w + 12
	p.block(x1 + m.c1 + 9, top + P + 2, 1, m.h - 2 * P - 4, look.SEAM)

	var x2: int = x1 + m.c1 + 20
	if dead:
		var yy := y0
		yy += p.lines("dead.1", x2, yy, m.c2, look.say("card.dead_1"), m.body) + 6
		p.lines("dead.2", x2, yy, m.c2, look.say("card.dead_2"), m.body, {"c": look.SOFT, "most": 3})
	elif down:
		_help(x2, y0)
	elif not car.is_empty():
		_car(car, x2, y0, by, hh, cy, ch)
	else:
		_weapon(x2, y0, cy + ch)
	p.done()


## Lying on the ground: what can still be done, best first.
func _help(x2: int, y0: int) -> void:
	var look = s.look
	var m: Dictionary = look.m
	if s.me.get("comes_round") is bool and s.me.comes_round:
		p.text("help.title", x2, y0, m.c2, m.L, look.say("card.round"), m.body, {"bold": true})
		p.text("help.round", x2, y0 + m.L + 6, m.c2, m.LS, look.say("card.round_more"), m.small, {"c": look.SOFT})
		return
	var rows := []
	var stim: int = s.stim_at()
	if stim >= 0:
		rows.append(["shot", str(stim + 1), look.say("things.stim.name"), look.say("card.shot")])
	rows.append(["call", s.key_name("call"), look.say("orders.call.name"), look.say("card.call") if look.worded else look.say("card.call_short")])
	if stim < 0:
		rows.append(["crawl", s.key_name("move"), look.say("card.crawl"), look.say("card.crawl_more")])
	var gap := 6 if look.small_one else 12
	var y := y0
	p.text("help.title", x2, y, m.c2, m.L, look.say("card.again"), m.body, {"c": look.SOFT})
	y += m.L + gap
	for r in rows:
		var k: int = p.key("help.%s.key" % r[0], x2, y + roundi((m.L - look.lh(m.key)) / 2.0), r[1], {"edge": look.CAN, "c": look.CAN})
		p.text("help." + r[0], x2 + k + 10, y, m.c2 - k - 10, m.L, r[2], m.body, {"bold": true})
		p.text("help.%s.more" % r[0], x2 + k + 10, y + m.L, m.c2 - k - 10, m.LS, r[3], m.small, {"c": look.SOFT})
		p.spot("help." + r[0], x2, y, m.c2, m.L + m.LS)
		y += m.L + m.LS + gap


func _weapon(x2: int, y0: int, bottom: int) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var weapon: Dictionary = look.dict(s.me, "weapon")
	var id: String = look.text(weapon, "id")
	var ways: Array = look.list(weapon, "ways")
	var d := 10 if look.small_one else 16 if look.tall_one else 12
	d = roundi(d * maxf(1.0, m.H / 1080.0)) if m.one > 1 else d
	var tx: int = x2 + d + 10
	var y3: int = bottom - m.LS
	var y2: int = y3 - m.L
	var y1: int = y2 - m.L - (5 if look.small_one else 10)
	var wh: int = y1 - y0 - (4 if look.small_one else 8)
	var r2: int = x2 + m.c2
	var shoots: bool = weapon.has("clip") or look.num(weapon, "rounds") > 0 or look.num(weapon, "spare") > 0
	if id in ["", "hands"]:
		p.lines("weapon.name", x2, y1, m.c2, look.say("card.nothing"), m.body, {"c": look.SOFT, "most": 2})
	else:
		var part: Rect2 = look.WEAPON_PART.get(id, Rect2(0, 0, 120, 52))
		if look.weapon_art(id) != "":
			var most_w := roundi(m.c2 * (0.62 if id == "pistol_long" else 0.52 if shoots else 0.66))
			var ww := mini(roundi(wh * part.size.x / part.size.y), most_w)
			p.picture(look.weapon_art(id), part, x2, y0, ww, wh)
		p.spot("weapon", x2, y0, m.c2, bottom - y0)
	if shoots:
		var now := str(int(look.num(weapon, "rounds")))
		var rest: String = look.say("card.rest", {"n": int(look.num(weapon, "spare"))})
		var n1: int = look.wide(now, m.num, true)
		var n2: int = look.wide(rest, m.body)
		var nh: int = look.lh(m.num)
		p.text("ammo.now", r2 - n2 - n1 - 6, y0, n1, nh, now, m.num, {"bold": true, "a": "right", "c": look.OFF if weapon.get("reloading") is bool and weapon.reloading else look.TEXT if look.num(weapon, "rounds") > 0 else look.DOWN})
		p.text("ammo.rest", r2 - n2, y0 + roundi(m.num * 0.14), n2, nh, rest, m.body, {"c": look.SOFT, "a": "right"})
	var other: String = look.text(look.dict(s.me, "other"), "id")
	if other != "":
		var kh: int = look.lh(m.key)
		var sw := roundi(m.sign * 2.6)
		var sy: int = y0 + wh - kh
		var tab: String = look.say("keys.tab")
		var kw: int = p.key("", 0, 0, tab, {"measure": true})
		p.key("other.key", r2 - sw - 6 - kw, sy, tab)
		if look.weapon_art(other) != "":
			p.picture(look.weapon_art(other), look.WEAPON_PART[other], r2 - sw, sy, sw, kh, {"middle": true, "right": true})
		p.spot("other", r2 - sw - 6 - kw, sy, sw + 6 + kw, kh)
	if id in ["", "hands"]:
		return
	p.text("weapon.name", tx, y1, m.c2 - d - 10, m.L, look.say("weapons.%s.name" % id), m.body, {"bold": true})
	var a := y1 + roundi((m.L - d) / 2.0)
	if ways.is_empty():
		p.block(x2, a, d, d, look.TEXT)
		var gives := ""                    # what it is good for, where the next step would stand
		for k in ["gain", "same"]:
			if gives == "" and look.has("weapons.%s.%s" % [id, k]):
				gives = look.say("weapons.%s.%s" % [id, k])
		p.text("weapon.gives", tx, y2, m.c2 - d - 10, m.L, gives, m.body, {"c": look.SOFT})
		return
	var missing: String = look.text(weapon, "missing")
	var ready := missing == ""             # the parts are there
	var next: String = look.say("card.next_two")
	if ways.size() == 1:
		next = look.say("card.next", {"weapon": look.say("weapons.%s.name" % str(ways[0]))})
	elif look.wide(next, m.body) > m.c2 - d - 10:
		next = look.say("card.next_two_short")
	p.text("step.next", tx, y2, m.c2 - d - 10, m.L, next, m.body)
	var c: Color = look.CAN if ready else look.WARN
	var small: int = m.sign - 4 * m.one
	p.icon("sign-have" if ready else "sign-missing", tx, y3 + roundi((m.LS - small) / 2.0), small, c)
	var what: String = look.thing_name(missing) if not ready else ""
	var needs: String = look.say("card.ready") if ready else look.say("card.needs_bench" if look.worded else "card.needs", {"what": what.to_lower() if what.length() > 1 else what})
	p.text("step.needs", tx + m.sign + 2, y3, m.c2 - d - 10 - m.sign - 2, m.LS, needs, m.small, {"c": look.TEXT if ready else look.WARN})
	var b := y2 + roundi((m.L - d) / 2.0)
	p.block(x2 + d / 2 - 1, a + d, 2, b - a - d, Color("6c746d"))
	p.block(x2, a, d, d, look.TEXT)
	p.frame(x2, b, d, d, look.CAN if ready else Color("8f978f"))


## In a car: its seats from above, who sits where, what it still stands.
func _car(car: Dictionary, x2: int, y0: int, by: int, hh: int, cy: int, ch: int) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var vh: int = m.h - 2 * m.pad
	var vw := roundi(vh * 76.0 / 140.0 / 2.0) * 2
	var u := vh / 140.0
	p.block(x2 + 6 * u, y0 + 13 * u, 64 * u, 116 * u, Color("59605c"))
	p.block(x2 + 14 * u, y0 + 6 * u, 48 * u, 130 * u, Color("59605c"))
	p.plate(x2 + 5 * u, y0 + 5 * u, 66 * u, 132 * u, Color("59605c"), Color("8d948e"), {"cut": roundi(9 * u), "which": "tl tr br bl", "open": true})
	p.block(x2 + 15 * u, y0 + 24 * u, 46 * u, 13 * u, Color("2b3234"))
	p.block(x2 + 12 * u, y0 + 112 * u, 52 * u, 16 * u, Color("474d4a"))
	p.block(x2 + 1 * u, y0 + 28 * u, 4 * u, 8 * u, Color("8d948e"))
	p.block(x2 + 71 * u, y0 + 28 * u, 4 * u, 8 * u, Color("8d948e"))
	var seats: Array = look.list(car, "seats")
	for i in mini(4, maxi(1, seats.size())):
		var x := x2 + (14 if i % 2 == 0 else 42) * u
		var y := y0 + (46 if i < 2 else 82) * u
		var who = seats[i] if i < seats.size() and seats[i] is String and seats[i] != "" else null
		var mine: bool = who is String and who == look.text(s.me, "id")
		p.block(x, y, 20 * u, 26 * u, Color("151a1b"))
		p.frame(x, y, 20 * u, 26 * u, Color("edebe0") if mine else Color("7e867f") if who is String else Color("4a514c"), 2 if mine else 1)
		if mine:
			p.icon("me", x + 3 * u, y + 6 * u, 14 * u)
		elif who is String and s.patch_of(who) != "":
			p.icon("patch-" + s.patch_of(who), x + 4 * u, y + 7 * u, 12 * u)
	var x3: int = x2 + vw + 14
	var w3: int = x2 + m.c2 - x3
	var yy := y0
	p.text("car.name", x3, yy, w3, look.lh(m.name), look.say("cars." + look.text(car, "kind", "small_car")), m.name, {"bold": true})
	yy += look.lh(m.name) + 2
	var drives: bool = not seats.is_empty() and seats[0] is String and seats[0] == look.text(s.me, "id")
	p.text("car.you", x3, yy, w3, m.L, look.say("car.drive" if drives else "car.ride"), m.body, {"c": look.SOFT})
	var most := maxf(1.0, look.num(car, "most", 100.0))
	var has := clampf(look.num(car, "health", most), 0.0, most)
	var now := str(ceili(has))
	var of: String = look.say("card.of", {"most": roundi(most)})
	var w1: int = look.wide(now, m.big, true)
	var w2: int = look.wide(of, m.body)
	var r2: int = x2 + m.c2
	var hy: int = by - hh - 2
	p.text("car.now", r2 - w2 - w1 - 4, hy, w1, hh, now, m.big, {"bold": true, "a": "right"})
	p.text("car.most", r2 - w2, hy + roundi(m.big * 0.12), w2, hh, of, m.body, {"c": look.SOFT, "a": "right"})
	if w3 - w1 - w2 > look.wide(look.say("car.state"), m.body) + 8:
		p.text("car.word", x3, hy, w3 - w1 - w2 - 8, hh, look.say("car.state"), m.body, {"c": look.SOFT})
	p.bar(x3, by, w3, m.bar, has / most, look.HEALTH)
	var loud: bool = car.get("loud") is bool and car.loud
	p.icon("sign-ear", x3, cy + roundi((ch - m.sign) / 2.0), m.sign, look.WARN if loud else look.OFF)
	p.text("car.loud", x3 + m.sign + 6, cy, w3 - m.sign - 6, ch, look.say("car.loud" if loud else "car.off"), m.small)


func _pressed(id: String, button: int) -> void:
	if s.asking == "pocket" and id == "face":
		s.place_given(Vector2.INF, s.look.text(s.me, "id"))
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	match id:
		"other": s.swap()
		"weapon": s.open_ways()
		"ability": s.ability()
		"face": s.press_face()
		"traits": s.show_traits()
		"help.shot": s.use_pocket(s.stim_at())
		"help.call": s.order("call")
		"help.crawl": s.order("move")
