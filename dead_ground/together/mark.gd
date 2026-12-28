extends RefCounted
## By what a match knows a player again (docs/TOGETHER.md). Each player's own computer makes it: a secret that never leaves it,
## mixed with the number of the match. So the same player has the same mark in the same match, another one in every other match,
## and nobody can tell from it who that is.

const WHERE := "user://dead_ground/mark"


## For the host, once for each new match. It goes to everybody who joins, and into the save.
static func new_match() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


## For each player, on their own computer. "" if `match_id` is none.
static func of(match_id: String, where := WHERE) -> String:
	if match_id.length() != 32 or not match_id.is_valid_hex_number():
		return ""
	return (_secret(where) + ":" + match_id).sha256_text().left(32)


static func _secret(where: String) -> String:
	var text := FileAccess.get_file_as_string(where) if FileAccess.file_exists(where) else ""
	if text.length() == 64 and text.is_valid_hex_number():
		return text
	text = Crypto.new().generate_random_bytes(32).hex_encode()
	DirAccess.make_dir_recursive_absolute(where.get_base_dir())
	var f := FileAccess.open(where, FileAccess.WRITE)
	if f == null:
		push_error("Dead Ground can't keep its mark: whoever comes back to a match gets a new person")
		return text
	f.store_string(text)
	return text
