extends RefCounted
## The side that decides. It knows friends only as `from`, whatever the carrier calls them, and gives them nothing but the
## view and the news of their own person. All that comes from them is checked here before anybody uses it.
##
##   setup(lib, name, role)
##   send = func(to, bytes, sure)      # sure: has to arrive, in order. The others may be lost or late
##   drop = func(from)                 # hang up, after what was sent has arrived
##   came(from, bytes)   gone(from)    # from the carrier
##   tick(dt)                          # always, 20 times a second, during a match after world.tick
##   players() -> Array                # for world.setup, once everybody is ready
##   begin(world, scene)               # the match runs from now on
##   finish()                          # back to the room   |   leave(): the host goes, everybody hears it
##   seats, changed()                  # for the page
## The first in `seats` is the host.

signal changed				# the seats have changed

const MOST := 4
const SEAT := {"id": "", "name": "", "role": "", "ready": false, "here": true, "token": "", "from": null, "quiet": 0.0, "loaded": false,
	"n": 0, "base": 0, "sent": {}, "whole_at": -99.0, "looked": 0, "done": 0, "wishes": 0.0, "says": 0.0, "looks": 0.0, "packets": 150.0, "bad": 0, "tracks": {}, "all_tracks": false}
const BIG := 2048			# nobody has more to say to the host
const KEPT := 60			# views that may be under way before one waits for an answer
const TRACKS := 25			# prints in the snow in one packet: after coming back there can be thousands
const QUIET := 8.0			# seconds without a word after which somebody counts as gone

## What a wish may hold. Everything else is left out.
const WISHES := {"go": ["at", "run"], "attack": ["target", "at"], "hold": [], "stance": ["to"], "use": ["target", "how", "run"], "pocket": ["n", "target", "at"], "drop": ["n"],
	"swap": [], "help": ["target"], "look": ["at"], "follow": [], "fire": [], "hold_fire": [], "counter": ["how", "target", "to"], "ability": ["at", "target"], "call": [], "say": ["text"], "choose": ["id", "n"]}

var send: Callable
var drop := Callable()
var seats: Array = []
var world = null
var scene := ""
var running := false
var told := {"packets": 0, "bytes": 0, "refused": 0}		# for measuring

var _lib
var _wire
var _wire_scene				# the same, but knows the words of the scene
var _shape
var _print := ""
var _roles: Array = []
var _round := 0
var _time := 0.0
var _turn := 0
var _room_in := 0.0
var _strangers := {}		# from -> since when somebody is there who hasn't said who they are


func setup(lib, name_: String, role: String) -> void:
	_lib = lib
	_wire = lib.of("together/wire").new()
	_wire_scene = lib.of("together/wire").new()
	_shape = lib.of("together/shape")
	_shape.learn(lib)
	_print = lib.of("together/same").print_of(lib)
	_roles = lib.json("data/roles").keys()
	var s := SEAT.duplicate(true)
	s.name = _shape.name_of(name_, "Host")
	s.role = role if role in _roles else _roles[0]
	s.ready = true
	s.id = "p1"
	seats = [s]


# ---------------------------------------------------------------- the room

func players() -> Array:
	var out := []
	for i in seats.size():
		seats[i].id = "p%d" % (i + 1)
		out.append({"id": seats[i].id, "name": seats[i].name, "role": seats[i].role})
	return out


## A place that waits for somebody from a kept match keeps nobody from beginning.
func all_ready() -> bool:
	return seats.all(func(s): return s.ready or not s.here)


func set_me(role: String) -> void:
	if not running and role in _roles and not seats.slice(1).any(func(s): return s.role == role):
		seats[0].role = role
		_tell_room()


## Out of the room. During a match their person stays, and they may not come back.
func remove(n: int) -> void:
	if n < 1 or n >= seats.size():
		return
	var s: Dictionary = seats[n]
	if s.from != null:
		_no(s.from, "The host took you out of the group.")
	s.from = null
	s.token = ""
	_fell_out(s)


func begin(world_, scene_: String) -> void:
	world = world_
	scene = scene_
	running = true
	_round = _round % 200 + 1
	_wire_scene.know([world.scene, _lib.json("data/scenes/%s.words" % scene)])
	for s in seats:
		_afresh(s)
		if not s.here:
			world.set_away(s.id, true)
		_send_begin(s)
	_tell_room()


func finish() -> void:
	running = false
	world = null
	seats = seats.filter(func(s): return s.here)
	for s in seats.slice(1):
		s.ready = false
	_tell_room()


func leave() -> void:
	for s in seats:
		if s.from != null:
			_to(s, _head("q") + _wire.pack({"text": "The host has ended the game."}), true)
	running = false
	world = null
	seats = seats.slice(0, 1)


## So that friends find their own person again after the host has loaded a kept match: person -> token.
func keep() -> Dictionary:
	var out := {}
	for s in seats.slice(1):
		if s.token != "":
			out[s.id] = {"token": s.token, "name": s.name, "role": s.role}
	return out


## The other way round, before begin(): their places wait for them.
func put_back(kept: Dictionary) -> void:
	for i in range(2, MOST + 1):
		var k = kept.get("p%d" % i)
		if k is Dictionary and seats.size() == i - 1 and k.get("role", "") in _roles:
			var s := SEAT.duplicate(true)
			s.merge({"id": "p%d" % i, "name": _shape.name_of(str(k.get("name", "")), "Friend"), "role": k.role, "token": str(k.get("token", "")), "here": false}, true)
			seats.append(s)
	changed.emit()


func _tell_room() -> void:
	_room_in = 1.0
	var list := []
	for s in seats:
		list.append({"name": s.name, "role": s.role, "ready": s.ready, "here": s.here})
	for i in seats.size():
		if seats[i].from != null:
			_to(seats[i], _head("r") + _wire.pack({"seats": list, "seat": i, "running": running}), true)
	changed.emit()


func _afresh(s: Dictionary) -> void:
	s.loaded = false
	s.n = 0
	s.base = 0
	s.sent = {}
	s.whole_at = -99.0
	s.looked = 0
	s.done = 0
	s.tracks = {}
	s.all_tracks = false


func _send_begin(s: Dictionary) -> void:
	if s.from == null:
		return
	var list := []
	for p in world.players:
		list.append({"id": p.id, "name": p.name, "role": p.role})
	_to(s, _head("b") + _wire.pack({"scene": scene, "players": list, "you": s.id, "round": _round}), true)


# ---------------------------------------------------------------- what comes in

func came(from, bytes: PackedByteArray) -> void:
	var s = _seat_of(from)
	if bytes.is_empty() or bytes.size() > BIG:
		_nonsense(from, s)
		return
	var kind := char(bytes[0]) if bytes[0] < 128 else "?"
	if s == null:
		if kind != "H":
			_nonsense(from, s)
			return
		var h = _wire.read(bytes, 1)
		if not _shape.fits(h, _shape.HELLO):
			_nonsense(from, s)
			return
		_hello(from, h)
		return
	s.quiet = 0.0
	# nobody has more than some 25 a second to say. The rest isn't even read, or reading it would hold up the host
	if s.packets < 1.0:
		told.refused += 1
		return
	s.packets -= 1.0
	match kind:
		"S":
			var v = _wire.read(bytes, 1)
			if not _shape.fits(v, _shape.SEAT):
				_nonsense(from, s)
			elif not running and s.says >= 1.0:
				s.says -= 1.0
				if v.has("role") and v.role in _roles and not seats.any(func(o): return o != s and o.role == v.role):
					s.role = v.role
				if v.has("ready"):
					s.ready = v.ready
				_tell_room()
		"L":
			var v = _wire.read(bytes, 1)
			if v is int and running and v == _round:
				s.loaded = true
				if "_all_tracks" in world:
					world._all_tracks[s.id] = true		# their screen begins anew
			elif not v is int:
				_nonsense(from, s)
		"A":
			_answer(from, s, _wire.read(bytes, 1))
		"W":
			if not running or bytes.size() < 2 or bytes[1] != _round:
				return
			_wish(from, s, _wire_scene.read(bytes, 2))
		"Q":
			_left(s, true)
		"P":
			pass
		_:
			_nonsense(from, s)


func _seat_of(from):
	for s in seats:
		if s.from != null and s.from == from:
			return s
	return null


func _nonsense(from, s) -> void:
	told.refused += 1
	if s == null:
		_strangers.erase(from)
		_hang_up(from)
		return
	s.bad += 1
	if s.bad > 40:
		s.token = ""
		_no(from, "What your computer sent made no sense here.")
		_left(s, true)


func _hang_up(from) -> void:
	if drop.is_valid():
		drop.call(from)


func _no(to, why: String) -> void:
	_raw(to, _head("n") + _wire.pack({"text": why}), true)
	_hang_up(to)


func _hello(from, h: Dictionary) -> void:
	_strangers.erase(from)
	if h.game != "dead_ground" or h.wire != _lib.of("together/same").WIRE or h.print != _print:
		_no(from, "You and the host have different versions of Dead Ground. Everybody needs the same download.")
		return
	# somebody who was here before gets their own person back
	if h.token.length() >= 16:
		for s in seats.slice(1):
			if s.token == h.token:
				if s.from != null:
					_hang_up(s.from)
				s.from = from
				s.here = true
				s.quiet = 0.0
				s.bad = 0
				_welcome(s, true)
				if running:
					_afresh(s)
					world.set_away(s.id, false)
					_news_all("%s is back." % s.name, s)
					_send_begin(s)
				_tell_room()
				return
	if running:
		_no(from, "The match is under way. Only somebody who was in it can come back.")
		return
	if seats.size() >= MOST:
		_no(from, "The group is full.")
		return
	var s := SEAT.duplicate(true)
	s.from = from
	s.name = _own_name(_shape.name_of(h.name, "Friend"))
	var free := _roles.filter(func(r): return not seats.any(func(o): return o.role == r))
	s.role = h.role if h.role in free else free[0]
	s.token = Crypto.new().generate_random_bytes(16).hex_encode()
	s.wishes = 4.0
	s.says = 4.0
	seats.append(s)
	_welcome(s, false)
	_tell_room()


func _own_name(n: String) -> String:
	var out := n
	var k := 2
	while seats.any(func(s): return s.name == out):
		out = "%s %d" % [n.left(20), k]
		k += 1
	return out


func _welcome(s: Dictionary, again: bool) -> void:
	_to(s, _head("h") + _wire.pack({"token": s.token, "again": again}), true)


func gone(from) -> void:
	_strangers.erase(from)
	var s = _seat_of(from)
	if s != null:
		_left(s, false)


func _left(s: Dictionary, on_purpose: bool) -> void:
	if s.from != null and on_purpose:
		_hang_up(s.from)
	s.from = null
	_fell_out(s, on_purpose)


func _fell_out(s: Dictionary, on_purpose := true) -> void:
	if running:
		if s.here:
			s.here = false
			world.set_away(s.id, true)
			_news_all("%s has left. Their person waits." % s.name if on_purpose else "The line to %s is gone. Their person waits until they come back." % s.name, s)
	else:
		seats.erase(s)
	_tell_room()


## A line for everybody else, the host too, told by nobody.
func _news_all(text: String, but: Dictionary) -> void:
	for s in seats:
		if s != but:
			world.tell(s.id, {"kind": "say", "who": "text", "name": "", "how": "text", "text": text, "seconds": 5.0, "at": world.plain(world.s.heroes[s.id].at), "off": 0.0})


## [round, the last view that arrived, number of the look, the look: a place, or nothing for "where I walk"]
func _answer(from, s: Dictionary, a) -> void:
	if not _shape.fits_answer(a):
		_nonsense(from, s)
		return
	if not running or a[0] != _round or not s.loaded:
		return
	if a[1] == 0:
		s.base = 0
	elif a[1] > s.base and s.sent.has(a[1]):
		s.base = a[1]
		for n in s.sent.keys():
			if n < s.base:
				s.sent.erase(n)
	if a[2] > s.looked and s.looks >= 1.0:
		s.looks -= 1.0
		s.looked = a[2]
		world.wish(s.id, {"do": "look"} if a[3] == null else {"do": "look", "at": a[3]})


func _wish(from, s: Dictionary, v) -> void:
	if not v is Array or v.size() != 2 or not _shape.fits(v[0], "i") or not v[1] is Dictionary:
		_nonsense(from, s)
		return
	var what := clean_wish(_shape, v[1])
	if what.is_empty():
		_nonsense(from, s)
		return
	if not s.loaded:
		return
	s.done = v[0]
	if s.wishes < 1.0:
		return
	s.wishes -= 1.0
	if what.do == "say":
		if s.says < 1.0:
			return
		s.says -= 1.0
	var no: String = world.wish(s.id, what)
	if no != "":
		world.tell(s.id, {"kind": "no", "text": no})


## {} if it isn't one. Only the fields that belong to it come through, and only in their own shape.
static func clean_wish(shape, v: Dictionary) -> Dictionary:
	var do = v.get("do")
	if not do is String or not WISHES.has(do):
		return {}
	var out := {"do": do}
	for k in WISHES[do] + (["who"] if v.has("who") else []):
		if not v.has(k) or v[k] == null:
			continue
		var x = v[k]
		match k:
			"at":
				if not shape.fits(x, "p"):
					return {}
			"who":
				if not x is String or x.length() > 200 or not Array(x.split(",")).all(func(id): return shape.is_name(id, true)):
					return {}
			"n":
				if not (x is int or x is float) or x < -1 or x > 99:
					return {}
				x = int(x)
			"run":
				if not x is bool:
					return {}
			"text":
				if not x is String:
					return {}
				x = shape.line_of(x, 160)
			_:
				if not x is String or not shape.is_name(x, true):
					return {}
		out[k] = x
	return out


# ---------------------------------------------------------------- what goes out

func tick(dt: float) -> void:
	_time += dt
	_turn += 1
	_room_in -= dt
	for from in _strangers.keys():
		if _time - _strangers[from] > 5.0:
			_strangers.erase(from)
			_hang_up(from)
	for i in range(seats.size() - 1, 0, -1):
		var s: Dictionary = seats[i]
		s.packets = minf(s.packets + dt * 60.0, 150.0)
		s.wishes = minf(s.wishes + dt * 12.0, 16.0)
		s.says = minf(s.says + dt * 1.5, 5.0)
		s.looks = minf(s.looks + dt * 15.0, 15.0)
		if _turn % 100 == 0:
			s.bad = maxi(0, s.bad - 1)
		if s.from == null:
			if running:
				world.news(s.id)			# nobody wants to hear all of it on coming back
			continue
		s.quiet += dt
		if s.quiet > QUIET:
			var from = s.from
			_left(s, false)
			_hang_up(from)
		elif running and s.loaded and (_turn + i) % 2 == 0:
			_show(s)
	if _room_in <= 0.0:
		# also says that the line still stands
		_tell_room()


## Whoever is connected but hasn't said hello. They have 5 seconds.
func joined(from) -> void:
	if _strangers.size() < 8:
		_strangers[from] = _time
	else:
		_hang_up(from)


func _show(s: Dictionary) -> void:
	var news := _tracks_slowly(s, world.news(s.id))
	if not news.is_empty():
		_to(s, _head("e") + PackedByteArray([_round]) + _wire_scene.pack([world.time, _wire_scene.plain(news)]), true)
	var whole: bool = s.base == 0
	if whole and _time - s.whole_at < 2.0:
		return						# one is under way
	if s.sent.size() > KEPT:
		# no answer for a long time: another whole one, once in a while
		s.base = 0
		s.sent = {}
		return
	var v: Dictionary = _wire_scene.plain(world.view(s.id))
	v.done = s.done
	s.n += 1
	var head := _head("v") + PackedByteArray([_round]) + _four(s.n) + _four(0 if whole else s.base)
	if whole:
		s.whole_at = _time
		s.sent = {s.n: v}
		_to(s, head + _wire_scene.pack(v), true)
	else:
		s.sent[s.n] = v
		var change: PackedByteArray = _wire_scene.pack_change(s.sent[s.base], v)
		_to(s, head + change, change.size() > 1100)


## Prints in the snow come in crowds and nobody waits for them, so a few go along each time. The newest word on one counts.
func _tracks_slowly(s: Dictionary, news: Array) -> Array:
	var out := []
	for e in news:
		if e.kind != "tracks":
			out.append(e)
			continue
		if e.get("all", false):
			s.tracks = {}
			s.all_tracks = true
		for p in e.points:
			s.tracks[p[0]] = p
	if s.all_tracks or not s.tracks.is_empty():
		var some: Array = s.tracks.keys().slice(0, TRACKS)
		var e := {"kind": "tracks", "points": some.map(func(n): return s.tracks[n])}
		for n in some:
			s.tracks.erase(n)
		if s.all_tracks:
			e.all = true
			s.all_tracks = false
		out.append(e)
	return out


static func _four(n: int) -> PackedByteArray:
	var b := PackedByteArray([0, 0, 0, 0])
	b.encode_u32(0, n)
	return b


static func _head(kind: String) -> PackedByteArray:
	return kind.to_ascii_buffer()


func _to(s: Dictionary, bytes: PackedByteArray, sure: bool) -> void:
	_raw(s.from, bytes, sure)


func _raw(to, bytes: PackedByteArray, sure: bool) -> void:
	told.packets += 1
	told.bytes += bytes.size()
	if send.is_valid():
		send.call(to, bytes, sure)
