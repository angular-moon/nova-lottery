extends SceneTree

# Offline texture packing only. No resampling, color adjustment or white-keying.
# The shader handles the white background and the UI samples the face UVs.
const Cast=preload("res://scripts/fanren.gd")

func _initialize():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):
		printerr("Pass the source directory after --")
		quit(1)
		return
	for first in range(0,Cast.ROLES.size(),4):
		var atlas:=Image.create_empty(Cast.CELL.x*2,Cast.CELL.y*2,false,Image.FORMAT_RGB8)
		atlas.fill(Color.WHITE)
		var file:=""
		for i in range(first,mini(first+4,Cast.ROLES.size())):
			if Cast.STANDALONE.has(i):
				continue
			file=Cast.path(i)
			var entry:Array=Cast.ROLES[i]
			var source:=Image.load_from_file(args[0].path_join(entry[2]))
			var cell:=Rect2i(entry[3])
			if not source or not Rect2i(Vector2i.ZERO,source.get_size()).encloses(cell) or not cell.encloses(Rect2i(entry[4])) or cell.size.x>Cast.CELL.x-8 or cell.size.y>Cast.CELL.y-8:
				printerr("Invalid portrait region ",entry)
				quit(1)
				return
			source.convert(Image.FORMAT_RGB8)
			atlas.blit_rect(source,cell,Cast.origin(i))
		if file.is_empty():
			continue
		if atlas.save_png(file)!=OK:
			printerr("Failed to pack ",file)
			quit(1)
			return
		print(file)
	quit()
