extends RefCounted
## Fills a scene with what already stands on the map: houses near it and their doors. What the scene's own file says
## about the same place counts more.

## `open_too`: a friend who comes later finds doors open that belong to the scene.
static func fill(names, scene: Dictionary, offset: Vector2, open_too := false) -> Dictionary:
	var out := scene.duplicate(true)
	for list in ["buildings", "doors", "walls", "windows", "props", "spots", "infected", "course", "ground", "people", "cars"]:
		if not out.has(list):
			out[list] = []
	for list in ["ground", "props"]:         # the map has it by itself, drawn in the scenario: trees, water
		# a road of the map can hardly be told from its snow at night. So ours lies on it, with its ruts and what the plough left
		out[list] = out[list].filter(func(x: Dictionary) -> bool: return x.get("land") != true or x.get("kind", "") == "road")
	if not out.has("places"):
		out.places = {}
	var size: Array = out.size
	var area := Rect2(size[0], size[1], size[2] - size[0], size[3] - size[1])
	var game = names.game()
	if names.can("houses") and is_instance_valid(game.arena):
		var n := 0
		for b in game.arena.buildings:
			n += 1
			if b == null or b.fallen:
				continue
			var r := Rect2(b.rect.position - offset, b.rect.size)
			if not area.intersects(r) or out.buildings.any(func(o: Dictionary) -> bool: return Rect2(o.rect[0], o.rect[1], o.rect[2], o.rect[3]).intersects(r)):
				continue
			out.buildings.append({"id": "map_%d" % n, "name": "", "rect": [r.position.x, r.position.y, r.size.x, r.size.y], "enter": true, "height": 3.0, "rooms": []})
	if names.can("doors"):
		var all = names.script("world/village_doors.gd").current
		if is_instance_valid(all):
			for d in all.doors:
				if d == null or not d.shown or not d.shut and not open_too:
					continue
				var at := Vector2(d.centre.x, d.centre.z) - offset
				if not area.has_point(at):
					continue
				var half := Vector2(d.along.x, d.along.z).normalized() * 0.6
				out.doors.append({"id": "map_door_%d" % d.id, "from": [at.x - half.x, at.y - half.y], "to": [at.x + half.x, at.y + half.y], "open": false, "locked": false,
					"key": "", "bar": false, "kind": "door", "label": "Door"})
	return out


## Which of the game's doors belongs to which of ours: {id: door}.
static func doors_of(names) -> Dictionary:
	var out := {}
	if names.can("doors"):
		var all = names.script("world/village_doors.gd").current
		if is_instance_valid(all):
			for d in all.doors:
				if d != null:
					out["map_door_%d" % d.id] = d
	return out
