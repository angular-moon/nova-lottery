extends RefCounted

# Publish a complete directory atomically. Each predecessor keeps a write-once
# reservation containing the digest of its successor, even after pruning.
const FORMAT := 2
const MAX_BYTES := 16 * 1024 * 1024
const CONFLICT := "活动已在其他窗口更新，请重新载入后继续"
const FILE := "event.bin"
const BACKUP := "backup.bin"
const RECEIPT := "sha256.txt"
const SUPERSEDED := "superseded.sha256.txt"
const NEXT := "next"
const CLEANUP_PENDING := "活动已移除，仍有文件待清理"
const RETRY_DELETE := -1
const DISCARD_PENDING := -2
const UNSAFE := "存档中有其他文件或链接，请打开存档目录核对后再删除"
var _root: String

func _init(directory: String = "user://events"):
	_root = ProjectSettings.globalize_path(directory).simplify_path()

func folder() -> String:
	return _root

func _id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

func _new_key(_event: Dictionary) -> String:
	return _id()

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
	var root := DirAccess.open(_root)
	if root and root.is_link(_home(key).get_file()):
		return _failure(UNSAFE)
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
	if FileAccess.file_exists(slot.path_join(SUPERSEDED)) or DirAccess.dir_exists_absolute(slot.path_join(NEXT)):
		return _failure("存在更新或未完成的提交，已暂停抽奖，请核对最新存档")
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
	# Older snapshots have no successor reservation. Once migrated, require
	# an exact match with the digest committed outside this revision.
	if rev > 1 and decoded.get("linked", false):
		var previous := _slot(home, rev - 1)
		if directory.is_link(previous.get_file()):
			return _failure(UNSAFE)
		var parent := DirAccess.open(previous)
		if not parent or parent.is_link(NEXT) or _read(previous.path_join(NEXT).path_join(RECEIPT), 64) != receipt:
			return _failure("存档提交记录不完整，已暂停抽奖，请核对最新存档")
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

# The event key identifies every private copy. A unique nonce identifies a
# single failed attempt. Never clean another process's live staging area.
func _staging(name: String) -> Dictionary:
	var parts := name.split("-")
	if parts.size() != 4 or parts[0] != ".pending" or not _valid_key(parts[1]) or not _valid_key(parts[3]):
		return {}
	var pid := parts[2].to_int()
	if pid < 1 or pid > 2147483647 or str(pid) != parts[2]:
		return {}
	return {"key":parts[1], "nonce":parts[3], "pid":pid}

# OS.is_process_running only supports children launched by this process.
# A writer can be an independent instance. Keep its files if we cannot
# establish that the system process list is available and includes us.
func _writer_active(pid: int, scan: Dictionary) -> bool:
	var own := OS.get_process_id()
	if pid == own:
		return true
	if OS.get_name() == "Linux":
		return not DirAccess.dir_exists_absolute("/proc/%d" % own) or DirAccess.dir_exists_absolute("/proc/%d" % pid)
	# Take at most one snapshot per directory scan. Deletion gets a fresh one.
	if not scan.has("pids"):
		scan.pids = _process_ids()
	return not scan.pids.has(own) or scan.pids.has(pid)

func _process_ids() -> Dictionary:
	var output := []
	var windows := OS.get_name() == "Windows"
	if windows:
		var tasklist := OS.get_environment("SystemRoot").path_join("System32/tasklist.exe")
		if not tasklist.is_absolute_path() or OS.execute(tasklist, ["/FO", "CSV", "/NH"], output) != 0:
			return {}
	elif OS.get_name() == "macOS":
		if OS.execute("/bin/ps", ["-ax", "-o", "pid="], output) != 0:
			return {}
	else:
		return {}
	var pids := {}
	for line in "".join(output).strip_edges().split("\n", false):
		var value := line.get_slice('","', 1) if windows else line.strip_edges()
		if not value.is_valid_int():
			return {}
		pids[value.to_int()] = true
	return pids

func _cleanup_row(key: String, action: int, title: String, issue: String) -> Dictionary:
	return {"key":key, "title":title, "revision":action, "updated":"", "stamp":0,
		"issue":issue, "cleanup":true, "can_delete":action < 0}

func list_events() -> Array:
	var summaries := []
	var directory := DirAccess.open(_root)
	if directory == null:
		if DirAccess.dir_exists_absolute(_root) or FileAccess.file_exists(_root):
			summaries.append({"key": "", "title": "活动目录不可用", "revision": 0, "updated": "", "issue": "请检查活动目录的读写权限"})
		return summaries
	directory.include_hidden = true
	var scan := {}
	for name in directory.get_directories():
		if name.begins_with(".pending-") or name.begins_with(".deleting-"):
			var key := name.trim_prefix(".deleting-")
			var stage := _staging(name)
			if directory.is_link(name):
				continue
			if _valid_key(key):
				summaries.append(_cleanup_row(key, RETRY_DELETE, "待清理活动 · " + key.left(8), CLEANUP_PENDING))
			elif stage:
				if not _writer_active(stage.pid, scan):
					summaries.append(_cleanup_row(stage.nonce, DISCARD_PENDING, "未提交副本 · " + stage.key.left(8), "可能包含名单，请核对存档并备份后清理"))
			elif _valid_key(name.trim_prefix(".pending-")) or name.begins_with(".deleting-"):
				# A legacy write or an interrupted delete check has no safe retry.
				summaries.append(_cleanup_row("", 0, "待核对临时存档", "请退出其他窗口，在存档目录中核对 " + name.left(18) + "…"))
			continue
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

func _discard_copy(root: DirAccess, nonce: String) -> String:
	var scan := {}
	for name in root.get_directories():
		var stage := _staging(name)
		if stage and stage.nonce == nonce and not _writer_active(stage.pid, scan):
			var targets := PackedStringArray()
			var issue := _targets(name, targets)
			if issue:
				return issue
			return "" if _remove_all(targets) else "副本未清理完成，请检查文件占用和权限后重试"
	return "副本已清理或仍在使用"

func _staging_targets(root: DirAccess, key: String, targets: PackedStringArray) -> String:
	var scan := {}
	for name in root.get_directories():
		var stage := _staging(name)
		if stage and stage.key == key:
			if _writer_active(stage.pid, scan):
				return "活动仍在写入，请稍后重试"
			var issue := _targets(name, targets)
			if issue:
				return issue
	return ""

func delete_event(key: String, revision: int) -> String:
	if not _valid_key(key):
		return "活动编号无效"
	var root := DirAccess.open(_root)
	if root == null:
		return "活动存档不存在或无法访问"
	root.include_hidden = true
	if revision == DISCARD_PENDING:
		return _discard_copy(root, key)
	var home := _home(key)
	var trash := ".deleting-" + key
	var pending := _root.path_join(trash)
	var targets := PackedStringArray()
	var issue := _staging_targets(root, key, targets)
	if issue:
		return issue
	if revision != RETRY_DELETE:
		if not root.dir_exists(home.get_file()) or root.is_link(home.get_file()) or root.dir_exists(trash) or root.is_link(trash):
			return "无法安全删除，请检查存档目录"
		# Keep an unconfirmed archive off both the live and retry paths. A
		# stale deletion must never be published as a confirmed cleanup task.
		var checking := trash + "-" + _id()
		var held := _root.path_join(checking)
		if _move(home, held) != OK:
			return "无法删除，请检查存档是否存在、被占用或缺少权限"
		if _read_snapshot(key, held).event.get("revision", 0) != revision:
			issue = CONFLICT
		if not issue:
			issue = _targets(checking, PackedStringArray())
		if not issue and _move(held, pending) != OK:
			issue = "无法隔离存档，请检查写入权限"
		if issue:
			if _move(held, home) != OK:
				return "删除未执行，请打开存档目录检查 " + checking
			return issue
	# Once removal starts, even a partially emptied archive stays quarantined.
	issue = _targets(trash, targets)
	if issue:
		return issue if revision == RETRY_DELETE else CLEANUP_PENDING + "，" + issue
	if not _remove_all(targets):
		return CLEANUP_PENDING + "，请检查文件占用和权限后重试"
	return ""

# Enumerate only the archive format. Never recurse through arbitrary paths.
func _targets(name: String, targets: PackedStringArray) -> String:
	var root := DirAccess.open(_root)
	var path := _root.path_join(name)
	if not root or root.is_link(name):
		return UNSAFE
	var directory := DirAccess.open(path)
	if directory == null:
		return "存档不存在或无法访问"
	directory.include_hidden = true
	if directory.get_files():
		return UNSAFE
	for revision in directory.get_directories():
		if revision.length() != 10 or revision.to_int() < 1 or revision != "%010d" % revision.to_int() or directory.is_link(revision):
			return UNSAFE
		var slot := path.path_join(revision)
		var version := DirAccess.open(slot)
		if version == null:
			return UNSAFE
		version.include_hidden = true
		for child in version.get_directories():
			if child != NEXT or version.is_link(child):
				return UNSAFE
			var marker := DirAccess.open(slot.path_join(child))
			if not marker:
				return UNSAFE
			marker.include_hidden = true
			if marker.get_directories():
				return UNSAFE
			for file in marker.get_files():
				if file != RECEIPT or marker.is_link(file):
					return UNSAFE
				targets.append(slot.path_join(child).path_join(file))
			targets.append(slot.path_join(child))
		for file in version.get_files():
			if file not in [FILE, BACKUP, RECEIPT, SUPERSEDED] or version.is_link(file):
				return UNSAFE
			targets.append(slot.path_join(file))
		targets.append(slot)
	targets.append(path)
	return ""

func _remove_all(targets: PackedStringArray) -> bool:
	for target in targets:
		if DirAccess.remove_absolute(target) != OK:
			return false
	return true

func _discard_staging(pending: String):
	var targets := PackedStringArray()
	if not _targets(pending.get_file(), targets):
		_remove_all(targets)

func _publish(pending: String, destination: String) -> Error:
	if destination.ends_with(".nova"):
		return _move(pending, destination)
	# mkdir is an exclusive claim, even if two writers staged the same version.
	# An interruption after claiming but before publishing must fail closed.
	var previous := _slot(destination.get_base_dir(), destination.get_file().to_int() - 1)
	var reservation := previous.path_join(NEXT)
	if DirAccess.make_dir_absolute(reservation) != OK:
		return ERR_ALREADY_EXISTS if DirAccess.dir_exists_absolute(reservation) else ERR_CANT_CREATE
	var digest := _read(pending.path_join(RECEIPT), 64)
	var marker := reservation.path_join(RECEIPT)
	var result := ERR_CANT_CREATE
	if digest.size() == 64 and _write(marker, digest):
		result = _move(pending, destination)
	if result != OK and not DirAccess.dir_exists_absolute(destination):
		# Only this claimant can roll back a known pre-publication failure.
		if FileAccess.file_exists(marker):
			DirAccess.remove_absolute(marker)
		DirAccess.remove_absolute(reservation)
	return result

func _move(pending: String, destination: String) -> Error:
	# A short-lived handle on Windows can block a rename even after the
	# contents have been flushed. Retry only the same move, never the operation
	# that chose the winners or requested deletion.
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
		key = _new_key(event)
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
	var nonce := _id()
	if not _valid_key(nonce):
		return "无法创建临时存档编号"
	var pending := _root.path_join(".pending-%s-%d-%s" % [key, OS.get_process_id(), nonce])
	var slot := _slot(pending, rev)
	var next := event.duplicate()
	next.key = key
	next.revision = rev
	next.updated = Time.get_datetime_string_from_system(false, true)
	var payload := var_to_bytes({"format": FORMAT, "linked": not fresh, "stamp": int(Time.get_unix_time_from_system() * 1000000.), "event": next})
	if payload.is_empty() or payload.size() > MAX_BYTES:
		return "活动数据过大或无法写入"
	if DirAccess.make_dir_absolute(pending) != OK:
		return "无法创建临时存档，请检查磁盘空间和写入权限"
	if DirAccess.make_dir_absolute(slot) != OK:
		DirAccess.remove_absolute(pending)
		return "无法创建活动存档"
	var checksum := _digest(payload).to_ascii_buffer()
	for name in [FILE, BACKUP, RECEIPT]:
		if not _write(slot.path_join(name), checksum if name == RECEIPT else payload):
			_discard_staging(pending)
			return "存档写入或回读失败，请检查磁盘空间和写入权限"
	var result := _publish(pending if fresh else slot, destination)
	if result != OK:
		_discard_staging(pending)
		if result == ERR_ALREADY_EXISTS or DirAccess.dir_exists_absolute(destination):
			return CONFLICT
		return "提交存档失败，已暂停抽奖，请核对最新存档后重新载入"
	if not fresh:
		DirAccess.remove_absolute(pending)
	event.key = key
	event.revision = rev
	event.updated = next.updated
	# Only the latest and preceding revisions retain the full roster and results.
	if rev > 2:
		var expired := _slot(home, rev - 2)
		var parent := DirAccess.open(home)
		if parent != null and not parent.is_link(expired.get_file()):
			for name in [FILE, BACKUP]:
				DirAccess.remove_absolute(expired.path_join(name))
	return ""
