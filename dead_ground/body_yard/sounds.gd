extends RefCounted
## Every moment that will have a sound comes through here. It does nothing yet: we make no sounds ourselves, and good
## ones have to be found or recorded first.
## Moments: "step", "shot", "blow", "hit", "door", "glass", "bottle", "grab", "wake", "down", "up", "found", "press", "fire",
## and whatever else the rules call a noise.

func moment(_what: String, _at := Vector2.INF, _how_loud := 1.0) -> void:
	pass
