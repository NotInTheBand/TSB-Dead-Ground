extends RefCounted
## One soldier of the game under our rules: where he goes, where he looks, what he does with his hands. What is
## different for a hero and an infected is in `part`, hero.gd or infected.gd, which get this man handed over:
##   begin(man), act(man), tick(man, dt), frame(man, dt), end(man)
## Whoever has no soldier left (`body_of` gives null) simply stays where he was.

const HELD := 0.01           # seconds lying that we let the game count, so that nothing comes of it
const NEAR := 0.45           # metres. As near as this is there

var id := ""
var kind := ""
var look := {}
var body                     # body.gd
var names                    # names.gd
var part
var soldier = null           # may be deleted at any moment: ask body_of()
var at := Vector2.ZERO
var facing := 0.0
var goal := Vector2.INF
var going := false
var shown := true
var for_dead := false         # he only lies there in place of a dead one
var arms := false             # whether we move them now
var act := "stand"
var act_left := 0.0
var act_long := 0.0
var speed := 0.0
var sits_in := ""            # a car of ours

var _path := PackedVector3Array()
var _plan_due := false
var _tries := 0
var _still := 0.0
var _speed_share := 1.0      # what we have to ask for so that he is as fast as he should be
var _measured := 0.0
var _measured_for := 0.0
var _given := 0.0
var _turning := false
var _turn_to := 0.0
var _turn_speed := 0.0
var _push := Vector2.ZERO
var _hp := 100.0             # what he has whenever he stands
var _had := {}               # what he was before, to give it back


func setup(body_, id_: String, kind_: String, look_: Dictionary, who, part_) -> void:
	body = body_
	kind = kind_
	part = part_
	names = body.names
	id = id_
	look = look_
	soldier = who
	var s = body_of()
	if s == null:
		return
	_had = {"quiet": s.brain.suspended if is_instance_valid(s.brain) else false, "ammo": s.ammo, "spare_mags": s.spare_mags, "grenades": s.grenades,
		"smokes": s.smokes, "rockets": s.rockets, "crawl_wait": s.crawl_wait, "hp": s.hp}
	s.crawl_wait = 0.0
	if is_instance_valid(s.brain):
		s.brain.suspended = true
	_hp = s.hp
	part.begin(self)


func body_of():
	return soldier if is_instance_valid(soldier) else null


func is_lying() -> bool:
	return act in ["lie", "fall", "down", "crawl"]


func stand_at(where: Vector2, angle: float) -> void:
	at = where
	facing = angle
	going = false
	_turning = false
	_push = Vector2.ZERO
	var s = body_of()
	if s == null or s.dead:             # dead since before the save: he stays as he fell
		return
	s.halt()
	var d := Vector2.from_angle(angle)
	body.game.sandbox._set_pose(s, body.ground(where), atan2(-d.x, -d.y))


func go(to: Vector2, fast: float) -> void:
	if body_of() == null:
		return
	if absf(fast - speed) > 0.02:
		speed = fast
		_measured = 0.0
		_measured_for = 0.0
		if going and not _plan_due:
			_order_speed()
	if going and goal.distance_squared_to(to) < 0.04:
		return
	# somebody who follows a person that walks gets a new way only now and then
	var little := going and goal.distance_to(to) < 0.8 and at.distance_to(to) > 4.0
	goal = to
	if little:
		return
	_turning = false
	_tries = 0
	_still = 0.0
	going = true
	_plan_due = true


## Sets off now, not with the next step.
func at_once() -> void:
	var s = body_of()
	if going and _plan_due and s != null and not s.dead and not s.downed:
		_walk(s, at, 0.0)


func stop() -> void:
	going = false
	_plan_due = false
	_turning = false
	goal = Vector2.INF
	var s = body_of()
	if s != null:
		s.halt()


func turn(angle: float, per_second: float) -> void:
	_turning = true
	_turn_to = angle
	_turn_speed = per_second


func shove(by: Vector2) -> void:
	_push = (_push + by).limit_length(1.5)


func again() -> void:
	if going:
		_plan_due = true


## A movement. Those with seconds end by themselves.
func do(movement: String, seconds: float) -> void:
	act = movement
	act_left = seconds
	act_long = seconds
	if body_of() != null:
		part.act(self)


# --- Twenty times a second ---------------------------------------------------------------------

func tick(dt: float) -> void:
	var s = body_of()
	if s == null:
		going = false
		return
	var before := at
	at = body.flat(s.global_position)
	if sits_in != "" and body.men.has(sits_in) and not s.dead:
		at = body.men[sits_in].at        # he isn't shown meanwhile (ghosts.gd), but the game has to have him there
		facing = body.men[sits_in].facing
		s.global_position = body.ground(at)
	act_left = maxf(0.0, act_left - dt)
	if s.dead:
		going = false
		part.tick(self, dt)
		return
	_quiet(s)
	part.tick(self, dt)
	if _push != Vector2.ZERO:
		var bit := _push.limit_length(0.12)
		_push -= bit
		if _push.length() < 0.01:
			_push = Vector2.ZERO
		if body.clear(at, at + bit * 2.0):
			at += bit
			s.global_position = body.ground(at)
		else:
			_push = Vector2.ZERO
	if going:
		_walk(s, before, dt)
	if _turning:
		facing = _toward(facing, _turn_to, _turn_speed * dt)
		if not going and absf(angle_difference(facing, _turn_to)) < 0.01:
			_turning = false
	elif going and at.distance_to(before) > 0.01:
		facing = _toward(facing, (at - before).angle(), 7.0 * dt)


## Nothing of the game's own ideas about him counts.
func _quiet(s) -> void:
	if is_instance_valid(s.brain) and not s.brain.suspended:
		s.brain.suspended = true
	s.nerve = 1.0
	s.suppression = 0.0
	if s.downed:
		s.downed_t = HELD


func _walk(s, before: Vector2, dt: float) -> void:
	if s.downed:
		_crawl(s, before, dt)
		return
	if s.revive_busy():
		return                   # the way begins once he stands
	if _plan_due:
		var way: Dictionary = body.find(at, goal)
		if way.later:
			return
		_plan_due = false
		_path = way.path
		if _path.is_empty() or way.end.distance_to(at) < 0.15:
			_arrived(s)
			return
		_start(s)
		return
	var end: Vector2 = body.flat(_path[-1])
	if at.distance_to(end) < NEAR:
		if goal.distance_to(end) > 0.5 and body.clear(at, goal) and at.distance_to(goal) > NEAR:
			_plan_due = true      # it moved on while he walked
		else:
			_arrived(s)
		return
	var moved := at.distance_to(before)
	_measured += moved
	_measured_for += dt
	if _measured_for >= 0.6:
		var real := _measured / _measured_for
		if real > speed * 0.3:
			_speed_share = clampf(_speed_share * clampf(speed / real, 0.7, 1.4), 0.5, 3.5)
			_order_speed()
		_measured = 0.0
		_measured_for = 0.0
	if moved < speed * dt * 0.25:
		_still += dt
		if _still > 0.7:
			_still = 0.0
			_tries += 1
			if _tries > 3 or at.distance_to(end) < 1.1:
				_arrived(s)
			else:
				_plan_due = true
	else:
		_still = maxf(0.0, _still - dt)


## On the ground there is no path, only from corner to corner.
func _crawl(s, before: Vector2, dt: float) -> void:
	if at.distance_to(goal) < NEAR:
		_arrived(s)
		return
	if at.distance_to(before) < 0.002:
		_still += dt
	if _plan_due or _still > 1.5:
		_still = 0.0
		_tries += 1
		var to := goal
		if not body.clear(at, goal):
			var way: Dictionary = body.find(at, goal)
			if way.later:
				return
			for p in way.path:
				if body.flat(p).distance_to(at) > 0.8:
					to = body.flat(p)
					break
		_plan_due = not s.start_crawl(body.ground(to))
		if _tries > 40:
			_arrived(s)


func _start(s) -> void:
	_given = speed * _speed_share
	s.follow(_path, _given)
	_still = 0.0


func _order_speed() -> void:
	var s = body_of()
	if s != null and absf(speed * _speed_share - _given) > 0.04:
		_given = speed * _speed_share
		s.move_speed = _given


func _arrived(s) -> void:
	going = false
	_plan_due = false
	if s.crawling:
		s.stop_crawl()
	s.halt()


# --- Every step of the game's own clock --------------------------------------------------------

func hold() -> void:
	var s = body_of()
	if s == null or s.dead or s.downed:
		return
	var d := Vector2.from_angle(facing)
	s.face(Vector3(d.x, 0, d.y), true)


# --- For both kinds ----------------------------------------------------------------------------

## A movement of the arms. `phase` 0 to 1. weight 0 lets go.
func _arms(clip: String, phase: float, weight: float) -> void:
	var s = body_of()
	if s == null or not names.can("blows") or not is_instance_valid(body.game.melee):
		return
	var all: Dictionary = body.game.melee.clips()
	if all.has(clip):
		s.melee_pose(all[clip], clampf(phase, 0.0, 1.0), null, 0.0, 0.0, clampf(weight, 0.0, 1.0))


func _arms_off() -> void:
	var s = body_of()
	if s != null and names.can("blows"):
		s.melee_pose(null, 0.0, null, 0.0, 0.0, 0.0)


## Lays him down without harm that counts.
func _lay(s) -> void:
	if s.downed or s.dead:
		return
	s.take_damage(s.hp + 1000.0, null)       # he may have been made tough
	if s.downed:
		s.downed_t = HELD
		s.crawl_wait = 0.0


func _get_up(s) -> void:
	if not s.downed or s.dead:
		return
	if s.crawling:
		s.stop_crawl()
	s.revive()
	s.hp = _hp
	s.down_count = 0
	s.crawl_wait = 0.0
	s.heal_wound_limp()


func show(on: bool) -> void:
	var s = body_of()
	shown = on
	if s == null:
		return
	if names.can("hiding"):
		names.script("ui/fog_of_war.gd")._show_man(s, on)
	else:
		s.visible = on


func give_back() -> void:
	show(true)
	_arms_off()
	var s = body_of()
	if s == null or _had.is_empty():
		return
	part.end(self)
	s.halt()
	if not s.dead:
		s.hp = minf(s.hp, _had.hp)
	s.crawl_wait = _had.crawl_wait
	for n in ["ammo", "spare_mags", "grenades", "smokes", "rockets"]:
		s.set(n, _had[n])
	if is_instance_valid(s.brain):
		s.brain.suspended = _had.quiet


static func _toward(from: float, to: float, most: float) -> float:
	return from + clampf(angle_difference(from, to), -most, most)
