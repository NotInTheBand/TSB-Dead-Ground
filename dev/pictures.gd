extends SceneTree
## Makes the pictures of our models small for the graphics card: godot --headless --path . --script dev/pictures.gd [-- check]
## Beside each model lies `<name>.dxt.gz`: its picture as the card reads it (S3TC, with smaller copies), an eighth of the memory.
## Run it after dev/things.py, dev/vehicles.py or a new body in art/people. With `check` it only says what is missing or old.

const FOLDERS := ["art/things_3d", "art/vehicles", "art/people"]


func _initialize() -> void:
	var small = load("res://dead_ground/body_yard/small.gd")
	var check := OS.get_cmdline_user_args().has("check")
	var bad := []
	var made := 0
	var sum := 0
	for folder in FOLDERS:
		var at: String = "res://dead_ground/" + folder
		for f in DirAccess.get_files_at(at):
			var model: bool = f.ends_with(".glb.gz") or f.ends_with(".glb")
			if not model and not f.ends_with("_rime.jpg") and f != "many.jpg":
				continue
			if model and FileAccess.file_exists(at.path_join(f.trim_suffix(".gz").trim_suffix(".glb") + ".jpg")):
				continue         # its picture lies beside it, and the small one is made from that
			var bytes := FileAccess.get_file_as_bytes(at.path_join(f))
			if f.ends_with(".gz"):
				bytes = bytes.decompress_dynamic(8 << 20, FileAccess.COMPRESSION_GZIP)
			var sign: int = small.sign_of(bytes)
			var all := []
			for bumps in ([false, true] if model else [false]):
				var to: String = at.path_join(small.name_of(f, bumps))
				if small.sign_in(to) == sign:
					sum += FileAccess.get_file_as_bytes(to).size()
					continue
				if all.is_empty():
					all = _pictures(bytes) if model else [_plain(bytes), null]
				var picture: Image = all[1 if bumps else 0]
				if picture == null:
					if FileAccess.file_exists(to) and not check:
						DirAccess.remove_absolute(ProjectSettings.globalize_path(to))
					continue
				if check:
					bad.append(to.get_file())
					continue
				var out: PackedByteArray = small.pack(picture, sign, bumps)
				if out.is_empty():
					bad.append(to.get_file())
					continue
				FileAccess.open(to, FileAccess.WRITE).store_buffer(out)
				made += 1
				sum += out.size()
	print("%d made, %.1f MB in all" % [made, sum / 1048576.0])
	if not bad.is_empty():
		print("missing or old: ", bad)
	quit(0 if bad.is_empty() else 1)


func _plain(bytes: PackedByteArray) -> Image:
	var i := Image.new()
	return i if i.load_jpg_from_buffer(bytes) == OK else null


## Its colours and its bumps, null for what it hasn't.
func _pictures(bytes: PackedByteArray) -> Array:
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
	var out := [null, null]
	if GLTFDocument.new().append_from_buffer(bytes, "", state) != OK:
		return out
	for m in state.materials:
		if m is BaseMaterial3D:
			for i in 2:
				var t: Texture2D = m.normal_texture if i == 1 else m.albedo_texture
				if t != null and out[i] == null:
					out[i] = t.get_image()
	return out
