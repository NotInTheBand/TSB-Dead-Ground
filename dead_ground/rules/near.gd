extends RefCounted
## Who is near a place, without asking everybody: a net of squares with whoever stands in each. For hundreds of them.

var wide := 4.0              # metres of a square
var _in := {}


func fill(list: Array, metres: float) -> void:
	wide = metres
	_in = {}
	for e in list:
		var at: Vector2 = e.at
		var c := Vector2i((at / metres).floor())
		var some = _in.get(c)
		if some == null:
			_in[c] = [e]
		else:
			some.append(e)


func is_empty() -> bool:
	return _in.is_empty()


## Everybody within `far`, and some a little farther away.
func around(at: Vector2, far: float) -> Array:
	var a := Vector2i(((at - Vector2(far, far)) / wide).floor())
	var b := Vector2i(((at + Vector2(far, far)) / wide).floor())
	if a == b:
		return _in.get(a, [])
	var out := []
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			var some = _in.get(Vector2i(x, z))
			if some != null:
				out.append_array(some)
	return out
