extends Node3D
## The light of the night inside of a battle: lamps, fires, torches and the headlights of cars. The map of light and what
## shines are those of the Yard (body_yard/night.gd). Here the shadows come from the game's own walls, a few rays in each
## step of its clock, and the light is laid over the finished picture (shade.gdshader).

const RAYS := 320            # directions around a light. Between two that hit the same wall it is filled in
const FINE := 6
const ROUND := RAYS * FINE   # as in sight.gd, because the own torch takes those rays
const EACH := 160            # rays in one step, all lights together
const LOW := 1.2             # the height at which light is stopped, like the eyes

var took := 0                # microseconds of the last step and picture, for whoever measures
var night                    # body_yard/night.gd

var _body
var _sight
var _wait: Array[Dictionary] = []
var _open := {}              # id of a door -> whether it was open
var _step := 0
var _high := {}              # bulbs that hang at the height of the land
var _kit


func setup(host: Node, lib, body, sight, scene: Dictionary) -> void:
	_body = body
	_sight = sight
	name = "Lights"
	assert(sight.ROUND == ROUND)
	host.add_child(self)
	position = Vector3(body.offset.x, 0.0, body.offset.y)
	lib.of("body_yard/shaders").in_game = true
	night = lib.of("body_yard/night").new()
	night.share = sight.share
	_kit = lib.of("body_yard/kit")
	night.setup(self, scene, self, _kit, lib.json("data/numbers").night)
	if body.homes != null and body.homes.town != null:
		night.panes = body.homes.town.panes
	_high = {}
	_lift(scene)


## In a land: other places are there now.
func land(scene: Dictionary) -> void:
	night.land(self, scene, _kit)
	_lift(scene)


func _lift(scene: Dictionary) -> void:
	var was := _high
	_high = {}
	for l in scene.get("lights", []):
		_high[l.id] = true
		if not was.has(l.id):
			night._bulbs[l.id].position.y += _body.ground(Vector2(l.at[0], l.at[1])).y


func frame(dt: float, focus: Vector2, view: Dictionary, carried: Array) -> void:
	var from := Time.get_ticks_usec()
	night.frame(dt, focus, view, carried)
	took = _step + Time.get_ticks_usec() - from


## The rays of one's own eyes, for the torch in the same hand.
func own_rays() -> PackedFloat32Array:
	return _sight.own_rays()


## Asked by night.gd when a light is new or has moved. The game's walls may only be asked in its own step.
func cast(l: Dictionary) -> void:
	if l.home == Vector2.INF:
		l.waits = true           # it isn't shown before its shadows are there
	for w in _wait:
		if w.id == l.id:
			_wait.erase(w)
			break
	_wait.append(l)


## In each step of the game's clock.
func step() -> void:
	var from := Time.get_ticks_usec()
	for id in _body.doors:
		var d: Dictionary = _body.doors[id]
		if _open.get(id, d.open) != d.open:
			night.cast_anew((d.from + d.to) * 0.5)
		_open[id] = d.open
	var left := EACH
	while left > 0 and not _wait.is_empty():
		var l: Dictionary = _wait.pop_front()
		if night.has(l):
			left -= _round(l)
	_step = Time.get_ticks_usec() - from


func _round(l: Dictionary) -> int:
	var at: Vector2 = l.at
	var eye: Vector3 = _body.ground(at, LOW)
	var space: PhysicsDirectSpaceState3D = _body.game.get_world_3d().direct_space_state
	var ask := PhysicsRayQueryParameters3D.create(eye, eye, _body.WALLS)
	var shut := []
	for d in _body.doors.values():
		if not d.open and Geometry2D.get_closest_point_to_segment(at, d.from, d.to).distance_to(at) < l.reach:
			shut.append(d)
	# only where its light goes, and with fewer rays where it doesn't go far
	var every := 1 if l.reach > 14.0 else 2
	var half := RAYS / 2 if l.wide > 6.2 else mini(RAYS / 2, ceili(l.wide * 0.55 / TAU * RAYS) + 2)
	var mid := roundi(fposmod(l.look, TAU) / TAU * RAYS)
	half = half / every * every
	var rays := PackedFloat32Array()
	rays.resize(ROUND)
	rays.fill(1.0 / l.reach)
	var asked := 0
	var last := -1.0
	for k in range(-half, half + 1, every):
		var i := (mid + k) * FINE
		var way := Vector2.from_angle((i + 0.5) * TAU / ROUND)
		ask.to = eye + Vector3(way.x, 0.0, way.y) * l.reach
		var hit := space.intersect_ray(ask)
		asked += 1
		var far: float = l.reach if hit.is_empty() else eye.distance_to(hit.position)
		for d in shut:
			var on = Geometry2D.segment_intersects_segment(at, at + way * far, d.from, d.to)
			if on != null:
				far = at.distance_to(on)
		far = maxf(far, 0.05)
		if last > 0.0:
			var wide := FINE * every
			# along a straight wall 1 / distance is a straight line. Between two things the edge lies in the middle
			var same: bool = absf(last - far) < 0.3 + 0.1 * minf(last, far)
			for n in wide:
				var share := float(n) / wide
				rays[posmod(i - wide + n, ROUND)] = lerpf(1.0 / last, 1.0 / far, share if same else roundf(share))
		rays[posmod(i, ROUND)] = 1.0 / far
		last = far
	l.rays = rays
	l.home = at
	l.waits = false
	l.anew = true
	return asked


func let_go() -> void:
	_wait = []
	if night != null:
		night.let_go()
	queue_free()
