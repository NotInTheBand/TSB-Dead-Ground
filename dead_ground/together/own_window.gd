extends RefCounted
## The host's own window behind a line, like a friend's (guest.gd). The battle has the rules and a ground of its own. The window has
## only packets, never the world. Here both are in one program, and nothing but bytes goes from one side to the other. With the
## battle in a program of its own, only `_carry` becomes another one (TWO-PROCESSES in docs/TOGETHER.md).
##
##   begin(lib, world, ground, scene id, begins, host)   # begins: func(), when the window hears of it: load the place then. host: the side of a shared match (host.gd, after players()), or null alone
##   window                            # has the functions of rules/world.gd for one player. Give it a ground and call loaded()
##   tick(dt)                          # the battle's step, and what was said since. The window ticks by itself afterwards
##   keep()                            # what goes along into the next scene (rules/onward.gd)
##   stop()

var window
var world					# only for the battle, and for tries
var host
var steps_late := 0			# for tries: so many steps until a packet is there

var _lib
var _ground
var _under_way := []		# [step, to the window?, bytes]
var _step := 0


func begin(lib, world_, ground, scene: String, begins: Callable, host_ = null) -> void:
	_lib = lib
	world = world_
	_ground = ground
	window = lib.of("together/guest").new()
	window.setup(lib, "", "")
	window.late = window.LATE_HERE
	window.send = func(bytes, _sure): _carry(false, bytes)
	window.begins.connect(func(_id, _players): begins.call())
	host = host_
	if host == null:
		host = lib.of("together/host").new()
		host.setup(lib, world.players[0].name, world.players[0].role)
		host.players()
	host.window(func(bytes, _sure): _carry(true, bytes))
	host.begin(world, scene)
	_arrive()


func _carry(to_window: bool, bytes: PackedByteArray) -> void:
	_under_way.append([_step + steps_late, to_window, bytes])


func _arrive() -> void:
	var now := _under_way.filter(func(p): return p[0] <= _step)
	_under_way = _under_way.filter(func(p): return p[0] > _step)
	for p in now:
		if p[1]:
			window.came(p[2])
		elif host != null:
			host.came(host.WINDOW, p[2])


func tick(dt: float) -> void:
	_step += 1
	_arrive()
	_ground.tick(dt)
	world.tick(dt)
	host.tick(dt)
	_arrive()


func keep() -> Dictionary:
	return _lib.of("rules/onward").keep(world)


func stop() -> void:
	if window != null:
		for c in window.begins.get_connections():
			window.begins.disconnect(c.callable)
		window.send = Callable()
	_under_way = []
	if host != null:
		host.window(Callable())
	host = null
	world = null
	_ground = null
