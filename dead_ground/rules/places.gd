extends RefCounted
## One land with many places in it, of which only those near somebody are awake (docs/FAR.md). Only for a scene with a "land":
##   "land": {"places": [{"id": "street", "scene": "cooper_street", "origin": [x, z], "turn": 0..3, "size": [x0, z0, x1, z1], "as": ""}],
##            "water": [[x, z, wide, long], ...]}
## `origin`: where the 0, 0 of that scene lies in the land. `turn`: quarter turns, clockwise seen from above. `size`: how large it
## is, in its own numbers. `as`: goes in front of all its ids, where the same scene stands twice.
## `w.s.places[id]` has {"is": "asleep" | "waking" | "awake", "n": how far it has come} and, while it sleeps, only what is
## different from its file. So a save and the copy at a stove have it by themselves.
## What a scene's course may count on here: `start`, `after` without `from`, `armed`, `has` and `level` begin when the first of the players comes in, its
## entries are called "<place>.<entry>", and its end is the flag "<place>.over".

const WAKE := 220.0         # metres from somebody to the edge of the place
const SLEEP := 300.0
const SQUARE := 100.0       # metres, more than anybody sees
const LOOK := 10            # ticks between two looks at who is where
const READY := 20           # ticks after which the work on another core has to be done. Always so many, or two games would differ
const EACH := 5             # infected in one tick
const LISTS := ["ground", "walls", "windows", "buildings", "doors", "props", "spots", "infected", "things", "lights", "course"]
## What is kept of an infected. The rest begins as in the file.
const KEPT := ["state", "at", "facing", "health", "doubt", "home", "home_facing", "sits"]
const PASSES := ["noise", "beat"]		# of a door: what is over by then
const HEAD := 1             # steps of `n`: the ground is there,
const HANDS := 2            # doors, spots and things are there, then the infected
const DONE := 1000000

static var library

var problems: Array = []    # what of a place can't be used here, for whoever builds one
var times := {}             # what was done -> [how often, longest in microseconds], for tests

var file := {}              # the land as its file has it, which a friend knows, too

var _list := {}             # place -> its entry
var _rects := {}            # place -> Rect2 in the land
var _own := {}              # the scene's own lists, without any place
var _made := {}             # place -> {"scene", "ground"}: whoever is there, in numbers of the land
var _jobs := {}             # place -> [task, what it gives]
var _cars                   # rules/traffic.gd, whose `in_the_way` works out for each place what is in a car's way



## A land's scene as its file has it. The one in play grows by the cities' blocks, and host and friends number their words by
## it (together/wire.gd), so both have to go by the same.
static func as_written(lib, scene: Dictionary) -> Dictionary:
	var file: String = "data/scenes/%s" % scene.get("id", "")
	if not scene.has("land") or not FileAccess.file_exists(lib.folder.path_join(file + ".json")):
		return scene
	return lib.json(file)


func setup(w) -> void:
	file = w.scene
	w.scene = w.scene.duplicate()
	for n in LISTS:
		_own[n] = w.scene.get(n, [])
	_own.places = w.scene.get("places", {})
	_cars = w.lib.of("rules/traffic")
	_own.stands = _cars.in_the_way(w.scene)
	w.s.places = {}
	_spread(w)
	for e in w.scene.land.places:
		_list[e.id] = e
		_rects[e.id] = _rect_of(e)
		w.s.places[e.id] = {"is": "asleep", "n": 0}
	for a in _rects:
		for b in _rects:
			if a < b and _rects[a].grow(4.0).intersects(_rects[b]):
				# the blocks of a city touch each other, everything else keeps its distance
				if _list[a].has("city") and _list[b].has("city") and not _rects[a].grow(-0.01).intersects(_rects[b].grow(-0.01)):
					continue
				problems.append("%s and %s lie on each other" % [a, b])
	_guests(w)
	for id in _list:
		if _far(w, id) < _wake(id):
			_begin(w, id)
	_all_at_once(w)


## From how far away a place wakes. In a city nobody sees far, so its blocks say less than usual.
func _wake(id: String) -> float:
	return float(_list[id].get("wake", WAKE))


func _sleep(id: String) -> float:
	return _wake(id) * SLEEP / WAKE


## "cities" in the land: all blocks of data/land/<name>.json become places.
func _spread(w) -> void:
	if not w.scene.land.has("cities"):
		return
	w.scene.land = w.scene.land.duplicate()
	w.scene.land.places = w.scene.land.places.duplicate()
	for c in w.scene.land.cities:
		w.lib.json_kept("data/plans")		# read here once, because other cores will ask at the same time
		w.lib.json_kept("data/finds")
		var town: Dictionary = w.lib.json_kept("data/land/" + c.id)
		var only := Rect2(c.only[0], c.only[1], c.only[2], c.only[3]) if c.has("only") else Rect2()
		for b in town.blocks:
			var r := Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3])
			if c.has("only") and not only.has_point(r.get_center()):
				continue
			w.scene.land.places.append({"id": b.id, "city": c.id, "origin": c.get("origin", [0, 0]), "size": [r.position.x, r.position.y, r.end.x, r.end.y], "wake": float(c.get("wake", 110.0))})


## Nobody may go while another core still works for them.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for job in _jobs.values():
			WorkerThreadPool.wait_for_task_completion(job[0])


## The files that whoever has this scene has, too, so that their words needn't travel (together/wire.gd).
static func files(lib, scene: Dictionary) -> Array:
	var out := [scene, lib.json("data/scenes/%s.words" % scene.get("id", ""))]
	var seen := {}
	for e in scene.get("land", {}).get("places", []):
		var one := str(e.scene).validate_filename()
		if not seen.has(one):
			seen[one] = true
			out.append_array([lib.json("data/scenes/" + one), lib.json("data/scenes/%s.words" % one)])
	return out


func _rect_of(e: Dictionary) -> Rect2:
	var a := point([e.size[0], e.size[1]], e)
	var b := point([e.size[2], e.size[3]], e)
	return Rect2(a, Vector2.ZERO).expand(b)


## The people of a place who belong to the whole land, such as a crew that comes along.
func _guests(w) -> void:
	for e in _list.values():
		if not e.get("crew", false):
			continue
		var c = _scene_of(w.lib, e).get("crew")
		if c == null or w.scene.has("crew"):
			problems.append("%s: only one place of a land may have a crew" % e.id)
			continue
		for n in ["posts", "ice", "deck"]:
			if c.has(n):
				problems.append("%s: a crew's %s don't work in a land yet" % [e.id, n])
		w.scene.crew = c


# ---------------------------------------------------------------- near and far

## Metres from the nearest player to the place or to one of its own who strayed. INF if nobody is there.
func _far(w, id: String) -> float:
	var r: Rect2 = _rects[id]
	var strays: Array = w.s.places[id].get("strays", []).map(func(one): return w.s.places[id].infected[one].at) if w.s.places[id].is == "asleep" else []
	var least := INF
	for h in w.s.heroes.values():
		least = minf(least, h.at.distance_to(h.at.clamp(r.position, r.end)))
		for at in strays:
			least = minf(least, h.at.distance_to(at))
	return least


func tick(w) -> void:
	if (w.turn + 3) % LOOK == 0:
		for id in _list:
			var p: Dictionary = w.s.places[id]
			if p.is == "asleep":
				if _far(w, id) < _wake(id):
					_begin(w, id)
			elif p.is == "awake":
				if not w.s.course.has(id + ".entered") and w.s.heroes.values().any(func(h): return _rects[id].has_point(h.at)):
					w.s.course[id + ".entered"] = w.s.clock
				if _far(w, id) > _sleep(id):
					_note("sleep", _put_to_sleep.bind(w, id))
					return
		if (w.turn + 3) % (LOOK * 8) == 0:
			_strays(w)
	for id in _list:
		var p: Dictionary = w.s.places[id]
		if p.is == "waking" and w.turn >= p.due:
			_note("wake %d" % mini(p.n, HANDS), _go_on.bind(w, id))
			return			# one thing in one tick


func _note(what: String, does: Callable) -> void:
	var from := Time.get_ticks_usec()
	does.call()
	var t: Array = times.get(what, [0, 0])
	times[what] = [t[0] + 1, maxi(t[1], Time.get_ticks_usec() - from)]


# ---------------------------------------------------------------- waking

func _begin(w, id: String) -> void:
	w.s.places[id].is = "waking"
	w.s.places[id].n = 0
	w.s.places[id].due = w.turn + READY
	_send(w, id)


func _send(w, id: String) -> void:
	if _jobs.has(id) or _made.has(id):
		return
	var out := {}
	_jobs[id] = [WorkerThreadPool.add_task(_make.bind(w.lib, _list[id], w.body if w.body.has_method("make_ready") else null, out)), out]


## On another core: reads the file, turns its numbers into those of the land and makes the ground.
func _make(lib, e: Dictionary, body, out: Dictionary) -> void:
	var from := Time.get_ticks_usec()
	out.scene = _scene_of(lib, e)
	out.stands = _cars.in_the_way(out.scene)
	out.words = lib.json("data/scenes/%s.words" % e.scene) if e.get("scene") is String else {}
	out.ground = body.make_ready(out.scene) if body != null else null
	out.took = Time.get_ticks_usec() - from


func _fetch(w, id: String) -> void:
	if _made.has(id):
		return
	_send(w, id)
	_note("waited", func(): WorkerThreadPool.wait_for_task_completion(_jobs[id][0]))
	_made[id] = _jobs[id][1]
	_jobs.erase(id)
	times["on another core"] = [times.get("on another core", [0, 0])[0] + 1, maxi(times.get("on another core", [0, 0])[1], _made[id].took)]
	_learn(w, _made[id].words)


## What is said in a place stays known: somebody may still say it when it sleeps.
func _learn(w, words: Dictionary) -> void:
	for part in words:
		if words[part] is Dictionary:
			if not w.words.has(part):
				w.words[part] = {}
			w.words[part].merge(words[part])


## One step of waking. Which one stands in `n`, so a save in the middle of it goes on there.
func _go_on(w, id: String) -> void:
	var p: Dictionary = w.s.places[id]
	if p.n < HEAD:
		_fetch(w, id)
		p.n = HEAD
		_mount(w, id)
		_merge(w)
	elif p.n < HANDS:
		p.n = HANDS
		_lay_out(w, id)
	else:
		var all: Array = _made[id].scene.get("infected", [])
		var from: int = p.n - HANDS
		for i in all.slice(from, from + EACH):
			_put(w, id, i)
		p.n += EACH
		if from + EACH < all.size():
			return
		for one in p.get("full", {}):
			_put_whole(w, p.full[one])
		if p.has("left"):
			for entry in w.s.course:		# time stood still here
				if entry.begins_with(id + ".") and w.s.course[entry] is float:
					w.s.course[entry] += w.s.clock - p.left
		w.s.places[id] = {"is": "awake", "n": DONE}
		_merge(w)


## The ground, and whatever the body builds.
func _mount(w, id: String) -> void:
	if w.body.has_method("wake"):
		w.body.wake(id, _made[id].ground)
		w.insides.clear()
		_made[id].ground = null


func _lay_out(w, id: String) -> void:
	var p: Dictionary = w.s.places[id]
	var scene: Dictionary = _made[id].scene
	for e in scene.get("doors", []):
		if _is_new(w.s.doors, e.id, id):
			var d: Dictionary = _changed(w, w.doors.fresh(w, e), p.get("doors", {}).get(e.id))
			w.s.doors[e.id] = d
			w.body.door(e.id, d.open)
	for e in scene.get("spots", []):
		if _is_new(w.s.spots, e.id, id):
			w.s.spots[e.id] = _changed(w, w.things.fresh(w, e), p.get("spots", {}).get(e.id))
	if p.get("known", false):
		w.s.things.merge(p.get("things", {}))
		w.s.boots.merge(p.get("boots", {}))
		w.s.lit.merge(p.get("lit", {}))
	else:
		for t in scene.get("things", []):
			w.things.lay(w, t.thing, int(t.get("count", 1)), w.from_plain(t.at))
		for x in scene.get("props", []):
			var house: String = w.body.is_inside(w.from_plain(x.at)) if x.get("light", false) else ""
			if house != "":
				w.s.lit[house] = true
	for list in [w.s.heroes, w.s.get("away", {})]:
		for h in list.values():
			var knew = p.get("knew", {}).get(h.id)
			if knew is Dictionary:
				for part in ["spots", "doors", "things"]:
					if knew.get(part) is Dictionary:
						h[part].merge(knew[part])


func _is_new(all: Dictionary, one: String, id: String) -> bool:
	if all.has(one):
		problems.append("%s: something else is called %s, too" % [id, one])
		return false
	return true


## A fresh one with what a record says about it. Whatever is of another kind there is left out.
func _changed(w, now: Dictionary, by) -> Dictionary:
	if by is Dictionary:
		for k in by:
			if now.has(k) and (typeof(now[k]) == typeof(by[k]) or now[k] is int and by[k] is float or now[k] is float and by[k] is int):
				if k != "holds" or by[k] is Array and by[k].all(func(t): return t is Dictionary and (t.is_empty() or w.things_data.has(t.get("thing")) or w.weapons.has(t.get("thing")))):
					now[k] = by[k].duplicate(true) if by[k] is Array or by[k] is Dictionary else by[k]
	return now


func _put(w, id: String, e: Dictionary) -> void:
	var p: Dictionary = w.s.places[id]
	if w.s.infected.has(e.id) or int(e.get("players", 1)) > w.players.size() or e.id in p.get("gone", []) or p.get("full", {}).has(e.id):
		return
	var by = p.get("infected", {}).get(e.id)
	if not by is Dictionary:
		w.infected.add(w, e)
		return
	var now := e.duplicate()
	var state: String = by.get("state", "lying" if e.get("lying", false) else "idle")
	now.merge({"at": by.get("at", e.at), "facing": by.get("facing", e.get("facing", 0.0)), "dead": state == "dead" or e.get("dead", false), "lying": state == "lying"}, true)
	if by.has("sits"):
		now.look = e.get("look", {}).merged({"sits": by.sits}, true)
	var i: Dictionary = w.infected.add(w, now)
	for k in ["health", "doubt", "home", "home_facing", "sits"]:
		if by.has(k) and typeof(by[k]) == typeof(i[k]):
			i[k] = by[k]


## Somebody of whom everything was kept.
func _put_whole(w, i: Dictionary) -> void:
	if w.s.infected.has(i.id):
		return
	w.s.infected[i.id] = i.duplicate(true)
	i = w.s.infected[i.id]
	w.snow.begin(w, i.id, i.at, 1.0)
	w.body.put(i.id, "infected", i.at, i.facing, i.look)
	w._acts.erase(i.id)
	w.act(i.id, "fall" if i.state == "dead" or w.kinds[i.kind].has("mind") else "lie" if i.state == "lying" else ("sit" if i.sits else "stand"))


## At the beginning and after a save nobody watches yet.
func _all_at_once(w) -> void:
	for id in _list:
		while w.s.places[id].is == "waking":
			_go_on(w, id)
			if w.s.places[id].is == "awake" and w.s.heroes.values().any(func(h): return _rects[id].has_point(h.at)) and not w.s.course.has(id + ".entered"):
				w.s.course[id + ".entered"] = w.s.clock


# ---------------------------------------------------------------- falling asleep

## Everything of the place goes, apart from what is different from its file.
func _put_to_sleep(w, id: String) -> void:
	var scene: Dictionary = _made[id].scene
	var r: Rect2 = _rects[id].grow(4.0)
	var p := {"is": "asleep", "n": 0, "known": true, "left": w.s.clock, "doors": {}, "spots": {}, "things": {}, "boots": {}, "lit": {}, "infected": {}, "full": {}, "gone": [], "strays": [], "knew": {}}
	w.s.places[id] = p
	for e in scene.get("infected", []):
		if int(e.get("players", 1)) <= w.players.size():
			if not w.s.infected.has(e.id):
				p.gone.append(e.id)
			elif _is_near(w, w.s.infected[e.id].at):
				p.gone.append(e.id)			# goes on without the place, see _strays
			else:
				_keep(w, id, e)
	for i in w.s.infected.values():
		if r.has_point(i.at) and not _is_near(w, i.at) and not w.guests.any(func(g): return g.has_method("settle") and g.settle(i.id)):
			_keep_whole(w, p, i)
	for h in w.s.heroes.values() + w.s.get("away", {}).values():
		var knew := {}
		for part in ["spots", "doors", "things"]:
			knew[part] = {}
			for one in h[part].keys():
				if part == "things" and h.things[one].at is Vector2 and r.has_point(h.things[one].at) or part != "things" and _has(scene, part, one):
					knew[part][one] = h[part][one]
					h[part].erase(one)
		if knew.values().any(func(x): return not x.is_empty()):
			p.knew[h.id] = knew
	for e in scene.get("doors", []):
		_differs(p.doors, e.id, w.doors.fresh(w, e), w.s.doors.get(e.id))
		w.s.doors.erase(e.id)
	for e in scene.get("spots", []):
		_differs(p.spots, e.id, w.things.fresh(w, e), w.s.spots.get(e.id))
		w.s.spots.erase(e.id)
		if w.s.boots.has(e.id):
			p.boots[e.id] = w.s.boots[e.id]
			w.s.boots.erase(e.id)
	for one in w.s.things.keys():
		if r.has_point(w.s.things[one].at):
			p.things[one] = w.s.things[one]
			w.s.things.erase(one)
			if w.s.boots.has(one):
				p.boots[one] = w.s.boots[one]
				w.s.boots.erase(one)
	for b in scene.get("buildings", []):
		if w.s.lit.has(b.id):
			p.lit[b.id] = w.s.lit[b.id]
			w.s.lit.erase(b.id)
	for part in ["doors", "spots", "things", "boots", "lit", "infected", "full", "gone", "strays", "knew"]:
		if p[part].is_empty():
			p.erase(part)
	_unmount(w, id)
	_merge(w)


func _has(scene: Dictionary, part: String, one: String) -> bool:
	return scene.get(part, []).any(func(e): return e.id == one)


func _is_near(w, at: Vector2) -> bool:
	return w.s.heroes.values().any(func(h): return h.at.distance_squared_to(at) < WAKE * WAKE)


static func _differs(into: Dictionary, one: String, fresh: Dictionary, now) -> void:
	if now == null:
		return
	var out := {}
	for k in now:
		if not k in PASSES and (not fresh.has(k) or fresh[k] != now[k]):
			out[k] = now[k]
	if not out.is_empty():
		into[one] = out


## Nobody hunts in a place where nobody is: whoever was awake stands where the trail went cold.
func _calm(i: Dictionary) -> void:
	if i.state in ["come", "hunt", "grab", "linger", "beat", "rising"]:
		i.state = "idle"
		i.home = i.at
		i.home_facing = i.facing
		i.target = ""


func _keep(w, id: String, e: Dictionary) -> void:
	var p: Dictionary = w.s.places[id]
	var i: Dictionary = w.s.infected[e.id]
	if w.kinds[i.kind].has("mind"):
		_keep_whole(w, p, i)
		return
	_calm(i)
	var at: Vector2 = w.from_plain(e.at)
	var file := {"state": "dead" if e.get("dead", false) else "lying" if e.get("lying", false) else "idle", "at": at, "facing": float(e.get("facing", 0.0)), "health": float(w.kinds[i.kind].health),
		"doubt": e.get("dead", false), "home": at, "home_facing": float(e.get("facing", 0.0)), "sits": e.get("look", {}).get("sits", false)}
	if e.get("dead", false):
		file.health = 0.0
	var out := {}
	for k in KEPT:
		if i[k] != file[k]:
			out[k] = i[k]
	if not out.is_empty():
		p.infected[i.id] = out
		if out.has("at") and not _rects[id].has_point(i.at):
			p.strays.append(i.id)
	_take(w, i.id)


func _keep_whole(w, p: Dictionary, i: Dictionary) -> void:
	_calm(i)
	p.full[i.id] = i
	_take(w, i.id)


func _take(w, one: String) -> void:
	w.body.take(one)
	w.s.infected.erase(one)
	w._acts.erase(one)
	for h in w.s.heroes.values():
		h.seen.erase(one)


## Whoever followed somebody out of a place and was left behind belongs to it again: found there where they stopped.
func _strays(w) -> void:
	var homes := {}			# who is away from a place that sleeps -> that place. A crowd has none, and there are hundreds of them
	var near := []
	var waking := false
	for id in _list:
		var q: Dictionary = w.s.places[id]
		if q.is == "asleep":
			for one in q.get("gone", []):
				homes[one] = id
		else:
			near.append(_rects[id])
			waking = waking or q.is == "waking"
	if homes.is_empty() or waking:
		return
	for i in w.s.infected.values():
		if not homes.has(i.id) or _is_near(w, i.at) or near.any(func(r): return r.has_point(i.at)):
			continue
		var home: String = homes[i.id]
		var p: Dictionary = w.s.places[home]
		p.gone.erase(i.id)
		for part in ["full", "infected"]:
			if not p.has(part):
				p[part] = {}
		if not p.has("strays"):
			p.strays = []
		_calm(i)
		var at: Vector2 = i.at
		if w.kinds[i.kind].has("mind"):
			_keep_whole(w, p, i)
			continue
		var out := {}
		for k in KEPT:
			out[k] = i[k]
		p.infected[i.id] = out
		if not _rects[home].has_point(at):
			p.strays.append(i.id)
		_take(w, i.id)


func _unmount(w, id: String) -> void:
	if w.body.has_method("sleep"):
		w.body.sleep(id)
		w.insides.clear()
	_made.erase(id)


# ---------------------------------------------------------------- the scene that everybody asks

## `w.scene` with all places that are there. The same order whoever woke first.
func _merge(w) -> void:
	_merged(w, w.s.places, w.scene)
	_tell_cars(w, w.s.places)


func _tell_cars(w, places: Dictionary) -> void:
	for g in w.guests:
		if g.get("KIND") == "town":
			g.traffic.land(w.scene, [_own.stands] + _list.keys().filter(func(id): return places[id].n >= HEAD).map(func(id): return _made[id].stands))


func _merged(_w, places: Dictionary, into: Dictionary) -> void:
	for n in LISTS:
		var all: Array = _own[n].duplicate()
		for id in _list:
			if places[id].n >= (DONE if n == "course" else HEAD):
				all.append_array(_made[id].scene.get(n, []))
		into[n] = all
	into.places = _own.places.duplicate()
	for id in _list:
		if places[id].n >= HEAD:
			into.places.merge(_made[id].scene.get("places", {}))


## Those that are there become those of this state, at once: after everybody fell, and for a save.
func settle(w, s: Dictionary) -> void:
	for id in _list:
		var here: bool = s.places[id].n >= HEAD
		if here:
			_fetch(w, id)
		if _is_there(w, id) and not here:
			_unmount(w, id)
	for id in _list:
		if s.places[id].n >= HEAD and not _is_there(w, id):
			_mount(w, id)
		elif s.places[id].is == "waking" and s.places[id].n < HEAD:
			_send(w, id)
	_merged(w, s.places, w.scene)
	_tell_cars(w, s.places)


## Whether the body has it. What was only read for a look at a save has its ground still with us.
func _is_there(_w, id: String) -> bool:
	return _made.has(id) and _made[id].ground == null


# ---------------------------------------------------------------- a save

## Looks through a saved state with `check` (rules/keeping.gd) as if the places that were awake then were awake now.
func whole(w, from: Dictionary, pattern: Dictionary, check: Callable):
	if not _are_sane(w, from.get("places")):
		return null
	var real: Array = [w.scene, w.s.spots, w.s.doors]
	var p := pattern.duplicate(true)
	p.spots = {}
	p.doors = {}
	for id in _list:
		if from.places[id].n >= HEAD:
			_fetch(w, id)
		elif from.places[id].has("known") and _list[id].get("scene") is String:
			_learn(w, w.lib.json("data/scenes/%s.words" % _list[id].scene))
		if from.places[id].n >= HANDS:
			for e in _made[id].scene.get("spots", []):
				p.spots[e.id] = w.things.fresh(w, e)
			for e in _made[id].scene.get("doors", []):
				p.doors[e.id] = w.doors.fresh(w, e)
	w.scene = w.scene.duplicate()
	_merged(w, from.places, w.scene)
	w.s.spots = p.spots
	w.s.doors = p.doors
	var out = check.call(w, from, p)
	w.scene = real[0]
	w.s.spots = real[1]
	w.s.doors = real[2]
	return out


func _are_sane(w, all) -> bool:
	if not all is Dictionary or all.keys() != _list.keys() or not library.of("rules/shape").sane(all):
		return false
	var keeping = library.of("rules/keeping")
	for p in all.values():
		if not p is Dictionary or not p.get("is") in ["asleep", "waking", "awake"] or not p.get("n") is int or p.n < 0 or (p.is == "awake") != (p.n >= DONE) or p.is == "asleep" and p.n != 0 or p.is == "waking" and not p.get("due") is int:
			return false
		for part in ["doors", "spots", "things", "boots", "lit", "infected", "full", "knew"]:
			if not p.get(part, {}) is Dictionary or p.get(part, {}).size() > 2000 or not p.get(part, {}).keys().all(func(k): return k is String):
				return false
		for part in ["gone", "strays"]:
			if not p.get(part, []) is Array:
				return false
		if p.has("left") and not p.left is float:
			return false
		if not p.get("strays", []).all(func(one): return p.get("infected", {}).has(one)):
			return false
		for i in p.get("infected", {}).values():
			if not i is Dictionary or i.has("at") and not i.at is Vector2 or i.has("facing") and not i.facing is float or i.has("state") and not i.state in ["idle", "lying", "dead"] or i.has("sits") and not i.sits is bool:
				return false
			if p.has("strays") and p.strays.any(func(one): return not p.infected[one].has("at")):
				return false
		var like: Dictionary = keeping.somebody(w) if p.has("full") else {}
		for one in p.get("full", {}):
			var i = p.full[one]
			if not i is Dictionary or library.of("rules/shape").wrong(i, like) != "" or i.id != one or not w.kinds.has(i.kind) or not i.state in ["idle", "lying", "dead"]:
				return false
		for t in p.get("things", {}).values():
			if not t is Dictionary or not keeping.is_thing(w, t) or not t.get("at") is Vector2:
				return false
		if p.has("boots") and not w.boots.is_sane(w, p.boots, keeping.is_thing):
			return false
		if not p.get("lit", {}).values().all(func(x): return x is bool):
			return false
		for knew in p.get("knew", {}).values():
			if not knew is Dictionary or not knew.values().all(func(x): return x is Dictionary) or not knew.get("things", {}).values().all(func(t): return t is Dictionary and keeping.is_thing(w, t) and t.get("at") is Vector2) or not knew.get("doors", {}).values().all(func(x): return x is Dictionary):
				return false
	return true


# ---------------------------------------------------------------- from a place's own numbers to those of the land

static func point(a, e: Dictionary) -> Vector2:
	var p := Vector2(a[0], a[1])
	for k in posmod(int(e.get("turn", 0)), 4):
		p = Vector2(-p.y, p.x)
	return p + Vector2(e.origin[0], e.origin[1])


static func _plain(a, e: Dictionary) -> Array:
	var p := point(a, e)
	return [p.x, p.y]


static func _rect(a: Array, e: Dictionary) -> Array:
	var r := Rect2(point([a[0], a[1]], e), Vector2.ZERO).expand(point([a[0] + a[2], a[1] + a[3]], e))
	return [r.position.x, r.position.y, r.size.x, r.size.y]


## The scene of a place as the land has it. `scene` in its entry is a name, or for tries the scene itself.
static func _scene_of(lib, e: Dictionary) -> Dictionary:
	var s: Dictionary
	if e.has("city"):
		var r := Rect2(e.size[0], e.size[1], e.size[2] - e.size[0], e.size[3] - e.size[1])
		s = lib.of("rules/plots").cut(lib, lib.json_kept("data/land/" + e.city), r, {})
		s.touches = true
	else:
		s = lib.json("data/scenes/" + e.scene) if e.scene is String else e.scene.duplicate(true)
	if s.is_empty():
		s = {"size": e.size}
	if e.has("gates") or e.has("doors"):
		_open_up(s, e)
	if e.get("as", "") != "":
		_rename(s, e["as"])
	var turn: float = posmod(int(e.get("turn", 0)), 4) * PI / 2.0
	s.size = e.size
	var r := _rect([s.size[0], s.size[1], s.size[2] - s.size[0], s.size[3] - s.size[1]], e)
	s.size = [r[0], r[1], r[0] + r[2], r[1] + r[3]]
	for n in ["walls", "windows", "doors"]:
		for x in s.get(n, []):
			x.from = _plain(x.from, e)
			x.to = _plain(x.to, e)
	for n in ["props", "spots", "infected", "things", "lights"]:
		for x in s.get(n, []):
			x.at = _plain(x.at, e)
			if n == "infected":
				x.facing = float(x.get("facing", 0.0)) + turn
			elif n == "props":
				x.turn = float(x.get("turn", 0.0)) + turn
	for n in ["buildings", "ground"]:
		for x in s.get(n, []):
			if x.has("rect"):
				x.rect = _rect(x.rect, e)
			if x.get("rooms") is Array:
				for room in x.rooms:
					if room is Dictionary and room.has("rect"):
						room.rect = _rect(room.rect, e)
	for x in s.get("places", {}).values():
		if x.has("rect"):
			x.rect = _rect(x.rect, e)
		if x.has("at"):
			x.at = _plain(x.at, e)
	for x in s.get("course", []):
		if x.when.has("start"):
			x.when.erase("start")
			x.when.after = 0.0
		if not x.when.has("after") and ["armed", "has", "level"].any(func(k): return x.when.has(k)):
			x.when.after = 0.0			# what players bring along doesn't count before they are here
		if x.when.has("after"):
			x.when.from = e.id + "." + str(x.when.get("from", "entered"))
		x.id = e.id + "." + x.id
		_do(x.do, e)
	if s.has("crew"):
		for n in s.crew.get("points", {}):
			s.crew.points[n] = _plain(s.crew.points[n], e)
		for x in s.crew.get("folk", {}).values():
			x.at = _plain(x.at, e)
			x.facing = float(x.get("facing", 0.0)) + turn
	return s


## A scene that is closed all around on its own has ways in and out on a land: `doors` changes what it says about its own
## (null takes a word away), `gates` are new ones in its walls, in its own numbers.
static func _open_up(s: Dictionary, e: Dictionary) -> void:
	for d in s.get("doors", []):
		var other: Dictionary = e.get("doors", {}).get(d.id, {})
		for k in other:
			if other[k] == null:
				d.erase(k)
			else:
				d[k] = other[k]
	for g in e.get("gates", []):
		s.doors = s.get("doors", []) + [g.duplicate(true)]
		var a := Vector2(g.from[0], g.from[1])
		var b := Vector2(g.to[0], g.to[1])
		var walls := []
		for x in s.get("walls", []):
			var from := Vector2(x.from[0], x.from[1])
			var to := Vector2(x.to[0], x.to[1])
			var along := (to - from).normalized()
			var on := func(p: Vector2) -> bool: return Geometry2D.get_closest_point_to_segment(p, from, to).distance_to(p) < 0.05
			if not on.call(a) or not on.call(b):
				walls.append(x)
				continue
			var near := minf((a - from).dot(along), (b - from).dot(along))
			var far := maxf((a - from).dot(along), (b - from).dot(along))
			for part in [[0.0, near], [far, from.distance_to(to)]]:
				if part[1] - part[0] > 0.05:
					var rest: Dictionary = x.duplicate(true)
					rest.from = [from.x + along.x * part[0], from.y + along.y * part[0]]
					rest.to = [from.x + along.x * part[1], from.y + along.y * part[1]]
					walls.append(rest)
		s.walls = walls


static func _do(all: Array, e: Dictionary) -> void:
	for d in all:
		for k in d.keys():
			var v = d[k]
			match k:
				"at", "to":
					if v is Array and v.size() == 2 and not v[0] is Array:
						d[k] = _plain(v, e)
				"by":
					d[k] = v.map(func(p): return _plain(p, e))
				"noise", "sound":
					var p := point([v[1], v[2]], e)
					d[k] = [v[0], p.x, p.y] + v.slice(3)
				"near":
					d[k] = _plain(v, e) + v.slice(2)
				"end":
					d.erase("end")
					d.flag = e.id + ".over"
				"do", "answers":
					if v is Array:
						_do(v, e)


## All that has an id gets another one, and whoever names it names that.
static func _rename(s: Dictionary, front: String) -> void:
	var ids := {}
	for n in ["props", "spots", "doors", "infected", "lights", "buildings"]:
		for x in s.get(n, []):
			if x.has("id"):
				ids[x.id] = true
				x.id = front + x.id
	for x in s.get("windows", []):
		if x.has("building"):
			x.building = front + x.building
	var named := {}
	for n in s.get("places", {}):
		named[front + n] = s.places[n]
		ids[n] = true
	s.places = named
	for x in s.get("course", []):
		x.when = _renamed(x.when, ids, front)
		x.do = _renamed(x.do, ids, front)


static func _renamed(v, ids: Dictionary, front: String):
	if v is String:
		return front + v if ids.has(v) else v
	if v is Array:
		return v.map(func(x): return _renamed(x, ids, front))
	if v is Dictionary:
		for k in v:
			if not k in ["talk", "goal", "goal_done", "goal_gone", "goal_says", "talk_over", "flag", "has", "text", "label", "from", "kind", "tide"]:
				v[k] = _renamed(v[k], ids, front)
	return v
