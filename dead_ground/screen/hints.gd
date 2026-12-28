extends RefCounted
## What can be done right now, large, right of the pockets: four places at most. Each key always stands in its own place, so
## that the hand learns it, and a place without use stays empty.
##   1 what is urgent or beside one   2 Quiet   3 Torch   4 the other weapon
## If only hired men are chosen, these are their four orders. While all orders are open, the hints rest.

var s
var p
var all: Array = []         # what stands there: null or {"id", "key", "word", "on" (null: neither), "now"}
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(func(id: String, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			s.press(id))


static func _one(id: String, key: String, word: String, on = null, now := false) -> Dictionary:
	return {"id": id, "key": key, "word": word, "on": on, "now": now}


## `what` is an order, `word` a name under "hints" in words.json.
func _order(what: String, word: String, on = null, now := false) -> Dictionary:
	return _one("order." + what, s.key_name(what), s.look.say("hints." + word), on, now)


func now() -> Array:
	var look = s.look
	var state: String = look.text(s.me, "state", "up")
	if s.only_men():
		var men: Array = s.chosen_men().filter(func(m) -> bool: return look.text(m, "is") != "down")
		if men.is_empty():
			return []
		var fire: bool = men.all(func(m) -> bool: return m.get("fire") is bool and m.fire)
		# Calling them has no key: J is one's own voice, which everybody near hears
		return [_one("men.follow", "", look.say("hints.with_me")), _order("hold", "hold"), _order("look", "watch"),
			_one("men.fire", s.key_name("ride"), look.say("hints.fire"), fire)]
	if state == "dead":
		return []
	if state == "down":
		return [_order("call", "call", null, true)]
	if not look.dict(s.me, "car").is_empty():
		return [_order("ride", "leave"), _order("call", "horn"), _one("now.torch", s.key_name("torch"), look.say("hints.lights"), s.has_lights_on()), _order("hold", "stop")]
	var torch = _one("now.torch", s.key_name("torch"), look.say("hints.torch"), s.is_torch_on()) if s.torch_at() >= 0 else null
	var other: String = look.text(look.dict(s.me, "other"), "id")
	var swap = _one("now.swap", look.say("keys.tab"), look.say("weapons.%s.short" % other)) if other != "" else null
	if state == "grabbed":
		return [_order("attack", "free", null, true), null, torch, swap]
	return [_beside(), _order("quiet", "quiet", look.text(s.me, "stance") == "creep"), torch, swap]


## A friend who is down comes first, then what one stands at.
func _beside():
	var look = s.look
	if s.friend_down:
		return _order("help", "help", null, true)
	var verbs: Array = look.list(look.dict(s.view, "at_hand"), "verbs")
	var keys: Array = s.window.keys_for(verbs)
	for i in verbs.size():
		if verbs[i] is Dictionary and keys[i] in ["take", "ride"] and not (verbs[i].get("can") is bool and not verbs[i].can):
			return _order(keys[i], "ride" if keys[i] == "ride" else "search" if look.text(verbs[i], "how") == "search" else "take")
	return null


func show(fresh: bool) -> void:
	all = now() if s.who_shows() != "" and s.is_folded else []
	var state := [all, p.hovered, s.asking]
	if not fresh and state == _last:
		return
	_last = state.duplicate(true)
	if not all.any(func(h) -> bool: return h != null):
		p.close()
		return
	var look = s.look
	var m: Dictionary = look.m
	p.begin(Rect2(s.hx, s.top, 2 * m.hintw + m.g, 2 * m.hinth + m.g))
	for i in mini(4, all.size()):
		if all[i] == null:
			continue
		var h: Dictionary = all[i]
		var w: int = m.hintw
		var x: int = s.hx + (i % 2) * (w + m.g)
		var y: int = s.top + (i / 2) * (m.hinth + m.g)
		var id := "hint.%d" % (i + 1)
		var lit: bool = p.hovered == h.id or "order." + s.asking == h.id
		p.plate(x, y, w, m.hinth, look.CAN if h.now else look.CAN_FILL if lit else look.CARD, look.CAN if h.now or lit else look.CARD_EDGE, {"line": 2 if h.now else 1, "cut": roundi(m.cut * 0.6)})
		var at := x + 8
		if h.key != "":
			var ks: int = look.lh(m.hk) + 2
			var kw: int = maxi(ks, look.wide(h.key, m.hk, true) + 12)
			p.plate(at, y + roundi((m.hinth - ks) / 2.0), kw, ks, look.CAN_FILL, look.CAN_FILL if h.now else look.CAN, {"line": 1, "cut": 4, "open": true})
			p.text(id + ".key", at, y + roundi((m.hinth - ks) / 2.0), kw, ks, h.key, m.hk, {"bold": true, "a": "center", "c": Color.WHITE if h.now else look.CAN})
			at += kw + 9
		else:
			at += 6
		var r := x + w - 8
		if h.on != null:
			r -= p.onoff(id + ".is", r, y, m.hinth, h.on, m.small, look.LAMP if h.id == "now.torch" else look.TEXT) + 4
		p.text(id + ".word", at, y, r - at, m.hinth, h.word, m.hw, {"bold": true, "c": look.INK if h.now else look.TEXT})
		p.spot(h.id, x, y, w, m.hinth)
	p.done()
