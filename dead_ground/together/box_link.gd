extends RefCounted
## Dead Ground as a mod that plays along in The Scenario Box: finds the Box, builds the match when a battle of ours begins, talks with
## Dead Ground on the friends' computers, and hands over our part of a save. The Box stores, lists and loads it, so "Continue" on the
## scenario's page, "Your saves" and a lobby that goes on from a save work for us, too.
##   setup(lib, make, shades, land)
##     land(scene, data) -> scene              optional: the scene with what is there already (houses of a map), or {"no": why}.
##                                             Saves are compared with that one, so it has to be the same every time
##     make(scene, players, seed, level) -> world     sets up the world with its body and every guest, or says why not (a String)
##     shades() -> {seat: memory.save()}       what the player of this computer has seen
##   find(api) and lose()                      when the mod is loaded and when it is switched off
##   process(dt)                               in every picture, also in a pause
## Optional, for a body whose soldiers are on every computer:
##   sits = func(places)                       {seat: the Box's role} of everybody who plays, before the world hears of it
##   numbers = func() -> Dictionary            what friends need to find our people: {"at": [x, y], "men": {id: number}, "out": [number]}
##   fits = func() -> String                   on a friend's computer: "" or why Dead Ground can't be shown there
## A scenario of ours says `"with_mods": {"dead_ground": {"scene": "cooper_street", "level": "normal"}}, "saved_as": "notes"`.
## `level`: easy, normal or hard, easy if it says nothing, or "chosen": what the player picked on the Box's page. `seed`: a number, if every match shall begin with the same luck.
## `roles`: {role in the Box: role in Dead Ground}, or `role` for the host alone.
##
## Names never go through the Box, because the game's recording of a match has all that mods send. The world knows people as "‹p2›", and
## `names()` says what each screen shows for it.

signal began_unseen(world)                   # the same in a program without a window: rules and soldiers, nothing to show
signal began(world, shades: Dictionary)      # the match stands. `shades` from the save, for memory.gd of each screen
signal went_on                               # after each step of our rules, for the screen. On a friend's computer 20 times a second
var took := [0, 0]                           # microseconds of the last step: walking, rules. For whoever measures
signal ended(message: Dictionary)            # the Box has decided how it ended: its closing screen comes
signal over(world)                           # take down whatever was built, and close the guests
signal waits                                 # on a friend's computer: in the match, but there is nothing to show yet
signal joined_in(side, scene: Dictionary, about: Dictionary)      # the host has begun: `side` is the world there. `about` as from `numbers`
signal heard(about: Dictionary)              # `numbers` of the host have changed
signal left                                  # out of the battle, on every computer
signal trouble(why: String)                  # on a friend's computer: the match goes on without Dead Ground

const ID := "dead_ground"
const VERSION := 1
const LEVELS := ["easy", "normal", "hard"]
const STEP := 0.05
const MOST_STEPS := 5                        # in one step of the battle, so that a hitch doesn't make a longer one
const PATIENCE := 15.0                       # seconds in which the clock stands still until everybody has said who they are
const LOOKS := 0.25                          # seconds between two looks at the numbers of our people

# two packets of our own beside those of host.gd
const NUMBERS := 78                          # "N"
const ENDED := 88                            # "X"
const CARRIED := 75                          # "K", only to the host's own window: what goes along into the next scene, packed

var lib
var world = null
var host = null                              # together/host.gd, on the computer that decides, also when nobody else plays
var side = null                              # together/guest.gd, on a friend's
var line                                     # together/door.gd
var box = null
var own_name := Callable()                    # () -> what Steam calls whoever sits here, or "". Shown on this screen only: never sent or saved
var data := {}                               # our part of the scenario that runs
var place := ""                              # our own role in the Box
var mark_at := ""                            # only for tries: several players on one computer need a mark each
var sits := Callable()
var numbers := Callable()
var fits := Callable()
var _make: Callable
var _shades: Callable
var _land: Callable
var loads := false                           # `make` is asked for a match that a save fills right afterwards
var first_places := {}                       # and who sits where in it then
var kept := {}                               # what they bring along from the scene before, for `make` (rules/onward.gd)
var kept_in := ""                            # another file for that, for tries
var _left := 0.0
var quick := true                            # false: the screen looks after every step of the game, as it did, for whoever compares
var _began := false                          # the screen has heard of this battle
var _late := 0.0
var _away := false                           # switched off: a Box that comes later mustn't get the old one
var no_window := false                       # the battle runs in a program of its own, and the player's window is a guest of it
var _own := 0                                # that window's number at the Box
var _to_carry := PackedByteArray()           # what it still has to write down
var leads := false                          # we are that window
const MOST_KEPT := 40000                     # letters. The Box takes 48 KB from each window
var window_kept := {}                        # what our window had kept for a save, until the screen takes it
var _is_try := false                         # from the editor: leaves nothing behind and brings nothing
var _handed_on := false
var _done := false                           # it is decided, nothing moves any more
var _places := {}                            # who -> their role in the Box
var _expects := 0
var _waited := 0.0
var _look_in := 0.0
var _numbers_told := {}                      # who -> what they know
var _about := {}                             # the host's numbers, on a friend's computer
var _wire
var _shape


func setup(lib_, make: Callable, shades := Callable(), land := Callable()) -> void:
	lib = lib_
	_make = make
	_shades = shades
	_land = land
	line = lib.of("together/door").new()
	_wire = lib.of("together/wire").new()
	_shape = lib.of("together/shape")


func find(api) -> void:
	_away = false
	api.on("scenario_box_here", func(x = null) -> void:
		if x is Dictionary:
			_join(x.get("box")))
	var ask := {}
	api.emit("scenario_box_connect", ask)
	_join(ask.get("box"))


func _join(door) -> void:
	if not _away and door is Object and is_instance_valid(door) and door.has_method("join"):
		var why: String = str(door.join(ID, self))
		if why != "":
			push_warning("Dead Ground: " + why)
		else:
			box = door
			line.box = door


func lose() -> void:
	_away = true
	if is_instance_valid(box):
		box.leave(ID)
	box = null
	line.box = null
	battle_left()


# ---------------------------------------------------------------- what the Box calls

func battle_ready(about: Dictionary) -> String:
	battle_left()
	data = data_of(about)
	place = str(about.get("seat", ""))
	_is_try = about.get("test", false) == true
	no_window = about.get("window", true) == false
	var scene := _scene_of(data)
	if scene.has("no"):
		return scene.no
	host = lib.of("together/host").new()
	host.nameless = true
	host.patient = true
	host.setup(lib, "", _role_of(place, str(data.get("role", ""))), mark_at)
	host.seats[0].place = place
	host.send = _send
	host.drop = line.drop
	host.is_free = line.is_free
	host.knows = func(from) -> Dictionary: return {"place": _places.get(from, ""), "role": _role_of(_places.get(from, ""), "")}
	host.sits = func(who_where: Dictionary) -> void:
		if sits.is_valid():
			sits.call(who_where)
	host.both_know = lib.of("rules/places").as_written(lib, scene)
	if _land.is_valid():
		scene = _land.call(scene, data)
		if scene.has("no"):
			battle_left()
			return scene.no
	host.world_of = scene
	var others: Array = []
	if line.can_talk() and about.get("seats") is Array:
		others = about.seats.slice(1, lib.of("together/seats").MOST)
	_expects = others.size()
	host.waiting = not others.is_empty()
	var why := _go_on(scene, about) if about.get("saved") == true else _begin(scene, others)
	if why != "":
		battle_left()
	return why


func _scene_of(from: Dictionary) -> Dictionary:
	var id: Variant = from.get("scene")
	if not id is String or RegEx.create_from_string("^[a-z][a-z0-9_]*\\z").search(id) == null:
		return {"no": "This scenario doesn't say which scene of Dead Ground it plays."}
	var scene: Dictionary = lib.json("data/scenes/" + id)
	return scene if not scene.is_empty() else {"no": "This version of Dead Ground has no scene \"%s\"." % id.left(40)}


func _role_of(of: String, otherwise: String) -> String:
	var roles = data.get("roles")
	return str(roles.get(of, otherwise)) if roles is Dictionary else otherwise


func _begin(scene: Dictionary, others: Array) -> String:
	host.players()
	for other in others:
		host.expect(str(other), _role_of(str(other), ""))
	first_places = host.places()
	kept = {}
	if not _is_try:
		var onward = lib.of("rules/onward")
		var who_where := {}
		for seat in host.who.here:
			who_where[seat] = first_places.get(seat, "")
		kept = onward.for_seats(onward.read(str(scene.id), _kept_file()), who_where)
	var seed_: int = int(data.seed) if data.get("seed") is int or data.get("seed") is float else randi()
	var why := _build(scene, host.who.players(host._names()), seed_)
	if why != "":
		return why
	host.begin(world, scene.id)
	_say_began({})
	return ""


func _say_began(shades: Dictionary) -> void:
	if no_window:
		began_unseen.emit(world)
	else:
		began.emit(world, shades)


## For the Box: whether the rules may run in a program without a window. They can, but nobody has tried it in the real game, so
## the answer is no until then. It also needs `"battle_process": "works"` in mod.json, which is a promise of its own.
const TRIED_APART := false


func can_be_apart() -> bool:
	return TRIED_APART


func _build(scene: Dictionary, players: Array, seed_: int) -> String:
	var made = _make.call(scene, players, seed_, level_of(data))
	if made is String:
		return made
	world = made
	return ""


static func data_of(about: Dictionary) -> Dictionary:
	var out: Dictionary = about.data
	if out.get("level") is String and out.level == "chosen":
		out = out.duplicate(true)
		out.level = about.get("difficulty", "easy")
	return out


## Whoever comes from the list of scenarios is new here, so easy counts where nothing is said that we know.
static func level_of(from: Dictionary) -> String:
	return from.level if from.get("level") is String and from.level in LEVELS else "easy"


func _go_on(scene: Dictionary, about: Dictionary) -> String:
	var state: Dictionary = about.state
	if not state.get("version") is int or not state.get("match") is String or not state.get("world") is String:
		return "Dead Ground's part of this save can't be read."
	if state.version != VERSION:
		return "This was saved with another version of Dead Ground, which kept things in another way."
	var keeping = lib.of("rules/keeping")
	var d: Dictionary = keeping.from_text(state.world)
	var why: String = "Dead Ground's part of this save can't be read." if d.is_empty() else host.go_on({"match": state["match"], "seats": state.get("seats"), "world": d})
	if why != "":
		return why
	first_places = host.places()
	kept = {}
	loads = true
	# everybody who was there stands where they stood until we know who plays now
	why = host.begin_saved(func(land_, players: Array, seed_: int):
		for p in players:
			p.name = host.name_for(p.id)
		var no := _build(land_, players, seed_)
		return no if no != "" else world)
	loads = false
	if why != "":
		return why
	var shades := {}
	for seat in host.who.here:
		shades[seat] = keeping.shade(d, seat)
	_say_began(shades)
	return ""


## With the battle in a program of its own the Box keeps what only the window knows: the remembered picture, and what is open.
func window_save() -> Dictionary:
	var got = _shades.call() if leads and side != null and _shades.is_valid() else {}
	got = got.get(side.me) if got is Dictionary and side != null else null
	if not got is Dictionary:
		return {}
	var text: String = lib.of("rules/keep").new().to_text(got)      # the Box takes only what JSON has
	if text.length() > MOST_KEPT and got.has("window"):             # the picture first, the map can be walked anew
		got = got.duplicate()
		got.erase("window")
		text = lib.of("rules/keep").new().to_text(got)
	return {"text": text} if text.length() <= MOST_KEPT else {}


func window_back(kept_: Dictionary) -> void:
	var got = lib.of("rules/keep").new().from_text(str(kept_.get("text", ""))) if leads else null
	window_kept = got if got is Dictionary else {}


func battle_step(_time: float, passed: float) -> void:
	if world == null or _done:
		return
	if not host.waiting:
		_left = minf(_left + passed, STEP * MOST_STEPS)
	var news: bool = not quick or host.waiting
	while _left >= STEP - 0.0001 and world != null:
		news = true
		_left -= STEP
		var a := Time.get_ticks_usec()
		world.body.tick(STEP)
		var b := Time.get_ticks_usec()
		world.tick(STEP)
		took = [b - a, Time.get_ticks_usec() - b]
		_hand_on()
	if world != null and (news or not _began):       # the game's steps are shorter than ours: nothing is new in between
		_began = true
		went_on.emit()


## Through. What everybody has on them waits for the next scene, whenever that is played.
func _hand_on() -> void:
	if _handed_on or world.over.get("how", "") != "through":
		return
	_handed_on = true
	if _is_try or str(world.scene.get("next", "")) == "":
		return
	var onward = lib.of("rules/onward")
	var text: String = onward.as_text(onward.keep(world), host.places())
	if not no_window:
		_write_down(text)
		return
	# only a window writes a player's progress, never the battle's own program
	_to_carry = PackedByteArray([CARRIED]) + text.to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE)
	_hand_over()


func _hand_over() -> void:
	if _own != 0 and not _to_carry.is_empty():
		line.send(_own, _to_carry, true)


func _write_down(text: String) -> void:
	if not lib.of("rules/onward").put(text, _kept_file()):
		push_warning("Dead Ground: what you carry couldn't be kept for the next scene. Is the disk full?")


func _kept_file() -> String:
	return kept_in if kept_in != "" else lib.of("rules/onward").FILE


func battle_ended(message: Dictionary) -> void:
	_done = true
	for who in _places:
		line.send(who, PackedByteArray([ENDED]), true)
	line.tick()
	ended.emit(message)


## On every way out, on every computer.
func battle_left() -> void:
	var was = world
	world = null
	host = null
	side = null
	place = ""
	first_places = {}
	_left = 0.0
	_began = false
	_late = 0.0
	_done = false
	_handed_on = false
	kept = {}
	_places = {}
	_own = 0
	_to_carry = PackedByteArray()
	leads = false
	no_window = false
	_expects = 0
	_waited = 0.0
	_numbers_told = {}
	_about = {}
	line.close()
	if was != null:
		over.emit(was)
	left.emit()


## Not a Dictionary: the Box saves nothing then, and says so.
func save() -> Variant:
	if world == null or host == null or _done:
		return null
	var keeping = lib.of("rules/keeping")
	var all: Dictionary = host.save(_shades.call() if _shades.is_valid() else {})
	return {"version": VERSION, "match": all["match"], "seats": all.seats, "world": keeping.to_text(all.world)}


# ---------------------------------------------------------------- the same, on a friend's computer

func guest_ready(about: Dictionary) -> String:
	battle_left()
	data = data_of(about)
	leads = about.get("leader", false) == true
	_is_try = about.get("test", false) == true
	place = str(about.get("seat", ""))
	var scene := _scene_of(data)
	if scene.has("no"):
		return scene.no
	var why: String = fits.call() if fits.is_valid() else "Dead Ground can't be shown here."
	if why == "":
		waits.emit()
	return why


func _hello() -> void:
	_drop_side()
	side = lib.of("together/guest").new()
	side.setup(lib, "", "", mark_at)
	side.send = func(bytes: PackedByteArray, sure: bool) -> void: line.send(0, bytes, sure)
	side.begins.connect(_host_began)
	if leads:                           # the battle knows us already
		side.late = side.LATE_HERE
	else:
		side.hello()


func _drop_side() -> void:
	var was = world
	world = null
	side = null
	_about = {}
	if was != null:
		over.emit(was)


func _host_began(scene_id: String, _players: Array) -> void:
	var scene := _scene_of(data)
	if scene.get("id") != scene_id or _about.is_empty():
		_give_up("The host plays another scene.")
		return
	if world != null:                    # it begins anew
		world = null
		over.emit(side)
	side.both_know = lib.of("rules/places").as_written(lib, scene)
	joined_in.emit(side, scene, _about)


## From whoever shows it: `scene` with what stands on the map, or {"no": why}.
func shown(scene: Dictionary) -> void:
	if side == null:
		return
	if scene.has("no"):
		_give_up(scene.no)
		return
	world = side
	side.loaded(scene)


func _give_up(why: String) -> void:
	_drop_side()
	line.drop(0)
	trouble.emit(why)


# ---------------------------------------------------------------- between the computers

func joined(who: int, seat: String, _name: String) -> void:
	line.forget(who)
	if host != null and no_window and seat == place:
		_own = who
		_places[who] = seat
		host.window(func(bytes: PackedByteArray, sure: bool) -> void: _send(who, bytes, sure))
		_hand_over()
	elif host != null:
		_places[who] = seat
		host.joined(who)
	elif who == 0:
		_hello()


func came(who: int, bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		return
	if host != null:
		if _places.has(who):
			host.came(host.WINDOW if who == _own else who, bytes)
	elif side != null and who == 0:
		match bytes[0]:
			NUMBERS:
				_read_numbers(_wire.read(bytes, 1))
			ENDED:
				_done = true
				ended.emit({})
			CARRIED:
				if leads and not _is_try:        # nobody else's battle writes on this computer
					var text := bytes.slice(1).decompress_dynamic(lib.of("rules/onward").LARGEST, FileAccess.COMPRESSION_DEFLATE).get_string_from_utf8()
					if text != "":
						_write_down(text)
			_:
				side.came(bytes)
				if side != null and side.stage == "over":
					_give_up(side.why)


func gone(who: int) -> void:
	line.forget(who)
	if host != null:
		_places.erase(who)
		_numbers_told.erase(who)
		if who == _own and _own != 0:
			_own = 0
			host.window(Callable())
		else:
			host.gone(who)
	elif who == 0 and side != null:
		_drop_side()
		if not _done:
			waits.emit()


func process(dt: float) -> void:
	if host == null and side == null:
		return
	line.tick()
	_late = minf(_late + dt, STEP * MOST_STEPS)
	while _late >= STEP and (host != null or side != null):
		_late -= STEP
		if _done:
			continue
		if side != null:
			side.tick(STEP)
			if world != null and side.has_view():
				went_on.emit()
			continue
		if host.waiting:
			_waited += STEP
			if host.seats.size() > _expects or _waited > PATIENCE:
				host.go()
		host.tick(STEP)
	_look_in -= dt
	if host != null and _look_in <= 0.0 and not _done:
		_look_in = LOOKS
		for who in _numbers_told:
			_tell_numbers(who)


## What host.gd sends. Whoever begins has to know the numbers first.
func _send(who: int, bytes: PackedByteArray, sure: bool) -> void:
	if bytes[0] == 98:                   # "b"
		_tell_numbers(who)
	line.send(who, bytes, sure)


func _tell_numbers(who: int) -> void:
	var about: Dictionary = numbers.call() if numbers.is_valid() else {}
	about["who"] = host.places()
	var bytes: PackedByteArray = PackedByteArray([NUMBERS]) + _wire.pack(about)
	if _numbers_told.get(who) != bytes:
		_numbers_told[who] = bytes
		line.send(who, bytes, true)


func _read_numbers(v) -> void:
	if not _shape.fits(v, {"who": {"*": "t"}, "at?": "p", "men?": {"*": "i"}, "out?": ["i"]}) or not v.who.keys().all(func(k): return _shape.fits(k, "seat")):
		return
	if not v.get("men", {}).keys().all(func(k): return k is String and _shape.is_name(k)):
		return
	_about = v
	heard.emit(v)


# ---------------------------------------------------------------- names

## {seat: what the screen shows for "‹seat›"}: the player's name if the Box says it here, else their role. Only for the screen.
func names() -> Dictionary:
	var by_place := {}
	if is_instance_valid(box):
		if box.has_method("names"):
			var got = box.names()
			by_place = got if got is Dictionary else {}
		elif host != null and line.can_talk():
			for x in box.players(ID):
				by_place[x.seat] = x.name
	var out := {}
	if own_name.is_valid() and place != "" and str(by_place.get(place, "")) == "":        # alone the Box knows nobody's name
		by_place[place] = own_name.call()
	var where: Dictionary = host.places() if host != null else _about.get("who", {})
	var roles: Dictionary = lib.json("data/roles")
	for p in world.players if world != null else []:
		out[p.id] = _shape.name_of(str(by_place.get(where.get(p.id, ""), "")), str(roles.get(p.role, {}).get("name", "Friend")))
	return out
