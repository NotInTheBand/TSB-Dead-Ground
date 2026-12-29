extends RefCounted
## One of our own people, or a car, inside of a battle: there is no soldier of the game below them, only a place that
## moves. The same names as in man.gd, so body.gd treats all of them alike, and `body_of` always gives null. How they
## walk is as in body_yard/ground.gd, but every way and every wall is asked of the game, through body.gd.
## What they look like is crowd.gd's part.

const PERSON := 0.62         # how close two standing people come to each other, as in body_yard/ground.gd
const FLAT := ["lie", "fall", "down", "crawl", "sit"]      # nobody bumps into these
const NEAR := 0.05
const ROUGHLY := 0.12        # of the way that is left, and of a long one
const ROUGHLY_FAR := 0.3
const LONG := 15.0           # metres
const SOON := 8.0            # metres: whoever is as near as that waits for nobody
const TURNS := 7.0           # radians a second, while walking
const TURNS_DEAD := 3.5      # the same for those who got up again: heavy, and to be read


## Stands where man.gd has hero.gd or infected.gd. There is nothing to do here, the picture does it.
class NoPart:
	func hand(_man, _weapon: String) -> void: pass
	func frame(_man, _dt: float) -> void: pass
	func dress(_man) -> void: pass                    # these three for a soldier of the game on a friend's computer
	func keep_dressed(_man, _dt: float) -> void: pass
	func undress(_man) -> void: pass


## With one of the game's soldiers unseen below him (targets.gd): what that one took, and from whom.
class Struck extends NoPart:
	var struck := 0.0
	var by := ""


static var _no_part := NoPart.new()

var id := ""
var kind := ""
var look := {}
var body                     # body.gd
var part = _no_part
var soldier = null
var number := -1             # as in far_man.gd: there is none
var at := Vector2.ZERO
var facing := 0.0
var goal := Vector2.INF
var going := false
var shown := false
var for_dead := false
var act := "stand"
var act_left := 0.0
var act_long := 0.0
var speed := 0.0
var wheels = null            # body_yard/wheels.gd, for a car
var sits_in := ""

var _path := PackedVector2Array()
var _step := 0
var _was_going := false      # there is a way that can be walked on
var _plan_due := false
var _aimed := Vector2.INF    # where the way leads that is walked now
var _stuck := 0.0
var _tries := 0
var _turning := false
var _turn_to := 0.0
var _turn_speed := 0.0
var _push := Vector2.ZERO


func setup(body_, id_: String, kind_: String, look_: Dictionary) -> void:
	body = body_
	id = id_
	kind = kind_
	look = look_.duplicate()
	if kind == "infected":
		part = Struck.new()
	if kind == "car":
		wheels = body.lib.of("body_yard/wheels").new()


func body_of():
	return null


func is_lying() -> bool:
	return act in ["lie", "fall", "down", "crawl"]


func is_solid() -> bool:
	return kind != "car" and sits_in == "" and act not in FLAT


func stand_at(where: Vector2, angle: float) -> void:
	at = where
	facing = angle
	going = false
	_was_going = false
	_turning = false
	_push = Vector2.ZERO
	if wheels != null:
		wheels.setup(where, angle, float(look.get("long", 4.0)))


func go(to: Vector2, fast: float) -> void:
	if wheels != null:
		return
	speed = fast
	if going and goal.distance_squared_to(to) < 0.04:
		return
	# Somebody who follows a person that walks gets a new way only now and then, and hundreds who hear one shot after the other don't
	# begin anew at each: far off, a few metres more or less change nothing. At the end of the way they look again.
	var far := at.distance_to(to)
	var little := going and _aimed.distance_to(to) < maxf(0.8, far * (ROUGHLY_FAR if far > LONG else ROUGHLY) if kind == "infected" else 0.0) and far > 4.0
	goal = to
	if little:
		return
	_turning = false
	_tries = 0
	_stuck = 0.0
	_was_going = _was_going and going
	going = true
	_plan_due = true


## Holds until the next `go` to another place, or `stop`.
func turn(angle: float, per_second: float) -> void:
	_turning = true
	_turn_to = angle
	_turn_speed = per_second


func stop() -> void:
	going = false
	_plan_due = false
	_was_going = false
	_turning = false
	goal = Vector2.INF
	if wheels != null:
		wheels.halt()


func drive(points: Array, fast: float) -> void:
	if wheels != null and not points.is_empty():
		wheels.drive(points, fast)
		going = wheels.is_going()


func pace(fast: float, hard: float) -> void:
	if wheels != null:
		wheels.pace(fast, hard)


func shove(by: Vector2) -> void:
	_push = (_push + by).limit_length(1.5)


## A door moved, so there may be another way.
func again() -> void:
	if going and wheels == null:
		_plan_due = true


func do(movement: String, seconds: float) -> void:
	act = movement
	act_left = seconds
	act_long = seconds


# --- Twenty times a second ---------------------------------------------------------------------

func tick(dt: float) -> void:
	act_left = maxf(0.0, act_left - dt)
	if wheels != null:
		wheels.tick(dt)
		going = wheels.is_going()
		at = wheels.at
		facing = wheels.facing
		return
	if sits_in != "":
		if body.men.has(sits_in):
			at = body.men[sits_in].at
			facing = body.men[sits_in].facing
		return
	if _push != Vector2.ZERO:
		var bit := _push.limit_length(0.12)
		_push -= bit
		if _push.length() < 0.01:
			_push = Vector2.ZERO
		if not slide(bit):
			_push = Vector2.ZERO
	if _turning:
		facing = _toward(facing, _turn_to, _turn_speed * dt)
		if not going and absf(angle_difference(facing, _turn_to)) < 0.01:
			_turning = false
	if going:
		_walk(dt)


func _walk(dt: float) -> void:
	if _plan_due:
		var way: Dictionary = body.find(at, goal, id if kind == "infected" and at.distance_to(goal) > SOON else "", kind == "infected" and _tries == 0)
		if way.later:
			if _step >= _path.size() or not _was_going:
				return
			_step_on(dt)             # goes on as before until it is its turn
			return
		_plan_due = false
		_was_going = true
		_aimed = goal
		_path = PackedVector2Array()
		for p in way.path:
			_path.append(body.flat(p))
		_step = 0
		while _step < _path.size() and at.distance_to(_path[_step]) < NEAR:
			_step += 1
		if _step >= _path.size():
			going = false
			return
		# as in body_yard/ground.gd: whoever is given a new way again and again isn't pulled back to its beginning each time
		for ahead in range(mini(_step + 6, _path.size() - 1) if kind != "person" else 0, _step, -1):
			if body.clear(at, _path[ahead]):
				_step = ahead
				break
	_step_on(dt)


func _step_on(dt: float) -> void:
	var left := speed * dt
	var before := at
	var far_enough := left
	while left > 0.0001:
		var to := _path[_step] - at
		var far := to.length()
		if far <= left:
			at = _path[_step]
			left -= far
			_step += 1
			if _step >= _path.size():
				going = false
				if goal.distance_to(at) > 0.5 and (_aimed.distance_to(goal) > 0.5 or body.clear(at, goal)):
					going = true         # it moved on meanwhile
					_plan_due = true
				return
			continue
		if not _turning:
			facing = _toward(facing, to.angle(), (TURNS_DEAD if kind == "infected" else TURNS) * dt)
			# the feet follow the shoulders, nobody dead walks sideways
			var off := absf(angle_difference(facing, to.angle())) if kind == "infected" else 0.0
			if off > 0.8:
				left *= clampf(1.5 - off, 0.1, 1.0)
				far_enough = left
		at += to / far * left
		left = 0.0
	if before.distance_to(at) < far_enough * 0.3:
		_stuck += dt
		if _stuck > 0.6:
			_stuck = 0.0
			_tries += 1
			_plan_due = _tries <= 3
			going = _plan_due
	else:
		_stuck = maxf(0.0, _stuck - dt)


## Moves by `d` unless something stands there. Whoever was pushed off his way goes on from where he is.
func slide(d: Vector2) -> bool:
	if not body.clear(at, at + d):
		return false
	at += d
	return true


func show(on: bool) -> void:
	shown = on


## For the names that others call on a soldier.
func hold() -> void:
	pass


func give_back() -> void:
	pass


func _toward(a: float, b: float, most: float) -> float:
	var d := angle_difference(a, b)
	return wrapf(a + clampf(d, -most, most), -PI, PI)


# --- All of them together ----------------------------------------------------------------------

## Whoever stands too near to somebody else makes room. `men`: everybody, soldiers included, who don't give way here.
## Of many, half of them make room each time, twice as much.
static func make_room(men: Dictionary, dt: float, turn := 0) -> void:
	var half: bool = men.size() > 60
	if half:
		dt *= 2.0
	var near := {}               # who stands in which square metre
	var ours := []
	for id_ in men:
		var m = men[id_]
		if m.body_of() == null and "wheels" in m:
			if not m.is_solid():
				continue
			turn += 1
			if not half or turn % 2 == 0:
				ours.append(m)
		elif m.is_lying():
			continue
		near.get_or_add(Vector2i(m.at.floor()), []).append(m)
	for m in ours:
		var c := Vector2i(m.at.floor())
		for x in 3:
			for z in 3:
				for o in near.get(c + Vector2i(x - 1, z - 1), []):
					if is_same(o, m):
						continue
					var d: Vector2 = m.at - o.at
					var far := d.length()
					if far >= PERSON:
						continue
					# two on the same spot: the ids say who goes which way, never chance
					var away := d / far if far > 0.01 else Vector2.from_angle(float(m.id.hash() % 628) / 100.0)
					var push := minf(PERSON - far, 3.0 * dt)
					# a little to the side, too, but those who got up again only if they walk right into somebody who isn't going
					# the same way, or a whole crowd turns like a wheel
					var on: Vector2 = m.heads()
					var beside := push * 0.5 if m.kind != "infected" and o.kind != "infected" or on.dot(away) < -0.7 and _heads_of(o).dot(on) < 0.5 else 0.0
					m.slide(away * push + away.orthogonal() * beside)


## Which way somebody wants to walk now, nothing if they stand.
func heads() -> Vector2:
	return (_path[_step] - at).normalized() if going and _step < _path.size() else Vector2.ZERO


static func _heads_of(m) -> Vector2:
	return m.heads() if m.has_method("heads") else (Vector2.from_angle(m.facing) if m.going else Vector2.ZERO)
