extends RefCounted
## A right click on somebody or something means "go there and do it", also where a guest of the world keeps the things to do:
##   errand.note(kept, h, what, places)      in the guest's `wish`, for every wish. `places`: [Vector2, or [Vector2, how far beside it a click still means it]]
##   errand.due(kept, h)                      in its `tick`: true once, when this player has arrived. Then the guest does the first thing at hand
## `kept` is a Dictionary in the world's state: player -> {"to": where they were sent, "for": the place}.

const CLICK := 1.4  ## metres beside a thing that still mean it
const NEAR := 2.6


static func note(kept: Dictionary, h: Dictionary, what: Dictionary, places: Array) -> void:
	var do := str(what.get("do", ""))
	if do == "look" or what.has("who") and not h.id in str(what.who).split(","):
		return
	if do != "go" or h.state != "up":
		if do in ["go", "hold", "attack", "use", "help"]:
			kept.erase(h.id)
		return
	kept.erase(h.id)
	var at = what.get("at")
	if not (at is Vector2 or at is Array and at.size() == 2):
		return
	var to: Vector2 = at if at is Vector2 else Vector2(at[0], at[1])
	var best := 1.0
	for p in places:
		var place: Vector2 = p[0] if p is Array else p
		var click: float = p[1] if p is Array else CLICK
		if place.distance_to(to) / click < best:
			best = place.distance_to(to) / click
			kept[h.id] = {"to": to, "for": place, "near": maxf(NEAR, click + 0.4)}


static func due(kept: Dictionary, h: Dictionary) -> bool:
	var now = kept.get(h.id)
	if now == null:
		return false
	if h.state != "up" or not h.held.is_empty():
		kept.erase(h.id)
		return false
	var far: float = h.at.distance_to(now["for"])
	if far > 1.2 and not h.want.is_empty():
		return false	# still on the way
	kept.erase(h.id)
	return far <= now.near
