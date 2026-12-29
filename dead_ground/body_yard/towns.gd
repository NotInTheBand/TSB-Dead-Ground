extends Node3D
## The picture of a land with places in it (docs/FAR.md), for whoever else has one body_yard/town.gd: the same functions and lists.
## A place is built before one comes near and taken away behind, a little in each picture. Every screen decides that by itself,
## from where it looks, so nobody has to be told, and what is there says nothing about anybody else.

const WAKE := 220.0			# metres to the edge of a place, as in rules/places.gd
const SLEEP := 300.0
const BUDGET := 3000		# microseconds in one picture. One piece of work is always done, however long it takes

var houses := {}
var doors := {}
var goes := {}
var props := {}
var panes := {}
var focus := Vector2.INF	# where one looks. Set by whoever draws, in every picture
var looks := Vector2.INF	# the middle of the picture, for whoever has `focus` at the person
var reach := 0.0			# see streets.gd
var changed := Callable()	# (scene): called when a place came or went, with all that is there now, in numbers of the land
var longest := {}			# piece of work -> microseconds, for tests
var nearest := INF			# metres at which the last place stood there whole, for tests
var in_game := false
var came := Callable()		# (place, its scene, what `also` gave): it stands there whole
var went := Callable()		# (place)
var also := Callable()		# (scene of a place) -> anything. On another core, for whoever needs to know of places, too
var high := Callable()		# (Vector2) -> float: how high the land is there, in a battle of Defilade
var shift := Vector2.ZERO
var streets					# body_yard/streets.gd: the houses of the cities, which are far too many for a town of their own each

var _city					# a town with nothing in it, into which `streets` puts them
var _lib
var _scene := {}
var _good := true
var _places
var _land					# the ground between them, a town without houses
var _list := {}				# place -> its entry
var _rects := {}
var _all := {}				# place -> {"town", "steps", "scene", "job", "ready"}
var _open := {}				# door -> open, as the view said it last
var _taken := {}			# spot -> what stood there is gone
var _known := {}			# house -> how much of its roof one knows
var _lamps_out := []
var _to_tell := false


func setup(new_lib, scene: Dictionary, good: bool) -> void:
	_lib = new_lib
	_scene = scene
	_good = good
	_places = _lib.of("rules/places")
	if not in_game:
		_land = _lib.of("body_yard/town").new()
		_land.in_land = true
		add_child(_land)
		var bare := scene.duplicate()
		bare.erase("doors")
		for step in _land.steps(_lib, bare, good).slice(0, 2):
			step.call()
	if not scene.land.get("cities", []).is_empty():
		_city = _lib.of("body_yard/town").new()
		_city.in_land = true
		_city.in_game = in_game
		_city.shift = shift
		add_child(_city)
		_city.steps(_lib, {"id": scene.id, "size": scene.size, "light": scene.get("light", {})}, good)[0].call()
		streets = _lib.of("body_yard/streets").new()
		streets.all = self
		streets.setup(_lib, _city, null, scene)
		streets.all_moulds()
	for e in scene.land.places:
		_list[e.id] = e
		var a: Vector2 = _places.point([e.size[0], e.size[1]], e)
		_rects[e.id] = Rect2(a, Vector2.ZERO).expand(_places.point([e.size[2], e.size[3]], e))


func _far(id: String) -> float:
	var r: Rect2 = _rects[id]
	var far := focus.distance_to(focus.clamp(r.position, r.end))
	return far if looks == Vector2.INF else minf(far, looks.distance_to(looks.clamp(r.position, r.end)))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for p in _all.values():
			if p.job >= 0:
				WorkerThreadPool.wait_for_task_completion(p.job)


## Everything around a point at once, before anybody looks.
func all_at_once(at: Vector2) -> void:
	focus = at
	for id in _list:
		if _far(id) < WAKE:
			_call(id)
			while not _all[id].ready:
				_build(id, true)
	if streets != null:
		streets.all_at_once(at)
	_tell()


## A friend's own ground (body_yard/ground.gd) follows the picture, because no rules run there that would wake a place.
func lead(ground) -> void:
	for id in _all:
		if _all[id].ready:
			ground.wake(id, ground.make_ready(_all[id].scene))
	if streets != null:
		streets.lead(ground)
	also = ground.make_ready
	came = func(id: String, _s: Dictionary, own): ground.wake(id, own)
	went = ground.sleep


func _call(id: String) -> void:
	var read := {}			# only the other core writes here, until its work is done
	_all[id] = {"town": null, "steps": [], "n": 0, "scene": {}, "read": read, "ready": false, "job": WorkerThreadPool.add_task(_read.bind(_lib, _places, _list[id], read, also))}


## On another core. A town is built around its own 0, 0 and set down at its place, because small things such as which way the
## painted doors look go by its own numbers.
static func _read(lib, places, e: Dictionary, p: Dictionary, more: Callable) -> void:
	p.scene = places._scene_of(lib, e)
	p.near = places._scene_of(lib, e.merged({"origin": [0, 0]}, true))
	p.also = more.call(p.scene) if more.is_valid() else null


func _build(id: String, wait := false) -> void:
	var p: Dictionary = _all[id]
	if p.job >= 0:
		if not wait and not WorkerThreadPool.is_task_completed(p.job):
			return
		WorkerThreadPool.wait_for_task_completion(p.job)
		p.job = -1
		if p.town != null:		# its houses are worked out, now they are put up
			return
		p.scene = p.read.scene
		var t = _lib.of("body_yard/town").new()
		var at := Vector2(_list[id].origin[0], _list[id].origin[1])
		t.in_land = true
		t.in_game = in_game
		t.shift = at + shift
		t.position = Vector3(at.x, high.call(at) if high.is_valid() else 0.03, at.y)
		add_child(t)
		p.town = t
		p.steps = t.steps(_lib, p.read.near, _good)
		p.steps[0].call()
		p.steps = t.models(p.read.near) + p.steps.slice(1)
		p.job = WorkerThreadPool.add_task(t.prepare.bind(p.read.near))
		return
	if p.n < p.steps.size():
		var from := Time.get_ticks_usec()
		p.steps[p.n].call()
		_note(p.steps[p.n].get_method(), from)
		p.n += 1
		return
	var from := Time.get_ticks_usec()
	_join(id)
	_note("join", from)


func _note(what: String, from: int) -> void:
	longest[what] = maxi(longest.get(what, 0), Time.get_ticks_usec() - from)


## A place stands there whole: others get to see its lists, in numbers of the land.
func _join(id: String) -> void:
	var p: Dictionary = _all[id]
	var t = p.town
	var at := Vector2(t.position.x, t.position.z)
	p.ready = true
	p.steps = []
	nearest = _far(id)
	for one in t.houses:
		t.houses[one].known = _known.get(one, t.houses[one].known)
		if t.houses[one].known > 0.0:
			t.K.put(t.houses[one].roof, "known_all", t.houses[one].known)
		houses[one] = {"rect": Rect2(t.houses[one].rect.position + at, t.houses[one].rect.size), "enter": t.houses[one].enter, "high": t.houses[one].get("high", 0.0)}
	for one in t.doors:
		doors[one] = t.doors[one].duplicate()
		doors[one].at += at
		if _open.has(one):
			t.door(one, _open[one], true)
	for one in t.goes:
		goes[one] = t.goes[one]
		goes[one].visible = not _taken.has(one)
	props.merge(t.props)
	panes.merge(t.panes)
	t.put_out(_lamps_out)
	_to_tell = true
	if came.is_valid():
		came.call(id, p.scene, p.read.also)


func _drop(id: String) -> void:
	var p: Dictionary = _all[id]
	if p.job >= 0:
		if not WorkerThreadPool.is_task_completed(p.job):
			return
		WorkerThreadPool.wait_for_task_completion(p.job)
	_all.erase(id)
	var t = p.town
	if t == null:
		return
	if p.ready:
		if went.is_valid():
			went.call(id)
		for one in t.houses:
			_known[one] = t.houses[one].known
			houses.erase(one)
		for one in t.goes:
			if not t.goes[one].visible:
				_taken[one] = true
			goes.erase(one)
		for list in [[t.doors, doors], [t.props, props], [t.panes, panes]]:
			for one in list[0]:
				list[1].erase(one)
	t.visible = false
	_leaving.append(t)
	_to_tell = true


var _leaving := []


## A town has some thousand nodes, and all at once they would stop the picture.
func _clear_away(until: int) -> void:
	while not _leaving.is_empty() and Time.get_ticks_usec() < until:
		var t: Node = _leaving[0]
		var n := t.get_child_count()
		if n == 0:
			_leaving.pop_front()
			t.free()
		else:
			t.get_child(n - 1).free()


func _tell() -> void:
	_to_tell = false
	if not changed.is_valid():
		return
	var s := _scene.duplicate()
	for n in _places.LISTS:
		var all: Array = _scene.get(n, []).duplicate()
		for id in _list:
			if _all.has(id) and _all[id].ready:
				all.append_array(_all[id].scene.get(n, []))
		s[n] = all
	changed.call(s)


# ------------------------------------------------------------------ as a town has them

func door(id: String, open: bool, at_once := false) -> void:
	_open[id] = open
	if streets != null:
		streets.door(id, open)
		_city.door(id, open, at_once)
	for p in _all.values():
		if p.ready and p.town.doors.has(id):
			p.town.door(id, open, at_once)


func post(_now: Dictionary) -> void:
	pass


func put_out(list: Array) -> void:
	_lamps_out = list
	for p in _all.values():
		if p.ready:
			p.town.put_out(list)


func open_for(people: Array, slope: float, to_camera := Vector2(0, 1), ahead_ := []) -> void:
	if _city != null:
		_city.open_for(people, slope, to_camera, ahead_)
	for id in _all:
		if _all[id].ready:
			var at := Vector2(_all[id].town.position.x, _all[id].town.position.z)
			_all[id].town.open_for(people.map(func(p): return p - at), slope, to_camera, ahead_.map(func(p): return p - at))


## The eyes of the picture, for a town that knows only its own numbers.
class Eyes:
	var sight
	var at := Vector2.ZERO
	func may_reach(r: Rect2) -> bool:
		return sight.may_reach(Rect2(r.position + at, r.size))
	func has(p: Vector2, behind := 0.3) -> bool:
		return sight.has(p + at, behind)


func frame(dt: float, time: float, sight) -> void:
	var until := Time.get_ticks_usec() + BUDGET
	if _to_tell:
		var from := Time.get_ticks_usec()
		_tell()				# a picture of its own for that
		_note("tell", from)
		until = 0
	if focus != Vector2.INF:
		for id in _list:
			if not _all.has(id):
				if _far(id) < WAKE:
					_call(id)
			elif _far(id) > SLEEP:
				_drop(id)
		if streets != null:
			streets.looks = looks
			streets.reach = reach
			streets.frame(focus)
	if _city != null:
		_city.frame(dt, time, sight)
	for id in _all.keys():
		if _all[id].ready:
			var eyes = null
			if sight != null:
				eyes = Eyes.new()
				eyes.sight = sight
				eyes.at = Vector2(_all[id].town.position.x, _all[id].town.position.z)
			_all[id].town.frame(dt, time, eyes)
			continue
		var first := until > 0
		while not _all[id].ready and (first or Time.get_ticks_usec() < until):
			first = false
			_build(id)
			if _all[id].job >= 0 or _to_tell:
				break
	_clear_away(until)
