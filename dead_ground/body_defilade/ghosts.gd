extends RefCounted
## Whoever was seen before stands there as they were seen last, in the remembered tone, until their place is looked at
## again. Which of our people that is, rules/memory.gd decides. Soldiers and vehicles of the battle around, of which the
## rules know nothing, are remembered here by themselves. And whoever isn't seen isn't shown.
##
## A copy has the same meshes and stands still. Its bones are the ones that were drawn last, taken from the graphics
## server, because what the game does to a pose at the very end is to be found nowhere else.

const SHADES := 5.0          # as in body_yard/figure.gd: how fast somebody goes over into memory,
const FADES := 3.0           # and how fast a copy goes
const LATE := -48            # after the remembered picture
const EACH := 12             # of the battle around in one picture
const HOLDS := 0.25          # seconds they are still shown, or they would flicker at a corner

var names
var body
var host: Node3D
var night := false           # as in sight.gd. Before `setup`
var took := 0                # microseconds of the last copy, for whoever measures

var _copies := {}            # key -> {node, parts, bones, shade, ghost, on, at}
var _around := {}            # soldier or vehicle -> when it was seen last, or -1 while it is hidden
var _list := []
var _next := 0
var _time := 0.0
var _shader: Shader
var _paints := {}            # the game's material -> ours
var _plain: ShaderMaterial


func setup(host_: Node3D, lib, names_, body_) -> void:
	host = host_
	names = names_
	body = body_
	_shader = lib.of("body_defilade/sight").shader(lib, "body_defilade/copy.gdshader")
	_plain = _paint_of(null)


# --- Our own people, with every view -------------------------------------------------------------

func show_view(view: Dictionary, stale: Dictionary) -> void:
	for m in body.with_soldiers():
		var id: String = m.id
		if m.body_of() == null and "wheels" in m:
			m.show(view.seen.has(id))        # crowd.gd shows them, and remembers them, too
			continue
		if body.own_people and m.kind == "hero":
			m.show(false)                    # the soldier is there for the game alone. crowd.gd shows our own person
			continue
		if id == view.me.id or view.seen.has(id):
			m.show(true)
			_drop(id)
			continue
		if m.shown and stale.has(id) and m.body_of() != null and names.can("copies"):
			_copy(id, m.body_of().skeleton())
		m.show(false)
	for id in _copies:
		if id is String and not stale.has(id):
			_drop(id)


# --- In every picture ----------------------------------------------------------------------------

func frame(dt: float, sight) -> void:
	_time += dt
	for id in _copies:
		var c: Dictionary = _copies[id]
		if not c.on and c.ghost <= 0.0:
			continue
		var shade := move_toward(float(c.shade), 1.0, dt * SHADES)
		var ghost := move_toward(float(c.ghost), 1.0 if c.on else 0.0, dt * FADES)
		if shade == c.shade and ghost == c.ghost:
			continue
		c.shade = shade
		c.ghost = ghost
		c.node.visible = ghost > 0.0
		for p in c.parts:
			p[0].set_instance_shader_parameter(&"shade", shade)
			p[0].set_instance_shader_parameter(&"ghost", ghost)
	if names.can("around"):
		_look_around(sight)


## A few in each picture.
func _look_around(sight) -> void:
	if _next >= _list.size():
		_next = 0
		_list = []
		for s in names.game().soldiers + names.game().vehicles:
			if is_instance_valid(s):
				_list.append(s)
		for s in _around.keys():
			if not is_instance_valid(s):
				_around.erase(s)
	if _list.is_empty():
		return _let_copies_go(sight)
	var ours := {}
	for m in body.everybody():
		ours[m] = true
	for i in mini(EACH, _list.size() - _next):
		var s = _list[_next]
		_next += 1
		if not is_instance_valid(s) or ours.has(s):
			continue
		var is_car: bool = not "brain" in s
		var seen: bool = sight.has(body.flat(s.global_position), 3.0 if is_car else 0.3)
		var key: int = s.get_instance_id()
		if seen:
			_around[s] = _time
			_let_see(s, is_car, true)
			_drop(key)
		elif _around.get(s, 0.0) >= 0.0 and _time - _around.get(s, -9.0) > HOLDS:
			if _around.has(s):
				_copy(key, s if is_car or not names.can("copies") else s.skeleton())
			_around[s] = -1.0
			_let_see(s, is_car, false)
		elif _around.has(s) and _around[s] < 0.0:
			_let_see(s, is_car, false)       # the game may have shown them again
	_let_copies_go(sight)


func _let_copies_go(sight) -> void:
	for key in _copies:
		if key is int and _copies[key].on and sight.has(_copies[key].at, 0.0):
			_drop(key)


func _let_see(s, is_car: bool, yes: bool) -> void:
	if is_car or not names.can("hiding"):
		if s.visible != yes:
			s.visible = yes
	else:
		names.script("ui/fog_of_war.gd")._show_man(s, yes)


# --- Copies --------------------------------------------------------------------------------------

func _copy(id, from) -> void:
	if not is_instance_valid(from) or not from.is_inside_tree():
		return
	var start := Time.get_ticks_usec()
	var meshes := []
	_find(from, meshes)
	if meshes.is_empty():
		return
	var c: Dictionary = _copies.get(id, {})
	if c.is_empty():
		c = {"node": Node3D.new(), "parts": [], "bones": []}
		host.add_child(c.node)
		_copies[id] = c
	while c.parts.size() < meshes.size():
		var n := MeshInstance3D.new()
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.node.add_child(n)
		c.parts.append([n, RID()])
	for i in c.parts.size():
		var n: MeshInstance3D = c.parts[i][0]
		n.visible = i < meshes.size()
		if not n.visible:
			continue
		var m: MeshInstance3D = meshes[i]
		if n.mesh != m.mesh:
			n.mesh = m.mesh
		n.global_transform = m.global_transform
		for k in m.mesh.get_surface_count():
			var paint := _paint_of(m.get_active_material(k))
			if n.get_surface_override_material(k) != paint:
				n.set_surface_override_material(k, paint)
		_bones(c.parts[i], m)
	c.shade = 0.0
	c.ghost = 1.0
	c.on = true
	c.at = body.flat(from.global_position)
	c.node.visible = true
	for p in c.parts:
		p[0].set_instance_shader_parameter(&"shade", 0.0)
		p[0].set_instance_shader_parameter(&"ghost", 1.0)
	took = Time.get_ticks_usec() - start


## Only what is to be seen on them.
func _find(n: Node, into: Array) -> void:
	if n is MeshInstance3D and n.mesh != null and n.layers & 1 != 0 and n.mesh.get_surface_count() > 0 and _paint_of(n.get_active_material(0)) != null:
		into.append(n)
	for x in n.get_children():
		if not x is Node3D or x.visible:
			_find(x, into)


## The pose as it was drawn. One of our own on the graphics server for each part, without any node.
func _bones(part: Array, m: MeshInstance3D) -> void:
	var skin := m.get_skin_reference()
	var n := RenderingServer.skeleton_get_bone_count(skin.get_skeleton()) if skin != null else 0
	if n == 0:
		if part[1].is_valid():
			RenderingServer.instance_attach_skeleton(part[0].get_instance(), RID())
		return
	if not part[1].is_valid():
		part[1] = RenderingServer.skeleton_create()
	if RenderingServer.skeleton_get_bone_count(part[1]) != n:
		RenderingServer.skeleton_allocate_data(part[1], n)
	var from := skin.get_skeleton()
	for i in n:
		RenderingServer.skeleton_bone_set_transform(part[1], i, RenderingServer.skeleton_bone_get_transform(from, i))
	RenderingServer.instance_attach_skeleton(part[0].get_instance(), part[1])


func _paint_of(from: Material) -> ShaderMaterial:
	if from != null and _paints.has(from):
		return _paints[from]
	# shadows, glass and marks that hang on somebody are no part of them
	if from is BaseMaterial3D and from.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS] \
			or from is ShaderMaterial and from.shader != null and ("depth_test_disabled" in from.shader.code or "blend_" in from.shader.code and not "blend_mix" in from.shader.code or "ALPHA =" in from.shader.code):
		_paints[from] = null
		return null
	var out := ShaderMaterial.new()
	out.shader = _shader
	out.render_priority = LATE
	out.set_shader_parameter("night_on", 1.0 if night else 0.0)
	if from is BaseMaterial3D:
		if from.albedo_texture != null:
			out.set_shader_parameter("colour", from.albedo_texture)
		out.set_shader_parameter("tint", Color(from.albedo_color, 1.0))
		out.set_shader_parameter("uv_scale", from.uv1_scale)
		out.set_shader_parameter("uv_shift", from.uv1_offset)
	else:
		out.set_shader_parameter("tint", Color(0.55, 0.54, 0.5))
		if from is ShaderMaterial and from.shader != null:
			for u in from.shader.get_shader_uniform_list():
				if ["albedo", "colour", "color"].any(func(w): return w in u.name) and from.get_shader_parameter(u.name) is Texture2D:
					out.set_shader_parameter("colour", from.get_shader_parameter(u.name))
					out.set_shader_parameter("tint", Color.WHITE)
					break
	if from != null:
		_paints[from] = out
	return out


func _drop(id) -> void:
	if _copies.has(id):
		_copies[id].on = false


## A stretch begins again: nothing that was seen counts any more.
func forget() -> void:
	for id in _copies:
		var c: Dictionary = _copies[id]
		for p in c.parts:
			if p[1].is_valid():
				if is_instance_valid(p[0]):
					RenderingServer.instance_attach_skeleton(p[0].get_instance(), RID())
				RenderingServer.free_rid(p[1])
			if is_instance_valid(p[0]):
				p[0].mesh = null         # lets go of the paints first, or the engine asks for one that is gone
		if is_instance_valid(c.node):
			c.node.queue_free()
	_copies = {}
	for s in _around.keys():
		if is_instance_valid(s) and _around[s] < 0.0:
			_let_see(s, not "brain" in s, true)
	_around = {}
	_list = []
	_next = 0


func copies() -> int:
	return _copies.values().filter(func(c): return c.on).size()
