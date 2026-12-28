extends RefCounted
## Takes pictures of a made-up scene from above, with what people say. For looking at, not a test.

var tree: SceneTree
var folder := ""
var show
var bubbles
var last := 0
var title: Label


func setup(tree_: SceneTree, folder_: String, w, traffic = null) -> void:
	tree = tree_
	folder = folder_
	show = load("res://survival/tests/people/show.gd").new()
	show.w = w
	show.traffic = traffic
	show.ground = Color("aeb8bb")
	tree.root.add_child(show)
	bubbles = load("res://survival/screen/bubbles.gd").new()
	tree.root.add_child(bubbles)
	bubbles.where = func(id):
		if not w.who.has(id) and not id.begins_with("net_"):
			return {}
		return {"at": show.spot(w.at(id)) if w.who.has(id) else Vector2(640, 200 + 60 * int(id.right(1))), "seen": w.who.has(id)}


## Call every step: hands on what was said since.
func follow(dt: float) -> void:
	for line in show.w.words.slice(last):
		bubbles.say(line.who, line.words, line.small, line.how)
	last = show.w.words.size()
	bubbles.tick(dt)


func shoot(name: String, middle: Vector2, zoom: float) -> void:
	show.middle = middle
	show.zoom = zoom
	show.queue_redraw()
	bubbles.queue_redraw()
	await tree.process_frame
	await tree.process_frame
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
