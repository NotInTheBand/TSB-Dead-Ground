extends RefCounted
## Hands out our scripts by name: lib.of("rules/world") gives the script dead_ground/rules/world.gd.
## A mod is loaded from text, so nothing of ours may use `class_name` or `preload`. Whoever needs another script gets
## `lib` handed over and asks here.

var folder := ""
var _kept := {}


func _init(at := "") -> void:
	folder = at if at != "" else (get_script() as Script).resource_path.get_base_dir()


func of(n: String) -> GDScript:
	if not _kept.has(n):
		var path := folder.path_join(n + ".gd")
		var script: GDScript = null
		if path.begins_with("res://"):
			script = load(path)
		else:
			script = GDScript.new()
			script.source_code = FileAccess.get_file_as_string(path)
			if script.reload() != OK:
				push_error("Dead Ground: %s.gd doesn't compile" % n)
		if script != null:
			script.set(&"library", self)          # for functions that belong to nobody (`static var library`)
		_kept[n] = script
	return _kept[n]


## A file of ours with data, for example json("data/items"). {} if it can't be read.
func json(n: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(folder.path_join(n + ".json"))
	var got = JSON.parse_string(text) if text != "" else null
	return got if got is Dictionary else {}
