extends RefCounted
## A carrier for the Yard: packets over UDP with Godot's ENet, from one computer straight to another. Nothing is encrypted
## and nobody is asked who they are, so it is for people who know each other. Inside the game another carrier takes its place.
##
##   open(port, only_here) -> ""       # the host. A sentence if it doesn't work
##   join(address, port) -> ""         # a friend. `joined` or `gone` follows
##   send(to, bytes, sure)   drop(who)   poll()   close()
##   came, joined, gone                # who: a number for each computer at the other end

signal came(who, bytes: PackedByteArray)
signal joined(who)
signal gone(who)

const PORT := 24610
const MOST := 400000		# bytes in one packet

var _net: ENetConnection
var _peers := {}			# who -> ENetPacketPeer


func open(port: int, only_here := false) -> String:
	close()
	_net = ENetConnection.new()
	# two more than there are places, so that somebody can come back before their old line is noticed to be gone
	if _net.create_host_bound("127.0.0.1" if only_here else "*", port, 6, 2) != OK:
		_net = null
		return "Port %d can't be opened. Another program may use it, or a second Yard: choose another number." % port
	return ""


func join(address: String, port: int) -> String:
	close()
	address = address.strip_edges()
	if address == "" or address == "localhost":
		address = "127.0.0.1"
	if not address.is_valid_ip_address():
		return "That isn't an address. It looks like 192.168.1.20."
	_net = ENetConnection.new()
	if _net.create_host(1, 2) != OK:
		_net = null
		return "This computer lets nothing out."
	var p := _net.connect_to_host(address, port, 2)
	if p == null:
		close()
		return "That address can't be reached."
	p.set_timeout(8, 1500, 4000)
	return ""


func is_open() -> bool:
	return _net != null


## As often as possible: in every picture.
func poll() -> void:
	for k in 400:
		if _net == null:
			return
		var e: Array = _net.service()
		if e[0] == ENetConnection.EVENT_NONE or e[0] == ENetConnection.EVENT_ERROR:
			return
		var p: ENetPacketPeer = e[1]
		var who := p.get_instance_id()
		match e[0]:
			ENetConnection.EVENT_CONNECT:
				p.set_timeout(16, 3000, 6000)
				_peers[who] = p
				joined.emit(who)
			ENetConnection.EVENT_DISCONNECT:
				_peers.erase(who)
				gone.emit(who)
			ENetConnection.EVENT_RECEIVE:
				var bytes := p.get_packet()
				if _peers.has(who) and bytes.size() <= MOST:
					came.emit(who, bytes)


func send(to, bytes: PackedByteArray, sure: bool) -> void:
	var p: ENetPacketPeer = _peers.get(to)
	if p != null and p.is_active():
		p.send(0 if sure else 1, bytes, ENetPacketPeer.FLAG_RELIABLE if sure else 0)


## Hangs up once everything sent has arrived.
func drop(who) -> void:
	var p: ENetPacketPeer = _peers.get(who)
	if p != null and p.is_active():
		p.peer_disconnect_later()


## The last words still go out: ENet needs a moment for them.
func close() -> void:
	if _net == null:
		return
	for p: ENetPacketPeer in _peers.values():
		if p.is_active():
			p.peer_disconnect_later()
	_net.flush()
	var until := Time.get_ticks_msec() + (150 if not _peers.is_empty() else 0)
	while not _peers.is_empty() and Time.get_ticks_msec() < until:
		var e: Array = _net.service(10)
		if e[0] == ENetConnection.EVENT_DISCONNECT:
			_peers.erase(e[1].get_instance_id())
	_net.destroy()
	_net = null
	_peers = {}


## The addresses under which others in the same net find this computer.
static func own_addresses() -> Array:
	var out := []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out
