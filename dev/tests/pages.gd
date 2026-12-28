extends SceneTree
## The way through the pages of "Play together", by pressing their buttons: two whole Yards in one program, without windows.

var kit
var a			# hosts
var b			# joins


func _initialize() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_go.call_deferred()


func _yard(name_: String, role: String, port: int):
	var y = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(y)
	y.menu.set.name = name_
	y.menu.set.role = role
	y.menu.set.steer = "walk"
	y.party.alone_here = true
	y.party.port = port
	y.party.address = "127.0.0.1"
	return y


## Every button on the page of this Yard.
func _buttons(y) -> Array:
	return y.menu.find_children("*", "Button", true, false).filter(func(x): return not x.is_queued_for_deletion() and x.is_visible_in_tree() and not _dying(x))


func _dying(n: Node) -> bool:
	while n != null:
		if n.is_queued_for_deletion():
			return true
		n = n.get_parent()
	return false


func _press(y, text: String) -> void:
	await process_frame
	for x in _buttons(y):
		if x.text.begins_with(text):
			kit.ok("%s can be pressed" % text, not x.disabled)
			x.pressed.emit()
			await process_frame
			return
	kit.ok("there is a button %s, not only %s" % [text, _buttons(y).map(func(x): return x.text)], false)


func _has(y, text: String) -> bool:
	return y.menu.find_children("*", "Label", true, false).any(func(l): return not _dying(l) and l.text.contains(text))


func _until(what: Callable, seconds := 8.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		await process_frame
	return false


func _go() -> void:
	var port := 20000 + OS.get_process_id() % 20000
	a = _yard("Hartley", "driver", port)
	b = _yard("Lena", "driver", port)
	await process_frame
	await _press(b, "Play together")
	b.party.address = "nonsense"
	await _press(b, "Join")
	kit.ok("a wrong address is said", _has(b, "isn't an address"))
	b.party.address = "127.0.0.1"
	await _press(b, "Join")
	kit.ok("it says that it calls", _has(b, "Calling"))
	await _press(b, "Stop")
	await _press(a, "Play together")
	await _press(a, "Host")
	await _press(b, "Join")
	kit.ok("both are in the room", await _until(func(): return a.party.seats().size() == 2 and b.party.seats().size() == 2 and _has(a, "Lena") and _has(b, "Hartley")))
	kit.ok("the role that was taken became another", b.party.seats()[1].role != "driver")
	kit.ok("the host waits", _buttons(a).any(func(x): return x.text.begins_with("Waiting for Lena") and x.disabled))
	await _press(b, "Scout")
	kit.ok("another role", await _until(func(): return a.party.seats()[1].role == "scout"))
	await _press(b, "I'm ready")
	kit.ok("ready is seen by both", await _until(func(): return _has(a, "ready") and a.party.side.all_ready() and _buttons(a).any(func(x): return x.text == "Begin")))
	await _press(a, "Begin")
	kit.ok("both play", await _until(func(): return a.running and b.running and b.picture.view.has("me")))
	kit.ok("each their own person", a.me == "p1" and b.me == "p2" and b.picture.view.me.name == "Lena" and b.screen != null)
	b.wish({"do": "go", "at": [2.0, 0.0]})
	kit.ok("the friend's order counts at the host's", await _until(func(): return a.world.s.heroes.p2.want.get("kind", "") == "go"))
	# a break of the host
	a._pause(true)
	var t: float = a.world.time
	await _until(func(): return false, 0.6)
	kit.ok("a break doesn't stop the others", a.world.time > t + 0.3)
	a._pause(false)
	a.world.course.end(a.world, "through")
	kit.ok("both get the last page", await _until(func(): return not a.running and not b.running and _has(b, "The host decides")))
	await _press(a, "Again")
	kit.ok("the host begins again for both", await _until(func(): return a.running and b.running and b.picture.view.has("me") and b.world.time < 5.0))
	# the friend falls out and comes back
	b.party.lan._net.destroy()
	b.party.lan._net = null
	b.party.lan._peers = {}
	b.party.stop()
	b._stop()
	kit.ok("the host notices", await _until(func(): return a.party.seats().size() == 1, 12.0))
	b.lobby.ask()
	await _press(b, "Join")
	kit.ok("back in the same person", await _until(func(): return b.running and b.me == "p2" and b.picture.view.has("me") and a.party.seats().size() == 2))
	# goes for good. Somebody new comes in the middle of it, while the host takes a break alone
	b.menu.left.emit()
	kit.ok("the host plays on alone", await _until(func(): return a.party.seats().size() == 1 and a.running))
	a._pause(true)
	b.party.mark_at = "user://tries/pages_new/mark"
	b.menu.set.name = "Mila"
	b.lobby.ask()
	await _press(b, "Join")
	kit.ok("a new person for somebody new", await _until(func(): return b.running and b.me == "p3" and b.picture.view.has("me") and b.picture.view.me.name == "Mila"))
	t = a.world.time
	await _until(func(): return false, 0.4)
	kit.ok("and the break is none any more", a.world.time > t + 0.2 and a.menu.others)
	a._pause(false)
	kit.ok("each sees the other's name", await _until(func(): return a.picture.view.friends.map(func(f): return f.name) == ["Mila"] and b.picture.view.friends.map(func(f): return f.name) == ["Hartley"]))
	a.menu.left.emit()
	kit.ok("the host goes: the friend is told", await _until(func(): return not b.running and b.lobby.shown == "lost" and _has(b, "The host has ended")))
	await _press(b, "Back")
	await _press(b, "Back")
	kit.ok("and is at the first page", _buttons(b).any(func(x): return x.text == "Begin"))
	await _press(b, "Begin")
	kit.ok("alone again", b.running and b.party.kind == "" and b.players.size() == 1)
	b.menu.left.emit()
	kit.done(self)
