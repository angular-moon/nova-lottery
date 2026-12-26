extends RefCounted

# The local sound profile is independent of the immutable draw records.
const BUNDLED := ["res://audio/standby.ogg", "res://audio/drawing.ogg", "res://audio/victory.ogg"]
const TITLES := ["星际漫游", "超光速引擎", "荣耀时刻"]
const FORMATS := ["mp3", "ogg", "wav"]
const MAX_BYTES := 64 * 1024 * 1024
const INVALID := "音乐文件无法播放，请选择有效的 MP3、OGG Vorbis 或 WAV 文件"
const WRITE_ERROR := "无法保存音乐设置，请检查磁盘空间和目录写入权限"
const SETTINGS := "settings.json"
var issue := ""
var _root: String
var _names := {}
var _streams := {}

func _init(directory: String = "user://music"):
	_root = ProjectSettings.globalize_path(directory).simplify_path()

func defaults() -> Dictionary:
	return {"enabled":true, "sfx_enabled":true, "auto_switch":true, "duck":true, "fade":true,
		"music_volume":35, "sfx_volume":80, "tracks":["@default", "@default", "@default"]}

func track_name(index: int, path: String) -> String:
	if path == "@default":
		return TITLES[index]
	if not path:
		return "未设置"
	return _names.get(path, path.get_file())

func _read(path: String, limit: int) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	var size := file.get_length() if file else 0
	if size > 0 and size <= limit:
		var data := file.get_buffer(size)
		if data.size() == size:
			return data
	return PackedByteArray()

func _decode(data: PackedByteArray, ext: String) -> AudioStream:
	if data.size() < 32:
		return null
	var stream: AudioStream
	match ext:
		"ogg":
			if data.slice(0, 4) == "OggS".to_ascii_buffer():
				stream = AudioStreamOggVorbis.load_from_buffer(data)
		"mp3":
			if data.slice(0, 3) == "ID3".to_ascii_buffer() or (data[0] == 255 and (data[1] & 224) == 224):
				stream = AudioStreamMP3.load_from_buffer(data)
		"wav":
			if data.slice(0, 4) == "RIFF".to_ascii_buffer() and data.slice(8, 12) == "WAVE".to_ascii_buffer():
				stream = AudioStreamWAV.load_from_buffer(data)
	if not stream or not is_finite(stream.get_length()) or stream.get_length() <= 0.:
		return null
	if stream is AudioStreamWAV:
		stream.loop_begin = 0
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	else:
		stream.loop = true
	return stream

func stream_for(index: int, path: String) -> AudioStream:
	if path == "@default":
		var resource: String = BUNDLED[index]
		if not ResourceLoader.exists(resource):
			return null
		var song := load(resource) as AudioStreamOggVorbis
		if song:
			song.loop = true
		return song
	if not path or path.get_extension().to_lower() not in FORMATS:
		return null
	if _streams.has(path):
		return _streams[path]
	return _decode(_read(path, MAX_BYTES), path.get_extension().to_lower())

func check_file(path: String) -> String:
	if path.get_extension().to_lower() not in FORMATS:
		return INVALID
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return "无法读取音乐文件，请检查文件位置和权限"
	if file.get_length() > MAX_BYTES:
		return "单首音乐不能超过 64 MB"
	return "" if stream_for(0, path) else INVALID

func _options(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not raw.get("tracks") is Array or raw.tracks.size() != 3:
		return {}
	var result := defaults()
	# Older profiles only had an effects volume.
	if not raw.get("sfx_enabled", true) is bool:
		return {}
	result.sfx_enabled = raw.get("sfx_enabled", true)
	for key in ["enabled", "auto_switch", "duck", "fade"]:
		if not raw.get(key) is bool:
			return {}
		result[key] = raw[key]
	for key in ["music_volume", "sfx_volume"]:
		var value: Variant = raw.get(key)
		if not (value is float or value is int) or not (value >= 0 and value <= 100):
			return {}
		result[key] = roundi(value)
	return result

func _digest(bytes: PackedByteArray) -> String:
	var hash_ctx := HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA256)
	hash_ctx.update(bytes)
	return hash_ctx.finish().hex_encode()

static func _content_file(file: String) -> bool:
	return file.length() == 68 and file.get_extension() in FORMATS and file.get_basename().is_valid_hex_number()

# Only a content ID and a display name are persisted. Never open a path from JSON.
func _restore(track: Variant) -> String:
	if not track is Dictionary or not track.get("file") is String or not track.get("name") is String:
		return ""
	var file: String = track.file
	if not _content_file(file):
		return ""
	if not track.name.is_valid_filename():
		return ""
	var path := _root.path_join(file)
	if not _streams.has(path):
		var data := _read(path, MAX_BYTES)
		if not data or _digest(data) != file.get_basename():
			return ""
		var song := _decode(data, file.get_extension())
		if not song:
			return ""
		_streams[path] = song
		_names[path] = track.name
	return path

func load_settings() -> Dictionary:
	issue = ""
	_streams.clear()
	_names.clear()
	var config := _root.path_join(SETTINGS)
	if not FileAccess.file_exists(config):
		return defaults()
	var raw: Variant = JSON.parse_string(_read(config, 16384).get_string_from_utf8())
	var result := _options(raw)
	if not result:
		issue = "音乐设置无法读取，已使用默认设置"
		return defaults()
	for i in 3:
		var track: Variant = raw.tracks[i]
		if track is String and track in ["", "@default"]:
			result.tracks[i] = track
			continue
		var path := _restore(track)
		if path:
			result.tracks[i] = path
		else:
			issue = "部分音乐损坏或丢失，已改用对应的内置音乐"
	return result

func _write(path: String, data: PackedByteArray) -> bool:
	var temp := path + ".%d-%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return false
	var ok := file.store_buffer(data)
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	if ok and DirAccess.rename_absolute(temp, path) == OK:
		return true
	DirAccess.remove_absolute(temp)
	return false

func save_settings(draft: Dictionary) -> String:
	var profile := _options(draft)
	if not profile:
		return "请检查音乐和音量设置"
	if DirAccess.make_dir_recursive_absolute(_root) != OK:
		return WRITE_ERROR
	# Serialize publication and pruning across processes sharing this profile.
	var lock := _root.path_join(".saving")
	if DirAccess.make_dir_absolute(lock) != OK:
		return "无法锁定音乐设置。请检查权限或稍后重试。若上次异常退出，请关闭所有 NOVA 窗口后移除 music 下的空目录 .saving"
	var created := []
	var result := _save_locked(draft, profile, created)
	if result:
		_remove_copies(created)
	DirAccess.remove_absolute(lock)
	return result

# Only remove verified copies from a previously published profile or this
# transaction. A directory scan could accidentally remove unrelated originals.
func _remove_copies(files: Array):
	var folder := DirAccess.open(_root)
	if not folder:
		return
	for file: String in files:
		if not _content_file(file) or folder.is_link(file):
			continue
		var path := _root.path_join(file)
		if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == file.get_basename():
			if folder.remove(file) != OK:
				push_warning("未能清理未使用的音乐副本")

func _save_locked(draft: Dictionary, profile: Dictionary, created: Array) -> String:
	var config := _root.path_join(SETTINGS)
	var folder := DirAccess.open(_root)
	if not folder or folder.is_link(SETTINGS):
		return WRITE_ERROR
	var obsolete := {}
	if FileAccess.file_exists(config):
		var old: Variant = JSON.parse_string(_read(config, 16384).get_string_from_utf8())
		if _options(old):
			for track in old.tracks:
				if track is Dictionary and track.get("file") is String:
					obsolete[track.file] = true
	var sources := {}
	for i in 3:
		if not draft.tracks[i] is String:
			return INVALID
		var path: String = draft.tracks[i]
		if path in ["", "@default"]:
			profile.tracks[i] = path
			continue
		var ext := path.get_extension().to_lower()
		var title := track_name(i, path)
		if ext not in FORMATS or not title.is_valid_filename():
			return INVALID
		var file := path.get_file()
		if _streams.has(path):
			if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != file.get_basename():
				return "本机音乐文件已损坏或丢失，请重新选择音乐"
		else:
			var data := _read(path, MAX_BYTES)
			if not _decode(data, ext):
				return INVALID
			file = _digest(data) + "." + ext
			sources[file] = path
		if folder.is_link(file):
			return WRITE_ERROR
		obsolete.erase(file)
		profile.tracks[i] = {"file":file, "name":title}
	# Re-read one validated track at a time, checking for changes since validation.
	for file: String in sources:
		var target := _root.path_join(file)
		var exists := FileAccess.file_exists(target)
		if exists and FileAccess.get_sha256(target) == file.get_basename():
			continue
		var data := _read(sources[file], MAX_BYTES)
		if not data or _digest(data) != file.get_basename() or not _write(target, data):
			return WRITE_ERROR
		if not exists:
			created.append(file)
	var encoded := JSON.stringify(profile).to_utf8_buffer()
	if encoded.size() > 16384 or not _write(config, encoded):
		return WRITE_ERROR
	_remove_copies(obsolete.keys())
	return ""
