extends RefCounted
## The side of a friend who joined. It has the same functions as rules/world.gd for whoever shows a player's view: tick,
## wish, view, news, over. Behind them are packets instead of rules.
##
##   setup(lib, name, role, mark_at)   # mark_at: where this computer keeps its mark, only for tries
##   send = func(bytes, sure)
##   came(bytes)                       # from the carrier
##   hello()                           # once the line stands
##   stage                             # "" | "room" | "match" | "over" (see `why`)
##   signal begins(scene, players)     # load it, give `ground` if there is one, then call loaded()
##   seat(role, ready)   leave()
##   window(screen)                    # with every new view: the map it has seen goes into the save, and comes back from it
##
## Others are shown LATE seconds behind, evenly between two views, so that a lost packet isn't seen. Their own person can't
## wait that long: `ground` walks it at once, as the rules will, and what the host says pulls it right softly.

signal begins(scene: String, players: Array)
signal changed				# the room

const LATE := 0.15
const LATE_HERE := 0.05		# the same for the host's own window: nothing gets lost on the way
const VIEWS := 40
const PART_EVERY := 20.0	# seconds
const ORDERS := ["go", "attack", "use", "help", "hold", "pocket", "ability"]

var send: Callable
var stage := ""
var why := ""				# in words, why it is over
var seats: Array = []		# who is there now, the host first: {"id", "name", "role", "ready", "fixed"}. Changes in a match, too
var mine := 0				# which of the seats is ours
var me := ""				# id of our person, "p1" to "p8"
var players: Array = []		# who plays now: {"id", "name", "role"}
var ground = null			# optional: the place, as docs/BODY.md, "Body", says it
var over := {}
var time := 0.0				# of the scene, as shown now
var both_know := {}			# as in host.gd
var made_up: Array = []		# scenes that aren't files, for tests
var late := LATE
var quiet := 0.0			# seconds without a word from the host
var told := {"packets": 0, "bytes": 0, "views": 0, "wholes": 0, "asked": 0, "far": 0.0, "snaps": 0}

var _lib
var _mark_at := ""
var _asked := 0				# how often a host wanted a mark
var _wire
var _wire_scene
var _shape
var _hero
var _numbers := {}
var _like_w := {}			# what the rules' walking asks the world for. A new question there needs its answer here
var _name := ""
var _role := ""
var _round := 0
var _loaded := false
var _scene := {}
var _kept := {}				# number -> view, as it came
var _views: Array = []		# the last few, by time: [{"time", "v"}]
var _newest := {}
var _last := 0				# number of the newest
var _news: Array = []		# [{"time", "news"}]
var _told_at_once: Array = []
var _clock := 0.0			# ours
var _part					# together/window_part.gd
var _window = null
var _part_told := PackedByteArray()
var _part_in := 0.0
var _part_back := {}
var _ahead: Array = []		# how much the host's time was ahead of our clock, for each of the last views
var _play := -1.0
var _look_stays := false				# a look that goes on until the next order
var _look = null
var _look_n := 0
var _look_told := 0
var _answered := 0
var _answer_in := 0.0
var _lost_thread := -9.0
var _wishes := 0
var _strange := 0

# the own person, guessed
var _h := {}				# as much of a person as the rules' own walking asks for
var _guess := {}			# {"at", "run", "n": number of the wish, "till": how near} while they walk by themselves
var _pos := Vector2.ZERO	# where the ground has them
var _off := Vector2.ZERO	# what is still wrong in the picture, and fades
var _face := 0.0
var _trail: Array = []		# [time, place] of the last seconds
var _stands := 0.0
var _there := false			# put on the ground
var _walked := false		# the last place was a guess
var _guess_ended := -9.0


func setup(lib, name_: String, role: String, mark_at := "") -> void:
	_lib = lib
	_name = name_
	_role = role
	_mark_at = mark_at if mark_at != "" else lib.of("together/mark").WHERE
	_wire = lib.of("together/wire").new()
	_wire_scene = lib.of("together/wire").new()
	_shape = lib.of("together/shape")
	_shape.learn(lib)
	_part = lib.of("together/window_part")
	_hero = lib.of("rules/hero")
	_numbers = lib.json("data/numbers")
	_like_w = {"numbers": _numbers, "things": lib.of("rules/things"), "hold": true, "level": "hard"}


func hello() -> void:
	var same = _lib.of("together/same")
	quiet = 0.0
	_to("H", {"game": "dead_ground", "wire": same.WIRE, "print": same.print_of(_lib)}, true)


## By what this match knows us. It is another mark in every match and says nobody who we are.
func _say_mark(match_id: String) -> void:
	var mark: String = _lib.of("together/mark").of(match_id, _mark_at)
	_asked += 1
	if mark != "" and _asked < 100:
		_to("E", {"match": match_id, "mark": mark, "name": _shape.name_of(_name, "Friend"), "role": _role}, true)


func seat(role: String, ready: bool) -> void:
	_to("S", {"role": role, "ready": ready}, true)


func leave() -> void:
	if stage in ["room", "match"]:
		_hand_in_now()
		_raw(_head("Q"), true)
	_end("You have left.")


func _end(text: String) -> void:
	if stage != "over":
		stage = "over"
		why = text
		changed.emit()


## The carrier lost the line.
func gone() -> void:
	_end("The host doesn't answer. Either their game has ended or the line is gone. If the match is still running, join again and you are who you were." if stage != "" else "Nobody answered there.")


func loaded(scene: Dictionary) -> void:
	_scene = scene
	var places = _lib.of("rules/places")
	_wire_scene.know(places.files(_lib, places.as_written(_lib, both_know if not both_know.is_empty() else scene)))
	_loaded = true
	_kept = {}
	_views = []
	_newest = {}
	_last = 0
	_news = []
	_told_at_once = []
	_ahead = []
	_play = -1.0
	_answered = 0
	_look = null
	_window = null
	_part_told = PackedByteArray()
	_part_in = PART_EVERY
	_part_back = {}
	_look_stays = false
	_wishes = 0
	_guess = {}
	_trail = []
	_there = false
	_off = Vector2.ZERO
	over = {}
	_h = {"stance": "walk", "tired": false, "overshoes": false, "drags": "", "look": null, "moved": 0.0, "facing": 0.0, "at": Vector2.ZERO, "before": Vector2.ZERO, "wounds": 0, "mode": "walk"}
	_to("L", _round, true)


## Whether there is something to show yet.
func has_view() -> bool:
	return not _newest.is_empty()


# ---------------------------------------------------------------- what comes in

func came(bytes: PackedByteArray) -> void:
	if stage == "over" or bytes.is_empty() or bytes.size() > 400000:
		return
	quiet = 0.0
	told.packets += 1
	told.bytes += bytes.size()
	match char(bytes[0]) if bytes[0] < 128 else "?":
		"m":
			var v = _wire.read(bytes, 1)
			if _shape.fits(v, _shape.MATCH):
				_say_mark(v["match"])
		"h":
			var v = _wire.read(bytes, 1)
			if _shape.fits(v, _shape.WELCOME):
				if stage == "":
					stage = "room"
				changed.emit()
		"n", "q":
			var v = _wire.read(bytes, 1)
			_end(_shape.line_of(v.text, 300) if _shape.fits(v, _shape.TEXT) else "The host has hung up.")
		"r":
			var v = _wire.read(bytes, 1)
			if stage == "" or not _shape.fits(v, _shape.ROOM) or v.seat >= v.seats.size():
				return
			seats = v.seats
			for s in seats:
				s.name = _shape.name_of(s.name, "Friend")
			mine = v.seat
			if stage == "match" and v.running and seats.all(func(s): return s.id != null):
				players = seats.map(func(s): return {"id": s.id, "name": s.name, "role": s.role})
			if stage == "match" and not v.running:
				stage = "room"
				_loaded = false
			changed.emit()
		"b":
			var v = _wire.read(bytes, 1)
			# the scene is only a name of one of our own files
			if stage == "" or not _shape.fits(v, _shape.BEGIN) or not v.players.any(func(p): return p.id == v.you) or not _is_scene(v.scene):
				if stage != "":
					_strange_one()
				return
			_round = clampi(v.round, 0, 255)
			me = v.you
			players = v.players
			for p in players:
				p.name = _shape.name_of(p.name, "Friend")
			_loaded = false
			stage = "match"
			changed.emit()
			begins.emit(v.scene, v.players)
		"v":
			if _loaded and bytes.size() > 10 and bytes[1] == _round:
				_view_came(bytes)
		"k":
			if _loaded and bytes.size() > 2 and bytes[1] == _round:
				_part_back = _part.from_bytes(bytes.slice(2))
		"e":
			if _loaded and bytes.size() > 2 and bytes[1] == _round:
				_news_came(_wire_scene.read(bytes, 2))


## With every new view, for whoever shows it. `screen` (screen/screen.gd) gets back what this window, or the one before it, handed
## in earlier, and every PART_EVERY seconds the host gets what it wants in the save, if that has changed (window_part.gd).
func window(screen) -> void:
	_window = weakref(screen)
	if not _part_back.is_empty():
		screen.take_kept(_part_back)
		_part_back = {}
	if _part_in <= 0.0:
		_hand_in_now()


func _hand_in_now() -> void:
	_part_in = PART_EVERY
	var screen = _window.get_ref() if _window != null else null
	if stage != "match" or not _loaded or screen == null:
		return
	var bytes: PackedByteArray = _part.to_bytes(screen.kept())
	if bytes == _part_told:
		return
	_part_told = bytes
	for piece in _part.pieces(bytes):
		_raw(_head("K") + PackedByteArray([_round]) + piece, true)


func _is_scene(n: String) -> bool:
	return n in made_up or _shape.is_name(n) and not n.contains(".") and not n.contains(":") and FileAccess.file_exists(_lib.folder.path_join("data/scenes/%s.json" % n))


## Something from the host that makes no sense. Once can happen, again and again is another game.
func _strange_one() -> void:
	_strange += 1
	if _strange > 20:
		leave()
		why = "What the host sends can't be read here."


func _view_came(bytes: PackedByteArray) -> void:
	var n := bytes.decode_u32(2)
	var base := bytes.decode_u32(6)
	if n <= _last and base != 0:
		return						# late: a newer one is here already
	var v = null
	if base == 0:
		v = _wire_scene.read(bytes, 10)
		told.wholes += 1
	elif _kept.has(base):
		v = _wire_scene.read_change(bytes, 10, _kept[base])
	else:
		_ask_again()
		return
	if not v is Dictionary or not _shape.fits(v, _shape.VIEW) or v.me.id != me:
		_strange_one()
		_ask_again()
		return
	told.views += 1
	for k in _kept.keys():
		if k < base:
			_kept.erase(k)
	if _kept.size() > 200:
		_kept = {}
	_kept[n] = v
	_last = maxi(_last, n)
	_views.append({"time": float(v.time), "v": v})
	if _views.size() > VIEWS:
		_views.pop_front()
	_newest = v
	_like_w.level = v.get("level", "hard") if v.get("level", "hard") in ["easy", "normal"] else "hard"
	over = v.over
	_ahead.append(float(v.time) - _clock)
	if _ahead.size() > 20:
		_ahead.pop_front()
	if ground != null:
		for id in v.doors:
			ground.door(id, v.doors[id].open or v.doors[id].broken)
	_pull_right(v)


func _ask_again() -> void:
	if _clock - _lost_thread > 1.0:
		_lost_thread = _clock
		told.asked += 1
		_answer(0)


func _news_came(v) -> void:
	if not v is Array or v.size() != 2 or not _shape.fits(v[0], "n") or not v[1] is Array or v[1].size() > 500:
		_strange_one()
		return
	for e in v[1]:
		if not _shape.fits_news(e):
			_strange_one()
		elif e.kind in ["no", "found", "own"]:
			_told_at_once.append(e)
			if e.kind == "no" and _guess.get("till", 0.0) > 0.0:
				_guess = {}
		elif _news.size() < 2000:
			if e.kind == "back":
				_guess = {}
			_news.append({"time": float(v[0]), "news": e, "since": _clock})


# ---------------------------------------------------------------- like the rules

func tick(dt: float) -> void:
	_clock += dt
	quiet += dt
	if stage == "over" or stage == "":
		return
	_answer_in -= dt
	if stage == "room":
		if _answer_in <= 0.0:
			_answer_in = 1.0
			_raw(_head("P"), false)
		return
	if not _loaded:
		return
	if _last > _answered or _look_n > _look_told:
		if _answer_in <= 0.0:
			_answer(_last)
	elif _answer_in < -1.0:
		_answer(_last)				# also says that we are still here
	_part_in -= dt
	if _views.is_empty():
		return
	_move_clock(dt)
	_walk(dt)


## Runs a little faster or slower instead of jumping. The packet that came quickest says how late the host's time is.
func _move_clock(dt: float) -> void:
	var to: float = _clock + _ahead.max() - late
	if _play < 0.0 or absf(to - _play) > 1.0:
		_play = to
	else:
		_play += dt * clampf(1.0 + (to - _play) * 2.0, 0.85, 1.2)
	# without news for a while everybody stands still, instead of walking on through walls or jumping afterwards
	_play = minf(_play, float(_newest.time))
	while _views.size() > 2 and _views[1].time <= _play:
		_views.pop_front()
	time = _play


func wish(_player: String, what: Dictionary) -> String:
	if stage != "match" or not _loaded:
		return "There is no line to the host"
	if not over.is_empty():
		return "It is over"
	var w := what.duplicate()
	if w.get("at") is Vector2:
		w.at = [w.at.x, w.at.y]
	var do := str(w.get("do", ""))
	var mine: bool = not w.has("who") or me in str(w.who).split(",")
	if do == "look" and mine and w.get("keep", false):
		_h.look = Vector2(w.at[0], w.at[1])
		_look_stays = true
	elif do in ["go", "attack", "use", "help", "hold"] and mine and _look_stays:
		_h.look = null
		_look_stays = false
	if do == "look" and not w.has("who") and not w.get("keep", false):
		_look_stays = false
		_look = w.get("at")
		_h.look = null if _look == null else Vector2(_look[0], _look[1])
		_look_n += 1
		return ""					# goes along with the next answer
	_wishes += 1
	_raw(_head("W") + PackedByteArray([_round]) + _wire_scene.pack([_wishes, _wire_scene.plain(w)]), true)
	if w.has("who") and not me in str(w.who).split(","):
		return ""					# for others than the own person
	if do == "stance":
		_h.stance = "creep" if w.get("to", "") == "creep" else "walk"
	if do in ORDERS and has_view():
		_guess_order(do, w)
	return ""


func news(_player: String) -> Array:
	var out := _told_at_once
	_told_at_once = []
	while not _news.is_empty() and (_news[0].time <= _play + 0.02 or _clock - _news[0].since > 0.6):
		out.append(_news.pop_front().news)
	return out


func view(_player: String) -> Dictionary:
	if _views.is_empty():
		return {}
	var a: Dictionary = _views[0].v
	var b: Dictionary = _views[1].v if _views.size() > 1 else a
	var share := 0.0
	if b.time > a.time:
		share = clampf((_play - a.time) / (b.time - a.time), 0.0, 1.0)
	if share >= 1.0:
		a = b
	# what the player reads on the card is the newest, only what moves is shown behind
	var out := _newest.duplicate()
	out.time = _play
	var seen := {}
	for id in a.seen:
		var e: Dictionary = a.seen[id].duplicate()
		var o = b.seen.get(id)
		if o != null and share < 1.0:
			var p := Vector2(e.at[0], e.at[1])
			var q := Vector2(o.at[0], o.at[1])
			if p.distance_to(q) < 6.0:
				p = p.lerp(q, share)
				e.at = [p.x, p.y]
				e.facing = lerp_angle(e.facing, o.facing, share)
		seen[id] = e
	out.seen = seen
	var m: Dictionary = out.me.duplicate()
	# the memory of the shaded copies has to compare with the eyes that saw `seen`, not with where we already are
	m.really = {"at": a.me.at, "facing": a.me.facing, "sight": a.me.sight}
	var at := _pos + _off
	m.at = [at.x, at.y]
	m.facing = _face
	if not _guess.is_empty():
		m.act = _h.mode
	out.me = m
	# the light goes with the picture. The memory asks for the eyes as the host had them
	if a.get("eyes") is Array and not a.eyes.is_empty():
		out.eyes_really = a.eyes
		out.eyes = a.eyes.duplicate(true)
		for e in out.eyes:
			var o = m if e.who == me else seen.get(e.who)
			if o != null:
				e.x = o.at[0]
				e.z = o.at[1]
				e.look = o.facing
	return out


# ---------------------------------------------------------------- the own person

func _guess_order(do: String, w: Dictionary) -> void:
	var m: Dictionary = _newest.me
	_guess = {}
	if ground == null or m.state != "up" or m.get("car") != null:
		return
	var to = null
	var till := 0.0
	match do:
		"go":
			to = w.get("at")
		"use", "help":
			till = _numbers.walk.reach - 0.2
			var id := str(w.get("target", ""))
			for part in ["spots", "things", "seen"]:
				if _newest[part].has(id) and _newest[part][id].get("kind", "") != "car":
					to = _newest[part][id].at
			if to == null:
				for d in _scene.get("doors", []):
					if d.id == id:
						to = [(d.from[0] + d.to[0]) / 2.0, (d.from[1] + d.to[1]) / 2.0]
	if to == null or not _shape.fits(to, "p"):
		return
	var place := Vector2(to[0], to[1])
	if place.distance_to(_pos) <= till:
		return
	# from where the picture has them now, not from where the host said
	_pos += _off
	_off = Vector2.ZERO
	_put()
	_guess = {"at": place, "run": w.get("run", false) == true, "n": _wishes, "till": till, "since": _clock}
	_stands = 0.0


func _put() -> void:
	if _there:
		ground.take(me)
	ground.put(me, "hero", _pos, _face, {})
	_there = true


## Twenty times a second. The ground has been moved on just before by whoever drives us.
func _walk(dt: float) -> void:
	var m: Dictionary = _newest.me
	var before := _pos
	var by_us: bool = m.state == "up" and m.doing == null and m.get("car") == null
	if not by_us:
		_guess = {}
	if not _guess.is_empty():
		_pos = ground.where(me)
		_h.at = _pos
		_h.moved = before.distance_to(_pos) / dt
		_h.wounds = m.wounds
		_h.bag = m.bag.map(func(b): return {} if b == null else b)
		_h.pack = {} if m.get("pack") == null else {"thing": m.pack.thing, "holds": m.pack.holds.map(func(b): return {} if b == null else b)}
		_h.vest = {} if m.get("vest") == null else {"thing": m.vest.thing, "holds": m.vest.holds.map(func(b): return {} if b == null else b)}
		_h.weapon = {} if m.weapon == null else m.weapon
		_h.other = {} if m.other == null else m.other
		_h.tired = "tired" in m.conditions and m.breath < _numbers.walk.breath_to_run_again
		_h.overshoes = "overshoes" in m.conditions
		_h.drags = "somebody" if m.ability.id == "drag" and m.ability.state == "on" else ""
		_h.facing = _face
		var speed: float = _hero._speed(_like_w, _h, _guess.at, _guess.run)
		if _h.has("lead") and _h.lead > 0.0:
			speed *= 1.0 - clampf(_h.lead, 0.0, 0.3)		# further ahead than the line explains: the host is slower
		if _guess.till > 0.0 and _pos.distance_to(_guess.at) < _guess.till:
			ground.stop(me)
		elif not _guess.has("began"):
			_guess.began = true
			ground.go(me, _guess.at, speed)
		elif ground.is_going(me):
			ground.go(me, _guess.at, speed)
		_stands = 0.0 if ground.is_going(me) else _stands + dt
	else:
		_h.mode = "creep" if m.stance == "creep" else "walk"
		var to := _host_has_me()
		if _walked and to.distance_to(_pos) < 4.0:
			_off += _pos - to
		_pos = to
	_walked = not _guess.is_empty()
	_turn(m, by_us, dt)
	# what was wrong fades within a third of a second or so
	_off *= exp(-dt * 6.0)
	if _off.length() < 0.004:
		_off = Vector2.ZERO
	_trail.append([_clock, _pos])
	while _trail.size() > 60:
		_trail.pop_front()


## Between two views, as with everybody else.
func _host_has_me() -> Vector2:
	var a: Dictionary = _views[0].v
	var b: Dictionary = _views[1].v if _views.size() > 1 else a
	var p := Vector2(a.me.at[0], a.me.at[1])
	var q := Vector2(b.me.at[0], b.me.at[1])
	if b.time <= a.time or p.distance_to(q) > 3.0:
		return q
	return p.lerp(q, clampf((_play - a.time) / (b.time - a.time), 0.0, 1.0))


func _turn(m: Dictionary, by_us: bool, dt: float) -> void:
	var attacks: bool = _newest.orders.any(func(o): return o.id == "attack" and o.state == "now")
	var most := deg_to_rad(_hero.lv(_like_w, "turn")) * dt
	var to: float = m.facing
	if by_us and not attacks:
		if not _guess.is_empty() and _h.mode == "run" and _h.moved > 2.5:
			to = _way_of_walking()		# nobody runs backwards
		elif _h.look != null:
			if _pos.distance_to(_h.look) > 0.2:
				to = (_h.look - _pos).angle()
			else:
				to = _face
		elif not _guess.is_empty():
			to = _way_of_walking()
		elif _clock - _guess_ended < 0.6:
			to = _face
	else:
		most *= 1.5
	_face = wrapf(_face + clampf(angle_difference(_face, to), -most, most), -PI, PI)

func _way_of_walking() -> float:
	var n := _trail.size()
	if n < 3:
		return _face
	var d: Vector2 = _pos - _trail[n - 2][1]
	return d.angle() if d.length() > 0.02 else _face


## A view has come. The host's place has to lie on the way that we have walked, only some time ago.
func _pull_right(v: Dictionary) -> void:
	var at := Vector2(v.me.at[0], v.me.at[1])
	if not _there:
		_pos = at
		_face = v.me.facing
		if ground != null:
			_put()
		return
	if _guess.is_empty():
		return
	var heard: bool = v.done >= _guess.n
	var going: bool = v.orders.any(func(o): return o.id == "move" and o.state == "now") or _guess.till > 0.0 and v.me.doing == null and _clock - _guess.since < 20.0
	var best := _pos
	var least := _pos.distance_to(at)
	var when: float = _clock
	for i in range(_trail.size() - 1, 0, -1):
		var p := Geometry2D.get_closest_point_to_segment(at, _trail[i][1], _trail[i - 1][1])
		var far := p.distance_to(at)
		if far < least - 0.01:
			least = far
			best = p
			when = _trail[i][0]
	told.far = maxf(told.far, least)
	var line := 0.0
	if _ahead.size() > 0:
		line = _ahead.max() - (float(v.time) - _clock)
	# how long ago we were there. The line there and back explains a good part of it
	_h.lead = maxf(0.0, _clock - when - 0.5 - line)
	if least > 1.3:
		# they went another way round something. Ours begins anew from there, and the picture glides over
		told.snaps += 1
		_off = (_off + _pos - at) if _pos.distance_to(at) < 6.0 else Vector2.ZERO
		_pos = at
		_trail = []
		_put()
		_guess.erase("began")
	elif least > 0.12:
		var by := (at - best) * 0.4
		var was := _pos
		ground.shove(me, by)
		_pos = ground.where(me)
		_off += was - _pos
		for t in _trail:
			t[1] += _pos - was
	if not heard:
		return
	if not going and _clock - _guess.since > 0.3 or _stands > 0.4 and (at.distance_to(_pos) < 0.1 or _stands > 2.0):
		# the host has stopped, or both have arrived
		_guess = {}
		_guess_ended = _clock


# ---------------------------------------------------------------- what goes out

func _answer(n: int) -> void:
	_answer_in = 0.09
	_answered = n
	_look_told = _look_n
	_raw(_head("A") + _wire.pack([_round, n, _look_n, _wire.plain(_look)]), false)


static func _head(kind: String) -> PackedByteArray:
	return kind.to_ascii_buffer()


func _to(kind: String, v, sure: bool) -> void:
	_raw(_head(kind) + _wire.pack(v), sure)


func _raw(bytes: PackedByteArray, sure: bool) -> void:
	if send.is_valid():
		send.call(bytes, sure)
