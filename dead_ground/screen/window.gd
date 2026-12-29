extends RefCounted
## The one window above the card. What needs an answer comes first: typing, a weapon's ways, a choice from the story.
## After that what the person is doing, and what can be done with whatever is at hand.

const IN_WORLD := ["hand", "doing", "held"]

var s
var p
var laid := []				# the things of a choice where they lay at first, so that a number stays with its thing
var _laid_for := ""
var _asked := ""			# the choice in the last view
var k                       # draws a choice between things: screen/kit.gd
var typing: LineEdit
var pick := 0
var top := 0                # upper edge of the window, for whatever stands above it
var kind := ""              # what it shows now
var beside := Vector2.INF   # set by whoever draws the ground: where `hand` and `doing` stand in the world. INF: above the card
var boxes := 0              # how many answers there are
var _last := []
var _plain_since := -1.0


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)
	p.over.connect(func(id: String) -> void:
		if id.begins_with("answer."):
			pick = int(id.get_slice(".", 1)))
	typing = LineEdit.new()
	typing.max_length = 120
	typing.visible = false
	typing.context_menu_enabled = false
	typing.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	typing.text_submitted.connect(func(_t: String) -> void: send())
	typing.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			typing.accept_event()
			s.end_chat())
	p.add_child(typing)


func show(fresh: bool) -> void:
	var look = s.look
	var me: Dictionary = s.me
	var state: String = look.text(me, "state", "up")
	var choice: Dictionary = look.dict(s.view, "choice")
	var hand: Dictionary = look.dict(s.view, "at_hand")
	var doing: Dictionary = look.dict(me, "doing")
	var want := ""
	if s.chatting:
		want = "chat"
	elif s.ways_open and state == "up":
		want = "ways"
	elif not choice.is_empty() and s.is_mine(choice) and not s.is_put_off(choice):
		want = "choice"
	elif not choice.is_empty() and not s.is_mine(choice) and hand.is_empty() and doing.is_empty() and state == "up":
		want = "others"
	elif s.tip.p.visible and s.tip.above_card:
		want = ""                       # its place is taken by the window of a pocket or the photo
	elif state == "grabbed":
		want = "held"
	elif not doing.is_empty():
		want = "doing"
	elif not hand.is_empty() and state == "up" and s.table() == null and not me.has("counter") and not _is_in_the_way(hand, me):
		want = "hand"
	if want != kind or want == "choice" and str(choice.get("id")) != _asked:
		pick = 0
	_asked = str(choice.get("id")) if want == "choice" else ""
	var now := [want, pick, choice if want in ["choice", "others"] else null, hand if want == "hand" else null,
		[doing.get("what"), doing.get("label"), snappedf(look.num(doing, "share"), 0.01)] if want == "doing" else null, s.ways() if want == "ways" else null, p.hovered if want == "hand" else "", s.roof, snappedf(look.num(me, "free"), 0.02) if want == "held" else 0.0]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	kind = want
	boxes = 0
	typing.visible = kind == "chat"
	top = s.roof - 10
	match kind:
		"": p.close()
		"chat": _chat()
		"ways": _ways(s.ways())
		"choice": _choice(choice)
		"others": _others_choice(choice)
		"held": _held()
		"doing": _doing(doing)
		"hand": _hand(hand)


## In a car the bar has all of it, and the window would lie over the road. And that one can give a job up or put something down
## needs no window for longer than a moment. The keys go on working.
func _is_in_the_way(hand: Dictionary, me: Dictionary) -> bool:
	if not s.look.dict(me, "car").is_empty():
		return true
	var verbs: Array = s.look.list(hand, "verbs")
	if verbs.is_empty() or not verbs.all(func(v): return v.get("how", "").get_slice(" ", 0) in ["leave", "put_down"] or v.get("how", "") == "post lower" or v.get("how", "") == "post raise"):
		_plain_since = -1.0
		return false
	if _plain_since < 0.0:
		_plain_since = s.real
	return s.real - _plain_since > 4.0


func _open(w: int, h: int) -> Vector2:
	var x: int = s.x1 - 8
	top = s.roof - h - 10
	var at := Vector2(x, top)
	if beside != Vector2.INF and kind in IN_WORLD:
		at = beside
		top = s.roof - 10
	p.begin(Rect2(at, Vector2(w, h)))
	p.plate(at.x, at.y, w, h, s.look.CARD, s.look.LAM_EDGE, {"line": 1, "tile": "metal"})
	return at


## Moves that window along with the thing it belongs to.
func stand_beside(at: Vector2) -> void:
	if (beside == Vector2.INF) != (at == Vector2.INF):
		_last = []
	beside = at
	if at != Vector2.INF and p.visible and kind in IN_WORLD:
		p.move_to(at)


## Width of the card's right part and the pockets, as in the art team's window for the weapons.
func _full() -> int:
	return s.px + s.pw - (s.x1 - 8)


func _held() -> void:
	var look = s.look
	var m: Dictionary = look.m
	var words: String = look.say("hand.held")
	var more: String = look.say("hand.free")
	var k: int = p.key("", 0, 0, s.key_name("do"), {"measure": true})
	var w: int = mini(_full(), maxi(look.wide(words, m.name, true), look.wide(more, m.small)) + k + 2 * m.pad + 14)
	var at := _open(w, m.pad * 2 + look.lh(m.name) + m.LS + (6 + m.bar if s.me.has("free") else 0))
	if s.me.has("free"):                    # how far they have fought themselves free
		p.bar(at.x + m.pad, at.y + m.pad + look.lh(m.name) + m.LS + 6, w - 2 * m.pad, m.bar, look.num(s.me, "free"), look.DOWN, false)
	p.key("held.key", at.x + m.pad, at.y + m.pad + 2, s.key_name("do"), {"edge": look.CAN, "c": look.CAN})
	p.text("held", at.x + m.pad + k + 10, at.y + m.pad, w - k - 10 - 2 * m.pad, look.lh(m.name), words, m.name, {"bold": true, "c": look.DOWN})
	p.text("held.more", at.x + m.pad + k + 10, at.y + m.pad + look.lh(m.name), w - k - 10 - 2 * m.pad, m.LS, more, m.small, {"c": look.SOFT})
	p.spot("free", at.x, at.y, w, m.pad * 2 + look.lh(m.name) + m.LS)
	p.done()


## Small, because it hangs on one's person in the world: what it is, how far it has come, and the key that stops it.
func _doing(doing: Dictionary) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var label: String = look.tame(doing.get("label"), 80)
	if label == "":
		label = look.say("doing." + look.text(doing, "what", "work"))
	var k: int = p.key("", 0, 0, s.key_name("hold"), {"measure": true})
	var stops: String = look.say("hand.stops")
	var sw: int = look.wide(stops, m.small)
	var pad := roundi(m.pad * 0.6)
	var w := mini(look.wide(label, m.small, true) + k + sw + 26 + 2 * pad, _full())
	var bar := maxi(4, roundi(m.bar * 0.6))
	var at := _open(w, pad * 2 + m.LS + 5 + bar)
	p.text("doing", at.x + pad, at.y + pad, w - 2 * pad - k - sw - 14, m.LS, label, m.small, {"bold": true})
	p.key("doing.key", at.x + w - pad - sw - 6 - k, at.y + pad + roundi((m.LS - look.lh(m.key)) / 2.0), s.key_name("hold"))
	p.text("doing.stops", at.x + w - pad - sw, at.y + pad, sw, m.LS, stops, m.small, {"c": look.SOFT})
	p.bar(at.x + pad, at.y + pad + m.LS + 5, w - 2 * pad, bar, look.num(doing, "share"), look.CAN, false)
	p.done()


## Which key does which verb: F the first that can be done, with Shift the second, N what only this role can. The others are clicked.
func keys_for(verbs: Array) -> Array:
	var got := []
	var free := ["do", "+do"]
	for v in verbs:
		var can: bool = v is Dictionary and not (v.get("can") is bool and not v.can)
		if v is Dictionary and v.get("only_click") is bool and v.only_click:
			got.append("")
		elif kind_of(v) == "ability" and not "ability" in got:
			got.append("ability")
		else:
			got.append(free.pop_front() if can and not free.is_empty() else "")
	return got


## The one of the twelve orders to which a verb belongs.
func kind_of(v) -> String:
	var how: String = s.look.text(v, "how") if v is Dictionary else ""
	if how in ["take", "search"]:       # the order Pick up is for whatever ends in a pocket
		return "take"
	if how in ["help", "ride", "drive"]:
		return how
	return "ride" if how == "in" else "ability" if how in s.ABILITY_VERBS else "use"


func _hand(hand: Dictionary) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var verbs: Array = look.list(hand, "verbs").slice(0, 5)
	var keys := keys_for(verbs)
	var label: String = look.tame(hand.get("label"), 60)
	if verbs.size() == 1 and look.text(verbs[0], "label").to_lower().contains(label.to_lower()):
		label = ""						# the one thing to do says it
	var kw := 0
	for k in keys:
		kw = maxi(kw, p.key("", 0, 0, s.key_name(k), {"measure": true}) if k != "" else 0)
	var rows := []
	var wide_word: int = 0
	var wide_more: int = 0
	for v in verbs:
		var can: bool = not (v is Dictionary and v.get("can") is bool and not v.can)
		var word: String = look.tame(v.get("label") if v is Dictionary else "", 60)
		if word == "":
			word = look.say("orders.%s.name" % look.text(v, "how", "use"))
		var more := ""
		if can and not (v is Dictionary and (look.num(v, "seconds") > 0.05 or look.num(v, "loud") >= 1.0)) and look.text(hand, "target") == "crew":
			pass							# words, not work
		elif can:
			var seconds: float = look.num(v, "seconds")
			var loud: float = look.num(v, "loud")
			more = (look.say("hand.seconds", {"n": String.num(seconds, 1).trim_suffix(".0")}) if seconds > 0.05 else look.say("hand.at_once")) + ", " \
				+ (look.say("hand.loud", {"n": roundi(loud)}) if loud >= 1.0 else look.say("hand.silent"))
		else:
			more = look.tame(v.get("why"), 90)
		rows.append([word, more, can])
		wide_word = maxi(wide_word, look.wide(word, m.body, true))
		wide_more = maxi(wide_more, look.wide(more, m.small))
	var inner: int = kw + 10 + wide_word + 20 + wide_more
	var w := clampi(maxi(inner, look.wide(label, m.body)) + 2 * m.pad, roundi(m.c1 * 0.9), _full())
	if inner + 2 * m.pad > w:
		wide_word = mini(wide_word, roundi((w - 2 * m.pad - kw - 30) * 0.55))
	var row: int = maxi(m.L, look.lh(m.key)) + 6
	var at := _open(w, m.pad * 2 + (m.L + 4 if label != "" else 0) + rows.size() * row)
	var x: float = at.x + m.pad
	var y: float = at.y + m.pad
	if label != "":
		p.text("hand", x, y, w - 2 * m.pad, m.L, label, m.body, {"c": look.SOFT})
		y += m.L + 4
	for i in rows.size():
		var can: bool = rows[i][2]
		if p.hovered == "verb.%d" % i and can:
			p.block(at.x + 2, y, w - 4, row, look.CAN_FILL)
		if keys[i] != "":
			p.key("verb.%d.key" % i, x, y + roundi((row - look.lh(m.key)) / 2.0), s.key_name(keys[i]), {"edge": look.CAN if can else look.CELL_EDGE, "c": look.CAN if can else look.OFF})
		p.text("verb.%d" % i, x + kw + 10, y, wide_word, row, rows[i][0], m.body, {"bold": true, "c": look.TEXT if can else look.OFF})
		p.text("verb.%d.more" % i, x + kw + 10 + wide_word + 20, y, at.x + w - m.pad - (x + kw + 10 + wide_word + 20), row, rows[i][1], m.small, {"c": look.SOFT if can else look.WARN})
		p.spot("verb.%d" % i, at.x, y, w, row)
		y += row
	p.done()


func _foot(at: Vector2, w: int, h: int, take: String, later: String, may := true) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var y: int = at.y + h - m.pad - m.L - 4
	var dy := roundi((m.L - look.lh(m.key)) / 2.0)
	var enter: String = look.say("keys.enter")
	var esc: String = look.say("keys.esc")
	var w2: int = look.wide(later, m.body)
	var k2: int = p.key("", 0, 0, esc, {"measure": true})
	if may:
		var k: int = p.key("take.key", at.x + 16, y + dy, enter, {"edge": look.CAN, "c": look.CAN})
		p.text("take", at.x + 16 + k + 8, y, w - 32 - k - 8 - w2 - k2 - 24, m.L, take, m.body)
		p.spot("take", at.x + 16, y, look.wide(take, m.body) + k + 8, m.L)
	else:
		p.text("take", at.x + 16, y, w - 32 - w2 - k2 - 24, m.L, take, m.small, {"c": look.WARN})
	p.key("later.key", at.x + w - 16 - w2 - 8 - k2, y + dy, esc)
	p.text("later", at.x + w - 16 - w2, y, w2, m.L, later, m.body)
	p.spot("later", at.x + w - 16 - w2 - 8 - k2, y, w2 + 8 + k2, m.L)


func _ways(weapon: Dictionary) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var ways: Array = weapon.ways.slice(0, 2)
	boxes = ways.size()
	var missing: String = weapon.missing
	var w := _full()
	var ih := roundi(m.name * 1.5)
	var bw := floori((w - 32 - 12) / 2.0)
	var g: int = m.L + 1
	# all at one scale, so that the long one is seen to be longer
	var u := minf((bw - 28) / 146.0, m.name * 0.075)
	var wh := roundi(46 * u)
	var bh: int = m.pad + wh + 8 + look.lh(m.name) + 2 * g + m.pad
	var h: int = m.pad + ih + 8 + bh + 10 + m.L + 10 + m.pad - 2
	var at := _open(w, h)
	p.text("ways.title", at.x + 16, at.y + m.pad - 2, w - 32, ih, look.say("ways.title" if weapon.target != "" else "ways.title_away"), m.name, {"bold": true})
	for i in boxes:
		var to := str(ways[i])
		var bx := at.x + 16 + i * (bw + 12)
		var y: float = at.y + m.pad + ih + 6
		var on := pick == i
		p.plate(bx, y, bw, bh, look.CAN_FILL if on else look.CELL, look.CAN if on else look.CELL_EDGE, {"line": 2 if on else 1, "cut": m.cut - 2, "open": true})
		p.spot("answer.%d" % i, bx, y, bw, bh)
		var x := bx + 14
		if look.weapon_art(to) != "":
			var part: Rect2 = look.WEAPON_PART[to]
			p.picture(look.weapon_art(to), part, x, y + m.pad, roundi(part.size.x * u), wh)
		var yy: float = y + m.pad + wh + 8
		p.text("way.%d" % i, x, yy, bw - 28, look.lh(m.name), look.say("weapons.%s.name" % to), m.name, {"bold": true})
		yy += look.lh(m.name)
		var d: int = m.sign - 2 * m.one
		for k in [["gain", "sign-gain", look.HEALTH], ["same", "sign-loss", look.WARN]]:
			var said: String = look.say("weapons.%s.%s" % [to, k[0]]) if look.has("weapons.%s.%s" % [to, k[0]]) else ""
			if said != "":
				p.icon(k[1], x, yy + roundi((g - d) / 2.0), d, k[2])
				p.text("way.%d.%s" % [i, k[0]], x + d + 6, yy, bw - 28 - d - 6, g, said, m.body)
			yy += g
	var what: String = look.thing_name(missing).to_lower() if missing != "" else ""
	_foot(at, w, h, look.say("ways.missing", {"what": what}) if missing != "" else look.say("ways.take") if weapon.target != "" else look.say("ways.bench"), look.say("ways.later"), missing == "" and weapon.target != "")
	p.done()


static func answer_text(look, a) -> String:
	if a is Dictionary:
		return look.tame(a.get("label", a.get("text", "")), 160)
	return look.say("weapons.%s.name" % a) if a is String and look.WEAPONS.has(a) else look.tame(a, 160)


func _choice(choice: Dictionary) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var answers: Array = look.list(choice, "answers").slice(0, 6)
	boxes = answers.size()
	pick = clampi(pick, 0, maxi(0, boxes - 1))
	if boxes > 0 and look.list(choice, "things").size() >= boxes:
		_things(choice, answers)
		return
	var w := _full()
	var left := ""
	if look.num(choice, "left") > 0.0:
		left = look.say("choice.left", {"n": ceili(choice.left)})
	var lw: int = look.wide(left, m.body) if left != "" else 0
	var ask: String = look.tame(choice.get("text"), 240)
	var ah: int = mini(look.high(ask, m.name, w - 32 - lw - 12), look.lh(m.name) * 3)
	var row: int = m.L + 14
	var h: int = m.pad + ah + 8 + boxes * (row + 4) + 10 + m.L + m.pad
	var at := _open(w, h)
	p.lines("choice.title", at.x + 16, at.y + m.pad - 2, w - 32 - lw - 12, ask, m.name, {"bold": true, "most": 3})
	if left != "":
		p.text("choice.left", at.x + w - 16 - lw, at.y + m.pad - 2, lw, look.lh(m.name), left, m.body, {"a": "right", "c": look.WARN if choice.left < 10 else look.SOFT})
	var y: float = at.y + m.pad + ah + 6
	for i in boxes:
		var on := pick == i
		p.plate(at.x + 16, y, w - 32, row, look.CAN_FILL if on else look.CELL, look.CAN if on else look.CELL_EDGE, {"line": 2 if on else 1, "cut": roundi(m.cut / 2.0), "open": true})
		p.text("answer.%d" % i, at.x + 30, y, w - 60, row, answer_text(look, answers[i]), m.body, {"bold": on})
		p.spot("answer.%d" % i, at.x + 16, y, w - 32, row)
		y += row + 4
	_foot(at, w, h, look.say("choice.take"), look.say("choice.later"))
	p.done()


## What lies there to choose from, side by side on a board above the bar: each with its picture, name and number key, and
## what it is for of the one under the pointer. A click takes it.
func _things(choice: Dictionary, answers: Array) -> void:
	var look = s.look
	var here: Array = look.list(choice, "things").slice(0, boxes)
	if _laid_for != str(choice.get("id")) or not here.all(func(q): return q in laid):
		_laid_for = str(choice.get("id"))
		laid = here.duplicate()
	for q in here:
		s.fresh_thing.known[str(q)] = true		# what it is for stands here
	k.begin(p, s.b)
	var cell := 176.0
	var w: float = maxf(cell * laid.size(), 640.0) + 48.0
	var h := 262.0
	var x: float = (s.size.x / s.b - w) / 2.0
	var y: float = (s.roof - 8 - k.up) / s.b - h
	k.ground("wood", x, y, w, h, {"size": 1100.0, "slack": 3.0, "shadow": 9.0, "low": 0.8})
	var many := int(look.num(choice, "takes"))
	k.label("choice.title", x + 20, y - 15, [[look.tame(choice.get("text"), 80), true]] + ([[look.say("choice.takes_one" if many == 1 else "choice.takes", {"n": many}), false]] if many > 0 else []), {"turn": -0.5, "most": w - 40.0})
	var from := x + (w - cell * laid.size()) / 2.0
	for i in boxes:
		var id: String = look.tame(choice.things[i], 40)
		var at_: int = laid.find(choice.things[i])
		var mid := from + cell * (at_ + 0.5)
		k.thing(id if id != "" else "rucksack", mid, y + 88, 112.0, {"high": 104.0, "lit": pick == i})
		k.text("answer.%d.key" % i, mid - cell / 2.0 + 12, y + 28, 30, 30, str(at_ + 1), 20.0, {"bold": true, "c": look.CAN, "edge": true})
		k.small_label("answer.%d" % i, mid, y + 154, answer_text(look, answers[i]), [], cell - 14.0)
		if pick == i:
			k.ring(mid - cell / 2.0 - 3, y + 20, cell + 6, 178)
		k.spot("answer.%d" % i, mid - cell / 2.0, y + 20, cell, 172)
	var over: String = look.tame(choice.things[pick], 40)
	var later: float = k.label("choice.later", x + w - 20, y + 214, [[look.say("keys.esc"), true], [look.say("choice.later"), false]], {"right": true, "spot": "later"})
	if over != "" and look.thing_hint(over) != "":
		k.label("choice.hint", x + 20, y + 214, [[look.thing_hint(over), false]], {"most": w - later - 56.0})
	k.done()
	top = roundi(k.up + (y - 24) * s.b)


## Somebody else is being asked: one can read it, and wait.
func _others_choice(choice: Dictionary) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var ask: String = look.tame(choice.get("text"), 160)
	var who: String = look.say("choice.other")
	if look.num(choice, "left") > 0.0:
		who += "  " + look.say("choice.left", {"n": ceili(choice.left)})
	var w: int = mini(_full(), maxi(look.wide(ask, m.body, true), look.wide(who, m.small)) + 2 * m.pad)
	var at := _open(w, m.pad * 2 + m.L + m.LS)
	p.text("choice.title", at.x + m.pad, at.y + m.pad, w - 2 * m.pad, m.L, ask, m.body, {"bold": true})
	p.text("choice.other", at.x + m.pad, at.y + m.pad + m.L, w - 2 * m.pad, m.LS, who, m.small, {"c": look.SOFT})
	p.done()


func _chat() -> void:
	var look = s.look
	var m: Dictionary = look.m
	var w := _full()
	var fh: int = look.lh(m.body) + 14
	var h: int = m.pad * 2 + fh + 8 + m.L + 4
	var at := _open(w, h)
	typing.position = Vector2(m.pad, m.pad)
	typing.size = Vector2(w - 2 * m.pad, fh)
	typing.placeholder_text = look.say("chat.empty")
	typing.add_theme_font_override("font", look.normal)
	typing.add_theme_font_size_override("font_size", m.body)
	typing.add_theme_color_override("font_color", look.TEXT)
	typing.add_theme_color_override("font_placeholder_color", look.SOFT)
	typing.add_theme_color_override("caret_color", look.CAN)
	for k in ["normal", "focus"]:
		var b: StyleBoxFlat = look.box(look.INK, look.CAN if k == "focus" else look.CELL_EDGE, 1, 4, "tr").duplicate()
		b.content_margin_left = 8
		b.content_margin_right = 8
		typing.add_theme_stylebox_override(k, b)
	_foot(at, w, h, look.say("chat.send"), look.say("ways.later"))
	p.done()


## Which answer has this number key, -1 for none.
func numbered(n: int) -> int:
	var things: Array = s.look.list(s.look.dict(s.view, "choice"), "things")
	return (things.find(laid[n]) if n < laid.size() else -1) if things.size() >= boxes else n if n < boxes else -1


func send() -> void:
	var said: String = s.look.tame(typing.text, 120)
	s.end_chat()
	if said != "":
		s.wish({"do": "say", "text": said})


func _pressed(id: String, button: int) -> void:
	if button != MOUSE_BUTTON_LEFT and not (button == MOUSE_BUTTON_RIGHT and id.begins_with("verb.")):
		return
	if id.begins_with("verb."):
		s.do_verb(int(id.get_slice(".", 1)))
	elif id.begins_with("answer."):
		var n := int(id.get_slice(".", 1))
		pick = n
		if kind == "choice":
			s.confirm()                  # a click on an answer is the answer; a weapon is for good, so there Enter or a second click
		else:
			s.refresh()
	elif id == "free":
		s.do_it()
	elif id == "take":
		s.confirm()
	elif id == "later":
		s.cancel()
