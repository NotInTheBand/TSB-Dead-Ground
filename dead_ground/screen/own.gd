extends RefCounted
## One's own people on a paper at the right: whoever is chosen, whoever needs something, whoever is well. So a fight says who
## runs dry before he falls. None while one is alone. A click chooses, with Shift one more or one less, a double click lets the
## camera follow, a right click opens their sheet, and the word at the right does what it says.
## And if nobody is chosen, a strip above one's own paper, with the way back.

const TOP := 226.0
const HEAD := 34.0

var s
var p
var k
var _blink := 0.0           # until when the strip is lit: somebody wanted to give an order
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)


func _pressed(id: String, button: int) -> void:
	var who := id.trim_prefix("own.")
	if button == MOUSE_BUTTON_RIGHT and id.begins_with("own.") and id != "own.more":
		s.squad.open_sheet(who.trim_prefix("do."))
	elif button != MOUSE_BUTTON_LEFT:
		return
	elif id == "strip":       # as F1 does: chosen, and the camera is back
		s.own_pressed.emit(s.my_id(), true, false)
	elif id == "own.more":
		s.squad.press()
	elif id.begins_with("own.do."):
		who = who.trim_prefix("do.")
		if state_of(s.man(who)) == "down":
			s.wish({"do": "help", "target": who})
		else:
			s.wish({"do": "squad", "how": "share"})
	else:
		s.press_own(who, Input.is_key_pressed(KEY_SHIFT))


## Nobody was chosen, and an order was wanted.
func blink() -> void:
	_blink = s.real + 1.2
	s.refresh()


## "down", "grabbed", "close" (infected within reach), "hurt", "dry", "low" or "". `one` is a man of the view, or `me`.
func state_of(one: Dictionary) -> String:
	var look = s.look
	var is_: String = look.text(one, "is", look.text(one, "state", "up"))
	if is_ in ["down", "grabbed", "dead"]:
		return is_
	if s.many.close.has(look.text(one, "id")):
		return "close"
	var needs: String = look.text(one, "needs")
	if needs in ["gun", "empty"]:
		return "dry"
	if look.num(one, "health", 100.0) < look.num(one, "most_health", 100.0) * 0.5:
		return "hurt"
	return "low" if needs in ["low", "rounds"] else ""


func people() -> Array:
	var look = s.look
	var mine: Dictionary = s.me.duplicate()
	mine.most_health = maxf(1.0, look.num(s.me, "most", 100.0))
	return [mine] + s.men()


func show(fresh: bool) -> void:
	var look = s.look
	var none: bool = s.who_shows() == ""
	var men: Array = s.men()
	if men.is_empty() and not none:
		p.close()
		_last = []
		return
	var blinks: bool = s.real < _blink
	var floor_: int = s.fy if s.is_folded else s.orders.top()
	var now := [none, blinks, p.hovered, s.chosen, s.follows, floor_]
	for one in men:
		now.append([look.text(one, "id"), look.text(one, "name"), state_of(one), roundi(look.num(one, "health")), ceili(look.num(one, "left")), one.get("bruised"), s.many.close.get(look.text(one, "id"), 0)])
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	k.begin(p, s.b)
	if none:
		_strip(blinks)
	if not men.is_empty():
		_list(men, (floor_ - s.size.y) / s.b + 1080.0 - 12.0)
	k.done()


func _strip(blinks: bool) -> void:
	var look = s.look
	var lit: bool = blinks or p.hovered == "strip"
	var list := [[look.say("own.nobody"), true, look.TEXT], [look.say("keys.own"), true, look.CAN], [look.say("own.choose"), false, look.CAN if lit else look.TEXT]]
	var x: float = s.bar.paper
	var w: float = k._parts_wide(list, k.px(20.0, 40.0)) + 34
	var y: float = (s.fy - s.size.y) / s.b + 1080.0 - 52.0
	k.dark(x, y, w, 44, {"slack": 1.0})
	k.parts("strip.word", x + 16, y + 1, 42, list, 20.0)
	if blinks:
		k.stroke(x + 14, y + 39, w - 28, look.RING_LIT)
	k.spot("strip", x, y, w, 44)


func _list(men: Array, end: float) -> void:
	var look = s.look
	var chosen := []
	var need := []
	var well := []
	for i in men.size():
		var one: Dictionary = men[i]
		var row := [one, state_of(one), i]
		if look.text(one, "id") in s.chosen:
			chosen.append(row)
		elif row[1] != "":
			need.append(row)
		else:
			well.append(row)
	need.sort_custom(func(a, b): return _worst(a) < _worst(b) or _worst(a) == _worst(b) and a[2] < b[2])
	var parts := [["chosen", chosen], ["need", need], ["well", well]].filter(func(q) -> bool: return not q[1].is_empty())
	var top: float = maxf(k.north() + TOP, k.north() + (s.purse.bottom() / s.b if s.purse.p.visible else 0.0) + 10)
	var room := end - top - 16 - HEAD * parts.size()
	# with many people the photos go first, then those who are well become one line
	var photos := true
	var high := func(rows: Array) -> float:
		var h := 0.0
		for r in rows:
			h += _high(r, photos)
		return h
	var full: float = 0.0
	for q in parts:
		full += high.call(q[1])
	if full > room:
		photos = false
		full = 0.0
		for q in parts:
			full += high.call(q[1])
	var left_out := 0
	while full > room and not parts.is_empty():
		if left_out == 0:
			room -= 30.0
		var rows: Array = parts[-1][1]
		full -= _high(rows.pop_back(), photos)
		left_out += 1
		if rows.is_empty():
			parts.pop_back()
			room += HEAD
	var wide: float = lerpf(338, 296, s.bar.tight)
	var x: float = k.east() - wide - 14
	var h: float = full + HEAD * parts.size() + 16 + (30 if left_out > 0 else 0)
	k.turn(0.4, x + wide / 2.0, top + h / 2.0)
	k.dark(x, top, wide, h)
	k.turn(0.4, x + wide / 2.0, top + h / 2.0)
	var y := top + 4
	var counts := {"chosen": chosen.size(), "need": need.size(), "well": well.size()}
	if left_out > 0:
		counts = {}
		for one in men:
			var q: String = "chosen" if look.text(one, "id") in s.chosen else "need" if state_of(one) != "" else "well"
			counts[q] = counts.get(q, 0) + 1
	for q in parts:
		k.parts("own.%s" % q[0], x + 18, y, HEAD - 4, [[look.say("own.part_" + q[0]), true, look.TEXT], [str(counts[q[0]]), true, look.CAN]], 18.0)
		y += HEAD - 2
		k.rule(x + 16, y, wide - 32, Color(1, 1, 1, 0.22))
		y += 2
		for r in q[1]:
			_row(r, x, y, wide, photos, q[0] == "chosen")
			y += _high(r, photos)
	if left_out > 0:
		k.text("own.more.n", x + 18, y, wide - 40, 28, look.say("squad.more", {"n": left_out}), 18.0, {"bold": true, "c": look.CAN})
		k.spot("own.more", x + 8, y, wide - 16, 28)
	k.turn(0)


static func _worst(r: Array) -> int:
	return ["down", "dead", "grabbed", "close", "dry", "hurt", "low", ""].find(r[1])


static func _high(r: Array, photos: bool) -> float:
	return (55.0 if photos else 50.0) if r[1] != "" else 48.0 if photos else 30.0


func _row(r: Array, x: float, y: float, wide: float, photos: bool, ringed: bool) -> void:
	var look = s.look
	var one: Dictionary = r[0]
	var is_: String = r[1]
	var who: String = look.text(one, "id")
	var id := "own." + who
	var h := _high(r, photos)
	var lit: bool = p.hovered == id
	if lit:
		k.patch(x + 6, y + 1, wide - 12, h - 2, Color(1, 1, 1, 0.07))
	var nx := x + 18
	if photos:
		k.photo(s.photo_of(who), x + 18, y + (h - 41) / 2.0, 35, 41, {"colour": true, "frame": look.CAN if s.follows == who else look.GREY_FRAME, "dead": is_ in ["down", "dead"], "bruised": one.get("bruised")})
		nx = x + 64
	var end := x + wide - 18
	var said: String = look.tame(one.get("name"), 40)
	var n: int = k.px(18.0, 27.0)
	var nw := minf(k.wide(said, n, {"bold": true}) + 3, wide * 0.4)
	var ny: float = y + (3 if is_ != "" else (h - 28) / 2.0)
	k.text("own.%d.name" % r[2], nx, ny, nw, 27, said, 18.0, {"bold": true, "c": look.CAN if lit else look.TEXT})
	if ringed:
		k.ring(nx - 8, ny - 4, nw + 16, 35 if is_ == "" else 32, look.RING_LIT)
	var kind: String = look.text(one, "kind")
	var rest := []
	if r[2] < 3:
		rest.append(["F%d" % (r[2] + 2), true, look.CAN])
	if look.has("own.short." + kind) and (is_ == "" or not ringed):
		rest.append([look.say("own.short." + kind), false, look.SOFT])
	var health := str(ceili(look.num(one, "health")))
	var hw: float = k.wide("100", n, {"bold": true}) + 3
	if not rest.is_empty():
		k.parts("own.%d.gun" % r[2], nx + maxf(nw + 14, 62), ny, 27, rest, 18.0, {"most": end - hw - nx - maxf(nw + 14, 62) - 6})
	if not is_ in ["down", "dead"]:
		k.text("own.%d.health" % r[2], end - hw, ny, hw, 27, health, 18.0, {"bold": true, "a": "right", "c": look.DOWN if is_ == "hurt" else look.TEXT})
	k.spot(id, x + 6, y, wide - 12, h)
	if is_ != "":
		var word: String = look.say("own." + is_) if is_ != "dead" else look.say("card.dead")
		if is_ == "close":
			word = look.say("own.close", {"n": s.many.close.get(who, 1)})
		if is_ == "down":
			word += " " + look.clock(look.num(one, "left"))
		var does: String = look.say("own.do_help") if is_ == "down" else look.say("own.do_share") if is_ in ["dry", "low"] else ""
		var dw: float = minf(k.wide(does, k.px(18.0, 25.0)) + 3, wide * 0.42) if does != "" else 0.0
		k.text("own.%d.word" % r[2], nx, y + 27, end - nx - dw - 8, 25, word, 18.0, {"bold": true, "c": look.DOWN})
		if does != "":
			k.text("own.%d.do" % r[2], end - dw, y + 27, dw, 25, does, 18.0, {"a": "right", "c": look.CAN if p.hovered == "own.do." + who else look.TEXT})
			k.spot("own.do." + who, end - dw - 8, y + 26, dw + 16, 27)
	k.rule(nx, y + h - 1, end - nx, Color(1, 1, 1, 0.12))
