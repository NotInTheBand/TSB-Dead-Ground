extends SceneTree
## A test player (dev/tests/bot.gd) goes through the real scene in the real program, from the first page to the last, and
## a picture is kept every so often and whenever something happens. Says what happened, for whoever looks at them.
##   xvfb-run -a godot --path . --resolution 1280x720 --script dev/through.gd -- <folder> [seed=1] [habit=careful] [role=driver] [every=25] [most=10] [text=100] [fall=0] [scene=echo_eve] [low]

const STEP := 0.05

var yard
var bot
var folder := "/tmp/through"
var how := {"seed": "1", "habit": "careful", "role": "driver", "every": "25", "most": "10", "text": "100", "fall": "0", "scene": "cooper_street"}
var n := 0
var _last := {}


## The bot asks this one instead of the rules, because the program has already taken the news.
class Eyes:
	var yard
	func news(_id: String) -> Array:
		var l: Array = heard
		heard = []
		return l
	func view(_id: String) -> Dictionary:
		return yard.picture.view
	func wish(_id: String, w: Dictionary) -> String:
		return yard.truth().wish("p1", w)
	var heard := []
	var s: Dictionary:
		get: return yard.truth().s


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.contains("="):
			how[a.get_slice("=", 0)] = a.get_slice("=", 1)
		elif a != "low":
			folder = a
	DirAccess.make_dir_recursive_absolute(folder)
	_go.call_deferred()


func _go() -> void:
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	yard.menu.set.merge({"scene": how.scene, "name": "Hartley", "role": how.role, "text": int(how.text), "quality": 0 if OS.get_cmdline_user_args().has("low") else 1, "full": false}, true)
	yard._settings()
	yard.menu.start_page()
	for i in 6:
		await process_frame
	await _keep("first_page")
	yard.set_process(false)
	seed(int(how.seed))
	yard.begin()
	yard.truth().rng.seed = int(how.seed)
	var eyes := Eyes.new()
	eyes.yard = yard
	bot = load("res://dev/tests/%s.gd" % {"echo_eve": "holder", "the_van": "driver"}.get(how.scene, "bot")).new()
	bot.setup(yard.lib, "p1", how.habit, int(how.seed) * 10, yard.ground.sees)
	var i := 0
	var next := 3.0
	while yard.running and yard.truth().time < float(how.most) * 60.0:
		yard._step()
		i += 1
		if float(how.fall) > 0.0 and yard.truth().time > float(how.fall):		# to see what it is like, without waiting for bad luck
			how.fall = "0"
			yard.lib.of("rules/hero").hurt(yard.truth(), yard.truth().s.heroes.p1, 500.0, "")
		if not yard.running:
			break
		eyes.heard.append_array(yard.last_news)
		if i % 4 == 0:
			bot.think(eyes)
		yard.picture.frame(STEP, 1.0)
		yard.picture.bottom = yard._card_top()
		yard._put_beside(STEP)
		yard.plates.mark(yard.picture.camera, yard.picture.view, yard._card_top())
		if i % 4 == 0:
			root.disable_3d = true			# only the map of what was seen, that is quick
			await process_frame
		var what := _moment()
		if what != "" or yard.truth().time > next:
			next = maxf(next, yard.truth().time + float(how.every)) if what == "" else next
			await _keep(what if what != "" else "on_the_way")
	for k in 4:
		await process_frame
	await _keep("last_page")
	print("over: ", yard.truth().over if yard.truth() != null else {}, " skipped: ", bot.log.skipped)
	quit()


## Something new that is worth a picture, each kind at most every 12 s.
func _moment() -> String:
	var v: Dictionary = yard.picture.view
	var t: float = v.time
	var all := []
	if v.me.state != "up":
		all.append(v.me.state)
	if v.choice != null:
		all.append("choice")
	if v.me.doing != null:
		all.append("doing_" + str(v.me.doing.what))
	if v.at_hand != null:
		all.append("hand_" + str(v.at_hand.target))
	if yard.ground.is_inside(yard.picture._me.b) != "":
		all.append("inside")
	for e in yard.last_news:
		if e.kind in ["shot", "hit", "throw", "back", "safe", "break"] or e.kind == "noise" and e.off > 0.0:
			all.append(e.kind)
	for id in v.seen:
		if v.seen[id].get("type", "") == "stander_helmet":
			all.append("helmet")
	for w in all:
		if t - _last.get(w, -99.0) > (12.0 if not w.begins_with("hand_") and w != "inside" else 60.0):
			_last[w] = t
			return w
	return ""


func _keep(what: String) -> void:
	n += 1
	root.disable_3d = false
	for i in 2:
		await process_frame
	root.get_texture().get_image().save_png("%s/%03d-%s.png" % [folder, n, what])
	if yard.running:
		var v: Dictionary = yard.picture.view
		print("%03d %s: %.0f s at %s, %s, health %s, %s" % [n, what, v.time, v.me.at, v.me.act, v.me.health, bot.now if bot != null else ""])
