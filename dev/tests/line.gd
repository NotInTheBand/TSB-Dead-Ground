extends RefCounted
## A made-up line between two computers: `delay` seconds each way, now and then a little more, and a share of what isn't
## sure gets lost. What is sure arrives later instead, and in order, as with a real carrier. A tool for the tests.

var delay := 0.0
var jitter := 0.0
var loss := 0.0
var rng := RandomNumberGenerator.new()
var time := 0.0
var sent := 0				# bytes
var most := 0				# of one packet
var packets := 0
var speed := 0.0			# bytes a second that get through, 0: any number. The rest waits in line, as at a carrier
var cut := false
var listen := Callable()	# hears every packet, for tests that look inside
var _under_way: Array = []
var _sure_at := 0.0
var _through := 0.0


func send(bytes: PackedByteArray, sure: bool) -> void:
	if cut:
		return
	sent += bytes.size() + 40		# with what UDP and the carrier add
	most = maxi(most, bytes.size())
	packets += 1
	if listen.is_valid():
		listen.call(bytes)
	var at := time + delay + rng.randf() * jitter
	if rng.randf() < loss:
		if not sure:
			return
		at += delay * 2.0 + 0.1
	if speed > 0.0:
		_through = maxf(_through, time) + (bytes.size() + 40) / speed
		at += _through - time
	if sure:
		at = maxf(at, _sure_at)
		_sure_at = at
	_under_way.append([at, bytes, packets])


## What has arrived by now.
func take(dt: float) -> Array:
	time += dt
	var out := []
	var left := []
	for p in _under_way:
		if p[0] <= time:
			out.append(p)
		else:
			left.append(p)
	_under_way = left
	out.sort_custom(func(a, b): return a[0] < b[0] or a[0] == b[0] and a[2] < b[2])
	return out.map(func(p): return p[1])
