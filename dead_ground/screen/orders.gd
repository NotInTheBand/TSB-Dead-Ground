extends RefCounted
## Twelve orders. A field never moves: in a car or on the ground the same place gets the word that fits there.

const IDS := ["move", "attack", "hold", "look", "take", "use", "help", "drop", "ride", "drive", "call", "quiet"]
const SIGNS := {"move": "move", "attack": "attack", "hold": "hold", "look": "look", "take": "pick", "use": "use", "help": "help", "drop": "drop", "ride": "getin",
	"drive": "drive", "call": "call", "quiet": "quiet", "stop": "stop", "leave": "getout", "lights": "lights", "crawl": "move", "goto": "move", "horn": "call"}

var s
var p
var states := {}            # id -> {"state", "why"}
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(_pressed)


func _pressed(id: String, button: int) -> void:
	if button != MOUSE_BUTTON_LEFT:
		return
	match id:
		"fold":
			s.fold_orders(not s.is_folded)
			s.folded.emit(s.is_folded)
		"now.swap": s.swap()
		"now.torch": s.torch()
		_: s.order(id.get_slice(".", 1))


## What the field says now: "crawl" instead of "move" on the ground, and so on.
func word_of(id: String) -> String:
	if s.look.text(s.me, "state") == "down":
		return "crawl" if id == "move" else id
	if not s.look.dict(s.me, "car").is_empty():
		return {"move": "goto", "hold": "stop", "ride": "leave", "call": "horn", "quiet": "lights"}.get(id, id)
	return id


func show(fresh: bool) -> void:
	var look = s.look
	var given: Array = look.list(s.view, "orders")
	var car: bool = not look.dict(s.me, "car").is_empty()
	var now := [given, look.text(s.me, "state"), car, s.asking, p.hovered, s.friend_down, s.is_folded, look.text(s.me, "stance"), s.me.get("conditions"), s.torch_at(), look.text(look.dict(s.me, "other"), "id")]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	states.clear()
	for o in given:
		if o is Dictionary:
			states[look.text(o, "id")] = o
	var m: Dictionary = look.m
	var top: int = s.top
	if s.is_folded:
		_show_few()
		return
	p.begin(Rect2(s.ox, top - m.LS - 8, s.ow, m.h + m.LS + 8))
	p.plate(s.ox, top, s.ow, m.h, look.LAM, look.LAM_EDGE, {"line": 1, "which": "tl", "lit": Color("9ba8a2")})
	for i in 12:
		var id: String = IDS[i]
		var state: String = look.text(states.get(id, {}), "state", "can" if states.is_empty() else "off")
		var x: int = s.ox + m.pad + (i % 4) * (m.cellw + m.g)
		var y: int = top + m.pad + (i / 4) * (m.cellh + m.g)
		var must: bool = state == "now" and s.asking != id
		var on: bool = state == "on" or s.asking == id
		var off := state == "off"
		var near: bool = p.hovered == "order." + id and not off
		p.plate(x, y, m.cellw, m.cellh, look.CAN if must else look.CAN_FILL if on else look.LAM if off else look.CELL,
			look.CAN if on or must or near else Color("2c3634") if off else look.CELL_EDGE, {"line": 2 if on else 1, "cut": roundi(m.cut / 2.0)})
		if on:
			p.block(x + 2, y + 2, m.cellw - 4 - roundi(m.cut / 2.0), 2, look.CAN)
		var c: Color = look.INK if must else look.OFF if off else look.TEXT
		var wd: int = m.LS if look.worded else 0
		var d: int = mini(m.cellh - wd - 4, roundi(m.sign * 1.45)) if look.worded else roundi(m.sign * 1.4)
		var says := word_of(id)
		p.icon("sign-" + SIGNS.get(says, "use"), x + roundi((m.cellw - d) / 2.0) + (0 if look.worded else 6),
			y + (roundi((m.cellh - wd - d) / 2.0) + 1 if look.worded else roundi((m.cellh - d) / 2.0) + 4), d, Color(c, 0.5) if off else c)
		if look.worded:
			p.text("order.%s.word" % id, x + 2, y + m.cellh - wd - 1, m.cellw - 4, wd, look.say("orders.%s.name" % says), m.small, {"a": "center", "c": c})
		var key: String = s.key_name(id)
		p.text("order.%s.key" % id, x + 6, y + 2, mini(look.wide(key, m.key, true), m.cellw - 8), look.lh(m.key), key, m.key,
			{"bold": true, "c": look.INK if must else look.OFF if off else look.CAN if on else look.SOFT})
		p.spot("order." + id, x, y, m.cellw, m.cellh)
	var fw: int = look.wide(look.say("orders.fold"), m.small) + 2 * m.pad
	_fold(s.ox + s.ow - fw, top - m.LS - 8, fw, m.LS + 8, look.say("orders.fold"))
	p.done()


## The few keys that do something at this moment, large, and a button for all orders.
func _show_few() -> void:
	var look = s.look
	var m: Dictionary = look.m
	var state: String = look.text(s.me, "state", "up")
	var conditions: Array = look.list(s.me, "conditions")
	var few := []				# [id, key, word, whether it is on, whether it has to be pressed]
	if state == "grabbed":
		few.append(["order.attack", s.key_name("attack"), look.say("few.free"), false, true])
	if state == "up" and look.dict(s.me, "car").is_empty():
		few.append(["order.quiet", s.key_name("quiet"), look.say("few.quiet"), look.text(s.me, "stance") == "creep", false])
	if state in ["up", "grabbed"] and s.torch_at() >= 0:
		few.append(["now.torch", s.key_name("torch"), look.say("few.torch"), "torch" in conditions, false])
	if state == "up" and look.text(look.dict(s.me, "other"), "id") != "":
		few.append(["now.swap", look.say("keys.tab"), look.say("few.swap"), false, false])
	var gap: int = m.g
	var h: int = floori((m.h - 2 * m.pad - 3 * gap - m.LS - 8 - gap) / 4.0)
	h = maxi(h, m.L + 4)
	var w: int = s.ow - 2 * m.pad
	var two: bool = 4 * (h + gap) + m.LS + 8 > m.h		# little room: two beside each other
	var high: int = (ceili(few.size() / 2.0) if two else few.size()) * (h + gap)
	var low: int = m.H - m.pad
	var fold: int = m.LS + 8
	p.begin(Rect2(s.ox, low - fold - high - gap, s.ow, fold + high + gap + m.pad))
	var each: int = (w - gap) / 2 if two else w
	var cap := 0
	for f in few:
		cap = maxi(cap, look.wide(f[1], m.body, true) + 12)
	cap = maxi(cap, h - 8)
	for i in few.size():
		var f: Array = few[i]
		var x: int = s.ox + m.pad + ((i % 2) * (each + gap) if two else 0)
		var y: int = low - fold - high - gap + (i / 2 if two else i) * (h + gap)
		var near: bool = p.hovered == f[0]
		p.plate(x, y, each, h, look.CAN if f[4] else look.CAN_FILL if f[3] else look.CELL, look.CAN if f[3] or f[4] or near else look.CELL_EDGE, {"line": 2 if f[3] or f[4] else 1, "cut": roundi(m.cut / 2.0)})
		p.plate(x + 4, y + 4, cap, h - 8, look.INK, look.CAN, {"line": 1, "cut": 3})
		p.text(f[0] + ".key", x + 4, y + 4, cap, h - 8, f[1], m.body, {"bold": true, "a": "center", "c": look.TEXT})
		p.text(f[0] + ".word", x + cap + 14, y, each - cap - 18, h, f[2] + (look.say("few.on") if f[3] else ""), m.body, {"bold": f[4], "c": look.INK if f[4] else look.TEXT})
		p.spot(f[0], x, y, each, h)
	_fold(s.ox + m.pad, low - fold, w, fold, look.say("orders.unfold"))
	p.done()


func _fold(x: int, y: int, w: int, h: int, says: String) -> void:
	var look = s.look
	p.plate(x, y, w, h, look.LAM, look.CAN if p.hovered == "fold" else look.LAM_EDGE, {"line": 1, "cut": 4})
	p.text("fold", x + 4, y, w - 8, h, says, look.m.small, {"a": "center", "c": look.SOFT})
	p.spot("fold", x, y, w, h)
