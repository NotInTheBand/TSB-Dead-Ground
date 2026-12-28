extends Control
## Our own pointer: bright, with a dark edge and a soft shadow, so that it is seen on snow and in the dark. Its shape
## says what a click would do. The computer draws it (a cursor of the system never lags behind), so nothing here is
## part of a picture taken of the window, unless `drawn` is on.
##   show_shape(shape)   shape: arrow walk hand open hit shoot help talk no      for_verb(verb) -> shape
##   picture(name, pixels) -> ImageTexture      every shape, and the signs of signs.gd

const TALL := 40.0			# at 1080 lines
const DARK := "#0a0e12"
const SHAPES := ["arrow", "walk", "hand", "open", "hit", "shoot", "help", "talk", "no"]
const VERBS := {"go": "walk", "take": "hand", "search": "hand", "open": "open", "shut": "open", "hit": "hit", "shoot": "shoot", "help": "help", "talk": "talk", "no": "no"}
const POINTS := {"arrow": Vector2(6, 4), "walk": Vector2(5, 3), "hand": Vector2(18, 5), "open": Vector2(6, 5), "hit": Vector2(5, 5), "shoot": Vector2(20, 20), "help": Vector2(18, 5), "talk": Vector2(8, 32), "no": Vector2(20, 20)}
const FINGERS := "M13.5 23 L11.5 11.5 M18.5 21 L18 7 M23.5 21 L24.5 8 M28 23 L30.5 12.5 M14 30 L7 22.5"
const PALM := "M13 22 L28.5 22 L28 30 Q26.5 35 21 35 Q16 35 13.5 30 Z"
# each: [lines, width] or a filled path. All of it is drawn dark and wide first, then bright
const DRAWN := {
	"arrow": {"fill": "M6 4 L6 29.5 L12.5 23.8 L16.8 33.5 L21.8 31.3 L17.6 21.8 L26 21.2 Z", "colour": "#ffffff"},
	"walk": {"fill": "M5 3 L5 24 L10.4 19.4 L14 27.4 L18.4 25.4 L14.8 17.6 L21.6 17 Z M24 23.5 a2.7 4 0 1 0 5.4 0 a2.7 4 0 1 0 -5.4 0 Z M24.9 31 a1.9 1.7 0 1 0 3.8 0 a1.9 1.7 0 1 0 -3.8 0 Z M31.3 28 a2.7 4 0 1 0 5.4 0 a2.7 4 0 1 0 -5.4 0 Z M32.2 35.4 a1.9 1.7 0 1 0 3.8 0 a1.9 1.7 0 1 0 -3.8 0 Z", "colour": "#bfe0ff"},
	"hand": {"fill": PALM, "lines": FINGERS, "wide": 4.0, "colour": "#fff3c4"},
	"help": {"fill": PALM, "lines": FINGERS, "wide": 4.0, "colour": "#a9f7bd", "over": "M20.8 24 L20.8 32 M16.8 28 L24.8 28"},
	"open": {"fill": "M7 5 L18 5 L18 35 L7 35 Z M21 8 L33 3.5 L33 37 L21 32 Z", "colour": "#fff3c4", "over": "M24.5 19 L24.5 22.5"},
	"hit": {"fill": "M5 5 L11 6 L27 22 L22 27 L6 11 Z M29.5 28 L35 33.5 L33.5 35 L28 29.5 Z", "lines": "M19.5 30.5 L30.5 19.5 M26 26 L33.5 33.5", "wide": 3.6, "colour": "#ffc3a1"},
	"shoot": {"lines": "M20 9.5 a10.5 10.5 0 1 0 0.01 0 Z M20 3 L20 14 M20 26 L20 37 M3 20 L14 20 M26 20 L37 20 M20 19.9 L20 20.1", "wide": 3.0, "colour": "#ffb08a"},
	"talk": {"fill": "M6 7 L34 7 L34 26 L18 26 L8 34 L10 26 L6 26 Z", "colour": "#ffffff", "over": "M12 13.5 L28 13.5 M12 19.5 L23 19.5"},
	"no": {"lines": "M20 6.5 a13.5 13.5 0 1 0 0.01 0 Z M10.6 10.6 L29.4 29.4", "wide": 4.2, "colour": "#ff9c8c"},
	# signs above things, drawn on a dark disc by signs.gd
	"sign_search": {"lines": "M16.5 7 a9 9 0 1 0 0.01 0 Z M23.5 23 L33 32.5", "wide": 4.6, "colour": "#fff3c4", "bare": true},
	"sign_take": {"fill": PALM, "lines": FINGERS, "wide": 4.2, "colour": "#fff3c4", "bare": true},
	"sign_read": {"lines": "M4 20 Q20 5 36 20 Q20 35 4 20 Z M20 16.5 a3.5 3.5 0 1 0 0.01 0 Z", "wide": 3.8, "colour": "#fff3c4", "bare": true},
	"sign_open": {"fill": "M7 5 L18 5 L18 35 L7 35 Z M21 8 L33 3.5 L33 37 L21 32 Z", "colour": "#fff3c4", "bare": true},
	"sign_bench": {"fill": "M7 9 L25 6 L30 12 L25 18 L8 15 Z", "lines": "M17 17 L20 34", "wide": 5.0, "colour": "#fff3c4", "bare": true},
	"sign_stove": {"fill": "M21 3 Q33 14 31 25 Q29 36 20 36 Q10 36 9 25 Q9 18 15 13 Q15 19 19 20 Q23 12 21 3 Z", "colour": "#ffb35c", "bare": true},
	"sign_radio": {"fill": "M6 16 L34 16 L34 34 L6 34 Z", "lines": "M29 15 L33 4 M12 25 L12 25.1 M19 25 L28 25", "wide": 3.6, "colour": "#fff3c4", "bare": true},
}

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
	var tall := pixels(get_viewport().get_visible_rect().size.y) if is_inside_tree() else int(TALL)
	if new_shape == shape and tall == _tall:
		return
	shape = new_shape
	_tall = tall
	if not _headless:
		Input.set_custom_mouse_cursor(picture(shape, tall), Input.CURSOR_ARROW, (POINTS[shape] * tall / 43.0).round())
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
	return clampi(roundi(TALL * high / 1080.0), 32, 96)


func _process(_dt: float) -> void:
	if drawn:
		queue_redraw()


func _draw() -> void:
	if drawn and shape != "":
		draw_texture(picture(shape, _tall), (at - POINTS[shape] * _tall / 43.0).round())


static func picture(name: String, tall: int) -> ImageTexture:
	var key := "%s %d" % [name, tall]
	if not _made.has(key):
		var image := Image.new()
		if image.load_svg_from_string(svg(name), tall / 40.0) != OK:
			image = Image.create_empty(tall, tall, false, Image.FORMAT_RGBA8)
			image.fill(Color.WHITE)
		_made[key] = ImageTexture.create_from_image(image)
	return _made[key]


static func svg(name: String) -> String:
	var how: Dictionary = DRAWN[name]
	var wide: float = how.get("wide", 0.0)
	var edge := 0.0 if how.get("bare", false) else 3.6
	# a little room to the right and below for the shadow. A sign has none and stays in the middle
	var t := '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40" viewBox="0 0 %d %d" stroke-linecap="round" stroke-linejoin="round">' % ([40, 40] if edge == 0.0 else [43, 43])
	if edge > 0.0:
		# the shadow: the same shape a few times, wider and wider, to the lower right
		for w in [8.5, 6.5, 4.5]:
			t += '<g transform="translate(1.4 1.8)">' + _shape(how, "#000000", w, wide, 0.13) + '</g>'
		t += _shape(how, DARK, edge, wide, 1.0)
	t += _shape(how, how.colour, 0.0, wide, 1.0)
	if how.has("over"):
		t += '<path d="%s" fill="none" stroke="%s" stroke-width="2.6"/>' % [how.over, DARK]
	return t + '</svg>'


static func _shape(how: Dictionary, colour: String, more: float, wide: float, strong: float) -> String:
	var t := ""
	if how.has("fill"):
		t += '<path d="%s" fill="%s" fill-opacity="%.2f" stroke="%s" stroke-opacity="%.2f" stroke-width="%.1f"/>' % [how.fill, colour, strong, colour, strong if more > 0.0 else 0.0, maxf(more, 0.1)]
	if how.has("lines"):
		t += '<path d="%s" fill="none" stroke="%s" stroke-opacity="%.2f" stroke-width="%.1f"/>' % [how.lines, colour, strong, wide + more]
	return t
