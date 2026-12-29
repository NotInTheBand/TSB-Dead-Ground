extends RefCounted
## Whether two computers play the same Dead Ground. The one with the friend compares a print of all files that decide something.
## In a finished program scripts have another form than beside the editor, so everybody needs the same download.

const WIRE := 7			# goes up when the packets change


static func print_of(lib) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	for part in ["", "rules", "together", "data", "data/scenes", "body_yard"]:
		var folder: String = lib.folder.path_join(part) if part != "" else lib.folder
		var names := Array(DirAccess.get_files_at(folder))
		names.sort()
		for n: String in names:
			if not n.get_extension() in ["gd", "gdc", "json"] or part == "body_yard" and not n.begins_with("ground."):
				continue
			h.update((part + "/" + n + "\n").to_utf8_buffer())
			var bytes := FileAccess.get_file_as_bytes(folder.path_join(n))
			if n.get_extension() != "gdc":
				# Windows may have turned the ends of the lines
				bytes = bytes.get_string_from_utf8().replace("\r", "").to_utf8_buffer()
			if not bytes.is_empty():
				h.update(bytes)
	return h.finish().hex_encode().left(16)
