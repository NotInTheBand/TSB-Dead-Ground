extends Node3D
## What is heard in a battle, until we have recordings of our own: sounds that the player's own game brings along, played
## out of the installed game while it runs. None of them is copied, changed or shipped. A sound that an update took away
## stays silent, and so does everything if the part "sounds" in names.gd is missing.
## All of it is heard from where the own person stands, turned like the picture, so it comes from the side on which
## body_yard/marks.gd puts its mark. Everything comes from the news, so nobody hears more than the rules told them.
##   setup(names)   news(list, view)   frame(dt, person, middle, camera, from_person)   wipe()   rest(yes)   let_go()

const FOLDER := "res://Assets/Audio/"
const CRIES := "shouts/"
const ENGINES := "vehicles/"
const MOST := 28             # at once, without wind and engines
const MOST_ENGINES := 4
const SILENT := -60.0
const NEAR := 3.0            # metres around the person in which a sound moves over to the middle
const SHOT_FAR := 90.0       # metres at which a shot in the news is as quiet as it gets
const WIND := -12.0
const ENGINE_STAYS := 2.1    # seconds. The rules tell of a running engine every 1.5
const TAKES := 8             # of one sound at most

## what the rules call it -> what is heard: one or more of [sound, how loud in dB, how high, seconds at most or 0, begins after]
## A sound is the beginning of file names (`kick_thump` stands for kick_thump_0.wav and on), a whole name with its ending,
## `cry:` and `engine:` for what lies in lists of their own, or `bank:<folder>/<kind>/<family>/<from>-<to> metres`.
## Every one of them was in version 0.1.277 of the game. It has no steps, doors, falls or reloading of its own, so those are
## made out of thuds, clicks and clanks, higher or lower than they are.
const HEARD := {
	"step": [["kick_thump", -9.0, 1.75, 0.16], ["hq/type/type", -5.0, 0.4, 0.0, 0.03]],
	"shuffle": [["kick_thump", -11.0, 1.3, 0.2], ["hq/type/type", -6.0, 0.22, 0.0], ["hq/type/type", -9.0, 0.26, 0.0, 0.16]],
	"cloth": [["hq/type/type", -11.0, 0.3, 0.0]],
	"blow": [["kick_thump", -1.0, 1.25, 0.0], ["radio/fx/crash", -13.0, 0.5, 0.0]],
	"fall": [["kick_thump", 1.0, 0.72, 0.0], ["kick_thump", -7.0, 1.1, 0.0, 0.17]],
	"thud": [["kick_thump", 1.0, 0.8, 0.0]],
	"grabbed": [["kick_thump", -3.0, 1.0, 0.0], ["cry:hurt", -2.0, 0.66, 2.0]],
	"groan": [["cry:moan", -3.0, 0.68, 3.4]],
	"scream": [["cry:hurt", 1.0, 1.06, 2.6]],
	"door": [["radio/fx/key_a", -11.0, 0.55, 0.0], ["kick_thump", -7.0, 1.15, 0.0, 0.1]],
	"doors": [["radio/fx/key_a", -14.0, 0.8, 0.0], ["kick_thump", -14.0, 1.6, 0.0, 0.08]],
	"gate": [["vehicles/squeal", -12.0, 1.25, 0.9], ["vehicles/clank", -7.0, 1.0, 0.0, 0.55]],
	"knock": [["kick_thump", -4.0, 1.9, 0.15], ["kick_thump", -5.0, 1.95, 0.15, 0.2], ["kick_thump", -4.0, 1.85, 0.15, 0.4]],
	"beat": [["kick_thump", 1.0, 0.9, 0.0], ["radio/fx/crash", -12.0, 0.35, 0.0]],
	"break": [["kick_thump", 3.0, 0.7, 0.0], ["radio/fx/crash", -5.0, 0.3, 0.0], ["vehicles/clank", -9.0, 0.8, 0.0, 0.08]],
	"crowbar": [["digger_clank", -8.0, 1.5, 0.0], ["radio/fx/crash", -11.0, 0.4, 0.0, 0.2]],
	"glass": [["ricochet_real", -11.0, 1.8, 0.35], ["digger_clank", -11.0, 2.4, 0.0, 0.05], ["hq/type/type", -3.0, 0.9, 0.0, 0.12]],
	"crack": [["kick_thump", -3.0, 1.9, 0.12], ["ricochet_real", -20.0, 0.7, 0.2], ["hq/type/type", -4.0, 0.3, 0.0, 0.25], ["hq/type/type", -8.0, 0.22, 0.0, 0.45]],
	"ping": [["digger_clank", -9.0, 2.2, 0.0]],
	"rummage": [["hq/type/type", -7.0, 0.35, 0.0], ["hq/type/type", -8.0, 0.45, 0.0, 0.16], ["menu/menu_press.wav", -17.0, 0.8, 0.0, 0.28]],
	"hiss": [["radio/fx/hiss", -16.0, 1.0, 1.2]],
	"radio": [["radio_up", -8.0, 1.0, 0.0]],
	"crash": [["kick_thump", 5.0, 0.6, 0.0], ["digger_clank", 1.0, 0.8, 0.0], ["vehicles/clank", -3.0, 0.7, 0.0, 0.1]],
	"alarm": [["car_alarm", -5.0, 1.0, 1.7]],
	"horn": [["car_alarm", -4.0, 0.7, 0.5]],
	"bell": [["digger_clank", -6.0, 0.45, 0.0], ["ricochet_real", -16.0, 0.4, 1.4]],
	"start": [["engine:start", -4.0, 1.15, 2.2]],
	# not told as a noise by the rules
	"shot": [["bank:gunfire/shot/ak/25-75", 0.0, 1.0, 0.0]],
	"pistol": [["bank:gunfire/shot/pistol/25-25", 2.0, 1.0, 0.0]],
	"hit": [["kick_thump", 0.0, 1.35, 0.0], ["hq/type/type", -6.0, 0.25, 0.0]],
	"reload": [["radio/fx/key_a", -10.0, 0.8, 0.0], ["menu/menu_press.wav", -9.0, 0.7, 0.0, 0.4], ["radio/fx/key_a", -9.0, 1.15, 0.0, 0.75]],
	"empty": [["menu/menu_press.wav", -6.0, 1.35, 0.0]],
	"got": [["menu/menu_press.wav", -14.0, 0.75, 0.0]],
	"distant": [["bank:booms/boom/heavy/400-500", -23.0, 0.8, 0.0]],
	"distant_shots": [["bank:gunfire/shot/ak/250-250", -24.0, 0.85, 0.0]],
}
const CRY_LINES := {"moan": ["CE006", "CE007"], "hurt": ["CE005"]}
const AT_ONCE := {"groan": 3, "scream": 2, "shuffle": 4, "step": 6, "shot": 8, "alarm": 1, "horn": 2, "beat": 3}

var on := true
var played := {}             # what: how often it could be heard, for the tries
var silent := {}             # what: how often there was nothing to play for it
var find := Callable(self, "_from_game")         # (path) -> AudioStream or null. The tests put their own here
var read := Callable(self, "_list_from_game")    # (path) -> what a list of the game says

var _names
var _bus := &"Master"
var _ready_ones := {}        # sound -> [[stream, from, seconds or 0], ...]
var _banks := {}             # folder: its list, while we look for our sounds
var _asked := []             # [path, ends, [[key, from, seconds], ...]]: long recordings that are read beside the picture
var _voices := []            # {p, what, at, until, age, fade}
var _free: Array[AudioStreamPlayer3D] = []
var _engines := {}           # id -> {p, at, left, db}
var _wind: AudioStreamPlayer
var _me := Vector2.ZERO
var _late := []              # [seconds, what, at, db]: the next shots of a burst
var _soon := []              # [seconds, what `_play` gets]: the later parts of a sound
var _far_in := 14.0
var _rounds := -1
var _weapon := ""
var _dice := RandomNumberGenerator.new()


func setup(names) -> void:
	_names = names
	name = "DeadGroundSounds"
	_dice.randomize()
	if DisplayServer.get_name() == "headless" and find.get_object() == self:
		on = false               # the battle of a match has a program of its own, which nobody hears
		return
	if names != null and not names.can("sounds"):
		on = false
		return
	if names != null:
		_bus = names.script("fx/menu_music.gd").sfx_bus()        # so the player's own slider for effects counts
	for list in HEARD.values():
		for x in list:
			if not x[0].begins_with("cry:") and not x[0].begins_with("engine:") and not _ready_ones.has(x[0]):
				_ready_ones[x[0]] = _takes(x[0])
	_banks.clear()
	_find_cries()
	_find_engines()
	var wind = find.call(FOLDER + "ambience/wind_0.ogg")
	if wind != null:
		_wind = AudioStreamPlayer.new()
		_wind.stream = wind
		_wind.bus = _bus
		_wind.volume_db = WIND
		_wind.finished.connect(_wind.play)
		add_child(_wind)
		_wind.play()


## Which sounds of HEARD this game doesn't have. Empty is good.
func missing() -> Array:
	var out := []
	for what in HEARD:
		for x in HEARD[what]:
			if _ready_ones.get(x[0], []).is_empty() and not x[0] in out and not _is_asked(x[0]):
				out.append(x[0])
	return out


func _takes(sound: String) -> Array:
	var out := []
	for path in _files(sound):
		var s = find.call(FOLDER + path)
		if s == null:
			break
		out.append([s, 0.0, 0.0])
	return out


func _files(sound: String) -> Array:
	if sound.ends_with(".wav"):
		return [sound]
	if not sound.begins_with("bank:"):
		return range(TAKES).map(func(i): return "%s_%d.wav" % [sound, i])
	var asks := sound.trim_prefix("bank:").split("/")
	if not _banks.has(asks[0]):
		_banks[asks[0]] = read.call(FOLDER + asks[0] + "/bank.json")
	var list = _banks[asks[0]]
	if not list is Dictionary or not list.get("samples") is Array:
		return []
	var fits: Array = list.samples.filter(func(s): return s is Dictionary and s.get("file") is String and s.get("kind") == asks[1] and s.get("fam") == asks[2] \
		and s.get("dist") is float and s.dist >= float(asks[3].get_slice("-", 0)) and s.dist <= float(asks[3].get_slice("-", 1)))
	# spread over the list, or all of them would be from one place
	return range(mini(TAKES, fits.size())).map(func(i): return asks[0] + "/" + fits[i * fits.size() / mini(TAKES, fits.size())].file)


func _from_game(path: String) -> AudioStream:
	return ResourceLoader.load(path) as AudioStream if ResourceLoader.exists(path) else null


func _list_from_game(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


## Moans and cries lie in long recordings, one for each voice, with a list of where each begins.
func _find_cries() -> void:
	var list = read.call(FOLDER + CRIES + "bank.json")
	if not list is Dictionary or not list.get("voices") is Dictionary:
		return
	var many := 0
	for v in list.voices.values():
		if many >= 3 or not v is Dictionary or not v.get("files") is Dictionary or not v.get("takes") is Array:
			continue
		var file = v.files.get("dry_snow", v.files.get("dry_grass"))
		if not file is String:
			continue
		var cuts := []
		for t in v.takes:
			if not t is Dictionary or not t.get("at") is float or not t.get("len") is float or t.len <= 0.05:
				continue
			for kind in CRY_LINES:
				if t.get("line") in CRY_LINES[kind]:
					cuts.append(["cry:" + kind, t.at, t.len])
		if not cuts.is_empty():
			many += 1
			_ask(FOLDER + CRIES + file, cuts)


func _find_engines() -> void:
	var list = read.call(FOLDER + ENGINES + "bank.json")
	if not list is Dictionary:
		return
	for x in [["loops", "truck", "engine:drive"], ["loops", "fastidle", "engine:idle"], ["loops", "idle", "engine:idle"], ["accents", "start", "engine:start"]]:
		var part = list.get(x[0])
		if _ready_ones.has(x[2]) or not part is Dictionary or not part.get(x[1]) is Array:
			continue
		var got := []
		for file in part[x[1]].slice(0, 3):
			var s = find.call(FOLDER + ENGINES + str(file))
			if s != null:
				got.append([s, 0.0, 0.0])
		if not got.is_empty():
			_ready_ones[x[2]] = got


func _ask(path: String, cuts: Array) -> void:
	if find.get_object() != self:
		_put(find.call(path), cuts)
	elif ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
		_asked.append([path, cuts])


func _put(stream, cuts: Array) -> void:
	if stream is AudioStream:
		for c in cuts:
			_ready_ones.get_or_add(c[0], []).append([stream, float(c[1]), float(c[2])])


func _is_asked(sound: String) -> bool:
	return _asked.any(func(a): return a[1].any(func(c): return c[0] == sound))


func _fetch() -> void:
	for a in _asked.duplicate():
		match ResourceLoader.load_threaded_get_status(a[0]):
			ResourceLoader.THREAD_LOAD_LOADED:
				_put(ResourceLoader.load_threaded_get(a[0]), a[1])
				_asked.erase(a)
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_asked.erase(a)


# --- What happens ------------------------------------------------------------------------------

func news(list: Array, view: Dictionary) -> void:
	if not on:
		return
	var me: Dictionary = view.get("me", {})
	for n in list:
		match n.kind:
			"noise":
				var what := str(n.what)
				# a shot in sight comes as news of its own
				if what == "shot" and float(n.get("off", 0.0)) <= 0.0:
					continue
				moment(what, _v(n.at), float(n.get("loud", 0.5)))
			"own":
				if str(n.what) != "shot":
					moment(str(n.what), _v(n.at), 0.8)
			"shot":
				var what := "shot"
				if n.get("who", "") == me.get("id", "?") and str(me.get("weapon", {}).get("id", "")).begins_with("pistol"):
					what = "pistol"
				var loud := clampf(1.0 - _v(n.from).distance_to(_me) / SHOT_FAR, 0.15, 1.0)
				moment(what, _v(n.from), loud)
				for i in range(1, mini(int(n.get("n", 1)), 6)):
					_late.append([i * 0.1, what, _v(n.from), loud])
			"hit":
				moment("hit", _v(n.at) if n.has("at") else _me, 0.9)
			"found":
				moment("got", _me, 0.8)
	# a fuller weapon has been loaded, unless it's another one
	var w: Dictionary = me.get("weapon", {})
	var rounds := int(w.get("rounds", -1))
	if str(w.get("id", "")) == _weapon and _rounds >= 0:
		if rounds > _rounds:
			moment("reload", _me, 0.9)
		elif rounds == 0 and _rounds > 0:
			_late.append([0.45, "empty", _me, 0.8])
	_weapon = str(w.get("id", ""))
	_rounds = rounds


## One thing is heard. `loud` goes from 0 to 1, as the rules say it for this person.
func moment(what: String, at: Vector2, loud := 1.0) -> void:
	if not on:
		return
	if what == "engine":
		_engine(at, loud)
		return
	if not HEARD.has(what) or _voices.filter(func(v): return v.what == what).size() >= AT_ONCE.get(what, 5) * HEARD[what].size():
		return
	var heard := false
	for x in HEARD[what]:
		var takes: Array = _ready_ones.get(x[0], [])
		if takes.is_empty():
			continue
		heard = true
		var take: Array = takes[_dice.randi() % takes.size()]
		var high: float = x[2] * _dice.randf_range(0.94, 1.06)
		var long: float = (take[2] if take[2] > 0.0 else take[0].get_length()) / high
		if x[3] > 0.0:
			long = minf(long, x[3])
		if x.size() > 4:
			_soon.append([x[4], what, take, at, x[1] + _quiet(loud), high, long])
		else:
			_play(what, take, at, x[1] + _quiet(loud), high, long)
	var told := played if heard else silent
	told[what] = told.get(what, 0) + 1


## Half as loud for the ear every 10 dB, and the quietest is still there.
func _quiet(loud: float) -> float:
	return lerpf(-24.0, 0.0, sqrt(clampf(loud, 0.0, 1.0)))


func _play(what: String, take: Array, at: Vector2, db: float, high: float, long: float) -> void:
	if _voices.size() >= MOST:
		return
	var p: AudioStreamPlayer3D = _free.pop_back() if not _free.is_empty() else _new_player()
	p.stream = take[0]
	p.volume_db = minf(db, 6.0)
	p.pitch_scale = high
	var v := {"p": p, "what": what, "at": at, "long": long, "age": 0.0, "db": p.volume_db}
	_voices.append(v)
	p.global_position = _where(at)
	p.play(take[1])


func _new_player() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = _bus
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED       # how loud, the rules say
	p.attenuation_filter_cutoff_hz = 20500.0
	p.max_db = 6.0
	add_child(p)
	return p


## Cars have no names in the news, so whatever engine is near the place of an earlier one is the same.
func _engine(at: Vector2, loud: float) -> void:
	var takes: Array = _ready_ones.get("engine:drive", _ready_ones.get("engine:idle", []))
	if takes.is_empty():
		return
	var best = null
	for e in _engines:
		if _engines[e].at.distance_to(at) < 24.0 and (best == null or _engines[e].at.distance_to(at) < _engines[best].at.distance_to(at)):
			best = e
	if best == null:
		if _engines.size() >= MOST_ENGINES:
			return
		var p := _new_player()
		p.stream = takes[_dice.randi() % takes.size()][0]
		p.pitch_scale = _dice.randf_range(1.15, 1.35)
		p.volume_db = SILENT
		p.finished.connect(p.play)
		best = p.get_instance_id()
		_engines[best] = {"p": p, "at": at, "to": at, "left": 0.0, "db": SILENT, "want": 0.0}
		p.global_position = _where(at)
		p.play()
		played["engine"] = played.get("engine", 0) + 1
	_engines[best].to = at
	_engines[best].left = ENGINE_STAYS
	_engines[best].want = -8.0 + _quiet(loud)


# --- In every picture ----------------------------------------------------------------------------

var _ear := Transform3D.IDENTITY
var _right := Vector2.RIGHT
var _front := Vector2.UP


## `person` and `middle` (of the picture) in the scene's own places. `from_person`: the player's switch for hearing from
## there. `ear`: whatever hears for the player at the moment.
func frame(dt: float, person: Vector2, middle: Vector2, camera: Camera3D, ear: Node3D, from_person := true) -> void:
	if not on:
		return
	_fetch()
	_me = person if from_person or middle == Vector2.INF else middle
	if is_instance_valid(camera):
		var b := camera.global_basis
		_right = Vector2(b.x.x, b.x.z).normalized()
		_front = Vector2(_right.y, -_right.x)
		_ear = ear.global_transform if is_instance_valid(ear) else camera.global_transform
	for x in _late.duplicate():
		x[0] -= dt
		if x[0] <= 0.0:
			_late.erase(x)
			moment(x[1], x[2], x[3])
	for x in _soon.duplicate():
		x[0] -= dt
		if x[0] <= 0.0:
			_soon.erase(x)
			_play(x[1], x[2], x[3], x[4], x[5], x[6])
	for v in _voices.duplicate():
		v.age += dt
		var left: float = v.long - v.age
		if left <= 0.0 or not v.p.playing and v.age > 0.2:
			_end(v)
			continue
		v.p.global_position = _where(v.at)
		if left < 0.12:
			v.p.volume_db = lerpf(SILENT, v.db, left / 0.12)
	for id in _engines.keys():
		var e: Dictionary = _engines[id]
		e.left -= dt
		e.at = e.at.lerp(e.to, 1.0 - exp(-2.0 * dt))
		e.db = lerpf(e.db, e.want if e.left > 0.0 else SILENT, 1.0 - exp(-(4.0 if e.left > 0.0 else 1.5) * dt))
		e.p.volume_db = e.db
		e.p.global_position = _where(e.at)
		if e.left < -4.0:
			e.p.queue_free()
			_engines.erase(id)
	# the front, a long way off. It means nothing and has no mark
	_far_in -= dt
	if _far_in <= 0.0:
		_far_in = _dice.randf_range(11.0, 38.0)
		var way := _me + Vector2(_dice.randf_range(-250.0, 250.0), -600.0)
		if _dice.randf() < 0.5:
			moment("distant", way)
		else:
			for i in _dice.randi_range(3, 7):
				_late.append([i * 0.13, "distant_shots", way, 1.0])


## A place around whatever hears, on the side where the source lies for somebody who looks at the picture.
func _where(at: Vector2) -> Vector3:
	var to := at - _me
	var far := to.length()
	var side := Vector3(to.dot(_right), 0.0, -to.dot(_front)) / maxf(far, NEAR)
	side.z -= 1.0 - minf(far / NEAR, 1.0)
	return _ear.origin + _ear.basis.orthonormalized() * (side.normalized() if side.length() > 0.01 else Vector3.FORWARD) * 4.0


func _end(v: Dictionary) -> void:
	v.p.stop()
	_free.append(v.p)
	_voices.erase(v)


# --- Breaks and the end --------------------------------------------------------------------------

func wipe() -> void:
	for v in _voices.duplicate():
		_end(v)
	for id in _engines:
		_engines[id].p.queue_free()
	_engines.clear()
	_late.clear()
	_soon.clear()
	_rounds = -1


## Nothing goes on while the battle stands still.
func rest(yes: bool) -> void:
	for v in _voices:
		v.p.stream_paused = yes
	for e in _engines.values():
		e.p.stream_paused = yes
	if _wind != null:
		_wind.stream_paused = yes


func let_go() -> void:
	on = false
	wipe()
	for a in _asked:             # or Godot keeps what nobody fetched
		ResourceLoader.load_threaded_get(a[0])
	_asked.clear()
	_ready_ones.clear()
	queue_free()


func _v(a) -> Vector2:
	return Vector2(a[0], a[1])
