extends Node3D
## Light bodies for crowds (docs/BODY.md, "Light bodies"): hundreds of infected and townspeople who stand, walk or lie far
## away. Each kind is one drawing order, however many there are. Nobody here has a node, a skeleton or a paint of their own:
## the movements lie in a picture, the shader bends the bodies by it, and everything that differs is twenty numbers for each.
##
##   many.setup(lib); while many.warm(): pass          # reads and bakes, a piece at a time
##   many.can(kind, look, act)                          # is there a light body for this one, in what they do now?
##   many.show_one(id, kind, look, at, high, facing, act, live)   # in every step (0.05 s) for each of them
##   many.aura(id, much), many.snowed(id, v)            # as in figure.gd
##   many.done()                                        # after the last one of the step
##   many.share(0..1)                                   # in every picture: how far the step is. The card does the rest
##   many.take(id, figure), many.give(id, figure)       # from the full body and back, in the middle of a stride
##   many.fade_out(id), many.drop(id), many.forget()
##
## Gait, lean, size and pace are worked out as in figure.gd, so nobody walks differently on this side of the change.

const STEP := 0.05
const RATE := 20.0				# pictures of a movement for each second of it. Between two the shader goes evenly
const WIDE := 20				# numbers for each body
const BONES := 22
const ALIVE := ["idle", "walk", "run_scared", "cower"]
const LIES := "lies"			# the end of a fall, with the middle of the body where the rules have the person
const FADE := 0.22				# seconds from one movement into the next, as in figure.gd
const DEAD_ACTS := ["stand", "wander", "come", "hurry", "run", "lie", "fall", "down"]
const ALIVE_ACTS := ["stand", "walk", "run", "cower", ""]
const ROOM := 1.4				# metres around somebody that their body may need

## Who is on which side, and how far along.
class One:
	var id := ""
	var kind := {}				# who draws them
	var slot := 0
	var dead := false
	var gait := []
	var stand := ""
	var size := 1.0
	var size_byte := 0.0
	var odd := 0.0
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var ya := 0.0
	var yb := 0.0
	var fa := 0.0
	var fb := 0.0
	var went := 0.0				# metres in this step
	var speed := 0.0
	var movement := ""
	var clip := ""
	var first := 0.0			# its first row, how many there are, how fast they go and how that follows the pace
	var count := 1.0
	var rate := 0.0
	var per := 0.0
	var phase := 0.0			# in pictures of the movement
	var phase_a := 0.0
	var old := 0.0				# the row they come from, while one movement goes over into the next
	var blend := 1.0
	var blend_a := 1.0
	var ghost := 0.0
	var ghost_a := 0.0
	var shade := 0.0
	var live := true
	var gone := false
	var much := 0.0				# of the light around them
	var want := 0.0
	var snow := 0.0
	var lean := 0.0				# three small angles in one number
	var coat := -1.0
	var still := 0				# steps in which nothing changed

static var _made := {}			# meshes, the picture of the movements and the paints, for everybody

var lib
var people						# people.gd
var figure						# figure.gd, for its rules on who wears what
var numbers := {"many": 0, "step": 0, "orders": 0}		# for whoever measures
var _ones := {}
var _kinds := {}				# body -> {ones, buffer, dirty, all}
var _much := 0.0
var _sheets := []
var _share := 1.0
var _shown := -1.0


func setup(lib_) -> void:
	lib = lib_
	name = "Many"
	figure = lib.of("body_yard/figure")
	figure._find_people(lib)
	people = figure._people


## Reads one more piece. False once all is there, or if this computer can't: then everybody keeps the full body.
func warm() -> bool:
	if _made.get("ready", false) or _made.get("none", false):
		return false
	if RenderingServer.get_current_rendering_method() == "gl_compatibility" or not FileAccess.file_exists(people.folder.path_join("many.glb")):
		_made.none = true
		return false
	if not _made.has("todo"):
		_read_bodies()
		return not _made.get("none", false)
	if _made.todo.is_empty():
		_finish()
		return false
	_bake(_made.todo.pop_back())
	return true


func is_ready() -> bool:
	return _made.get("ready", false)


## Whom a light body can stand in for, in what they do at the moment. Who has just been struck, holds somebody or gets up
## needs the full one.
func can(kind: String, look: Dictionary, act: String) -> bool:
	if not is_ready() or look.get("sits", false) or look.get("sheet", false) or look.get("tin", false) or look.get("blanket", false):
		return false
	var dead: bool = figure_is_dead(kind)
	if dead:
		return act in DEAD_ACTS
	return kind == "person" and act in ALIVE_ACTS and look.get("weapon") == null and str(look.get("holds", "")) == "" and str(look.get("pack", "")) == "" and str(look.get("vest", "")) == "" and not look.get("torch", false)


## Is there a light body for this very person?
func knows(kind: String, look: Dictionary, id: String) -> bool:
	return is_ready() and _made.bodies.has(figure.body_of(kind, look, id)[0])


static func figure_is_dead(kind: String) -> bool:
	return kind == "infected" or kind.begins_with("stander") or kind == "liar"


func has(id: String) -> bool:
	return _ones.has(id)


func show_one(id: String, kind: String, look: Dictionary, at: Vector2, high: float, facing: float, act: String, live := true) -> void:
	var o: One = _ones.get(id)
	if o == null:
		o = _come(id, kind, look, at, high, facing, act)
		if o == null:
			return
	o.a = o.a.lerp(o.b, _share)
	o.ya = lerpf(o.ya, o.yb, _share)
	o.fa = lerp_angle(o.fa, o.fb, _share)
	o.went = at.distance_to(o.b)
	o.b = at
	o.yb = high
	o.fb = o.fa + angle_difference(o.fa, facing)
	o.gone = false
	o.live = live
	o.movement = act


func aura(id: String, much: float) -> void:
	if _ones.has(id):
		_ones[id].want = much * figure.FAINT


## The colour of that light, one for all.
func aura_colour(c: Color) -> void:
	for m in _made.get("glows", []):
		m.set_shader_parameter("tint", c)


func snowed(id: String, v: float) -> void:
	if _ones.has(id):
		_ones[id].snow = snappedf(v, 0.05) * 0.68


func fade_out(id: String) -> void:
	if _ones.has(id):
		_ones[id].gone = true


func drop(id: String) -> void:
	var o: One = _ones.get(id)
	if o == null:
		return
	var k: Dictionary = o.kind
	var other: One = k.ones.pop_back()
	if other != o:				# the last one takes the free place
		other.slot = o.slot
		other.still = 0
		k.ones[o.slot] = other
	k.dirty = true
	_ones.erase(id)


func forget() -> void:
	for id in _ones.keys():
		drop(id)
	done()


## Everybody goes on by one step.
func done(dt := STEP) -> void:
	var start := Time.get_ticks_usec()
	var quick := 1.0 - exp(-dt * 10.0)
	var gone := []
	for k in _kinds.values():
		var low := Vector3.INF
		var high := -Vector3.INF
		var buffer: PackedFloat32Array = k.buffer
		if buffer.size() < k.ones.size() * WIDE:
			buffer.resize(k.ones.size() * WIDE * 2)
			k.buffer = buffer
		for o: One in k.ones:
			var p := Vector3(o.b.x, o.yb, o.b.y)
			low = low.min(p)
			high = high.max(p)
			if o.gone and o.ghost <= 0.0:
				gone.append(o.id)
			elif _go_on(o, dt, quick):
				_write(o, buffer)
				k.dirty = true
		if k.dirty:
			k.dirty = false
			_hand_over(k, AABB(low, high - low))
	for id in gone:
		drop(id)
	_share = 0.0
	numbers.many = _ones.size()
	numbers.step = Time.get_ticks_usec() - start


func share(v: float) -> void:
	_share = v
	if v == _shown:
		return
	_shown = v
	for m in _made.get("paints", []):
		m.set_shader_parameter("share", v)


## Where somebody is drawn at the moment.
func place(id: String) -> Vector2:
	return _ones[id].a.lerp(_ones[id].b, _share) if _ones.has(id) else Vector2.INF


## The full body `fig` was drawn until now, and from here on the light one is: the same foot stays in front.
func take(id: String, fig) -> void:
	var o: One = _ones.get(id)
	if o == null or fig._player == null:
		return
	o.speed = fig._speed
	o.ghost = fig._ghost
	o.ghost_a = o.ghost
	o.shade = fig._shade
	o.much = fig._much
	o.snow = fig._snow * 0.68
	if o.movement in ["lie", "fall", "down"]:
		_begin(o, LIES, false)
	elif _made.clips.has(fig._clip):
		o.clip = fig._clip
		_keep(o)
		o.phase = fig._player.current_animation_position * RATE * _stretch(o.clip)
	o.phase_a = o.phase
	o.blend = 1.0
	o.blend_a = 1.0
	o.still = 0


## The other way round: `fig` has just been made for the same person and goes on where the light body is now. The light
## one is gone after this.
func give(id: String, fig) -> void:
	var o: One = _ones.get(id)
	if o == null:
		return
	fig._speed = o.speed
	fig._ghost = o.ghost
	fig._set_all("ghost", o.ghost)
	fig._shade = o.shade
	fig._set_all("shade", o.shade)
	if fig._player != null and fig._player.has_animation(o.clip):
		fig._play(o.clip, 0.0)
		fig._player.seek(fmod(lerpf(o.phase_a, o.phase, _share), _made.clips[o.clip][1]) / (RATE * _stretch(o.clip)), true)
	drop(id)


# ------------------------------------------------------------------ how they go

func _come(id: String, kind: String, look: Dictionary, at: Vector2, high: float, facing: float, act: String) -> One:
	var body: Array = figure.body_of(kind, look, id)
	if not is_ready() or not _made.bodies.has(body[0]):
		return null
	var about: Dictionary = people.about.people[body[0]]
	var o := One.new()
	o.dead = figure_is_dead(kind)
	o.odd = (absi(hash(id)) % 1000) / 1000.0
	o.size = figure.size * (0.96 + 0.08 * o.odd) * float(about.get("scale", 1.0))
	if o.dead:
		var n := absi(hash(id))
		var all: Dictionary = people.about.get("gaits", {})
		var may: Array = about.get("gaits", all.keys().filter(func(k): return not k.begins_with("old_")))
		o.gait = all["reach" if kind == "liar" else may[n % may.size()]]
		o.stand = about.get("clips", {}).get("stand", "stand")
		o.lean = _three((((n / 7) % 100) / 99.0 - 0.4) * 0.2, (((n / 11) % 100) / 99.0 - 0.5) * 0.16, (((n / 13) % 100) / 99.0 - 0.5) * 0.2)
	if body[1].a > 0.5:
		var c: Color = body[1].srgb_to_linear()
		c = Color(sqrt(c.r), sqrt(c.g), sqrt(c.b))			# finer steps in the dark
		o.coat = _bytes(c.r, c.g, c.b)
	o.a = at
	o.b = at
	o.ya = high
	o.yb = high
	o.fa = facing
	o.fb = facing
	o.movement = act
	o.kind = _kind(body[0])
	o.slot = o.kind.ones.size()
	o.kind.ones.append(o)
	o.id = id
	o.size_byte = roundf((o.size - 0.7) * 255.0)
	o.size = o.size_byte / 255.0 + 0.7
	_ones[id] = o
	_begin(o, _clip_now(o), false)
	return o


func _clip_now(o: One) -> String:
	var goes := o.speed > 0.12
	if o.dead:
		match o.movement:
			"wander":
				return o.gait[0] if goes else o.stand
			"come":
				return o.gait[1]
			"hurry", "run":
				return o.gait[2]
			"lie", "fall", "down":
				return LIES
		return o.gait[0] if goes and o.movement != "stand" else o.stand
	if o.movement == "cower":
		return "cower"
	return "idle" if not goes else "run_scared" if o.movement == "run" or o.speed > 2.6 else "walk"


func _begin(o: One, clip: String, softly := true) -> void:
	if not _made.clips.has(clip):
		clip = "stand" if o.dead else "idle"
	var c: Array = _made.clips[clip]
	var along := o.odd
	if o.clip != "":
		var from: Array = _made.clips[o.clip]
		if softly and not (o.dead and people.pace.get(clip, 0.0) > 0.0):
			along = 0.0
		elif o.dead and people.pace.get(o.clip, 0.0) > 0.0:
			along = fmod(o.phase, from[1]) / from[1]
		if softly:
			o.old = from[0] + floorf(fmod(o.phase, from[1]))
			o.blend = 0.0
			o.blend_a = 0.0
	o.clip = clip
	_keep(o)
	o.phase = along * c[1] if c[1] > 1 else 0.0
	o.phase_a = o.phase


## What doesn't change while a movement goes on.
func _keep(o: One) -> void:
	var c: Array = _made.clips[o.clip]
	var pace: float = people.pace.get(o.clip, 0.0)
	o.first = c[0]
	o.count = c[1]
	o.rate = RATE * c[2]
	o.per = 1.0 / (pace * o.size) if pace > 0.0 else 0.0


## A movement has a whole number of pictures, so its rate is a little off.
func _stretch(clip: String) -> float:
	return _made.clips[clip][2]


## One step. False if they look exactly as before.
func _go_on(o: One, dt: float, quick: float) -> bool:
	var drawn := lerpf(o.phase_a, o.phase, _share)
	o.phase_a = o.phase
	o.blend_a = o.blend
	o.ghost_a = o.ghost
	if o.live and not o.gone:
		o.speed += (minf(o.went / dt, 7.0) - o.speed) * quick
		var clip := _clip_now(o)
		if clip != o.clip:
			_begin(o, clip)
			drawn = o.phase
		var moves := o.count > 1.0
		if moves:
			var whole := floorf(o.phase / o.count) * o.count
			o.phase -= whole
			o.phase_a = drawn - whole
			o.phase += dt * o.rate * (clampf(o.speed * o.per, 0.15, 2.2) if o.per > 0.0 else 1.0)
		if o.blend == 1.0 and o.ghost == 1.0 and o.shade == 0.0 and o.much == o.want:		# nearly everybody, nearly always
			if moves or o.went > 0.0 or o.fa != o.fb:
				o.still = 0
				return true
			o.still += 1
			return o.still < 3
		o.blend = minf(1.0, o.blend + dt / FADE)
	o.ghost = move_toward(o.ghost, 0.0 if o.gone else 1.0, dt * (3.0 if o.gone else 7.0))
	var shade := 0.0 if o.live else 1.0
	o.shade = move_toward(o.shade, shade, dt * 5.0)
	var much := o.want if o.live and not o.gone else 0.0
	o.much = move_toward(o.much, much, dt * 7.0)
	o.still = o.still + 1 if o.ghost == o.ghost_a and o.shade == shade and o.much == much and o.blend == o.blend_a and o.a == o.b and not o.live else 0
	return o.still < 3


func _write(o: One, b: PackedFloat32Array) -> void:
	var i := o.slot * WIDE
	b[i] = o.a.x
	b[i + 1] = o.a.y
	b[i + 2] = o.ya
	b[i + 3] = o.fa
	b[i + 4] = o.b.x
	b[i + 5] = o.b.y
	b[i + 6] = o.yb
	b[i + 7] = o.fb
	b[i + 8] = o.lean if o.clip != LIES else 8421504.0			# lying there nobody leans
	b[i + 9] = o.coat
	b[i + 10] = o.size_byte + roundf(o.snow * 255.0) * 256.0 + roundf(o.shade * 255.0) * 65536.0
	b[i + 11] = roundf(o.ghost_a * 255.0) + roundf(o.ghost * 255.0) * 256.0 + roundf(o.much * 255.0) * 65536.0
	b[i + 12] = o.first
	b[i + 13] = o.count
	b[i + 14] = o.phase_a
	b[i + 15] = o.phase
	b[i + 16] = o.old
	b[i + 17] = o.blend_a
	b[i + 18] = o.blend
	b[i + 19] = 0.0


static func _bytes(x: float, y: float, z: float) -> float:
	return roundf(clampf(x, 0.0, 1.0) * 255.0) + roundf(clampf(y, 0.0, 1.0) * 255.0) * 256.0 + roundf(clampf(z, 0.0, 1.0) * 255.0) * 65536.0


static func _three(x: float, y: float, z: float) -> float:
	return roundf(x * 512.0 + 128.0) + roundf(y * 512.0 + 128.0) * 256.0 + roundf(z * 512.0 + 128.0) * 65536.0


# ------------------------------------------------------------------ what draws them

func _kind(body: String) -> Dictionary:
	if _kinds.has(body):
		return _kinds[body]
	var k := {"name": body, "ones": [], "buffer": PackedFloat32Array(), "dirty": false, "all": []}
	var dead: bool = people.about.people[body].get("infected", false)
	var paint: ShaderMaterial = _made.dead if dead else _made.alive
	k.all.append(_new_node(body, _made.bodies[body], paint, _made.glow if dead else null, true))
	if _made.has("spot"):		# the soft shadow under a covered sky
		k.all.append(_new_node(body + "_under", _made.flat, _made.spot, null, false))
	_kinds[body] = k
	return k


func _new_node(called: String, mesh: Mesh, paint: Material, over: Material, shadow: bool) -> MultiMeshInstance3D:
	var n := MultiMeshInstance3D.new()
	n.name = called
	n.multimesh = MultiMesh.new()
	n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	n.multimesh.use_colors = true
	n.multimesh.use_custom_data = true
	n.multimesh.mesh = mesh
	n.material_override = paint
	n.material_overlay = over
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.top_level = true			# their places are those of the world
	add_child(n)
	return n


## `box`: as small as it can be, or the sun's shadows would have to cover the whole land.
func _hand_over(k: Dictionary, box: AABB) -> void:
	var count: int = k.ones.size()
	var b: PackedFloat32Array = k.buffer.slice(0, count * WIDE)
	box = box.grow(ROOM)
	box.size.y += 1.0
	for n: MultiMeshInstance3D in k.all:
		n.visible = count > 0
		if count == 0:
			continue
		n.multimesh.custom_aabb = box
		if n.multimesh.instance_count != count:
			n.multimesh.instance_count = count
		n.multimesh.buffer = b


# ------------------------------------------------------------------ made once

func _read_bodies() -> void:
	var one: Node3D = people._read("many.glb")
	_made.todo = []
	if one == null:
		_made.none = true
		return
	var skeleton: Skeleton3D = people._first(one, "Skeleton3D")
	_made.bodies = {}
	_made.names = []
	for i in skeleton.get_bone_count():
		_made.names.append(skeleton.get_bone_name(i))
	_made.parents = range(skeleton.get_bone_count()).map(func(i): return skeleton.get_bone_parent(i))
	_made.rests = range(skeleton.get_bone_count()).map(func(i): return skeleton.get_bone_rest(i))
	_made.back = []				# from the body as it was built to each bone
	for i in skeleton.get_bone_count():
		_made.back.append(skeleton.get_bone_global_rest(i).affine_inverse())
	var spine: int = _made.names.find("Spine")
	var upper := []
	for i in _made.names.size():
		var up: bool = i == spine
		var p: int = _made.parents[i]
		while p >= 0 and not up:
			up = p == spine
			p = _made.parents[p]
		upper.append(1.0 if up else 0.0)
	for m: MeshInstance3D in one.find_children("*", "MeshInstance3D", true, false):
		_made.bodies[str(m.name)] = _light_mesh(m, upper)
	one.free()
	_made.rows = PackedFloat32Array()
	_made.count = 0
	_made.clips = {}			# movement -> [first row, how many, how much faster than RATE]
	var want := {}
	for c in ALIVE:
		want[c] = true
	for g in people.about.get("gaits", {}).values():
		for c in g:
			want[c] = true
	for p in people.about.people.values():
		if p.get("infected", false):
			want[p.get("clips", {}).get("stand", "stand")] = true
	_made.todo = want.keys().filter(func(c): return people.clips.has_animation(c)) + [LIES]


## Two bones for each point are enough from far away. They go along as a colour, because nothing here has a skeleton.
func _light_mesh(from: MeshInstance3D, upper: Array) -> ArrayMesh:
	var old := from.mesh.surface_get_arrays(0)
	var bones = old[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = old[Mesh.ARRAY_WEIGHTS]
	var count: int = old[Mesh.ARRAY_VERTEX].size()
	var each := weights.size() / count
	var own := PackedByteArray()
	own.resize(count * 4)
	var to := []
	for b in from.skin.get_bind_count():
		var called := from.skin.get_bind_name(b)
		to.append(_made.names.find(called) if called != &"" else from.skin.get_bind_bone(b))
	for v in count:
		var a := 0
		var b := 0
		var wa := 0.0
		var wb := 0.0
		for i in each:
			var w := weights[v * each + i]
			if w > wa:
				b = a
				wb = wa
				a = to[bones[v * each + i]]
				wa = w
			elif w > wb:
				b = to[bones[v * each + i]]
				wb = w
		var s := wa / maxf(wa + wb, 0.001)
		own[v * 4] = a
		own[v * 4 + 1] = b
		own[v * 4 + 2] = roundi(s * 255.0)
		own[v * 4 + 3] = roundi((s * upper[a] + (1.0 - s) * upper[b]) * 255.0)
	var now := []
	now.resize(Mesh.ARRAY_MAX)
	for i in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
		now[i] = old[i]
	now[Mesh.ARRAY_CUSTOM0] = own
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, now, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


## One movement: for each of its pictures a row, and in it three points for each bone and three for where the spine is.
func _bake(clip: String) -> void:
	var a: Animation = people.clips.get_animation("fall" if clip == LIES else clip)
	var count := 1 if clip == LIES else maxi(2, roundi(a.length * RATE))
	_made.clips[clip] = [_made.count, count, count / (a.length * RATE)]
	var turn := []				# for each bone its two tracks
	var goes := []
	for n in _made.names:
		turn.append(a.find_track(NodePath("Skeleton3D:" + n), Animation.TYPE_ROTATION_3D))
		goes.append(a.find_track(NodePath("Skeleton3D:" + n), Animation.TYPE_POSITION_3D))
	var spine: int = _made.names.find("Spine")
	var out := PackedFloat32Array()
	for f in count:
		var t: float = a.length if clip == LIES else a.length * f / count
		var all := []
		for i in _made.names.size():
			var rest: Transform3D = _made.rests[i]
			var own := Transform3D(Basis(a.rotation_track_interpolate(turn[i], t)) if turn[i] >= 0 else rest.basis, a.position_track_interpolate(goes[i], t) if goes[i] >= 0 else rest.origin)
			if clip == LIES and _made.names[i] == "Hips":
				own.origin *= Vector3(0, 1, 0)
			all.append(own if _made.parents[i] < 0 else all[_made.parents[i]] * own)
		for i in BONES + 1:
			var x: Transform3D = all[spine] if i == BONES else all[i] * _made.back[i]
			for r in 3:
				out.append_array([x.basis.x[r], x.basis.y[r], x.basis.z[r], x.origin[r]])
	_made.rows.append_array(out)
	_made.count += count


func _finish() -> void:
	var shaders = lib.of("body_yard/shaders")
	var small = lib.of("body_yard/small")
	var walks := Image.create_from_data((BONES + 1) * 3, _made.count, false, Image.FORMAT_RGBAF, _made.rows.to_byte_array())
	walks.convert(Image.FORMAT_RGBAH)
	_made.walks = ImageTexture.create_from_image(walks)
	_made.erase("rows")
	var file: String = people.folder.path_join("many_rime.jpg" if shaders.in_game else "many.jpg")
	var bytes := FileAccess.get_file_as_bytes(file)
	var clothes: Texture2D = small.of(people.folder.path_join(small.name_of(file.get_file())), bytes)
	if clothes == null:
		var i := Image.new()
		i.load_jpg_from_buffer(bytes)
		i.generate_mipmaps()
		clothes = ImageTexture.create_from_image(i)
	_made.paints = []
	for who in ["dead", "alive"]:
		var m := _paint(shaders.many("person"))
		m.set_shader_parameter("colour", clothes)
		m.set_shader_parameter("filthy", 0.0 if who == "alive" else 0.5 if shaders.in_game else 1.0)
		_made[who] = m
	var first := _paint(shaders.many("glow_keep"))
	first.render_priority = 2
	var last := first
	_made.glows = []
	var like: ShaderMaterial = shaders.glow().next_pass			# as many skins as anybody else has, and as wide
	while like != null:
		var m := _paint(shaders.many("glow"))
		m.render_priority = like.render_priority
		m.set_shader_parameter("wide", like.get_shader_parameter("wide"))
		m.set_shader_parameter("share_of", like.get_shader_parameter("share"))
		m.set_shader_parameter("tint", Color("#d8392e"))
		last.next_pass = m
		last = m
		_made.glows.append(m)
		like = like.next_pass
	_made.glow = first
	if not shaders.in_game:
		_made.spot = _paint(shaders.many("spot"))
		var p := PlaneMesh.new()
		p.size = Vector2(1.25, 1.25)
		_made.flat = p
	_made.ready = true


func _paint(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("walks", _made.walks)
	_made.paints.append(m)
	return m
