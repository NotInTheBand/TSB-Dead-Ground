extends SceneTree
## A click on the wall beside a shut gate, which means the ground behind it: to the gate, open it, and on. In the Yard, without
## a window.

var kit
var yard


func _initialize() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_go.call_deferred()


func _go() -> void:
	root.size = Vector2i(1280, 720)
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	yard.set_process(false)
	yard.menu.set.scene = "the_van"
	yard.menu.set.level = "easy"
	yard.begin()
	var w = yard.world
	_run(0.3)
	var h: Dictionary = w.s.heroes.p1
	w.wish("p1", {"do": "go", "at": [4.5, 210.0]})
	_run(8.0)
	w.wish("p1", {"do": "go", "at": [4.2, 214.5]})
	_run(8.0)
	kit.ok("behind the wall beside the gate: they open it and go there", w.s.doors.yard_gate.open and h.at.distance_to(Vector2(4.2, 214.5)) < 0.6)
	w.wish("p1", {"do": "go", "at": [4.5, 210.0]})
	_run(8.0)
	w.doors.swing(w, "yard_gate", false, "p1")
	w.wish("p1", {"do": "go", "at": [4.8, 211.6]})
	_run(4.0)
	kit.ok("on this side of it, it stays shut", not w.s.doors.yard_gate.open and h.at.distance_to(Vector2(4.8, 211.6)) < 1.0)
	yard.queue_free()
	await process_frame
	kit.done(self)


func _run(seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		yard._process(0.05)
