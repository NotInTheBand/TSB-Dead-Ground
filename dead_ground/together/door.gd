extends RefCounted
## The carrier inside of Defilade: our packets through The Scenario Box's door, over the connection that the match has anyway
## (the Box's docs/companions.md, "Talking"). What lan.gd is for the Yard. The Box says who is there; box_link.gd hears it.
##   box                        # its door, or null
##   can_talk()                 # an older Box can't
##   send(who, bytes, sure)     # sure: kept until the Box takes it, and in order
##   is_free(who)               # nothing waits for them
##   drop(who)                  # after what was sent has gone out
##   forget(who)                # they are gone
##   tick()                     # in every picture

const ID := "dead_ground"
const MOST := 64 * 1024				# bytes in one packet. More, and the Box never takes it
const WAITS := 2 * 1024 * 1024		# bytes that may wait for one player

var box = null
var told := {"packets": 0, "bytes": 0, "refused": 0, "most": 0}		# for measuring

var _waits := {}			# who -> [bytes]
var _much := {}				# who -> how many bytes these are
var _drops := {}


func can_talk() -> bool:
	return is_instance_valid(box) and box.has_method("send")


func send(who: int, bytes: PackedByteArray, sure: bool) -> void:
	if not can_talk() or _drops.has(who):
		return
	if bytes.size() > MOST:
		push_warning("Dead Ground: a packet of %d bytes is too large to be sent" % bytes.size())
		if sure:
			drop(who)				# what follows would make no sense without it
		return
	if sure and _waits.has(who) or not _out(who, bytes, sure):
		told.refused += 1
		if not sure:
			return					# the next picture says it anew
		_waits.get_or_add(who, []).append(bytes)
		_much[who] = _much.get(who, 0) + bytes.size()
		if _much[who] > WAITS:
			_waits.erase(who)
			drop(who)


func is_free(who: int) -> bool:
	return not _waits.has(who)


func drop(who: int) -> void:
	_drops[who] = true


func forget(who: int) -> void:
	_waits.erase(who)
	_much.erase(who)
	_drops.erase(who)


func close() -> void:
	_waits = {}
	_much = {}
	_drops = {}


## The Box tells us at once that somebody we drop is gone, so that never happens in the middle of our own work.
func tick() -> void:
	if not can_talk():
		return
	for who in _waits.keys():
		while _waits.has(who) and _out(who, _waits[who][0], true):
			_much[who] -= _waits[who].pop_front().size()
			if _waits[who].is_empty():
				_waits.erase(who)
				_much.erase(who)
	for who in _drops.keys():
		if not _waits.has(who):
			_drops.erase(who)
			box.drop(ID, who)


func _out(who: int, bytes: PackedByteArray, sure: bool) -> bool:
	if not box.send(ID, who, bytes, sure):
		return false
	told.packets += 1
	told.bytes += bytes.size()
	told.most = maxi(told.most, bytes.size())
	return true
