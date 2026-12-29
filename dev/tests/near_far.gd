extends SceneTree
## From the full body to the light one and back (body_defilade/crowd.gd): in the same place, in the same stride, and nobody
## falls a second time.

const Far := 60.0

class Man:
	var wheels = null
	func body_of(): return null

class Body:
	var men := {}
	var own_people := true
	var offset := Vector2(100, 50)
	var targets = null
	func ground(at: Vector2, up := 0.0) -> Vector3: return Vector3(at.x + offset.x, up, at.y + offset.y)
	func flat(p: Vector3) -> Vector2: return Vector2(p.x, p.z) - offset

class Shot:
	var on := {}
	func held() -> Dictionary: return on

var kit
var comes := []
var crowd
var all := {}
var me := Vector2(0, 60)


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	kit = load("res://dev/tests/kit.gd").new()
	var body := Body.new()
	var world := Node3D.new()
	root.add_child(world)
	crowd = kit.lib.of("body_defilade/crowd").new()
	crowd.setup(world, kit.lib, body)
	crowd.ready_for({})
	if not crowd.many_.is_ready():
		print("no light bodies with this way of drawing")
	else:
		_all(body)
	world.free()
	kit.done(self)


func _all(body) -> void:
	for n in 12:
		all["z%d" % n] = {"at": Vector2(n * 0.8 - 4.8, 0), "act": "lie" if n > 9 else "come", "state": "dead" if n > 9 else "hunt"}
	for id in all:
		body.men[id] = Man.new()
	body.men["p1"] = Man.new()
	crowd.seen_from(Far)
	_steps(100)
	kit.ok("far off everybody is light (%d full)" % _full(), _full() == 0)

	# the person comes near: a few in each step, each in their place and stride
	me = Vector2(0, 6)
	var before := _where()
	var rounds := {}
	for id in all:
		var o = crowd.many_._ones[id]
		rounds[id] = [o.clip, fposmod(o.phase / crowd.many_._made.clips[o.clip][1], 1.0)]
	var last := 0
	var most := 0
	var off := 0.0
	var stride := 0.0
	var fell := []
	for k in 8:
		_steps(1, false)
		most = maxi(most, _full() - last)
		last = _full()
		for id in all:
			var f = crowd._figures[id].fig
			if f != null and rounds.has(id):
				off = maxf(off, crowd.place(id).distance_to(before[id]))
				if all[id].act == "lie":
					if f._player.current_animation_position < f._player.current_animation_length - 0.05:
						fell.append(id)
				elif f._clip == rounds[id][0]:
					var now: float = f._player.current_animation_position / f._player.current_animation_length
					stride = maxf(stride, absf(angle_difference(now * TAU, rounds[id][1] * TAU)) / TAU)
				else:
					stride = 1.0
				rounds.erase(id)
	kit.ok("only a few full bodies in one step (%d)" % most, most <= crowd.AT_ONCE + 2)
	kit.ok("near by all are full (%d)" % _full(), _full() == all.size())
	kit.ok("nobody jumps (%.2f m)" % off, off < 0.12)
	kit.ok("nor changes their stride (%.2f of a round)" % stride, stride < 0.12)
	kit.ok("and the dead don't fall again %s" % [fell], fell.is_empty())

	# and away again
	before = _where()
	_steps(1)
	me = Vector2(0, 60)
	_steps(70)
	kit.ok("far off again, all are light (%d full)" % _full(), _full() == 0)
	kit.ok("one body each", crowd.many_._ones.size() == all.size() and _full() == 0)

	# whoever matters keeps the full one
	crowd.leads = ["z3"]
	crowd.edge("z4", Color.RED)
	_steps(2)
	kit.ok("led and pointed at: full", _is_full("z3") and _is_full("z4") and _full() == 2)
	crowd.leads = []
	crowd.edge("z4", Color.TRANSPARENT)
	_steps(2)
	kit.ok("and light again", _full() == 0)

	# whom a player leads, always
	crowd.leads = ["z2"]
	comes = ["z5"]
	_steps(2)
	kit.ok("led and coming along: full", _is_full("z2") and _is_full("z5") and _full() == 2)
	crowd.leads = []
	comes = []
	_steps(2)

	# whoever can be shot at has the full one ready before the hit, and nobody sees it until then
	var shot := Shot.new()
	shot.on = {"z1": true, "z6": true}
	body.targets = shot
	_steps(3)
	var ready: Dictionary = crowd._ready_ones.duplicate()
	kit.ok("two ready, none of them seen", ready.size() == 2 and ready.values().all(func(o): return not o.visible) and _full() == 0)
	crowd.news([{"kind": "hit", "who": "z1"}])
	kit.ok("the hit takes the one that is ready", crowd._figures.z1.fig == ready.get("z1") and ready.z1.visible and not crowd._ready_ones.has("z1"))
	crowd.news([{"kind": "hit", "who": "z7"}])
	kit.ok("whoever had none gets one as before", _is_full("z7"))
	shot.on = {}
	_steps(30)
	kit.ok("nobody to shoot at: none is kept, and all are light", crowd._ready_ones.is_empty() and _full() == 0)
	body.targets = null

	# what counts is how large they are on the screen
	me = Vector2(0, 15)
	_steps(6)
	var much := _full()
	crowd.seen_from(20.0)
	_steps(6)
	kit.ok("from close up more of them are full (%d, %d)" % [much, _full()], much == 0 and _full() == all.size())

	# without the switch nobody is light
	me = Vector2(0, 60)
	crowd.light = false
	_steps(6)
	kit.ok("switched off: all full", _full() == all.size())
	crowd.light = true
	_steps(70)

	# at 30 steps of the game a second our steps come after 33 and 67 ms in turn. Nobody may stop and start again for that
	var least := INF
	var top := 0.0
	var was: Vector2 = crowd.place("z0")
	for k in 40:
		all.z0.at.x += 0.05
		_view(false)
		for j in 4 if k % 2 == 0 else 8:
			crowd.frame(1.0 / 120)
			var now: Vector2 = crowd.place("z0")
			if k > 10:
				least = minf(least, was.distance_to(now) * 120)
				top = maxf(top, was.distance_to(now) * 120)
			was = now
	kit.ok("who walks 1 m a second is always drawn at about that (%.2f to %.2f)" % [least, top], least > 0.65 and top < 1.3)

	# out of sight, and somebody else in sight at once
	var left: Dictionary = all.duplicate()
	all = {}
	_steps(40)
	kit.ok("out of sight nobody stays behind (%d)" % crowd.many_._ones.size(), crowd.many_._ones.is_empty() or _shown() == 0)
	all = left
	_steps(3)
	kit.ok("and all come back", crowd._figures.size() == all.size() + 1 and _shown() == all.size())


func _shown() -> int:
	return all.keys().filter(func(id): return crowd.place(id) != Vector2.INF).size()


func _full() -> int:
	return all.keys().filter(func(id): return crowd._figures.has(id) and crowd._figures[id].fig != null).size()


func _is_full(id: String) -> bool:
	return crowd._figures[id].fig != null


func _where() -> Dictionary:
	var out := {}
	for id in all:
		out[id] = crowd.place(id)
	return out


## Steps of 0.05 s with three pictures each.
func _steps(n: int, walks := true) -> void:
	for k in n:
		_view(walks)
		for j in 3:
			crowd.frame(0.05 / 3)


func _view(walks: bool) -> void:
	var seen := {}
	for id in all:
		var e: Dictionary = all[id]
		if walks and e.act == "come":
			e.at.x += 0.01
		seen[id] = {"kind": "infected", "at": [e.at.x, e.at.y], "facing": 0.0, "act": e.act, "state": e.state, "look": {"clothes": "soldier"}}
	crowd.show_view({"seen": seen, "me": {"id": "p1", "at": [me.x, me.y], "facing": 0.0, "act": "stand", "state": "up", "role": "driver", "weapon": {"id": "pistol"}, "conditions": [], "pack": null, "vest": null, "squad": {"people": comes.map(func(id): return {"id": id})}}}, {})
