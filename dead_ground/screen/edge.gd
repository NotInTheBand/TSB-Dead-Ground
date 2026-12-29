extends RefCounted
## Marks at the edge of the window for what lies outside of the picture: the goal with its distance (body_yard/way.gd marks it
## inside of the picture), and the one of one's own who needs help most. They slide along the edge around whatever stands there.
##   frame(camera, low, offset, way)      each picture. low: height of the ground, offset: from the rules' places to the camera's
## A click on somebody chooses them, a double click lets the camera follow. A right click on the goal goes there.

const FREE := 4             # pixels to the edge and to other plates

const STAYS := 1.6         # seconds a name stays beside one before it goes to another

var s
var p                       # somebody of one's own
var g                       # the goal
var alarm := {}             # {"id", "is", "left"}, the tests read it
var beside                  # in a crowd: the name of whoever is worst off, beside them and never over them
var _whom := ["", 0.0]      # who that is, and since when
var _last_beside := []
var _last := []
var _last_goal := []
var _goal := Vector2.INF
var _goal_word := ""


func setup(screen) -> void:
	s = screen
	g = s.new_sheet()
	beside = s.new_sheet()
	beside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p = s.new_sheet()
	p.pressed.connect(func(id: String, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			s.press_own(id, Input.is_key_pressed(KEY_SHIFT)))
	g.pressed.connect(func(_id: String, button: int) -> void:
		if button == MOUSE_BUTTON_RIGHT and _goal.is_finite():
			s.to_goal = true		# all the way, also when it moves on from bend to bend
			s.wish({"do": "go", "at": [snappedf(_goal.x, 0.01), snappedf(_goal.y, 0.01)]})
		elif button == MOUSE_BUTTON_LEFT:
			s.talk.show_goals()
			s.refresh())


## Where the line from the middle of the picture to a place on the ground leads, as a direction in the window. A straight line
## on the ground is a straight line in the window. So a step toward the place that surely lies before the camera says the
## direction, also for a place behind it, and however the camera is turned.
static func toward(camera: Camera3D, at: Vector2, low: float) -> Vector2:
	var o := camera.global_position
	var look := -camera.global_basis.z
	var middle := o + look * ((low - o.y) / minf(look.y, -0.05))
	var on_ground := Vector2(middle.x, middle.z)
	var step := (at - on_ground).limit_length((o.y - low) * 0.35)
	var a := camera.unproject_position(middle)
	var b := camera.unproject_position(Vector3(on_ground.x + step.x, low, on_ground.y + step.y))
	return (b - a).normalized() if a.distance_to(b) > 0.01 else Vector2.UP


func frame(camera: Camera3D, low: float, offset: Vector2, way) -> void:
	if s.view.is_empty() or s.look.m.is_empty():
		return
	_worst(camera, low, offset)
	_far_goal(way, offset)


## Down before grabbed, and whoever has less time first.
func _worst(camera: Camera3D, low: float, offset: Vector2) -> void:
	var look = s.look
	var best := {}
	var here := {}
	for one in s.own.people():
		var is_: String = s.own.state_of(one)
		var at: Vector2 = look.place(one.get("at"))
		if not is_ in ["down", "grabbed"] or not at.is_finite():
			continue
		at += offset
		var there := Vector3(at.x, low + 0.6, at.y)
		var left: float = look.num(one, "left", 999.0) if is_ == "down" else 1000.0
		if not camera.is_position_behind(there) and Rect2(0, 0, s.look.m.w, s.top).has_point(camera.unproject_position(there)):
			if look.text(one, "id") != s.my_id():		# the bar says that
				here[look.text(one, "id")] = {"left": left, "is": is_, "at": camera.unproject_position(there), "name": look.tame(one.get("name"), 40)}
			continue
		if best.is_empty() or left < best.left:
			best = {"id": look.text(one, "id"), "is": is_, "left": left, "at": at, "name": look.say("own.you") if look.text(one, "id") == s.my_id() else look.tame(one.get("name"), 40)}
	alarm = best
	_name(here)
	if best.is_empty():
		p.close()
		_last = []
		return
	var m: Dictionary = look.m
	var fs: int = m.ownh - 8
	var word: String = look.say("own." + best.is)
	var time: String = look.clock(best.left) if best.is == "down" else ""
	var w1: int = look.wide(word, m.body, true)
	var w2: int = look.wide(time, m.body, true) if time != "" else 0
	var inner: int = maxi(m.sign + 6 + w1 + (8 + w2 if time != "" else 0), mini(look.wide(best.name, m.small), m.ownw))
	var to := toward(camera, best.at, low)
	var r := _place(to, Vector2(4 + fs + 8 + inner + 8, m.ownh), [])
	var now := [best.id, best.is, time, best.name, _side(to), p.hovered, m.ownh, r.size]
	if now == _last and p.visible:
		p.move_to(r.position)
		return
	_last = now
	var x: float = r.position.x
	var y: float = r.position.y
	p.begin(r)
	_plate(p, r, _side(to), look.DOWN_FILL, look.CAN if p.hovered != "" else look.DOWN)
	p.face(s.painted(best.id), x + 4, y + 4, fs, fs, "grey" if best.is == "down" else "")
	x += 4 + fs + 8
	var q := floori((m.ownh - 4) / 2.0)
	p.text("alarm.name", x, y + 2, inner, q, best.name, m.small)
	p.icon("sign-down" if best.is == "down" else "sign-hands", x, y + 2 + q + roundi((q - m.sign) / 2.0), m.sign, look.DOWN)
	p.text("alarm.word", x + m.sign + 6, y + 2 + q, w1, q, word, m.body, {"bold": true, "c": look.DOWN})
	if time != "":
		p.text("alarm.time", x + inner - w2, y + 2 + q, w2, q, time, m.body, {"bold": true})
	p.spot(best.id, r.position.x, y, r.size.x, r.size.y)
	p.done()


## In a crowd with names over everybody they would hide the very people. So there is one, and it stays a moment.
func _name(here: Dictionary) -> void:
	if not s.many.is_crowd() or here.is_empty() or s.table() != null:
		beside.close()
		_whom = ["", 0.0]
		_last_beside = []
		return
	if not here.has(_whom[0]) or s.real - _whom[1] > STAYS or s.real < _whom[1]:
		var worst: String = here.keys().reduce(func(a, b): return b if here[b].left < here[a].left else a)
		if worst != _whom[0] or s.real < _whom[1]:
			_whom = [worst, s.real]
	var one: Dictionary = here[_whom[0]]
	var look = s.look
	var m: Dictionary = look.m
	var word: String = look.say("own." + one.is) + (" " + look.clock(one.left) if one.is == "down" else "")
	var w: int = m.sign + 18 + maxi(look.wide(one.name, m.small, true), look.wide(word, m.small, true))
	var lh: int = look.lh(m.small)
	var size := Vector2(w, 2 * lh + 6)
	var at: Vector2 = one.at + Vector2(size.y * 0.9, -size.y * 0.5)
	if at.x + size.x > m.w - FREE:
		at.x = one.at.x - size.y * 0.9 - size.x
	at = at.clamp(Vector2(FREE, FREE), Vector2(m.w - FREE, s.top - FREE) - size).round()
	var now := [_whom[0], word, one.name, size]
	if now == _last_beside and beside.visible:
		beside.move_to(at)
		return
	_last_beside = now
	beside.begin(Rect2(at, size))
	beside.plate(at.x, at.y, size.x, size.y, look.CARD, look.DOWN, {"line": 1})
	beside.icon("sign-down" if one.is == "down" else "sign-hands", at.x + 5, at.y + roundi((size.y - m.sign) / 2.0), m.sign, look.DOWN)
	beside.text("beside.name", at.x + m.sign + 11, at.y + 3, w - m.sign - 13, lh, one.name, m.small, {"bold": true})
	beside.text("beside.word", at.x + m.sign + 11, at.y + 3 + lh, w - m.sign - 13, lh, word, m.small, {"bold": true, "c": look.DOWN})
	beside.done()


func _far_goal(way, offset: Vector2) -> void:
	if way == null or way.spot == Vector2.INF or not way.outside or way.goal.is_empty() or s.table() != null:		# too little of the street is left, and it would lie on the papers
		g.close()
		_last_goal = []
		_goal = Vector2.INF
		return
	var look = s.look
	var m: Dictionary = look.m
	_goal = way.goal.at - offset
	var far := "%d m" % s.talk.rounded(way.far + way.goal.get("on", 0.0))
	var wide: int = look.wide(far, m.small, true)
	var side := _side(way.toward)
	var r := _place(way.toward, Vector2(m.sign + 8 + wide + 20, m.goal), [Rect2(p.solid[0])] if p.visible and not p.solid.is_empty() else [])
	var now := [far, side, m.goal]
	if now == _last_goal and g.visible:
		g.move_to(r.position)
		return
	_last_goal = now
	g.begin(r)
	_plate(g, r, side, look.CARD, look.GOAL)
	g.icon("goal-mark", r.position.x + 6, r.position.y + roundi((m.goal - m.sign - 8) / 2.0), m.sign + 8, Color.WHITE, 32.0)
	g.text("goal.far", r.position.x + m.sign + 20, r.position.y, wide, m.goal, far, m.small, {"bold": true})
	g.spot("goal", r.position.x, r.position.y, r.size.x, r.size.y)
	g.done()


## The edge of the window that lies in this direction.
func _side(to: Vector2) -> Vector2:
	var half := Vector2(s.look.m.w, s.top) / 2.0
	return Vector2(signf(to.x), 0) if absf(to.x) * half.y > absf(to.y) * half.x else Vector2(0, signf(to.y))


## Where a plate of this size stands: at the edge, its point outward, and beside whatever else is there.
func _place(to: Vector2, size: Vector2, also: Array) -> Rect2:
	var point := roundf(size.y * 0.32)
	var side := _side(to)
	var room := Rect2(FREE, FREE, s.look.m.w - 2 * FREE, s.roof - 2 * FREE)
	if side.x != 0.0:
		room = room.grow_side(SIDE_RIGHT if side.x > 0.0 else SIDE_LEFT, -point)
	else:
		room = room.grow_side(SIDE_BOTTOM if side.y > 0.0 else SIDE_TOP, -point)
	var middle := Vector2(s.look.m.w, s.top) / 2.0
	var share := minf(middle.x / maxf(absf(to.x), 0.0001), middle.y / maxf(absf(to.y), 0.0001))
	var from := (middle + to * share - size / 2.0).clamp(room.position, room.end - size)
	var keep: Array = s.plates() + also
	var along := Vector2(absf(side.y), absf(side.x))
	for i in 400:
		var at := from + along * 8.0 * ceilf(i / 2.0) * (1.0 if i % 2 == 0 else -1.0)
		at = at.clamp(room.position, room.end - size)
		var r := Rect2(at.round(), size)
		if not keep.any(func(k: Rect2) -> bool: return k.has_area() and k.grow(FREE).intersects(r)):
			return r
	return Rect2(from.round(), size)


func _plate(on, r: Rect2, side: Vector2, fill: Color, c: Color) -> void:
	on.plate(r.position.x, r.position.y, r.size.x, r.size.y, fill, c, {"cut": 4, "which": "tl bl" if side.x > 0.0 else "tr br" if side.x < 0.0 else "tl tr" if side.y > 0.0 else "bl br"})
	var half := roundf(r.size.y * 0.3)
	var tip := roundf(r.size.y * 0.32)
	var from := r.get_center() + side * (r.size / 2.0 - Vector2.ONE)
	var across := Vector2(side.y, side.x) * half
	on.shape([from + across, from + side * tip, from - across], c)
