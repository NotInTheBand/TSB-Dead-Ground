extends Node3D
## A person made of simple parts, who moves by a few sums instead of recorded movements. From above only the outline and
## the gait are to be seen, so these have to tell everything: a soldier is compact and upright, a dead one crooked and
## open, with a leg that drags.
## A finished model can take the place of the parts: see `wear`.

const SCALE := 1.2			# a little larger than life, or nobody finds them from 40 m
const SKIN := Color("#b08f78")
const DEAD_SKIN := Color("#77735f")
const OLIVE := Color("#5b6244")
const HELD_AS := {"machine_gun": "machinegun"}		# what the rules call something else than its model
const LONG := ["rifle", "machinegun", "rifle_sniper", "hunting_rifle", "carbine"]		# held with both hands
const OLIVE_DARK := Color("#474d37")
const BOOT := Color("#26231f")
const CLOTHES := {		# coat or jacket, trousers, how long the coat is
	"soldier": [Color("#6d7050"), Color("#5d6046"), 0.0],
	"coat_grey": [Color("#a2a39c"), Color("#34353a"), 0.55],
	"coat_brown": [Color("#74553c"), Color("#3c3a36"), 0.55],
	"coat_white": [Color("#d6d4c6"), Color("#55585a"), 0.6],
	"sheepskin": [Color("#a08a66"), Color("#4a443b"), 0.4],
	"work_yellow": [Color("#b99433"), Color("#50504a"), 0.0],
	"work_blue": [Color("#4a6885"), Color("#3e4d60"), 0.0],
	"coat_red": [Color("#7d3c37"), Color("#3a3a3e"), 0.5],
	"coat_green": [Color("#4e6153"), Color("#3f3d3a"), 0.5],
}
const FLOOR_ACTS := ["lie", "fall", "down", "crawl", "rise"]

static var _shaders			# shaders.gd
static var size := SCALE		# in a battle of Defilade they stand beside the game's own soldiers, as tall as those
static var _made := {}		# meshes, shared by everybody who looks the same

const FAINT := 0.4			# how much of the light an infected in sight has without the pointer

var K
var who := ""
var kind := ""
var look := {}
var dead := false			# infected
var helmet := false
var movement := "stand"
var facing := 0.0
var shaded := false			# a copy as last seen: it never moves
var weapon := ""

var _joints := {}
var _aim_from := Quaternion.IDENTITY		# the back of somebody who aims, as the body has it
var _laid := false			# the weapon lies in the snow
var _slung := ""
var _on_back: MeshInstance3D
var _punches := 0
var _want := {}
var _parts: Array[MeshInstance3D] = []
var _body: Node3D			# lies down as a whole
var _hand: Node3D
var _held := {}
var _steps := 0.0
var _since := 0.0			# in this movement
var _time := 0.0
var _was := Vector2.INF
var _speed := 0.0
var _side := 0.0			# how far the legs turn away from the look, for walking sideways
var _back := 1.0
var _lay := 0.0				# 1 on the face, -1 on the back
var _odd := 0.0				# makes each one differ
var _ghost := 0.0
var _carried := ""
var _loads := {}				# what was carried so far -> its picture
var _gone := false
var _shade := 0.0
var _under: MeshInstance3D
var _upper := []			# head, chest and arms: where snow lies
var _snow := 0.0
var _snow_from := 0.0
var _air := 0.0
var _sheet: MeshInstance3D
var _edge := Color.TRANSPARENT
var _flash := 0.0
var _fired := 9.0				# seconds since the last shot
var _hulls := []			# the light around them: the same parts once more, a little larger
var _glow: ShaderMaterial
var _told := []				# colour and strength that it has
var _behind: ShaderMaterial		# what shines through a wall, for whoever the player leads
var _through := Color.TRANSPARENT
var _much := 0.0			# how strong it is now
var _faint := 0.0			# and how strong while nobody points at them (`aura`)
var _faint_colour := Color.WHITE
var _colour := Color.WHITE
static var _flare: ShaderMaterial
static var _people			# people.gd, shared by all
var _model: Node3D			# one of our people in place of the parts
var _player: AnimationPlayer
var _bones: Skeleton3D
var _skin: MeshInstance3D
var _near := []				# its full mesh and skin, while the simple one is on
var _torch: MeshInstance3D
var _lies := {}				# how this body lies on its back
var _as := ""				# whose body
var _clip := ""
var _aim := 0.0				# how far the pistol is up
var _aiming := {}
var _gait := []				# of the dead: the clips for wandering, coming and hurrying
var _lean := Vector3.ZERO	# and how they hold themselves, a little different for each
var _before := ""			# the movement before this one
var _blows := 0
var _struck := -9.0			# when the last one was, by _time
var _thrown := 1.0			# 1 backwards, -1 forwards: hit from behind
var _spine := -1
var _nape := -1
var _lighting := {}


func setup(lib, id: String, new_kind: String, new_look: Dictionary) -> void:
	K = lib.of("body_yard/kit")
	_shaders = lib.of("body_yard/shaders")
	who = id
	kind = new_kind
	look = new_look
	helmet = kind == "stander_helmet" or look.get("kind", "") == "stander_helmet"
	dead = kind == "infected" or kind.begins_with("stander") or kind == "liar"
	_odd = (absi(hash(id)) % 1000) / 1000.0
	_time = _odd * 20.0
	_air = _odd * 3.0
	scale = Vector3.ONE * size * (0.96 + 0.08 * _odd)
	_make(lib)
	if look.get("sheet", false):
		_cover(lib)
	_set_all("reach", -1.0)
	_set_all("ghost", 0.0)


## Puts one of our people (art/people) in the place of the parts. Where there is none, the parts stay.
func _wear(lib) -> bool:
	_find_people(lib)
	var body := body_of(kind, look, who)
	var pack: Dictionary = _people.worn(body[0], str(look.get("pack", "")))
	_lies = _people.about.people.get(body[0], {}) if pack.is_empty() else pack
	# a vest needs a free back, too. What was there hangs outside of it
	var vest: Array = _people.vest(str(look.get("vest", "")))
	var over: Dictionary = _people.over_vest(body[0], str(look.get("pack", ""))) if not vest.is_empty() else {}
	if not over.is_empty():
		_lies = over
		pack = over
	_model = _people.person(body[0] + ("" if pack.is_empty() else "_pack"))
	if _model == null:
		return false
	_as = body[0]
	add_child(_model)
	_player = _model.get_node("Player")
	_bones = _model.get_node("Skeleton3D")
	_body.queue_free()
	_body = null
	_skin = _bones.get_node("Body")
	_parts = [_skin]
	_upper = [_skin]
	_put_coat(body[1])
	if dead:
		_walk_as(absi(hash(who)))
	for n in ["RightHand", "LeftHand", "Head", "Spine"]:
		var on := BoneAttachment3D.new()
		_bones.add_child(on)
		on.bone_name = n
		_joints[n] = on
	for i in vest.size():
		if i == 0 or str(look.get("pack", "")) != "":
			var m := MeshInstance3D.new()
			m.name = "Vest" if i == 0 else "VestStraps"
			m.mesh = vest[i][0]
			m.skin = vest[i][1]
			m.custom_aabb = _skin.custom_aabb
			_bones.add_child(m)
			m.skeleton = NodePath("..")
			K.put(m, "tint", Color.WHITE)
			_parts.append(m)
			_upper.append(m)
	if not pack.is_empty():
		var bone: int = _bones.find_bone(_people.packs.bone)
		var back := BoneAttachment3D.new()
		_bones.add_child(back)
		back.bone_name = _people.packs.bone
		for one in [[str(look.get("pack", "")) + "_worn", "at"], ["own_" + body[0].trim_suffix("_civil"), "own_at"]]:
			var mesh: Mesh = _people.tool(one[0]) if pack.has(one[1]) else null
			if mesh != null:
				var at: Array = pack[one[1]]
				var on := Node3D.new()
				back.add_child(on)
				on.transform = _bones.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis(), Vector3(at[0], at[1], at[2]))
				_part(on, "back/" + one[0], func(_k): pass, mesh)
	for i in _people.about.people[body[0]].get("drags", 0):
		_part(self, "drags/%d" % i, _rag.bind(i))
		_rags.append(_parts[-1])
	_hand = Node3D.new()
	_joints.RightHand.add_child(_hand)
	_hand.transform = _people.grip("held")
	if look.get("tin", false):
		_part(_joints.LeftHand, "tin", func(k): k.pole(K.PLAIN, Vector3(0, 0.05, 0.05), Vector3(0, 0.17, 0.05), 0.05, 0.05, Color("#a3a59f"), 8))
	_play(_clip_now(), 0.0)
	_player.advance(0.0)
	return true


## Which of the gaits is theirs. By the id, so that it is the same on every computer and after loading, and two who come one
## after the other never walk alike.
func _walk_as(n: int) -> void:
	var all: Dictionary = _people.about.get("gaits", {})
	if all.is_empty():
		return
	var may: Array = _people.about.people[_as].get("gaits", all.keys().filter(func(k): return not k.begins_with("old_")))
	_gait = all["reach" if kind == "liar" else may[n % may.size()]]
	_lean = Vector3(((n / 7) % 100) / 99.0 - 0.4, ((n / 11) % 100) / 99.0 - 0.5, ((n / 13) % 100) / 99.0 - 0.5) * Vector3(0.2, 0.16, 0.2)
	_spine = _bones.find_bone("Spine")
	_nape = _bones.find_bone("Head")


static func _find_people(lib) -> void:
	if _people == null:
		_people = lib.of("body_yard/people").new()
		if not _people.setup(lib):
			_people.about = {"people": {}}


## Before a place where the oldest walk: from now on `warm` makes them ready, too.
static func far_south(lib) -> void:
	_find_people(lib)
	_people.far_south = true


## Reads one more kind of person from the disk, so that nobody has to be waited for when they come round a corner.
## False once all are there.
static func warm(lib) -> bool:
	_find_people(lib)
	return _people.one_more()


## Which of our people somebody is, and the colour of the coat (transparent: as painted).
static func body_of(kind_: String, look_: Dictionary, id: String) -> Array:
	var clear := Color.TRANSPARENT
	var n := absi(hash(id))
	if kind_ == "infected" or kind_.begins_with("stander") or kind_ == "liar":
		if kind_ == "stander_helmet" or look_.get("kind", "") == "stander_helmet":
			return ["helmet_infected", clear]
		if look_.get("age", "") == "bound":		# the Bound: somebody nursed him, wrapped him up and tied him when he turned
			return ["semyon_bound", clear]
		if look_.get("age", "") == "wind":		# the Windward Side: ice on his right half, from days in the wind
			return ["soldier_east_wind" if str(look_.get("clothes", "soldier")).begins_with("soldier") else "semyon_wind", clear]
		if look_.get("age", "") == "old":		# the Frozen Coat: weeks out there, the coat a board of ice
			match look_.get("clothes", "soldier"):
				"soldier", "soldier_east":
					return ["soldier_east_old", clear]
				"sheepskin", "coat_white":
					return ["semyon_old", clear]
				"work_blue", "coat_green":
					return ["towns_b_old", clear]
				"coat_grey":
					return ["towns_a_old", clear]
			return [["man_old", "semyon_old"][n % 2], clear]
		if look_.has("coat"):
			return [["towns_a_infected", "nina_infected"][n % 2], clear] if str(look_.get("model", "")).begins_with("woman") else ["man_infected", Color(look_.coat)]
		var c: String = look_.get("clothes", "soldier")
		match c:
			"soldier":
				return [["stander", "soldier_west_infected"][n % 2], clear]
			"soldier_east":
				return ["soldier_east_infected", clear]
			"sheepskin":
				return ["semyon_infected", clear]
			"coat_white":
				return ["nina_infected", clear]
			"work_blue":
				return ["towns_b_infected", clear]
			"work_yellow":
				return ["man_infected", clear]
			"coat_green":
				return ["towns_c_infected", clear]
			"coat_grey":
				return [["towns_a_infected", clear], ["man_infected", CLOTHES[c][0]]][n % 2]
		return [["towns_c_infected", clear], ["man_infected", CLOTHES[c][0] if CLOTHES.has(c) else CLOTHES.coat_brown[0]]][n % 2]
	if str(look_.get("role", "")) in ["driver", "signaller", "medic", "scout"]:
		return [look_.role + ("_civil" if look_.get("wears", "") == "civil" else ""), clear]
	if id in ["zakhar", "timur", "lyosha", "kostya", "polina", "nina", "semyon", "anatoly", "vera", "ivan"]:
		return [id, clear]
	if kind_ == "hero":
		return ["driver", clear]
	if look_.get("clothes", "") == "soldier_east":
		return [["soldier_east", "soldier_east_2"][n % 2], clear]
	if look_.has("coat"):
		if str(look_.get("model", "")).begins_with("woman"):
			return [["towns_a", "nina"][n % 2], clear]
		return ["man", Color(look_.coat)]
	match str(look_.get("clothes", "soldier")):
		"soldier":
			return [["soldier_west", "soldier_west_2"][n % 2], clear]
		"work_blue":
			return ["towns_b", clear]
		"coat_grey":
			return ["towns_a", clear]
		"coat_green":
			return ["towns_c", clear]
		"coat_white":
			return ["nina", clear]
		"sheepskin":
			return ["semyon", clear]
		"work_yellow":
			return ["man", clear]
	return ["man", CLOTHES.get(look_.get("clothes", ""), CLOTHES.coat_brown)[0]]


## What somebody carries on the body. If that changes, they need another figure.
static func wears(look_: Dictionary) -> String:
	return "%s %s" % [look_.get("pack", ""), look_.get("vest", "")]


func _put_coat(c: Color) -> void:
	K.put(_skin, "coat", Color(c, 1.0) if c.a > 0.5 else c)


# ------------------------------------------------------------------ how our people move

const LEGS := ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes", "Hips"]
const ARM_LEFT := ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand"]

## The clip for what somebody does at the moment.
func _clip_now() -> String:
	var goes := _speed > 0.12
	var own: Dictionary = _people.about.people[_as].get("clips", {})
	if dead:
		match movement:
			"sit":
				return "sit_dead"
			"wander":
				return _goes_as(0) if goes else own.get("stand", "stand")
			"come":
				return _goes_as(1)
			"hurry", "run":
				return _goes_as(2)
			"grab":
				return "grab"
			"blow":
				return "grab"
			"hit":
				if _time - _struck > _since + 0.1 and _before != "grab" or _since > 1.6 and _before != "grab" and not goes:
					return "beat"		# nobody struck them: they are at a door
				if _since < 0.9:
					if own.has("hit"):
						return own.hit
					return "hit_c" if _thrown < 0.0 else ["hit_b", "hit_d", "hit"][(absi(hash(who)) + _blows) % 3]
				return _goes_as(1) if goes else own.get("stand", "stand")
			"lie", "fall", "down":
				return "fall"
			"rise":
				return "sit_rise" if look.get("sits", false) else "rise"
			"crawl":
				return "down_crawl"
		return "sit_dead" if look.get("sits", false) and not goes else (_goes_as(0) if goes else own.get("stand", "stand"))
	match movement:
		"grab", "grabbed", "struggle":
			return "grabbed"
		"blow":
			if _since < 0.55:
				return "strike"
		"search":
			return "search"
		"kneel":
			return "help_up"
		"sit":
			return "sit_drive"
		"cower":
			return "cower"
		"lie", "fall", "down":
			return "down_lie"
		"crawl":
			return "down_crawl"
		"rise":
			return "get_up"
		"talk", "knock":
			if not goes:
				return "call_out" if fmod(_time, 5.0) < 1.8 or movement == "knock" else "idle"
		"punch":
			if _since < 0.76:
				return "punch" if _punches % 2 == 0 else "punch_b"
			return "guard"
		"reel":
			return "reel" if _since < 1.1 else "guard"
		"guard":
			if not goes:
				return "guard"
		"held":
			if not goes:
				return "held_back"
		"part":
			return "hold_apart"
	if not goes:				# what they tell others without a word
		match movement:
			"halt", "wave_off", "beckon", "hands_up":
				return movement
			"warn":
				return "warn_rifle" if weapon in LONG else "halt"
			"lower":
				if weapon in LONG and _since < 1.45:
					return "lower_rifle"
	var soldier: bool = kind == "hero" or weapon != "" or str(look.get("clothes", "soldier")).begins_with("soldier")
	if not goes:
		return "idle_rifle" if weapon in LONG else "hero_idle" if soldier else "idle"
	if _back < 0.0:
		return "hero_back"
	if movement == "creep":
		return "hero_creep"
	if movement == "run" or _speed > 2.6:
		return "hero_run" if soldier else "run_scared"
	return "walk_rifle" if weapon in LONG else "hero_walk" if soldier else "walk"


func _goes_as(how: int) -> String:
	return _gait[how] if not _gait.is_empty() else ["wander", "come", "hurry"][how]


## How fast a clip has to run for its feet to stay where they stand.
func _keep_step(clip: String) -> float:
	if _people.pace.get(clip, 0.0) <= 0.0 or movement == "grab":
		return 1.0
	return clampf(_speed / (_people.pace[clip] * scale.x * _model.scale.x), 0.15, 2.2)


func _play(clip: String, fade: float) -> void:
	if not _player.has_animation(clip):
		clip = "idle"
	var how := 1.0
	if clip == _clip:
		_player.speed_scale = _keep_step(clip) if _people.pace.get(clip, 0.0) > 0.0 else _player.speed_scale
		return
	# from one walk into the next the same leg stays in front
	var share := _odd
	if dead and _people.pace.get(_clip, 0.0) > 0.0:
		share = _player.current_animation_position / maxf(_player.current_animation_length, 0.01)
	_clip = clip
	match clip:
		"strike":
			how = 1.7
		"fall":
			how = 1.6 if movement == "fall" else 1.0
		"rise", "sit_rise":
			how = _player.get_animation(clip).length / (12.0 if look.get("sheet", false) else 2.2)
	_player.speed_scale = _keep_step(clip) if dead else 1.0
	_player.play(clip, fade, how)
	if movement == "lie" and clip == "fall":		# has been lying there for long
		_player.seek(_player.current_animation_length, true)
	elif _player.get_animation(clip).loop_mode != Animation.LOOP_NONE and (fade == 0.0 or dead and _people.pace.get(clip, 0.0) > 0.0):
		_player.seek(share * _player.current_animation_length)


func _move_body(dt: float) -> void:
	var clip := _clip_now()
	if movement in ["shoot", "blow", "hit", "punch", "reel"] and _since == dt and _clip == clip and not _player.get_animation(clip).loop_mode:
		_clip = ""		# once more
		_player.stop(true)
	_play(clip, 0.12 if movement in ["hit", "blow", "grabbed"] else 0.07 if movement in ["punch", "reel"] else 0.22)
	_player.advance(dt)
	var lying := movement in FLOOR_ACTS and not (_clip in ["get_up", "rise", "sit_rise"] and _since > 0.75)
	_lay = lerpf(_lay, 1.0 if lying else 0.0, 1.0 - exp(-dt * (6.0 if lying else 2.5)))
	var on_back := _lay if _clip in ["down_lie", "get_up"] else 0.0
	_model.rotation.x = deg_to_rad(float(_lies.get("lie_tilt", 0.0))) * on_back
	# whoever lies has the middle of the body where the rules have the person, not the feet
	var middle := _bones.get_bone_pose_position(_bones.find_bone("Hips")) * _model.scale.x
	_model.position = Vector3(middle.x, 0.0, middle.z) * _lay
	_model.position.y = float(_lies.get("lie_tilt_lift", 0.0)) * on_back
	if _spine >= 0 and _lay < 0.9 and not movement in ["sit", "grab"] and not look.get("sits", false):
		_sway()
	if dead or _lay > 0.1 or not _clip in ["hero_idle", "hero_walk", "hero_back", "hero_run", "hero_creep", "idle", "walk", "idle_rifle", "walk_rifle"]:
		_aim = move_toward(_aim, 0.0, dt * 6.0)
		return
	# the legs go where they walk, the chest looks where they look
	if absf(_side) > 0.02:
		var hips := _bones.find_bone("Hips")
		var back := _bones.find_bone("Spine")
		var h := _bones.get_bone_pose_rotation(hips)
		var turned := Quaternion(Vector3.UP, -_side) * h
		_bones.set_bone_pose_rotation(hips, turned)
		_bones.set_bone_pose_rotation(back, turned.inverse() * h * _bones.get_bone_pose_rotation(back))
	var aims := movement == "aim" or movement == "shoot" and _since < 1.2 or _fired < 0.7
	_aim = move_toward(_aim, 1.0 if aims else 0.0, dt * (12.0 if aims else 3.0))
	if _aim > 0.0:
		if _aiming.is_empty():
			var most := []
			for i in _bones.get_bone_count():
				if not _bones.get_bone_name(i) in LEGS or _bones.get_bone_name(i) == "Hips":
					most.append(_bones.get_bone_name(i))
			_aiming = _people.pose("aim_rifle" if weapon in LONG else "aim_pistol", most)
			_aim_from = _aiming.Hips * _aiming.Spine
			_aiming.erase("Hips")
		# the hips stay with the legs, so the back makes up for them, or the barrel would point past what he looks at
		_aiming.Spine = _bones.get_bone_pose_rotation(_bones.find_bone("Hips")).inverse() * _aim_from
		_blend(_aiming, _aim)
		var kick := exp(-minf(_since if movement == "shoot" else 9.0, _fired) * 14.0) * 0.35 * _aim
		var arm := _bones.find_bone("Head")
		_bones.set_bone_pose_rotation(arm, _bones.get_bone_pose_rotation(arm) * Quaternion(Vector3.RIGHT, -kick * 0.4))
	if _torch != null and _torch.visible and _aim < 0.5 and not weapon in LONG:
		if _lighting.is_empty():
			_lighting = _people.pose("hold_torch", ARM_LEFT)
		_blend(_lighting, 1.0 - _aim * 2.0)


## How this one holds himself, and a blow that only shakes him while he walks on. The legs keep their step.
func _sway() -> void:
	var turn := _lean * (1.0 - _lay)
	var since := _time - _struck
	if since < 0.8 and movement != "hit":
		var hard := minf(since / 0.07, 1.0) * exp(-maxf(since - 0.07, 0.0) * 5.5)
		var side := 1.0 if _blows % 2 == 0 else -1.0
		turn += Vector3(-0.55 * _thrown, 0.55 * side, 0.22 * side) * hard
		_bones.set_bone_pose_rotation(_nape, _bones.get_bone_pose_rotation(_nape) * Quaternion.from_euler(Vector3(0.5 * _thrown, 0.3 * side, 0.25 * side) * hard))
	_bones.set_bone_pose_rotation(_spine, _bones.get_bone_pose_rotation(_spine) * Quaternion.from_euler(turn))


# ---------- feet that stay where they stand while the body turns

const REACH := 0.2			# metres a foot stays behind before it steps after the body
const STEP := 0.26			# seconds for such a step
var _rags := []			# what the Bound drags along, piece by piece, and where its joints lie
var _trail := []
var _feet := []				# for each leg {hip, knee, foot, low, lock, yaw, off, turned, step, was}
var _turning := 0.0			# seconds until the feet are left to the clip again
var _faced := INF
var _moved := Vector3.ZERO	# since the picture before

## After everything else has moved the bones. The clips keep the feet still only straight ahead, so in a turn they would
## slide. Costs nothing while somebody goes straight on or stands still.
func _plant(dt: float) -> void:
	if _faced == INF:
		_faced = rotation.y
	var by := angle_difference(_faced, rotation.y)
	_faced = rotation.y
	if absf(by) > 0.35 * dt:
		_turning = 0.4
	_turning -= dt
	if _turning <= 0.0 or _lay > 0.05 or not _near.is_empty() or not is_inside_tree():
		_feet = []
		return
	if _feet.is_empty():
		for side in ["Left", "Right"]:
			var foot := _bones.find_bone(side + "Foot")
			_feet.append({"hip": _bones.find_bone(side + "UpperLeg"), "knee": _bones.find_bone(side + "LowerLeg"), "foot": foot, "low": _bones.get_bone_global_rest(foot).origin.y,
				"lock": Vector3.INF, "yaw": 0.0, "off": Vector3.ZERO, "turned": 0.0, "step": 0.0, "was": Vector3.INF})
	var x := _bones.global_transform
	var size := x.basis.get_scale().x
	var fade := clampf(_turning / 0.2, 0.0, 1.0)
	for f in _feet:
		var own := _bones.get_bone_global_pose(f.foot)
		var at := x * own.origin
		var lift := 0.0
		# does the clip itself swing it forward at the moment? Then it comes down where the clip wants it. Many of the dead
		# hardly lift their feet, so the height alone doesn't tell
		var goes: float = ((own.origin - f.was) * size + x.basis.inverse() * size * _moved).length() / maxf(dt, 0.001) if f.was != Vector3.INF else 0.0
		f.was = own.origin
		if own.origin.y > f.low + 0.045 / size or goes > 0.35 + _speed * 0.4 or _speed > 2.6:
			f.lock = Vector3.INF
			f.step = 0.0
			f.off *= exp(-dt * 14.0)
			f.turned *= exp(-dt * 14.0)
		elif f.step > 0.0:
			f.step -= dt
			f.off *= exp(-dt * 16.0)
			f.turned *= exp(-dt * 16.0)
			f.lock = Vector3.INF
			lift = 0.07 * sin(PI * clampf(f.step / STEP, 0.0, 1.0))
		else:
			if f.lock == Vector3.INF:
				f.lock = at + f.off
				f.yaw = rotation.y + f.turned
			f.off = f.lock - at
			f.off.y = 0.0
			f.turned = angle_difference(rotation.y, f.yaw)
			var other: Dictionary = _feet[1] if f == _feet[0] else _feet[0]
			if (f.off.length() > REACH or absf(f.turned) > 0.6) and other.step <= 0.0 and other.lock != Vector3.INF:
				f.step = STEP
			f.off = f.off.limit_length(REACH * 1.6)
			f.turned = clampf(f.turned, -0.9, 0.9)
		if f.off.length_squared() > 0.00001 or absf(f.turned) > 0.01 or lift > 0.0:
			_leg_to(f, own, x.basis.inverse() * ((f.off * fade) + Vector3(0, lift, 0)), f.turned * fade)


## Bends one leg so that its foot stands `off` away from where it is, turned by `yaw`.
func _leg_to(f: Dictionary, foot: Transform3D, off: Vector3, yaw: float) -> void:
	var hip := _bones.get_bone_global_pose(f.hip)
	var knee := _bones.get_bone_global_pose(f.knee)
	var a := hip.origin.distance_to(knee.origin)
	var b := knee.origin.distance_to(foot.origin)
	var to := foot.origin + off - hip.origin
	var far := clampf(to.length(), absf(a - b) + 0.01, (a + b) * 0.998)
	var up := hip.origin - knee.origin
	var down := foot.origin - knee.origin
	var n := up.cross(down)
	n = n.normalized() if n.length_squared() > 0.0000001 else hip.basis.x.normalized()
	var bend := Quaternion(n, acos(clampf((a * a + b * b - far * far) / (2.0 * a * b), -1.0, 1.0)) - up.angle_to(down))
	var swing := Quaternion((knee.origin + bend * down - hip.origin).normalized(), to.normalized())
	var thigh := swing * hip.basis.get_rotation_quaternion()
	var shin := swing * bend * knee.basis.get_rotation_quaternion()
	var sole := Quaternion(Vector3.UP, yaw) * foot.basis.get_rotation_quaternion()
	var above := _bones.get_bone_global_pose(_bones.get_bone_parent(f.hip)).basis.get_rotation_quaternion()
	_bones.set_bone_pose_rotation(f.hip, above.inverse() * thigh)
	_bones.set_bone_pose_rotation(f.knee, thigh.inverse() * shin)
	_bones.set_bone_pose_rotation(f.foot, shin.inverse() * sole)


func _blend(to: Dictionary, share: float) -> void:
	for b in to:
		var i := _bones.find_bone(b)
		_bones.set_bone_pose_rotation(i, _bones.get_bone_pose_rotation(i).slerp(to[b], share))


## The torch in the left hand. The light itself is the night's part (night.gd).
func carry_torch(yes: bool) -> void:
	if _model == null or yes == (_torch != null and _torch.visible):
		return
	if _torch == null:
		var mesh: Mesh = _people.tool("torch")
		if mesh == null:
			return
		_torch = MeshInstance3D.new()
		_torch.mesh = mesh
		_joints.LeftHand.add_child(_torch)
		_torch.transform = _people.grip("torch")
		_torch.scale *= 1.3
		_parts.append(_torch)
		K.put(_torch, "ghost", _ghost)
	_torch.visible = yes


# ------------------------------------------------------------------ what they are made of

func _make(lib) -> void:
	_body = Node3D.new()
	add_child(_body)
	var c: Array = CLOTHES.get(look.get("clothes", "soldier"), CLOTHES.soldier)
	if dead and not look.has("clothes"):
		c = CLOTHES.soldier
	var top: Color = c[0]
	var legs: Color = c[1]
	var hero := kind == "hero" or look.has("role")
	if hero:
		top = OLIVE
		legs = OLIVE_DARK
	if look.has("coat"):		# townspeople, dressed by the rules
		c = [Color(look.coat), Color(look.get("legs", "#33343a")), {"woman_a": 0.62, "woman_b": 0.42, "man_a": 0.36}.get(look.get("model", ""), 0.0)]
		top = c[0]
		legs = c[1]
	if dead:		# soaked, filthy and dark, whatever it was: on snow they have to stand out before anything else does
		top = _filthy(top, 0.2)
		legs = _filthy(legs, 0.1)
	var skin := DEAD_SKIN if dead else SKIN.lerp(Color("#8a6a55"), _odd * 0.5)
	var key := "%s/%s/%s/%s/%s/%s/%s" % [kind, look.get("clothes", ""), look.get("role", ""), helmet, look.get("coat", ""), look.get("legs", ""), look.get("model", "")]
	_under = MeshInstance3D.new()		# the soft shadow that is left under a covered sky
	_under.mesh = _flat()
	_under.position.y = 0.035
	_under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_under.visible = not _shaders.in_game		# there the sun makes one
	add_child(_under)
	if _wear(lib):
		return
	var hips := _joint("hips", _body, Vector3(0, 0.92, 0))
	_part(hips, key + "/hips", func(k):
		k.box(K.CLOTH, Vector3(0, 0.02, 0), Vector3(0.34, 0.2, 0.23), legs)
		if c[2] > 0.0 and not hero:
			k.box(K.CLOTH, Vector3(0, -c[2] * 0.42, 0.01), Vector3(0.52, c[2] + 0.12, 0.4), top, Basis(), 0.78)
		if hero or look.get("clothes", "") == "soldier":
			k.box(K.PLAIN, Vector3(0, 0.1, 0), Vector3(0.4, 0.08, 0.29), Color("#3b3a2c"))
			k.box(K.CLOTH, Vector3(0.2, 0.03, 0.03), Vector3(0.1, 0.17, 0.16), Color("#4e4d38")))
	var chest := _joint("chest", hips, Vector3(0, 0.1, 0))
	var first := _parts.size()
	_part(chest, key + "/chest", func(k):
		k.box(K.CLOTH, Vector3(0, 0.23, 0), Vector3(0.36, 0.44, 0.25), top, Basis(), 1.18)
		k.pole(K.PLAIN, Vector3(0, 0.44, 0), Vector3(0, 0.56, -0.01), 0.065, 0.06, skin)
		if hero:
			k.box(K.CLOTH, Vector3(0, 0.24, -0.02), Vector3(0.4, 0.34, 0.3), Color("#4c5139"), Basis(), 1.05)
			for x in [-0.12, 0.0, 0.12]:
				k.box(K.CLOTH, Vector3(x, 0.14, -0.18), Vector3(0.1, 0.15, 0.07), Color("#6e6b4c"))
			_back_load(k)
		elif helmet:
			k.box(K.CLOTH, Vector3(0, 0.25, 0), Vector3(0.45, 0.42, 0.34), Color("#3f4335"), Basis(), 1.04)
		elif look.get("clothes", "") == "soldier" and dead:
			k.box(K.PLAIN, Vector3(0.04, 0.26, 0), Vector3(0.06, 0.52, 0.32), Color("#38362b"), Basis(Vector3.BACK, 0.35))		# a strap that still hangs
		if look.get("clothes", "") == "work_yellow":
			k.box(K.PLAIN, Vector3(0, 0.2, 0), Vector3(0.39, 0.05, 0.28), Color("#c9c9bb"))
		if dead:
			k.box(K.PLAIN, Vector3(0.09, 0.3, -0.14), Vector3(0.14, 0.2, 0.03), Color("#2e211b")))
	var head := _joint("head", chest, Vector3(0, 0.54, -0.01))
	_part(head, key + "/head/" + str(int(_odd * 4)) + str(look.get("hat", "")), func(k): _head(k, skin, hero))
	for s in [-1, 1]:
		var n := "l" if s < 0 else "r"
		var up := _joint("arm_" + n, chest, Vector3(s * 0.225, 0.42, 0))
		_part(up, key + "/arm" + n, func(k):
			k.pole(K.CLOTH, Vector3(0, 0.03, 0), Vector3(0, -0.28, 0), 0.078, 0.06, top)
			if hero and n == "l" and look.get("role", "") == "medic":
				k.box(K.PLAIN, Vector3(-0.045, -0.13, 0), Vector3(0.06, 0.1, 0.13), Color("#d9d8d0")))
		var low := _joint("fore_" + n, up, Vector3(0, -0.28, 0))
		_part(low, key + "/fore" + n, func(k):
			k.pole(K.CLOTH, Vector3.ZERO, Vector3(0, -0.22, 0), 0.06, 0.046, top.darkened(0.06))
			k.box(K.PLAIN, Vector3(0, -0.29, 0), Vector3(0.055, 0.15, 0.085), skin if not (hero and n == "l") else Color("#3a3a33")))
		if n == "r":
			_upper = _parts.slice(first)
			_hand = Node3D.new()
			_hand.position = Vector3(0, -0.3, 0)
			low.add_child(_hand)
		var thigh := _joint("leg_" + n, hips, Vector3(s * 0.095, -0.02, 0))
		_part(thigh, key + "/leg" + n, func(k): k.pole(K.CLOTH, Vector3.ZERO, Vector3(0, -0.43, 0), 0.095, 0.068, legs))
		var shin := _joint("shin_" + n, thigh, Vector3(0, -0.43, 0))
		_part(shin, key + "/shin" + n, func(k):
			k.pole(K.CLOTH, Vector3.ZERO, Vector3(0, -0.36, 0), 0.066, 0.05, legs.darkened(0.12) if not dead else Color("#4e4436"))
			k.pole(K.PLAIN, Vector3(0, -0.24, 0), Vector3(0, -0.45, 0), 0.062, 0.058, BOOT)
			k.box(K.PLAIN, Vector3(0, -0.44, -0.06), Vector3(0.1, 0.075, 0.26), BOOT))
	if look.get("blanket", false):
		_part(hips, "blanket", func(k): k.box(K.CLOTH, Vector3(0, 0.0, -0.28), Vector3(0.62, 0.1, 0.62), Color("#7a4d3c")))
	if look.get("tin", false):
		_part(_joints.fore_l, "tin", func(k): k.pole(K.PLAIN, Vector3(0, -0.38, -0.05), Vector3(0, -0.26, -0.05), 0.06, 0.06, Color("#a3a59f"), 8))


func _head(k, skin: Color, hero: bool) -> void:
	k.box(K.PLAIN, Vector3(0, 0.12, -0.01), Vector3(0.17, 0.24, 0.2), skin, Basis(), 0.92)
	k.box(K.PLAIN, Vector3(0, 0.1, -0.12), Vector3(0.04, 0.06, 0.04), skin.darkened(0.1))
	if dead:
		k.box(K.PLAIN, Vector3(0, 0.15, -0.11), Vector3(0.14, 0.045, 0.02), Color("#2f2a25"))
	var role: String = look.get("role", "")
	if hero and role == "driver":
		k.pole(K.CLOTH, Vector3(0, 0.2, 0), Vector3(0, 0.28, 0), 0.125, 0.12, Color("#6b5138"), 8)
		k.box(K.PLAIN, Vector3(0, 0.205, -0.15), Vector3(0.18, 0.025, 0.12), Color("#4a3828"))
	elif hero and role == "scout":
		k.box(K.CLOTH, Vector3(0, 0.15, 0.035), Vector3(0.27, 0.31, 0.24), Color("#6e6f52"), Basis(), 0.7)
		k.box(K.CLOTH, Vector3(0, 0.0, 0.03), Vector3(0.34, 0.12, 0.3), Color("#6e6f52"), Basis(), 0.75)
	elif hero or helmet:
		var c := Color("#555b41") if hero else Color("#4a4d3d")
		k.pole(K.PLAIN, Vector3(0, 0.15, 0.005), Vector3(0, 0.24, 0.005), 0.158, 0.145, c, 10)
		k.pole(K.PLAIN, Vector3(0, 0.24, 0.005), Vector3(0, 0.315, 0.005), 0.145, 0.07, c.lightened(0.04), 10)
		if helmet:
			k.box(K.PLAIN, Vector3(0, 0.1, -0.125), Vector3(0.2, 0.09, 0.03), Color("#22282b"))
	elif str(look.get("hat", "")) != "":
		var c := Color(look.hat)
		k.pole(K.CLOTH, Vector3(0, 0.18, 0.0), Vector3(0, 0.3, 0.015), 0.125, 0.085, c, 8)
		if str(look.get("model", "")).begins_with("man"):
			k.box(K.PLAIN, Vector3(0, 0.2, -0.13), Vector3(0.17, 0.025, 0.09), c.darkened(0.2))
	elif look.has("model"):
		var woman: bool = str(look.model).begins_with("woman")
		var c: Color = [Color("#3a2f27"), Color("#6f6a62"), Color("#5a432f"), Color("#26221f")][int(_odd * 4)]
		k.box(K.CLOTH, Vector3(0, 0.19 if not woman else 0.14, 0.03), Vector3(0.2, 0.14 if not woman else 0.29, 0.22), c, Basis(), 0.82)
	else:
		match int(_odd * 4):
			0:
				k.box(K.CLOTH, Vector3(0, 0.2, 0.02), Vector3(0.19, 0.13, 0.21), Color("#3a2f27"), Basis(), 0.85)
			1:
				k.pole(K.CLOTH, Vector3(0, 0.19, 0), Vector3(0, 0.29, 0.02), 0.12, 0.08, Color("#5a4a44"), 8)
			2:
				k.box(K.CLOTH, Vector3(0, 0.17, 0.03), Vector3(0.2, 0.18, 0.2), Color("#6d6a63"), Basis(), 0.8)
			_:
				k.box(K.CLOTH, Vector3(0, 0.15, 0.03), Vector3(0.23, 0.27, 0.22), Color("#7b4a42") if not dead else Color("#6b5750"), Basis(), 0.72)


## One large shape for each role: what is on the back is what one sees from above.
func _back_load(k) -> void:
	if look.get("pack", "") != "":
		k.box(K.CLOTH, Vector3(0, 0.2, 0.27), Vector3(0.44, 0.56, 0.28), Color("#6d6a4d"))
		return
	match look.get("role", ""):
		"signaller":
			k.box(K.CLOTH, Vector3(0, 0.25, 0.27), Vector3(0.44, 0.46, 0.24), Color("#4d5440"))
			k.box(K.PLAIN, Vector3(0.0, 0.49, 0.27), Vector3(0.36, 0.03, 0.18), Color("#787a66"))
			k.pole(K.PLAIN, Vector3(0.17, 0.48, 0.3), Vector3(0.2, 1.05, 0.33), 0.012, 0.01, Color("#1d1e1c"), 4)
			k.pole(K.PLAIN, Vector3(0.2, 1.05, 0.33), Vector3(0.0, 1.42, 0.55), 0.01, 0.007, Color("#1d1e1c"), 4)
		"medic":
			k.box(K.CLOTH, Vector3(0.27, 0.0, 0.1), Vector3(0.2, 0.32, 0.44), Color("#6e6a52"))
			k.box(K.PLAIN, Vector3(0.27, 0.165, 0.1), Vector3(0.15, 0.02, 0.22), Color("#dcdbd2"))
			k.box(K.PLAIN, Vector3(0.378, 0.02, 0.1), Vector3(0.02, 0.16, 0.22), Color("#dcdbd2"))
			k.box(K.PLAIN, Vector3(0.0, 0.28, 0.0), Vector3(0.07, 0.62, 0.35), Color("#57533f"), Basis(Vector3.BACK, 0.75))
			k.box(K.CLOTH, Vector3(-0.02, 0.27, 0.2), Vector3(0.28, 0.3, 0.12), Color("#565b42"))
		"driver":
			k.pole(K.CLOTH, Vector3(-0.36, 0.3, 0.21), Vector3(0.36, 0.22, 0.21), 0.095, 0.095, Color("#7a5d3d"), 8)
			for x in [-0.2, 0.18]:
				k.pole(K.PLAIN, Vector3(x - 0.02, 0.27, 0.21), Vector3(x + 0.02, 0.265, 0.21), 0.108, 0.108, Color("#34291d"), 8)
		"scout":
			k.box(K.CLOTH, Vector3(0, 0.3, 0.24), Vector3(0.24, 0.72, 0.19), Color("#62644a"))
			k.pole(K.CLOTH, Vector3(-0.17, 0.66, 0.24), Vector3(0.17, 0.66, 0.24), 0.075, 0.075, Color("#77735a"), 8)
			k.pole(K.PLAIN, Vector3(0.16, 0.0, 0.27), Vector3(0.18, 0.86, 0.29), 0.022, 0.018, Color("#23231f"), 5)


func _cover(lib) -> void:
	var stuff = lib.of("body_yard/props").new()
	stuff.K = K
	var k = K.new()
	var dice := RandomNumberGenerator.new()
	stuff._sheet(k, 0.8, 2.0, dice)
	_sheet = k.build(self, {})
	_sheet.scale = Vector3.ONE / size
	_parts.append(_sheet)


## One piece of the blanket that the Bound drags after him: crumpled, half a metre wide, torn at the end.
static func _rag(k, i: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 40 + i
	var rows := []
	for a in 4:
		var row := []
		for b in 6:
			var n := 0.022 * dice.randf() if a in [1, 2] else 0.010		# the ends lie in each other
			row.append(Vector3((b / 5.0 - 0.5) * (0.50 - 0.02 * i) + (0.05 * sin(i * 2.1 + b) if a in [1, 2] else 0.0), n + 0.02 * float(b % 2), (a / 3.0) * 0.33 + (dice.randf() * 0.12 if a == 3 and i == 6 else 0.0)))
		rows.append(row)
	for a in 3:
		for b in 5:
			k.face(6, [rows[a][b], rows[a + 1][b], rows[a + 1][b + 1], rows[a][b + 1]], Color("#57514a").darkened(0.07 * dice.randf()))


## Each piece is pulled by the one before it, like a chain, so that the cloth goes round the corner where he went.
func _pull() -> void:
	var here := Vector2(position.x, position.z)
	var back := -Vector2.from_angle(facing)
	var lying := movement in FLOOR_ACTS
	if _trail.size() != _rags.size() + 1 or _trail[0].distance_to(here) > 1.5:
		_trail = range(_rags.size() + 1).map(func(i): return here + back * (0.16 + 0.24 * i))
	_trail[0] = here + back * 0.16
	for i in _rags.size():
		var long := 0.16 if i == 0 and not lying else 0.26
		var way: Vector2 = _trail[i + 1] - _trail[i]
		_trail[i + 1] = _trail[i] + (way.normalized() if way.length() > 0.001 else back) * long
		var high: float = 0.0 if lying else [0.56, 0.32, 0.10, 0.0][mini(i, 3)]
		var low: float = 0.0 if lying else [0.32, 0.10, 0.0][mini(i, 2)]
		var a := Vector3(_trail[i].x, position.y + high, _trail[i].y)
		var b := Vector3(_trail[i + 1].x, position.y + low, _trail[i + 1].y)
		_rags[i].transform = transform.affine_inverse() * Transform3D(Basis.looking_at(a - b), a)


static func _filthy(c: Color, most: float) -> Color:
	c = c.lerp(Color("#4a4334"), 0.5)
	return c.darkened(clampf(1.0 - (most + 0.12) / maxf(c.get_luminance(), 0.01), 0.0, 0.8)) if c.get_luminance() > most + 0.12 else c


static func _flat() -> PlaneMesh:
	if not _made.has("flat"):
		var m := PlaneMesh.new()
		m.size = Vector2(1.25, 1.25)
		m.material = _shaders.paint("spot")
		_made.flat = m
	return _made.flat


## Snow on head and shoulders, 0 to 1. It comes with standing outside and falls off with moving.
func snowed(v: float) -> void:
	v = snappedf(v, 0.05)
	var from := 0.12 if movement in FLOOR_ACTS else 1.0
	if v == _snow and from == _snow_from:
		return
	_snow = v
	_snow_from = from
	for p in _upper:
		K.put(p, "snow", v * 0.68)
		K.put(p, "snow_from", from)


## A little light on head and shoulders, 0 to 1, for whoever has to be found at once.
func found(v: float) -> void:
	for p in _upper:
		K.put(p, "found", v)


## Is it time for a breath? Quicker after running. The dead have none, and that is a way to tell them apart.
func breathes(dt: float) -> bool:
	if dead or shaded or _gone:
		return false
	_air -= dt * (2.2 if movement in ["run", "grabbed", "struggle", "grab"] else 1.0)
	if _air > 0.0:
		return false
	_air = 2.9 + 0.5 * sin(_time)
	return true


func mouth() -> Vector3:
	if _model != null:
		return _joints.Head.global_position + Vector3(0, 0.08, 0)
	return _joints.head.global_position + Vector3(0, 0.1, 0)


func _joint(n: String, under: Node3D, at: Vector3) -> Node3D:
	var j := Node3D.new()
	j.position = at
	under.add_child(j)
	_joints[n] = j
	_want[n] = Vector3.ZERO
	return j


func _part(under: Node3D, key: String, make: Callable, ready: Mesh = null) -> void:
	if _model != null:
		key = "real/" + key		# held another way
	if ready != null:
		_made[key] = ready
	if not _made.has(key):
		var k = K.new()
		make.call(k)
		_made[key] = k.mesh()
	var m := MeshInstance3D.new()
	m.mesh = _made[key]
	K.put(m, "tint", Color.WHITE)
	under.add_child(m)
	_parts.append(m)


func _set_all(n: String, v: float) -> void:
	for p in _parts:
		K.put(p, n, v)


## What is in the right hand.
## What lies in both arms: "rounds", "pot" and the like, "" for nothing.
func carry(what: String) -> void:
	if what == _carried:
		return
	_carried = what
	for c in _loads.values():
		c.visible = false
	if what == "":
		return
	if not _loads.has(what):
		var before := _parts.size()
		_part(self, "load/" + what, _load.bind(what))
		_loads[what] = _parts[before]
	_loads[what].visible = true


func _load(k, what: String) -> void:
	match what:
		"pot":
			k.box(K.PLAIN, Vector3(0, 0.98, -0.42), Vector3(0.44, 0.34, 0.44), Color("#6f7274"))
			k.box(K.PLAIN, Vector3(0, 1.16, -0.42), Vector3(0.48, 0.04, 0.48), Color("#8a8d8e"))
		"wire_roll":
			k.box(K.PLAIN, Vector3(0, 1.0, -0.42), Vector3(0.75, 0.4, 0.4), Color("#5d5f5e"))
		"belt":
			k.box(K.PLAIN, Vector3(0, 1.0, -0.36), Vector3(0.5, 0.08, 0.3), Color("#26282a"))
		"rucksack":
			k.box(K.CLOTH, Vector3(0, 1.0, -0.4), Vector3(0.45, 0.5, 0.32), Color("#5a5a42"))
		_:
			k.box(K.BOARDS, Vector3(0, 0.98, -0.42), Vector3(0.62, 0.32, 0.4), Color("#8a6a3e"))
			k.box(K.PLAIN, Vector3(0, 0.98, -0.42), Vector3(0.64, 0.06, 0.42), Color("#4d4a38"))


func hold(id: String) -> void:
	id = HELD_AS.get(id, id)
	if id == weapon or _hand == null:
		return
	if _laid:		# the one before goes back to where it belongs
		var was := movement
		movement = ""
		_lay_weapon()
		movement = was
	weapon = id
	_aiming = {}
	for h in _held.values():
		h.visible = false
	if id == "":
		return
	if not _held.has(id):
		var before := _parts.size()
		var real: Mesh = _people.tool(id) if _model != null else null
		if real != null:
			_part(_hand, "weapon/" + id, func(_k): pass, real)
			_held[id] = _parts[before]
			_lay_weapon()
			return
		_part(_hand, "weapon/" + id, func(k):
			# the arm hangs along -Y. A barrel goes on from it, a blade stands up from the fist. A third larger than it
			# is, or it could hardly be seen from above
			var turn := Basis(Vector3.RIGHT, -PI / 2) if id.begins_with("pistol") and _model == null else Basis()
			if not k.tool(id, Transform3D(turn.scaled(Vector3.ONE * 1.3), Vector3(0, -0.03, 0))):
				k.box(K.PLAIN, Vector3(0, -0.02, -0.06), Vector3(0.05, 0.05, 0.2), Color("#46484a")))
		_held[id] = _parts[before]
		K.put(_held[id], "reach", -1.0)
	_held[id].visible = true
	_lay_weapon()


# ------------------------------------------------------------------ while it runs

func act(new_movement: String, since := -1.0) -> void:
	if new_movement != movement:
		_before = movement
		movement = new_movement
		_since = 0.0
		if movement == "punch":
			_punches += 1
		_lay_weapon()
	elif since >= 0.0 and since < _since - 0.4:
		_since = 0.0		# the same once more, such as a second blow


## Whoever gives up has laid the weapon into the snow before them.
func _lay_weapon() -> void:
	if _model == null or not _held.has(weapon):
		return
	var down := movement == "hands_up"
	if down == _laid:
		return
	_laid = down
	var it: Node3D = _held[weapon]
	if not down:
		it.reparent(_hand, false)
		it.transform = it.get_meta("in_hand")
		return
	it.set_meta("in_hand", it.transform)
	it.reparent(self, false)
	it.transform = Transform3D(Basis.looking_at(Vector3(0.95, 0.0, 0.3), Vector3(0.1, 0.12, -1.0)).scaled(Vector3.ONE * _hand.transform.basis.x.length() * _model.scale.x), Vector3(-0.2, 0.05, -0.5))


## A long weapon across the back, for whoever has their hands free but still owns it. "": none.
func sling(id: String) -> void:
	id = HELD_AS.get(id, id)
	if id == _slung or _model == null:
		return
	_slung = id
	if _on_back != null:
		_parts.erase(_on_back)
		_upper.erase(_on_back)
		_on_back.queue_free()
		_on_back = null
	var real: Mesh = _people.tool(id) if id in LONG else null
	if real == null:
		return
	var bone: int = _bones.find_bone(_people.packs.bone)
	if not _joints.has("back"):
		_joints.back = BoneAttachment3D.new()
		_bones.add_child(_joints.back)
		_joints.back.bone_name = _people.packs.bone
	_part(_joints.back, "weapon/" + id, func(_k): pass, real)
	_on_back = _parts[-1]
	K.put(_on_back, "ghost", _ghost)
	var far := -0.33 if str(look.get("pack", "")) != "" else -0.15
	_on_back.transform = _bones.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis.looking_at(Vector3(0.4, 0.92, 0.05), Vector3(-0.92, 0.4, 0)).scaled(Vector3.ONE * _hand.transform.basis.x.length()), Vector3(-0.1, 1.12, far))


## Whoever comes into sight lying there has fallen before: down at once, and nobody falls a second time.
func settle() -> void:
	if not movement in ["lie", "fall", "down"]:
		return
	_since = 99.0
	_lay = 1.0
	if _model == null:
		for i in 12:
			frame(0.2)
		return
	_speed = 0.0
	_clip = ""
	_player.stop(true)
	_play(_clip_now(), 0.0)
	if _player.get_animation(_clip).loop_mode == Animation.LOOP_NONE:
		_player.seek(_player.current_animation_length, true)
	_was = Vector2.INF


## A live one follows its place. A copy in shade stays exactly as it was.
func stand_at(at: Vector2, new_facing: float) -> void:
	position = Vector3(at.x, position.y, at.y)
	facing = new_facing
	rotation.y = -facing - PI / 2


func shade(yes: bool) -> void:
	shaded = yes
	if yes:
		edge(Color.TRANSPARENT)


func fade_out() -> void:
	_gone = true
	edge(Color.TRANSPARENT)


## A soft light around the whole figure, for whoever the pointer is at, holds or is held. Transparent: none. It comes and
## goes within a moment.
func edge(c: Color) -> void:
	_edge = c


## The same, but only a breath of it, for as long as they matter without that: 0 is none.
func aura(much: float, c: Color) -> void:
	_faint = much
	_faint_colour = c


## Shines softly through walls in this colour, its alpha says how strong. Transparent: not at all, as for everybody whom the
## player doesn't lead. Asked in every picture.
func behind(c: Color) -> void:
	if _model == null or (c.a <= 0.0 and _behind == null):
		return
	if c.a > 0.0 and _behind == null:
		_behind = _shaders.behind()
	var on := c.a > 0.0
	if on != (_through.a > 0.0):
		_through = c
		if _glow != null:
			_last(_glow).next_pass = _behind if on else null
		if _flash <= 0.0:
			_dress(_over())
	_through = c
	if on:
		_shaders.shine(_behind, c, c.a, global_position, _lay != 0.0 or movement in FLOOR_ACTS)


func _last(m: ShaderMaterial) -> ShaderMaterial:
	while m.next_pass != null and m.next_pass != _behind:
		m = m.next_pass
	return m


## What lies over the body when nothing flares up.
func _over() -> Material:
	return _glow if _much > 0.0 else _behind if _through.a > 0.0 else null


func _shine(dt: float) -> void:
	var want := 0.0 if shaded or _gone else 1.0 if _edge.a > 0.0 else FAINT * _faint
	if want == 0.0 and _much == 0.0:
		return
	var was := _much
	_much = move_toward(_much, want, dt * 7.0)
	if _much == 0.0:
		_dress(_over() if _model != null else null)
		return
	if _glow == null:
		_glow = _shaders.glow()
		if _through.a > 0.0:
			_last(_glow).next_pass = _behind
	var to := _edge if _edge.a > 0.0 else _faint_colour
	if was == 0.0:
		_colour = to
		_dress(_glow)
	elif want > 0.0:
		_colour = _colour.lerp(to, 1.0 - exp(-dt * 14.0))
		if absf(_colour.r - to.r) + absf(_colour.g - to.g) + absf(_colour.b - to.b) + absf(_colour.a - to.a) < 0.01:
			_colour = to
	var told := [_colour, _much]
	if told == _told:			# nearly always: hundreds shine as they did in the picture before
		return
	_told = told
	_shaders.light(_glow, _colour, _much)


func _dress(paint: Material) -> void:
	for h in _hulls:
		h.queue_free()
	_hulls.clear()
	if _model != null:
		if _flash <= 0.0:
			for p in _parts:
				p.material_overlay = paint
		return
	if paint == null:
		return
	for p in _parts:
		if p.mesh == null:
			continue
		var h := MeshInstance3D.new()
		h.mesh = K.hull(p.mesh)
		h.material_override = paint
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.add_child(h)
		_hulls.append(h)


## Has just fired: the weapon is up and kicks, whatever the rest of the body is doing.
func fires() -> void:
	_fired = 0.0


## From where the shot goes out: before the hand, further with the long ones.
func muzzle(to: Vector3) -> Vector3:
	return hand_at().move_toward(to, {"pistol": 0.22, "pistol_quiet": 0.42, "pistol_long": 0.53}.get(weapon, 0.75 if weapon != "" else 0.4))


## Struck: all of it flares up for a moment. `from`: where whoever struck stands, INF if nobody knows.
func flash(from := Vector2.INF) -> void:
	_struck = _time
	_blows += 1
	_thrown = 1.0 if from == Vector2.INF or Vector2.from_angle(facing).dot(from - Vector2(position.x, position.z)) >= 0.0 else -1.0
	_flash = 0.12
	if _flare == null:
		_flare = _shaders.paint("lit")
		_flare.set_shader_parameter("tint", Color(1.0, 0.93, 0.8, 0.75))
	for p in _parts:
		p.material_overlay = _flare


## The body with few triangles, for a look from high above. The bones and what they do stay the same.
func simple(yes: bool) -> void:
	if _skin == null or yes == not _near.is_empty():
		return
	var to: Array = _people.simple(_as) if yes else _near
	if to.is_empty():
		return
	_near = [_skin.mesh, _skin.skin] if yes else []
	_skin.mesh = to[0]
	_skin.skin = to[1]
	var own := _skin.get_surface_override_material(0) as ShaderMaterial		# see put in kit.gd
	if own != null:
		var paint: ShaderMaterial = to[0].surface_get_material(0)
		for p in ["colour", "bumps", "has_bumps"]:
			own.set_shader_parameter(p, paint.get_shader_parameter(p))


func is_gone() -> bool:
	return _gone and _ghost <= 0.0


## At once, for one that was put somewhere else.
func jump() -> void:
	_was = Vector2.INF
	_feet = []


func frame(dt: float) -> void:
	if _flash > 0.0:
		_flash -= dt
		if _flash <= 0.0:
			for p in _parts:
				p.material_overlay = _over() if _model != null else null
	_shine(dt)
	var g := move_toward(_ghost, 0.0 if _gone else 1.0, dt * (3.0 if _gone else 7.0))
	if g != _ghost:
		_ghost = g
		_set_all("ghost", g)
		K.put(_under, "tint", Color(0.03, 0.036, 0.045, 0.62 * g))
	var s := move_toward(_shade, 1.0 if shaded else 0.0, dt * 5.0)
	if s != _shade:
		_shade = s
		_set_all("shade", s)
	if shaded or _gone:
		return
	_time += dt
	_since += dt
	_fired += dt
	var at := Vector2(position.x, position.z)
	if _was == Vector2.INF:
		_was = at
	var moved := at - _was
	_was = at
	_moved = Vector3(moved.x, 0.0, moved.y)
	var speed := moved.length() / maxf(dt, 0.001)
	_speed = lerpf(_speed, minf(speed, 7.0), 1.0 - exp(-dt * 10.0))
	if moved.length() > 0.0005:
		var off := angle_difference(facing, moved.angle())
		_back = 1.0
		if absf(off) > PI * 0.62:
			off = angle_difference(facing + PI, moved.angle())
			_back = -1.0
		_side = lerp_angle(_side, clampf(off, -1.1, 1.1), 1.0 - exp(-dt * 8.0))
	else:
		_side = lerpf(_side, 0.0, 1.0 - exp(-dt * 6.0))
	if not _rags.is_empty() and (moved != Vector2.ZERO or _trail.is_empty() or _since < 1.5):
		_pull()
	if _sheet != null:
		_sheet.visible = movement in ["lie", "rise"] and _since < 90.0
		(_model if _model != null else _body).visible = movement != "lie"
	if _model != null:
		_move_body(dt)
		_plant(dt)
		return
	for j in _want:
		_want[j] = Vector3.ZERO
	var hips := 0.92
	var lay := 0.0
	var quick := 12.0
	if dead:
		hips = _dead_pose(dt)
	else:
		hips = _living_pose(dt)
	match movement:
		"lie":
			lay = -1.0 if look.get("sheet", false) or _odd < 0.5 else 1.0
			_limp()
		"fall":
			lay = 1.0 if _odd < 0.7 else -1.0
			_limp()
			quick = 7.0
		"rise":
			lay = (-1.0 if look.get("sheet", false) else 1.0) * (1.0 - smoothstep(0.35, 0.95, _since / (12.0 if look.get("sheet", false) else 2.2)))
			_want.chest += Vector3(-0.7 * absf(lay), 0, 0.2)
			quick = 4.0
		"down":
			lay = 1.0
			_limp()
			_want.arm_r = Vector3(-2.4 + 0.15 * sin(_time * 1.5), 0, 0.3)
			_want.head = Vector3(0.45, 0, 0)
		"crawl":
			lay = 1.0
			_limp()
			var p := _time * 4.0 if _speed > 0.05 else 0.0
			_want.arm_r = Vector3(-2.3 + 0.6 * sin(p), 0, 0.3)
			_want.arm_l = Vector3(-2.3 - 0.6 * sin(p), 0, -0.3)
			_want.leg_r = Vector3(0, 0, 0.35 + 0.25 * sin(p))
			_want.shin_r = Vector3(0.8 + 0.3 * sin(p), 0, 0)
			_want.head = Vector3(0.6, 0, 0)
	var t := 1.0 - exp(-dt * quick)
	for j in _want:
		var to: Vector3 = _want[j]
		if j.contains("_"):		# arms and legs hang down, so for them forward is the other way round
			to.x = -to.x
		_joints[j].rotation = _joints[j].rotation.lerp(to, t)
	_joints.hips.position.y = lerpf(_joints.hips.position.y, hips, t)
	_lay = lerpf(_lay, lay, 1.0 - exp(-dt * (5.0 if movement == "fall" else 9.0)))
	_body.rotation.x = -_lay * PI * 0.48
	_body.position = Vector3(0, absf(_lay) * 0.13, _lay * 0.85)
	if movement in ["grab", "grabbed", "struggle"]:		# one pulls, the other one holds on
		_body.position.z += (0.05 if dead else -0.05) * sin(_time * 6.0)


func _limp() -> void:
	for j in _want:
		_want[j] = Vector3.ZERO
	_want.arm_l = Vector3(-0.3 - _odd, 0, -0.5)
	_want.arm_r = Vector3(0.2, 0, 0.9 - _odd * 0.4)
	_want.fore_r = Vector3(-0.8, 0, 0)
	_want.leg_l = Vector3(0, 0, -0.18)
	_want.leg_r = Vector3(-0.1, 0, 0.22)
	_want.shin_r = Vector3(0.5, 0, 0)
	_want.head = Vector3(0, 0.6 - _odd * 1.2, 0)


func _living_pose(dt: float) -> float:
	var run := movement == "run"
	var creep := movement == "creep"
	var armed := weapon.begins_with("pistol") or kind == "hero" and weapon == ""
	var stride := 2.6 if run else (1.15 if creep else 1.45)		# metres for two steps
	_steps += _speed * dt / stride * TAU * _back
	var go := clampf(_speed / (3.5 if run else 1.3), 0.0, 1.0)
	var a := sin(_steps)
	var swing := (0.95 if run else 0.55) * go
	var hips := 0.92 - 0.02 * go + absf(cos(_steps)) * 0.035 * go
	var breath := sin(_time * 1.7) * 0.02
	var bend := 0.0
	if creep:
		bend = 0.55
		hips = 0.74 + absf(cos(_steps)) * 0.02 * go
	# in all poses x < 0 is forward, for limbs as for the back
	_want.leg_l = Vector3(-a * swing - bend, 0, 0)
	_want.leg_r = Vector3(a * swing - bend, 0, 0)
	_want.shin_l = Vector3(maxf(0.0, cos(_steps)) * (1.5 if run else 0.8) * go + bend * 1.8, 0, 0)
	_want.shin_r = Vector3(maxf(0.0, -cos(_steps)) * (1.5 if run else 0.8) * go + bend * 1.8, 0, 0)
	_want.hips = Vector3(0, -_side, 0)
	_want.chest = Vector3(-0.05 - (0.3 if run else 0.0) - (0.42 if creep else 0.0) + breath, _side + a * 0.08 * go, 0)
	_want.head = Vector3((0.2 if run else 0.0) + (0.35 if creep else 0.0), 0, 0)
	if run:
		_want.arm_l = Vector3(a * 0.9, 0, -0.12)
		_want.arm_r = Vector3(-a * 0.9, 0, 0.12)
		_want.fore_l = Vector3(-1.5, 0, 0)
		_want.fore_r = Vector3(-1.5, 0, 0)
	elif armed:
		# both hands at the pistol, low
		_want.arm_r = Vector3(-0.75 + breath, -0.35, 0.12)
		_want.fore_r = Vector3(-0.75, 0, -0.25)
		_want.arm_l = Vector3(-0.8 + breath, 0.55, -0.1)
		_want.fore_l = Vector3(-0.85, 0, 0.35)
	elif kind == "hero":
		_want.arm_r = Vector3(-0.35 - a * 0.15 * go, 0, 0.16)
		_want.fore_r = Vector3(-0.7, 0, 0)
		_want.arm_l = Vector3(a * 0.4 * go - 0.1, 0, -0.14)
		_want.fore_l = Vector3(-0.35, 0, 0)
	else:
		_want.arm_l = Vector3(a * 0.45 * go, 0, -0.1)
		_want.arm_r = Vector3(-a * 0.45 * go, 0, 0.1)
		_want.fore_l = Vector3(-0.25, 0, 0)
		_want.fore_r = Vector3(-0.25, 0, 0)
	match movement:
		"shoot":
			var kick := exp(-_since * 14.0) * 0.5
			_want.arm_r = Vector3(-1.5 - kick, -0.22, 0)
			_want.fore_r = Vector3(-0.06 - kick, 0, 0)
			_want.arm_l = Vector3(-1.45 - kick, 0.5, 0)
			_want.fore_l = Vector3(-0.25, 0, 0.1)
			_want.chest.x = 0.06 * kick
		"blow":
			var t := clampf(_since / 0.5, 0.0, 1.0)
			var up := smoothstep(0.0, 0.35, t) - smoothstep(0.4, 0.62, t) * 1.7 + smoothstep(0.75, 1.0, t) * 0.7
			_want.arm_r = Vector3(-1.0 - 1.7 * up, -0.2, 0.1)
			_want.fore_r = Vector3(-0.7 - 0.5 * up, 0, 0)
			_want.arm_l = Vector3(-0.9 - 1.2 * up, 0.4, 0)
			_want.fore_l = Vector3(-0.8, 0, 0)
			_want.chest += Vector3(-0.25 + 0.4 * up, 0.35 * up, 0)
		"hit":
			var t := exp(-_since * 6.0)
			_want.chest += Vector3(0.45 * t, 0.4 * t, 0)
			_want.head += Vector3(0.3 * t, 0, 0)
			_want.arm_l = Vector3(-0.9 * t, 0, -0.8 * t)
		"grab", "grabbed", "struggle":		# somebody holds them: they lean away and push
			var t := sin(_time * 13.0) * 0.12
			hips = 0.84
			_want.chest = Vector3(0.42 + t, t * 1.5, t * 0.6)
			_want.head = Vector3(0.2, -0.35 + t, 0.1)
			_want.arm_l = Vector3(-1.05 + t, 0.25, -0.35)
			_want.arm_r = Vector3(-1.2 - t, -0.25, 0.35)
			_want.fore_l = Vector3(-0.75, 0, 0)
			_want.fore_r = Vector3(-0.6, 0, 0)
			# one foot against it, the other one far back
			_want.leg_l = Vector3(-0.45, 0, -0.16)
			_want.shin_l = Vector3(0.25, 0, 0)
			_want.leg_r = Vector3(0.5 + t * 0.5, 0, 0.2)
			_want.shin_r = Vector3(0.35, 0, 0)
		"search":
			_want.chest.x = -0.45
			_want.head.x = -0.2
			_want.arm_l = Vector3(-1.1 + 0.25 * sin(_time * 5.0), 0.15, 0)
			_want.arm_r = Vector3(-1.1 - 0.25 * sin(_time * 5.0), -0.15, 0)
			_want.fore_l = Vector3(-0.5, 0, 0)
			_want.fore_r = Vector3(-0.5, 0, 0)
		"kneel":
			hips = 0.5
			_want.leg_l = Vector3(-1.5, 0, 0)
			_want.shin_l = Vector3(1.6, 0, 0)
			_want.leg_r = Vector3(0.05, 0, 0)
			_want.shin_r = Vector3(1.6, 0, 0)
			_want.chest.x = -0.6
			_want.arm_l = Vector3(-1.0 + 0.18 * sin(_time * 6.0), 0.2, 0)
			_want.arm_r = Vector3(-1.0 - 0.18 * sin(_time * 6.0), -0.2, 0)
			_want.fore_l = Vector3(-0.4, 0, 0)
			_want.fore_r = Vector3(-0.4, 0, 0)
		"sit":
			hips = _sit()
		"look":
			_want.head.y = 0.7 * sin(_time * 1.3)
			_want.chest.y += 0.2 * sin(_time * 1.3)
		"talk":
			_want.head.x = 0.06 * sin(_time * 5.0)
			_want.arm_r = Vector3(-0.5 - 0.35 * maxf(0.0, sin(_time * 2.3)), 0, 0.15)
			_want.fore_r = Vector3(-1.0 - 0.4 * sin(_time * 3.1), 0, 0)
		"knock":
			_want.arm_r = Vector3(-1.5, 0, 0)
			_want.fore_r = Vector3(-0.9 + 0.5 * absf(sin(_time * 9.0)), 0, 0)
		"cower":
			hips = 0.5
			for s in ["l", "r"]:
				_want["leg_" + s] = Vector3(-1.75, 0, 0)
				_want["shin_" + s] = Vector3(2.3, 0, 0)
				_want["arm_" + s] = Vector3(-2.3, 0.3 if s == "l" else -0.3, 0)
				_want["fore_" + s] = Vector3(-1.7, 0, 0)
			_want.chest = Vector3(-0.75 + 0.02 * sin(_time * 17.0), 0, 0)
			_want.head = Vector3(-0.5, 0, 0)
	if look.get("carries", false) and movement in ["stand", "walk", "look"]:
		_want.arm_l = Vector3(-0.75, 0.15, 0)
		_want.arm_r = Vector3(-0.75, -0.15, 0)
		_want.fore_l = Vector3(-0.8, 0, 0)
		_want.fore_r = Vector3(-0.8, 0, 0)
	return hips


func _sit() -> float:
	_want.leg_l = Vector3(-1.45, 0, -0.08)
	_want.leg_r = Vector3(-1.45, 0, 0.08)
	_want.shin_l = Vector3(1.4, 0, 0)
	_want.shin_r = Vector3(1.4, 0, 0)
	_want.arm_l = Vector3(-0.5, 0, -0.08)
	_want.arm_r = Vector3(-0.5, 0, 0.08)
	_want.fore_l = Vector3(-0.7, 0, 0)
	_want.fore_r = Vector3(-0.7, 0, 0)
	return 0.55


## The dead: head sunk forward and to a side, one shoulder low, arms that hang unevenly, one foot dragged and turned in.
func _dead_pose(dt: float) -> float:
	if movement == "sit" or look.get("sits", false) and movement == "stand":
		var h := _sit()
		_want.head = Vector3(-0.55, 0.1, 0.25)
		_want.chest = Vector3(-0.2 + 0.03 * sin(_time * 0.7), 0, 0.06)
		return h
	var left := 1.0 if _odd < 0.5 else -1.0		# which side is the bad one
	var bad := "l" if left > 0 else "r"
	var good := "r" if left > 0 else "l"
	var awake := movement in ["come", "hurry", "grab", "hit", "run"]
	var hurry := movement in ["hurry", "run"]
	var stride := 1.7 if hurry else 1.05
	_steps += _speed * dt / stride * TAU
	var go := clampf(_speed / 0.8, 0.0, 1.0)
	var a := sin(_steps)
	var sway := sin(_time * 0.9) * 0.05 + sin(_time * 0.37 + 2.0) * 0.05
	var lurch := maxf(0.0, a) * go
	var hips := 0.88 - lurch * 0.07
	# the good leg steps, the bad one is pulled after it and hardly bends
	_want["leg_" + good] = Vector3(-(a * 0.55 + 0.1) * go * (1.4 if hurry else 1.0), 0, 0)
	_want["shin_" + good] = Vector3(maxf(0.0, cos(_steps)) * 0.9 * go + 0.08, 0, 0)
	_want["leg_" + bad] = Vector3(maxf(0.0, a) * 0.6 * go - 0.06, 0.45 * left, -0.13 * left)
	_want["shin_" + bad] = Vector3(0.22 + 0.15 * go, 0, 0)
	_want.hips = Vector3(0, a * 0.16 * go, 0.09 * left + lurch * 0.1 * left)
	var lean := 0.3 + (0.2 if awake else 0.0) + (0.12 if hurry else 0.0)
	_want.chest = Vector3(-lean + sway * 0.6, sway + 0.16 * left, (0.17 + lurch * 0.13) * left + sway)
	# asleep the head hangs, awake it is thrust forward and looks
	if awake:
		_want.head = Vector3(0.28 + 0.06 * sin(_time * 5.0), 0.05 * sin(_time * 3.0), -0.32 * left)
	else:
		_want.head = Vector3(-0.5 + sway, sway * 2.0, 0.42 * left)
	_want["arm_" + bad] = Vector3(lean + 0.12 + sway + 0.25 * a * go, 0, -0.12 * left)
	_want["fore_" + bad] = Vector3(-0.12, 0, 0)
	_want["arm_" + good] = Vector3(lean * 0.6 - 0.25 - 0.3 * a * go, 0, 0.26 * left)
	_want["fore_" + good] = Vector3(-0.75, 0, -0.3 * left)
	match movement:
		"come", "hurry", "run":
			# one hand comes up, the other forgets to
			_want["arm_" + good] = Vector3(-0.75 + 0.2 * sin(_time * 4.0), 0, 0.22 * left)
			_want["fore_" + good] = Vector3(-0.65, 0, 0)
			if hurry:
				_want["arm_" + bad] = Vector3(-0.2 + 0.6 * a, 0, -0.5 * left)
		"grab":
			# all its weight forward and both arms out, straight at their shoulders
			hips = 0.84
			var pull := sin(_time * 11.0) * 0.1
			_want.chest = Vector3(-0.6 + pull, 0, 0.1 * left)
			_want.head = Vector3(0.45 - pull * 2.0, 0, -0.3 * left)
			_want.arm_l = Vector3(-2.05 + pull, 0.2, -0.08)
			_want.arm_r = Vector3(-2.15 - pull, -0.2, 0.08)
			_want.fore_l = Vector3(-0.2, 0, 0)
			_want.fore_r = Vector3(-0.2, 0, 0)
			_want["leg_" + good] = Vector3(-0.5, 0, 0)
			_want["shin_" + good] = Vector3(0.45, 0, 0)
			_want["leg_" + bad] = Vector3(0.45, 0.45 * left, -0.13 * left)
		"blow":
			var t := clampf(_since / 0.6, 0.0, 1.0)
			_want.chest.x -= 0.5 * sin(t * PI)
			_want["arm_" + good] = Vector3(-1.7 * sin(t * PI), 0, 0)
		"hit":
			var t := exp(-_since * 5.0)
			_want.chest += Vector3(0.6 * t, 0.5 * t * left, 0)
			_want.head += Vector3(0.5 * t, 0, 0)
			_want["arm_" + good] = Vector3(-0.8 * t, 0, 0.9 * t * left)
	return hips


## Where a word stands above them.
func top() -> Vector3:
	return position + Vector3(0, 0.7 if movement in FLOOR_ACTS else 2.25, 0)


func hand_at() -> Vector3:
	return _hand.global_position
