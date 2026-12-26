extends RefCounted

# A save is published by moving a complete, non-empty directory to a unique
# revision slot. On local NTFS, a rename cannot replace a non-empty directory.
# Keep the small checksum receipts so a delayed writer cannot reuse a slot.
const FORMAT := 1
const MAX_BYTES := 16 * 1024 * 1024
const CONFLICT := "活动已在其他窗口更新，请重新载入后继续"
const FILE := "event.bin"
const BACKUP := "backup.bin"
const RECEIPT := "sha256.txt"
const SUPERSEDED := "superseded.sha256.txt"
var _root: String

func _init(directory: String = "user://events"):
	_root = ProjectSettings.globalize_path(directory).simplify_path()

func folder() -> String:
	return _root

func _id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

func _valid_key(key: String) -> bool:
	if key.length() != 32:
		return false
	for ch in key:
		if not ch in "0123456789abcdef":
			return false
	return true

func _home(key: String) -> String:
	return _root.path_join(key + ".nova")

func _slot(home: String, revision: int) -> String:
	return home.path_join("%010d" % revision)

func _failure(message: String) -> Dictionary:
	return {"event": {}, "issue": message}

func _digest(bytes: PackedByteArray) -> String:
	var hash_ctx := HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA256)
	hash_ctx.update(bytes)
	return hash_ctx.finish().hex_encode()

func _read(path: String, limit: int) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() <= 0 or file.get_length() > limit:
		return PackedByteArray()
	return file.get_buffer(file.get_length())

func _write(path: String, payload: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_buffer(payload)
	file.flush()
	var status := file.get_error()
	file.close()
	return written and status == OK and _read(path, payload.size()) == payload

func _snapshot(key: String) -> Dictionary:
	if not _valid_key(key):
		return _failure("活动编号无效")
	return _read_snapshot(key, _home(key))

func _read_snapshot(key: String, home: String) -> Dictionary:
	var directory := DirAccess.open(home)
	if directory == null:
		return _failure("活动存档不存在或无法访问")
	directory.include_hidden = true
	var versions := directory.get_directories()
	var rev := versions.size()
	if rev == 0 or versions[-1] != "%010d" % rev or directory.is_link(versions[-1]):
		return _failure("活动存档版本不完整，请核对原始备份")
	var slot := _slot(home, rev)
	if FileAccess.file_exists(slot.path_join(SUPERSEDED)):
		return _failure("此存档已有更新版本，请重新载入并核对最新存档")
	var bytes := _read(slot.path_join(FILE), MAX_BYTES)
	var receipt := _read(slot.path_join(RECEIPT), 64)
	if bytes.is_empty() or _digest(bytes).to_ascii_buffer() != receipt:
		var copy := _read(slot.path_join(BACKUP), MAX_BYTES)
		if not copy.is_empty() and _digest(copy).to_ascii_buffer() == receipt:
			return _failure("第 %d 版损坏，请核对同版 backup.bin 副本" % rev)
		return _failure("第 %d 版校验失败，已暂停抽奖，请核对原始备份" % rev)
	# No object decoding or executable resources from disk.
	var decoded: Variant = bytes_to_var(bytes)
	if not decoded is Dictionary or not decoded.get("format") is int or decoded.format != FORMAT:
		return _failure("无法识别存档格式，请检查程序版本")
	if not decoded.get("event") is Dictionary or not decoded.get("stamp") is int:
		return _failure("存档内容不完整，请核对原始备份")
	var event: Dictionary = decoded.event
	if not event.get("key") is String or event.key != key or not event.get("revision") is int or event.revision != rev:
		return _failure("活动信息与存档版本不符，请核对原始备份")
	if not event.get("title") is String or not event.get("updated") is String:
		return _failure("活动名称或更新时间无效")
	return {"issue": "", "event": event, "stamp": decoded.stamp}

func load_event(key: String) -> Dictionary:
	var result := _snapshot(key)
	result.erase("stamp")
	return result

func list_events() -> Array:
	var summaries := []
	var directory := DirAccess.open(_root)
	if directory == null:
		if DirAccess.dir_exists_absolute(_root) or FileAccess.file_exists(_root):
			summaries.append({"key": "", "title": "活动目录不可用", "revision": 0, "updated": "", "issue": "请检查活动目录的读写权限"})
		return summaries
	for name in directory.get_directories():
		if not name.ends_with(".nova"):
			continue
		var key := name.trim_suffix(".nova")
		var result := _snapshot(key)
		var event: Dictionary = result.event
		summaries.append({
			"key": key, "title": event.get("title", "异常存档 · " + key.left(8)),
			"revision": event.get("revision", 0), "updated": event.get("updated", ""),
			"can_delete": _valid_key(key) and not directory.is_link(name),
			"issue": result.issue, "stamp": result.get("stamp", 0)
		})
	summaries.sort_custom(func(a, b): return a.stamp > b.stamp)
	for item in summaries:
		item.erase("stamp")
	return summaries

func delete_event(key: String, revision: int) -> String:
	if not _valid_key(key):
		return "活动编号无效"
	var root := DirAccess.open(_root)
	var home := _home(key)
	if root == null or not root.dir_exists(home.get_file()):
		return "活动存档不存在或无法访问"
	if root.is_link(home.get_file()):
		return "无法安全删除，请检查存档目录"
	# Take the archive out of the save path before checking the confirmed
	# version. A concurrent save either published first or can no longer commit.
	var pending := _root.path_join(".deleting-" + key + "-" + _id())
	if DirAccess.rename_absolute(home, pending) != OK:
		return "无法删除，请检查存档是否存在、被占用或缺少权限"
	var issue := _remove_archive(pending, key, revision)
	if issue and DirAccess.rename_absolute(pending, home) != OK:
		return "删除未完成，请打开存档目录检查 " + pending.get_file()
	return issue

func _remove_archive(path: String, key: String, revision: int) -> String:
	var snapshot := _read_snapshot(key, path)
	if snapshot.event.get("revision", 0) != revision:
		return CONFLICT
	# Never recurse into arbitrary directories or delete user-added files.
	var unsafe := "存档中有其他文件或链接，请打开存档目录核对后再删除"
	var failed := "删除未完成，请检查文件占用和写入权限后重试"
	var directory := DirAccess.open(path)
	if directory == null:
		return failed
	directory.include_hidden = true
	if directory.get_files():
		return unsafe
	var targets := PackedStringArray()
	for name in directory.get_directories():
		if name.length() != 10 or name.to_int() < 1 or name != "%010d" % name.to_int() or directory.is_link(name):
			return unsafe
		var slot := path.path_join(name)
		var version := DirAccess.open(slot)
		if version == null:
			return failed
		version.include_hidden = true
		if version.get_directories():
			return unsafe
		for file in version.get_files():
			if file not in [FILE, BACKUP, RECEIPT, SUPERSEDED] or version.is_link(file):
				return unsafe
			targets.append(slot.path_join(file))
		targets.append(slot)
	targets.append(path)
	for target in targets:
		if DirAccess.remove_absolute(target) != OK:
			return failed
	return ""

func _discard_staging(pending: String, slot: String):
	for name in [FILE, BACKUP, RECEIPT]:
		var path := slot.path_join(name)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if slot != pending:
		DirAccess.remove_absolute(slot)
	DirAccess.remove_absolute(pending)

func _publish(pending: String, destination: String) -> Error:
	# A short-lived handle on Windows can block a rename even after the
	# contents have been flushed. Only retry this exact, already drawn round.
	var result := DirAccess.rename_absolute(pending, destination)
	for delay in [8, 20, 45, 85]:
		if result == OK or DirAccess.dir_exists_absolute(destination) or not DirAccess.dir_exists_absolute(pending):
			break
		OS.delay_msec(delay)
		result = DirAccess.rename_absolute(pending, destination)
	return result

func save(event: Dictionary) -> String:
	var key: Variant = event.get("key", "")
	var version: Variant = event.get("revision", 0)
	if not key is String or not version is int or version < 0 or not event.get("title") is String:
		return "活动名称、编号或版本格式不正确"
	var fresh: bool = key.is_empty()
	if fresh != (version == 0):
		return "活动编号与版本不匹配"
	if fresh:
		key = _id()
		if not _valid_key(key):
			return "无法创建活动编号"
	else:
		var current := _snapshot(key)
		if current.issue:
			return current.issue
		if current.event.revision != version:
			return CONFLICT
	if DirAccess.make_dir_recursive_absolute(_root) != OK:
		return "无法创建活动目录，请检查磁盘空间和写入权限"
	var rev: int = version + 1
	var home := _home(key)
	var destination := home if fresh else _slot(home, rev)
	var pending := _root.path_join(".pending-" + _id())
	var slot := _slot(pending, rev) if fresh else pending
	var next := event.duplicate()
	next.key = key
	next.revision = rev
	next.updated = Time.get_datetime_string_from_system(false, true)
	var payload := var_to_bytes({"format": FORMAT, "stamp": int(Time.get_unix_time_from_system() * 1000000.), "event": next})
	if payload.is_empty() or payload.size() > MAX_BYTES:
		return "活动数据过大或无法写入"
	if DirAccess.make_dir_absolute(pending) != OK:
		return "无法创建临时存档，请检查磁盘空间和写入权限"
	if fresh and DirAccess.make_dir_absolute(slot) != OK:
		DirAccess.remove_absolute(pending)
		return "无法创建活动存档"
	var checksum := _digest(payload).to_ascii_buffer()
	for name in [FILE, BACKUP, RECEIPT]:
		if not _write(slot.path_join(name), checksum if name == RECEIPT else payload):
			_discard_staging(pending, slot)
			return "存档写入或回读失败，请检查磁盘空间和写入权限"
	if _publish(pending, destination) != OK:
		_discard_staging(pending, slot)
		return CONFLICT if DirAccess.dir_exists_absolute(destination) else "提交存档失败，请检查活动目录"
	event.key = key
	event.revision = rev
	event.updated = next.updated
	# If the entire newest slot is later lost, its predecessor must not look
	# current. The commit already succeeded even if archival housekeeping fails.
	if rev > 1:
		var previous := _slot(home, rev - 1)
		DirAccess.rename_absolute(previous.path_join(RECEIPT), previous.path_join(SUPERSEDED))
	# Only the latest and preceding revisions retain the full roster and results.
	if rev > 2:
		var expired := _slot(home, rev - 2)
		var parent := DirAccess.open(home)
		if parent != null and not parent.is_link(expired.get_file()):
			for name in [FILE, BACKUP]:
				DirAccess.remove_absolute(expired.path_join(name))
	return ""
