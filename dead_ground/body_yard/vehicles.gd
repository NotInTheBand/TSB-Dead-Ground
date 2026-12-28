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
var _shader: Shader
var _files := {}			# "small_car_whole" -> {"parts": {name: [mesh, edge, where]}, "picture"}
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
	about = lib.json(PLACE + "vehicles")
	_shader = load(lib.folder.path_join("body_yard/shaders/vehicle.gdshader"))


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
func door(m: String, part: String, where: Transform3D, open) -> Transform3D:
	if not part.begins_with("door") or open == null:
		return where
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(about.models[m].open.get(part, 0.0))) if open else 0.0), where.origin)


## One that stands: a node with one mesh for all of it, a cover of snow included. `turned`: its nose looks along -X.
func standing(m: String, state: String, wide: float, long: float, turned: bool, open, snow: bool, coat := Color(0, 0, 0, 0)) -> MeshInstance3D:
	var key := "%s %s %s %s %s" % [m, state, turned, open, snow]
	if not _standing.has(key):
		_standing[key] = _whole(m, state, turned, open, snow)
	if _standing[key] == null:
		return null
	var n := MeshInstance3D.new()
	n.mesh = _standing[key]
	var s := scale_to(m, wide, long)
	n.scale = Vector3(s.z, s.y, s.x) if turned else s
	K.put(n, "coat", coat)
	return n


func _whole(m: String, state: String, turned: bool, open, snow: bool) -> ArrayMesh:
	var all := parts(m, state)
	if all.is_empty():
		return null
	var turn := Transform3D(Basis(Vector3.UP, PI / 2 if turned else 0.0), Vector3.ZERO)
	var tool := SurfaceTool.new()
	var edge := SurfaceTool.new()
	for p in all:
		var where: Transform3D = turn * door(m, p, all[p][2], open)
		tool.append_from(all[p][0], 0, where)
		edge.append_from(all[p][1], 0, where)
	var out := tool.commit()
	out.surface_set_material(0, material(m, state))
	var cover := _read(m + "_snow") if snow and state != "burnt" else {}
	if not cover.is_empty():
		var white := SurfaceTool.new()
		white.append_from(cover.parts.snow[0], 0, turn)
		white.commit(out)
		out.surface_set_material(1, white_paint())
	K._hulls[out] = edge.commit()
	return out


func material(m: String, state: String) -> ShaderMaterial:
	var key := m + "_" + state
	if not _paints.has(key):
		var p := ShaderMaterial.new()
		p.shader = _shader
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
		var p := ShaderMaterial.new()
		p.shader = _shader
		p.set_shader_parameter("is_snow", true)
		p.set_shader_parameter("bare_before", bare_before)
		_paints[key] = p
	return _paints[key]


func cover(m: String) -> Mesh:
	var c := _read(m + "_snow")
	return c.parts.snow[0] if not c.is_empty() else null


# ------------------------------------------------------------------ files

func _read(file: String) -> Dictionary:
	if _files.has(file):
		return _files[file]
	_files[file] = {}
	var bytes := FileAccess.get_file_as_bytes(_folder.path_join(file + ".glb.gz"))
	if not bytes.is_empty():
		bytes = bytes.decompress_dynamic(8 << 20, FileAccess.COMPRESSION_GZIP)
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
	var document := GLTFDocument.new()
	if bytes.is_empty() or document.append_from_buffer(bytes, "", state) != OK:
		push_warning("Dead Ground: %s%s can't be read" % [PLACE, file])
		return {}
	var one := document.generate_scene(state)
	var found := {}
	for n in one.find_children("*", "MeshInstance3D", true, false):
		found[str(n.name)] = n
	var out := {"parts": {}, "picture": null}
	for n in found:
		if n.ends_with("_edge"):
			continue
		var mesh: ArrayMesh = found[n].mesh
		if n == "body":
			out.picture = _small_ones((mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture)
		out.parts[n] = [mesh, found[n + "_edge"].mesh if found.has(n + "_edge") else null, found[n].transform]
	for n in out.parts:		# their own paints hold the picture a second time
		out.parts[n][0].surface_set_material(0, null)
	one.free()
	_files[file] = out
	return out


## Without smaller copies of itself the picture would flicker from above.
func _small_ones(t: Texture2D) -> Texture2D:
	var image := t.get_image()
	if not image.has_mipmaps():
		image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
