extends Node
## Dead Ground as a mod. It does nothing until The Scenario Box plays a scenario that names it. Then it puts a stage of
## its own over that battle, and takes it away on every way out.

const PART := "dead_ground"      # what a scenario calls us

var api
var lib
var box                          # body_defilade/box.gd, the only way into The Scenario Box
var link                         # together/box_link.gd: the Box's own door for mods that play along, once it has one
var made                         # body_defilade/match.gd of the link
var stage = null
var problem := ""                # why it can't run with this version of the game, for the log and the player


## Everything begins here and not in `_ready`: DefiladeSE puts us into the tree first and hands over `api` only afterwards.
func _mod_init(the_api) -> void:
	api = the_api
	lib = load_lib().new(api.mod_dir)
	box = lib.of("body_defilade/box").new()
	box.problem.connect(_note)
	box.join(api, PART, self)
	made = lib.of("body_defilade/match").new()
	made.setup(lib, box)
	link = lib.of("together/box_link").new()
	link.setup(lib, func(scene, players, seed_, level): return made.make(scene, players, seed_, level, link.loads), _shades, func(): return {}, made.land)
	link.began.connect(_link_began)
	link.went_on.connect(func(): if stage != null: stage.went_on())
	link.ended.connect(battle_ended)
	link.over.connect(func(_world): _drop_stage())
	link.find(api)


func load_lib() -> GDScript:
	return api.load_script("lib.gd")


func _process(_seconds: float) -> void:
	if box != null:
		box.look()


func _mod_unload() -> void:
	if link != null:
		link.lose()
		link = null
		made.close()
	if box != null:
		box.leave()
	battle_left()


func _exit_tree() -> void:
	_mod_unload()


func _note(text: String) -> void:
	api.log_warn("Dead Ground: " + text)


# --- What the Box tells us ---------------------------------------------------------------------

## Everybody stands, and the clock hasn't begun. Gives "" or why this can't be played.
func battle_ready(about: Dictionary) -> String:
	battle_left()
	stage = lib.of("body_defilade/stage").new()
	add_child(stage)
	problem = stage.begin(lib, box, about)
	if problem != "":
		_note(problem)
		battle_left()
	return problem


func battle_step(time: float, passed: float) -> void:
	if stage != null:
		stage.step(time, passed)


func battle_ended(_message: Dictionary) -> void:
	if stage != null:
		stage.rest()


func battle_left() -> void:
	_drop_stage()


func _drop_stage() -> void:
	if is_instance_valid(stage):
		stage.let_go()
		stage.queue_free()
	stage = null


# --- What the Box's own door tells us, through the link ------------------------------------------

func _link_began(_world, shades: Dictionary) -> void:
	_drop_stage()
	stage = lib.of("body_defilade/stage").new()
	add_child(stage)
	stage.show_match(lib, box, made, link.data, shades.get(stage.player, {}))
	box.set_value(PART + "_runs", true)


# Asked only while a save is being written.
func _shades() -> Dictionary:
	if stage != null and stage.body != null:
		stage.body.count_who_lies()
	return {stage.player: stage.memory.save()} if stage != null and stage.memory != null else {}
