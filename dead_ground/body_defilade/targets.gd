extends RefCounted
## What the game's own soldiers aim at. A soldier of the other side is put, unseen, where one of our
## infected stands, and whatever he takes is handed on. There are only as many as may be needed at once: they go to those infected
## that somebody knows of and that are nearest to a gun. Their own thinking, walking and looks are switched off, so each costs little.

const TOUGH := 100000.0
const EVERY := 0.2           # seconds between two looks at who needs one
const REACH := 75.0          # metres from the nearest gun
const LOOKS := 3             # of the nearest, how many are looked at for a wall in between
const KEEPS := 8.0           # metres somebody else has to be nearer to take it over

var body
var names
var numbers := {"there": 0, "used": 0, "waited": 0}      # waited: infected in reach for whom there was none at the last look

var hit := {}                # infected who took something since somebody asked

var _free := []              # soldiers
var _on := {}                # infected -> soldier
var _seen := {}              # infected -> metres, from the rules
var _had := {}               # soldier -> how he was
var _next := 0.0


func setup(body_, men: Array) -> void:
	body = body_
	names = body.names
	for s in men:
		_had[s] = {"hp": s.hp, "suspended": s.brain.suspended, "layer": s.collision_layer}
		s.brain.suspended = true
		s.halt()
		s.set_physics_process(false)
		s.set_process(false)
		s.brain.set_physics_process(false)
		s.hp = TOUGH
		s.grenades = 0
		s.rockets = 0
		if names.can("hiding"):
			names.script("ui/fog_of_war.gd")._show_man(s, false)
		else:
			s.visible = false
		_free.append(s)
		_rest(s)


func all() -> Array:
	return _had.keys()


## The nearest one that can be seen and hit from there, nearer than `most`, or null.
func nearest(from: Vector2, most: float):
	var near := []
	for id in _on:
		var m = body.men.get(id)
		if m != null and is_instance_valid(_on[id]):
			var far: float = from.distance_to(m.at)
			if far < minf(most, float(_seen.get(id, 0.0))):
				near.append([far, id])
	near.sort()
	for n in near.slice(0, LOOKS):
		if body.shot(from, body.men[n[1]].at):
			return _on[n[1]]
	return null


func show(seen: Dictionary) -> void:
	_seen = seen


## Who can be shot at right now: id -> their soldier.
func held() -> Dictionary:
	return _on


## `guns`: where those stand who shoot.
func tick(dt: float, guns: Array) -> void:
	_next -= dt
	if _next <= 0.0:
		_next = EVERY
		_share_out(guns)
	numbers.used = _on.size()
	numbers.there = _free.size() + _on.size()
	for id in _on.keys():
		var s = _on[id]
		if not is_instance_valid(s) or s.dead:
			_on.erase(id)
			if body.men.has(id):
				body.men[id].part.struck += TOUGH
				hit[id] = true
			continue
		if not body.men.has(id):
			_let_go(id)
			continue
		_put(s, body.men[id])
		if s.hp < TOUGH or s.downed:
			var m = body.men[id]
			m.part.struck += TOUGH - s.hp
			m.part.by = _who(s)
			hit[id] = true
			s.hp = TOUGH
			if s.downed:
				s.downed = false


func _share_out(guns: Array) -> void:
	var near := []
	for id in _seen:
		var m = body.men.get(id)
		if m == null or m.act in ["fall", "lie"]:
			continue
		var least := REACH
		for g in guns:
			least = minf(least, g.distance_to(m.at))
		if least < REACH:
			near.append([least - (KEEPS if _on.has(id) else 0.0), id])
	near.sort()
	var most := _free.size() + _on.size()
	numbers.waited = maxi(0, near.size() - most)
	var now := {}
	for n in near.slice(0, most):
		now[n[1]] = true
	for id in _on.keys():
		if not now.has(id):
			_let_go(id)
	for id in now:
		if not _on.has(id) and not _free.is_empty():
			var s = _free.pop_back()
			if is_instance_valid(s) and not s.dead:
				_on[id] = s
				s.collision_layer = _had[s].layer
				_forgets(s)


func _put(s, m) -> void:
	s.global_position = body.ground(m.at)
	var d := Vector2.from_angle(m.facing)
	s.rotation.y = atan2(-d.x, -d.y)
	s.suppression = 0.0
	s.concealed = true                       # from nowhere farther away than our own light allows
	s.spot_r = float(_seen.get(m.id, 0.0))
	s.fired_ms = names.script("core/sim_clock.gd").ms()      # so our own lamps decide, not the time of day
	s._cache_points()


func _let_go(id: String) -> void:
	var s = _on[id]
	_on.erase(id)
	if is_instance_valid(s) and not s.dead:
		_free.append(s)
		_rest(s)


## Whoever waits can't be seen, hit or walked into.
func _rest(s) -> void:
	s.concealed = true
	s.spot_r = 0.0
	s.fired_ms = -100000
	s.collision_layer = 0
	_forgets(s)


## He was somebody else a moment ago, so nobody may remember him from there.
func _forgets(s) -> void:
	var n: int = s.get_instance_id()
	for m in body.men.values():
		if "leads" in m and m.body_of() != null:
			m.forgets(n)


## Whoever hit him, as one of ours, or "".
func _who(s) -> String:
	var from: Vector2 = body.flat(s.brain._hurt_from)
	var best := ""
	var least := 4.0
	for m in body.men.values():
		if "leads" in m and m.at.distance_to(from) < least:
			least = m.at.distance_to(from)
			best = m.id
	return best


func let_go() -> void:
	for s in _had:
		if not is_instance_valid(s):
			continue
		s.set_physics_process(true)
		s.set_process(true)
		s.concealed = false
		s.collision_layer = _had[s].layer
		if is_instance_valid(s.brain):
			s.brain.set_physics_process(true)
			s.brain.suspended = _had[s].suspended
		if not s.dead:
			s.hp = _had[s].hp
	_free = []
	_on = {}
	_had = {}
