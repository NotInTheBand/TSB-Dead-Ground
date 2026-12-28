extends RefCounted
## Colours, sizes, letters, pictures and words of the screen. Every number comes from the art team's layout, which was
## drawn for four screens. What lies in between is worked out from those four.
##
## Pictures and letters are read as plain files, without Godot's import step, because a mod is loaded from plain files.
## Beside each lies an .import that says "keep", or Godot would import it and leave the plain file out of an export.
## An exported project also needs them named, under "Filters to export non-resource files" (tried with 4.7.1):
##     dead_ground/art/*, dead_ground/data/*

const INK := Color("0e1213")
const CARD := Color("171c1b")
const CARD_EDGE := Color("59605a")
const CARD_LIT := Color("7c857d")
const CANVAS := Color("3a3c2f")
const WELL := Color("121716")
const WELL_EDGE := Color("6c6e55")
const EMPTY := Color("25271f")
const EMPTY_EDGE := Color("55573f")
const LAM := Color("1c2422")
const LAM_EDGE := Color("77827d")
const CELL := Color("28312f")
const CELL_EDGE := Color("3f4a47")
const TEXT := Color("e9e7dc")
const SOFT := Color("b4b9ae")
const OFF := Color("8b948e")
const TAPE := Color("aca985")
const TAPE_INK := Color("14181a")
const CAN := Color("6fb0ff")
const CAN_FILL := Color("1b3048")
const HEALTH := Color("a3b783")
const HEALTH_OFF := Color("2c332e")
const BREATH := Color("a9c6d2")
const STEP_OFF := Color("4e5751")
const OLD := Color("9aa39d")              # what was last known of somebody
const OLD_BAR := Color("7f8984")
const DOWN := Color("f2a48c")
const DOWN_FILL := Color("3a221d")
const WARN := Color("e7be7c")
const PHOTO := Color("c6c0ae")
const SEAM := Color("4a514c")
const LAMP := Color("ffe3b0")               # a light is on
const RING := Color("fff7e0")               # the camera follows this one
const RING_DARK := Color("0a0e11")
const GOAL := Color("f2c75c")               # the goal, and nothing else

const PATCHES := ["a", "b", "c"]
const PATCH_COLOURS := {"a": Color("e09a62"), "b": Color("86bdb4"), "c": Color("c5b2dc")}

## Things are drawn as `thing-<id>` and painted as things/<id>.png. Whatever has neither gets a plain box.
## The part of each weapon's picture that has something in it: x, y, width, height. All have the same scale.
const WEAPON_PART := {"pistol": Rect2(18, 7, 80, 46), "pistol_quiet": Rect2(18, 7, 96, 46), "pistol_long": Rect2(0, 6, 146, 46),
	"spade": Rect2(0, 11, 120, 30), "crowbar": Rect2(0, 11, 120, 38),
	"rifle_sniper": Rect2(0, 8, 120, 32), "rifle": Rect2(0, 13, 120, 32), "machine_gun": Rect2(0, 12, 120, 34)}
const WEAPONS := ["pistol", "pistol_quiet", "pistol_long", "spade", "crowbar"]
## The painted portraits, 300 x 360: the middle of the head from the left, then where the part for the card begins above,
## then the same for a small square face, and how large that is. Whoever plays without one of these gets the first.
const FACES := {"driver": [148, -10, 152, 2, 216], "signaller": [156, -6, 152, 6, 222], "medic": [150, 2, 150, 14, 216], "scout": [166, 4, 166, 14, 222],
	"aska": [150, 4, 150, 12, 222], "ilka": [150, 4, 150, 12, 222], "man": [150, 4, 150, 8, 222], "zakhar": [150, 4, 150, 8, 222], "timur": [150, 4, 150, 8, 222],
	"lyosha": [150, 4, 150, 8, 222], "kostya": [150, 4, 150, 8, 222], "hollis": [150, 4, 150, 8, 222], "amory": [150, 4, 150, 8, 222], "marsh": [150, 4, 150, 8, 222],
	"doyle": [150, 4, 150, 8, 222], "belova": [150, 4, 150, 8, 222], "lapin": [150, 4, 150, 8, 222], "mother": [150, 4, 150, 8, 222], "nance": [150, 4, 150, 8, 222]}
const TRAITS := ["eyes", "hands", "legs", "nerve"]
const CONDITIONS := {"wounded": "wound", "bandaged": "bandaged", "tired": "winded", "bleeding": "wound", "grabbed": "held", "slow": "stop"}
## Not ills, only what one wears: quieter, and with the picture of the thing. The torch has a place of its own.
const WORN := {"overshoes": "overshoes"}

## Height 1080 or 720, letters 100 or 150 %. h: the card, faceh: the face on it, oh: all orders, hk and hw: key and word of a hint.
const _AT := {
	"1080": {"pad": 12, "gap": 12, "map": 212, "h": 160, "faceh": 196, "face": 156, "c1": 252, "c2": 204, "tape": 32, "big": 24, "name": 19, "body": 15,
		"small": 14, "num": 30, "sign": 18, "cellw": 76, "cellh": 52, "oh": 184, "g": 4, "pocket": 64, "cut": 12, "bar": 12, "frw": 192, "frh": 56, "fgap": 8, "fy": 96,
		"ownw": 140, "ownh": 52, "hintw": 166, "hinth": 52, "hk": 22, "hw": 19, "goal": 44},
	"720": {"pad": 10, "gap": 8, "map": 156, "h": 132, "faceh": 150, "face": 112, "c1": 188, "c2": 160, "tape": 26, "big": 19, "name": 15, "body": 13,
		"small": 12, "num": 23, "sign": 14, "cellw": 58, "cellh": 40, "oh": 148, "g": 4, "pocket": 48, "cut": 10, "bar": 10, "frw": 152, "frh": 44, "fgap": 6, "fy": 72,
		"ownw": 106, "ownh": 42, "hintw": 136, "hinth": 42, "hk": 17, "hw": 15, "goal": 34},
	"1080+": {"pad": 12, "gap": 12, "map": 216, "h": 216, "faceh": 236, "face": 176, "c1": 336, "c2": 284, "tape": 44, "big": 34, "name": 28, "body": 23,
		"small": 21, "num": 40, "sign": 24, "cellw": 92, "cellh": 68, "oh": 236, "g": 4, "pocket": 72, "cut": 14, "bar": 14, "frw": 244, "frh": 72, "fgap": 8, "fy": 96,
		"ownw": 176, "ownh": 72, "hintw": 228, "hinth": 72, "hk": 31, "hw": 28, "goal": 60},
	"720+": {"pad": 10, "gap": 8, "map": 140, "h": 168, "faceh": 170, "face": 104, "c1": 228, "c2": 184, "tape": 32, "big": 27, "name": 22, "body": 19,
		"small": 18, "num": 26, "sign": 20, "cellw": 52, "cellh": 49, "oh": 176, "g": 4, "pocket": 46, "cut": 10, "bar": 10, "frw": 202, "frh": 54, "fgap": 6, "fy": 72,
		"ownw": 144, "ownh": 54, "hintw": 160, "hinth": 48, "hk": 21, "hw": 19, "goal": 38},
}

var m := {}                 # the sizes for this window
var small_one := false      # a low card: some gaps are narrower
var tall_one := false       # large letters on a large window
var worded := true          # the orders have their word under the sign
var words := {}
var things := {}            # data/things.json: what each is for
var normal: Font
var bold: Font
var _folder := ""
var _pictures := {}
var _boxes := {}
var _widths := {}


func setup(lib) -> void:
	_folder = lib.folder.path_join("art")
	words = lib.json("data/words")
	things = lib.json("data/things")
	normal = _letters("open-sans-latin-600-normal.woff2", false)
	bold = _letters("open-sans-latin-700-normal.woff2", true)


## Our file has Latin letters only. For names in other scripts the engine's own font comes next, then the system's.
func _letters(file: String, thick: bool) -> Font:
	var other: Font = ThemeDB.fallback_font
	if thick and other != null:
		var stout := FontVariation.new()
		stout.base_font = other
		stout.variation_embolden = 0.4
		other = stout
	var bytes := FileAccess.get_file_as_bytes(_folder.path_join("fonts").path_join(file))
	if bytes.is_empty():
		push_warning("Dead Ground: %s is missing, so the letters look different" % file)
		return other
	var font := FontFile.new()
	font.data = bytes
	font.allow_system_fallback = true
	if other != null:
		font.fallbacks = [other]
	return font


# ---------- sizes

func measure(window: Vector2, percent: float) -> void:
	var s := minf(window.x / 1920.0, window.y / 1080.0)
	var high := clampf(s * 1080.0, 720.0, 1080.0)
	var t := (high - 720.0) / 360.0
	var p := clampf((percent - 100.0) / 50.0, 0.0, 1.0)
	var times := s * 1080.0 / high              # only beyond 1080 and below 720
	var base := {}
	for k in _AT["1080"]:
		base[k] = lerpf(lerpf(_AT["720"][k], _AT["1080"][k], t), lerpf(_AT["720+"][k], _AT["1080+"][k], t), p)
	small_one = base.h < 170.0
	tall_one = base.h > 200.0
	worded = base.cellw >= base.small * 3.9
	m = {}
	for k in base:
		m[k] = maxi(1, roundi(base[k] * times))
	m.w = roundi(window.x)
	m.H = roundi(window.y)
	m.key = m.small
	m.one = maxi(1, roundi(times))
	m.L = lh(m.body)
	m.LS = lh(m.small)
	_widths.clear()
	_boxes.clear()
	_pictures.clear()


## Height of one line, as in the art team's page: always even.
static func lh(size: int) -> int:
	return ceili(size * 1.36 / 2.0) * 2


func wide(s: String, size: int, thick := false) -> int:
	var key := "%d|%d|%s" % [size, int(thick), s]
	if not _widths.has(key):
		if _widths.size() > 500:
			_widths.clear()
		_widths[key] = ceili((bold if thick else normal).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) + 2
	return _widths[key]


func high(s: String, size: int, w: float, lines := -1) -> int:
	return ceili(normal.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w, size, lines, WRAP).y)

const WRAP := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE


# ---------- words

## Our own text for a name like "orders.move". `with` fills in {n} and the like. A name nobody wrote a text for comes back
## as a readable word, so that a new thing in the rules is never an empty field.
func say(path: String, with := {}) -> String:
	var at = words
	for part in path.split("."):
		at = at.get(part) if at is Dictionary else null
	if not at is String:
		return path.get_slice(".", path.get_slice_count(".") - 1).replace("_", " ").capitalize() if at == null else ""
	return fill(at, with)


func has(path: String) -> bool:
	var at = words
	for part in path.split("."):
		at = at.get(part) if at is Dictionary else null
	return at != null


## Fills everything in at once, so that a name which itself looks like {p2} stays what it is.
static func fill(s: String, with: Dictionary) -> String:
	if with.is_empty() or not s.contains("{"):
		return s
	var out := ""
	var from := 0
	while true:
		var a := s.find("{", from)
		var b := s.find("}", a) if a >= 0 else -1
		if b < 0:
			return out + s.substr(from)
		var k := s.substr(a + 1, b - a - 1)
		out += s.substr(from, a - from) + (str(with[k]) if with.has(k) else s.substr(a, b - a + 1))
		from = b + 1
	return out


## Text from others: one line, no control signs, nothing that turns the writing direction for what follows, not endless,
## and no towers of accents that reach over other lines.
static func tame(what, most := 40) -> String:
	var s := str(what) if what != null else ""
	var out := ""
	var marks := 0
	var n := 0
	for i in mini(s.length(), most * 8):
		var c := s.unicode_at(i)
		if c == 10 or c == 13 or c == 9 or c == 0x2028 or c == 0x2029 or c == 0xa0 or c == 0x3000:
			c = 32
		if c < 32 or (c >= 127 and c < 160) or (c >= 0x202a and c <= 0x202e) or (c >= 0x2066 and c <= 0x2069) or c == 0x200e or c == 0x200f \
				or c == 0x061c or c == 0xfeff or c == 0x200b or c == 0xad or (c >= 0xfff0 and c <= 0xffff) or (c >= 0xd800 and c <= 0xdfff):
			continue
		if (c >= 0x300 and c <= 0x36f) or (c >= 0x483 and c <= 0x489) or (c >= 0x1ab0 and c <= 0x1aff) or (c >= 0x1dc0 and c <= 0x1dff) \
				or (c >= 0x20d0 and c <= 0x20ff) or (c >= 0xfe20 and c <= 0xfe2f):
			marks += 1
			if marks > 2:
				continue
		else:
			marks = 0
			n += 1
			if n > most:
				out += "…"
				break
		out += String.chr(c)
	return out.strip_edges()


## A name inside of a sentence keeps its own writing direction.
static func apart(who: String) -> String:
	for i in who.length():
		var c := who.unicode_at(i)
		if c >= 0x590 and c <= 0x8ff or c >= 0xfb1d and c <= 0xfefc:
			return String.chr(0x2068) + who + String.chr(0x2069)
	return who


static func clock(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	return "%d:%02d" % [s / 60, s % 60]


# ---------- pictures

## A picture drawn for exactly this size: `times` is pixels for one unit of the drawing. `how`: "" or "grey" (somebody
## who is down). null if there is no such file.
func picture(n: String, times: float, how := "") -> Texture2D:
	var key := "%s|%.3f|%s" % [n, times, how]
	if not _pictures.has(key):
		var got: Texture2D = null
		if n.begins_with("thing-"):
			got = _painted_thing(n.trim_prefix("thing-"), roundi(48.0 * times))
		var text := "" if got != null else FileAccess.get_file_as_string(_folder.path_join("svg").path_join(n + ".svg"))
		if text != "":
			var image := Image.new()
			if image.load_svg_from_string(text, times) == OK:
				if how == "grey":
					image.adjust_bcs(0.62, 1.0, 0.25)
				image.fix_alpha_edges()
				got = ImageTexture.create_from_image(image)
		_pictures[key] = got
	return _pictures[key]


## A painted thing. Below 24 pixels the drawn one is clearer, if there is one.
func _painted_thing(id: String, size: int) -> Texture2D:
	if size < 24 and FileAccess.file_exists(_folder.path_join("svg").path_join("thing-" + id + ".svg")):
		return null
	var image := _painted("things", id)
	if image == null or size < 1:
		return null
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


func _painted(where: String, n: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(_folder.path_join(where).path_join(n + ".png"))
	var image := Image.new()
	if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK:
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


## A painted face, cut for exactly this place, before cold daylight. `how`: "", "grey" (down) or "away" (out of earshot).
func face(who: String, w: int, h: int, how := "") -> Texture2D:
	if w < 1 or h < 1:
		return null
	var key := "face|%s|%d|%d|%s" % [who, w, h, how]
	if not _pictures.has(key):
		var image := _painted("faces", who)
		if image != null:
			var c: Array = FACES.get(who, FACES.driver)
			var small := w == h
			var high: float = c[4] if small else 352.0
			var wide_ := high * w / h
			var mid: float = clampf(c[2] if small else c[0], minf(150.0, wide_ / 2.0), maxf(150.0, 300.0 - wide_ / 2.0))
			var part := Rect2i(roundi(mid - wide_ / 2.0), c[3] if small else c[1], roundi(wide_), roundi(high))
			var light := Gradient.new()
			light.offsets = [0.0, 0.5, 1.0]
			light.colors = [Color("929ca0"), Color("626b6f"), Color("3a4246")]
			var under := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			for y in 16:
				for x in 16:
					under.set_pixel(x, y, light.sample((x + y) / 30.0))
			under.resize(part.size.x, part.size.y, Image.INTERPOLATE_BILINEAR)
			under.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), -part.position)
			under.resize(w, h, Image.INTERPOLATE_LANCZOS)
			match how:
				"grey": under.adjust_bcs(0.62, 1.0, 0.25)
				"away": under.adjust_bcs(0.72, 1.0, 0.0)
			_pictures[key] = ImageTexture.create_from_image(under)
		else:
			_pictures[key] = null
	return _pictures[key]


func tile(n: String) -> Texture2D:
	if not _pictures.has(n):
		var image := Image.new()
		var bytes := FileAccess.get_file_as_bytes(_folder.path_join("tiles").path_join(n + ".png"))
		_pictures[n] = ImageTexture.create_from_image(image) if not bytes.is_empty() and image.load_png_from_buffer(bytes) == OK else null
	return _pictures[n]


## A plate with cut corners. `which` names them: "tl tr br bl".
func box(fill_with: Color, edge: Color, line: int, cut: int, which: String) -> StyleBoxFlat:
	var key := "%s|%s|%d|%d|%s" % [fill_with, edge, line, cut, which]
	if not _boxes.has(key):
		var b := StyleBoxFlat.new()
		b.bg_color = fill_with
		b.border_color = edge
		b.set_border_width_all(line)
		b.corner_detail = 1
		for c in [["tl", CORNER_TOP_LEFT], ["tr", CORNER_TOP_RIGHT], ["br", CORNER_BOTTOM_RIGHT], ["bl", CORNER_BOTTOM_LEFT]]:
			if which.contains(c[0]):
				b.set_corner_radius(c[1], cut)
		b.anti_aliasing_size = 0.6
		_boxes[key] = b
	return _boxes[key]


func thing_art(id: String) -> String:
	for f in ["svg/thing-%s.svg", "things/%s.png"]:
		if id.is_valid_ascii_identifier() and FileAccess.file_exists(_folder.path_join(f % id)):
			return "thing-" + id
	return "thing-other"


## Weapons can lie in a pocket, too.
func thing_name(id: String) -> String:
	return say("things.%s.name" % id) if has("things." + id) or not has("weapons." + id) else say("weapons.%s.name" % id)


## One sentence that says what a thing is for.
func thing_hint(id: String) -> String:
	return text(dict(things, id), "hint")


func weapon_art(id: String) -> String:
	return "weapon-" + id if WEAPONS.has(id) else ""


func face_art(role: String) -> String:
	return role if FACES.has(role) else "driver"


# ---------- reading a view that may have holes

static func num(d, k: String, other := 0.0) -> float:
	var v = d.get(k) if d is Dictionary else null
	return float(v) if (v is float or v is int) and is_finite(v) else other


static func text(d, k: String, other := "") -> String:
	var v = d.get(k) if d is Dictionary else null
	return v if v is String else other


static func list(d, k: String) -> Array:
	var v = d.get(k) if d is Dictionary else null
	return v if v is Array else []


static func dict(d, k: String) -> Dictionary:
	var v = d.get(k) if d is Dictionary else null
	return v if v is Dictionary else {}


## Places come as Vector2 from the same program and as [x, z] over the network.
static func place(v, other := Vector2.INF) -> Vector2:
	if v is Vector2:
		return v
	if v is Array and v.size() >= 2 and (v[0] is float or v[0] is int) and (v[1] is float or v[1] is int):
		return Vector2(v[0], v[1])
	return other
