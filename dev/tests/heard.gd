extends SceneTree
## body_defilade/sounds.gd with made-up sounds in place of the game's: every noise of the rules is heard, from the right
## side, never too many at once, and nothing is left afterwards.
##   godot --headless --path . --script dev/tests/heard.gd

var _bad := 0
var _n := 0
var _wav: AudioStreamWAV


func _initialize() -> void:
	_wav = AudioStreamWAV.new()
	_wav.format = AudioStreamWAV.FORMAT_16_BITS
	_wav.mix_rate = 8000
	var d := PackedByteArray()
	d.resize(8000)               # half a second
	_wav.data = d
	_go()


func _find(path: String):
	if path.ends_with(".wav"):
		return _wav if path.contains("menu/") or path.contains("made_up") or path.contains("vehicles/") or path.ends_with("_0.wav") or path.ends_with("_1.wav") else null
	return _wav


func _read(path: String):
	if path.contains("shouts"):
		return {"voices": {"a": {"files": {"dry_snow": "a.ogg"}, "takes": [{"line": "CE005", "at": 0.0, "len": 0.2}, {"line": "CE006", "at": 0.2, "len": 0.2}, {"line": "CE007", "at": "x", "len": 0.2}, 7]}, "b": 5}}
	if not path.contains("vehicles"):
		var out := []
		for what in ["shot/ak/50", "shot/ak/250", "shot/pistol/25", "boom/heavy/450"]:
			for i in 11:
				out.append({"kind": what.get_slice("/", 0), "fam": what.get_slice("/", 1), "dist": float(what.get_slice("/", 2)), "file": "made_up_%d.wav" % i})
		return {"samples": out + [7, {"kind": "shot", "fam": "ak", "dist": "far"}]}
	return {"loops": {"truck": ["t.wav"], "idle": 3}, "accents": {"start": ["s.wav"]}}


func _make(find: Callable, read: Callable):
	var s = load("res://dead_ground/body_defilade/sounds.gd").new()
	s.find = find
	s.read = read
	root.add_child(s)
	s.setup(null)
	return s


func _go() -> void:
	await process_frame
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(50, 30, 80), Vector3(50, 0, 50))      # looks to -z, right is +x
	var s = _make(_find, _read)
	_ok("every sound is found", s.missing().is_empty(), str(s.missing()))
	s.frame(0.01, Vector2(50, 50), Vector2.INF, cam, null)
	_ok("samples of a bank", s._ready_ones["bank:gunfire/shot/pistol/25-25"].size() == s.TAKES)
	await _with_the_real_list()

	# whatever the rules call a noise has a sound, or is on the list of those that stay silent on purpose
	var silent := ["voice", "call", "shout", "say", "engine"]
	var rx := RegEx.create_from_string("(?:noise\\.(?:make|only_players)\\(_?w, |[^.]_noise\\()\"([a-z_]+)\"")
	var kinds := {}
	for f in DirAccess.get_files_at("res://dead_ground/rules"):
		if f.ends_with(".gd"):
			for m in rx.search_all(FileAccess.get_file_as_string("res://dead_ground/rules/" + f)):
				kinds[m.get_string(1)] = true
	_ok("the rules name noises", kinds.size() > 15, str(kinds.keys()))
	for k in kinds:
		_ok("a sound for " + k, s.HEARD.has(k) or k in silent)

	for x in [["right", Vector2(70, 50), Vector3.RIGHT], ["left", Vector2(30, 50), Vector3.LEFT], ["ahead", Vector2(50, 20), Vector3.FORWARD], ["behind", Vector2(50, 90), Vector3.BACK]]:
		var to: Vector3 = cam.global_basis.inverse() * (s._where(x[1]) - cam.global_position)
		_ok("from the " + x[0], to.normalized().dot(x[2]) > 0.99, str(to))
	_ok("on the spot: the middle", (cam.global_basis.inverse() * (s._where(Vector2(50, 50)) - cam.global_position)).normalized().dot(Vector3.FORWARD) > 0.99)

	# a shot in sight is told twice and heard once, the own one too
	var me := {"id": "p1", "weapon": {"id": "pistol", "rounds": 5}}
	s.news([{"kind": "noise", "what": "shot", "at": [60, 50], "off": 0.0, "loud": 0.9}, {"kind": "shot", "who": "x", "from": [60, 50], "to": [50, 50]}], {"me": me})
	_ok("one shot", s.played.get("shot", 0) == 1)
	s.news([{"kind": "own", "what": "shot", "at": [50, 50], "far": 60}, {"kind": "shot", "who": "p1", "from": [50, 50], "to": [60, 50]}], {"me": {"id": "p1", "weapon": {"id": "pistol", "rounds": 4}}})
	_ok("one own shot", s.played.get("pistol", 0) == 1 and s.played.shot == 1)
	s.news([], {"me": {"id": "p1", "weapon": {"id": "pistol", "rounds": 8}}})
	_ok("loading", s.played.get("reload", 0) == 1)
	s.news([], {"me": {"id": "p1", "weapon": {"id": "spade"}}})
	s.news([], {"me": me})
	_ok("another weapon isn't loading", s.played.reload == 1)
	_ok("near is louder", s._quiet(0.9) > s._quiet(0.2) + 5.0)

	for i in 200:
		s.moment(["step", "groan", "beat", "shot", "break"][i % 5], Vector2(50 + i % 9, 55), 0.7)
	_ok("not too many at once", s._voices.size() <= s.MOST, str(s._voices.size()))
	_ok("three moans at most", s._voices.filter(func(v): return v.what == "groan").size() <= 3)
	s.moment("engine", Vector2(60, 60), 0.8)
	s.moment("engine", Vector2(66, 60), 0.8)
	_ok("a car that drives is one engine", s._engines.size() == 1)
	for i in 100:
		s.frame(0.1, Vector2(50, 50), Vector2.INF, cam, null)
	_ok("all have ended", s._engines.is_empty() and s._voices.size() <= 4, "%d %d" % [s._engines.size(), s._voices.size()])
	s.news([{"kind": "hit"}, {"kind": "found"}, {"kind": "what"}], {})
	s.rest(true)
	s.rest(false)
	s.let_go()
	await process_frame
	await process_frame
	_ok("nothing is left", not is_instance_valid(s))

	# an update took everything away
	var none = _make(func(_p): return null, func(_p): return null)
	none.frame(0.1, Vector2.ZERO, Vector2.INF, cam, null)
	none.news([{"kind": "noise", "what": "groan", "at": [1, 1], "loud": 0.5}, {"kind": "noise", "what": "engine", "at": [1, 1]}], {"me": me})
	none.moment("door", Vector2.ZERO)
	_ok("what nobody hears doesn't count as played", none.played.is_empty() and none.silent.get("door", 0) == 1, str([none.played, none.silent]))
	_ok("silent without the game's sounds", none._voices.is_empty() and none._engines.is_empty() and not none.missing().is_empty())
	none.let_go()
	await process_frame
	print("%d tries, %d wrong" % [_n, _bad])
	quit(1 if _bad else 0)


## Which files the real game has is in a list that isn't in this repository (`DG_SOUND_LIST`: {"files": [paths], "lists":
## {path: text}}). With it this fails if a sound of ours isn't among them.
func _with_the_real_list() -> void:
	var path := OS.get_environment("DG_SOUND_LIST")
	if path == "":
		print("  not compared with the real game's list (DG_SOUND_LIST)")
		return
	var real: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var files := {}
	for f in real.files:
		files[f] = true
	var s = _make(func(p): return _wav if files.has(p) else null, func(p): return JSON.parse_string(real.lists[p]) if real.lists.get(p) is String else real.lists.get(p))
	s.frame(0.01, Vector2(50, 50), Vector2.INF, null, null)
	_ok("every sound of ours is in the real game", s.missing().is_empty() and s._wind != null, str(s.missing()))
	for x in s._ready_ones:
		print("  %s: %d" % [x, s._ready_ones[x].size()])
	s.let_go()
	await process_frame


func _ok(what: String, yes: bool, more := "") -> void:
	_n += 1
	if not yes:
		_bad += 1
		print("WRONG  ", what, "  ", more)
