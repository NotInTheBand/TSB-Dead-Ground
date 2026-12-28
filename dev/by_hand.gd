extends SceneTree
## The Yard for dev/by_hand.py: time only runs when that asks for it. Between two commands the whole program stands
## still in here, menus too. Mouse and keys come from outside, from the window system, as they do for any player.
##   godot --path . --fixed-fps 40 --script dev/by_hand.gd -- <folder>
## Only for trying: dev/ is never packed.

const REST := 3			# msec between two looks for a new command
const NOTE_EVERY := 0.5		# game seconds between two notes
const FORGOTTEN := 4 * 3600 * 1000	# msec without a command until it closes by itself

var yard
var folder := ""
var left := -1			# frames still to run. -1: the start, which has to draw a few pictures first
var shown := 0			# how many of the last ones are drawn
var now := 0.0			# game seconds since the program began
var _next_note := 0.0
var _number := ""


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	root.add_child(load("res://dead_ground/body_yard/yard.tscn").instantiate())
	yard = root.get_child(-1)
	left = 20
	shown = 20


## Comes before everything else in a frame, so the picture of the frame before is already in the window.
func _process(dt: float) -> bool:
	now += dt
	if now >= _next_note:
		_note()
	if left == 0:
		if shown > 0:
			_note()
		_say("done" + _number)
		if not _wait():
			return true
		# what was pressed while we stood still is waiting at the window
		DisplayServer.process_events()
	left -= 1
	# drawing is slow without a graphics card and changes nothing in the game, so only what gets looked at is drawn
	RenderingServer.render_loop_enabled = left < shown
	return false


func _wait() -> bool:
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < FORGOTTEN:
		var text := FileAccess.get_file_as_string(folder + "/ask") if FileAccess.file_exists(folder + "/ask") else ""
		if text != "":
			DirAccess.remove_absolute(folder + "/ask")
			var got := text.split(" ")		# number, frames, how many of them are drawn
			if int(got[1]) <= 0:
				return false
			_number = got[0]
			left = int(got[1])
			shown = int(got[2])
			return true
		OS.delay_msec(REST)
	return false


func _say(what: String) -> void:
	FileAccess.open(folder + "/" + what, FileAccess.WRITE).close()


## What was true, for whoever reads it afterwards. The player never gets to see this.
func _note() -> void:
	_next_note = now + NOTE_EVERY
	var n := {"t": snappedf(now, 0.01), "page": yard.menu.visible, "running": yard.running, "paused": yard.paused}
	if yard.world != null and "s" in yard.world:
		var s: Dictionary = yard.world.s
		var h: Dictionary = s.heroes.get(yard.me, {})
		n.scene = yard.scene().id
		n.time = snappedf(yard.world.time, 0.01) if "time" in yard.world else 0.0
		for k in ["at", "facing", "state", "health", "act", "doing", "weapon", "bag"]:
			if h.has(k):
				n[k] = [snappedf(h.at.x, 0.01), snappedf(h.at.y, 0.01)] if k == "at" else h[k]
		n.goals = s.get("goals")
		n.over = yard.world.over
		n.camera = [snappedf(yard.picture.pan.x, 0.1), snappedf(yard.picture.pan.y, 0.1), snappedf(yard.picture.zoom, 0.1)]
	var path := folder + "/../private.jsonl"
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(JSON.stringify(n))
