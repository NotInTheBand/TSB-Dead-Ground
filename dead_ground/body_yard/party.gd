extends Node
## Playing together in the Yard: the carrier, and behind it either the host's side or a friend's. yard.gd asks `kind` and
## otherwise goes on as if somebody played alone.

signal changed					# who is there, or the line
signal begins(scene: String)	# a friend: the host has begun. guest() is the world then

const BACK := "user://yard_together.json"

var lib
var lan
var kind := ""				# "" alone | "host" | "guest"
var side					# together/host or together/guest
var driven := false			# yard.gd ticks it itself while a match runs
var why := ""				# the last thing that went wrong, in words
var port := 24610
var address := ""
var alone_here := false		# only this computer can join
var mark_at := ""			# only for tries: several players on one computer need a mark each
var _late := 0.0
var _host_is := 0			# what the carrier calls the host


func setup(lib_) -> void:
	lib = lib_
	lan = lib.of("together/lan").new()
	port = lan.PORT
	var kept = _kept()
	address = str(kept.get("address", ""))
	port = clampi(int(kept.get("port", port)), 1024, 65535)
	lan.came.connect(_came)
	lan.joined.connect(_joined)
	lan.gone.connect(_gone)


func _exit_tree() -> void:
	if lan != null:
		stop()


func open(name_: String, role: String) -> String:
	stop()
	var no: String = lan.open(port, alone_here)
	if no != "":
		return no
	kind = "host"
	side = lib.of("together/host").new()
	side.setup(lib, name_, role, mark_at)
	side.send = lan.send
	side.drop = lan.drop
	side.changed.connect(func(): changed.emit())
	_keep()
	changed.emit()
	return ""


func join(to: String, name_: String, role: String) -> String:
	stop()
	address = to.strip_edges()
	var no: String = lan.join(address, port)
	if no != "":
		return no
	kind = "guest"
	side = lib.of("together/guest").new()
	side.setup(lib, name_, role, mark_at if mark_at != "" or not _is_here(address) else lib.of("together/mark").WHERE + "_beside")
	side.send = func(bytes, sure): lan.send(_host_is, bytes, sure)
	side.changed.connect(_side_changed)
	side.begins.connect(func(scene, _players): begins.emit(scene))
	changed.emit()
	return ""


## Ends it from here. The others are told.
func stop() -> void:
	var was = side
	side = null
	kind = ""
	if was != null:
		for c in was.changed.get_connections():
			was.changed.disconnect(c.callable)
		was.leave()
	lan.close()
	driven = false
	_host_is = 0


## Whether somebody else is in it, too, so that nobody can make it stand still.
func is_shared() -> bool:
	return kind == "guest" or kind == "host" and side.seats.size() > 1


func seats() -> Array:
	return side.seats if side != null else []


## Which of the seats is ours.
func mine() -> int:
	return side.mine if kind == "guest" else 0


func stage() -> String:
	if kind == "":
		return ""
	if kind == "host":
		return "match" if side.running else "room"
	return side.stage


func _side_changed() -> void:
	if side.stage == "room":
		_keep()
	if side.stage == "over":
		why = side.why
	changed.emit()


func _process(dt: float) -> void:
	if kind == "":
		return
	lan.poll()
	_late = minf(_late + dt, 0.5)
	while _late >= 0.05 and kind != "":
		_late -= 0.05
		if not driven:
			side.tick(0.05)
	if kind == "guest" and side.stage == "over":
		lan.close()


func _came(who, bytes: PackedByteArray) -> void:
	if kind == "host":
		side.came(who, bytes)
	elif kind == "guest":
		side.came(bytes)


func _joined(who) -> void:
	if kind == "host":
		side.joined(who)
	elif kind == "guest":
		_host_is = who
		side.hello()


func _gone(who) -> void:
	if kind == "host":
		side.gone(who)
	elif kind == "guest":
		side.gone()


# ---------------------------------------------------------------- the last address, so that nobody types it twice

func _kept() -> Dictionary:
	var got = JSON.parse_string(FileAccess.get_file_as_string(BACK)) if FileAccess.file_exists(BACK) else null
	return got if got is Dictionary else {}


func _keep() -> void:
	var f := FileAccess.open(BACK, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"address": address, "port": port}))


## A second Yard on the host's own computer, for trying: it is another player, so it needs another mark.
func _is_here(to: String) -> bool:
	return to in ["", "localhost", "127.0.0.1"] or to in lan.own_addresses()
