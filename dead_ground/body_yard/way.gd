extends Control
## Where to go: a flag for the newest open goal that has a place (`at` in `view.goals`), over the place while it is in the
## window. Outside of it, `spot` and `toward` say where the edge is, and screen/edge.gd draws the mark there.
##   setup(lib)   take(view)   frame(dt, camera, me, room, keep_off)

const GOLD := Color("#f2c75c")
const DARK := Color("#0a0e12")

var goal := {}				# {id, text, at}
var low := 0.0				# height of the ground, where it isn't 0
var spot := Vector2.INF		# where the mark is in the window, INF: none
var outside := false
var toward := Vector2.UP	# to the goal, in the window
var far := 0.0				# m
var _aim					# screen/edge.gd
var _flag: Texture2D
var _lib
var _ring := PackedVector2Array()
var look				# screen/look.gd: letters and their size, as in the bar
var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = ThemeDB.fallback_font


func setup(lib) -> void:
	_lib = lib
	_aim = lib.of("screen/edge")


func take(view: Dictionary) -> void:
	goal = {}
	for g in view.get("goals", []):
		var at = g.get("at")
		if not g.get("done", false) and at is Array and at.size() >= 2:
			goal = {"id": g.id, "text": g.get("text", ""), "at": Vector2(at[0], at[1]), "on": float(g.get("on", 0.0))}		# the newest one counts


## `room`: the part of the window in which the mark may be. `keep_off`: a plate in it that stays free. `beside`: the window
## with what can be done here, which would lie on the mark.
func frame(dt: float, camera: Camera3D, me: Vector2, room: Rect2, keep_off := Rect2(), beside := Rect2()) -> void:
	spot = Vector2.INF
	_ring = PackedVector2Array()
	queue_redraw()
	if goal.is_empty():
		return
	far = me.distance_to(goal.at)
	if far < 2.5 and goal.get("on", 0.0) == 0.0:
		return
	var s := _scale()
	var inside := room.grow(-34.0 * s)
	var p := Vector3(goal.at.x, low + 2.2, goal.at.y)
	outside = camera.is_position_behind(p)
	if not outside:
		spot = camera.unproject_position(p)
		outside = not inside.has_point(spot)
	if outside:
		toward = _aim.toward(camera, goal.at, low)
		spot = _to_edge(inside, toward)
	if keep_off.has_area() and keep_off.grow(30.0 * s).has_point(spot):
		spot.y = keep_off.end.y + 34.0 * s
	if beside.has_area() and not outside:
		var sign_ := Rect2(spot - Vector2(17.0, 46.0) * s, Vector2(100.0, 48.0) * s)
		if beside.intersects(sign_):
			spot.y = beside.position.y - 6.0 * s if beside.position.y > 90.0 * s else beside.end.y + 50.0 * s
	if not outside:
		for i in 25:
			var c := Vector2.from_angle(TAU * i / 24.0) * 0.9
			_ring.append(camera.unproject_position(Vector3(goal.at.x + c.x, low + 0.05, goal.at.y + c.y)))


## Whether a click there is meant for the flag in the picture.
func covers(on: Vector2) -> bool:
	var s := _scale()
	return spot != Vector2.INF and not outside and (on.distance_to(spot - Vector2(0, 29.0 * s)) < 22.0 * s or on.distance_to(spot) < 20.0 * s)


func _to_edge(r: Rect2, way: Vector2) -> Vector2:
	var c := r.get_center()
	var t := INF
	if absf(way.x) > 0.0001:
		t = minf(t, r.size.x * 0.5 / absf(way.x))
	if absf(way.y) > 0.0001:
		t = minf(t, r.size.y * 0.5 / absf(way.y))
	return c + way * t


func _scale() -> float:
	return maxf(get_viewport().get_visible_rect().size.y / 1080.0, 0.67)


func _draw() -> void:
	if spot == Vector2.INF or outside:
		return
	var s := _scale()
	if _ring.size() > 2:
		_lib.of("body_yard/kit").soft_line(self, _ring, GOLD, 3.0 * s)
	var side := roundi(30.0 * s)
	if _flag == null or _flag.get_width() != side:
		var image := Image.new()
		if image.load_svg_from_string(FileAccess.get_file_as_string(_lib.folder.path_join("art/svg/goal-mark.svg")), side / 32.0) == OK:
			_flag = ImageTexture.create_from_image(image)
	var at := (spot - Vector2(side / 2.0, side + 14.0 * s)).round()
	if _flag != null:
		draw_texture_rect(_flag, Rect2(at, Vector2(side, side)), false)
	var text := "%d m" % _lib.of("screen/talk").rounded(far + goal.get("on", 0.0))		# as the goal at the top says it
	var big: int = int(17.0 * s) if look == null else maxi(16, look.m.small)
	if look != null:
		_font = look.bold
	var to := at + Vector2(side + 6.0 * s, side * 0.5 + big * 0.36)
	draw_string_outline(_font, to, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, int(6.0 * s), DARK)
	draw_string(_font, to, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color("#e9e7dc"))
