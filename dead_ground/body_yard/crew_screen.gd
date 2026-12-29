extends Control
## What the card has no place for: what somebody carries in both hands. And signs at a post that is held: where the boxes
## are, and where they can be brought to.
##   setup(lib, scene, words)    show_view(view, me, host)    place(card_top, big)    mark(camera, view, card_top)

const CARRIES := {"rounds": "Ammunition for the wire", "pot": "A pot of soup", "wire_roll": "A roll of wire", "belt": "The belt for the generator", "rucksack": "A rucksack"}

var hands: Label

var on_ground := func(at: Vector2, high: float) -> Vector3: return Vector3(at.x, high, at.y)		# where a place is in the picture's world

var _words := {}				# text of a sign: where it stands
var off: Array[Rect2] = []		# the goal, the line that explains a key, the window of what can be done: signs stand beside them
var _post := {}				# "defence" of the scene
var _quarrels := {}				# "words" or "fists" -> what a sign says
var _camps := {}				# how a camp receives somebody -> the word for it
var _sides := {}				# side -> what it is called
var _signs := []				# [where in the window, text, whether it lies outside of it]
var _big := 1.0

var look				# screen/look.gd: letters and their size, as in the bar

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hands = Label.new()
	hands.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hands.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.165, 0.172, 0.142, 0.95)
	s.border_color = Color("#b8b08a")
	s.border_width_left = 3
	s.set_corner_radius_all(2)
	s.set_content_margin_all(9)
	hands.add_theme_stylebox_override("normal", s)
	hands.add_theme_color_override("font_color", Color("#f2ede1"))
	hands.visible = false
	add_child(hands)


func setup(lib, scene: Dictionary, words: Dictionary) -> void:
	_post = scene.get("defence", {})
	_sides = words.get("defence", {}).get("sides", {})
	_camps = lib.json("data/recruits_words").camps
	_quarrels = lib.json("data/recruits_words").morale
	_signs = []


func show_view(view: Dictionary) -> void:
	var what: String = view.me.get("hands", "")
	hands.visible = what != ""
	if what != "":
		hands.text = ("In your hands: %s." if what == "belt" else "In your hands: %s. You can't run with it.") % CARRIES.get(what, what)


## In the middle, right above the card and below the lines of the first minute.
func place(card_top: float, big: float) -> void:
	_big = big
	hands.add_theme_font_size_override("font_size", int(16 * big) if look == null else maxi(16, look.m.body))
	if look != null:
		hands.add_theme_font_override("font", look.normal)
	hands.reset_size()
	# beside the face, which stands out above the card
	hands.position = Vector2(maxf((size.x - hands.size.x) / 2.0, size.x * 0.36), card_top - hands.size.y - 14.0 * big)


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
		elif now.boxes > 0 and _is_near(view.me.at, _post.boxes.at) and not view.me.get("signs", []).any(func(s): return s[2]):		# one thing at a time
			_sign(camera, _post.boxes.at, "Ammunition: %d" % now.boxes, card_top, true)
	if now.get("horn", false) and view.me.state == "up":
		_sign(camera, _post.horn.at, "The horn", card_top, true)
	for at in now.get("run", []):
		_sign(camera, at, "Russian soldiers", card_top, false, true)
	for at in now.get("flee", []):
		_sign(camera, at, "People from the town", card_top, false, true)
	# the camera moves only when the player wants it. So whoever is out of the picture is pointed to
	# (who is down or held has a mark of their own, screen/edge.gd)
	if view.has("me") and view.me.state == "up":
		_astray(camera, view.me.at, "You", card_top, false)
	# work that somebody has taken on is always pointed to, everything else only where it is in the picture
	if view.get("me", {}).get("state", "") == "up" and view.me.get("counter") == null:
		for s in view.me.get("signs", []):
			_sign(camera, s[0], s[1], card_top, s[2], not s[2])
	var quarrel = view.get("me", {}).get("quarrel")
	if quarrel != null and view.me.state == "up":
		_sign(camera, quarrel.at, _quarrels.get(quarrel.step, "{a}, {b}").format({"a": quarrel.names[0], "b": quarrel.names[1]}), card_top, true)
	for c in view.get("me", {}).get("camps", []) if view.get("me", {}).get("state", "") == "up" else []:
		var word: String = c.is if c.is != "" else c.would
		_sign(camera, c.at, str(c.name) if c.is == "" else "%s: %s" % [c.name, _camps.get("shut" if word == "on_edge" and not c.shoots else word, word)], card_top, word != "open", true)
	if was != _signs:
		queue_redraw()


## Whoever is still on the way to the post isn't sent to its boxes yet.
func _is_near(me, at: Array) -> bool:
	return Vector2(me[0], me[1]).distance_to(Vector2(at[0], at[1])) < 90.0


func _astray(camera: Camera3D, place, text: String, card_top: float, strong: bool) -> void:
	var at: Vector2 = place if place is Vector2 else Vector2(place[0], place[1])
	var p: Vector3 = on_ground.call(at, 1.0)
	if camera.is_position_behind(p) or not Rect2(Vector2.ZERO, Vector2(size.x, card_top)).has_point(camera.unproject_position(p)):
		_sign(camera, [at.x, at.y], text, card_top, strong)


func _sign(camera: Camera3D, place: Array, text: String, card_top: float, strong: bool, only_inside := false) -> void:
	var p: Vector3 = on_ground.call(Vector2(place[0], place[1]), 2.2 if only_inside else 1.4)
	var room := Rect2(Vector2(26, 70), Vector2(size.x - 52, card_top - 130))
	if not room.has_area():
		return  # a tiny window, such as one without a picture
	var on := camera.unproject_position(p)
	if camera.is_position_behind(p):
		on = Vector2(on.x, size.y * 2.0)
	var middle := room.get_center()
	var out := not room.has_point(on)
	if out and only_inside:
		return
	if out:
		# on the way there, at the edge of the picture
		var way := on - middle
		var share := minf(room.size.x * 0.5 / maxf(absf(way.x), 0.01), room.size.y * 0.5 / maxf(absf(way.y), 0.01))
		on = middle + way * share
	_signs.append([on.round(), text, out, strong, (on - middle).angle(), Vector2(place[0], place[1])])


## Where the sign at the edge leads that lies under the pointer. null: none is there.
func place_at(on: Vector2):
	for s in _signs:
		if s[2] and (on.distance_to(s[0]) < 20.0 * _big or _words.has(s[1]) and _words[s[1]].grow(3.0).has_point(on)):
			return s[5]
	return null


## Where a sign with its words has room beside the plates of the bar: above one of them, or below if that is at the top.
func _beside(at: Vector2, text: String, font: Font, letters: int) -> Vector2:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	for k in 3:
		var all := Rect2(at.x - wide * 0.5, at.y - 13.0 * _big - letters, wide, letters + 22.0 * _big)
		var n := off.find_custom(func(t): return t.intersects(all))
		if n < 0:
			break
		at.y += off[n].position.y - all.end.y - 3.0 if off[n].position.y - all.size.y > 60.0 * _big else off[n].end.y - all.position.y + 3.0
	return at.round()


func _draw() -> void:
	_words = {}
	var font: Font = ThemeDB.fallback_font if look == null else look.bold
	var letters: int = int(13 * _big) if look == null else maxi(16, look.m.small)
	var taken: Array[Rect2] = []
	for s in _signs:
		if not s[2]:
			s[0] = _beside(s[0], s[1], font, letters)
		var c := Color("#f0c860") if s[3] else Color("#f2ede1")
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
		var place := Rect2(at.x, at.y - letters, wide, letters * 1.25)
		for k in 4:		# none lies on another
			var other := taken.find_custom(func(t): return t.intersects(place))
			if other < 0:
				break
			at.y = taken[other].position.y - letters * 0.35
			place.position.y = at.y - letters
		taken.append(place)
		_words[s[1]] = place
		draw_string_outline(font, at, s[1], HORIZONTAL_ALIGNMENT_LEFT, -1, letters, int(6 * _big), Color(0.03, 0.04, 0.045, 0.92))
		draw_string(font, at, s[1], HORIZONTAL_ALIGNMENT_LEFT, -1, letters, c)
