extends SceneTree
## Pictures of the safehouse at work: xvfb-run godot --path . --script survival/tests/people/show_safehouse.gd -- <folder>

var t
var show
var bubbles
var counter
var plates
var folder := ""
var names := {"p1": "Player 1", "p2": "Player 2", "p3": "Player 3"}


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1280, 960)
	t = load("res://survival/tests/people/safehouse.gd").new()
	_play.call_deferred()


func _play() -> void:
	t.start(3, 4)
	show = load("res://survival/tests/people/show.gd").new()
	show.w = t.w
	root.add_child(show)
	bubbles = load("res://survival/screen/bubbles.gd").new()
	bubbles.where = func(id): return {"at": show.spot(t.w.at(id)) - Vector2(0, 8), "seen": true, "mine": t.hired.m.has(id)} if t.w.who.has(id) else {}
	root.add_child(bubbles)
	counter = load("res://survival/screen/counter.gd").new()
	counter.words = t.read("echo_words")
	counter.men = t.read("hired").men
	counter.names = names
	counter.me = "p1"
	counter.host = "p1"
	root.add_child(counter)
	counter.position = Vector2(300, 60)
	plates = load("res://survival/screen/men.gd").new()
	plates.names = {"zakhar": "Захар", "timur": "Тимур", "lyosha": "Лёша", "kostya": "Костя"}
	plates.position = Vector2(0, 96)
	root.add_child(plates)
	counter.hide()
	# The soup, and what is said around the stove.
	t.go("p1", t.w.at("cook"), 2.0)
	t.do("p1", "ask")
	_words()
	await _shot("1-soup", 1.2)
	t.do("p1", "take")
	t.do("p1", "lift")
	t.go("p1", t.w.place("ru_tents"), 2.0)
	t.run(0.2)
	_words()
	await _shot("2-soup-brought", 1.2)
	# The counter: four men for three players.
	t.jobs.found(1900)
	t.go("p1", t.w.place("counter"), 1.0)
	counter.show()
	counter.show_view(t.hiring.view())
	await _shot("3-counter-open")
	for man in t.hiring.waiting():
		t.hiring.pick("p1", man, true)
	counter.show_view(t.hiring.view())
	await _shot("4-counter-one-left")
	t.hiring.give("p1", t.hiring.view().to_place[0], "p1")
	counter.show_view(t.hiring.view())
	await _shot("5-counter-ready")
	counter.hide()
	for man in t.hiring.buy("p1"):
		t.hired.join(man)
	_words()
	_men()
	await _shot("6-hired", 1.2)
	t.go("p1", Vector2(-22, -2))
	t.run(8.0)
	t.hired.order("p1", t.hiring.men_of("p1"), "hold", Vector2(-26, -6))
	_words()
	_men()
	await _shot("7-order", 1.2)
	quit()


func _men() -> void:
	plates.show_men(t.hiring.men_of("p1").map(func(id):
		var man: Dictionary = t.hired.m[id]
		return {"id": id, "does": man.order, "fire": man.fire, "health": man.health, "is": man.is, "left": man.left, "rounds": man.rounds, "most": t.hired.kind(id).rounds}))


## What was said in the last seconds goes above the heads.
func _words() -> void:
	bubbles.lines.clear()
	for line in t.w.words:
		if t.w.time - line.t < 3.0:
			bubbles.say(line.who, line.words, line.small, line.how, line.pause)


func _shot(name: String, later := 0.3) -> void:
	bubbles.tick(later)
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, name])
