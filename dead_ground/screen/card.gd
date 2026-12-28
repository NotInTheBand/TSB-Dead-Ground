extends RefCounted
## The card in the middle, for whoever is chosen first: face, name, role, health, breath, conditions, and on its right half
## the weapon with the torch, the car's seats, or what can be done while lying on the ground. A hired man has less on it:
## what he is about, his weapon and whether he shoots. Nobody chosen: no card (screen/own.gd has the strip).

var s                       # screen.gd
var p                       # the sheet
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(_pressed)


## How wide a name may be on the tape.
func name_wide() -> int:
	return s.look.m.c1 - _tag() - 24


## The dog tag's width. Without one the tape goes all the way.
func _tag() -> int:
	return roundi(s.look.m.tape * 0.78) if s.who_shows() == s.my_id() and s.me.get("tag", true) not in [false, null, ""] else -8


func show(fresh: bool) -> void:
	var me: Dictionary = s.me
	var look = s.look
	var shown: String = s.who_shows()
	if shown == "" or shown != s.my_id() and s.man(shown).is_empty():
		p.close()
		_last = []
		return
	var now := [shown, s.follows, s.is_folded, s.man(shown), me.get("name"), me.get("role"), roundi(look.num(me, "health")), me.get("most"), me.get("wounds"), snappedf(look.num(me, "breath", 1.0), 0.02),
		me.get("state"), ceili(look.num(me, "left")), me.get("conditions"), me.get("weapon"), me.get("car"), me.get("ability"), me.get("tag"), s.stim_at(), s.torch_at(), s.hurt, s.asking == "ability", p.hovered,
		_nearest_man() if look.text(me, "state") == "down" else []]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	_fill(shown)


func _fill(shown: String) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var me: Dictionary = s.me
	var mine: bool = shown == s.my_id()
	var one: Dictionary = me if mine else s.man(shown)
	var state: String = look.text(one, "state" if mine else "is", "up")
	var left: float = look.num(one, "left")
	var down := state == "down"
	var dead := state == "dead"
	var car: Dictionary = look.dict(me, "car") if mine else {}
	var top: int = s.top
	var cx: int = s.cx
	var P: int = m.pad
	p.begin(Rect2(cx, s.fy, s.cw, m.H - s.fy))
	p.plate(cx, top, s.cw, m.h, look.CARD, look.CARD_EDGE, {"tile": "metal", "lit": look.CARD_LIT, "which": "tl tr"})

	# the face, a photo that stands out above the card
	var fy: int = s.fy
	var fh: int = m.faceh + 8
	p.plate(cx + P, fy, m.face, fh, look.PHOTO, look.TAPE_INK, {"line": 1, "cut": 0, "tile": "paper"})
	p.face(s.painted(shown), cx + P + 4, fy + 4, m.face - 8, fh - 8, "grey" if down or dead else "")
	if down or dead:
		var d := roundi(m.face * 0.3)
		var up: int = look.lh(m.key) + 8 if s.follows == "" else 0      # above "Space Follow"
		p.block(cx + P + 4, fy + fh - d - 12 - up, m.face - 8, d + 8, look.DOWN_FILL)
		p.icon("sign-lost" if dead else "sign-down", cx + P + roundi((m.face - d) / 2.0), fy + fh - d - 8 - up, d, look.DOWN)
	if s.hurt and mine or state == "grabbed":
		p.frame(cx + P, fy, m.face, fh, look.DOWN, 4)
	if s.follows == shown:
		p.corners(cx + P, fy, m.face, fh, 1.5 * m.H / 1080.0 if m.H > 900 else 1.2)
	p.spot("face", cx + P, fy, m.face, fh)
	if s.follows == "":             # how the camera comes back
		var word: String = look.say("hints.follow")
		var kw: int = p.key("", 0, 0, look.say("keys.space"), {"measure": true})
		var ww: int = look.wide(word, m.small)
		var bh: int = look.lh(m.key) + 8
		var bw: int = m.face - 8
		var bx := cx + P + 4
		var y := fy + fh - 4 - bh
		p.block(bx, y, bw, bh, look.INK)
		var at := bx + maxi(4, roundi((bw - kw - 6 - ww) / 2.0))
		p.key("face.key", at, y + 4, look.say("keys.space"), {"edge": look.CAN, "c": look.CAN})
		if kw + 6 + ww + 4 <= bw:
			p.text("face.follow", at + kw + 6, y, ww, bh, word, m.small, {"c": look.CAN if p.hovered == "follow" else look.TEXT})
		p.spot("follow", bx, y, bw, bh)

	# name and role
	var x1: int = s.x1
	var y0: int = top + P
	var tag_w := _tag()
	p.plate(x1, y0, m.c1 - tag_w - 8, m.tape, look.TAPE, Color("5a5842"), {"line": 1, "cut": 0, "tile": "canvas"})
	p.text("name", x1 + 8, y0, m.c1 - tag_w - 24, m.tape, look.tame(one.get("name"), 60), m.name, {"bold": true, "c": look.TAPE_INK})
	p.spot("name", x1, y0, m.c1 - tag_w - 8, m.tape)
	if tag_w > 0:
		p.picture("tag", Rect2(0, 0, 28, 36), x1 + m.c1 - tag_w, y0, tag_w, m.tape, {"middle": true})
	var role: String = look.text(me, "role") if mine else look.text(look.dict(s.kinds, shown), "kind")
	if role != "":
		# a click does what only this role can, as its key does
		var lit: bool = mine and (s.asking == "ability" or look.text(look.dict(me, "ability"), "state") == "on" or p.hovered == "ability")
		var ry: int = y0 + m.tape + (6 if look.tall_one else 4)
		p.text("role", x1, ry, m.c1, m.L, look.say(("roles.%s.name" if mine else "own.kinds.%s") % role), m.body, {"bold": true, "c": look.CAN if lit and not dead and not down else look.TEXT})
		if mine and not dead:
			p.spot("ability", x1, ry, m.c1, m.L)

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
		var time: String = look.clock(left)
		var tw: int = look.wide(time, m.big, true)
		p.text("bleed.word", x1 + m.sign + 8, hy, m.c1 - m.sign - 14 - tw, hh, look.say("card.down" if mine else "own.down"), m.body, {"bold": true, "c": look.DOWN})
		p.text("bleed.time", x1 + m.c1 - tw, hy, tw, hh, time, m.big, {"bold": true, "a": "right"})
		p.bar(x1, by, m.c1, m.bar, left / s.longest("me" if mine else "own." + shown, left), look.DOWN)
	else:
		var most := maxf(1.0, look.num(one, "most", 100.0) if mine else 100.0)
		var has := clampf(look.num(one, "health"), 0.0, most)
		var now := str(ceili(has))
		var of: String = look.say("card.of", {"most": roundi(most)})
		var w2: int = look.wide(of, m.body)
		var w1: int = look.wide(now, m.big, true)
		p.icon("sign-heart", x1, hy + roundi((hh - m.sign) / 2.0), m.sign, look.HEALTH)
		p.text("health.word", x1 + m.sign + 8, hy, m.c1 - m.sign - 16 - w1 - w2, hh, look.say("card.health"), m.body, {"c": look.SOFT})
		p.text("health.now", x1 + m.c1 - w2 - w1 - 4, hy, w1, hh, now, m.big, {"bold": true, "a": "right"})
		p.text("health.most", x1 + m.c1 - w2, hy + roundi(m.big * 0.12), w2, hh, of, m.body, {"c": look.SOFT, "a": "right"})
		p.bar(x1, by, m.c1, m.bar, has / most, look.HEALTH)
		if mine:                    # breath: a thin line without a number, always there
			var bh: int = (4 if m.bar >= 12 * m.one else 3) * m.one
			var b_y: int = by + m.bar + 3 * m.one
			p.block(x1, b_y, m.c1, bh, look.HEALTH_OFF)
			p.block(x1, b_y, roundf(m.c1 * clampf(look.num(me, "breath", 1.0), 0.0, 1.0)), bh, look.BREATH)

	# conditions, the worst first, as many as fit
	var state_list := []
	var wounds := int(look.num(me, "wounds")) if mine else 0
	if not mine:                    # what a hired man is about
		if not down and not dead:
			state_list.append(["held", look.say("conditions.grabbed")] if state == "grabbed" else ["legs", look.say("own." + look.text(one, "does", "come"))])
	elif wounds > 0:
		state_list.append(["wound", look.say("card.wound") if wounds == 1 else look.say("card.wounds", {"n": wounds})])
	if mine and not down and not dead:
		if state == "grabbed":
			state_list.push_front(["held", look.say("conditions.grabbed")])
		for k in ["bleeding", "wounded", "slow", "tired", "bandaged"]:
			if k in look.list(me, "conditions") and not (k == "wounded" and wounds > 0):
				state_list.append([look.CONDITIONS[k], look.say("conditions." + k)])
		for k in look.list(me, "conditions"):
			if k is String and k != "torch" and not look.CONDITIONS.has(k):   # the torch has a place of its own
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
			p.icon("sign-" + ill if ill == "legs" or ill in look.CONDITIONS.values() else "sign-wound", sx, cy + roundi((ch - m.sign) / 2.0), m.sign, look.TEXT if ill == "legs" else look.DOWN if ill == "held" or ill == "wound" and (down or dead) else look.WARN)
		p.text("state.%d" % i, sx + m.sign + 6, cy, w, ch, state_list[i][1], m.small, {"c": look.DOWN if ill == "held" else look.TEXT})
		sx += m.sign + 6 + w + 14 if not look.small_one else m.sign + 6 + w + 12
	p.block(x1 + m.c1 + 9, top + P + 2, 1, m.h - 2 * P - 4, look.SEAM)

	var x2: int = x1 + m.c1 + 20
	if dead and mine:
		var yy := y0
		yy += p.lines("dead.1", x2, yy, m.c2, look.say("card.dead_1"), m.body) + 6
		p.lines("dead.2", x2, yy, m.c2, look.say("card.dead_2"), m.body, {"c": look.SOFT, "most": 3})
	elif down and mine:
		_help(x2, y0)
	elif not car.is_empty():
		_car(car, x2, y0, by, hh, cy, ch)
	elif not dead:
		_weapon(one, shown, mine, x2, y0, cy, ch)
	p.done()


## The hired man who could come first: [name, metres]. None: [].
func _nearest_man() -> Array:
	var look = s.look
	var here: Vector2 = look.place(s.me.get("at"))
	var best := []
	for one in s.men():
		var there: Vector2 = look.place(one.get("at"))
		if look.text(one, "is", "up") == "up" and here.is_finite() and there.is_finite() and (best.is_empty() or here.distance_to(there) < best[1]):
			best = [look.tame(one.get("name"), 40), here.distance_to(there)]
	return [best[0], maxi(1, roundi(best[1]))] if not best.is_empty() else []


## Lying on the ground: the two best things that can still be done.
func _help(x2: int, y0: int) -> void:
	var look = s.look
	var m: Dictionary = look.m
	if s.me.get("comes_round") is bool and s.me.comes_round:
		p.text("help.title", x2, y0, m.c2, m.L, look.say("card.round"), m.body, {"bold": true})
		p.lines("help.round", x2, y0 + m.L + 6, m.c2, look.say("card.round_more"), m.small, {"c": look.SOFT, "most": 2})
		return
	var rows := []
	var stim: int = s.stim_at()
	if stim >= 0:
		rows.append(["shot", str(stim + 1), look.say("things.stim.name"), look.say("card.shot" if look.worded else "card.shot_short")])
	var man := _nearest_man()
	if not man.is_empty():
		rows.append(["friend", "", look.say("card.friend", {"name": look.apart(man[0]), "n": man[1]}), look.say("card.friend_more" if look.worded else "card.friend_short", {"key": s.key_name("help")})])
	rows.append(["call", s.key_name("call"), look.say("orders.call.name"), look.say("card.call") if look.worded else look.say("card.call_short")])
	rows.append(["crawl", s.key_name("move"), look.say("card.crawl"), look.say("card.crawl_more")])
	p.text("help.title", x2, y0, m.c2, m.L, look.say("card.again"), m.body, {"c": look.SOFT})
	var both: int = m.L + m.LS
	for i in 2:
		var r: Array = rows[i]
		var y: int = m.H - m.pad - both if i == 1 else y0 + m.L + (3 if look.small_one else 8)
		var k: int = m.sign
		if r[1] == "":
			p.icon("sign-help", x2, y + roundi((m.L - m.sign) / 2.0), m.sign, look.CAN)
		else:
			k = p.key("help.%s.key" % r[0], x2, y + roundi((m.L - look.lh(m.key)) / 2.0), r[1], {"edge": look.CAN, "c": look.CAN})
		k = maxi(k, m.sign) + 10
		p.text("help." + r[0], x2 + k, y, m.c2 - k, m.L, r[2], m.body, {"bold": true})
		p.text("help.%s.more" % r[0], x2 + k, y + m.L - 2, m.c2 - k, m.LS, r[3], m.small, {"c": look.SOFT})
		p.spot("help." + r[0], x2, y, m.c2, both)


## The weapon with its rounds, and in the last line the torch, or whether a hired man shoots.
func _weapon(one: Dictionary, shown: String, mine: bool, x2: int, y0: int, cy: int, ch: int) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var weapon: Dictionary = look.dict(s.me, "weapon") if mine else {}
	var id: String = look.text(weapon, "id") if mine else {"sniper": "rifle_sniper", "gunner": "machine_gun"}.get(look.text(look.dict(s.kinds, shown), "kind"), "rifle")
	var r2: int = x2 + m.c2
	var has_all: bool = mine and not look.list(weapon, "ways").is_empty() and look.text(weapon, "missing") == ""      # the parts are in the bag
	var ny: int = cy - m.L - (0 if look.small_one else 2)
	var sy: int = ny - m.LS if has_all else ny
	var room: int = sy - y0 - 4
	var n1 := -14
	var n2 := 0
	if not mine or weapon.has("clip") or look.num(weapon, "rounds") > 0 or look.num(weapon, "spare") > 0:
		var rounds := int(look.num(weapon if mine else one, "rounds"))
		var rest: String = look.say("card.rest", {"n": int(look.num(weapon, "spare") if mine else look.num(one, "most"))})
		n1 = look.wide(str(rounds), m.num, true)
		n2 = look.wide(rest, m.body)
		var nh: int = look.lh(m.num)
		p.text("ammo.now", r2 - n2 - n1 - 6, y0, n1, nh, str(rounds), m.num, {"bold": true, "a": "right", "c": look.OFF if weapon.get("reloading") is bool and weapon.reloading else look.TEXT if rounds > 0 else look.DOWN})
		p.text("ammo.rest", r2 - n2, y0 + roundi(m.num * 0.14), n2, nh, rest, m.body, {"c": look.SOFT, "a": "right"})
	if id in ["", "hands"]:
		p.lines("weapon.name", x2, y0, m.c2, look.say("card.arms_full" if look.text(s.me, "hands") != "" else "card.nothing"), m.body, {"c": look.SOFT, "most": 2})
	else:
		var part: Rect2 = look.WEAPON_PART.get(id, Rect2(0, 0, 120, 52))
		var ww: int = roundi(m.c2 * (0.8 if id == "machine_gun" else 1.0)) if not mine else mini(roundi(room * part.size.x / part.size.y), m.c2 - n1 - n2 - 14)
		var hh := roundi(ww * part.size.y / part.size.x)
		if look.WEAPON_PART.has(id):
			p.picture("weapon-" + id, part, x2, y0 + mini(4, roundi((room - hh) / 2.0)) if mine else sy - hh - 2, ww, hh)
		p.text("weapon.name", x2, sy, m.c2, m.L, look.say("weapons.%s.name" % id) if mine else look.say("own.guns." + look.text(look.dict(s.kinds, shown), "kind", "rifleman")), m.body, {"bold": true})
		if has_all:
			p.icon("sign-have", x2, sy + m.L + roundi((m.LS - m.sign + 4) / 2.0), m.sign - 4, look.CAN)
			p.text("step.ready", x2 + m.sign + 2, sy + m.L, m.c2 - m.sign - 2, m.LS, look.say("card.ready" if look.worded else "card.ready_short"), m.small)
		if mine:
			p.spot("weapon", x2, y0, m.c2, cy - y0)
	if not mine:
		var free: bool = one.get("fire") is bool and one.fire
		p.icon("sign-attack", x2, cy + roundi((ch - m.sign) / 2.0), m.sign, look.TEXT if free else look.OFF)
		p.text("fire", x2 + m.sign + 6, cy, m.c2 - m.sign - 6, ch, look.say("own.at_will" if free else "own.holds_fire"), m.small)
	elif s.torch_at() >= 0:
		var on: bool = s.is_torch_on()
		var x := x2
		if not s.is_folded:         # the hint with its key rests meanwhile
			x += 8 + p.key("torch.key", x2, cy + roundi((ch - look.lh(m.key)) / 2.0), s.key_name("torch"))
		p.icon("sign-torch_on" if on else "sign-torch_off", x, cy + roundi((ch - m.sign - 4) / 2.0), m.sign + 4, look.LAMP if on else look.SOFT)
		var w: int = p.onoff("torch.is", r2, cy, ch, on, m.small, look.LAMP)
		p.text("torch.word", x + m.sign + 10, cy, r2 - w - 4 - x - m.sign - 10, ch, look.say("hints.torch"), m.body, {"c": look.LAMP if on or p.hovered == "torch" else look.TEXT})
		p.spot("torch", x2, cy, m.c2, ch)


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
	p.text("car.name", x3, yy, w3, look.lh(m.name), look.say("cars." + look.text(car, "kind", "small_car")), m.name if look.worded else m.body, {"bold": true})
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
	var shown: String = s.who_shows()
	if s.asking == "pocket" and id == "face" and shown == s.my_id():
		s.place_given(Vector2.INF, shown)
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	match id:
		"weapon": s.open_ways()
		"torch": s.torch()
		"ability": s.ability()
		"face": s.press_own(shown, Input.is_key_pressed(KEY_SHIFT))
		"follow": s.own_pressed.emit(shown, true, false)
		"help.shot": s.use_pocket(s.stim_at())
		"help.call": s.order("call")
		"help.crawl": s.order("move")
