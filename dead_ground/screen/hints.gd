extends RefCounted
## The keys, on a small paper at the right end of the bar: every one stands in its own place, always, so that the hand learns
## it, and a click on its line does the same. What is on has a pencil line, what isn't there to be used is pale.
## What is urgent or right beside one doesn't stand there, but on a label near the person, where one is looking (`near`).

var s
var p
var near                    # the label beside one's own person
var k
var kn
var all: Array = []         # the lines: {"id", "key", "word", "on" (null: neither), "off"}
var beside = null           # what the label says, or null
var _words := {}
var _known := []
var _last := []
var _near_last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	near = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	kn = s._lib.of("screen/kit").new(s)
	for q in [p, near]:
		q.pressed.connect(func(id: String, button: int) -> void:
			if button == MOUSE_BUTTON_LEFT:
				s.press(id))


static func _one(id: String, key: String, word: String, on = null, off := false) -> Dictionary:
	return {"id": id, "key": key, "word": word, "on": on, "off": off}


## `what` is an order, `word` a name under "hints" in words.json.
func _order(what: String, word: String, on = null, off := false) -> Dictionary:
	return _one("order." + what, s.key_name(what), _word(word), on, off)


## These are asked for with every view, so each is looked up once.
func _word(word: String) -> String:
	if not _words.has(word):
		_words[word] = s.look.say("hints." + word)
	return _words[word]


func _has(things: Array) -> bool:
	for n in s.pack.POCKETS + s.pack.holds().size():
		if s.pockets.thing(n) in things:
			return true
	return false


## Everything the lines depend on, as it came: comparing is quick, working out what each means isn't.
func _facts() -> Array:
	var me: Dictionary = s.me
	return [me.get("state"), me.get("stance"), s.look.dict(s.view, "at_hand").get("verbs") if not s.look.dict(me, "car").is_empty() else null, s.who_trades().is_empty(), _shoots(), s.look.dict(me, "car").is_empty(), me.get("holds_fire"), me.get("conditions"), me.get("bag"), me.get("pack"),
		s.is_folded, s.view.get("orders"), s.map.scene.has("land"), s.men().is_empty(), s.chosen,
		s.chosen_men().map(func(m) -> Array: return [m.get("is"), m.get("fire")])]


## Whether there is anything to hold back: a weapon with rounds, in the hands or on the back.
func _shoots() -> bool:
	var look = s.look
	return s.card._clip(look.text(look.dict(s.me, "weapon"), "id")) > 0 or s.card._clip(look.text(look.dict(s.me, "other"), "id")) > 0


## The lines of the paper, the left column first.
func lines() -> Array:
	var look = s.look
	if look.text(s.me, "state", "up") in ["down", "dead"]:
		return []
	var men: Array = s.men()
	var map_ := _one("key.map", s.key_name("large_map"), _word("map"), null, not s.map.scene.has("land"))
	var people := _one("key.people", s.key_name("people"), _word("people"), null, men.is_empty())
	var fold := _one("fold", s.key_name("all"), _word("all"), not s.is_folded)
	if s.only_men():
		var those: Array = s.chosen_men().filter(func(m) -> bool: return look.text(m, "is") != "down")
		var fire: bool = not those.is_empty() and those.all(func(m) -> bool: return m.get("fire") is bool and m.fire)
		# Calling them has no key: J is one's own voice, which everybody near hears
		return [map_, _order("look", "watch"), _one("men.follow", "", _word("with_me")), people,
			_order("hold", "hold"), _one("men.fire", s.key_name("fire"), _word("hold_fire"), not fire), _one("key.trade", s.key_name("take_all"), _word("trade"), null, s.who_trades().is_empty()), fold]
	if not look.dict(s.me, "car").is_empty():
		var boot: int = s.verb_for(["boot"])
		var moves: bool = boot >= 0 and not look.list(look.dict(s.view, "at_hand"), "verbs")[boot].get("can", true)
		return [map_, _order("do", "leave"), _order("call", "horn"), people,
			_order("hold", "stop"), _one("now.torch", s.key_name("torch"), _word("lights"), s.has_lights_on()), _one("key.pack", s.key_name("pack"), _word("boot"), null, boot < 0 or moves), fold]
	var throws: bool = _has(s.THROWN)
	return [map_, _order("look", "look"), _order("quiet", "quiet", look.text(s.me, "stance") == "creep"), _order("throw", "throw", null, not throws), people,
		_order("hold", "stop"), _one("men.fire", s.key_name("fire"), _word("hold_fire"), not s.may_fire(), men.is_empty() and not _shoots()),
		_one("now.torch", s.key_name("torch"), _word("torch"), s.is_torch_on(), s.torch_at() < 0), _one("key.trade", s.key_name("take_all"), _word("trade"), null, s.who_trades().is_empty()), fold]


## What F does, or G, if it can't wait: out of a grip, a friend who is down, one's own wounds, then what one stands at.
func _beside():
	var look = s.look
	var state: String = look.text(s.me, "state", "up")
	if state in ["down", "dead"] or s.only_men() or not look.dict(s.me, "car").is_empty() or s.who_shows() == "":
		return null
	if state == "grabbed":                  # the window beside one says it already
		return null
	if s.friend_down:
		return _order("do", "help", true)
	if look.num(s.me, "health", 100.0) < s.HURT and s.can_heal() and look.dict(s.me, "doing").is_empty():
		return _order("heal", "heal" if _has(["dressing"]) else "eat", true)
	var verbs: Array = look.list(look.dict(s.view, "at_hand"), "verbs")
	var n: int = s.window.keys_for(verbs).find("do")
	if n < 0:
		var there: Dictionary = s.near_thing()
		return _order("do", there.word) if not there.is_empty() else null
	var kind: String = s.window.kind_of(verbs[n])
	var word: String = look.tame(verbs[n].get("label"), 60).get_slice(":", 0)
	return _one("order.do", s.key_name("do"), _word(("search" if look.text(verbs[n], "how") == "search" else kind)) if kind in ["take", "ride"] or word == "" else word)


func show(fresh: bool) -> void:
	if fresh:
		_words.clear()
	var facts := _facts()
	if fresh or facts != _known:
		_known = facts.duplicate(true)
		all = lines()
	beside = _beside()
	var state := [all, p.hovered, s.asking]
	if not fresh and state == _last:
		return
	_last = state.duplicate(true)
	if all.is_empty():
		p.close()
		return
	var look = s.look
	var g: Dictionary = s.bar
	k.begin(p, s.b)
	var x: float = g.keys
	var w: float = g.keys_w
	if g.less:                      # everything else is behind it
		var h: Dictionary = all[-1]
		var lit: bool = p.hovered == h.id
		k.parts("fold.key", x, 1028, 36, [[h.key, true, look.CAN], [h.word, lit, look.CAN if lit else look.TEXT]], 18.0, {"most": w, "edge": true})
		k.spot(h.id, x - 8, 1008, w + 16, 70)
		k.done()
		return
	var mid := x + w / 2.0
	k.turn(1.0, mid, 976)
	k.dark(x, 882, w, 187)
	k.turn(1.0, mid, 976)
	# too narrow for two columns of words: one, without what has another place to click on (the map, the list of people)
	var tight: bool = w * 0.455 - 40 < k.wide(_word("all"), k.px(18.0, 36.0), {"bold": true})
	var shown := all.filter(func(h) -> bool: return not tight or not h.id in ["key.map", "key.people", "key.trade"])
	var half := shown.size() if tight else 4 if all.size() == 7 else ceili(all.size() / 2.0)
	var pitch := 181.0 / maxf(5.0, half)
	var cols := [x + 16, x + w * 0.545]
	for i in shown.size():
		var h: Dictionary = shown[i]
		var c: int = i / half
		var cx: float = cols[c]
		var y := 886.0 + (i % half) * pitch
		var room: float = (w - 28 if tight else cols[1] - cols[0] if c == 0 else x + w - cols[1]) - 8
		var lit: bool = p.hovered == h.id or "order." + s.asking == h.id
		var on: bool = h.on is bool and h.on
		var tint: Color = look.CAN if lit else look.OFF if h.off else look.TEXT
		var kw := 0.0
		if h.key != "":
			kw = maxf(24.0, k.wide(h.key, k.px(18.0, pitch), {"bold": true}) + 7)
			k.text(h.id + ".key", cx, y, kw, pitch, h.key, 18.0, {"bold": true, "c": look.OFF if h.off else look.CAN})
		var ww := minf(room - kw, k.wide(h.word, k.px(18.0, pitch), {"bold": on}) + 3)
		k.text(h.id + ".word", cx + kw, y, ww, pitch, h.word, 18.0, {"bold": on, "c": tint})
		if on:
			k.stroke(cx + kw, y + pitch - 4, ww, look.GOAL if h.id == "now.torch" else look.RING_LIT, 2.4)
		k.spot(h.id, cx - 6, y, room + 4, pitch)
	k.turn(0)
	k.done()


## The label goes along with the person, so this is asked in every picture.
func place() -> void:
	var look = s.look
	var off: bool = beside == null or not s.person_at.is_finite() or s.table() != null or s.window.p.visible and not beside.on
	if off:
		if near.visible:
			near.close()
		_near_last = []
		return
	var state := [beside, near.hovered, s.b]
	if state != _near_last or not near.visible:
		_near_last = state.duplicate(true)
		kn.begin(near, s.b)
		var n: int = kn.px(18.0, 34.0)
		var key: float = maxf(32.0, kn.wide(beside.key, n, {"bold": true}) + 16)
		var ww: float = kn.wide(beside.word, n, {"bold": true}) + 3
		var up: float = kn.north()
		kn.dark(0, up, 26 + key + ww, 42, {"shadow": 5.0, "slack": 1.0})
		var lit: bool = near.hovered != ""
		kn.patch(12, up + 6, key, 30, look.CAN if lit else look.TEXT, 5.0)
		kn.patch(14, up + 8, key - 4, 26, Color("24261f"), 4.0)
		kn.text("near.key", 12, up + 6, key, 30, beside.key, 18.0, {"bold": true, "a": "center", "c": look.CAN if lit else look.TEXT})
		kn.text("near.word", 12 + key + 9, up, ww, 42, beside.word, 18.0, {"bold": true, "c": look.CAN if lit else look.TEXT})
		kn.spot(beside.id, 0, up, 26 + key + ww, 42)
		kn.done()
		near.size = Vector2(26 + key + ww, 42) * s.b
	var at: Vector2 = s.person_at + Vector2(44, 30) * s.b
	near.position = at.min(Vector2(s.size.x - near.size.x - 4, s.fy - near.size.y - 8)).max(Vector2(4, 4)).round()
