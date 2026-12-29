extends RefCounted
## A soldier who thinks for himself: the game's own AI sees, aims, shoots and takes cover, and our rules only say where to and when to
## hold fire. The same names as in man.gd, so body.gd treats all of them alike. What the rules want comes through `lead`.

const LINE := 0.7            # metres beside the line of fire in which nobody of ours may stand
const PAST := 3.0            # and behind whom he shoots at
const LOOKS := 0.15          # seconds between two looks at that
const FREE := 0
const HOLDS := 2             # the game's "hold fire"
const AS_HE_LIKES := 0     # lies down and gets up as he sees fit: right against people who shoot
const STAND := 1           # against infected, who only have to be seen: who lies down before them sees little and is caught
const CREEP := 2
const CHEST := 1.2         # metres above the ground
const LEG := 30.0            # metres from corner to corner: he cuts across as far as that where nothing is in the way
const AROUND := 2.5          # metres from a corner at which he looks whether the next is in plain sight
const AT_IT := 1.2           # and at which he does so even if he can't see it yet
const STUCK := 4.0           # seconds without a step and without an enemy, then he looks for a way anew
const NEARER := 0.6        # somebody else has to be that much nearer before he turns to them

var leads := true            # by which others know him
var id := ""
var kind := "soldier"
var look := {}
var body
var names
var part:                    # what others do with a man's part, he does himself
	get: return self
var soldier = null
var at := Vector2.ZERO
var facing := 0.0
var goal := Vector2.INF
var going := false
var shown := true
var for_dead := false
var arms := false
var act := "stand"
var act_left := 0.0
var act_long := 0.0
var speed := 0.0
var sits_in := ""
var shots := 0
var may_fire := true         # an order of the rules
var points_at := Vector2.INF # a warning: the weapon is on this place, and he holds his fire
var held_back := 0           # how often somebody stood in the way, for whoever measures

var _had := {}
var _order := ""
var _radius := 3.0
var _fired := 0
var _next := 0.0
var _wants := []             # an order that waits until he is let go: [what, at, radius]
var _rides := false
var _way: Array = []         # corners that are still to come, the one he is on his way to first. Empty: straight there
var _plan_due := false       # waits until body.gd has time to look for his way
var _slow := 0.0
var _halted := false         # held by one of them, or down: nothing of the game's AI


func setup(body_, id_: String, look_: Dictionary, who) -> void:
	body = body_
	names = body.names
	id = id_
	look = look_
	soldier = who
	_had = {"suspended": who.brain.suspended, "fire": who.fire_rule, "nerve": who.nerve, "layer": who.collision_layer}
	_fired = who.fired_ms
	_next = LOOKS * float(absi(hash(id)) % 8) / 8.0      # not all of them in the same tick
	at = body.flat(who.global_position)
	quietly(false)


func body_of():
	return soldier if is_instance_valid(soldier) else null


func is_lying() -> bool:
	return act in ["fall", "lie"]


func stand_at(where: Vector2, angle: float) -> void:
	at = where
	facing = angle
	var s = body_of()
	if s == null or s.dead:
		return
	s.halt()
	var d := Vector2.from_angle(angle)
	body.game.sandbox._set_pose(s, body.ground(where), atan2(-d.x, -d.y))
	lead("stay", where, 3.0)


## stay: at this place, and takes cover round it. go: there, and fights on the way. run: there, whatever happens.
func lead(what: String, to: Vector2, radius: float) -> void:
	_wants = [what, to, radius]
	var s = body_of()
	if s == null or s.dead or s.downed or _halted:
		return
	_order = what
	goal = to
	_radius = radius
	_way = []
	_plan_due = false
	_slow = 0.0
	var b = s.brain
	b.stance = 1 if what == "stay" else 0        # defend, or move and attack
	if what == "stay" and at.distance_to(to) < 1.5:
		going = false
		b.clear_order(true)
		b.hold_here()
		b.order_radius = maxf(1.0, radius)
		return
	going = true
	# The game looks for a way only some 250 m around, and between our houses it finds poor ones. So where the ways are ours he gets
	# his corner by corner, each in plain sight of the last. How he gets there, and whom he fights meanwhile, stays his.
	if body.plan == null or body.clear(at, to):
		b.take_order(body.ground(to), null, maxf(1.0, radius), what != "go")
	else:
		_plan_due = true
		_look_for_way()


func _look_for_way() -> void:
	var got: Dictionary = body.find(at, goal, id, true)
	if got.later:
		return
	_plan_due = false
	_slow = 0.0
	_way = Array(got.path).map(func(p): return body.flat(p))
	_next_corner()


## Nothing is said to him anew as long as the corner stays the same.
func _next_corner(anew := true) -> void:
	while _way.size() > 1 and (at.distance_to(_way[0]) < AT_IT or at.distance_to(_way[1]) < LEG and body.clear(at, _way[1])):
		_way.pop_front()
		anew = true
	if not anew:
		return
	var to: Vector2 = goal if _way.is_empty() else _way[0]
	body_of().brain.take_order(body.ground(to), null, maxf(1.0, _radius) if _way.size() < 2 else 1.0, _order != "go")


## In every step while he is on a way of ours.
func _follow(s, dt: float) -> void:
	if _plan_due:
		_look_for_way()
		return
	if _way.is_empty():
		return
	_slow = 0.0 if s.is_moving() or s.brain.has_target() else _slow + dt
	if at.distance_to(_way[0]) < AROUND:
		if _way.size() > 1:
			_next_corner(false)
		elif _slow > 0.5:
			going = false                    # as near as any way leads
	elif _slow > STUCK:
		_plan_due = true


## Creeping and holding fire, for whoever follows a player.
func quietly(on: bool) -> void:
	var s = body_of()
	if s != null and names.can("postures"):
		names.script("ai/direct_stance.gd").set_posture(s.brain, CREEP if on else AS_HE_LIKES if _is_against(self) else STAND)


func go(to: Vector2, fast: float) -> void:
	speed = fast
	if goal.distance_to(to) > 0.5 or not going:
		lead("run", to, 1.0)


func stop() -> void:
	going = false
	goal = Vector2.INF
	_way = []
	_plan_due = false
	var s = body_of()
	if s != null and not s.dead and not s.downed:
		s.brain.clear_order(true)
		s.halt()


## While he aims at somebody he looks there himself.
func turn(angle: float, _per_second: float) -> void:
	var s = body_of()
	if s != null and not s.dead and not s.brain.has_target():
		var d := Vector2.from_angle(angle)
		s.face(Vector3(d.x, 0.0, d.y))


func shove(_by: Vector2) -> void:
	pass


func again() -> void:
	pass


func do(movement: String, seconds: float) -> void:
	act = movement
	act_left = seconds
	act_long = seconds
	var s = body_of()
	if s == null or s.dead:
		return
	match movement:
		"grabbed":
			_halt(true)
		"fall", "lie":
			_halt(true)
			s.hp = 1.0
			s.take_damage(1000.0, null)
			if s.downed and names.can("looks"):
				s._die()             # nobody lies there wounded for the game to carry off
		_:
			_halt(false)


func _halt(on: bool) -> void:
	if _halted == on:
		return
	_halted = on
	var s = body_of()
	if is_instance_valid(s.brain):
		s.brain.suspended = on
	if on:
		s.halt()
		s.stop_aiming()
	elif not _wants.is_empty():
		lead(_wants[0], _wants[1], _wants[2])


func tick(dt: float) -> void:
	act_left = maxf(0.0, act_left - dt)
	var s = body_of()
	if s == null:
		going = false
		return
	if sits_in != "" and body.men.has(sits_in) and not s.dead:
		_ride(s, body.men[sits_in])
		return
	if _rides:
		_rides = false
		s.collision_layer = _had.layer
		_halt(false)
		show(shown)
	at = body.flat(s.global_position)
	if s.dead:
		going = false
		return
	var d: Vector3 = -s.global_transform.basis.z
	facing = Vector2(d.x, d.z).angle()
	if s.fired_ms > _fired:
		_fired = s.fired_ms
		shots += 1
	s.nerve = 1.0
	if s.downed:                             # our rules say who falls
		s.revive()
		s.hp = 100.0
	if going and (at.distance_to(goal) < maxf(1.0, _radius) or not s.is_moving() and at.distance_to(goal) < _radius + 2.0):
		going = false
	if not going:
		_way = []
		_plan_due = false
	elif not _halted:
		_follow(s, dt)
	if points_at != Vector2.INF and not _halted and not going:
		var to: Vector3 = body.ground(points_at) + Vector3.UP * CHEST
		s.face(Vector3(points_at.x - at.x, 0.0, points_at.y - at.y))
		s.hold_aim(to, dt)
	_next -= dt
	if _next <= 0.0:
		_next = LOOKS
		_wake(s)
		_point_out(s)
		_look_out(s)


## In a car of ours he isn't to be seen and does nothing, but the game has to have him there.
func _ride(s, car) -> void:
	if not _rides:
		_rides = true
		_halt(true)
		s.collision_layer = 0
	at = car.at
	facing = car.facing
	s.global_position = body.ground(at)
	_hide(s, true)


## The scenario has him stand frozen until we begin, and may do so again.
func _wake(s) -> void:
	if _halted or not is_instance_valid(s.brain):
		return
	var sq = s.brain.squad
	var stopped: bool = is_instance_valid(sq) and sq.process_mode == Node.PROCESS_MODE_DISABLED
	if stopped:
		names.game().sandbox_hold([sq], false)
		names.script("modes/sandbox_goals.gd").hold_squad(sq)
	if s.brain.suspended:
		names.game().sandbox_hold([s], false)
		if not _wants.is_empty():
			lead(_wants[0], _wants[1], _wants[2])


## What a player's "attack him" does: our rules know whom he can see in our light, sooner than he finds them by himself.
func _point_out(s) -> void:
	if not may_fire or points_at != Vector2.INF or _halted or _order == "run" or body.targets == null or _is_against(self) or not names.can("points"):
		return
	var least := INF
	if s.brain.has_target():
		least = at.distance_to(body.flat(s.brain.target_point())) * NEARER
	var best = body.targets.nearest(at, least)
	if best != null and best != s.brain.attack_man:
		s.brain.attack(best)


## He holds his fire as long as somebody of ours stands in the line. For the game nobody is there.
func _look_out(s) -> void:
	var rule := FREE if may_fire and points_at == Vector2.INF else HOLDS
	if rule == FREE and s.brain.has_target():
		var to: Vector2 = body.flat(s.brain.target_point())
		var end := to + (to - at).normalized() * PAST
		for m in body.folk:
			if m != self and _is_against(m) == _is_against(self) and not m.is_lying() and m.sits_in == "" \
					and Geometry2D.get_closest_point_to_segment(m.at, at, end).distance_to(m.at) < LINE and m.at.distance_to(at) > 0.4:
				rule = HOLDS
				break
	if s.fire_rule != rule:
		if rule == HOLDS and may_fire and points_at == Vector2.INF:
			held_back += 1
		s.fire_rule = rule


## Whoever turned against the players (rules/soldiers.gd) and they themselves may stand in each other's line.
static func _is_against(m) -> bool:
	return m.look.get("side", "") == "against"


func gun() -> Dictionary:
	var s = body_of()
	if s == null:
		return {"rounds": 0, "shots": shots, "dead": true}
	return {"rounds": s.ammo + s.spare_mags * maxi(1, s.cls.mag_size), "shots": shots, "dead": s.dead}


## What he knows and does at this moment, for whoever measures.
func mind() -> Dictionary:
	var s = body_of()
	if s == null or s.dead:
		return {}
	var b = s.brain
	return {"aims": b.has_target(), "sees": b.target_visible(), "state": b.state_name() if b.has_method("state_name") else "", "cover": b.get("cp") != null, "gave_up": s.surrendered,
		"far": body.flat(b.target_point()).distance_to(at) if b.has_target() else -1.0}


func forgets(n: int) -> void:
	var b = body_of().brain
	if names.can("points") and is_instance_valid(b.attack_man) and b.attack_man.get_instance_id() == n:
		b.clear_attack()
	b.contacts.erase(n)
	b.vis_keys.erase(n)
	if is_instance_valid(b.squad):
		b.squad.known.erase(n)


func hold() -> void:
	pass


func frame(_m, _dt: float) -> void:
	pass


func hand(_m, _weapon: String) -> void:
	pass


func _get_up(_s) -> void:
	pass


func show(on: bool) -> void:
	shown = on
	var s = body_of()
	if s == null:
		return
	_hide(s, not on or _rides)


func _hide(s, yes: bool) -> void:
	if names.can("hiding"):
		names.script("ui/fog_of_war.gd")._show_man(s, not yes)
	else:
		s.visible = not yes


func give_back() -> void:
	show(true)
	var s = body_of()
	if s == null or _had.is_empty() or s.dead:
		return
	s.collision_layer = _had.layer
	s.fire_rule = _had.fire
	s.nerve = _had.nerve
	if names.can("postures") and is_instance_valid(s.brain):
		names.script("ai/direct_stance.gd").set_posture(s.brain, AS_HE_LIKES)
	if is_instance_valid(s.brain):
		s.brain.clear_order(true)
		s.brain.suspended = _had.suspended
