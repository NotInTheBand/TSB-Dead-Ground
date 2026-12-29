extends Node3D
## Shows our own people and cars in a battle, with the figures of the Yard (body_yard/figure.gd, car.gd), from the view
## alone, as body_yard/picture.gd does. So it is the same on the host's computer and on a friend's, and nobody is shown
## whom this player doesn't see. Whoever was seen before stays as they were: the remembered picture lies over them, too.

const JUMPS := 2.5           # metres between two views. Farther than that nobody walks
const STEP := 0.05           # seconds between two views
var span := 0.0667           # seconds in which they go to the place of the last view. A bit more than a step, because at 30 steps of the game a second ours come after 33 and 67 ms in turn, and they would stop for a moment in between
# With many in the picture those farther off move their arms and legs less often. Everybody goes along in every picture.
var many := 16                # as many as this move in every picture. For whoever measures
const NEAR := 10.0           # metres from the own person: always in every picture
const FADES := 0.5           # seconds
const PAUSE := 0.032         # seconds between two movements of the others. A foot is 5 cm behind then, one or two pixels
const PAUSE_FAR := 0.048     # when the picture shows so much land that they are small

var lib
var body                     # body.gd
var numbers := {"figures": 0, "tick": 0, "frame": 0, "moved": 0}     # how many there are, and microseconds of the last time, for whoever measures

var far_from := 36.0         # metres of land in the picture from which the bodies with few triangles do
var simple := false          # the bodies with few triangles are on

var quick := true            # false: the old way, for whoever compares
var stamp := 0               # another number whenever somebody is drawn somewhere else, for whoever keeps where they are
var drawn := {}              # id -> where those in sight were drawn in the last picture. Ask `place`, which knows the others, too

var _figures := {}           # id -> {fig, a, b, ya, yb, fa, fb, live, kind}
var _leaving := []
var _since := 0.0
var _turn := 0
var _middle := Vector2.INF   # where the own person is

# Whoever is farther off than this has a light body (body_yard/many.gd): one drawing order for all of a kind, no bones of their
# own. The figure is null then, and `light` true.
var light := true            # false: everybody has a full body, for whoever compares
const LIGHT_FROM := 10.0     # metres from the own person, while the picture shows WHILE metres of land. The closer one looks, the
const WHILE := 60.0          # farther: what counts is how large somebody is on the screen
const LIGHT_LEAST := 7.0
const LIGHT_MOST := 40.0
const BACK := 1.5            # metres nearer than that they get the full one again, or some would go to and fro
const AT_ONCE := 4           # as many full bodies are made in a step for those who only came nearer. The rest wait a moment
const LONG_DOWN := 3.0       # seconds after which the dead are light, too
const STRUCK := 1.0          # and those who took a blow
const AHEAD := 24            # as many full bodies at most are kept ready for those who may be hit in the next moment
var many_ = null             # many.gd
var ahead := true            # false: a full body is made in the moment of the hit, for whoever compares
var _ready_ones := {}        # id -> such a body. Nobody has seen it, and it is used once
var glows := true            # false: no soft light around the infected, for whoever measures
var _edged := ""             # who the pointer is at
var _made_now := 0           # full bodies made in this step
var _from := 10.0
var leads: Array = []        # the player's own person and people: always a full body, also because only that one shines through walls
var _along := {}             # id -> true: they, and everybody else who comes along
var _metres := 30.0          # of land in the picture


func setup(host: Node, lib_, body_) -> void:
	lib = lib_
	body = body_
	name = "Crowd"
	lib.of("body_yard/shaders").in_game = true
	lib.of("body_yard/figure").size = 1.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # we go smoothly from step to step by ourselves
	host.add_child(self)
	many_ = lib.of("body_yard/many").new()
	many_.setup(lib)
	add_child(many_)


## Reads all kinds of people, and the cars of the scene, before the battle begins. Half a second at once is less trouble
## then than a halt whenever somebody new comes round a corner.
func ready_for(scene: Dictionary) -> void:
	while lib.of("body_yard/figure").warm(lib):
		pass
	while many_.warm():
		pass
	lib.of("body_yard/vehicles").of(lib).ready_for(scene)


## `stale`: who is only remembered, as rules/memory.gd has it.
func show_view(view: Dictionary, stale: Dictionary) -> void:
	var start := Time.get_ticks_usec()
	_since = 0.0
	_turn += 1
	_made_now = 0
	_middle = _v(view.me.at)
	_along = {}
	for p in view.me.get("squad", {}).get("people", []):
		_along[p.id] = true
	for id in leads:
		_along[id] = true
	_from = clampf(LIGHT_FROM * WHILE / maxf(_metres, 1.0), LIGHT_LEAST, LIGHT_MOST)
	var now := {}                # nobody moves here. Each goes on from where they are drawn, so `drawn` stays true
	for id in view.seen:
		if quick and view.seen[id].kind == "infected" and _goes_on(id, view.seen[id]):
			continue
		if _is_ours(id) or view.seen[id].kind == "hero" or _in_the_crowd(id, view.seen[id].kind):
			now[id] = view.seen[id]
	if view.me.get("car") == null:           # in there nobody is seen, as in the Yard
		now[view.me.id] = _me(view.me)
	for id in now:
		if not (now[id].kind == "hero" and now[id].get("act", "") == "sit"):
			_show(id, now[id])
	for id in _figures.keys():
		if (quick or now.has(id)) and _figures[id].since == _turn:
			continue
		var f: Dictionary = _figures[id]
		if stale.has(id):
			if f.live:
				f.live = false
				_not_drawn(id)
				if f.fig == null:
					many_.show_one(id, f.kind, f.look, f.b + body.offset, f.yb, f.fb, f.acts, false)
				else:
					f.fig.shade(true)
		else:
			_send_away(id)
	_find_grips()
	many_.done()
	numbers.figures = _figures.size()
	numbers.tick = Time.get_ticks_usec() - start


## The own person, in the form of everybody else (as in body_yard/picture.gd).
func _me(me: Dictionary) -> Dictionary:
	return {"kind": "hero", "at": me.at, "facing": me.facing, "act": me.act, "state": me.state, "look": {"role": me.role, "weapon": me.weapon.get("id", "hands") if me.get("hands", "") == "" else "hands",
		"holds": me.get("hands", ""), "pack": me.pack.thing if me.get("pack") != null else "", "vest": me.vest.thing if me.get("vest") != null else "", "torch": "torch" in me.conditions}}


## One of the infected who was in sight in the step before, as nearly all of them were: as `_show`, but only what changes. False: not such a one.
func _goes_on(id: String, e: Dictionary) -> bool:
	var f = _figures.get(id)
	if f == null or not f.live or f.kind != "infected":
		return false
	var at := Vector2(e.at[0], e.at[1])
	var b: Vector2 = f.b
	if at.distance_to(b) > JUMPS:
		return false
	var share: float = f.get("share", 1.0)
	if share >= 1.0:
		f.a = b
		f.ya = f.yb
	else:
		f.a = f.a.lerp(b, share)
		f.ya = lerpf(f.ya, f.yb, share)
	f.fa = lerp_angle(f.fa, f.fb, share)
	f.b = at
	f.yb = body.ground(at).y
	f.fb = float(e.facing)
	f.share = 0.0
	f.since = _turn
	f.called = str(e.get("name", ""))
	var state: String = e.get("state", "")
	f.state = state
	var act: String = "grabbed" if state == "grabbed" or state == "held" else e.get("act", "stand")
	if act != f.acts:
		f.acts = act
		f.acts_since = _turn
	_change(id, f, _is_light(id, f, act))
	if f.fig == null:
		many_.show_one(id, f.kind, f.look, at + body.offset, f.yb, f.fb, act)
		if e.has("snow"):
			many_.snowed(id, e.snow * 0.3)
		return true
	var fig = f.fig
	fig.simple(simple)
	fig.act(act)
	if e.has("snow"):
		fig.snowed(e.snow * 0.3)
	return true


## Can somebody have a light body now? Never whoever holds or is held, falls, gets up, was just struck, belongs to the player,
## comes along with one or has the pointer on them.
func _is_light(id: String, f: Dictionary, act: String) -> bool:
	if not light or not many_.is_ready() or id == _edged or id in leads or _along.has(id) or f.get("gripped", false) or f.get("struck", 0.0) > 0.0 or not many_.can(f.kind, f.look, act):
		return false
	if act == "fall" or act == "down" or act == "lie" and f.fig != null and (_turn - f.acts_since) * STEP < LONG_DOWN:
		return false
	if not f.has("known"):
		f.known = many_.knows(f.kind, f.look, id)
	if not f.known:
		return false
	var from := _from if f.fig != null else _from - BACK
	if f.b.distance_squared_to(_middle) > from * from:
		return true
	if f.fig == null and _made_now >= AT_ONCE and f.b.distance_squared_to(_middle) > 16.0:
		return true
	return false


## From the full body to the light one or back, in the middle of a stride and in the same place.
func _change(id: String, f: Dictionary, to_light: bool) -> void:
	if to_light == (f.fig == null):
		return
	if to_light:
		many_.show_one(id, f.kind, f.look, f.a + body.offset, f.ya, f.fa, f.acts)        # begins where the full one stands
		many_.show_one(id, f.kind, f.look, f.b + body.offset, f.yb, f.fb, f.acts)
		many_.take(id, f.fig)
		f.fig.queue_free()
		f.fig.visible = false
		f.fig = null
		return
	_made_now += 1
	f.fig = _ready_one(id, f)
	f.fig.simple(simple)
	f.fig.act(f.acts, 99.0)
	f.fig.position.y = f.ya
	f.fig.stand_at(f.a + body.offset, f.fa)
	if f.acts in ["lie", "fall", "down"]:
		f.fig.settle()               # nobody falls a second time
	many_.give(id, f.fig)
	f.erase("late")


## The one that was made ahead, if it still fits, or a new one.
func _ready_one(id: String, f: Dictionary) -> Node3D:
	var one = _ready_ones.get(id)
	_ready_ones.erase(id)
	if one != null:
		if one.kind == f.type and one.look == f.look:
			one.visible = true
			return one
		one.queue_free()
	return _new_figure(id, f.type, f.look)


## Whoever is hit gets a full body, and making one takes longer than all the rest of a hit. So whoever the soldiers can shoot
## at has theirs before: one is made in a picture in which no step of ours falls.
func _make_ahead() -> void:
	var may: Dictionary = body.targets.held() if ahead and light and body.get("targets") != null else {}
	for id in _ready_ones:
		if not may.has(id) or not _figures.has(id) or _figures[id].fig != null:
			_ready_ones[id].queue_free()
			_ready_ones.erase(id)
			return
	if _ready_ones.size() >= AHEAD:
		return
	for id in may:
		var f = _figures.get(id)
		if f != null and f.live and f.fig == null and not _ready_ones.has(id):
			var one := _new_figure(id, f.type, f.look)
			one.visible = false
			_ready_ones[id] = one
			return


func _new_figure(id: String, type: String, look: Dictionary) -> Node3D:
	var fig = lib.of("body_yard/figure").new()
	add_child(fig)
	fig.setup(lib, id, type, look)
	return fig


## The same as _find_grips: the few who hold or are held are picked out first.
func _find_few_grips() -> void:
	var grab := []
	var held := []
	var before := []
	for id in _figures:
		var f: Dictionary = _figures[id]
		f.to = ""
		if f.get("gripped", false):
			before.append(id)
		if not f.live:
			continue
		if f.kind == "infected" and f.fig != null and f.fig.movement == "grab":
			grab.append(id)
		var state: String = f.state
		if state == "grabbed" or state == "held":
			held.append(id)
	var touched := {}
	for id in grab:
		var f: Dictionary = _figures[id]
		var least := 1.7
		for o in held:
			var far: float = _figures[o].b.distance_to(f.b)
			if far < least:
				least = far
				f.to = o
		if f.to != "":
			_figures[f.to].to = id
			touched[id] = true
			touched[f.to] = true
	for id in before:
		touched[id] = true
	for id in touched:
		_grip(_figures[id])


## Who holds whom isn't in the view: the nearest two belong together. They turn to each other, and the edge says it.
func _find_grips() -> void:
	if quick:
		_find_few_grips()
		return
	for id in _figures:
		_figures[id].to = ""
	for id in _figures:
		var f: Dictionary = _figures[id]
		if not f.live or f.kind != "infected" or f.fig == null or f.fig.movement != "grab":
			continue
		var least := 1.7
		for o in _figures:
			var g: Dictionary = _figures[o]
			if g.live and g.state in ["grabbed", "held"] and g.b.distance_to(f.b) < least:
				least = g.b.distance_to(f.b)
				f.to = o
		if f.to != "":
			_figures[f.to].to = id
	for id in _figures:
		_grip(_figures[id])


func _grip(f: Dictionary) -> void:
	var held: bool = f.to != "" and _figures.has(f.to)
	if held:
		f.fb = (_figures[f.to].b - f.b).angle() if _figures[f.to].b.distance_to(f.b) > 0.05 else f.fb
	if held or f.get("gripped", false):
		f.gripped = held
		if f.fig != null:            # a light one gets the full body in the next step
			f.fig.edge(Color.TRANSPARENT if not held else Color("#e2382b") if f.kind == "infected" else Color("#f2ead0"))


## Everybody without a soldier of the game.
func _is_ours(id: String) -> bool:
	return body.men.has(id) and body.men[id].body_of() == null and "wheels" in body.men[id]


## One of the many in the streets (rules/crowd.gd), without a body until somebody comes near.
func _in_the_crowd(id: String, kind: String) -> bool:
	return kind == "infected" and body.own_people and not body.men.has(id)


func _show(id: String, e: Dictionary) -> void:
	var at := _v(e.at)
	if _figures.has(id) and at.distance_to(_figures[id].b) > (JUMPS if _figures[id].live else 0.7):
		_send_away(id)           # seen again somewhere else: the copy goes, and they are where they are
	var facing := float(e.facing)
	var high: float = body.ground(at).y
	var is_car: bool = e.kind == "car"
	var look: Dictionary = e.get("look", {}).duplicate()
	if e.kind == "hero":
		look.wears = "civil"
	if e.kind in ["hero", "person"]:
		if _figures.has(id) and lib.of("body_yard/figure").wears(_figures[id].look) != lib.of("body_yard/figure").wears(look):
			if _figures[id].fig == null:
				many_.drop(id)
			else:
				_figures[id].fig.queue_free()      # a backpack or a vest went on or off: the same person in another body
			_figures.erase(id)
			_not_drawn(id)
	var comes: bool = not _figures.has(id) or not _figures[id].live
	var act: String = "grabbed" if e.get("state", "") in ["grabbed", "held"] else e.get("act", "stand")
	if not _figures.has(id):
		if many_.has(id) and many_.place(id).distance_to(at + body.offset) > 0.7:
			many_.drop(id)           # still fading out somewhere else
		_figures[id] = {"fig": null, "look": look, "type": e.get("type", e.kind), "acts": act, "acts_since": _turn, "a": at, "b": at, "ya": high, "yb": high, "fa": facing, "fb": facing, "live": true, "kind": e.kind, "share_of": 1.0}
		if is_car:
			var fig = lib.of("body_yard/car").new()
			fig.night = true
			add_child(fig)
			fig.setup(lib, id, e.get("type", e.kind), look)
			_figures[id].fig = fig
		elif not _is_light(id, _figures[id], act):
			many_.drop(id)
			_figures[id].fig = _new_figure(id, e.get("type", e.kind), look)
			if e.kind == "hero":
				_figures[id].fig.found(1.0)		# their dark coats were hard to find without the ring
	var f: Dictionary = _figures[id]
	if act != f.acts:
		f.acts = act
		f.acts_since = _turn
	if not f.live:
		f.live = true
		if f.fig != null:
			f.fig.shade(false)
			f.fig.jump()
	# from where they are drawn now, or a late step would let them jump
	f.a = _shown_at(f, "a", "b")
	f.ya = lerpf(f.ya, f.yb, f.get("share", 1.0))
	f.fa = lerp_angle(f.fa, f.fb, f.get("share", 1.0))
	f.b = at
	f.yb = high
	f.fb = facing
	f.share = 0.0
	f.kind = e.kind
	f.called = str(e.get("name", ""))
	f.since = _turn
	var state: String = e.get("state", "")
	f.state = state
	if not is_car:
		f.look = look
		_change(id, f, _is_light(id, f, act))
		if f.fig == null:
			many_.show_one(id, f.kind, look, at + body.offset, high, facing, act)
			if e.has("snow"):
				many_.snowed(id, e.snow * (0.3 if e.kind == "infected" else 1.0))
			f.torch = false
			return
		f.fig.simple(simple)
	if is_car:
		f.fig.show_state(e)
		f.car = {"players": e.get("players", false), "name": e.get("name", "Car"), "lacks": e.get("lacks", false)}
		var on := Vector2.from_angle(facing)
		var long := float(e.get("look", {}).get("long", 4.0)) * 0.3
		f.fig.rotation.x = atan((body.ground(at + on * long).y - body.ground(at - on * long).y) / (long * 2.0))
		f.fig.rotation.z = atan((body.ground(at + on.orthogonal() * -0.8).y - body.ground(at + on.orthogonal() * 0.8).y) / 1.6)
		return
	f.fig.act(act)
	if comes:
		f.fig.settle()
	if e.has("snow"):
		f.fig.snowed(e.snow * (0.3 if e.kind == "infected" else 1.0))     # all white they would be lost on the white ground
	if e.kind in ["hero", "person"]:
		var worn: Dictionary = e.get("look", {})
		var arms: bool = e.kind == "person" and str(worn.get("clothes", "")).begins_with("soldier")
		var held = worn.get("weapon", "rifle" if arms else "")
		f.fig.hold("" if held == null or held == "hands" else str(held))
		f.fig.sling(str(worn.get("slung", "")))
		f.fig.carry(str(worn.get("holds", "")))
		f.torch = worn.get("torch", false) == true and state != "dead"
		f.fig.carry_torch(worn.get("torch", false) == true and state != "dead")


func _shown_at(f: Dictionary, from: String, to: String) -> Vector2:
	return f[from].lerp(f[to], f.get("share", 1.0))


func _send_away(id: String) -> void:
	if _figures[id].fig == null:
		many_.fade_out(id)
	else:
		_figures[id].fig.fade_out()
		_leaving.append(_figures[id].fig)
	_figures.erase(id)
	_not_drawn(id)


func _not_drawn(id: String) -> void:
	if drawn.erase(id):
		stamp += 1


## People, and cars that somebody could take, for the pointer, in the form of `pick` in view.gd. Such a car stays one where
## it was last seen. `rough`: leaves out those for whom it says `is_off`.
func to_point_at(rough = null) -> Array:
	var out := []
	for id in _figures:
		var f: Dictionary = _figures[id]
		if quick and (f.kind == "infected" and (not f.live or body.men.has(id)) or f.kind == "hero"):
			continue
		if rough != null and rough.is_off(body.ground(f.b)):
			continue
		var hit := {"type": f.kind, "id": id, "at": f.b, "label": f.called, "say": f.called, "verb": "go", "why": "", "high": 1.8}
		if f.kind == "car":
			if not f.car.players:
				continue
			hit.merge({"label": f.car.name, "verb": "ride", "say": ("Something is missing: " if f.car.lacks else "Get in: ") + f.car.name, "high": 1.4}, true)
		elif f.live and _in_the_crowd(id, f.kind):
			hit.merge({"label": "", "say": "", "verb": "hit"}, true)
		elif f.kind != "person" or not f.live:
			continue
		out.append(hit)
	return out


## Headlights and torches of whoever is in sight, for lights.gd.
func carried() -> Array:
	var out := []
	for id in _figures:
		var f: Dictionary = _figures[id]
		if not f.live or f.kind == "infected":       # they carry no light
			continue
		var at := _shown_at(f, "a", "b")
		if f.kind == "car" and f.fig.shines():
			out.append({"id": id, "kind": "beam", "at": at + Vector2.from_angle(f.fig.facing) * 2.4, "look": f.fig.facing})
		elif f.kind != "car" and f.fig != null and f.get("torch", false):
			out.append({"id": id, "kind": "torch", "at": at, "look": f.fig.facing})
	return out


## How many metres of land the picture shows from top to bottom. A bit of room, so that it doesn't go to and fro.
func seen_from(metres: float) -> void:
	_metres = metres
	var want := metres > far_from + (-1.0 if simple else 1.0)
	if want == simple:
		return
	simple = want
	for f in _figures.values():
		if f.kind != "car" and f.fig != null:
			f.fig.simple(simple)


## In every picture.
func frame(dt: float) -> void:
	var start := Time.get_ticks_usec()
	if _since > 0.0:
		_make_ahead()
	_since += dt
	stamp += 1
	var pause := 0.0 if _figures.size() <= many else PAUSE_FAR if simple else PAUSE
	numbers.moved = 0
	var share := minf(_since / span, 1.0)
	var off: Vector2 = body.offset
	many_.share(share)
	for id in _figures:
		var f: Dictionary = _figures[id]
		if f.has("struck"):
			f.struck -= dt
			if f.struck <= 0.0:
				f.erase("struck")
		if f.fig == null:            # the graphics card moves them. Only where they are is kept, for rings and pointer
			f.share = share
			if f.live:
				drawn[id] = f.b if share >= 1.0 else f.a.lerp(f.b, share)
			continue
		if f.live and quick:
			f.share = share
			var fig = f.fig
			if share >= 1.0:
				var at: Vector2 = f.b
				drawn[id] = at
				fig.position.y = f.yb
				fig.stand_at(at + off, lerp_angle(f.fa, f.fb, 1.0))
			else:
				var at: Vector2 = f.a.lerp(f.b, share)
				drawn[id] = at
				fig.position.y = lerpf(f.ya, f.yb, share)
				fig.stand_at(at + off, lerp_angle(f.fa, f.fb, share))
		elif f.live:
			f.share = minf(_since / span, 1.0)
			f.fig.position.y = lerpf(f.ya, f.yb, f.share)
			f.fig.stand_at(_shown_at(f, "a", "b") + body.offset, lerp_angle(f.fa, f.fb, f.share))
		# whoever comes into sight or goes out of it is faded in every picture
		if not quick or f.live != f.get("was_live") or f.fades > 0.0:
			f.fades = maxf(0.0, f.get("fades", FADES) - dt) if f.live == f.get("was_live", f.live) else FADES
			f.was_live = f.live
		var first: bool = not f.has("late")
		f.late = f.get("late", 0.0) + dt
		if first or f.late >= pause * f.share_of or f.fades > 0.0 or f.b.distance_squared_to(_middle) < NEAR * NEAR or f.get("gripped", false) or f.kind == "car":
			f.fig.frame(f.late)
			f.late = 0.0
			f.share_of = randf_range(0.7, 1.2)           # so that not all of them move in the same picture
			numbers.moved += 1
	for g in _leaving.duplicate():
		g.frame(dt)
		if g.is_gone():
			g.queue_free()
			_leaving.erase(g)
	numbers.frame = Time.get_ticks_usec() - start


## Where somebody is drawn at the moment, or INF.
func place(id: String) -> Vector2:
	return _shown_at(_figures[id], "a", "b") if _figures.has(id) and _figures[id].live else Vector2.INF


## Their figure, if they are in the picture and in sight, or null.
func figure(id: String):
	return _figures[id].fig if _figures.has(id) and _figures[id].live and _figures[id].kind != "car" else null


## A soft light around every infected in sight, as `foes` in body_yard/rings.gd says.
func auras(all: Dictionary, c: Color) -> void:
	if not glows:
		all = {}
	many_.aura_colour(c)
	for id in _figures:
		var f: Dictionary = _figures[id]
		if f.kind != "infected":
			continue
		if f.fig == null:
			many_.aura(id, all.get(id, 0.0))
		else:
			f.fig.aura(all.get(id, 0.0), c)


## {id: colour} for whoever the player leads. The others don't shine through walls.
func behind(led: Dictionary) -> void:
	for id in _figures:
		if _figures[id].kind != "car" and _figures[id].kind != "infected":
			if _figures[id].fig == null and led.has(id) and _figures[id].live:
				_change(id, _figures[id], false)		# only the full body can shine through
			if _figures[id].fig != null:
				_figures[id].fig.behind(led.get(id, Color.TRANSPARENT))


## The same, clearer, around whoever the pointer is at. Transparent: none.
func edge(id: String, c: Color) -> void:
	if c.a > 0.0:
		_edged = id
	elif _edged == id:
		_edged = ""
	if _figures.has(id) and _figures[id].kind != "car" and not _figures[id].get("gripped", false):
		var f: Dictionary = _figures[id]
		if f.fig == null and c.a > 0.0 and f.live:
			_change(id, f, false)
		if f.fig != null:
			f.fig.edge(c)


## What just happened to them, from the news.
func news(list: Array) -> void:
	for n in list:
		if n.kind == "hit" and _figures.has(n.get("who", "")) and _figures[n.who].kind != "car":
			var f: Dictionary = _figures[n.who]
			f.struck = STRUCK
			if f.fig == null and not f.live:
				continue
			_change(n.who, f, false)
			f.fig.act("hit", 0.0)
			f.fig.flash(_figures[n.by].b + body.offset if _figures.has(n.get("by", "")) else Vector2.INF)


## The scene begins again: nothing that was seen counts any more.
func forget() -> void:
	stamp += 1
	drawn = {}
	many_.forget()
	for f in _figures.values():
		if f.fig != null:
			f.fig.queue_free()
	_figures = {}
	for one in _ready_ones.values():
		one.queue_free()
	_ready_ones = {}


func let_go() -> void:
	forget()
	for g in _leaving:
		g.queue_free()
	_leaving = []
	queue_free()


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
