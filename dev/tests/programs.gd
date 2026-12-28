extends SceneTree
## Two programs, each with the whole Yard, in one match over a real line on this computer, without windows. They do by
## themselves what dev/two.gd says, and write down what they saw.

var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var folder := OS.get_temp_dir().path_join("dead_ground_two_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var port := 20000 + OS.get_process_id() % 20000
	var running := []
	for who in ["host", "join"]:
		running.append(OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "dev/two.gd", "--", who,
			"port=%d" % port, "name=%s" % ("Hartley" if who == "host" else "Lena"), "role=%s" % ("driver" if who == "host" else "medic"), "tries=" + folder]))
	var until := Time.get_ticks_msec() + 90000
	while running.any(func(p): return OS.is_process_running(p)) and Time.get_ticks_msec() < until:
		OS.delay_msec(100)
	for p in running:
		if OS.is_process_running(p):
			OS.kill(p)
			kit.ok("both end by themselves", false)
	var got := {}
	for n in ["host", "guest", "end"]:
		var v = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(n + ".json"))) if FileAccess.file_exists(folder.path_join(n + ".json")) else null
		got[n] = v if v is Dictionary else {}
		DirAccess.remove_absolute(folder.path_join(n + ".json"))
	DirAccess.remove_absolute(folder)
	if got.host.is_empty() or got.guest.is_empty():
		kit.ok("both got into the match", false)
		kit.done(self)
		return
	kit.ok("names went over", got.host.names == ["Lena"] and got.guest.names == ["Hartley"])
	kit.ok("they see each other in the end", got.host.seen.has("p2") and got.guest.seen.has("p1"))
	if got.host.seen.has("p2"):
		var a: Array = got.host.seen.p2.at
		kit.ok("the friend stands where they believe", Vector2(a[0], a[1]).distance_to(Vector2(got.guest.me[0], got.guest.me[1])) < 0.3)
	kit.ok("both heard both", got.host.said.size() == 2 and got.guest.said.size() == 2)
	kit.ok("the host heard the friend behind them only about there", got.host.said.any(func(n): return n.name == "Lena" and n.off >= 3.0))
	kit.ok("and the friend, who looks away, the host as well", got.guest.said.any(func(n): return n.name == "Hartley" and n.off >= 3.0))
	kit.ok("nothing refused", got.host.told.refused == 0 and got.guest.told.snaps == 0)
	kit.ok("who leaves is noticed", got.end.get("noticed", false))
	kit.done(self)
