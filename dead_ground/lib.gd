extends RefCounted
## Hands out our scripts by name: lib.of("rules/world") gives the script dead_ground/rules/world.gd.
## A mod is loaded from text, so nothing of ours may use `class_name` or `preload`. Whoever needs another script gets
## `lib` handed over and asks here.

const HEAVY := {"body_yard/figure": ["_people", "_made", "_flare", "_edges", "_shaders"], "body_yard/vehicles": ["_all"], "body_yard/things": ["_all"],
	"body_yard/town": ["snow"], "body_yard/kit": ["_paints", "_shaders", "_tools", "_hulls"], "body_yard/shaders": ["_all", "_rubble"],
	"body_yard/pointer": ["_made"], "body_defilade/infected": ["_made"], "body_yard/many": ["_made"]}		# what holds them

var folder := ""
var _kept := {}
var _read := {}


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


## Pictures and models are kept from one scene to the next. This lets go of them, so that a normal battle has the whole
## graphics card for itself. Only while nothing of ours is on the screen. The next scene reads them again.
func lighten() -> void:
	for n in HEAVY:
		if _kept.get(n) != null:
			for what in HEAVY[n]:
				_kept[n].set(what, {} if _kept[n].get(what) is Dictionary else null)


## A file of ours with data, for example json("data/items"). {} if it can't be read.
func json(n: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(folder.path_join(n + ".json"))
	var got = JSON.parse_string(text) if text != "" else null
	return got if got is Dictionary else {}


## The same, read once and kept. For lists that many ask and nobody changes.
func json_kept(n: String) -> Dictionary:
	if not _read.has(n):
		_read[n] = json(n)
	return _read[n]
