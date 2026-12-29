extends SceneTree
## The small pictures beside our models (dev/pictures.gd): each is there and fits its model, and a wrong one does no harm.


func _initialize() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	var small = kit.lib.of("body_yard/small")
	var old := []
	var seen := 0
	for folder in ["things_3d", "vehicles", "people"]:
		var at: String = "res://dead_ground/art/" + folder
		for f in DirAccess.get_files_at(at):
			if f.ends_with(".glb") or f.ends_with(".glb.gz"):
				var m := FileAccess.get_file_as_bytes(at.path_join(f))
				if f.ends_with(".gz"):
					m = m.decompress_dynamic(8 << 20, FileAccess.COMPRESSION_GZIP)
				var says := m.slice(20, 20 + m.decode_u32(12)).get_string_from_utf8()
				if says.contains("baseColorTexture") and not FileAccess.file_exists(at.path_join(small.name_of(f))):
					old.append(f)
			if not f.ends_with(".dxt.gz"):
				continue
			seen += 1
			var stem: String = f.trim_suffix(".dxt.gz").trim_suffix("_bumps")
			var model := ""
			for end in [".glb.gz", ".glb", ".jpg"]:
				if FileAccess.file_exists(at.path_join(stem + end)):
					model = at.path_join(stem + end)
			var bytes := FileAccess.get_file_as_bytes(model) if model != "" else PackedByteArray()
			if model.ends_with(".gz"):
				bytes = bytes.decompress_dynamic(8 << 20, FileAccess.COMPRESSION_GZIP)
			if bytes.is_empty() or small.sign_in(at.path_join(f)) != small.sign_of(bytes):
				old.append(f)
	kit.ok("%d small pictures, none older than its model (godot --headless --path . --script dev/pictures.gd): %s" % [seen, old.slice(0, 5)], seen > 100 and old.is_empty())

	var i := Image.create(64, 32, false, Image.FORMAT_RGB8)
	i.fill(Color(0.5, 0.25, 0.125))
	var model := "a model".to_utf8_buffer()
	var path := "user://small_%d.dxt.gz" % OS.get_process_id()
	var put := func(b: PackedByteArray): FileAccess.open(path, FileAccess.WRITE).store_buffer(b)
	put.call(small.pack(i, small.sign_of(model)))
	var t: Texture2D = small.of(path, model)
	kit.ok("one comes back as it went in", t != null and t.get_size() == Vector2(64, 32))
	kit.ok("not for another model", small.of(path, "another".to_utf8_buffer()) == null)
	kit.ok("none there", small.of("user://nothing.dxt.gz", model) == null)
	put.call("not packed at all".to_utf8_buffer())
	kit.ok("a broken file", small.of(path, model) == null)
	var b := "DGS1".to_ascii_buffer()
	b.resize(small.START + 40)
	b.encode_u32(4, small.sign_of(model))
	b.encode_u32(8, 1024)
	b.encode_u32(12, 1024)
	put.call(b.compress(FileAccess.COMPRESSION_GZIP))
	kit.ok("one that is cut short", small.of(path, model) == null)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	kit.done(self)
