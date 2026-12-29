extends RefCounted
## The paper map unfolded, over the whole window: the land with what this person has seen of it, the names that are printed on it,
## friends, own people, the goal, and marks of one's own. Only a large land has one. The game goes on meanwhile.
##
## This is the window with its keys and clicks. The picture, and what was seen of it, is land_sheet.gd.
## Wheel: nearer and farther. Drag: move. Click: a mark, or away with it. Right click: go there.

const MOST := 12            # marks
const LOOKS := 5            # every so many views it is noted what was seen: whoever drives does 4 m in that time

var s
var back: Control           # takes the clicks and darkens what lies behind
var sheet = null
var where := Rect2()         # of the sheet in the window
var marks: Array[Vector2] = []      # [x, z] on the land
var zoom := 0.0
var mid := Vector2.ZERO             # the place in the middle of the window
var _held := Vector2.INF
var _moved := false
var _views := 0
var _last := []


func setup(screen) -> void:
	s = screen
	back = Control.new()
	back.name = "LargeMap"
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.visible = false
	back.z_index = 20
	back.draw.connect(_draw_back)
	back.gui_input.connect(_input)
	s.add_child(back)
	back.resized.connect(_lay)


func set_scene() -> void:
	open(false)
	marks.clear()
	zoom = 0.0
	if sheet != null:
		sheet.close()
		sheet = null
	if s.map.scene.has("land"):
		sheet = s._lib.of("screen/land_sheet").new()
		sheet.setup(s.look, s._lib.json("data/land/sheet"))
		back.add_child(sheet.box)


func is_open() -> bool:
	return back.visible


func open(yes: bool) -> void:
	if yes and sheet == null:
		return
	back.visible = yes
	_held = Vector2.INF
	if not yes:
		return
	if zoom == 0.0:
		zoom = 1.2
	mid = _me()
	_lay()


func _me() -> Vector2:
	var at: Vector2 = s.look.place(s.me.get("at"))
	return at if at.is_finite() else mid


func _lay() -> void:
	var edge := roundf(back.size.y * 0.05)
	where = Rect2(Vector2(edge, edge * 1.5), (back.size - Vector2(edge * 2.0, edge * 2.7)).max(Vector2(50, 50)))
	_last = []
	back.queue_redraw()
	show()


## With every view, and after each change of one's own.
func show() -> void:
	if sheet == null:
		return
	_views += 1
	if _views % LOOKS == 0:
		for e in s.map._eyes(_me(), s.look.num(s.me, "facing")):
			sheet.saw(e[1], e[2], e[3], e[4])
	if not back.visible:
		return
	zoom = clampf(zoom, sheet.whole(where.size), sheet.MOST)
	var list := _signs()
	var now := [mid, zoom, where, list, _views / LOOKS]
	if now != _last:
		mid = sheet.show(where, mid, zoom, list)
		_last = [mid, zoom, where, list, _views / LOOKS]


## Everything on it that moves or belongs to somebody.
func _signs() -> Array:
	var look = s.look
	var out := []
	var home: Vector2 = _home()
	if home.is_finite():
		out.append({"kind": "home", "at": home})
	for i in marks.size():
		out.append({"kind": "pin", "at": marks[i], "number": i + 1})
	var last: Array = s.map._last
	if last.size() >= 10:
		if last[9].is_finite():
			out.append({"kind": "goal", "at": last[9]})
		for o in last[8]:
			out.append({"kind": "man", "at": o[0]})
		for i in mini(3, last[3].size()):
			if last[3][i] != null:
				out.append({"kind": "friend", "at": last[3][i][0], "number": i})
	out.append({"kind": "me", "at": _me().snappedf(0.2), "facing": snappedf(look.num(s.me, "facing"), 0.05)})
	return out


## Where one's crew lives: Echo.
func _home() -> Vector2:
	for p in s.look.list(s.look.dict(s.map.scene, "land"), "places"):
		if p.get("crew", false):
			return s.look.place(p.get("origin"))
	return Vector2.INF


func place_of(on: Vector2) -> Vector2:
	return sheet.place_of(on - where.position)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var at := place_of(event.position)
		var inside: bool = where.has_point(event.position) and s.map._area.has_point(at)
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:		# what lies under the pointer stays there
					zoom = clampf(zoom * (1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8), sheet.whole(where.size), sheet.MOST)
					mid = at + (where.get_center() - event.position) / zoom
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_held = event.position
					_moved = false
				else:
					if _held.is_finite() and not _moved:
						if inside:
							_mark(at)
						elif not where.has_point(event.position):
							open(false)
					_held = Vector2.INF
			MOUSE_BUTTON_RIGHT:
				if event.pressed and inside:
					s.map_was_pressed(at, MOUSE_BUTTON_RIGHT)
	elif event is InputEventMouseMotion and _held.is_finite():
		if _moved or event.position.distance_to(_held) > 5.0:
			_moved = true
			mid -= (event.position - _held) / zoom
			_held = event.position
	back.accept_event()
	show()


func _mark(at: Vector2) -> void:
	for i in marks.size():
		if marks[i].distance_to(at) * zoom < 14.0:
			marks.remove_at(i)
			return
	if marks.size() >= MOST:
		marks.remove_at(0)
	marks.append(at)


func _draw_back() -> void:
	var m: Dictionary = s.look.m
	back.draw_rect(Rect2(Vector2.ZERO, back.size), Color(0.02, 0.03, 0.04, 0.72))
	var line := "%s: close    Wheel: nearer, farther    Drag: move    Click: mark    Right click: go there" % s.key_name("large_map")
	back.draw_string(s.look.normal, Vector2(where.position.x, where.end.y + m.body * 1.4), line, HORIZONTAL_ALIGNMENT_LEFT, where.size.x, m.body, Color("e9e4d2"))
