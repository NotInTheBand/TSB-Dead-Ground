extends Node
## Shows the screen in every state with made-up views and saves pictures of it.
##     xvfb-run -a godot --rendering-driver opengl3 --path . res://dev/screen_try.tscn -- --out=/tmp/screens [--only=normal,down] [--at=1280x720,100] [--back=street.png] [--german]
## Without --out it stays open: left and right change the state, up and down the size of the letters.

const Views = preload("res://dev/screen_views.gd")
const SIZES := [[1920, 1080, 100], [1280, 720, 100], [1920, 1080, 150], [1280, 720, 150], [1600, 900, 100], [1600, 900, 125], [2560, 1080, 100], [2560, 1440, 100], [1024, 768, 100]]

var args := {}
var screen
var box: SubViewport
var lib


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		args[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1) if a.contains("=") else "1"
	lib = load("res://dead_ground/lib.gd").new()
	if args.has("out"):
		await _pictures()
		get_tree().quit()
	else:
		_live()


func _make(parent: Node) -> void:
	screen = lib.of("screen/screen").new()
	parent.add_child(screen)
	screen.setup(lib)
	if args.has("german"):
		screen.key_names = {KEY_Z: KEY_Y, KEY_Y: KEY_Z}
	screen.set_scene(Views.scene())
	for i in 900:                               # somebody has walked down the street and looked about
		var view: Dictionary = Views.of("normal")
		view.me.at = [25.0, i * 84.0 / 900.0]
		view.me.facing = PI / 2 + sin(i / 40.0) * 1.2
		screen.show_view(view)


func _back(parent: Node) -> void:
	var back := TextureRect.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var image := Image.load_from_file(args.back) if args.has("back") else Image.create(8, 8, false, Image.FORMAT_RGB8)
	if not args.has("back"):
		image.fill(Color("2c322d") if args.get("bright", "") == "" else Color("d8d8d0"))
	back.texture = ImageTexture.create_from_image(image)
	parent.add_child(back)


func _pictures() -> void:
	DirAccess.make_dir_recursive_absolute(args.out)
	var sizes := SIZES
	if args.has("at"):
		var a: PackedStringArray = args.at.replace("x", ",").split(",")
		sizes = [[int(a[0]), int(a[1]), int(a[2])]]
	for z in sizes:
		box = SubViewport.new()
		box.size = Vector2i(z[0], z[1])
		box.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		box.gui_disable_input = false
		add_child(box)
		_back(box)
		_make(box)
		screen.set_text(z[2])
		for state in Views.ALL:
			if args.has("only") and not state in args.only.split(","):
				continue
			_enter(state)
			for i in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var path: String = args.out.path_join("%dx%d-%d-%s.png" % [z[0], z[1], z[2], state])
			box.get_texture().get_image().save_png(path)
			print(path)
		box.queue_free()
		await get_tree().process_frame


func _enter(state: String) -> void:
	screen.person_at = Vector2(box.size) * Vector2(0.37, 0.56)
	screen.pack.open = false
	for part in [screen.card, screen.pockets, screen.orders, screen.hints, screen.own]:
		part.p.hovered = ""
	screen.traits_open = false
	screen.ways_open = false
	screen.chatting = false
	screen.asking = ""
	screen.talk.said.clear()
	screen.talk.notes.clear()
	screen.talk.goals_kept = false
	screen.talk._goals_until = 0.0
	screen.talk._last_goals = []
	screen.fresh_thing.begin()
	screen.fold_orders(state not in ["open", "order"])
	screen.show_less(OS.get_cmdline_user_args().has("--less"))
	screen.show_chosen(Views.chosen(state)[0], Views.chosen(state)[1])
	if state == "trade_slip":
		screen.show_view(Views.of("trade"))
		screen.news([{"kind": "dealt", "with": "lapin"}])
	var view: Dictionary = Views.of(state)
	screen.real += 1.0                          # so that a crowd is counted anew
	for i in 60:                                # the map fills with what is seen
		screen.show_view(view)
	match state:
		"squad_pick":
			screen.squad.picked = ["m1", "m5"]
			screen.squad.p._hover("to.p4.3")
		"squad_sheet": screen.squad.sheet = "m6"
		"bag", "bag_bare": screen.pack.press()
		"upgrade": screen.open_ways()
		"pocket": screen.pockets.p._hover("pocket.1")
		"order": screen.orders.p._hover("order.help")
		"traits", "names": screen.card.p._hover("name")
		"weapon": screen.card.p._hover("weapon")
		"new":
			view.me.bag[5] = {"thing": "chemist_key", "count": 1}
			screen.show_view(view)
		"asking": screen.order("attack")
		"chat": screen.start_chat()
		"talk": screen.news([{"kind": "say", "how": "radio", "name": "Aska", "who": "aska", "text": "South Depot. Roll at eighteen hundred. I call twice, then I go on."},
			{"kind": "say", "how": "text", "text": "Up the street, somebody knocks on a window. Three times."}])
		"hostile":
			screen.news([{"kind": "say", "how": "radio", "name": Views.NASTY[0], "text": "This is {me}. [b]" + "Wort".repeat(60)}, {"kind": "found", "thing": "tin", "count": 1}, {"kind": "no", "text": "[url=x]No[/url] room"}])
	screen.refresh(true)


var _state := 0
var _percent := 100

func _live() -> void:
	_back(self)
	var top := Control.new()
	top.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_make(top)
	screen.wished.connect(func(w: Dictionary) -> void: print(w))
	screen.wants_place.connect(func(what: String) -> void: print("wants a place for: ", what))
	_enter(Views.ALL[0])


func _unhandled_input(event: InputEvent) -> void:
	if args.has("out"):
		return
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_RIGHT, KEY_LEFT:
				_state = posmod(_state + (1 if event.keycode == KEY_RIGHT else -1), Views.ALL.size())
				_enter(Views.ALL[_state])
			KEY_UP, KEY_DOWN:
				_percent = clampi(_percent + (10 if event.keycode == KEY_UP else -10), 100, 150)
				screen.set_text(_percent)
	elif event is InputEventMouseButton and event.pressed:
		print("the ground at ", event.position)
		screen.place_given(event.position / 20.0)
