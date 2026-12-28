extends RefCounted
## The body in a battle of Defilade: answers what docs/BODY.md, "Body", asks, with the game's own soldiers, ways and
## houses. The rules can't tell it from the Yard's ground.
## The rules' places are places on the map less `offset`, so that a scene can be put anywhere.

const EYES := 1.55           # metres, somebody who stands
const MUZZLE := 1.3
const FINDS := 5             # new ways in one tick at most
const KEEP := 1.0            # seconds an answer about a way is good for
const WALLS := 1             # the layer of everything that doesn't move

var lib
var names
var game
var offset := Vector2.ZERO
var men := {}                # id -> man.gd
var doors := {}              # id -> {"from", "to", "open", "game": a door of the game or null}
var houses := []             # [id, Rect2]
var short := []              # ids for which there was no soldier

var _free := {"hero": {}, "infected": []}
var _fallen := {}            # id -> man.gd of somebody dead, because a scene that begins again puts them back
var _corpses := []           # all of them
var _put := {}               # what somebody was put here with
var _alone := {}             # heroes who have their own squad already
var _waiting := []           # spare soldiers
var _others := {}            # ids without a soldier: things and the like
var from_save := false       # set by match.gd: a save is about to be read, so the dead are dead already
var _finds := 0
var _counted := []           # who lies, but not at this very moment: `count_who_lies`
var _answers := {}           # [a, b] -> [when, what], for `way` and `nearest`
var _now := 0.0


## heroes: {id: soldier}. infected: [soldiers], also the spare ones.
func setup(lib_, names_, game_, offset_: Vector2, heroes: Dictionary, infected: Array, scene: Dictionary) -> void:
	lib = lib_
	names = names_
	game = game_
	offset = offset_
	_free = {"hero": heroes.duplicate(), "infected": infected.duplicate()}
	for h in scene.get("buildings", []):
		houses.append([h.id, Rect2(h.rect[0], h.rect[1], h.rect[2], h.rect[3])])
	for d in scene.get("doors", []):
		doors[d.id] = {"from": _v(d.from), "to": _v(d.to), "open": d.get("open", false), "game": null}


# --- Places ------------------------------------------------------------------------------------

func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) - offset


func ground(p: Vector2, above := 0.0) -> Vector3:
	var at := Vector3(p.x + offset.x, 0.0, p.y + offset.y)
	at.y = names.script("world/terraces.gd").y_at(at) + above
	return at


# --- The contract ------------------------------------------------------------------------------

func put(id: String, kind: String, at: Vector2, facing_: float, look: Dictionary) -> void:
	if not kind in ["hero", "infected"]:
		_others[id] = {"at": at, "facing": facing_}
		return
	_put[id] = [kind, facing_, look]
	var m = _fallen.get(id)
	_fallen.erase(id)
	if m != null and m.body_of() != null and m.at.distance_to(at) < 2.0:
		men[id] = m              # they lie there still. If they shall live, `act` finds somebody else
		return
	_new(id, at)


func _new(id: String, at: Vector2) -> void:
	var kind: String = _put[id][0]
	var who = null
	var for_dead := false        # somebody alive lies there for a dead one whom the save left out
	if kind == "hero":
		who = _free.hero.get(id)
	elif from_save and _put[id][2].get("dead", false):
		who = _dead_at(at)
		for_dead = who == null
	if who == null and kind == "infected":
		while not _free.infected.is_empty() and who == null:
			var s = _free.infected.pop_front()
			if is_instance_valid(s) and not s.dead:
				who = s
	if who == null:
		short.append(id)
	var m = lib.of("body_defilade/man").new()
	men[id] = m
	m.for_dead = for_dead
	m.setup(self, id, kind, _put[id][2], who, lib.of("body_defilade/" + kind).new())
	m.show(kind == "hero")
	m.stand_at(at, _put[id][1])


## Who lies dead at this place since before the save, or null.
func _dead_at(at: Vector2) -> Variant:
	var alive: Array = everybody().filter(func(s) -> bool: return not s.dead)
	if alive.is_empty():
		return null
	var best = null
	for s in alive[0].get_parent().get_children():
		if not ("brain" in s and "downed" in s and "dead" in s) or not s.dead or men.values().any(func(m) -> bool: return m.soldier == s):
			continue
		if flat(s.global_position).distance_to(at) < 2.5 and (best == null or flat(s.global_position).distance_to(at) < flat(best.global_position).distance_to(at)):
			best = s
	return best


func take(id: String) -> void:
	_others.erase(id)
	var m = men.get(id)
	if m == null:
		return
	men.erase(id)
	var s = m.body_of()
	if s == null:
		return
	if s.dead:
		_fallen[id] = m
		_corpses.append(m)
		return
	m._get_up(s)              # nobody waits lying down, or the scenario counts him as lost
	m.give_back()
	if m.kind == "hero":
		_free.hero[id] = s
	else:
		m.show(false)
		_free.infected.append(s)


func where(id: String) -> Vector2:
	return men[id].at if men.has(id) else _others.get(id, {}).get("at", Vector2.ZERO)


func facing(id: String) -> float:
	return men[id].facing if men.has(id) else _others.get(id, {}).get("facing", 0.0)


func go(id: String, to: Vector2, speed: float) -> void:
	if men.has(id):
		men[id].go(to, speed)


func drive(_id: String, _points: Array, _speed: float) -> void:
	pass                     # no cars here yet


func stop(id: String) -> void:
	if men.has(id):
		men[id].stop()


func is_going(id: String) -> bool:
	return men.has(id) and men[id].going


func turn(id: String, angle: float, per_second: float) -> void:
	if men.has(id):
		men[id].turn(angle, per_second)


func act(id: String, movement: String, seconds: float) -> void:
	if not men.has(id):
		return
	if men[id] in _corpses and not movement in ["lie", "fall"]:
		_new(id, men[id].at)
	men[id].do(movement, seconds)


func acting(id: String) -> String:
	return men[id].act if men.has(id) else ""


func sees(a: Vector2, b: Vector2) -> bool:
	if a.distance_squared_to(b) < 0.04:
		return true
	if _door_between(a, b) != "" or _is_blocked(a, b, EYES):
		return false
	return not names.can("smoke") or not game.smoke_blocks(ground(a, EYES), ground(b, EYES))


func shot(a: Vector2, b: Vector2) -> bool:
	return a.distance_squared_to(b) < 0.04 or _door_between(a, b) == "" and not _is_blocked(a, b, MUZZLE)


func way(a: Vector2, b: Vector2) -> float:
	if clear(a, b):
		return a.distance_to(b)
	var way_ := _asked(a, b)
	if way_.later:
		return a.distance_to(b) * 1.4        # an honest guess, asked again a moment later
	if way_.path.is_empty() or way_.end.distance_to(b) > 1.2:
		return INF
	var far := 0.0
	var last := a
	for p in way_.path:
		far += last.distance_to(flat(p))
		last = flat(p)
	return far


func nearest(from: Vector2, to: Vector2) -> Vector2:
	if clear(from, to):
		return to
	var way_ := _asked(from, to)
	return from if way_.later or way_.path.is_empty() else way_.end


func door(id: String, open: bool) -> void:
	var d = doors.get(id)
	if d == null or d.open == open:
		return
	d.open = open
	_answers = {}
	if open and d.game != null and names.can("doors"):
		var all = names.script("world/village_doors.gd").current
		if is_instance_valid(all):
			d.leaf = _leaf_of(d, all)
			all.open(d.game, ground((d.from + d.to) / 2.0), false)
	for m in men.values():
		m.again()


## How the leaf of a door hangs now, as [picture of all leaves, which one, how], or null.
func _leaf_of(d: Dictionary, all) -> Variant:
	if not names.can("leaves"):
		return null
	var leaves = all.leaf_mmi.get(d.game.key)
	if not leaves is MultiMeshInstance3D or leaves.multimesh == null or d.game.row < 0 or d.game.row >= leaves.multimesh.instance_count:
		return null
	return [leaves, d.game.row, all._drawn(d.game)]


## Doors that opened where the player doesn't look are drawn shut until they know better. `known`: the doors of a view.
func show_doors(known: Dictionary, all_of_them := false) -> void:
	for id in doors:
		var d: Dictionary = doors[id]
		if d.get("leaf") == null:
			continue
		if all_of_them or known.get(id, {}).get("open", false) or known.get(id, {}).get("broken", false):
			d.leaf = null
			var all = names.script("world/village_doors.gd").current
			if is_instance_valid(all):
				all._put(d.game)


## In every picture, after the game has moved its own.
func keep_doors() -> void:
	for d in doors.values():
		var leaf = d.get("leaf")
		if leaf == null:
			continue
		if is_instance_valid(leaf[0]) and leaf[1] < leaf[0].multimesh.instance_count:
			leaf[0].multimesh.set_instance_transform(leaf[1], leaf[2])
		else:
			d.leaf = null


func is_inside(at: Vector2) -> String:
	for h in houses:
		if h[1].has_point(at):
			return h[0]
	return ""


func clear(a: Vector2, b: Vector2) -> bool:
	return _door_between(a, b) == "" and game.map.walk_clear(ground(a), ground(b))


func shove(id: String, by: Vector2) -> void:
	if men.has(id):
		men[id].shove(by)


func tick(dt: float) -> void:
	_lie_again()             # a save may be asked for in the middle of a step
	_now += dt
	_finds = 0
	for m in men.values():
		m.tick(dt)


# --- Further, for the stage --------------------------------------------------------------------

## Every step of the game's own clock.
func hold() -> void:
	for m in men.values():
		m.hold()


func frame(dt: float) -> void:
	for m in men.values():
		if m.body_of() != null:
			m.part.frame(m, dt)


## A new way: {"path", "end", "later"}. Cut where a shut door is in it.
func find(a: Vector2, b: Vector2) -> Dictionary:
	if clear(a, b):
		return {"path": PackedVector3Array([ground(a), ground(b)]), "end": b, "later": false}
	if _finds >= FINDS:
		return {"path": PackedVector3Array(), "end": a, "later": true}
	_finds += 1
	var path: PackedVector3Array = game.map.find_path(ground(a), ground(b))
	if path.is_empty() and game.map.last_path_deferred:
		return {"path": path, "end": a, "later": true}
	var out := PackedVector3Array()
	var last := a
	for p in path:
		var to := flat(p)
		var shut := _door_between(last, to)
		if shut != "":
			var d: Dictionary = doors[shut]
			var hit = Geometry2D.segment_intersects_segment(last, to, d.from, d.to)
			var stop_at: Vector2 = (hit if hit != null else to).move_toward(last, 0.7)
			out.append(ground(stop_at))
			last = stop_at
			break
		out.append(p)
		last = to
	return {"path": out, "end": last, "later": false}


## Whoever isn't needed yet waits out of sight until somebody has to be put here again.
func hide_spare() -> void:
	for s in _free.infected:
		if is_instance_valid(s):
			if is_instance_valid(s.brain):
				s.brain.suspended = true
			s.halt()
			if names.can("hiding"):
				names.script("ui/fog_of_war.gd")._show_man(s, false)
			_waiting.append(s)


## At the end: whoever still lies in wait, or lies there for a dead one, would count as lost on the closing screen.
func up_with_the_living() -> void:
	for m in men.values():
		var s = m.body_of()
		if m.kind == "infected" and s != null and s.downed and not s.dead and (m.act != "fall" or m.for_dead):
			m.for_dead = false
			m.act = "stand"
			m.show(false)
			m._get_up(s)


## Right before the Box notes how many there are, in the same moment: for it nobody who lies is there any more, and he would be gone
## after going on. So for this moment they count as on their feet.
func count_who_lies() -> void:
	for m in men.values():
		var s = m.body_of()
		if s != null and s.downed and not s.dead:
			s.downed = false
			_counted.append(s)
	_lie_again.call_deferred()


func _lie_again() -> void:
	for s in _counted:
		if is_instance_valid(s) and not s.dead:
			s.downed = true
	_counted = []


## The harm somebody took outside of our rules since the last call: {id: harm}.
func struck() -> Dictionary:
	var out := {}
	for id in men:
		if "struck" in men[id].part and men[id].part.struck > 0.0:
			out[id] = men[id].part.struck
			men[id].part.struck = 0.0
	return out


## Every soldier that is under our rules, also those who wait and those who are dead.
func everybody() -> Array:
	var out: Array = _waiting + _free.infected + _free.hero.values()
	for m in men.values() + _corpses:
		out.append(m.body_of())
	return out.filter(func(s) -> bool: return is_instance_valid(s))


## True the first time: whoever is put here again has his squad already.
func is_new(s) -> bool:
	var first: bool = not _alone.has(s)
	_alone[s] = true
	return first


## Everybody as they were before, on every way out.
func let_go() -> void:
	show_doors({}, true)
	for m in men.values() + _corpses:
		m.give_back()
	men = {}
	_corpses = []
	_fallen = {}
	for s in _waiting:
		if is_instance_valid(s):
			if is_instance_valid(s.brain):
				s.brain.suspended = false
			if names.can("hiding"):
				names.script("ui/fog_of_war.gd")._show_man(s, true)
	_waiting = []
	lib.of("body_defilade/infected").forget()


func _asked(a: Vector2, b: Vector2) -> Dictionary:
	var key := [Vector2i((a * 2.0).round()), Vector2i((b * 2.0).round())]
	var had = _answers.get(key)
	if had != null and _now - had[0] < KEEP:
		return had[1]
	if _answers.size() > 400:
		_answers = {}
	var got := find(a, b)
	if not got.later:
		_answers[key] = [_now, got]
	return got


## A shut door of ours between two places, or "".
func _door_between(a: Vector2, b: Vector2) -> String:
	for id in doors:
		var d: Dictionary = doors[id]
		if not d.open and Geometry2D.segment_intersects_segment(a, b, d.from, d.to) != null:
			return id
	return ""


func _is_blocked(a: Vector2, b: Vector2, high: float) -> bool:
	var ask := PhysicsRayQueryParameters3D.create(ground(a, high), ground(b, high), WALLS)
	ask.hit_from_inside = false
	return not game.get_world_3d().direct_space_state.intersect_ray(ask).is_empty()


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
