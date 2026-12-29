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
var curtain: CanvasLayer = null  # on a friend's computer, until the host has said what to show
var _curtain_left := 0.0
const RESTS := 20.0                # seconds without a battle of the Box until our models go
var _resting := RESTS
var _heavy := false
var shows_less := false          # another one
var teaches := true              # a switch under F9
var _told_end := false
var problem := ""                # why it can't run with this version of the game, for the log and the player


## Everything begins here and not in `_ready`: DefiladeSE puts us into the tree first and hands over `api` only afterwards.
func _mod_init(the_api) -> void:
	api = the_api
	process_mode = Node.PROCESS_MODE_ALWAYS      # friends hear from us in a pause, too
	lib = load_lib().new(api.mod_dir)
	box = lib.of("body_defilade/box").new()
	box.problem.connect(_note)
	box.join(api, PART, self)
	made = lib.of("body_defilade/match").new()
	made.setup(lib, box)
	link = lib.of("together/box_link").new()
	link.setup(lib, _make, _shades, made.land)
	link.sits = made.sit
	link.numbers = made.numbers
	link.own_name = func(): return made.names.own_name() if made.names != null else ""
	link.fits = made.fits
	made.door = func(): return link.box if link != null else null
	link.waits.connect(_draw_curtain.bind("Dead Ground: waiting for the host", 20.0))
	link.trouble.connect(func(why: String) -> void:
		_note("not part of this match: " + why)
		_draw_curtain("Dead Ground can't be shown here. " + why, 8.0))
	link.joined_in.connect(_joined_in)
	link.heard.connect(func(about: Dictionary) -> void:
		if made.body != null and made.body.far:
			made.body.know(about))
	link.left.connect(_open_curtain)
	link.began.connect(_link_began)
	link.began_unseen.connect(func(_world) -> void:
		_told_end = false
		made.hush(true)
		box.set_value(PART + "_runs", true))
	link.went_on.connect(_link_went_on)
	link.ended.connect(battle_ended)
	link.over.connect(func(_world) -> void:
		_drop_stage()
		made.hush(false)
		made.close())
	link.find(api)
	if api.has_method("register_setting"):
		teaches = api.register_setting("lessons", {"type": "bool", "label": "Lines that teach", "default": true,
			"description": "One line at a time says how something is done, when you first need it. Off: none of them.", "callback": _teach}) != false
		shows_less = api.register_setting("less", {"type": "bool", "label": "Show less on the screen", "default": false,
			"description": "One low line at the lower edge in place of the whole bar. Whoever is down sees all of it.", "callback": _shorten}) == true


func _teach(yes) -> void:
	teaches = bool(yes)
	if stage != null and is_instance_valid(stage):
		stage.lessons = teaches
		stage.less = shows_less


func _shorten(yes) -> void:
	shows_less = bool(yes)
	if stage != null and is_instance_valid(stage):
		stage.less = shows_less


func load_lib() -> GDScript:
	return api.load_script("lib.gd")


func _process(seconds: float) -> void:
	if box != null:
		box.look()
	if link != null:
		link.process(seconds)
	_lighten(seconds)
	if curtain != null:
		_curtain_left -= seconds
		if _curtain_left <= 0.0:
			_open_curtain()


## Whoever goes from one scene to the next keeps the models, a normal battle finds the graphics card as it was.
func _lighten(seconds: float) -> void:
	if stage != null or curtain != null:
		_heavy = true
	if not _heavy or stage != null or curtain != null or box == null or box.is_busy():
		_resting = RESTS
		return
	_resting -= seconds
	if _resting <= 0.0:
		_heavy = false
		lib.lighten()


func _mod_unload() -> void:
	if link != null:
		link.lose()
		_open_curtain()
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
	stage.lessons = teaches
	stage.less = shows_less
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
	stage.lessons = teaches
	stage.less = shows_less
	add_child(stage)
	stage.names_now = link.names
	stage.show_match(lib, box, made, link.data, shades.get(stage.player, {}))
	box.set_value(PART + "_runs", true)


func _make(scene: Dictionary, players: Array, seed_: int, level: String) -> Variant:
	made.places = link.first_places
	made.kept = link.kept
	return made.make(scene, players, seed_, level, link.loads)


## On a friend's computer. The screen comes with the first view.
func _joined_in(side, scene: Dictionary, about: Dictionary) -> void:
	_drop_stage()
	scene = made.far_land(scene, link.data, about)
	if not scene.has("no"):
		made.join(scene, about, side)
	link.shown(scene)


func _link_went_on() -> void:
	if link.no_window:                   # nobody to draw for. How it ended still has to be told
		if not link.world.over.is_empty() and not _told_end:
			_told_end = true
			made.tell_how_it_went(link.data)
		return
	if stage == null and link.side != null:
		stage = lib.of("body_defilade/stage").new()
		stage.lessons = teaches
		stage.less = shows_less
		add_child(stage)
		stage.player = link.side.me
		stage.leads = link.leads
		stage.names_now = link.names
		stage.show_match(lib, box, made, link.data)
		_open_curtain()
	if stage != null and not link.window_kept.is_empty():
		stage.take_kept(link.window_kept)
		link.window_kept = {}
	if stage != null:
		stage.went_on()


## Over the battle as the game shows it, in which the infected still look like soldiers in daylight.
func _draw_curtain(text: String, seconds: float) -> void:
	_open_curtain()
	_curtain_left = seconds
	curtain = CanvasLayer.new()
	curtain.layer = 19
	var dark := ColorRect.new()
	dark.color = Color("#0b0d0f")
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	curtain.add_child(dark)
	var said := Label.new()
	said.text = text
	said.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	said.set_anchors_preset(Control.PRESET_FULL_RECT)
	said.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	said.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.add_theme_font_size_override("font_size", 24)
	curtain.add_child(said)
	add_child(curtain)


func _open_curtain() -> void:
	if is_instance_valid(curtain):
		curtain.queue_free()
	curtain = null


# Asked only while a save is being written.
func _shades() -> Dictionary:
	if made != null and made.body != null:
		made.body.count_who_lies()
	return {stage.player: stage.memory.save().merged({"window": stage.screen.kept()})} if stage != null and stage.memory != null else {}
