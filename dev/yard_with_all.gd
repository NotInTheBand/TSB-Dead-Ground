extends "res://dead_ground/body_yard/yard.gd"
## The Yard with any scene, also those that aren't on its first page.

var which := "day_before"


func scene() -> Dictionary:
	return lib.json("data/scenes/" + which)
