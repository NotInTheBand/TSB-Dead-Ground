extends RefCounted
## Our cars, vans and trucks (art/vehicles, made small by dev/vehicles.py). Each file is read once, and all of a kind that
## stand in the same way share one mesh. What there is no model for gives null, and props.gd draws it from simple shapes.

const PLACE := "art/vehicles/"
const SNOWED := 0.5		# how much lies beside the cover on one that has stood for days
const BURNT := 0.12		# on a burnt one there is no cover, and rust looks through

static var _all := {}		# folder -> one of us, so that props and cars share everything

var K
var about := {}
var _folder := ""
var _small
var _shaders				# shaders.gd
var _files := {}			# "small_car_whole" -> {"parts": {name: [mesh, edge, where]}, "picture"}
var ahead := {}				# file -> what `unpack` made of it on another core, until somebody needs it
var _paints := {}
var _standing := {}			# how one stands -> mesh


static func of(lib):
	if not _all.has(lib.folder):
		var one = lib.of("body_yard/vehicles").new()
		one._setup(lib)
		_all[lib.folder] = one
	return _all[lib.folder]


func _setup(lib) -> void:
	K = lib.of("body_yard/kit")
	_folder = lib.folder.path_join(PLACE)
	_small = lib.of("body_yard/small")
	about = lib.json(PLACE + "vehicles")
	_shaders = lib.of("body_yard/shaders")


## Which model shows a kind from the data, "" for none. What the army drove has its paint.
func model(kind: String, paint := "") -> String:
	if about.is_empty():
		return ""
	if paint == about.army_paint and about.army.has(kind):
		return about.army[kind]
	var m: String = about.kinds.get(kind, kind)
	return m if about.models.has(m) else ""


## Reads what a scene is going to need, so that nothing halts when somebody first sees it.
func ready_for(scene: Dictionary) -> void:
	for c in scene.get("cars", []):
		var m := model(c.get("kind", ""), c.get("look", {}).get("paint", ""))
		if m != "":
			parts(m, "open" if c.get("needs", "") != "" and has_bonnet(m) else c.get("state", "whole"))
			_read(m + "_snow")


## The files for one that stands there, for whoever reads them ahead.
func files_for(kind: String, paint: String, state: String) -> Array:
	var m := model(kind, paint)
	return [] if m == "" else [m + "_" + _state(m, state), m + "_snow"]


## The parts of a model: name -> [mesh, edge, where it is]. {} if the file can't be read.
func parts(m: String, state: String) -> Dictionary:
	return _read(m + "_" + _state(m, state)).get("parts", {})


## Is there one with the bonnet up?
func has_bonnet(m: String) -> bool:
	return "open" in about.models[m].states


func _state(m: String, state: String) -> String:
	var there: Array = about.models[m].states
	return state if state in there else "damaged" if state == "burnt" else "whole"


## The factor from the model to the size in the data.
func scale_to(m: String, wide: float, long: float) -> Vector3:
	var s: Array = about.models[m].size
	var x := wide / float(s[0])
	var z := long / float(s[1])
	return Vector3(x, sqrt(x * z), z)


## How a door stands. `open` null: as the file has it, for wrecks.
func door(m: String, part: String, where: Transform3D, open, boot := false) -> Transform3D:
	if boot and swings(m).has(part):
		var how: Array = swings(m)[part]
		return Transform3D(Basis(Vector3.RIGHT if how[0] == "x" else Vector3.UP, deg_to_rad(float(how[1]))), where.origin)
	if not part.begins_with("door") or open == null:
		return where
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(about.models[m].open.get(part, 0.0))) if open else 0.0), where.origin)


## What swings when somebody opens the boot. {} if nothing does: an open bed, or a model without one.
func swings(m: String) -> Dictionary:
	return about.models[m].get("boot", {}) if about.models.has(m) else {}


## One that stands: a node with one mesh for all of it, a cover of snow included. `turned`: its nose looks along -X.
func standing(m: String, state: String, wide: float, long: float, turned: bool, open, snow: bool, coat := Color(0, 0, 0, 0), boot := false) -> MeshInstance3D:
	var key := "%s %s %s %s %s %s" % [m, state, turned, open, snow, boot]
	if not _standing.has(key):
		_standing[key] = _whole(m, state, turned, open, snow, boot)
	if _standing[key] == null:
		return null
	var n := MeshInstance3D.new()
	n.mesh = _standing[key]
	var s := scale_to(m, wide, long)
	n.scale = Vector3(s.z, s.y, s.x) if turned else s
	K.put(n, "coat", coat)
	return n


func _whole(m: String, state: String, turned: bool, open, snow: bool, boot: bool) -> ArrayMesh:
	var all := parts(m, state)
	if all.is_empty():
		return null
	var turn := Transform3D(Basis(Vector3.UP, PI / 2 if turned else 0.0), Vector3.ZERO)
	var tool := SurfaceTool.new()
	var edge := SurfaceTool.new()
	for p in all:
		var where: Transform3D = turn * door(m, p, all[p][2], open, boot)
		tool.append_from(all[p][0], 0, where)
		edge.append_from(all[p][1], 0, where)
	var out := tool.commit()
	out.surface_set_material(0, material(m, state))
	var cover := _read(m + "_snow") if snow and state != "burnt" else {}
	if not cover.is_empty():
		var white := SurfaceTool.new()
		for p in cover.parts:
			if p == "snow" or not boot:		# what lay on the lid has fallen off
				white.append_from(cover.parts[p][0], 0, turn)
		white.commit(out)
		out.surface_set_material(1, white_paint())
	K._hulls[out] = edge.commit()
	return out


func material(m: String, state: String) -> ShaderMaterial:
	var key := m + "_" + state
	if not _paints.has(key):
		var p: ShaderMaterial = _shaders.paint("vehicle")
		p.set_shader_parameter("colour", _read(m + "_" + _state(m, state)).get("picture"))
		if about.models[m].has("paint") and state != "burnt":
			p.set_shader_parameter("paint", Color(about.models[m].paint))
		p.set_shader_parameter("load_from", about.models[m].get("load", 100.0) if state != "burnt" else 100.0)
		p.set_shader_parameter("burnt", 1.0 if state == "burnt" and _state(m, state) != "burnt" else 0.0)
		_paints[key] = p
	return _paints[key]


## `bare_before`: how far along the car the snow begins.
func white_paint(bare_before := -100.0) -> ShaderMaterial:
	var key := "snow %.2f" % bare_before
	if not _paints.has(key):
		var p: ShaderMaterial = _shaders.paint("vehicle")
		p.set_shader_parameter("is_snow", true)
		p.set_shader_parameter("bare_before", bare_before)
		_paints[key] = p
	return _paints[key]


## The snow on one that has stood: name -> mesh. "snow_boot" lies on the lid of the boot.
func cover(m: String) -> Dictionary:
	var out := {}
	var c := _read(m + "_snow")
	for p in c.get("parts", {}):
		out[p] = c.parts[p][0]
	return out


# ------------------------------------------------------------------ files

## The long half of reading a file. It may be done on another core: it shares nothing with anybody. {} if it can't be read.
static func unpack(path: String, small: GDScript) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if not bytes.is_empty():
		bytes = bytes.decompress_dynamic(8 << 20, FileAccess.COMPRESSION_GZIP)
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_DISCARD_TEXTURES
	var document := GLTFDocument.new()
	if bytes.is_empty() or document.append_from_buffer(bytes, "", state) != OK:
		return {}
	# its materials aren't used, and each would have the engine make a shader anew, which took most of the time
	for m in state.get_meshes():
		for i in m.mesh.get_surface_count():
			m.mesh.set_surface_material(i, null)
	var picture: Image = small.image_of(path.trim_suffix(".glb.gz") + ".dxt.gz", bytes)
	return {"document": document, "state": state, "picture": picture if picture != null else _picture_in(bytes, state.json)}


## The one picture of a file, with smaller copies of itself, or it would flicker from above.
static func _picture_in(bytes: PackedByteArray, about_it: Dictionary) -> Image:
	if about_it.get("images", []).is_empty():
		return null
	var view: Dictionary = about_it.bufferViews[about_it.images[0].bufferView]
	var from := 20 + bytes.decode_u32(12) + 8 + int(view.get("byteOffset", 0))		# behind the head, the text, and the head of the numbers
	var image := Image.new()
	if image.load_jpg_from_buffer(bytes.slice(from, from + int(view.byteLength))) != OK:
		return null
	image.generate_mipmaps()
	return image


## The path of a file that hasn't been read yet, "" if it has.
func still_to_read(file: String) -> String:
	return "" if _files.has(file) or ahead.has(file) else _folder.path_join(file + ".glb.gz")


func _read(file: String) -> Dictionary:
	if _files.has(file):
		return _files[file]
	_files[file] = {}
	var got: Dictionary = ahead[file] if ahead.has(file) else unpack(_folder.path_join(file + ".glb.gz"), _small)
	ahead.erase(file)
	if got.is_empty():
		push_warning("Dead Ground: %s%s can't be read" % [PLACE, file])
		return {}
	var one: Node = got.document.generate_scene(got.state)
	var found := {}
	for n in one.find_children("*", "MeshInstance3D", true, false):
		found[str(n.name)] = n
	var out := {"parts": {}, "picture": ImageTexture.create_from_image(got.picture) if got.picture != null else null}
	for n in found:
		if not n.ends_with("_edge"):
			out.parts[n] = [found[n].mesh, found[n + "_edge"].mesh if found.has(n + "_edge") else null, found[n].transform]
	one.free()
	_files[file] = out
	return out
