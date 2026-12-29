extends RefCounted
## Every name of the game that this body calls. The released game skips a call to something that isn't there and says
## nothing, so all of them are looked up before a scene begins. If one of MUST is missing, nothing starts. Without one of
## the others only that part stays off.

const MUST := {
	"units/soldier.gd": ["team", "dead", "downed", "downed_t", "down_count", "crawl_wait", "crawling", "hp", "brain", "nerve", "ammo", "spare_mags", "grenades",
		"smokes", "rockets", "move_speed", "follow", "halt", "face", "take_damage", "revive",
		"revive_busy", "limp_leg", "start_crawl", "stop_crawl", "set_stance", "heal_wound_limp", "suppression"],
	"ai/soldier_brain.gd": ["suspended"],
	"ai/tactical_map.gd": ["find_path", "walk_clear", "last_path_deferred"],
	"world/terraces.gd": ["y_at"],
	"modes/sandbox.gd": ["_set_pose"],
	"modes/sandbox_test.gd": ["set_guard", "on"],
}
const GAME_MUST := ["map", "soldiers", "arena", "camera", "_cam_pivot", "_cam_yaw", "_cam_zoom", "_zoom_to", "_apply_camera", "look_at_ground", "sandbox"]

## name of the part -> [what it needs of scripts, what it needs of the game itself]
const PARTS := {
	"hiding": [{"ui/fog_of_war.gd": ["_show_man"]}, []],
	"looks": [{"units/soldier.gd": ["_skin", "_pose", "_die", "hit_limp", "hit_limp_leg", "set_weapon_hidden"], "units/soldier_pose.gd": ["no_weapon"]}, []],
	"kit": [{"units/soldier.gd": ["_detail", "_pack_nodes"]}, []],
	"bare": [{"units/soldier.gd": ["_ladder", "_worn", "wear_rank", "helmet_off"]}, []],
	"copies": [{"units/soldier.gd": ["skeleton"]}, []],
	"blows": [{"units/soldier.gd": ["melee_pose"], "ai/melee.gd": ["enabled", "clips"]}, ["melee"]],
	"squads": [{"core/squad_book.gd": ["form"]}, []],
	"chosen": [{"ui/command.gd": ["selected_men", "selected_vehicles"]}, ["command"]],
	"houses": [{"world/arena.gd": ["buildings"], "world/building.gd:Building": ["rect", "fallen"]}, []],
	"doors": [{"world/village_doors.gd": ["current", "doors", "open"], "world/village_doors.gd:Door": ["id", "centre", "along", "shut", "shown"]}, []],
	"leaves": [{"world/village_doors.gd": ["current", "leaf_mmi", "_put", "_drawn"], "world/village_doors.gd:Door": ["row", "key"]}, []],
	"around": [{}, ["vehicles"]],
	"smoke": [{}, ["smoke_blocks"]],
	"follows": [{}, ["stop_follow_camera"]],
	"menu": [{"ui/pause_menu.gd": ["open", "is_open"]}, ["pause_menu"]],
	"homes": [{"world/arena.gd": ["add_box", "remove_box", "boxes", "_recull_planting_within"]}, ["rebuild_terrain_near"]],
	"plants": [{"world/arena.gd": ["growth", "skin"], "world/terrain_props.gd": ["clear_within"], "world/ground_style.gd": ["cull_shrubs_within", "cull_shrubs_flush", "shrubs_culled"]}, []],
	"fog": [{}, ["fog", "shroud"]],
	"points": [{"ai/soldier_brain.gd": ["attack", "attack_man", "clear_attack"]}, []],
	"postures": [{"ai/direct_stance.gd": ["set_posture"]}, []],
	"soldiers": [{"units/soldier.gd": ["fire_rule", "fired_ms", "concealed", "spot_r", "stop_aiming", "hold_aim", "is_moving", "cls", "surrendered", "_cache_points"],
		"units/soldier_class.gd": ["mag_size"], "core/sim_clock.gd": ["ms"], "ai/surrender.gd": ["enabled"], "modes/sandbox_goals.gd": ["hold_squad"],
		"ai/soldier_brain.gd": ["take_order", "clear_order", "hold_here", "order_radius", "stance", "has_target", "target_point", "target_visible", "contacts", "vis_keys", "squad", "_hurt_from"],
		"ai/squad.gd": ["known"]}, ["sandbox_hold"]],
	"called": [{"core/steam_link.gd": ["i", "my_name"]}, []],
	"sounds": [{"fx/menu_music.gd": ["sfx_bus"]}, []],
}

var get_game: Callable
var _scripts := {}
var _has := {}


func game() -> Node:
	var g = get_game.call()
	return g if is_instance_valid(g) else null


## "world/thing.gd", or "world/thing.gd:Part" for a class inside it.
func script(path: String) -> GDScript:
	if not _scripts.has(path):
		if ":" in path:
			var outer := script(path.get_slice(":", 0))
			_scripts[path] = outer.get_script_constant_map().get(path.get_slice(":", 1)) as GDScript if outer != null else null
		else:
			var full := "res://scripts/" + path
			_scripts[path] = ResourceLoader.load(full) if ResourceLoader.exists(full) else null
	return _scripts[path]


## What isn't there. Empty is good.
func missing(needs := MUST, of_game := GAME_MUST) -> Array:
	var out := []
	for path in needs:
		var s := script(path)
		if s == null:
			out.append(path)
			continue
		var has := {}
		for list in [s.get_script_method_list(), s.get_script_property_list(), s.get_property_list(), s.get_script_signal_list()]:
			for x in list:
				has[x["name"]] = true
		var engine := s.get_instance_base_type()      # what a script gets from there isn't in its own lists
		for n in needs[path]:
			if not (has.has(n) or ClassDB.class_has_method(engine, n) or ClassDB.class_get_property_list(engine).any(func(x): return x.name == n)):
				out.append(path + ": " + n)
	var g := game()
	for n in of_game:
		if g == null or not (g.has_method(n) or n in g):
			out.append("game: " + n)
	return out


## Whether a part that isn't a must can be used.
func can(part: String) -> bool:
	if not _has.has(part):
		_has[part] = missing(PARTS[part][0], PARTS[part][1]).is_empty()
	return _has[part]


## The parts that stay off, with what is missing.
func off() -> Array:
	var out := []
	for part in PARTS:
		if not can(part):
			out.append("%s (%s)" % [part, ", ".join(missing(PARTS[part][0], PARTS[part][1]))])
	return out


## What the game calls whoever sits here: their Steam name. "" without Steam. Only ever for their own screen.
func own_name() -> String:
	if not can("called"):
		return ""
	var link = script("core/steam_link.gd").get("i")
	return str(link.my_name) if is_instance_valid(link) else ""
