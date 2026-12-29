extends Label
## One line at a time for somebody who has never played this, at the moment when it can be done: walk, use what is beside
## you, look around, the camera, the backpack, the other weapon, heal. Each goes once it was done, and none comes back while
## the program runs. The same in the Yard and in Defilade.

## In this order when more than one could be told. A scene can keep some back until its course asks for them (`lessons`).
const LINES := {
	"heal": "You are hurt. %heal% uses what helps, also out of the backpack.",
	"run": "Right click twice: run. It is loud.",
	"choose": "Left click: choose yourself.",
	"walk": "Right click: walk there.",
	"do": "%do%: do what stands beside you, as the hint there says. A right click on it does the same.",
	"drive": "Right click the road: drive there. %hold% stops, %do%: get out.",
	"torch": "%torch%: your torch. You see farther, and so do they.",
	"alt": "Hold Alt and point: look there. You see only what your person looks at.",
	"aim": "Right click a tin. The pointer shows whether it can hit.",
	"swap": "Tab: the other weapon.",
	"pack": "%pack%: your bag. Left click uses a thing, right click moves it.",
	"look": "%look%, then a click: your person keeps watching there.",
	"camera": "W A S D or the middle button moves the view, Q and E turn it. F1 twice: it follows you again.",
}
const URGENT := ["heal", "run"]		# these don't wait until somebody has finished speaking
const NOBODY := "Nobody is chosen, so nobody goes. Left click your person, or press F1."
const STANDS := "Paused. Look around and give orders. Space goes on."
const LEAST := 2.5			# seconds, so that a line can be read even if somebody does it at once
const MOST := 20.0			# who hasn't done it by then has read it. It comes back once, where it is needed next
const REST := 4.0			# nothing for a moment after each

var look:				# screen/look.gd: letters and their size, and the paper everything on the street is written on
	set(to):
		look = to
		var paper: Texture2D = look.paint("grounds/paper_dark") if look != null else null
		if paper != null:
			var s := StyleBoxTexture.new()
			s.texture = paper
			s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
			s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
			s.set_content_margin_all(12)
			add_theme_stylebox_override("normal", s)
var nobody := false			# an order was given and nobody is chosen: stays until somebody is
var keys := Callable()		# screen/screen.gd, key_name: what is printed on the key
var third := ""			# in place of "do", where a scene has nothing to search
var third_by = 12.0		# what ends it: "hands" full, sitting in a "car", or so many seconds
var now := ""				# the line that stands there
var gone := {}				# those that were done or have stood there long enough
var done := {}				# those that were really done: they never come back
var on := true				# off: nothing is taught

var _kept := []				# not before the scene's course asks for it
var _asked := {}			# line -> where: [x, z] or null
var _dressings = null		# {"near": [x, z, metres], "text"}: where there are some, for whoever has none
var _back := {}				# line -> true: came back once
var _speaks := 0.0			# seconds until whoever speaks beside them is through
var _driven := 0.0
var _time := -1.0
var f_near := false		# F would do something a few steps away (`near_thing` in screen/screen.gd)
var _ran := 0.0
var _rounds := -1

var _stands := false
var _shown := 0.0
var _rest := 0.0
var _walked := 0.0
var _last = null
var _pack_was = null
var _weapon_was = null
var _scenes := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.165, 0.172, 0.142, 0.95)
	s.set_corner_radius_all(2)
	s.set_content_margin_all(12)
	add_theme_stylebox_override("normal", s)
	add_theme_color_override("font_color", Color("#f2ede1"))
	visible = false


## The blue pencil at its edge: this one is about keys, not about the story.
func _draw() -> void:
	draw_rect(Rect2(-5, -4, size.x + 10, size.y + 8), Color(0, 0, 0, 0.16), false, 6.0)
	draw_rect(Rect2(0, 0, 3, size.y), Color("#8fb6ee"))


## A scene begins. How to search is told only in the first scene somebody plays.
func begin(own: String, by, scene := {}) -> void:
	var how: Dictionary = scene.get("lessons", {})
	_kept = how.get("waits", [])
	_dressings = how.get("dressings")
	_asked = {"choose": null}
	_speaks = 0.0
	_time = -1.0
	_rounds = -1
	if own != "":
		gone.erase("do")
	elif _scenes > 0:
		gone["do"] = true
	_scenes += 1
	third = own
	third_by = by
	now = ""
	_last = null
	_pack_was = null
	_weapon_was = null


## Whether somebody has to choose their own person first, which is the first thing to learn here.
func begins_unchosen() -> bool:
	return "choose" in _kept and on and not done.has("choose")


## Space: everything stands still, and no tick comes by to say so.
func stand(yes: bool) -> void:
	_stands = yes
	text = STANDS if yes else ""
	visible = yes


## In every tick. `did`: what screen/steer.gd has noticed.
func hear(view: Dictionary, news: Array, dt: float, did := {}) -> void:
	if _stands or not view.has("me"):
		return
	for n in news:
		if n.get("kind", "") == "lesson":
			_ask(n)
		elif n.get("kind", "") == "say" and n.get("how", "") in ["near", "shout", "all"]:
			_speaks = maxf(_speaks, float(n.get("seconds", 0.0)) + 0.6)		# the next line of the same talk comes sooner than that
	# several steps of the rules can lie between two views on a slow computer
	var now_: float = float(view.get("time", 0.0))
	if _time >= 0.0 and now_ > _time:
		dt = minf(now_ - _time, 1.0)
	_time = now_
	_speaks -= dt
	if nobody and view.me.state == "up" and now != "choose":
		text = NOBODY
		visible = true
		return
	var me: Dictionary = view.me
	if me.get("counter") is Dictionary or me.get("squad") is Dictionary or me.get("trade") is Dictionary and not me.trade.is_empty():
		visible = false			# a table lies there, and none of the lines is about it
		return
	var here := Vector2(me.at[0], me.at[1])
	var step: float = here.distance_to(_last) if _last != null and here.distance_to(_last) < 4.0 else 0.0
	if me.get("car") is Dictionary:
		_driven += step if me.car.get("drives", false) else 0.0
	elif step < 2.0:
		_walked += step
		_ran += step if me.act == "run" else 0.0
	_last = here
	_note_done(view, news, did)
	_shown += dt
	if now in ["walk", "do", "drive"] and not gone.has(now) and not _fits(now, view):		# got in or out meanwhile: another time
		now = ""
	_rest = maxf(0.0, _rest - dt)
	if now != "" and (_shown > LEAST and gone.has(now) or _shown > MOST and not (now == "do" and third != "" and third_by is String)):
		gone[now] = true
		now = ""
		_rest = REST
	# whoever fights or lies on the ground has no time to read
	var calm: bool = me.state == "up" and me.get("held", 0) == 0
	if now == "" and _rest <= 0.0 and calm and on:
		for id in LINES:
			if not gone.has(id) and (_speaks <= 0.0 or id in URGENT) and (not id in _kept or _asked.has(id)) and _fits(id, view):
				now = id
				_shown = 0.0
				break
	visible = now != "" and calm and on
	if visible:
		text = _said(now, me)


## The course asks for a line. Whoever was told and didn't do it is told once more.
func _ask(n: Dictionary) -> void:
	var id := str(n.get("id", ""))
	if n.get("gone", false):
		gone[id] = true
		return
	_asked[id] = n.get("at")
	_again(id)


func _again(id: String) -> void:
	if gone.has(id) and not done.has(id) and not _back.has(id) and now != id:
		gone.erase(id)
		_back[id] = true


func _said(id: String, me: Dictionary) -> String:
	if id == "do":
		var signs: Array = me.get("signs", []).filter(func(s): return s[2])
		if not signs.is_empty():
			return "%s: right click on its sign." % signs[0][1]
		if third != "":
			return third
	if id == "heal" and not _has(me, ["dressing", "tin"]):
		return _dressings.text
	var out: String = LINES[id]
	for k in ["do", "heal", "pack", "look", "torch", "hold"]:
		out = out.replace("%" + k + "%", keys.call(k) if keys.is_valid() else {"do": "F", "heal": "G", "pack": "B", "look": "R", "torch": "L", "hold": "H"}[k])
	return out


## Can it be done right now, and is it worth knowing?
func _fits(id: String, view: Dictionary) -> bool:
	var me: Dictionary = view.me
	var on_foot: bool = not me.get("car") is Dictionary
	match id:
		"choose":
			return id in _kept		# elsewhere one begins with oneself chosen
		"walk":
			return on_foot and (gone.has("choose") or not "choose" in _kept)
		"drive":
			return not on_foot and me.car.get("drives", false)
		"run":
			return id in _kept and on_foot
		"torch":
			return on_foot and _walked > 20.0 and not "torch" in me.get("conditions", []) and _has(me, ["torch"])
		"aim":
			return id in _kept and me.get("weapon", {}).has("clip") and _near_tin(view)
		"do":
			return _walked > 0.5 and (third != "" or view.get("at_hand") is Dictionary or f_near)
		"alt":
			return on_foot and (_walked > 6.0 or _asked.has(id))
		"camera":
			return on_foot and _walked > 14.0
		"heal":
			if float(me.health) >= 60.0:
				return false
			return _has(me, ["dressing", "tin"]) or _dressings != null and _last.distance_to(Vector2(_dressings.near[0], _dressings.near[1])) < float(_dressings.near[2])
		"pack":
			return me.get("pack") is Dictionary and (me.pack.get("holds", []).any(func(b): return b is Dictionary) or _asked.has(id))
		"swap":
			return me.get("other") is Dictionary
		"look":
			return on_foot and (_asked.has(id) or me.get("men", []).size() > 0 and _walked > 30.0)
	return false


func _near_tin(view: Dictionary) -> bool:
	return view.get("spots", {}).values().any(func(x): return x.kind == "tin" and not x.get("searched", false) and _last.distance_to(Vector2(x.at[0], x.at[1])) < 22.0)


func _has(me: Dictionary, things: Array) -> bool:
	var all: Array = me.get("bag", []) + (me.pack.get("holds", []) if me.get("pack") is Dictionary else [])
	return all.any(func(b): return b is Dictionary and b.get("thing", "") in things)


## All from the start: nobody is told what they have already done.
func _note_done(view: Dictionary, news: Array, did: Dictionary) -> void:
	var me: Dictionary = view.me
	if did.get("chosen", false):
		_did("choose")
	if _walked > 3.0:
		_did("walk")
	if _driven > 20.0:
		_did("drive")
	if _ran > 5.0:
		_did("run")
	if "torch" in me.get("conditions", []):
		_did("torch")
	if third == "":
		if me.get("doing") is Dictionary or me.get("car") is Dictionary or news.any(func(n): return n.get("kind", "") == "found"):
			_did("do")
		elif view.get("at_hand") is Dictionary and me.get("car") == null and view.at_hand.get("verbs", []).any(func(v): return v is Dictionary and v.get("how", "") == "drive"):
			_again("do")			# at the open door of the car
	elif third_by is String:
		if third_by == "hands" and me.get("hands", "") != "" or third_by == "car" and me.get("car") is Dictionary:
			_did("do")
	elif now == "do" and _shown > float(third_by):
		_did("do")
	var there = _asked.get("alt")
	if there == null and float(did.get("alt", 0.0)) > 1.0:
		_did("alt")
	elif there != null and float(did.get("alt", 0.0)) > 0.3 and absf(angle_difference(float(me.facing), (Vector2(there[0], there[1]) - _last).angle())) < deg_to_rad(30.0):
		_did("alt")
	for k in ["camera", "look", "pack"]:
		if did.get(k, false):
			_did(k)
	if me.get("doing") is Dictionary and me.doing.get("what", "") in ["bandage", "eat"]:
		_did("heal")
	var weapon: Dictionary = me.get("weapon", {})
	var id := str(weapon.get("id", ""))
	if _weapon_was != null and me.get("other") is Dictionary and me.other.id == _weapon_was:
		_did("swap")
	if _weapon_was == id and int(weapon.get("rounds", 0)) < _rounds and _near_tin(view):
		_did("aim")
	if weapon.has("clip") and int(weapon.rounds) == 0 and _rounds > 0:
		_again("swap")
	_rounds = int(weapon.get("rounds", 0))
	_weapon_was = id


func _did(id: String) -> void:
	gone[id] = true
	done[id] = true


## At the top, in the middle: never on the ground that one walks to.
func place(from: float, card_top: float, big: float) -> void:
	add_theme_font_size_override("font_size", int(18 * big) if look == null else maxi(16, look.m.name))
	if look != null:
		add_theme_font_override("font", look.normal)
	reset_size()
	var win := get_viewport_rect().size
	position = Vector2((win.x - size.x) / 2.0, minf(from, card_top - size.y))
