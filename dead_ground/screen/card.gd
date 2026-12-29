extends RefCounted
## One's own person on the bar: photo, name, health, wounds and plates on a dark paper, beside it the weapon with its rounds, or
## the car one sits in. Who lies on the ground has a tag with the time, what can still be done, and who could come.
## It is always one's own person, whoever is chosen: one's people stand in the list at the right (screen/own.gd).

var s                       # screen.gd
var p                       # the sheet
var k                       # draws on it
var _last := []
var _clips := {}


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)


func show(fresh: bool) -> void:
	var me: Dictionary = s.me
	var look = s.look
	var now := [s.chosen, s.follows, me.get("name"), me.get("role"), roundi(look.num(me, "health")), me.get("most"), me.get("wounds"), snappedf(look.num(me, "breath", 1.0), 0.02),
		me.get("state"), ceili(look.num(me, "left")), me.get("conditions"), me.get("weapon"), me.get("other"), _of_car(), me.get("ability"), me.get("vest"), me.get("hands"), s.stim_at(), s.hurt,
		s.asking == "ability", p.hovered, s.vest.blinks(0), s.vest.blinks(1), _nearest() if look.text(me, "state") == "down" else []]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	k.begin(p, s.b)
	var state: String = look.text(me, "state", "up")
	if state in ["down", "dead"]:
		_lies(state == "dead")
	elif s.bar.less:
		_line()
	else:
		if look.dict(me, "car").is_empty():
			_paper()
			_weapon()
		else:
			_car(look.dict(me, "car"))
	k.done()


## What the bar shows of the car: its speed only as far as the number changes.
func _of_car() -> Array:
	var car: Dictionary = s.look.dict(s.me, "car")
	return [] if car.is_empty() else [car.get("kind"), car.get("health"), roundi(s.look.num(car, "speed") * 3.6), car.get("loud"), car.get("side"), car.get("engine"), car.get("starting"), car.get("seats"), s.verb_for(["off", "start"])]


## "Show less": who one is, what is wrong, the plates and the weapon in one line. What finds no room is left out, the wound last.
func _line() -> void:
	var look = s.look
	var me: Dictionary = s.me
	var g: Dictionary = s.bar
	var bad: bool = s.hurt or look.text(me, "state") == "grabbed"
	var x: float = g.paper
	k.photo(s.photo_of(s.my_id()), x, 1017, 50, 58, {"colour": true, "frame": look.DOWN if bad else look.CAN if p.hovered == "face" else look.GREY_FRAME})
	k.spot("face", x, 1010, 54, 68)
	x += 62
	var name_: String = look.tame(me.get("name"), 60)
	var nw := minf(k.wide(name_, k.px(20.0, 36.0), {"bold": true}) + 3, lerpf(190, 110, g.tight))
	k.text("name", x, 1028, nw, 36, name_, 20.0, {"bold": true, "c": look.TEXT, "edge": true})
	k.spot("name", x, 1022, nw, 46)
	x += nw + 14
	var most := maxf(1.0, look.num(me, "most", 100.0))
	var has := ceili(clampf(look.num(me, "health"), 0.0, most))
	var low: bool = has < look.LOW * most / 100.0
	var hw: float = k.wide(str(has), k.px(44.0, 60.0), {"bold": true}) + 3
	k.text("health.now", x, 1016, hw, 60, str(has), 44.0, {"bold": true, "c": look.DOWN if low else look.TEXT, "edge": true})
	if low:
		k.stroke(x - 2, 1070, hw + 4, look.RED_LINE)
	x += hw + 14
	var end: float = g.gun - 14
	var car: Dictionary = look.dict(me, "car")
	var plates: float = 0.0 if s.vest.worn() == "" else 68.0          # their two pictures always have room
	var ills := _ills()
	for i in ills.size():
		var c: Color = look.DOWN if ills[i][2] else look.SOFT
		var wide: float = 26.0 + k.wide(ills[i][1], k.px(18.0, 30.0), {"bold": ills[i][2]}) + 3
		var bare: bool = x + wide > end - plates
		if bare and x + 24 > end - plates:
			break
		if look.WORN.has(ills[i][0]):
			k.sign_("thing-" + look.WORN[ills[i][0]], x, 1035, 21, Color.WHITE, 48.0)
		else:
			k.sign_("sign-" + ills[i][0], x, 1035, 21, c)
		if bare:
			x += 28
			continue
		k.text("state.%d" % i, x + 26, 1031, wide - 26, 30, ills[i][1], 18.0, {"bold": ills[i][2], "c": c, "edge": true})
		x += wide + 12
	if plates > 0.0:
		var from := x
		for i in 2:
			var how: String = s.vest.plates()[i]
			var said: String = look.say("card.short.%s.%s" % [["front", "back"][i], how])
			var wide: float = 30.0 + k.wide(said, k.px(18.0, 30.0)) + 3
			k.sign_("plate-" + how, x, 1033, 26, look.CAN if s.vest.blinks(i) else Color.WHITE, 48.0)
			if x + wide <= end - (34.0 if i == 0 else 0.0):
				k.text("plate.%d" % i, x + 30, 1031, wide - 30, 30, said, 18.0, {"c": look.CAN if s.vest.blinks(i) or p.hovered == "chest" else look.TEXT, "edge": true})
				x += wide + 10
			else:
				x += 34
		k.spot("chest", from - 4, 1016, x - from, 60)
	x = g.gun
	if not car.is_empty():
		k.parts("car.name", x, 1028, 36, [[look.say("cars." + look.text(car, "kind", "small_car")), true, look.TEXT], ["%d/%d" % [ceili(look.num(car, "health")), ceili(look.num(car, "most", 100.0))], true, look.TEXT]], 18.0, {"most": g.pockets - x - 12, "edge": true})
		return
	var weapon: Dictionary = look.dict(me, "weapon")
	var id: String = look.text(weapon, "id")
	if id in ["", "hands"]:
		k.text("weapon.name", x, 1028, g.pockets - x - 12, 36, look.say("card.arms_full" if look.text(me, "hands") != "" else "card.nothing"), 18.0, {"c": look.SOFT, "edge": true})
		return
	k.thing(id, x + 44, 1043, 88, {"turn": -4.0, "lit": p.hovered == "weapon", "high": 60.0})
	k.spot("weapon", x, 1012, g.gun_w, 66)
	if weapon.has("clip") or look.num(weapon, "rounds") > 0 or look.num(weapon, "spare") > 0 or _clip(id) > 0:
		var rounds := int(look.num(weapon, "rounds"))
		var few: bool = rounds <= mini(3, _clip(id) / 2)
		var rw: float = k.wide(str(rounds), k.px(38.0, 56.0), {"bold": true}) + 3
		k.text("ammo.now", x + 100, 1016, rw, 56, str(rounds), 38.0, {"bold": true, "c": look.DOWN if few else look.TEXT, "edge": true})
		if few:
			k.stroke(x + 98, 1068, rw + 4, look.RED_LINE)
		k.parts("ammo.rest", x + 100 + rw + 12, 1030, 32, [[str(int(look.num(weapon, "spare"))), true, look.TEXT], [look.say("card.with_you"), false, look.TEXT]], 18.0, {"most": g.pockets - x - rw - 118, "edge": true})


func _photo(x: float, w: float, h: float, y := 872.0) -> void:
	var look = s.look
	var state: String = look.text(s.me, "state", "up")
	var bad: bool = s.hurt or state == "grabbed"
	k.photo(s.photo_of(s.my_id()), x, y, w, h, {"colour": true, "turn": -1.4, "frame": look.DOWN if bad else look.CAN if p.hovered in ["face", "follow"] else look.GREY_FRAME, "dead": state in ["down", "dead"]})
	k.spot("face", x, y, w, h)
	if s.follows == s.my_id() and s.my_id() in s.chosen:
		return
	# how one comes back to one's own person
	k.dark(x + 2, y + h - 36, w - 4, 34, {"shadow": 0.0, "slack": 1.0, "open": true})
	k.parts("face.key", x + 10, y + h - 34, 30, [[look.say("keys.own"), true, look.CAN], [look.say("hints.follow" if s.my_id() in s.chosen else "hints.choose"), false, look.TEXT]], 18.0, {"most": w - 18})
	k.spot("follow", x + 2, y + h - 36, w - 4, 34)


func _paper() -> void:
	var look = s.look
	var me: Dictionary = s.me
	var g: Dictionary = s.bar
	var x: float = g.paper
	var w: float = g.paper_w
	k.turn(-0.5, x + w / 2.0, 975)
	k.dark(x, 862, w, 230)
	var pw := lerpf(152, 114, g.tight)
	_photo(x + 9, pw, lerpf(198, 178, g.tight))
	k.turn(-0.5, x + w / 2.0, 975)
	var tx := x + pw + lerpf(36, 20, g.tight)
	var tw := x + w - 10 - tx
	k.patch(tx - 13, 866, 1.5, 222, Color(1, 1, 1, 0.07))
	# name and role
	var n: int = k.px(20.0, 28.0)
	var name_: String = look.tame(me.get("name"), 60)
	var role: String = look.say("roles.%s.name" % look.text(me, "role")) if look.text(me, "role") != "" else ""
	var nw := minf(k.wide(name_, n, {"bold": true}) + 3, tw - (minf(k.wide(role, k.px(18.0, 26.0)) + 14, tw * 0.45) if role != "" else 0.0))
	k.text("name", tx, 874, nw, 28, name_, 20.0, {"bold": true, "c": look.TEXT})
	k.spot("name", tx, 874, nw, 28)
	if role != "":
		var lit: bool = s.asking == "ability" or look.text(look.dict(me, "ability"), "state") == "on" or p.hovered == "ability"
		k.text("role", tx + nw + 10, 875, tw - nw - 10, 27, role, 18.0, {"c": look.CAN if lit else look.SOFT})
		k.spot("ability", tx + nw + 8, 874, tw - nw - 8, 28)
	# health, large
	var most := maxf(1.0, look.num(me, "most", 100.0))
	var has := ceili(clampf(look.num(me, "health"), 0.0, most))
	var low: bool = has < look.LOW * most / 100.0
	var hw: float = k.wide(str(has), k.px(84.0, 88.0), {"bold": true}) + 4
	k.text("health.now", tx, 899, hw, 88, str(has), 84.0, {"bold": true, "c": look.DOWN if low else look.TEXT})
	if low:
		k.stroke(tx - 2, 981, hw + 6, look.RED_LINE)
	var ills := _ills()
	var ix := tx + maxf(hw + 12, lerpf(118, 100, g.tight))
	for i in mini(3, ills.size()):
		var y := 906 + i * 28
		if i == 2 and ills.size() > 3:
			k.text("state.more", ix, y, tx + tw - ix, 27, look.say("card.more", {"n": ills.size() - 2}), 18.0, {"c": look.SOFT})
			break
		var c: Color = look.DOWN if ills[i][2] else look.SOFT
		if look.WORN.has(ills[i][0]):
			k.sign_("thing-" + look.WORN[ills[i][0]], ix, y + 3, 21, Color.WHITE, 48.0)
		else:
			k.sign_("sign-" + ills[i][0], ix, y + 3, 21, c)
		k.text("state.%d" % i, ix + 26, y, tx + tw - ix - 26, 27, ills[i][1], 18.0, {"bold": ills[i][2], "c": c})
	# breath: a line that gets shorter
	k.patch(tx, 990, tw, 2, Color(1, 1, 1, 0.1))
	k.patch(tx, 989, tw * clampf(look.num(me, "breath", 1.0), 0.0, 1.0), 3.5, look.BREATH)
	# the plates, which are the plate carrier's place on the bar
	var lit: bool = p.hovered == "chest" and s.vest.worn() != ""
	if s.vest.worn() == "":
		k.sign_("thing-no_carrier", tx - 2, 1003, 30, look.OFF, 48.0)
		k.text("plate.none", tx + 36, 1004, tw - 36, 28, look.say("vest.none"), 18.0, {"c": look.OFF})
	else:
		for i in 2:
			var how: String = s.vest.plates()[i]
			var y := 998 + i * 34
			var c: Color = look.CAN if lit or s.vest.blinks(i) else look.TEXT
			k.sign_("plate-" + how, tx - 2, y, 30, look.CAN if s.vest.blinks(i) else Color.WHITE, 48.0)
			k.text("plate.%d" % i, tx + 36, y + 1, tw - 36, 28, look.say("card.plates.%s.%s" % [["front", "back"][i], how]), 18.0, {"c": c, "bold": s.vest.blinks(i)})
	k.spot("chest", tx - 6, 996, tw + 6, 72)
	k.turn(0)


## What is wrong with one, the worst first: [sign, word, whether it is bad].
func _ills() -> Array:
	var look = s.look
	var out := []
	var all: Array = look.list(s.me, "conditions")
	var wounds := int(look.num(s.me, "wounds"))
	if look.text(s.me, "state") == "grabbed":
		out.append(["held", look.say("conditions.grabbed"), true])
	if wounds > 0:
		out.append(["wound", look.say("card.wound") if wounds == 1 else look.say("card.wounds", {"n": wounds}), true])
	for c in ["bleeding", "wounded", "slow", "laden", "tired", "bandaged"]:
		if c in all and not (c == "wounded" and wounds > 0):
			out.append([look.CONDITIONS[c], look.say("conditions." + c), c != "bandaged"])
	for c in all:
		if c is String and c != "torch" and c != "grabbed" and not look.CONDITIONS.has(c):      # the torch glows in its pocket
			out.append([c, look.say("conditions." + c), false])
	return out


func _clip(id: String) -> int:
	if _clips.is_empty():
		_clips = s._lib.json("data/weapons")
	return int(s.look.num(s.look.dict(_clips, id), "clip", 0))


## The weapon, how many rounds are in it as cartridges and as a number, and what Tab changes to.
func _weapon() -> void:
	var look = s.look
	var g: Dictionary = s.bar
	var weapon: Dictionary = look.dict(s.me, "weapon")
	var id: String = look.text(weapon, "id")
	var x: float = g.gun + 6
	var w: float = g.gun_w - 10
	var z: float = w / 368.0
	var lit: bool = p.hovered == "weapon"
	var shoots: bool = weapon.has("clip") or look.num(weapon, "rounds") > 0 or look.num(weapon, "spare") > 0 or _clip(id) > 0
	var other: String = look.text(look.dict(s.me, "other"), "id")
	if id in ["", "hands"]:
		k.text("weapon.name", x + 12, 916, w - 24, 60, look.say("card.arms_full" if look.text(s.me, "hands") != "" else "card.nothing"), 20.0, {"lines": 2, "c": look.SOFT, "edge": true})
	else:
		var small: bool = id.begins_with("pistol")
		var gw: float = (178.0 if id == "pistol" else 206.0) * z if shoots else 250.0 * z
		k.thing(id, x + (96 if shoots else 150) * z, 934 if small else 928, gw, {"turn": -8.0 if small else -4.0, "lit": lit, "high": 118.0})
	if shoots:
		var rounds := int(look.num(weapon, "rounds"))
		var nx := x + lerpf(200, 184, g.tight) * z
		var few: bool = rounds <= mini(3, _clip(id) / 2)
		var busy: bool = weapon.get("reloading") is bool and weapon.reloading
		var nw: float = k.wide(str(rounds), k.px(78.0, 80.0), {"bold": true}) + 3
		var room := x + w + 12 - nx
		nw = minf(nw, room * 0.62)
		k.text("ammo.now", nx, 872, nw, 80, str(rounds), 78.0, {"bold": true, "c": look.OFF if busy else look.DOWN if few else look.TEXT, "edge": true})
		if few and not busy:
			k.stroke(nx - 2, 946, nw + 4, look.RED_LINE)
		var spare := str(int(look.num(weapon, "spare")))
		var n: int = k.px(18.0, 27.0)
		if k.wide(spare, n, {"bold": true}) + k.wide(look.say("card.with_you"), n) + 10 > room - nw - 14:		# below each other
			k.text("ammo.rest", nx + nw + 12, 890, room - nw - 12, 27, spare, 18.0, {"bold": true, "c": look.TEXT, "edge": true})
			k.text("ammo.rest.1", nx + nw + 12, 914, room - nw - 12, 27, look.say("card.with_you"), 18.0, {"c": look.TEXT, "edge": true})
		else:
			k.parts("ammo.rest", nx + nw + 14, 912, 30, [[spare, true, look.TEXT], [look.say("card.with_you"), false, look.TEXT]], 18.0, {"most": room - nw - 14, "edge": true})
		var clip := maxi(1, _clip(id))
		var places := mini(clip, 12)
		var full := ceili(places * clampf(float(rounds) / clip, 0.0, 1.0))
		var one := minf(room / places, 15.0)
		var kind: String = {"rifle_rounds": "rifle", "belt": "belt"}.get(look.text(look.dict(_clips, id), "ammo"), "pistol")
		for i in places:
			k.picture("rounds/round_" + kind, nx + i * one, 957, one * 0.93, one * 0.93 * 3.5, Color.WHITE if i < full else Color(0, 0, 0, 0.3))
	if not look.list(weapon, "ways").is_empty() and look.text(weapon, "missing") == "":      # the parts are in the bag
		k.sign_("sign-have", x + 8, 1006, 20, look.CAN)
		k.text("step.ready", x + 34, 1002, w - 40, 27, look.say("card.ready"), 18.0, {"c": look.CAN, "edge": true})
	var line := []
	if id not in ["", "hands"]:
		line.append([look.say("weapons.%s.name" % id), true, look.TEXT])
	k.spot("weapon", x, 876, w, 152)
	var lw: float = k.parts("weapon.name", x + lerpf(8, 0, g.tight), 1030, 28, line, 18.0, {"most": w * 0.52, "edge": true}) if not line.is_empty() else 0.0
	if other != "":
		var sx := x + lerpf(8, 0, g.tight) + (lw + lerpf(18, 10, g.tight) if lw > 0 else 0.0)
		k.parts("swap", sx, 1030, 28, [[look.say("keys.tab"), true, look.CAN], [look.say("weapons.%s.name" % other), false, look.CAN if p.hovered == "swap" else look.TEXT]], 18.0, {"most": x + w - sx + 6, "edge": true})
		k.spot("swap", sx - 6, 1026, x + w - sx, 36)


## In a car, in place of one's own paper and the weapon: a picture of it with what it still stands, how fast it goes, and who
## sits in it. One's own photo has one's health below it. The pockets stay where they are.
func _car(car: Dictionary) -> void:
	var look = s.look
	var g: Dictionary = s.bar
	var x: float = g.paper
	var sw := lerpf(178, 156, g.tight)		# the paper with the speed
	var w: float = g.paper_w - sw - 12
	var kind: String = look.text(car, "kind", "small_car")
	var t: Texture2D = look.paint("cars/" + kind)
	if t != null:
		var high := minf(w * t.get_height() / float(t.get_width()), 182.0)
		var wide := high * t.get_width() / float(t.get_height())
		k.picture("cars/" + kind, x + (w - wide) / 2.0, 1002 - high, wide, high)
	var most := maxf(1.0, look.num(car, "most", 100.0))
	var has := ceili(clampf(look.num(car, "health", most), 0.0, most))
	var low := has < most * 0.4
	k.parts("car.name", x + 4, 1004, 28, [[look.say("cars." + kind), true, look.TEXT]], 20.0, {"most": w - 50, "edge": true})
	k.text("car.now", x + w - 46, 1002, 44, 32, str(has), 22.0, {"bold": true, "a": "right", "c": look.DOWN if low else look.TEXT, "edge": true})
	k.patch(x + 4, 1037, w - 6, 8, Color(0, 0, 0, 0.55))
	k.patch(x + 5, 1038, (w - 8) * has / most, 6, look.RED_LINE if low else look.HEALTH)
	# how fast, and how far that is heard
	var px := x + w + 12
	k.turn(0.4, px + sw / 2.0, 975)
	k.dark(px, 862, sw, 230)
	var fast := str(roundi(look.num(car, "speed") * 3.6))
	var unit: float = k.wide(look.say("car.unit"), k.px(18.0, 28.0)) + 6
	var big := 72.0
	while big > 44.0 and k.wide(fast, k.px(big, 80.0), {"bold": true}) + unit > sw - 40:
		big -= 4.0
	var fw: float = k.wide(fast, k.px(big, 80.0), {"bold": true}) + 4
	k.text("car.fast", px + 18, 872, fw, 82, fast, big, {"bold": true, "c": look.TEXT})
	k.text("car.unit", px + 18 + fw + 6, 910, unit + 6, 28, look.say("car.unit"), 18.0, {"c": look.SOFT})
	var runs: bool = car.get("engine") is bool and car.engine or car.get("loud") is bool and car.loud
	var starts: bool = car.get("starting") is bool and car.starting
	var over: bool = p.hovered == "engine"
	var line := [[look.say("car.starts" if starts else "car.stop" if over and runs else "car.start" if over else "car.on" if runs else "car.off"), true, look.CAN if over else look.TEXT]]
	if s.verb_for(["off", "start"]) >= 0 and not starts:
		line.append([s.key_name("+do"), true, look.CAN])
		k.spot("engine", px + 12, 960, sw - 20, 32)
	k.parts("car.engine", px + 18, 962, 28, line, 18.0, {"most": sw - 26})
	# the main roads would lead far around: that this way is full of infected is worth more than that a car is loud
	var side: bool = car.get("side") is bool and car.side
	if side or runs:
		var loud: Dictionary = look.dict(s._lib.json("data/traffic"), "loud")
		var far := roundi(look.num(loud, "engine" if look.num(car, "speed") > 1.0 else "idle"))
		k.text("car.loud", px + 18, 992, sw - 30, 54, look.say("car.side") if side else look.say("car.heard", {"n": far}), 18.0, {"lines": 2, "c": look.DOWN if side else look.SOFT})
	k.turn(0)
	_on_board(car)


func _on_board(car: Dictionary) -> void:
	var look = s.look
	var g: Dictionary = s.bar
	var x: float = g.gun + 10
	var w: float = g.gun_w - 14
	var seats: Array = look.list(car, "seats")
	var sits := seats.filter(func(q) -> bool: return q is String and q != "")
	k.parts("car.board", x, 876, 28, [[look.say("car.board"), true, look.TEXT], [look.say("car.of", {"n": sits.size(), "most": maxi(seats.size(), 1)}), true, look.CAN]], 20.0, {"most": w, "edge": true})
	# whoever drives comes first, then oneself, if there are more than find room
	var all := seats.slice(0, 4)
	var mine: String = s.my_id()
	if mine in sits and not mine in all:
		all[-1] = mine
	var pitch := w / maxf(4.0, all.size())
	var pw := pitch - 10
	for i in all.size():
		var sx := x + i * pitch
		var who = all[i] if all[i] is String and all[i] != "" else null
		if who == null:
			k.seam(sx + 2, 912, pw - 4, 100)
			k.text("seat.%d" % i, sx - 4, 1018, pitch, 26, look.say("car.free"), 18.0, {"a": "center", "c": look.OFF, "edge": true})
			continue
		var me_: bool = who == mine
		if me_:
			var hurt: bool = s.hurt
			k.photo(s.photo_of(who), sx, 908, pw, 106, {"colour": true, "frame": look.DOWN if hurt else look.CAN if p.hovered in ["face", "follow"] else look.GREY_FRAME})
			k.spot("face", sx, 908, pw, 164)
			var is_ := ceili(look.num(s.me, "health"))
			k.parts("seat.%d" % i, sx, 1016, 28, [[look.say("car.you"), true, look.TEXT], [str(is_), true, look.DOWN if is_ < look.LOW * maxf(1.0, look.num(s.me, "most", 100.0)) / 100.0 else look.TEXT]], 18.0, {"most": pitch - 4, "edge": true})
		else:
			k.photo(s.photo_of(who), sx, 908, pw, 106, {"colour": true, "frame": look.GREY_FRAME})
			k.text("seat.%d" % i, sx - 3, 1016, pitch - 2, 28, _called(who), 18.0, {"bold": true, "a": "center", "c": look.TEXT, "edge": true})
		var away: bool = me_ and not (s.follows == mine and mine in s.chosen)
		if away:
			k.parts("face.key", sx, 1042, 28, [[look.say("keys.own"), true, look.CAN], [look.say("hints.follow" if mine in s.chosen else "hints.choose"), false, look.TEXT]], 18.0, {"most": pitch * 1.6, "edge": true})
		elif i == 0:
			k.text("seat.wheel", sx if me_ else sx - 3, 1042, pitch, 28, look.say("car.drives"), 18.0, {"a": "left" if me_ else "center", "c": look.SOFT, "edge": true})


func _called(who: String) -> String:
	var name_: String = s.look.text(s.man(who), "name") if not s.man(who).is_empty() else str(s.names().get(who, ""))
	return s.look.tame(name_, 40) if name_ != "" else s.look.say("car.rider")


## Whoever could come first: [name, metres, patch or ""]. None: [].
func _nearest() -> Array:
	var look = s.look
	var here: Vector2 = look.place(s.me.get("at"))
	var best := []
	for one in s.men():
		var there: Vector2 = look.place(one.get("at"))
		if look.text(one, "is", "up") == "up" and here.is_finite() and there.is_finite() and (best.is_empty() or here.distance_to(there) < best[1]):
			best = [look.tame(one.get("name"), 40), here.distance_to(there), "", look.text(one, "id")]
	for f in look.list(s.view, "friends"):
		var there: Vector2 = s.where_is(look.text(f, "id"))
		if look.text(f, "state", "up") == "up" and here.is_finite() and there.is_finite() and (best.is_empty() or here.distance_to(there) < best[1]):
			best = [look.tame(f.get("name"), 40), here.distance_to(there), s.patch_of(look.text(f, "id")), look.text(f, "id")]
	return [best[0], maxi(1, roundi(best[1])), best[2], best[3]] if not best.is_empty() else []


## Lying on the ground: the time on a tag, what can still be done, and who could come. No pockets, no keys.
func _lies(dead: bool) -> void:
	var look = s.look
	var g: Dictionary = s.bar
	var x: float = g.paper
	var end: float = g.keys + g.keys_w
	var pw := lerpf(152, 114, g.tight)
	_photo(x + 9, pw, lerpf(198, 178, g.tight))
	k.turn(0)
	var tx := x + pw + 24
	var tw := lerpf(388, 316, g.tight)
	k.ground("paper_dark", tx, 860, tw, 230, {"shadow": 8.0, "shape": [Vector2(tx, 861), Vector2(tx + tw - 34, 858), Vector2(tx + tw, 892), Vector2(tx + tw, 1054), Vector2(tx + tw - 30, 1090), Vector2(tx, 1090)]})
	p.add(["dot", k.at(tx + tw - 24, 966), 12 * k.u, Color("8b8262"), 4.0 * k.u])
	p.add(["dot", k.at(tx + tw - 24, 966), 9 * k.u, Color("1b1c17"), 0.0])
	var round_: bool = s.me.get("comes_round") is bool and s.me.comes_round
	if dead:
		k.text("bleed.word", tx + 22, 900, tw - 60, 60, look.say("card.dead"), 44.0, {"bold": true, "c": look.DOWN})
		k.text("dead.1", tx + 22, 970, tw - 60, 84, look.say("card.dead_1"), 18.0, {"lines": 3, "c": look.TEXT})
		k.text("dead.2", tx + tw + 40, 940, minf(520.0, end - tx - tw - 50), 80, look.say("card.dead_2"), 20.0, {"lines": 3, "c": look.TEXT, "edge": true})
		return
	k.text("bleed.time", tx + 22, 892, tw - 64, 118, look.clock(look.num(s.me, "left")), 108.0, {"bold": true, "c": look.DOWN})
	k.text("bleed.word", tx + 24, 1010, tw - 60, 30, look.say("card.down"), 20.0, {"bold": true, "c": look.TEXT})
	k.text("bleed.more", tx + 24, 1038, tw - 48, 28, look.say("card.down_more"), 18.0, {"c": look.TEXT})
	var near := _nearest()
	# what one can still do
	var rows := []
	var stim: int = s.stim_at()
	if round_:
		rows.append(["round", "", look.say("card.round"), look.say("card.round_more"), ""])
	else:
		rows.append(["call", s.key_name("call"), look.say("orders.call.name"), look.say("card.call"), ""])
		if stim >= 0:
			rows.append(["shot", str(stim + 1) if stim < 6 else s.key_name("do"), look.say("things.stim.name"), look.say("card.shot"), "stim"])
	rows.append(["crawl", look.say("keys.right_click"), look.say("card.crawl"), look.say("card.crawl_more"), ""])
	var hx := tx + tw + lerpf(22, 12, g.tight)
	var nw_ := lerpf(502, 330, g.tight)
	var hw := end - nw_ - 14 - hx
	var pitch := 58.0
	var keys := 0.0
	for r in rows:
		if r[1] != "":
			keys = maxf(keys, maxf(34.0, k.wide(r[1], k.px(18.0, 30.0), {"bold": true}) + 18) + (56.0 if r[4] != "" else 10.0))
	var words := 0.0
	for r in rows:
		words = maxf(words, k.wide(r[2], k.px(20.0, 30.0), {"bold": true}) + 4)
	for i in rows.size():
		var r: Array = rows[i]
		var y := 890 + i * pitch
		var at_: float = hx + keys
		var kw := cap("help.%s.key" % r[0], hx, y + 8, r[1], p.hovered == "help." + r[0]) if r[1] != "" else 0.0
		if r[4] != "":
			k.thing(r[4], hx + kw + 30, y + 25, 46, {})
		var word := words
		var both := hx + hw - at_
		word = minf(word, both * 0.5)
		k.text("help." + r[0], at_, y + 9, word, 32, r[2], 20.0, {"bold": true, "c": look.TEXT, "edge": true})
		if both - word - 14 > 70:
			k.text("help.%s.more" % r[0], at_ + word + 14, y + 1, both - word - 14, 48, r[3], 18.0, {"lines": 1 if k.wide(r[3], k.px(18.0, 24.0)) < both - word - 14 else 2, "c": look.SOFT, "edge": true})
		k.spot("help." + r[0], hx - 4, y, hw, 50)
	# and who could come
	var nx := end - nw_
	k.turn(0.4, nx + nw_ / 2.0, 975)
	k.dark(nx, 880, nw_, 184)
	k.turn(0.4, nx + nw_ / 2.0, 975)
	var px := nx + 22
	var room := nw_ - 40
	if near.is_empty():
		k.text("help.nobody", px, 900, room, 30, look.say("card.nobody_near"), 20.0, {"bold": true, "c": look.TEXT})
	else:
		if near[2] != "":
			k.sign_("patch-" + near[2], px, 904, 20, Color.WHITE)
		k.parts("help.friend", px + (28 if near[2] != "" else 0), 900, 30, [[look.say("card.friend", {"name": look.apart(near[0]), "n": near[1]}), true, look.TEXT]], 20.0, {"most": room - 28})
		if near[2] == "":
			k.text("help.friend.more", px, 928, room, 28, look.say("card.friend_more", {"key": s.key_name("help")}), 18.0, {"c": look.TEXT})
			k.spot("help.friend", nx, 896, nw_, 62)
	k.text("help.nobody.more", px, 966, room, 82, look.say("card.if_nobody"), 18.0, {"lines": 3, "c": look.SOFT})
	k.turn(0)


## A key as a small cap with a light edge. Gives back how wide it is.
func cap(id: String, x: float, y: float, said: String, lit := false) -> float:
	var look = s.look
	var n: int = k.px(18.0, 30.0)
	var w := maxf(34.0, k.wide(said, n, {"bold": true}) + 18)
	var c: Color = look.CAN if lit else look.TEXT
	k.patch(x, y, w, 33, c, 5.0)
	k.patch(x + 2, y + 2, w - 4, 29, Color("24261f"), 4.0)
	k.text(id, x, y, w, 33, said, 18.0, {"bold": true, "a": "center", "c": c})
	return w


func _pressed(id: String, button: int) -> void:
	if id == "chest":
		if button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			s.vest.press()
		return
	if s.asking == "pocket" and id == "face":
		s.place_given(Vector2.INF, s.my_id())
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	match id:
		"weapon":
			if s.ways().ways.is_empty():
				s.swap()
			else:
				s.open_ways()
		"swap": s.swap()
		"ability": s.ability()
		"engine": s.do_verb(s.verb_for(["off", "start"]))
		"face": s.press_own(s.my_id(), Input.is_key_pressed(KEY_SHIFT))
		"follow": s.own_pressed.emit(s.my_id(), true, false)
		"help.shot": s.use_pocket(s.stim_at())
		"help.call": s.order("call")
		"help.crawl": s.order("move")
		"help.friend":
			var near := _nearest()
			if not near.is_empty() and near[2] == "":
				s.press_own(near[3])


## Whether the whole name stands on the card. Else the window about the person says it.
func name_fits() -> bool:
	var name_: String = s.look.tame(s.me.get("name"), 60)
	return not p.spots.has("name") or k.wide(name_, k.px(20.0, 28.0), {"bold": true}) * s.b <= p.spots["name"].size.x + 1.0
