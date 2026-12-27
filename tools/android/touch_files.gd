extends RefCounted

# Android document providers return content:// URIs which may have neither a
# file name nor a suffix. Decode a bounded private copy using NOVA's ordinary
# validators. Never treat a URI as a directory, or rename provider files.
const Files=preload("res://scripts/event_files.gd")
const Brand=preload("res://scripts/branding.gd")
const Library=preload("res://scripts/music_library.gd")
const Rosters=preload("res://scripts/roster_library.gd")
var _cache:String

func _init(cache:=OS.get_cache_dir()):
	_cache=cache

func _path(extension:String) -> String:
	return _cache.path_join("nova-%d-%d."%[OS.get_process_id(),Time.get_ticks_usec()]+extension)

static func _format(kind:String,data:PackedByteArray) -> String:
	match kind:
		"logo":
			if data.slice(0,4)==PackedByteArray([137,80,78,71]):
				return "png"
			if data.slice(0,2)==PackedByteArray([255,216]):
				return "jpg"
			if data.slice(8,12)=="WEBP".to_ascii_buffer():
				return "webp"
		"track":
			if data.slice(0,4)=="OggS".to_ascii_buffer():
				return "ogg"
			if data.slice(8,12)=="WAVE".to_ascii_buffer():
				return "wav"
			if data.slice(0,3)=="ID3".to_ascii_buffer() or (data.size()>=2 and data[0]==255 and (data[1]&224)==224):
				return "mp3"
	return ""

func read_document(uri:String,kind:String,brand:Dictionary,music,index:int) -> Dictionary:
	var file:=FileAccess.open(uri,FileAccess.READ)
	if not file:
		return {"issue":"无法读取所选文件，请将文件保存到本机再试"}
	var limit:int=Library.MAX_BYTES if kind=="track" else Files.MAX_BYTES
	if kind=="library_import":
		limit=Rosters.TRANSFER_LIMIT
	var size:=file.get_length()
	if size<=0 or size>limit:
		return {"issue":"请选择非空文件，大小不超过 %d MB"%(limit/1024/1024)}
	# Let the library identify files with opaque provider IDs by their contents.
	if kind=="library_import":
		var data:=file.get_buffer(size)
		file.close()
		if data.size()!=size:
			return {"issue":"文件读取不完整，请重试"}
		return {"issue":"","bytes":data}
	# Keep only one block in memory while copying. The audio library will
	# read and validate the complete track when saving its private copy.
	var bytes:=file.get_buffer(mini(size,12))
	if bytes.size()!=mini(size,12):
		return {"issue":"文件读取不完整，请重试"}
	var ext:=_format(kind,bytes)
	if not ext:
		return {"issue":"请选择 PNG、JPG 或 WebP 图标" if kind=="logo" else Library.INVALID}
	var path:=_path(ext)
	var out:=FileAccess.open(path,FileAccess.WRITE)
	if not out:
		return {"issue":"无法创建临时文件，请检查手机空间"}
	var ok:=out.store_buffer(bytes)
	var remaining:=size-bytes.size()
	while ok and remaining>0:
		var amount:=mini(remaining,256*1024)
		bytes=file.get_buffer(amount)
		ok=bytes.size()==amount and out.store_buffer(bytes)
		remaining-=amount
	file.close()
	out.flush()
	ok=ok and out.get_error()==OK
	out.close()
	var result:={"issue":"文件复制失败，请确认文件可读并检查手机空间"}
	if ok:
		match kind:
			"logo": result.issue=Brand.import_logo(path,brand)
			"track":
				var profile:Dictionary=music.settings.duplicate(true)
				profile.tracks[index]=path
				result.issue=music.save_settings(profile)
	DirAccess.remove_absolute(path)
	return result

func export_csv(uri:String,event:Dictionary,role_theme:=Files.Portraits.NOVA) -> String:
	var path:=_path("csv")
	var issue:=Files.write_template(path,role_theme) if event.is_empty() else Files.write_results(path,event)
	if issue:
		return issue
	var data:=FileAccess.get_file_as_bytes(path)
	DirAccess.remove_absolute(path)
	return write_document(uri,data)

func write_document(uri:String,data:PackedByteArray) -> String:
	if data.is_empty():
		return "生成文件失败，请检查手机空间"
	var target:=FileAccess.open(uri,FileAccess.WRITE)
	if not target:
		return "无法写入所选位置，请换一个文件夹"
	var ok:=target.store_buffer(data)
	target.flush()
	ok=ok and target.get_error()==OK
	target.close()
	return "" if ok else "写入失败，请检查可用空间并重试"

static func paste(text:String,existing:=[],role_theme:=Files.Portraits.NOVA) -> Dictionary:
	return Files.paste_roster(text,existing,role_theme)
