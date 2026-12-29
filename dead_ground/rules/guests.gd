extends RefCounted
## The further parts that a scene asks for, in the order in which they need each other:
##   var guests = lib.of("rules/guests").add(w, seed)      # after w.setup
##   lib.of("rules/guests").close(guests)                  # when the scene is over, or nobody is ever let go of
## Gives {"town", "crew", ...}, only those that are there. The body needs `wheels` before its setup if there are cars.

const ALL := ["town", "crew", "refugees", "defence", "tied", "soldiers", "crowd"]


## `kept`: what a safehouse remembers from the scene before.
static func add(w, seed_: int, kept := {}) -> Dictionary:
	var out := {}
	for name in ALL:
		if not w.scene.has(name):
			continue
		var one = w.lib.of("rules/" + name).new()
		match name:
			"town":
				one.setup(w, seed_)
			"crew":
				one.setup(w, kept)
			"refugees":
				one.setup(w, out.town)
			"defence":
				one.setup(w, out.town, out.crew)
			_:
				one.setup(w)
		out[name] = one
	return out


static func close(guests: Dictionary) -> void:
	var all: Array = guests.values()
	all.reverse()
	for one in all:
		one.close()
	guests.clear()
