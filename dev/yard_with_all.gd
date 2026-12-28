extends "res://dead_ground/body_yard/yard.gd"
## The Yard with any scene, and with the townspeople, soldiers and refugees that it asks for. Until the Yard does it itself.

var which := "day_before"
var guests := []


func scene() -> Dictionary:
	return lib.json("data/scenes/" + which)


func begin() -> void:
	super.begin()
	ground.wheels = lib.of("body_yard/wheels")
	for name in ["town", "crew", "refugees", "defence"]:
		if scene().has(name):
			var one = lib.of("rules/" + name).new()
			if name == "town":
				one.setup(world, 1)
			elif name == "crew":
				one.setup(world)
			elif name == "defence":
				one.setup(world, guests[0], guests[1])
			else:
				one.setup(world, guests[0])
			guests.append(one)


func _stop() -> void:
	guests.reverse()
	for one in guests:
		one.close()
	guests = []
	super._stop()
