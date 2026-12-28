extends "res://dead_ground/body_yard/yard.gd"
## The Yard with any scene, and with the townspeople, soldiers and refugees that it asks for. Until the Yard does it itself.

var which := "day_before"
var guests := {}


func scene() -> Dictionary:
	return lib.json("data/scenes/" + which)


func begin() -> void:
	super.begin()
	ground.wheels = lib.of("body_yard/wheels")
	guests = lib.of("rules/guests").add(world, 1)


func _stop() -> void:
	lib.of("rules/guests").close(guests)
	super._stop()
