extends RefCounted
## What the rules remember, as one line of text and back, exact to the last digit: numbers in JSON come back a hair different,
## and whole numbers as fractions. Nothing in such a text is trusted: no objects, a limit on its size, and every rule looks
## through its own part before it takes it (`fits`).

const MOST := 8_000_000  ## bytes that a save may have once unpacked
const HEAD := "DG1:"


func to_text(data: Dictionary) -> String:
	var bytes := var_to_bytes(data)
	return HEAD + str(bytes.size()) + ":" + Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_DEFLATE))


## The data, or null if the text isn't one of ours.
func from_text(text: String) -> Variant:
	var parts := text.split(":")
	if parts.size() != 3 or parts[0] + ":" != HEAD or not parts[1].is_valid_int() or text.length() > MOST * 2:
		return null
	var size := int(parts[1])
	if size < 8 or size > MOST:
		return null
	var packed := Marshalls.base64_to_raw(parts[2])
	if packed.is_empty():
		return null
	var bytes := packed.decompress(size, FileAccess.COMPRESSION_DEFLATE)
	if bytes.size() != size:
		return null
	var data: Variant = bytes_to_var(bytes)
	return data if data is Dictionary and is_plain(data) else null


## Only numbers, texts, points, lists and dictionaries, not too deep.
func is_plain(value: Variant, depth := 0) -> bool:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_VECTOR2:
			return true
		TYPE_ARRAY:
			return depth < 12 and value.all(func(x): return is_plain(x, depth + 1))
		TYPE_DICTIONARY:
			return depth < 12 and value.keys().all(func(x): return is_plain(x, 12)) and value.values().all(func(x): return is_plain(x, depth + 1))
	return false
