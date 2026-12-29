extends RefCounted
## Ways from square to square, for body_yard/ground.gd with `by_turns`. Cell by cell a way behind a row of houses asks tens of thousands of
## cells, up to 16 ms in Cooper Street, however near the place is. Here the land is cut into squares of 8 metres. Whatever hangs together in
## one square is a room, and where two rooms touch lies a hop. A way goes over the net of the hops first, and cell by cell only from
## hop to hop. What is a little longer than the shortest is straightened where nothing stands in between.

const SIDE := 16            # cells of a square
const STRETCH := 8          # cells of a border that share one hop
const AHEAD := 5            # hops that may be left out at once if one can walk straight past them
const FROM := 1             # the two places that somebody asks about, in the net
const TO := 2

var _w := 0
var _h := 0
var _nx := 0
var _nz := 0
var _room := PackedByteArray()      # for each cell the number of its room in its square, 0 where something stands
var _rooms := {}                    # square * 256 + room -> its hops
var _hops := {}                     # hop -> [cell, room, cell on the other side, room there]
var _net := AStar2D.new()
var _due := {}                      # squares in which something came or went


func setup(ground) -> void:
	_w = ground._w
	_h = ground._h
	_nx = ceili(float(_w) / SIDE)
	_nz = ceili(float(_h) / SIDE)
	_room.resize(_w * _h)
	_net.reserve_space(_nx * _nz * 4 + 16)
	for q in _nx * _nz:
		_look(ground, q)
	for q in _nx * _nz:
		_join(ground, q, 0)
		_join(ground, q, 1)
	for r in _rooms:
		for i in _rooms[r].size():
			for k in i:
				_net.connect_points(_rooms[r][i], _rooms[r][k])


## A cell of the ground changed.
func changed(cell: int) -> void:
	_due[cell / _w / SIDE * _nx + cell % _w / SIDE] = true


## From cell to cell, both free and with a way between them: the points of it, the first one is the cell's own middle.
func path(ground, a: Vector2i, b: Vector2i) -> PackedVector2Array:
	var ids := _search(ground, a, b)
	if ids.size() < 4:
		return ground._grid.get_point_path(a, b)
	var out := PackedVector2Array([ground._middle(a.x, a.y)])
	var last: Vector2 = ground._middle(b.x, b.y)
	var at := 0
	while at < ids.size() - 1:
		var next := at + 1
		for k in range(mini(at + AHEAD, ids.size() - 1), at, -1):
			var to: Vector2 = last if ids[k] == TO else _net.get_point_position(ids[k])
			if ground.clear(out[-1], to):
				out.append(to)
				next = 0
				at = k
				break
		if next == 0:
			continue
		var bit: PackedVector2Array = ground._grid.get_point_path(ground._cell(out[-1]), b if ids[next] == TO else ground._cell(_net.get_point_position(ids[next])))
		out.append_array(bit.slice(1))
		at = next
	return out


## About how far that is, without the way itself.
func long(ground, a: Vector2i, b: Vector2i) -> float:
	var ids := _search(ground, a, b)
	var out := 0.0
	if ids.size() < 4:
		var way: PackedVector2Array = ground._grid.get_point_path(a, b)
		for i in range(1, way.size()):
			out += way[i - 1].distance_to(way[i])
		return out
	var at: Vector2 = ground._middle(a.x, a.y)
	for i in range(1, ids.size() - 1):
		var to := _net.get_point_position(ids[i])
		out += at.distance_to(to)
		at = to
	return out + at.distance_to(ground._middle(b.x, b.y))


## The hops of a way, with FROM and TO. Fewer than four: they are in the same room, or side by side.
func _search(ground, a: Vector2i, b: Vector2i) -> PackedInt64Array:
	_catch_up(ground)
	var p := _room_of(a)
	var q := _room_of(b)
	if p == q or not _rooms.has(p) or not _rooms.has(q):
		return PackedInt64Array()
	_net.add_point(FROM, ground._middle(a.x, a.y))
	_net.add_point(TO, ground._middle(b.x, b.y))
	for hop in _rooms[p]:
		_net.connect_points(FROM, hop)
	for hop in _rooms[q]:
		_net.connect_points(TO, hop)
	var ids := _net.get_id_path(FROM, TO)
	_net.remove_point(FROM)
	_net.remove_point(TO)
	return ids


func _room_of(c: Vector2i) -> int:
	return (c.y / SIDE * _nx + c.x / SIDE) * 256 + _room[c.y * _w + c.x]


func _catch_up(ground) -> void:
	if _due.is_empty():
		return
	var all := _due.keys()
	_due = {}
	all.sort()       # whoever loads a save has them in the same order
	var borders := {}
	for q: int in all:
		for side in [[q, 0], [q, 1], [q - 1 if q % _nx > 0 else -1, 0], [q - _nx, 1]]:
			if side[0] >= 0:
				borders[side] = true
	for side in borders:
		_part(side[0], side[1])
	for q: int in all:
		_look(ground, q)
	var touched := {}
	for side in borders:
		for hop in _join(ground, side[0], side[1]):
			touched[hop] = true
	for hop in touched:
		for r in [_hops[hop][1], _hops[hop][3]]:
			for other in _rooms[r]:
				if other != hop:
					_net.connect_points(hop, other)


## Which cells of a square hang together.
func _look(ground, q: int) -> void:
	var x0 := q % _nx * SIDE
	var z0 := q / _nx * SIDE
	var x1 := mini(x0 + SIDE, _w)
	var z1 := mini(z0 + SIDE, _h)
	var full: PackedByteArray = ground._full
	var all_free := true
	for z in range(z0, z1):
		all_free = all_free and full.slice(z * _w + x0, z * _w + x1).count(0) == x1 - x0
	for z in range(z0, z1):
		for x in range(x0, x1):
			_room[z * _w + x] = 1 if all_free else 0
	if all_free:
		return
	var n := 0
	for z in range(z0, z1):
		for x in range(x0, x1):
			var c := z * _w + x
			if full[c] or _room[c]:
				continue
			n += 1
			_room[c] = n
			var todo := PackedInt32Array([c])
			while not todo.is_empty():
				var o := todo[-1]
				todo.resize(todo.size() - 1)
				var ox := o % _w
				var oz := o / _w
				if ox > x0 and full[o - 1] == 0 and _room[o - 1] == 0:
					_room[o - 1] = n
					todo.append(o - 1)
				if ox < x1 - 1 and full[o + 1] == 0 and _room[o + 1] == 0:
					_room[o + 1] = n
					todo.append(o + 1)
				if oz > z0 and full[o - _w] == 0 and _room[o - _w] == 0:
					_room[o - _w] = n
					todo.append(o - _w)
				if oz < z1 - 1 and full[o + _w] == 0 and _room[o + _w] == 0:
					_room[o + _w] = n
					todo.append(o + _w)


## Hops over the border to the next square, to the right (`way` 0) or below (1). Gives those it made.
func _join(ground, q: int, way: int) -> Array:
	var x := q % _nx
	var z := q / _nx
	if x == _nx - 1 and way == 0 or z == _nz - 1 and way == 1:
		return []
	var first := (z * SIDE * _w + (x + 1) * SIDE - 1) if way == 0 else ((z + 1) * SIDE - 1) * _w + x * SIDE
	var on := _w if way == 0 else 1
	var over := 1 if way == 0 else _w
	var many := mini(SIDE, _h - z * SIDE) if way == 0 else mini(SIDE, _w - x * SIDE)
	var next := q + (1 if way == 0 else _nx)
	var out := []
	var begins := -1
	for k in many + 1:
		var c := first + k * on
		var same: bool = k < many and _room[c] > 0 and _room[c + over] > 0
		if begins >= 0 and (not same or k - begins >= STRETCH or _room[c] != _room[c - on] or _room[c + over] != _room[c - on + over]):
			var middle := first + (begins + k - 1) / 2 * on
			var hop := ((q * 2 + way) * SIDE + begins) + 16
			_hops[hop] = [middle, q * 256 + _room[middle], middle + over, next * 256 + _room[middle + over]]
			_net.add_point(hop, ground._middle(middle % _w, middle / _w))
			for r in [_hops[hop][1], _hops[hop][3]]:
				_rooms.get_or_add(r, []).append(hop)
			out.append(hop)
			begins = -1
		if same and begins < 0:
			begins = k
	return out


func _part(q: int, way: int) -> void:
	for begins in SIDE:
		var hop := ((q * 2 + way) * SIDE + begins) + 16
		if _hops.has(hop):
			for r in [_hops[hop][1], _hops[hop][3]]:
				_rooms[r].erase(hop)
				if _rooms[r].is_empty():
					_rooms.erase(r)
			_hops.erase(hop)
			_net.remove_point(hop)

