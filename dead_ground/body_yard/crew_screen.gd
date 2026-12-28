extends Control
## What the card doesn't have a place for yet: what somebody carries in both hands, and the plates of one's own hired men.
## And signs at a post that is held: where the boxes are, and where they can be brought to.
##   setup(scene, words)    show_view(view)    place(card_top, big)    mark(camera, view, card_top)    wished(wish)

signal wished(wish: Dictionary)

const CARRIES := {"rounds": "Ammunition for the wire"}

var hands: Label

var _post := {}				# "defence" of the scene
var _sides := {}				# side -> what it is called
var _signs := []				# [where in the window, text, whether it lies outside of it]
var _big := 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hands = Label.new()
	hands.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hands.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var s := StyleBoxFlat.new()
	s.bg_color = Color("#0e1213", 0.92)
	s.border_color = Color("#e7be7c")
	s.border_width_left = 3
	s.set_corner_radius_all(3)
	s.set_content_margin_all(9)
	hands.add_theme_stylebox_override("normal", s)
	hands.add_theme_color_override("font_color", Color("#e8e4d8"))
	hands.visible = false
	add_child(hands)


func setup(scene: Dictionary, words: Dictionary) -> void:
	_post = scene.get("defence", {})
	_sides = words.get("defence", {}).get("sides", {})
	_signs = []


func show_view(view: Dictionary) -> void:
	var what: String = view.me.get("hands", "")
	hands.visible = what != ""
	if what != "":
		hands.text = "In your hands: %s. You can't run with it." % CARRIES.get(what, what)


## In the middle, right above the card and below the lines of the first minute.
func place(card_top: float, big: float) -> void:
	_big = big
	hands.add_theme_font_size_override("font_size", int(16 * big))
	hands.reset_size()
	hands.position = Vector2((size.x - hands.size.x) / 2.0, card_top - hands.size.y - 14.0 * big)


func wipe() -> void:
	hands.visible = false
	_signs = []
	queue_redraw()


# ---------------------------------------------------------------- signs at a post

## Every picture. With a box in the hands: the sides, with those first that have none. Without one: where the boxes are.
func mark(camera: Camera3D, view: Dictionary, card_top: float) -> void:
	var was := _signs
	_signs = []
	var now: Dictionary = view.get("me", {}).get("post", {})
	if not now.is_empty() and _post.has("boxes") and view.me.state == "up":
		if view.me.get("hands", "") == "rounds":
			for side in _post.sides:
				if _post.sides[side].has("box"):
					var left: int = now.sides.get(side, -1)
					_sign(camera, _post.sides[side].box, "%s: %s" % [_sides.get(side, side), "no box yet" if left < 0 else "has a box"], card_top, left < 0)
		elif now.boxes > 0:
			_sign(camera, _post.boxes.at, "Ammunition: %d" % now.boxes, card_top, true)
	if was != _signs:
		queue_redraw()


func _sign(camera: Camera3D, place: Array, text: String, card_top: float, strong: bool) -> void:
	var p := Vector3(place[0], 1.4, place[1])
	var room := Rect2(Vector2(26, 70), Vector2(size.x - 52, card_top - 130))
	var on := camera.unproject_position(p)
	if camera.is_position_behind(p):
		on = Vector2(on.x, size.y * 2.0)
	var middle := room.get_center()
	var out := not room.has_point(on)
	if out:
		# on the way there, at the edge of the picture
		var way := on - middle
		var share := minf(room.size.x * 0.5 / maxf(absf(way.x), 0.01), room.size.y * 0.5 / maxf(absf(way.y), 0.01))
		on = middle + way * share
	_signs.append([on.round(), text, out, strong, (on - middle).angle()])


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var letters := int(13 * _big)
	for s in _signs:
		var c := Color("#f0c860") if s[3] else Color("#a9aba2")
		var r := 7.0 * _big
		var shape := PackedVector2Array()
		if s[2]:			# points to where it is
			for q in [Vector2(1.5, 0), Vector2(-0.8, -1), Vector2(-0.8, 1)]:
				shape.append(s[0] + (q * r).rotated(s[4]))
		else:
			for q in [Vector2(0, -1.2), Vector2(1, 0), Vector2(0, 1.2), Vector2(-1, 0)]:
				shape.append(s[0] + q * r)
		draw_colored_polygon(shape, c)
		var wide := font.get_string_size(s[1], HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
		var at := Vector2(clampf(s[0].x - wide * 0.5, 8.0, size.x - wide - 8.0), s[0].y - r * 1.8)
		draw_string_outline(font, at, s[1], HORIZONTAL_ALIGNMENT_LEFT, -1, letters, int(6 * _big), Color(0.03, 0.04, 0.045, 0.92))
		draw_string(font, at, s[1], HORIZONTAL_ALIGNMENT_LEFT, -1, letters, c)
