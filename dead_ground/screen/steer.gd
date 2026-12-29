extends RefCounted
## What the hand does to the picture: the camera, choosing, orders by the mouse, Alt, and what lies under the pointer. The same in
## every body (docs/BODY.md, "The hand"); stage.gd and yard.gd give it what is theirs:
##
##   cam              view.gd or picture.gd: yaw, zoom, spot, lead, view, over, way, go_to, from_screen, ground_at, pick, own_at, own_in, on_screen
##   hand, screen, cursor, voices, plates, me
##   wish             Callable(wish): an order of this player. It adds who is meant and says no
##   raw              Callable(wish): straight to the rules, without a word
##   mark             Callable(at, colour): the ring where a click went
##   covered          Callable(at) -> bool: something of the screen is there
##   shown            Callable(): the choice has changed
##   goal             Callable() -> Vector2: where the open goal is, on the ground
##   to_window        Callable(at) -> Vector2
##   shot             Callable(from, to) -> bool: nothing is in the way of a bullet or a bottle
##
## In every picture `frame(dt)`, and every key and button that nobody else wanted to `event(e)`, true if it was for us.

const LOOK_EVERY := 0.1
const WALK_EVERY := 0.15     # the same for walking after the pointer while the right button is held
const TWICE := 0.4
const QUARTER := 0.28        # seconds for a quarter turn
const NEAREST := 16.0        # metres the window shows from top to bottom
const FARTHEST := 64.0
const EDGE := 4.0
const WIDE := 60.0           # pixels beside one's own person that still mean them while nobody is chosen
const OWN := Color("#7cc0ff")
const LEADS := 1.0           # how long the line from somebody to their goal is seen
const GO := Color("#6fb0ff")
const AT := Color("#ffd257")
const USE := Color("#e6dfb8")
const FOE := Color("#e08a5a")

var cam
var hand
var screen
var cursor
var voices
var plates
var me := ""
var wish := Callable()
var raw := Callable()
var mark := Callable()
var covered := Callable()
var shown := Callable()
var goal := Callable()
var to_window := Callable()
var shot := Callable()

var edge := false            # the edge of the window moves the view, also outside of full screen
var on_top: Control          # what is drawn over the picture by us
var throws := {}             # numbers.json, "throw", and how loud glass is
var tried_at := Vector2.INF
var _clock := 0.0            # seconds, by the pictures
var did := {}                # what the player has done once: "camera", "alt", "f1", "look". For the lines that teach
var at_goal := false         # the last order was the goal's own mark, on the ground or at the edge of the window
var _road := Vector2.ZERO    # how far the picture runs ahead of the car
var _to_goal := ""           # the goal whose mark was clicked, so that one goes on when it moves
var _goal_at := Vector2.INF
var _goal_runs := false

var _box: Panel
var _zoom := 0.0             # where the wheel wants it
var _turn_from := 0.0
var _turn_to := 0.0
var _turn := 1.0             # 0 to 1 on the way there
var _pull := false           # the middle button is down
var _look_in := 0.0
var _looked := Vector2.INF
var _alt := false
var _still := 0.0            # seconds since the mouse moved
var _still_on := Vector2.INF
var _drag := Vector2.INF     # where the left button went down on the ground
var _drag_more := false
var _drag_when := 0.0
var _click_id := ""          # the last left click, for a double one
var _click_when := -10.0
var _click_on := Vector2.ZERO
var _had := []               # who was chosen before that click
var _walk_held := false      # the right button went down on bare ground and is still held
var _walk_run := false
var _walk_in := 0.0
var _walk_to := Vector2.INF
var _last_click := -10.0
var _last_at := Vector2.ZERO
var _last_foe := ""          # whom the last right click was meant for
var _own_key := -1
var _own_when := -10.0
var _lines := []             # [id, goal on the ground, age, colour]
var stands := false          # nobody moves while the player thinks (Space)
var _told := {}              # id -> [goal, colour]: told meanwhile, and shown until it goes on


## `layer`: where the frame for choosing several and the lines are drawn.
func setup(layer: Node) -> void:
	_box = Panel.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_ := StyleBoxFlat.new()
	frame_.bg_color = Color("#7cc0ff", 0.12)
	frame_.border_color = Color("#a8d6ff")
	frame_.set_border_width_all(2)
	_box.add_theme_stylebox_override("panel", frame_)
	_box.visible = false
	layer.add_child(_box)
	on_top = Control.new()
	on_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	on_top.draw.connect(_draw)
	layer.add_child(on_top)
	layer.move_child(on_top, 0)


## A scene begins, or one's own person is somebody else now.
func begin(own: String) -> void:
	me = own
	_zoom = cam.zoom
	_turn = 1.0
	rest()


## The picture isn't the player's just now: a page lies over it, or it is over.
func rest() -> void:
	_drag = Vector2.INF
	_walk_held = false
	_pull = false
	_alt = false
	_looked = Vector2.INF
	_lines = []
	_told.clear()
	if is_instance_valid(_box):
		_box.visible = false


## Where the pointer is. Without a window the engine doesn't know, and a try says it.
func pointer() -> Vector2:
	return tried_at if tried_at.is_finite() else on_top.get_viewport().get_mouse_position()


func now() -> float:
	return _clock


# ---------------------------------------------------------------- every picture

func frame(dt: float) -> void:
	_clock += dt
	if screen.pack.open:
		did.pack = true
	var win: Vector2 = on_top.get_viewport().get_visible_rect().size
	var on: Vector2 = pointer()
	_camera(dt, win, on)
	var inside: bool = Rect2(Vector2.ZERO, win).has_point(on) and not covered.call(on)
	_still = 0.0 if on.distance_to(_still_on) > 3.0 or _walk_held else _still + dt
	if _still == 0.0:
		_still_on = on
	_buttons(dt, on, inside)
	_gaze(dt, on, inside)
	var hit: Dictionary = cam.pick(on) if inside and not hand.chosen.is_empty() else {}
	if hit.get("verb", "") == "no" and _still > 0.4:       # the ground moved under a hand at rest. Nobody was refused anything
		hit = hit.merged({"verb": "go", "say": "", "why": ""}, true)
	cam.over = hit
	cursor.at = on
	cursor.show_shape(_shape(hit) if inside and not hit.is_empty() else "arrow")
	voices.hint(str(hit.get("say", "")), on)
	screen.person_at = cam.on_screen(me)
	if not stands and not _told.is_empty():     # it goes on: the lines fade as after any order
		_lines = _told.keys().map(func(id): return [id, _told[id][0], 0.0, _told[id][1]])
		_told.clear()
	for l in _lines.duplicate():
		l[2] += dt
		if l[2] > LEADS:
			_lines.erase(l)
	on_top.queue_redraw()


## A cross that says whether a shot would hit.
func _shape(hit: Dictionary) -> String:
	if hit.verb != "shoot":
		return cursor.for_verb(hit.verb)
	var own: Dictionary = cam.view.get("me", {})
	var from := Vector2(own.at[0], own.at[1])
	if not shot.call(from, hit.at):
		return "shoot_no"
	return "shoot" if from.distance_to(hit.at) <= float(screen.reach_of(str(own.weapon.id))) * 0.85 else "shoot_thin"


func _camera(dt: float, win: Vector2, on: Vector2) -> void:
	var way := Vector2.ZERO
	if on_top.get_viewport().gui_get_focus_owner() == null:
		way.x = float(_is(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(_is(KEY_A) or Input.is_key_pressed(KEY_LEFT))
		way.y = float(_is(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(_is(KEY_W) or Input.is_key_pressed(KEY_UP))
	var window := on_top.get_window()
	if way != Vector2.ZERO:
		did.camera = true
	elif window != null and window.has_focus() and _drag == Vector2.INF and (edge or window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]) and Rect2(Vector2.ZERO, win).grow(1.0).has_point(on):
		way = Vector2(float(on.x >= win.x - EDGE) - float(on.x <= EDGE), float(on.y >= win.y - EDGE) - float(on.y <= EDGE))
	if way != Vector2.ZERO:
		_free(way.normalized() * dt * cam.zoom * 0.85)
	_pull = _pull and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
	if _turn < 1.0:
		_turn = minf(1.0, _turn + dt / QUARTER)
		cam.yaw = wrapf(lerpf(_turn_from, _turn_to, 1.0 - pow(1.0 - _turn, 3.0)), -PI, PI)
	if _zoom <= 0.0:
		_zoom = cam.zoom
	cam.zoom = _zoom if absf(_zoom - cam.zoom) < 0.02 else lerpf(cam.zoom, _zoom, 1.0 - exp(-dt * 12.0))
	# Ctrl looks farther: the picture goes along, the eyes don't
	var lean := Vector2.ZERO
	if Input.is_key_pressed(KEY_CTRL) and hand.follows != "":
		lean = cam.from_screen(((on - win * 0.5) / win.y * cam.zoom * 0.6).limit_length(cam.zoom * 0.3))
	# whoever drives sees more of the road before them than of the one behind, most of all toward the bar
	var own: Dictionary = cam.view.get("me", {})
	var fast := float(own.car.get("speed", 0.0)) if own.get("car") is Dictionary and hand.follows == hand.me else 0.0
	if fast > 0.5:
		_road = _road.lerp(Vector2.from_angle(float(own.facing)) * minf(fast * 0.6, cam.zoom * 0.28), 1.0 - exp(-dt * 1.2))
	else:
		_road = _road.lerp(Vector2.ZERO, 1.0 - exp(-dt * 1.2))
	cam.lead = cam.lead.lerp(lean + _road, 1.0 - exp(-dt * 6.0))


func _free(there: Vector2) -> void:
	hand.freed()
	cam.go_to(cam.spot + cam.from_screen(there))
	shown.call()


## A quarter for each press. Pressed again on the way, it goes on from there.
func turn(left: bool) -> void:
	did.camera = true
	var goes: float = _turn_to if _turn < 1.0 else snappedf(cam.yaw, 0.0001)
	_turn_from = goes - angle_difference(cam.yaw, goes)
	_turn_to = goes + (PI / 2.0 if left else -PI / 2.0)
	_turn = 0.0


func wheel(closer: bool) -> void:
	if _zoom <= 0.0:
		_zoom = cam.zoom
	_zoom = clampf(_zoom * 0.88 if closer else _zoom / 0.88, NEAREST, FARTHEST)


## Alt: the chosen ones look where the pointer is, for as long as it is held. The pointer alone never turns anybody.
func _gaze(dt: float, on: Vector2, inside: bool) -> void:
	var held: bool = Input.is_key_pressed(KEY_ALT) and on_top.get_viewport().gui_get_focus_owner() == null and not hand.chosen.is_empty()
	_look_in -= dt
	if held and inside and _look_in <= 0.0:
		var at: Vector2 = cam.ground_at(on)
		if not _alt or at.distance_to(_looked) > 0.15 or hand.chosen.size() > 1:
			_alt = true
			_looked = at
			_look_in = LOOK_EVERY if hand.chosen.size() < 2 else 0.25
			raw.call(hand.order({"do": "look", "at": flat(at)}))
		did.alt = float(did.get("alt", 0.0)) + dt
	elif held and _alt:
		did.alt = float(did.get("alt", 0.0)) + dt
	elif _alt and not held:
		_alt = false
		_looked = Vector2.INF
		var w: Dictionary = hand.order({"do": "look"})
		if not w.is_empty():
			raw.call(w)


## The left button chooses, one by a click or several by a box. The right one held: walk on after the pointer.
func _buttons(dt: float, on: Vector2, inside: bool) -> void:
	if _drag != Vector2.INF:
		var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		var large := on.distance_to(_drag) > 10.0
		var box := Rect2(_drag, Vector2.ZERO).expand(on)
		_box.visible = held and large
		_box.position = box.position
		_box.size = box.size
		if not held:
			var inside_it: Array = cam.own_in(box, hand.mine) if large else []
			if large and (box.size.length() > WIDE or not inside_it.is_empty()):		# a hand that slipped a little meant a click
				hand.box(inside_it, _drag_more)
				shown.call()
			else:
				left(_drag, _drag_more, _drag_when)
			_drag = Vector2.INF
	if _walk_held:
		_walk_held = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		_walk_in -= dt
		if _walk_held and _walk_in <= 0.0 and inside:
			var to: Vector2 = cam.ground_at(on)
			if to.distance_to(_walk_to) > 0.4 and not hand.chosen.is_empty():
				_walk_to = to
				_walk_in = WALK_EVERY
				wish.call({"do": "go", "at": flat(to), "run": _walk_run})


func _is(key: Key) -> bool:
	return Input.is_physical_key_pressed(key)


# ---------------------------------------------------------------- clicks and keys

func event(e: InputEvent) -> bool:
	if e is InputEventMouseMotion:
		if _pull:
			var win: Vector2 = on_top.get_viewport().get_visible_rect().size
			did.camera = true
			_free(Vector2(-e.relative.x, -e.relative.y * 1.25) * cam.zoom / win.y)
		return _pull
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				wheel(true)
			MOUSE_BUTTON_WHEEL_DOWN:
				wheel(false)
			MOUSE_BUTTON_MIDDLE:
				_pull = true
			MOUSE_BUTTON_LEFT:
				if covered.call(e.position):
					return false
				if screen.asking != "":
					var hit: Dictionary = cam.pick(e.position)
					if screen.asking == "look":
						did.look = true
						if cam.own_at(e.position, [me]) == me:       # on themselves: never mind watching
							screen.cancel_place()
							wish.call({"do": "look"})
							return true
					screen.place_given(cam.ground_at(e.position), str(hit.get("id", "")))
				else:
					if _drag != Vector2.INF:       # a slow PC: two clicks in one picture
						left(_drag, _drag_more, _drag_when)
					_drag = e.position
					_drag_when = now()
					_drag_more = e.shift_pressed
			MOUSE_BUTTON_RIGHT:
				if covered.call(e.position):
					return false
				right(e.position, e.shift_pressed)
			_:
				return false
		return true
	if e is InputEventKey and e.pressed and not e.echo and not (e.ctrl_pressed or e.meta_pressed):
		var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
		if k in [KEY_Q, KEY_E]:
			turn(k == KEY_Q)
			return true
		if e.keycode >= KEY_F1 and e.keycode <= KEY_F4:
			return own_key(e.keycode - KEY_F1)
	return false


## F1 is one's own person, F2 to F4 the next men. If they are chosen already, or with the same key twice, the camera follows them, too.
func own_key(n: int) -> bool:
	if n >= hand.mine.size():
		return n < 4
	if n == _own_key and now() - _own_when < TWICE or hand.chosen == [hand.mine[n]]:
		hand.double(hand.mine[n])
	else:
		hand.click(hand.mine[n])
	did.f1 = true
	_own_key = n
	_own_when = now()
	shown.call()
	return true


## How far a point of the window is from one's own person.
func _off_me(on: Vector2) -> float:
	var at: Vector2 = cam.on_screen(me)
	return on.distance_to(at) if at.is_finite() else INF


func left(on: Vector2, more: bool, when := now()) -> void:
	var id: String = cam.own_at(on, hand.mine)
	if id == "" and hand.chosen.is_empty() and _off_me(on) < WIDE:
		id = me					# nobody is chosen: a click that lies a little beside them is surely meant for them
	var twice: bool = id == _click_id and when - _click_when < TWICE and on.distance_to(_click_on) < 40.0
	if twice and id != "":
		hand.double(id)
	elif twice and not _had.is_empty():
		hand.box(_had)          # twice on empty ground: somebody who wants to run there, not to let go of all
	else:
		_had = hand.chosen.duplicate()
		hand.click(id, more)
	_click_id = id
	_click_when = when
	_click_on = on
	shown.call()


func right(on: Vector2, shift: bool) -> void:
	at_goal = false
	var at: Vector2 = cam.ground_at(on)
	var hit: Dictionary = cam.pick(on)
	var t := now()
	var twice := t - _last_click < TWICE and on.distance_to(_last_at) < 14.0
	var runs := shift or twice
	_last_click = t
	_last_at = on
	if hit.get("type", "") == "infected":
		_last_foe = hit.id
	elif twice and _last_foe != "" and cam.view.seen.has(_last_foe):
		# it had walked out from under the pointer by the second click
		var there: Array = cam.view.seen[_last_foe].at
		hit = {"type": "infected", "id": _last_foe, "at": Vector2(there[0], there[1])}
	else:
		_last_foe = ""
	var kind: String = hit.get("type", "")
	if hand.chosen.is_empty():
		wish.call({"do": "go", "at": flat(at)})        # says that nobody is chosen
		return
	# a right click on one's own person: the chosen men come along again
	if not hand.is_me_chosen() and cam.own_at(on, [me]) == me:
		wish.call({"do": "follow"})
		return
	if kind == "":
		# signs at the edge of the picture lead all the way, and the goal's mark is a place, too
		var far_sign = plates.place_at(on) if plates != null else null
		if far_sign != null or cam.way.covers(on):
			at_goal = far_sign == null
			_go(at, far_sign if far_sign != null else goal.call(), AT, runs)
			return
	match kind:
		"infected":
			_mark(hit.at, FOE)
			wish.call({"do": "attack", "target": hit.id, "run": runs})
			return
		"spot" when hit.get("verb", "") == "shoot":		# a tin on a wire
			_mark(hit.at, FOE)
			wish.call({"do": "attack", "at": flat(hit.at)})
			return
		"spot", "thing", "door", "car":
			if hand.is_me_chosen():
				_mark(hit.at, USE)
				wish.call({"do": "use", "target": hit.id, "how": "", "run": runs})
			else:                # hired men open and search nothing. They go there
				_go(hit.at, hit.at, USE, runs)
			return
		"hero":
			if cam.view.friends.any(func(f: Dictionary) -> bool: return f.id == hit.id and f.state == "down"):
				_mark(hit.at, USE)
				wish.call({"do": "help", "target": hit.id})
				return
		"":
			pass
		_:
			if hit.get("verb", "") == "talk" and hand.is_me_chosen():
				wish.call({"do": "use", "target": hit.id, "how": "", "run": runs})
				return
	_go(at, at, GO, runs)
	_walk_held = true
	_walk_run = runs
	_walk_in = 0.25              # a click is a click, only a held button leads
	_walk_to = at


func _go(on: Vector2, to: Vector2, colour: Color, runs: bool) -> void:
	_mark(on, colour)
	wish.call({"do": "go", "at": flat(to), "run": runs})


## The ring where one clicked, and a line there from everybody who was told.
func _mark(at: Vector2, colour: Color) -> void:
	mark.call(at, colour)
	if stands:
		for id in hand.chosen:
			_told[id] = [at, colour]
	else:
		_lines = hand.chosen.map(func(id): return [id, at, 0.0, colour])


static func flat(at: Vector2) -> Array:
	return [snappedf(at.x, 0.01), snappedf(at.y, 0.01)]


# ---------------------------------------------------------------- drawn

func _draw() -> void:
	var goals := {}
	for id in _told:
		goals[_told[id][0]] = _told[id][1]
	for at in goals:
		_ring(at, 0.55, Color(goals[at], 0.9), 2.5)
	for l in _lines + _told.keys().map(func(id): return [id, _told[id][0], 0.0, _told[id][1]]):
		var from: Vector2 = cam.on_screen(l[0])
		if from == Vector2.INF:
			continue
		var to: Vector2 = to_window.call(l[1])
		var c: Color = l[3]
		c.a = 0.55 * (1.0 - l[2] / LEADS)
		if from.distance_to(to) > 24.0:
			on_top.draw_dashed_line(from.move_toward(to, 14.0), to, c, 2.0, 9.0, true, true)
	if screen != null and screen.asking == "throw" and cam.view.has("me"):
		_arc()
	if cam != null and hand != null and hand.chosen.is_empty() and cam.view.has("me") and cam.view.me.get("state", "") == "up":
		_here()


## Nobody is chosen: an arrow over one's own person. By night, in high grass and before the light is there, one hardly finds them.
func _here() -> void:
	var at: Vector2 = cam.on_screen(me)
	if not at.is_finite():
		return
	var size: float = maxf(on_top.get_viewport().get_visible_rect().size.y / 1080.0, 0.7)
	at.y -= (52.0 + 5.0 * sin(_clock * 4.0)) * size
	var tip := PackedVector2Array([at + Vector2(-13, -13) * size, at + Vector2(13, -13) * size, at + Vector2(0, 5) * size])
	on_top.draw_polyline(tip + PackedVector2Array([tip[0]]), Color(0.03, 0.05, 0.07, 0.75), 6.0 * size, true)
	on_top.draw_colored_polygon(tip, OWN)


## Where it would land, and how far that is heard. The rules work it out the same way (things.gd, `throw`).
func _arc() -> void:
	var on: Vector2 = pointer()
	if covered.call(on):
		return
	var from := Vector2(cam.view.me.at[0], cam.view.me.at[1])
	var hit: Dictionary = cam.pick(on)
	var wanted: Vector2 = hit.at if hit.get("type", "") == "infected" else cam.ground_at(on)
	var to := lands(from, wanted)
	var c := Color("#ffb070") if to.distance_to(wanted) > 0.5 else Color("#f2ead0")
	var a: Vector2 = to_window.call(from)
	var b: Vector2 = to_window.call(to)
	var line := PackedVector2Array()
	for i in 25:
		var share := i / 24.0
		line.append(a.lerp(b, share) - Vector2(0, sin(share * PI) * (30.0 + a.distance_to(b) * 0.28)))
	on_top.draw_polyline(line, Color(0, 0, 0, 0.45), 5.0, true)
	on_top.draw_polyline(line, c, 2.5, true)
	_ring(to, 0.45, c, 2.5)
	_ring(to, float(throws.get("loud", 0.0)), Color(c, 0.4), 2.0)


func lands(from: Vector2, wanted: Vector2) -> Vector2:
	var way := (wanted - from).limit_length(float(throws.get("far", 18.0)))
	var to := from
	var steps := maxi(1, ceili(way.length() / 0.4))
	for k in steps:
		var next := from + way * float(k + 1) / steps
		if not shot.call(from, next):
			break
		to = next
	return to


func _ring(at: Vector2, wide: float, c: Color, thick: float) -> void:
	if wide <= 0.0:
		return
	var line := PackedVector2Array()
	for i in 49:
		line.append(to_window.call(at + Vector2.from_angle(TAU * i / 48.0) * wide))
	on_top.draw_polyline(line, c, thick, true)


## Every order goes through here once it is clear who gets it. `goal`: way.goal, `mine`: whether one's own person is among them.
func note_order(w: Dictionary, goal_: Dictionary, mine: bool) -> void:
	if w.get("do", "") in ["hold", "follow"]:
		for id in hand.chosen:
			_told.erase(id)
	if w.get("do", "") in ["go", "attack", "use", "help", "hold"]:
		_to_goal = ""
		if w.do == "go" and (at_goal or screen != null and screen.to_goal) and mine and not goal_.is_empty():
			_to_goal = goal_.id
			_goal_at = goal_.at
			_goal_runs = w.get("run", false)
		at_goal = false
		if screen != null:
			screen.to_goal = false


## Whoever clicked the goal's mark goes on when it moves to the next place on the way, until something else is wanted. The
## wish for that, or {}. `offset`: what lies between the goal's place and the ground as the rules know it.
func on_to_goal(goal_: Dictionary, up: bool, offset := Vector2.ZERO) -> Dictionary:
	if _to_goal == "" or not up or goal_.get("id", "") != _to_goal:
		_to_goal = ""
		return {}
	if goal_.at == _goal_at:
		return {}
	_goal_at = goal_.at
	return {"do": "go", "at": [snappedf(goal_.at.x - offset.x, 0.01), snappedf(goal_.at.y - offset.y, 0.01)], "run": _goal_runs}
