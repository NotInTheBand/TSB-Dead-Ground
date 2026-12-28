extends Control
## What the card doesn't have a place for yet: what somebody carries in both hands, and the plates of one's own hired men.
## And signs at a post that is held: where the boxes are, and where they can be brought to. And the counter where men are hired.
##   setup(lib, scene, words)    show_view(view, me, host)    place(card_top, big)    mark(camera, view, card_top)
##   covers(at)    picked()    wished(wish)

signal wished(wish: Dictionary)
signal chosen(ids: Array)		# by their plates
signal followed(id: String)		# a double click on one

const CARRIES := {"rounds": "Ammunition for the wire", "pot": "A pot of soup", "wire_roll": "A roll of wire", "belt": "The belt for the generator", "rucksack": "A rucksack"}
## What stands below the plates of the men: [button, order]
const ORDERS := [["Come", "follow"], ["Stay", "hold"], ["Shoot", "fire"], ["No shots", "hold_fire"]]

var hands: Label
var men						# screen/men.gd
var counter					# screen/counter.gd
var left: VBoxContainer		# the plates and, once somebody is chosen, the orders
var orders: HBoxContainer

var _post := {}				# "defence" of the scene
var _sides := {}				# side -> what it is called
var _signs := []				# [where in the window, text, whether it lies outside of it]
var _big := 1.0
var _counted := 0			# what the counter shows, so that it is built anew only for something new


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
	left = VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)


func setup(lib, scene: Dictionary, words: Dictionary) -> void:
	for old in left.get_children() + ([counter] if counter != null else []):
		old.queue_free()
	men = null
	counter = null
	if scene.has("crew"):
		var crew_words: Dictionary = lib.json("data/" + scene.crew.get("words", "echo_words"))
		men = lib.of("screen/men").new()
		for id in crew_words.names:
			men.names[id] = crew_words.names[id][1] if crew_words.names[id] is Array else crew_words.names[id]
		left.add_child(men)
		men.chosen.connect(func(ids: Array): chosen.emit(ids))
		men.followed.connect(func(id: String): followed.emit(id))
		orders = HBoxContainer.new()
		orders.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for o in ORDERS:
			var b := Button.new()
			b.text = o[0]
			b.focus_mode = Control.FOCUS_NONE
			for state in ["normal", "hover", "pressed"]:
				var box := StyleBoxFlat.new()
				box.bg_color = Color("#28312f") if state == "hover" else Color("#171c1b", 0.94)
				box.border_color = Color("#6fb0ff") if state != "normal" else Color("#59605a")
				box.set_border_width_all(1)
				box.set_corner_radius_all(3)
				box.set_content_margin_all(5)
				b.add_theme_stylebox_override(state, box)
			b.pressed.connect(func(): wished.emit({"do": o[1], "who": ",".join(men.picked)}))
			orders.add_child(b)
		left.add_child(orders)
		counter = lib.of("screen/counter").new()
		counter.words = crew_words
		counter.men = lib.json("data/hired").men
		counter.wish.connect(_at_counter)
		counter.visible = false
		add_child(counter)
	_post = scene.get("defence", {})
	_sides = words.get("defence", {}).get("sides", {})
	_signs = []


## Whoever was chosen anywhere, such as by a box on the ground.
func show_chosen(ids: Array) -> void:
	if men != null:
		men.show_picked(ids)
		orders.visible = not men.picked.is_empty()


## Hired men who are chosen on their plates.
func picked() -> Array:
	return men.picked.duplicate() if men != null else []


## Whether something of ours that takes clicks lies there.
func covers(at: Vector2) -> bool:
	if counter != null and counter.visible and counter.get_global_rect().has_point(at):
		return true
	if men == null:
		return false
	return (men.get_children() + (orders.get_children() if orders.visible else [])).any(func(b): return b.visible and b.get_global_rect().has_point(at))


## The counter says what it wants in the words of rules/hiring.gd.
func _at_counter(w: Dictionary) -> void:
	var how: String = w.do
	if how == "pick" and not w.yes:
		how = "drop"
	wished.emit({"do": "counter", "how": how, "target": w.get("man", ""), "to": w.get("hero", "")})


func show_view(view: Dictionary, me: String, host: String) -> void:
	if men != null:
		men.show_men(view.me.get("men", []))
		orders.visible = not men.picked.is_empty()
		var now = view.me.get("counter")
		counter.visible = now != null
		if now == null:
			_counted = 0
		else:
			var names := {me: view.me.name}
			for f in view.get("friends", []):
				names[f.id] = f.name
			var print := [now, names, _big].hash()
			if print != _counted:
				_counted = print
				counter.names = names
				counter.me = me
				counter.host = host
				counter.larger = _big
				counter.show_view(now)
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
	if men != null:
		if men.larger != big:
			men.larger = big
			for plate in men.get_children():
				plate.custom_minimum_size = Vector2(192, 44) * big
		for b in orders.get_children():
			b.add_theme_font_size_override("font_size", int(14 * big))
		left.reset_size()
		left.position = Vector2(0, card_top - left.size.y - 24.0 * big)
		counter.reset_size()
		counter.position = ((Vector2(size.x, card_top) - counter.size) / 2.0).round()


func wipe() -> void:
	hands.visible = false
	_signs = []
	if men != null:
		men.show_men([])
		orders.visible = false
		counter.visible = false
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
		elif now.boxes > 0 and not view.me.get("signs", []).any(func(s): return s[2]):		# one thing at a time
			_sign(camera, _post.boxes.at, "Ammunition: %d" % now.boxes, card_top, true)
	# the camera moves only when the player wants it. So whoever is out of the picture is pointed to
	if view.has("me") and view.me.state != "dead":
		_astray(camera, view.me.at, {"grabbed": "You are held fast", "down": "You are down"}.get(view.me.state, "You"), card_top, view.me.state != "up")
		for m in view.me.get("men", []):
			if m.is == "down":
				_astray(camera, m.at, "%s is down" % m.name, card_top, true)
	# work that somebody has taken on is always pointed to, everything else only where it is in the picture
	if view.get("me", {}).get("state", "") == "up" and view.me.get("counter") == null:
		for s in view.me.get("signs", []):
			_sign(camera, s[0], s[1], card_top, s[2], not s[2])
	if was != _signs:
		queue_redraw()


func _astray(camera: Camera3D, place, text: String, card_top: float, strong: bool) -> void:
	var at: Vector2 = place if place is Vector2 else Vector2(place[0], place[1])
	var p := Vector3(at.x, 1.0, at.y)
	if camera.is_position_behind(p) or not Rect2(Vector2.ZERO, Vector2(size.x, card_top)).has_point(camera.unproject_position(p)):
		_sign(camera, [at.x, at.y], text, card_top, strong)


func _sign(camera: Camera3D, place: Array, text: String, card_top: float, strong: bool, only_inside := false) -> void:
	var p := Vector3(place[0], 2.2 if only_inside else 1.4, place[1])
	var room := Rect2(Vector2(26, 70), Vector2(size.x - 52, card_top - 130))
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
