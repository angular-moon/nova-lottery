extends SceneTree

# Use the engine's ZIP writer so packaging needs no shell or extra dependencies.
func _initialize():
	var args := OS.get_cmdline_user_args()
	var folder := args[0].replace("\\", "/")
	var archive := ZIPPacker.new()
	if archive.open(folder + ".zip") != OK:
		quit(1)
		return
	for name in args.slice(2):
		var file := FileAccess.open(folder.path_join(name), FileAccess.READ)
		# Explicit Unix modes survive cross-export from Windows (0755 / 0644).
		var mode := 493 if name == args[1] or name.ends_with(".dylib") else 420
		if not file or archive.start_file(folder.get_file().path_join(name), mode) != OK:
			quit(1)
			return
		while file.get_position() < file.get_length():
			var chunk := file.get_buffer(mini(1024 * 1024, file.get_length() - file.get_position()))
			if chunk.is_empty() or archive.write_file(chunk) != OK:
				quit(1)
				return
		if archive.close_file() != OK:
			quit(1)
			return
	quit(0 if archive.close() == OK and unpack(folder, args.slice(2)) else 1)

# Extract only the known staging manifest to a fresh sibling directory.
func unpack(folder: String, entries: PackedStringArray) -> bool:
	var archive := ZIPReader.new()
	if archive.open(folder + ".zip") != OK:
		return false
	var root := folder.get_base_dir().path_join("unpacked")
	for name in entries:
		var entry := folder.get_file().path_join(name)
		var path := root.path_join(entry)
		if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
			return false
		var file := FileAccess.open(path, FileAccess.WRITE)
		if not file or not file.store_buffer(archive.read_file(entry)):
			return false
		file.close()
		if FileAccess.get_sha256(path) != FileAccess.get_sha256(folder.path_join(name)):
			return false
	archive.close()
	return true
