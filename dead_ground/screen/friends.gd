extends RefCounted
## The others, on one paper in the upper left corner: photo, patch, name, health. Whoever is out of sight is shown as they were
## last known, in quieter letters. Who is down has the time in their line, and what helps.

const EAR := 5.0            # seconds a friend counts as heard after a noise of theirs
const WIDE := 284.0         # at least, and at most: a long name gets more room
const WIDEST := 372.0
const ROW := 51.0

var s
var p
var k
var _last := []
var _wide := WIDE
var _known := {}            # id -> health when they were last seen or heard


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(func(id: String, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			s.friend_pressed(id.trim_prefix("friend."))
		elif button == MOUSE_BUTTON_RIGHT:		# trade with them, if they stand here
			s.wish({"do": "trade", "how": "open", "target": id.trim_prefix("friend.")}))


## Whose line is there, "" for none.
func at(where: Vector2) -> String:
	return p.spot_at(where).trim_prefix("friend.") if p.visible and p.covers(where) else ""


## How far from the left edge the paper reaches, in the window's pixels.
func reach() -> float:
	return (_wide + 24) * s.b


func show(fresh: bool) -> void:
	var look = s.look
	var all: Array = look.list(s.view, "friends")
	var now := [s.asking, p.hovered]
	for f in all:
		var old := is_old(f)
		if not old or not _known.has(look.text(f, "id")):
			_known[look.text(f, "id")] = look.num(f, "health")
		now.append_array([old, look.text(f, "id"), f.get("name") if f is Dictionary else null, look.text(f, "role"), roundi(_known[look.text(f, "id")]), look.text(f, "state"),
			ceili(look.num(f, "left")), f.get("seen") if f is Dictionary else null])
	if not fresh and now == _last:
		return
	_last = now
	if all.is_empty():
		p.close()
		return
	k.begin(p, s.b)
	var n := mini(all.size(), 3)
	var up: float = k.north() + 14
	var h := 15.0 + n * ROW
	for f in all.slice(0, 3):
		h += 26.0 if look.text(f, "state") == "down" else 0.0
	var letters: int = k.px(18.0, 32.0)
	var need := WIDE
	for f in all.slice(0, 3):
		var state: String = look.text(f, "state", "up")
		var word: String = {"dead": "dead", "grabbed": "grabbed"}.get(state, "not_seen" if state != "down" and is_old(f) else "")
		need = maxf(need, 91 + k.wide(look.tame(f.get("name") if f is Dictionary else ""), letters, {"bold": true}) + k.wide("0:00" if state == "down" else str(ceili(look.num(f, "health"))), letters + 1, {"bold": true}) + (k.wide(look.say("friends." + word), letters, {"bold": true}) + 6 if word != "" else 0.0) + 16)
	need = minf(ceilf(need / 8.0) * 8.0, WIDEST)
	if need != _wide:
		_wide = need
		s.again()                       # the goal and what is said keep clear of this paper
	k.turn(-0.4, 14 + _wide / 2, up + h / 2.0)
	k.dark(14, up, _wide, h)
	k.turn(-0.4, 14 + _wide / 2, up + h / 2.0)
	var y := up + 8
	for i in n:
		if all[i] is Dictionary:
			y += _one(all[i], i, y)
	k.turn(0)
	k.done()


## Out of sight and out of earshot, or their line is gone: what stands there is the last one known.
func is_old(f) -> bool:
	var look = s.look
	if not f is Dictionary or f.get("away") is bool and f.away:
		return true
	if f.get("seen") is bool and f.seen:
		return false
	var heard = f.get("heard")
	return not heard is Dictionary or look.num(heard, "age") > EAR


func _one(f: Dictionary, i: int, y: float) -> float:
	var look = s.look
	var id: String = "friend." + look.text(f, "id", str(i))
	var n := "f%d" % i
	var state: String = look.text(f, "state", "up")
	var bad := state in ["down", "dead", "grabbed"]
	var may: bool = p.hovered == id or s.asking in ["pocket", "help"]
	var old: bool = not bad and is_old(f)
	k.photo(look.face_art(look.text(f, "role")), 25, y + 3, 37, 44, {"colour": true, "frame": look.DOWN if state == "down" else look.CAN if may else look.GREY_FRAME, "dead": state in ["down", "dead"] or old})
	k.sign_("patch-" + look.PATCHES[i], 69, y + 17, 17, Color(1, 1, 1, 0.7 if old else 1.0))
	var end := 14 + _wide - 9
	var size: int = k.px(18.0, 32.0)
	var said := ""                      # behind the name: the health, or how long there is
	var c: Color = look.OLD if old else look.TEXT
	if state == "down":
		said = look.clock(look.num(f, "left"))
		c = look.DOWN
	elif state != "dead":
		said = str(ceili(_known.get(look.text(f, "id"), look.num(f, "health")))) if f.get("health") is float or f.get("health") is int else "?"
		if not old and look.num(f, "health", 100.0) < look.LOW * look.num(f, "most", 100.0) / 100.0:
			c = look.DOWN
	var sw: float = k.wide(said, size + 1, {"bold": true}) + 4 if said != "" else 0.0
	var word: String = look.say("friends.dead") if state == "dead" else look.say("friends.grabbed") if state == "grabbed" else look.say("friends.not_seen") if old else ""
	var ww: float = k.wide(word, size, {"bold": bad}) + 3 if word != "" else 0.0
	var called: String = look.tame(f.get("name"))
	var nw := minf(k.wide(called, size, {"bold": true}) + 4, maxf(end - 91 - sw - ww - (12 if ww > 0 else 6), 70.0))
	k.text(n + ".name", 91, y + 9, nw, 32, called, 18.0, {"bold": true, "c": look.CAN if may else look.OLD if old else look.TEXT})
	if said != "":
		k.text(n + ".number", 91 + nw + 6, y + 9, sw, 32, said, 20.0, {"bold": true, "c": c})
		if c == look.DOWN:
			k.stroke(91 + nw + 4, y + 37, sw, look.RED_LINE, 2.4)
	if word != "":
		k.text(n + ".word", 91 + nw + 6 + (sw + 6 if sw > 0 else 0.0), y + 9, end - 97 - nw - (sw + 6 if sw > 0 else 0.0), 32, word, 18.0, {"bold": bad, "c": look.DOWN if bad else look.SOFT})
	var h := ROW
	if state == "down":
		k.parts(n + ".help", 74, y + 44, 28, [[s.key_name("help"), true, look.CAN], [look.say("friends.help"), false, look.TEXT]], 18.0, {"most": end - 74})
		h += 26
	k.spot(id, 18, y, _wide - 8, h)
	return h
