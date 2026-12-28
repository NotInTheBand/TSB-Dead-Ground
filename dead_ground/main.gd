extends Node
## Dead Ground as a mod. It does nothing until The Scenario Box plays a scenario that names it. Then it puts a stage of
## its own over that battle, and takes it away on every way out.

const PART := "dead_ground"      # what a scenario calls us

var api
var lib
var box                          # body_defilade/box.gd, the only way to The Scenario Box
var stage = null
var problem := ""                # why it can't run with this version of the game, for the log and the player


func _mod_init(the_api) -> void:
	api = the_api


func _ready() -> void:
	name = "DeadGround"
	lib = load_lib().new(api.mod_dir)
	box = lib.of("body_defilade/box").new()
	box.problem.connect(_note)
	box.join(api, PART, self)


func load_lib() -> GDScript:
	return api.load_script("lib.gd")


func _process(_seconds: float) -> void:
	box.look()


func _mod_unload() -> void:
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
	if is_instance_valid(stage):
		stage.let_go()
		stage.queue_free()
	stage = null

