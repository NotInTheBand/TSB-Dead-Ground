extends Control
## Our own pointer: bright, with a dark edge and a soft shadow, so that it is seen on snow and in the dark. Its shape
## says what a click would do. The computer draws it (a cursor of the system never lags behind), so nothing here is
## part of a picture taken of the window, unless `drawn` is on.
##   show_shape(shape)   shape: arrow walk take open hit shoot help talk ride no      for_verb(verb) -> shape
##   picture(name, high) -> ImageTexture      every shape, and the signs of signs.gd: sign_<what>_<seen|pointed|remembered>
## The drawings are lines of SVG in art/pointer.json, so they are sharp in every size.

const BOX := 48.0			# at 1080 lines. The shape in it is about 40 high
const SHAPES := ["arrow", "walk", "take", "open", "hit", "shoot", "shoot_thin", "shoot_no", "help", "talk", "ride", "no"]
const VERBS := {"go": "walk", "take": "take", "search": "take", "open": "open", "shut": "open", "hit": "hit", "shoot": "shoot", "help": "help", "talk": "talk", "ride": "ride", "no": "no"}

static var drawings := {}
static var _made := {}

var shape := ""
var drawn := false			# also in the window, for pictures
var at := Vector2.ZERO
var _tall := 0
var _headless := DisplayServer.get_name() == "headless"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func for_verb(verb: String) -> String:
	return VERBS.get(verb, "walk")


func show_shape(new_shape: String) -> void:
	if not SHAPES.has(new_shape):
		new_shape = "arrow"
	var tall := pixels(get_viewport().get_visible_rect().size.y) if is_inside_tree() else int(BOX)
	if new_shape == shape and tall == _tall:
		return
	shape = new_shape
	_tall = tall
	if not _headless:
		Input.set_custom_mouse_cursor(picture(shape, tall), Input.CURSOR_ARROW, hot(shape, tall))
	queue_redraw()


## Back to the system's own arrow, for whoever has the window after us.
func let_go() -> void:
	shape = ""
	if not _headless:
		Input.set_custom_mouse_cursor(null)


func _exit_tree() -> void:
	let_go()
	_made.clear()


static func pixels(high: float) -> int:
	return clampi(roundi(BOX * high / 1080.0), 40, 128)


func _process(_dt: float) -> void:
	if drawn:
		queue_redraw()


func _draw() -> void:
	if drawn and shape != "":
		draw_texture(picture(shape, _tall), at - hot(shape, _tall))


static func picture(name: String, high: int) -> ImageTexture:
	var key := "%s %d" % [name, high]
	if not _made.has(key):
		var d: Dictionary = _drawing(name)
		var image := Image.new()
		if d.is_empty() or image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%s">%s</svg>' % [d.size[0], d.size[1], d.box, d.svg], high / float(d.size[1])) != OK:
			image = Image.create_empty(high, high, false, Image.FORMAT_RGBA8)
			image.fill(Color.WHITE)
		_made[key] = ImageTexture.create_from_image(image)
	return _made[key]


## Where in the picture the point to click with is.
static func hot(name: String, high: int) -> Vector2:
	var d := _drawing(name)
	return (Vector2(d.hot[0], d.hot[1]) * high / float(d.size[1])).round() if d.has("hot") else Vector2.ZERO


static func _drawing(name: String) -> Dictionary:
	if drawings.is_empty():
		drawings = JSON.parse_string(FileAccess.get_file_as_string("res://dead_ground/art/pointer.json"))
	return drawings.get(name, {})
