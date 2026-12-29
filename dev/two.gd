extends SceneTree
## One of the windows that dev/two.py starts: the whole Yard, with the way in done by itself.
##   godot --path . --script dev/two.gd -- host|join port=24610 name=A role=driver friends=1 [tries=<folder>]
## With `tries` nobody sits there: both go the same made-up way and take pictures at the same moments of the match.

const MOMENTS := [2.0, 6.0, 11.0, 14.0, 19.0]

var yard
var how := {"port": "24610", "name": "", "role": "driver", "friends": "1", "tries": ""}
var host := false
var _next := 0
var _said := []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "host":
			host = true
		elif a.contains("="):
			how[a.get_slice("=", 0)] = a.substr(a.find("=") + 1)
	_go.call_deferred()


func _go() -> void:
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	await process_frame
	root.title = "Dead Ground: %s" % how.name
	yard.menu.set.name = how.name
	yard.menu.set.role = how.role
	yard.menu.set.full = false
	if how.tries != "":
		yard.menu.set.quality = 0		# two at once without a graphics card take long enough
		yard._settings()
	yard.party.alone_here = true
	yard.party.port = int(how.port)
	yard.party.mark_at = "user://tries/%s/mark" % how.name.validate_filename()		# all of them on one computer
	if how.tries != "":
		await _page("start")
		yard.lobby.ask()
		await _page("ask")
	if host:
		var no: String = yard.party.open(how.name, how.role)
		if no != "":
			print(no)
			quit(1)
			return
		yard.lobby.room()
		while yard.party.seats().size() < int(how.friends) + 1:
			await process_frame
		if how.tries != "":
			await _page("room_waits")
		while not yard.party.side.all_ready():
			await process_frame
		if how.tries != "":
			await _page("room")
			await create_timer(4.0).timeout
		yard.begin()
	else:
		for k in 20:
			yard.party.join("127.0.0.1", how.name, how.role)
			yard.lobby.room()
			while yard.party.stage() == "":
				await process_frame
			if yard.party.stage() != "over":
				break
			await create_timer(0.5).timeout
		if how.tries != "":
			await create_timer(4.0).timeout
		yard.party.side.seat(yard.party.seats()[yard.party.mine()].role, true)
		if how.tries != "":
			await _page("room")
	if how.tries != "":
		await _try()


func _page(name_: String) -> void:
	for k in 4:
		await process_frame
	await _keep(name_)


func _keep(name_: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(how.tries.path_join("%s_%s.png" % ["host" if host else "guest", name_]))


# ---------------------------------------------------------------- the made-up way

func _try() -> void:
	while not yard.running or not yard.picture.view.has("me"):
		await process_frame
	yard.set_process_input(false)
	yard.set_process_unhandled_input(false)
	yard.menu.set.steer = "walk"		# the pointer lies still somewhere
	var me: Array = yard.picture.view.me.at
	var did := {}
	while _next < MOMENTS.size():
		await process_frame
		if not yard.running:
			break
		var t: float = yard.world.time
		for n in yard.last_news:
			if n.kind == "say" and n.how == "typed" and not n in _said:
				_said.append(n)
		for step in _steps(me):
			if t >= step[0] and not did.has(step[0]):
				did[step[0]] = true
				for w in step[1]:
					yard.wish(w)
		if t >= MOMENTS[_next]:
			_keep("%02d" % int(MOMENTS[_next]))
			_next += 1
	await create_timer(1.0).timeout
	var v: Dictionary = yard.world.view(yard.me)
	var f := FileAccess.open(how.tries.path_join("%s.json" % ["host" if host else "guest"]), FileAccess.WRITE)
	f.store_string(JSON.stringify({"me": v.me.at, "seen": v.seen, "friends": v.friends, "said": _said, "told": yard.party.side.told, "names": v.friends.map(func(x): return x.name)}))
	f.close()
	if not host:
		# goes for good, then the host does
		yard.party.stop()
		quit()
		return
	var until := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < until and yard.party.seats().size() > 1:
		await process_frame
	f = FileAccess.open(how.tries.path_join("end.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"noticed": yard.party.seats().size() == 1}))
	f.close()
	quit()


## They stand back to back, one walks away behind the other and speaks, and turns up again.
func _steps(me: Array) -> Array:
	if host:
		return [[0.5, [{"do": "look", "at": [me[0], me[1] - 20.0], "keep": true}]], [9.0, [{"do": "say", "text": "Do you see anything?"}]], [12.0, [{"do": "look", "at": [me[0], me[1] + 20.0], "keep": true}]]]
	return [[0.5, [{"do": "look", "at": [me[0], me[1] + 20.0], "keep": true}]], [2.5, [{"do": "go", "at": [me[0] + 2.0, me[1] + 11.0]}, {"do": "look", "at": [me[0], me[1] + 20.0], "keep": true}]], [9.5, [{"do": "say", "text": "Only snow."}]],
		[15.0, [{"do": "go", "at": [me[0] + 3.0, me[1] + 4.5]}, {"do": "look", "at": [me[0], me[1] - 20.0], "keep": true}]]]
