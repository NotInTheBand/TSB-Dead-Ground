extends RefCounted
## A made-up world with the same doors as rules/world.gd, for looking at the picture without the rules: the person walks
## where they are told, the dead stand about, and one can put anybody anywhere.

var lying := {}		# things on the ground
var lib
var body
var scene := {}
var over := {}
var time := 0.0
var at := Vector2(0, -9)
var facing := 1.57
var role := "driver"
var name := "Hartley"
var act := ""
var state := "up"
var weapon := "pistol"
var sight := {"wide": 1.75, "far": 32.0, "near": 3.0}
var others := {}		# id -> {kind, type, at, facing, act, look, state}
var open := {}
var told := []
var spots := {}
var friends := []

var _look = null
var _run := false


func setup(new_lib, new_body, new_scene: Dictionary, players: Array, _seed: int) -> void:
	lib = new_lib
	body = new_body
	scene = new_scene
	name = players[0].name
	role = players[0].role
	at = Vector2(scene.start[0][0], scene.start[0][1])
	body.put("p1", "hero", at, facing, {})
	for i in scene.infected:
		if i.players <= 1:
			others[i.id] = {"kind": "infected", "type": i.kind, "at": Vector2(i.at[0], i.at[1]), "facing": i.facing, "act": "lie" if i.lying else "stand", "look": i.look, "state": "idle"}
	for d in scene.doors:
		open[d.id] = d.open
	for s in scene.spots:
		spots[s.id] = {"kind": s.kind, "at": s.at, "label": s.label, "searched": false}


func place(new_at: Vector2, new_facing: float) -> void:
	body.take("p1")
	at = new_at
	facing = new_facing
	_look = null
	body.put("p1", "hero", at, facing, {})


func door(id: String, yes: bool) -> void:
	open[id] = yes
	body.door(id, yes)


func tick(dt: float) -> void:
	time += dt
	at = body.where("p1")
	facing = body.facing("p1")
	if _look != null and at.distance_to(_look) > 0.2:
		body.turn("p1", (_look - at).angle(), deg_to_rad(240))


func wish(_player: String, w: Dictionary) -> String:
	match w.get("do", ""):
		"go":
			_run = w.get("run", false)
			body.go("p1", Vector2(w.at[0], w.at[1]), 4.5 if _run else 1.8)
		"look":
			_look = Vector2(w.at[0], w.at[1]) if w.has("at") else null
		"hold":
			body.stop("p1")
	return ""


func view(_player: String) -> Dictionary:
	var seen := {}
	for id in others:
		var o: Dictionary = others[id]
		var d: Vector2 = o.at - at
		if d.length() < sight.near or d.length() < sight.far and absf(angle_difference(facing, d.angle())) < sight.wide / 2 and body.sees(at, o.at):
			seen[id] = {"kind": o.kind, "type": o.get("type", o.kind), "look": o.look, "at": [o.at.x, o.at.y], "facing": o.facing, "act": o.act, "since": 0.0, "state": o.get("state", "")}
	var doors := {}
	for id in open:
		doors[id] = {"open": open[id], "locked": false, "broken": false}
	return {"time": time, "scene": scene.id, "place": "Bondarnaya Street", "over": over, "me": {"id": "p1", "name": name, "role": role, "at": [at.x, at.y], "facing": facing,
		"act": act if act != "" else (("run" if _run else "walk") if body.is_going("p1") else "stand"), "state": state, "left": 40.0, "health": 72, "most": 100, "wounds": 0, "breath": 0.8, "stance": "walk",
		"traits": {"eyes": 2, "hands": 3, "legs": 2, "nerve": 2}, "conditions": [], "weapon": {"id": weapon, "rounds": 6, "spare": 12, "ways": [], "missing": ""}, "other": {"id": "spade"},
		"bag": [{"thing": "dressing", "count": 1}, {"thing": "bottle", "count": 2}, null, null, null, null], "tag": false, "doing": null, "sight": sight},
		"friends": friends, "seen": seen, "spots": spots, "things": lying, "doors": doors, "at_hand": null, "orders": [], "goals": [{"id": "street", "text": "Go south, to the post office", "done": false}], "offers": [], "choice": null}


func news(_player: String) -> Array:
	var out := told
	told = []
	return out
