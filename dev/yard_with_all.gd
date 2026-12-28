extends "res://dead_ground/body_yard/yard.gd"
## The Yard with any scene, also those that aren't on its first page.

var which := "day_before"
var by_day := false		# leaves out the night of a scene, to compare


func scene() -> Dictionary:
	var out: Dictionary = lib.json("data/scenes/" + which)
	if by_day and out.light.get("night", false):
		out = out.duplicate(true)
		out.light.erase("night")
	return out
