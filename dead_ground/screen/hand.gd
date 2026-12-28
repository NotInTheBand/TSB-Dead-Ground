extends RefCounted
## The rules of the hand: who is chosen, whom the camera follows, and who gets an order. They know no scene, no camera and
## no mouse, so that every body has the same ones (docs/BODY.md, "The hand").
##
##   begin(me)              own person chosen and followed: at the start, after loading, after going down
##   own(ids)               in every view: who belongs to this player, the own person first
##   click(id, more)        a left click on one of one's own, "" for empty ground. `more`: Shift
##   box(ids, more)         a box drawn with the left button
##   double(id)             a double left click on one of them: follow
##   back()                 Space: follow whoever is chosen, or one's own person, who is chosen then
##   freed()                the player moved the camera: WASD, arrows, the edge, a click on the small map
##   order(wish)            the wish with `who`, or {} if nobody is chosen. Then let the own rings blink
##   looks()                whether the gaze follows the pointer
##
## Nothing else ever changes `follows`: no order, no grab, no wound.

## What goes to whoever is chosen. Everything else is one's own person's: pockets, quiet, talk, the counter.
const ORDERS := ["go", "attack", "use", "help", "hold", "look", "follow", "fire", "hold_fire"]
## Those that hired men know, so that `who` makes sense.
const FOR_MEN := ["go", "attack", "help", "hold", "look", "follow", "fire", "hold_fire", "use"]

var me := ""
var mine: Array = []		# ids of everybody one owns
var chosen: Array = []		# in the order in which they were chosen
var follows := ""			# "": the camera is free


func begin(id: String) -> void:
	me = id
	mine = [id]
	chosen = [id]
	follows = id


func own(ids: Array) -> void:
	mine = ids.duplicate()
	chosen = chosen.filter(func(id): return id in mine)
	if follows != "" and not follows in mine:
		follows = ""		# he is gone. The camera stays where he was


func click(id: String, more := false) -> void:
	if id == "" or not id in mine:
		if not more:
			chosen = []
	elif not more:
		chosen = [id]
	elif id in chosen:
		chosen.erase(id)
	else:
		chosen.append(id)


## An empty box is a click on empty ground.
func box(ids: Array, more := false) -> void:
	if not more:
		chosen = []
	for id in mine:			# the own person first
		if id in ids and not id in chosen:
			chosen.append(id)


func double(id: String) -> bool:
	if not id in mine:
		return false
	chosen = [id]
	follows = id
	return true


func back() -> void:
	if chosen.is_empty():
		chosen = [me]
	follows = first()


func freed() -> void:
	follows = ""


## Whom the card shows: the first of the chosen. "" for nobody.
func first() -> String:
	return chosen[0] if not chosen.is_empty() else ""


func is_me_chosen() -> bool:
	return me in chosen


func looks() -> bool:
	return is_me_chosen()


func order(wish: Dictionary) -> Dictionary:
	var what := str(wish.get("do", ""))
	if not what in ORDERS or wish.has("who"):
		return wish
	if what == "attack" and not wish.has("target") and not wish.has("at"):
		return wish			# struggling. Losing the choice may cost nothing
	if chosen.is_empty():
		return {}
	if chosen == [me] or not what in FOR_MEN:
		return wish
	var out := wish.duplicate()
	out["who"] = ",".join(chosen)		# `out.who` would be a StringName, which rules/world.gd doesn't let through
	return out
