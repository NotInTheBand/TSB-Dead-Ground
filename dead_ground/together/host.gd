extends RefCounted
## The side that decides. It knows friends only as `from`, whatever the carrier calls them, and gives them nothing but the
## view and the news of their own person. All that comes from them is checked here before anybody uses it. Who has which
## person says seats.gd, what happens to somebody whose player goes or comes rules/coming.gd (docs/TOGETHER.md).
##
##   setup(lib, name, role, mark_at)   # mark_at: where this computer keeps its mark, only for tries
##   send = func(to, bytes, sure)      # sure: has to arrive, in order. The others may be lost or late
##   drop = func(from)                 # hang up, after what was sent has arrived
##   joined(from)   came(from, bytes)   gone(from)    # from the carrier, never in the middle of a step of the world
##   tick(dt)                          # always, 20 times a second, during a match after world.tick
##   players() -> Array                # a new match: for world.setup, once everybody is ready
##   begin(world, scene)               # the match runs from now on. Who comes or goes now does so in the world, too
##   finish()                          # back to the room   |   leave(): the host goes, everybody hears it
##   seats, changed()                  # for the page: who is there, the host first
##   save(shades), go_on(saved), begin_saved(make)      # see "a save"
##   windows                           # {seat: what their window hands in}, see window_part.gd. A friend gets it back when they return
## For a match that begins before its friends have said who they are (box_link.gd in The Scenario Box):
##   nameless                          # before setup. The world and the packets get "‹p2›" for a name, and each screen fills it in
##   patient                           # the carrier knows by itself who is gone, so nobody is given up for being silent
##   knows = func(from) -> Dictionary  # {"place": the role the carrier has them in, "role": what they are in the first match}
##   expect(place, role)               # after players(): a person for somebody who will come. The first one from this place gets it
##   begin(...), then `waiting` until go()      # nobody comes or goes in the world, so whoever is meant to be there is
##   window(to_it)                     # at any time: the host's own player sits behind a line, too (own_window.gd). `to_it`:
##                                     # func(bytes, sure). What it says comes in through came(WINDOW, bytes). window(Callable()) ends it
##   is_free = func(from) -> bool      # false while something for them still waits at the carrier: then no view is made, only news
##   sits = func(places)               # {seat: place} of everybody who plays, whenever that may have changed

signal changed				# the seats have changed

const MOST := 4
const SEAT := {"id": "", "place": "", "name": "", "role": "", "ready": false, "fixed": false, "mark": "", "from": null, "quiet": 0.0, "loaded": false,
	"n": 0, "base": 0, "sent": {}, "whole_at": -99.0, "view_at": -99.0, "looked": 0, "done": 0, "wishes": 4.0, "says": 4.0, "looks": 0.0, "packets": 150.0, "bad": 0, "tracks": {}, "all_tracks": false, "pieces": [], "parts": 2.0}
const WINDOW := -1			# what the host's own window is called instead of a number from the carrier
const BIG := 2048			# nobody has more to say to the host
const KEPT := 60			# views that may be under way before one waits for an answer
const AHEAD := 8			# views without an answer after which the line counts as slow. Then one goes out each second, until an answer
							# comes: a view that waits behind others is old when it arrives, and the newest is the only one that counts
const TRACKS := 25			# prints in the snow in one packet: after coming back there can be thousands
const QUIET := 8.0			# seconds without a word after which somebody counts as gone
const LONG := 2000			# news that wait for somebody who still loads
const NEWS := 60			# in one packet
const NEW_EVERY := 20.0		# seconds after which one more stranger may walk into a running match, four at once. Otherwise somebody
							# with ever new marks would push out the persons of friends who are only away

## What a wish may hold. Everything else is left out.
const WISHES := {"go": ["at", "run"], "attack": ["target", "at", "run"], "hold": [], "stance": ["to"], "use": ["target", "how", "run"], "pocket": ["n", "target", "at"], "drop": ["n"], "pack": ["n", "into", "how"], "boot": ["n", "into", "how", "target"], "vest": ["n", "into", "how"],
	"swap": [], "level": ["to"], "help": ["target"], "look": ["at", "keep"], "heal": [], "follow": [], "fire": [], "hold_fire": [], "counter": ["how", "target", "to"], "ability": ["at", "target"], "call": [], "say": ["text"], "choose": ["id", "n"], "men": ["who", "how", "at"],
	"squad": ["how", "target", "to"], "purse": ["how"], "trade": ["how", "target", "n", "to"]}

var send: Callable
var drop := Callable()
var seats: Array = []		# the lines, one for each player who is there. `who` has the seats of the match
var who						# together/seats.gd
var match_id := ""
var world = null
var scene := ""
var running := false
var told := {"packets": 0, "bytes": 0, "refused": 0, "spared": 0}		# for measuring. spared: views that weren't made for a slow line

var nameless := false
var patient := false
var waiting := false
var both_know := {}			# the scene as a friend has it, too, if world.scene has more than that
var knows := Callable()
var sits := Callable()
var is_free := Callable()
var _window := Callable()
var world_of := {}			# a scene that isn't a file, for tests

var _lib
var _wire
var _wire_scene				# the same, but knows the words of the scene
var _shape
var _mark
var _mark_at := ""
var _print := ""
var _roles: Array = []
var _round := 0
var _time := 0.0
var _turn := 0
var _room_in := 0.0
var _strangers := {}		# from -> {"since", "said": packets, "fits": the same version}, until they have a seat
var _out := {}				# marks of those whom the host took out, for this match
var _used := false			# this match has begun once, so the next one is another
var _saved := {}			# goes on from this save
var windows := {}
var _part					# together/window_part.gd
var _new := 4.0
var _fresh := {}			# seats that went to somebody new, before the world has heard of it
var _expected := {}			# place -> the made-up mark that keeps a person for whoever comes from there


func setup(lib, name_: String, role: String, mark_at := "") -> void:
	_lib = lib
	_wire = lib.of("together/wire").new()
	_wire_scene = lib.of("together/wire").new()
	_shape = lib.of("together/shape")
	_shape.learn(lib)
	_print = lib.of("together/same").print_of(lib)
	_roles = lib.json("data/roles").keys()
	_mark = lib.of("together/mark")
	_part = lib.of("together/window_part")
	_mark_at = mark_at if mark_at != "" else _mark.WHERE
	match_id = _mark.new_match()
	who = lib.of("together/seats").new()
	var s := SEAT.duplicate(true)
	s.name = _shape.name_of(name_, "Host")
	s.ready = true
	s.mark = _mark.of(match_id, _mark_at)
	seats = [s]
	_sit(s, role)


## The host's own window is one more guest, on a line that nobody else has. So it needs no mark and can't be sent away.
func window(to_it: Callable) -> void:
	_window = to_it
	seats[0].from = WINDOW if to_it.is_valid() else null
	if to_it.is_valid():
		_welcome(seats[0], false)
		_tell_room()
		if running and not waiting:			# another one, in the middle: it begins with a whole view
			_afresh(seats[0])
			_send_begin(seats[0])


## After players(): a person for somebody who hasn't said yet by what we know them. "" if there is no seat left.
func expect(place: String, role := "") -> String:
	var mark: String = _mark.new_match()
	var got: Dictionary = who.enter(mark, role)
	if got.has("no"):
		return ""
	_expected[place] = mark
	return got.seat


## Everybody who was expected is here, or won't come. Whoever didn't leaves the world, and their person waits for them.
func go() -> void:
	if not waiting:
		return
	waiting = false
	for mark in _expected.values():
		who.leave(mark)
	_come_and_go()
	for s in seats:
		_afresh(s)
		_send_begin(s)
	_tell_room()


## Who sits where the carrier has them: {seat: place}.
func places() -> Dictionary:
	var out := {}
	for place in _expected:
		if who.seat_of(_expected[place]) in who.here:
			out[who.seat_of(_expected[place])] = place
	for s in seats:
		if s.id != "" and s.place != "":
			out[s.id] = s.place
	return out


static func name_for(seat: String) -> String:
	return "‹%s›" % seat


# ---------------------------------------------------------------- the room

## A new match with those who are there: {"id", "name", "role"} each, for world.setup. Everybody's person is a new one, and after
## the first match everybody gets asked for a new mark. Until it is here a made-up one stands in for it.
func players() -> Array:
	if _used or not _saved.is_empty():
		_used = false
		match_id = _mark.new_match()
		_out = {}
		for s in seats:
			s.mark = _mark.of(match_id, _mark_at) if s == seats[0] else _mark.new_match()
			if s != seats[0]:
				_ask(s.from)
	_sit_anew()
	return who.players(_names())


## Only those who are there have a seat, from p1 on, and may be what they like.
func _sit_anew() -> void:
	_saved = {}
	windows = {}
	_fresh = {}
	who = _lib.of("together/seats").new()
	for s in seats:
		var got: Dictionary = who.enter(s.mark, s.role, s == seats[0])
		s.id = got.seat
		s.role = got.role
		s.fixed = false


func all_ready() -> bool:
	return seats.all(func(s): return s.ready and s.id != "")


func set_me(role: String) -> void:
	_choose(seats[0], role)
	_tell_room()


## Whoever goes on as somebody from a save stays who they were.
func _choose(s: Dictionary, role: String) -> void:
	if not running and not s.fixed and role in _roles and not seats.any(func(o): return o != s and o.role == role) and who.choose(s.id, role):
		s.role = role


## Out of the group, and not back into this match.
func remove(n: int) -> void:
	if n < 1 or n >= seats.size():
		return
	var s: Dictionary = seats[n]
	_out[s.mark] = true
	_no(s.from, "The host took you out of the group.")
	s.from = null
	_left(s, true)


func begin(world_, scene_: String) -> void:
	world = world_
	scene = scene_
	running = true
	_used = true
	_new = 4.0
	_round = _round % 200 + 1
	var places = _lib.of("rules/places")
	var known: Dictionary = both_know if not both_know.is_empty() else world.places.file if world.places != null else world.scene
	_wire_scene.know(places.files(_lib, places.as_written(_lib, known)))
	if waiting:
		return
	_come_and_go()
	for s in seats:
		_afresh(s)
		_send_begin(s)
	_tell_room()


func finish() -> void:
	running = false
	world = null
	for s in seats.slice(1):
		s.ready = false
		if s.mark == "":
			s.mark = _mark.new_match()
	_sit_anew()
	_tell_room()


func leave() -> void:
	for s in seats:
		if s.from != null:
			_to(s, _head("q") + _wire.pack({"text": "The host has ended the game."}), true)
	running = false
	world = null
	seats = seats.slice(0, 1)


func _names() -> Dictionary:
	var out := {}
	if nameless:
		for id in who.known:
			out[id] = name_for(id)
		return out
	for s in seats:
		out[s.id] = s.name
	return out


## The world hears who plays now.
func _come_and_go() -> void:
	var coming = _lib.of("rules/coming")
	for id in _fresh:
		coming.forget(world, id)
		windows.erase(id)
	_fresh = {}
	if sits.is_valid():
		sits.call(places())
	coming.now(world, who.players(_names()))


func _tell_room() -> void:
	_room_in = 1.0
	var list := []
	for s in seats:
		list.append({"id": s.id if s.id != "" else null, "name": s.name, "role": s.role, "ready": s.ready, "fixed": s.fixed})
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
	s.view_at = -99.0
	s.looked = 0
	s.done = 0
	s.tracks = {}
	s.all_tracks = false
	s.pieces = []


func _send_begin(s: Dictionary) -> void:
	if s.from == null or s.id == "" or waiting:
		return
	var list := []
	for p in world.players:
		list.append({"id": p.id, "name": p.name, "role": p.role})
	_to(s, _head("b") + _wire.pack({"scene": scene, "players": list, "you": s.id, "round": _round}), true)


# ---------------------------------------------------------------- a save

## The whole match, between two steps: plain data without a name, for keep.gd's `to_text`. `shades`: {seat: memory.save()} of the
## screens here, with "window" for what that window hands in. {} if none runs. A friend's grey copies are only on their own
## computer, so they aren't in it, but their map is: their window hands it in now and then.
func save(shades := {}) -> Dictionary:
	if not running or world == null:
		return {}
	var all := {}
	for id in windows:
		all[id] = {"window": windows[id]}
	for id in shades:
		all[id] = all.get(id, {}).merged(shades[id], true)
	return {"match": match_id, "seats": who.save(), "world": _lib.of("rules/keeping").save(world, all)}


## In the room: the next match goes on from this. "" or why not, and then nothing has changed. Friends may be there already or come
## later, also once it runs. Whoever was in it gets their own person, the others a new one.
func go_on(saved: Dictionary) -> String:
	if running:
		return "A match is under way."
	var no := "This save can't be read."
	if not saved.get("match") is String or not saved.get("world") is Dictionary or not saved.world.get("scene") is String or not _shape.is_name(saved.world.scene):
		return no
	var of: String = _mark.of(saved["match"], _mark_at)
	var them = _lib.of("together/seats").new()
	if of == "" or not them.load_state(saved.get("seats")):
		return no
	var why: String = _lib.of("rules/keeping").why_not(saved.world, _lib.json("data/scenes/" + saved.world.scene) if world_of.is_empty() else world_of)
	if why != "":
		return why
	_saved = saved
	_out = {}
	_fresh = {}
	match_id = saved["match"]
	who = them
	seats[0].mark = of
	_sit(seats[0], seats[0].role)
	for s in seats.slice(1):
		s.id = ""					# until their computer has said its mark for this match
		s.mark = ""
		_ask(s.from)
	_tell_room()
	return ""


## Instead of players() and begin(). `make(scene, players, seed) -> world` sets up the world with its body and every guest. "" or
## why not, which may come from `make`, too: then that world is of no use, the room stays as it was, and `world` isn't touched.
func begin_saved(make: Callable) -> String:
	if _saved.is_empty() or running:
		return "There is nothing to go on with."
	var keeping = _lib.of("rules/keeping")
	var place: Dictionary = _lib.json("data/scenes/" + _saved.world.scene) if world_of.is_empty() else world_of
	var w = make.call(place, keeping.seats(_saved.world), 1)
	if w is String:
		return w
	var why: String = keeping.load_state(w, _saved.world)
	if why != "":
		return why
	windows = {}
	for seat in who.known:
		var part: Dictionary = _part.clean(keeping.shade(_saved.world, seat).get("window"))
		if not part.is_empty():
			windows[seat] = part
	_saved = {}
	begin(w, place.id)
	return ""


# ---------------------------------------------------------------- what comes in

func came(from, bytes: PackedByteArray) -> void:
	var s = _seat_of(from)
	if bytes.is_empty() or bytes.size() > BIG:
		_nonsense(from, s)
		return
	var kind := char(bytes[0]) if bytes[0] < 128 else "?"
	if s == null:
		_stranger(from, kind, bytes)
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
				if v.has("role"):
					_choose(s, v.role)
				if v.has("ready"):
					s.ready = v.ready
				_tell_room()
		"L":
			var v = _wire.read(bytes, 1)
			if v is int and running and v == _round:
				s.loaded = s.id != ""
				if "_all_tracks" in world:
					world._all_tracks[s.id] = true		# their screen begins anew
				if s.loaded and windows.has(s.id):
					_to(s, _head("k") + PackedByteArray([_round]) + _part.to_bytes(windows[s.id]), true)
			elif not v is int:
				_nonsense(from, s)
		"A":
			_answer(from, s, _wire.read(bytes, 1))
		"W":
			if not running or bytes.size() < 2 or bytes[1] != _round:
				return
			_wish(from, s, _wire_scene.read(bytes, 2))
		"K":
			if running and s.loaded and bytes.size() > 4 and bytes[1] == _round:
				_map_part(from, s, bytes.slice(2))
		"E", "Q" when s == seats[0]:
			pass
		"E":
			var h = _wire.read(bytes, 1)
			if not _shape.fits(h, _shape.ENTER) or not who.is_mark(h.mark):
				_nonsense(from, s)
			elif h["match"] == match_id:
				_new_mark(s, h.mark, h.role)
		"Q":
			_left(s, true)
		"P":
			pass
		_:
			_nonsense(from, s)


func _seat_of(from):
	for s in seats:
		if s.from != null and typeof(s.from) == typeof(from) and s.from == from:
			return s
	return null


func _is_window(from) -> bool:
	return from is int and from == WINDOW


func _nonsense(from, s) -> void:
	told.refused += 1
	if s == null:
		_strangers.erase(from)
		_hang_up(from)
		return
	s.bad += 1
	if s.bad > 40 and s != seats[0]:
		_out[s.mark] = true
		_no(from, "What your computer sent made no sense here.")
		_left(s, true)


func _hang_up(from) -> void:
	if drop.is_valid() and not _is_window(from):
		drop.call(from)


func _no(to, why: String) -> void:
	_raw(to, _head("n") + _wire.pack({"text": why}), true)
	_hang_up(to)


## Whoever has no seat yet says two things: which version they have, and once they know which match this is, by what it knows them.
func _stranger(from, kind: String, bytes: PackedByteArray) -> void:
	if not _strangers.has(from):
		joined(from)
		if not _strangers.has(from):
			return						# too many at the door
	var x: Dictionary = _strangers[from]
	x.said += 1
	var h = _wire.read(bytes, 1) if kind in ["H", "E"] and x.said <= 8 else null
	if kind == "H" and _shape.fits(h, _shape.HELLO):
		if h.game != "dead_ground" or h.wire != _lib.of("together/same").WIRE or h.print != _print:
			_strangers.erase(from)
			_no(from, "You and the host have different versions of Dead Ground. Everybody needs the same download.")
			return
		x.fits = true
		_ask(from)
	elif kind == "E" and x.fits and _shape.fits(h, _shape.ENTER) and who.is_mark(h.mark):
		if h["match"] != match_id:
			_ask(from)					# another match has begun meanwhile
			return
		_strangers.erase(from)
		_enter(from, h)
	else:
		_nonsense(from, null)


## Which match this is. Their own computer makes the mark for it.
func _ask(from) -> void:
	if from != null:
		_raw(from, _head("m") + _wire.pack({"match": match_id}), true)


func _enter(from, h: Dictionary) -> void:
	if _out.has(h.mark):
		_no(from, "The host took you out of the group.")
		return
	if h.mark == seats[0].mark:
		_no(from, "This computer hosts the match already. Two players need two computers.")
		return
	for s in seats.slice(1):
		if s.mark == h.mark:
			# the old line isn't noticed to be gone yet
			_hang_up(s.from)
			s.from = from
			s.quiet = 0.0
			s.bad = 0
			_welcome(s, true)
			if running:
				_afresh(s)
				_send_begin(s)
			_tell_room()
			return
	if seats.size() >= MOST:
		_no(from, "The group is full.")
		return
	var from_where: Dictionary = knows.call(from) if knows.is_valid() else {}
	var place := str(from_where.get("place", ""))
	var kept := false
	if _expected.has(place) and who.seat_of(h.mark) == "":
		kept = who.know(who.seat_of(_expected[place]), h.mark)
		_expected.erase(place)
	if running and not waiting and who.seat_of(h.mark) == "" and _new < 1.0:
		_no(from, "Too many strangers have come and gone. Try again in half a minute.")
		return
	var s := SEAT.duplicate(true)
	s.from = from
	s.mark = h.mark
	s.name = "" if nameless else _own_name(_shape.name_of(h.name, "Friend"))
	s.place = place
	seats.append(s)
	_sit(s, str(from_where.get("role", h.role)), kept)


## Gives them a seat by their mark, and while a match runs their person.
func _sit(s: Dictionary, role: String, first_time := false) -> void:
	var got: Dictionary = who.enter(s.mark, role, s == seats[0])
	if got.has("no"):
		_no(s.from, got.no)
		seats.erase(s)
		return
	s.id = got.seat
	s.role = got.role
	if nameless:
		s.name = name_for(s.id)
	s.fixed = got.how == "back" and not _saved.is_empty()
	if got.how == "new":
		_fresh[s.id] = true
	if s.from == null:
		return
	_welcome(s, got.how == "back")
	if running and not waiting:
		if got.how == "new":
			_new -= 1.0
		_come_and_go()
		_news_all(("%s is back." if got.how == "back" and not first_time else "%s has joined you.") % s.name, s)
		_afresh(s)
		_send_begin(s)
	_tell_room()


## Somebody who is here already, for another match: a new one, or one from a save.
func _new_mark(s: Dictionary, mark: String, role: String) -> void:
	if mark == s.mark:
		return
	if _out.has(mark) or seats.any(func(o): return o.mark == mark):
		_no(s.from, "Somebody with your mark is here already. Two players need two computers.")
		_left(s, true)
		return
	if s.id == "":
		s.mark = mark
		_sit(s, role)
	elif who.know(s.id, mark):
		s.mark = mark


func _own_name(n: String) -> String:
	var out := n
	var k := 2
	while seats.any(func(s): return s.name == out):
		out = "%s %d" % [n.left(20), k]
		k += 1
	return out


func _welcome(s: Dictionary, again: bool) -> void:
	_to(s, _head("h") + _wire.pack({"again": again}), true)


func gone(from) -> void:
	_strangers.erase(from)
	var s = _seat_of(from)
	if s != null:
		_left(s, false)


## Their name goes with them. Their seat stays theirs while a match runs or waits in a save.
func _left(s: Dictionary, on_purpose: bool) -> void:
	if s.from != null and on_purpose:
		_hang_up(s.from)
	s.from = null
	if s not in seats:
		return
	seats.erase(s)
	if running or s.fixed:
		who.leave(s.mark)
	else:
		who.forget(s.mark)
	if running and not waiting:
		_come_and_go()
		_news_all(("%s has left." if on_purpose else "The line to %s is gone. If they come back, they are who they were.") % s.name, s)
	_tell_room()


## A line for everybody else, the host too, told by nobody.
func _news_all(text: String, but: Dictionary) -> void:
	for s in seats:
		if s != but and world.s.heroes.has(s.id):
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


## A piece of what their window hands in. The newest whole one counts.
func _map_part(from, s: Dictionary, piece: PackedByteArray) -> void:
	if piece[0] == 0:
		if s.parts < 1.0:
			s.pieces = []
			return
		s.parts -= 1.0
	var bytes: PackedByteArray = _part.put_together(s.pieces, piece)
	if bytes.is_empty():
		return
	var part: Dictionary = _part.from_bytes(bytes)
	if part.is_empty():
		_nonsense(from, s)
	else:
		windows[s.id] = part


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
			"n", "into":
				if not (x is int or x is float) or x < -1 or x > 99:
					return {}
				x = int(x)
			"run", "keep":
				if not x is bool:
					return {}
			"text":
				if not x is String:
					return {}
				x = shape.line_of(x, 160)
			"how", "who":			# "post raise bridge", "yakov,misha"
				if not x is String or x.length() > 200 or not shape.is_name(x.replace(" " if k == "how" else ",", "_"), true, 200):
					return {}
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
		if _time - _strangers[from].since > (60.0 if patient else 5.0):
			_strangers.erase(from)
			_hang_up(from)
	_new = minf(_new + dt / NEW_EVERY, 4.0)
	for i in range(seats.size() - 1, -1 if seats[0].from != null else 0, -1):
		var s: Dictionary = seats[i]
		s.packets = minf(s.packets + dt * 60.0, 150.0)
		s.wishes = minf(s.wishes + dt * 12.0, 16.0)
		s.says = minf(s.says + dt * 1.5, 5.0)
		s.looks = minf(s.looks + dt * 15.0, 15.0)
		s.parts = minf(s.parts + dt / 10.0, 2.0)
		if _turn % 100 == 0:
			s.bad = maxi(0, s.bad - 1)
		s.quiet += dt
		if s.quiet > QUIET and not patient and i > 0:
			var from = s.from
			_left(s, false)
			_hang_up(from)
		elif running and s.loaded:
			if i == 0 or (_turn + i) % 2 == 0:		# on the same computer nothing has to be saved
				_show(s)
		elif running and world._news.get(s.id, []).size() > LONG:
			world.news(s.id)
	if _room_in <= 0.0:
		# also says that the line still stands
		_tell_room()


## Whoever is connected but has no seat yet. They have 5 seconds.
func joined(from) -> void:
	if _strangers.size() < 8:
		_strangers[from] = {"since": _time, "said": 0, "fits": false}
	else:
		_hang_up(from)


func _show(s: Dictionary) -> void:
	var news := _tracks_slowly(s, world.news(s.id))
	for i in range(0, news.size(), NEWS):
		_to(s, _head("e") + PackedByteArray([_round]) + _wire_scene.pack([world.time, _wire_scene.plain(news.slice(i, i + NEWS))]), true)
	var whole: bool = s.base == 0
	if whole and _time - s.whole_at < 2.0:
		return						# one is under way
	if is_free.is_valid() and not is_free.call(s.from) or s.sent.size() > AHEAD and _time - s.view_at < 1.0:
		told.spared += 1
		return
	if s.sent.size() > KEPT:
		# no answer for a long time: another whole one, once in a while
		s.base = 0
		s.sent = {}
		return
	var v: Dictionary = _wire_scene.plain(world.view(s.id))
	if v.is_empty():
		return						# back at a stove from before they came. In the next step they are there again
	v.done = s.done
	s.n += 1
	s.view_at = _time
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
	if _is_window(to):
		_window.call(bytes, sure)
	elif send.is_valid():
		send.call(to, bytes, sure)
