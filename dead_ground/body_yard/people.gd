extends RefCounted
## Loads our people (art/people): bodies, the movements that fit all of them, and what they hold. The files are read as
## they are, without Godot's import, so that it works the same from a folder of mods.
## A body's face looks to +Z, the Yard's people to -Z, so whoever puts one up turns it round.

const PLACES := "Skeleton3D:"

var far_south := false
var folder := ""
var about := {}
var packs := {}				# art/people/packs.json: the backpacks and where they hang on whom
var clips := AnimationLibrary.new()
var pace := {}				# clip -> metres a second at which the feet stay where they are
var K
var _made := {}				# body -> scene
var _held := {}
var _vests := {}
var _shader: Shader
var _simple := {}			# body -> [mesh, skin], for a look from far away
var _in_game := false
var _small


## Is there anything at all?
func setup(lib) -> bool:
	K = lib.of("body_yard/kit")
	_small = lib.of("body_yard/small")
	folder = lib.folder.path_join("art/people")
	about = lib.json("art/people/people")
	if about.is_empty():
		return false
	# whoever wears a backpack has another body: straps in front, the back free
	packs = lib.json("art/people/packs")
	for who in packs.get("people", {}):
		if about.people.has(who):
			about.people[who + "_pack"] = about.people[who].duplicate()
			if who in packs.get("same_picture", []):
				about.people[who + "_pack"].paint = who
	_shader = lib.of("body_yard/shaders").of("person")
	_in_game = lib.of("body_yard/shaders").in_game
	for f in about.movements:
		_take_clips(_read(f))
	return clips.get_animation_list().size() > 0


func knows(who: String) -> bool:
	return about.people.has(who)


## The first of a kind takes a moment, all others are copies of it.
func make_ready(who: String) -> bool:
	if _made.has(who):
		return _made[who] != null
	_made[who] = null
	var one := _read(who + ".glb")
	if one == null:
		return false
	var skeleton: Skeleton3D = _first(one, "Skeleton3D")
	var body: MeshInstance3D = _first(one, "MeshInstance3D")
	if skeleton == null or body == null:
		one.free()
		return false
	var paint: String = about.people[who].get("paint", "")		# the same person with room for a backpack: wears the same picture
	if paint != "" and make_ready(paint):
		var other: Node3D = _made[paint].instantiate()
		body.mesh.surface_set_material(0, (_first(other, "MeshInstance3D") as MeshInstance3D).mesh.surface_get_material(0))
		other.free()
	else:
		body.mesh.surface_set_material(0, _paint(who, body, _in_game and FileAccess.file_exists(folder.path_join(who + "_rime.jpg"))))
	body.name = "Body"
	# bones move out of the mesh's own box, above all when somebody lies down
	body.custom_aabb = AABB(Vector3(-1.4, -0.5, -1.8), Vector3(2.8, 2.9, 3.6))
	skeleton.name = "Skeleton3D"
	for p in one.find_children("*", "AnimationPlayer", true, false):
		p.free()
	for n in one.find_children("*", "", true, false):
		n.owner = null
	if skeleton.get_parent() != one:
		skeleton.reparent(one, false)
	one.scale = Vector3.ONE * float(about.people[who].get("scale", 1.0))
	one.rotation.y = PI
	var player := AnimationPlayer.new()
	player.name = "Player"
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	one.add_child(player)
	player.root_node = NodePath("..")
	player.add_animation_library("", clips)
	for n in one.find_children("*", "", true, false):
		n.owner = one
	var scene := PackedScene.new()		# kept as a scene, because a node outside of the tree would stay behind at the end
	if scene.pack(one) == OK:
		_made[who] = scene
	one.free()
	return _made[who] != null


## `far_south`: also the oldest infected, whom nobody meets before the south (11 MB of pictures on the card for each body).
func one_more() -> bool:
	for who in about.people:
		if about.people[who].get("waits", false) and not far_south:
			continue
		if not _made.has(who) and (_in_game or not about.people[who].get("defilade", false)):
			make_ready(who)
			if _in_game:
				simple(who)
			return true
	return false


func _paint(who: String, body: MeshInstance3D, rime: bool) -> ShaderMaterial:
	var old: BaseMaterial3D = body.get_active_material(0)
	var m := ShaderMaterial.new()
	m.shader = _shader
	var colour: Texture2D = old.albedo_texture
	if rime:					# in Defilade white snow on them melts into the white of the ground
		var bytes := FileAccess.get_file_as_bytes(folder.path_join(who + "_rime.jpg"))
		var ready: Texture2D = _small.of(folder.path_join(_small.name_of(who + "_rime.jpg")), bytes)
		var i := Image.new()
		if ready != null:
			colour = ready
		elif i.load_jpg_from_buffer(bytes) == OK:
			colour = ImageTexture.create_from_image(i)
	m.set_shader_parameter("colour", _with_small_ones(colour, false))
	m.set_shader_parameter("bumps", _with_small_ones(old.normal_texture, true))
	m.set_shader_parameter("has_bumps", old.normal_texture != null)
	m.set_shader_parameter("filthy", (0.5 if _in_game else 1.0) if about.people[who].get("infected", false) else 0.0)
	return m


## The same body with an eighth of the triangles, for the same bones: [mesh, skin], or [] if there is none.
func simple(who: String) -> Array:
	if not _simple.has(who):
		_simple[who] = []
		if FileAccess.file_exists(folder.path_join(who + "_far.glb")):
			var one := _read(who + "_far.glb")
			var body: MeshInstance3D = _first(one, "MeshInstance3D") if one != null else null
			if body != null and body.skin != null:
				body.mesh.surface_set_material(0, _paint(who, body, false))
				_simple[who] = [body.mesh, body.skin]
			if one != null:
				one.free()
	return _simple[who]


## A new body, or null: then there is none, and the figure made of shapes stays.
func person(who: String) -> Node3D:
	return _made[who].instantiate() if knows(who) and make_ready(who) else null


## How this person wears this backpack: {"at", "own_at", "lie_tilt", "lie_tilt_lift"}, {} if nobody drew that.
func worn(who: String, pack: String) -> Dictionary:
	return packs.get("people", {}).get(who, {}).get(pack, {})


## The same with a vest below it, or with the vest alone (`pack` ""): the back is thicker then. {} if nobody drew that.
func over_vest(who: String, pack: String) -> Dictionary:
	return packs.get("people", {}).get(who, {}).get("over_vest", {}).get(pack if pack != "" else "none", {})


## A vest that moves with the bones: [[mesh, skin] of the vest, the same of a backpack's straps over it], [] if there is none.
func vest(id: String) -> Array:
	if not _vests.has(id):
		_vests[id] = []
		if id in packs.get("vests", []) and FileAccess.file_exists(folder.path_join(id + "_worn.glb")):
			var one := _read(id + "_worn.glb")
			for n in ["Vest", "Straps"]:
				var m := one.find_child(n, true, false) as MeshInstance3D if one != null else null
				if m != null:
					_vests[id].append([_painted(m.mesh), m.skin])
			if one != null:
				one.free()
	return _vests[id]


## What can lie on the ground as a model of its own.
func lies(id: String) -> bool:
	return id in packs.get("packs", []) or id in packs.get("vests", []) or id in packs.get("lies", [])


## How a clip holds some bones at its beginning: bone -> how it is turned.
func pose(clip: String, bones: Array) -> Dictionary:
	var out := {}
	if not clips.has_animation(clip):
		return out
	var a := clips.get_animation(clip)
	for b in bones:
		var t := a.find_track(NodePath(PLACES + b), Animation.TYPE_ROTATION_3D)
		if t >= 0:
			out[b] = a.rotation_track_interpolate(t, 0.0)
	return out


## The place of a tool below a hand.
func grip(which: String) -> Transform3D:
	var c: Array = about[which]
	var v := func(i: int) -> Vector3: return Vector3(c[i][0], c[i][1], c[i][2])
	return Transform3D(Basis(v.call(0), v.call(1), v.call(2)), v.call(3))


## A tool that is a file of its own here: torch, rifle, machinegun. Null if there is none.
func tool(id: String) -> Mesh:
	if not _held.has(id):
		_held[id] = null
		if FileAccess.file_exists(folder.path_join(id + ".glb")):
			var one := _read(id + ".glb")
			var m: MeshInstance3D = _first(one, "MeshInstance3D") if one != null else null
			if m != null:
				_held[id] = _painted(m.mesh)
			if one != null:
				one.free()
	return _held[id]


# ------------------------------------------------------------------ files

func _painted(mesh: Mesh) -> Mesh:
	for i in mesh.get_surface_count():
		var old := mesh.surface_get_material(i) as BaseMaterial3D
		var m := ShaderMaterial.new()
		m.shader = _shader
		var t: Texture2D = old.albedo_texture if old != null else null
		if t == null:
			var one := Image.create(1, 1, false, Image.FORMAT_RGB8)
			one.fill(old.albedo_color if old != null else Color("#3c4145"))
			t = ImageTexture.create_from_image(one)
		m.set_shader_parameter("colour", _with_small_ones(t, false))
		mesh.surface_set_material(i, m)
	return mesh


func _take_clips(from: Node3D) -> void:
	if from == null:
		return
	var player: AnimationPlayer = _first(from, "AnimationPlayer")
	for n in player.get_animation_list():
		var a: Animation = player.get_animation(n).duplicate(true)
		for t in a.get_track_count():
			var path := str(a.track_get_path(t))
			a.track_set_path(t, NodePath(PLACES + (path.get_slice(":", 1) if ":" in path else path.get_file())))
		var more: Dictionary = about.clips.get(str(n), {})
		a.loop_mode = Animation.LOOP_LINEAR if more.get("loop", false) else Animation.LOOP_NONE
		pace[str(n)] = absf(float(more.get("metres_a_second", 0.0) if more.get("metres_a_second") != null else 0.0))
		clips.add_animation(n, a)
	from.free()


func _read(file: String) -> Node3D:
	var bytes := FileAccess.get_file_as_bytes(folder.path_join(file))
	var own: Array = [_small.of(folder.path_join(_small.name_of(file)), bytes), _small.of(folder.path_join(_small.name_of(file, true)), bytes)]
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED if own[0] == null else GLTFState.HANDLE_BINARY_IMAGE_MODE_DISCARD_TEXTURES
	var document := GLTFDocument.new()
	if bytes.is_empty() or document.append_from_buffer(bytes, "", state) != OK:
		push_warning("Dead Ground: art/people/%s can't be read" % file)
		return null
	var one := document.generate_scene(state, 30) as Node3D
	if own[0] != null:
		for m: MeshInstance3D in one.find_children("*", "MeshInstance3D", true, false):
			for i in m.mesh.get_surface_count():
				var paint := m.mesh.surface_get_material(i) as BaseMaterial3D
				if paint != null:
					paint.albedo_texture = own[0]
					paint.normal_texture = own[1]
	return one


## Pictures read this way come without smaller copies of themselves, and from above they would flicker.
func _with_small_ones(t: Texture2D, bumps: bool) -> Texture2D:
	if t == null or (t is ImageTexture and t.get_format() >= Image.FORMAT_DXT1):		# that one has them already
		return t
	var image := t.get_image()
	if image == null or image.has_mipmaps():
		return t
	image.generate_mipmaps(bumps)
	return ImageTexture.create_from_image(image)


func _first(under: Node, kind: String) -> Node:
	var all := under.find_children("*", kind, true, false)
	return all[0] if all.size() > 0 else null
