extends RefCounted
## Which scene the Yard plays, and everybody that the scene asks for beside the players: town, crew, defence.
##   scenes.setup(menu)       puts the choice on the first page
##   scenes.data(lib)         the scene
##   scenes.fill(lib, world, seed, kept)   after world.setup       scenes.empty(lib)   when the match is over

const FIRST := "cooper_street"
## [scene, what the button says, a line below it, the third line of the first minute or "", what ends that line (first_minute.gd)].
## Nothing here may tell the story.
const ALL := [
	["first_night", "The first night", "About 20 minutes. OP North, the drive, the town, and OP Echo, all in one.", "", 0.0],
	["day_before", "OP North", "About 8 minutes. A drive, a town, and nobody to fight.",
		"The car is beside you: right click it to drive, then right click along the road.", "car"],
	["cooper_street", "The street", "About 7 minutes. Quiet, if you are.", "", 0.0],
	["the_van", "The van", "About 5 minutes. Something heavy to carry.", "", 0.0],
	["echo_eve", "The post", "About 10 minutes. A place to hold. You can run boxes, or shoot, or both.",
		"The soldiers shoot until their rounds are gone. Take a box where the yellow sign is and carry it to a side.", "hands"],
	["echo_home", "Safehouse", "As long as you like. Nobody has to do anything here.",
		"There is work here, for rubles. For 500 a man comes with you.", 12.0],
	["front", "The river", "About 10 minutes. Soldiers who no longer know whom to shoot at.",
		"They call before they shoot. Stand still, or go back, and nobody does.", 12.0],
]

var playing := FIRST			# what the match shows. The first page always has the street behind it
var guests := {}
var _menu


func setup(menu) -> void:
	_menu = menu
	if not menu.set.get("scene", "") in names():
		menu.set.scene = FIRST


static func names() -> Array:
	return ALL.map(func(x): return x[0])


func data(lib) -> Dictionary:
	return lib.json("data/scenes/" + playing)


## What the button on the last page says for the scene that follows, or "".
func after(id: String) -> String:
	for x in ALL:
		if x[0] == id:
			return x[1]
	return ""


## False if this Yard has no such scene, such as one that a host with other files plays.
func choose(id: String) -> bool:
	if not id in names():
		return false
	playing = id
	return true


## What the first minute says instead of "search something", where there is nothing to search.
func third() -> Array:
	var row: Array = ALL.filter(func(x): return x[0] == playing)
	return ["", 0.0] if row.is_empty() else row[0].slice(3)		# a field for trying something stands in no list


func fill(lib, world, seed_: int, kept := {}) -> void:
	guests = lib.of("rules/guests").add(world, seed_, kept.get("crew", {}))
	if not kept.is_empty():
		lib.of("rules/onward").bring(world, kept)
	lib.of("rules/important").begins(world, kept)


func empty(lib) -> void:
	lib.of("rules/guests").close(guests)


## What stands on the first page.
static func add_row(menu) -> void:
	menu._row("Scene", ALL.map(func(x): return [x[0], x[1]]), menu.set.scene, func(v): menu.set.scene = v)
	for x in ALL:
		if x[0] == menu.set.scene:
			menu._say(x[2], 15, menu.INK)
