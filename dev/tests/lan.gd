extends SceneTree
## The carrier of the Yard on this computer: one host, a friend, what is large, hanging up, and a host who is gone.

var kit
var got := {"host": [], "guest": [], "joined": [], "gone": [], "lost": 0}


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var lan = kit.lib.of("together/lan")
	var a = lan.new()
	var b = lan.new()
	var port := 20000 + OS.get_process_id() % 20000
	a.came.connect(func(who, bytes): got.host.append([who, bytes]))
	a.joined.connect(func(who): got.joined.append(who))
	a.gone.connect(func(who): got.gone.append(who))
	b.came.connect(func(who, bytes): got.guest.append([who, bytes]))
	var there := []
	b.joined.connect(func(who): there.append(who))
	b.gone.connect(func(_who): got.lost += 1)
	kit.ok("opens", a.open(port, true) == "")
	kit.ok("the same port twice is told", lan.new().open(port, true).contains("Port"))
	kit.ok("no address is told", b.join("my friend", port) != "")
	kit.ok("joins", b.join("127.0.0.1", port) == "")
	_run([a, b], func(): return got.joined.size() == 1 and there.size() == 1)
	var big := PackedByteArray()
	big.resize(50000)
	big.fill(7)
	for k in 50:
		b.send(there[0], PackedByteArray([k]), true)
	a.send(got.joined[0], big, true)
	_run([a, b], func(): return got.host.size() == 50 and got.guest.size() == 1)
	kit.ok("all arrives, in order", got.host.size() == 50 and range(50).all(func(k): return got.host[k][1][0] == k))
	kit.ok("large ones in one piece", got.guest.size() == 1 and got.guest[0][1] == big)
	a.send(got.joined[0], PackedByteArray([1, 2]), true)
	a.drop(got.joined[0])
	_run([a, b], func(): return got.lost == 1)
	kit.ok("the last word arrives before the line ends", got.guest.size() == 2 and got.lost == 1)
	b.join("localhost", port)
	_run([a, b], func(): return got.joined.size() == 2)
	b.close()
	_run([a], func(): return got.gone.size() == 2)
	kit.ok("a friend who goes is noticed at once", got.gone.size() == 2)
	a.close()
	got.lost = 0
	var began := Time.get_ticks_msec()
	b.join("127.0.0.1", port)
	_run([b], func(): return got.lost == 1, 12000)
	kit.ok("nobody there: told after %.1f s" % ((Time.get_ticks_msec() - began) / 1000.0), got.lost == 1)
	b.close()
	kit.done(self)


func _run(all: Array, until: Callable, most := 3000) -> void:
	var end := Time.get_ticks_msec() + most
	while not until.call() and Time.get_ticks_msec() < end:
		for x in all:
			x.poll()
		OS.delay_msec(2)
