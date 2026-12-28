extends SceneTree
## Prints the licences of the engine and all that is inside of it, for the download.


func _initialize() -> void:
	print("=== GODOT ENGINE ===\n\n", Engine.get_license_text(), "\n\n=== INSIDE OF GODOT ENGINE ===\n")
	for c in Engine.get_copyright_info():
		print(c.name)
		for p in c.parts:
			print("    (c) ", "\n    (c) ".join(p.copyright), "\n    Licence: ", p.license)
	var all := Engine.get_license_info()
	for n in all:
		print("\n--- ", n, " ---\n\n", all[n])
	quit()
