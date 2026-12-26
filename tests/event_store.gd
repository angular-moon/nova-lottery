extends SceneTree

const Store = preload("res://scripts/event_store.gd")
const Paths = preload("res://tests/paths.gd")

# Force both OS processes to stage the same revision before either publishes.
class Racer extends Store:
	var side: String

	func _publish(pending: String, destination: String) -> Error:
		var other := "b" if side == "a" else "a"
		var ready := FileAccess.open(folder().path_join(side + ".ready"), FileAccess.WRITE)
		ready.close()
		var start := Time.get_ticks_msec()
		while not FileAccess.file_exists(folder().path_join(other + ".ready")):
			if Time.get_ticks_msec() - start > 10000:
				return ERR_TIMEOUT
			OS.delay_msec(8)
		return super._publish(pending, destination)

class FullDisk extends Store:
	func _write(path: String, bytes: PackedByteArray) -> bool:
		if path.ends_with(BACKUP):
			return false
		return super._write(path, bytes)

class FailMarker extends Store:
	func _write(path: String, bytes: PackedByteArray) -> bool:
		return path.get_base_dir().get_file() != NEXT and super._write(path, bytes)

class InterruptedDelete extends Store:
	var fail_at := 0
	var count := 0

	func _remove_all(targets: PackedStringArray) -> bool:
		count = targets.size()
		for i in targets.size():
			if i == fail_at or DirAccess.remove_absolute(targets[i]) != OK:
				return false
		return true

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() == 4 and args[0] == "--store-racer":
		_race_child(args[1], args[2], args[3])
		return
	var token := Crypto.new().generate_random_bytes(12).hex_encode()
	var root_dir := ProjectSettings.globalize_path(Paths.temp("store-test", token))
	assert(not DirAccess.dir_exists_absolute(root_dir))
	var ok := _test(root_dir, token) and _commit_faults(root_dir) and _deletion_faults(root_dir) and _staging_faults(root_dir)
	Paths.cleanup(root_dir)
	if ok:
		print("NOVA_TEST_DONE event_store")
	quit(0 if ok else 1)

func _race_child(token: String, key: String, side: String):
	assert(token.length() == 24 and token.is_valid_hex_number(false))
	assert(side in ["a", "b"])
	var store := Racer.new(Paths.temp("store-test", token))
	store.side = side
	# The parent owns this staging area, but is not a child of this process.
	assert(store.delete_event(key, Store.DISCARD_PENDING))
	var event: Dictionary = store.load_event(key).event
	assert(event.revision == 3)
	event.title = side
	var result := store.save(event)
	var output := FileAccess.open(store.folder().path_join(side + ".done"), FileAccess.WRITE)
	output.store_string("OK" if result.is_empty() else result)
	output.close()
	quit()

func _race(root_dir: String, token: String, key: String) -> bool:
	var parent_copy := root_dir.path_join(".pending-%s-%d-%s" % [key, OS.get_process_id(), key])
	assert(DirAccess.make_dir_absolute(parent_copy) == OK)
	var processes := []
	for side in ["a", "b"]:
		var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", root_dir.path_join(side + ".log"), "--script", "tests/event_store.gd",
			"--", "--store-racer", token, key, side])
		var pid := OS.create_process(OS.get_executable_path(), args)
		assert(pid > 0)
		processes.append(pid)
	var start := Time.get_ticks_msec()
	for pid in processes:
		while OS.is_process_running(pid) and Time.get_ticks_msec() - start < 17000:
			OS.delay_msec(15)
	assert(DirAccess.remove_absolute(parent_copy) == OK, "A child removed its live parent's staging area")
	var winners := []
	for side in ["a", "b"]:
		var value := FileAccess.get_file_as_string(root_dir.path_join(side + ".done"))
		assert(value in ["OK", Store.CONFLICT])
		if value == "OK":
			winners.append(side)
	assert(winners.size() == 1)
	var persisted: Dictionary = Store.new(root_dir).load_event(key).event
	assert(persisted.revision == 4 and persisted.title == winners[0])
	print("PASS live parent protected, two separate processes, one committed revision")
	return true

func _test(path: String, token: String) -> bool:
	var store := Store.new(path)
	assert(store.list_events().is_empty())
	assert(store.load_event("../../invalid").issue)
	assert(store.save({"title":"测试", "revision":1}))
	var people := []
	for n in 1024:
		people.append({"code": "%05d" % n, "title": "测试员工 %d" % n, "actor": n % 48})
	var event := {"title": "测试年会", "people": people, "records": [], "enabled": true, "large": 9007199254740993}
	assert(store.save(event).is_empty())
	assert(event.revision == 1 and event.updated and event.key)
	var stale: Dictionary = Store.new(path).load_event(event.key).event
	assert(stale == event and stale.large is int and stale.enabled is bool)
	assert(stale.people[39].actor is int and stale.people[39].code == "00039")
	var second := {"title": "另一场活动"}
	assert(store.save(second).is_empty())
	for id in 1024:
		event.records.append({"id": id, "rank": id % 4, "at": "2026-12-21 12:00:00"})
	assert(store.save(event).is_empty())
	assert(store.save(stale) == Store.CONFLICT and stale.revision == 1)
	assert(store.save(event).is_empty())
	var newest: Dictionary = store.list_events()[0]
	assert(newest.key == event.key and newest.revision == 3 and newest.issue.is_empty())
	assert(Store.new(path).load_event(event.key).event == event)
	var home: String = path.path_join(event.key + ".nova")
	assert(not FileAccess.file_exists(home.path_join("0000000001/event.bin")))
	assert(FileAccess.file_exists(home.path_join("0000000002/event.bin")))
	var crash := path.path_join(".pending-abandoned")
	assert(DirAccess.make_dir_absolute(crash) == OK)
	assert(store.list_events().size() == 2)
	var modified: Dictionary = event.duplicate()
	modified.title = "未保存"
	assert(FullDisk.new(path).save(modified))
	assert(modified.revision == 3 and store.load_event(event.key).event == event)
	print("PASS restart, integer precision, 1024 people, stale saves, incomplete staging and write failures")
	assert(_race(path, token, event.key))
	var current: Dictionary = store.load_event(event.key).event
	var latest := home.path_join("0000000004")
	var target := latest.path_join("event.bin")
	var file := FileAccess.open(target, FileAccess.WRITE)
	file.store_string("truncated data")
	file.close()
	var broken := store.load_event(event.key)
	assert(broken.issue.contains("backup.bin") and broken.event.is_empty())
	assert(store.list_events().filter(func(item):return item.issue != "").size() == 1)
	assert(store.save(current) and current.revision == 4)
	assert(DirAccess.copy_absolute(latest.path_join("backup.bin"), target) == OK)
	assert(store.load_event(event.key).event == current)
	var detached := path.path_join("detached")
	assert(DirAccess.rename_absolute(latest, detached) == OK)
	assert(store.load_event(event.key).issue)
	assert(DirAccess.rename_absolute(detached, latest) == OK)
	assert(store.load_event(event.key).event == current)
	assert(store.load_event(second.key).event == second)
	print("PASS corruption blocked, identical backup verified, separate events intact")
	return _test_delete(store, current, second)

func _test_delete(store: Store, event: Dictionary, other: Dictionary) -> bool:
	var home := store.folder().path_join(event.key + ".nova")
	assert(store.delete_event("../" + event.key, event.revision))
	assert(store.delete_event(event.key, event.revision - 1) == Store.CONFLICT)
	assert(store.load_event(event.key).event == event)
	# A file saved alongside our snapshots must block deletion before any
	# versions have been removed.
	var extra := home.path_join("0000000004/results.csv")
	var file := FileAccess.open(extra, FileAccess.WRITE)
	file.store_string("export")
	file.close()
	assert(store.delete_event(event.key, event.revision))
	assert(FileAccess.get_file_as_string(extra) == "export")
	assert(store.load_event(event.key).event == event)
	assert(DirAccess.remove_absolute(extra) == OK)
	assert(store.delete_event(event.key, event.revision).is_empty())
	assert(not DirAccess.dir_exists_absolute(home))
	assert(store.delete_event(event.key, event.revision))
	assert(store.save(event))
	var reopened := Store.new(store.folder())
	assert(reopened.list_events().size() == 1 and reopened.load_event(other.key).event == other)
	# A broken archive can be removed only after the user sees it as broken.
	var damaged := store.folder().path_join(other.key + ".nova/0000000001/" + Store.FILE)
	assert(DirAccess.remove_absolute(damaged) == OK)
	assert(store.delete_event(other.key, other.revision))
	var row: Dictionary = store.list_events()[0]
	assert(row.issue and row.can_delete and row.revision == 0)
	assert(store.delete_event(row.key, row.revision).is_empty())
	assert(reopened.list_events().is_empty())
	var directory := DirAccess.open(store.folder())
	directory.include_hidden = true
	assert(directory.get_directories() == PackedStringArray([".pending-abandoned"]))
	print("PASS delete selected archive, stale version, extra files, restart and damaged archive")
	return true

func _commit_faults(path: String) -> bool:
	var store := Store.new(path)
	var event := {"title":"不可回退", "records":[]}
	assert(store.save(event).is_empty())
	var home := store._home(event.key)
	var previous := store._slot(home, 1)
	# A legacy archive without the new link field must still open and migrate.
	var original := previous.path_join(Store.FILE)
	var payload: Dictionary = bytes_to_var(FileAccess.get_file_as_bytes(original))
	payload.erase("linked")
	var legacy := var_to_bytes(payload)
	assert(store._write(original, legacy) and store._write(previous.path_join(Store.BACKUP), legacy))
	var receipt := previous.path_join(Store.RECEIPT)
	assert(store._write(receipt, store._digest(legacy).to_ascii_buffer()))
	assert(store.load_event(event.key).event == event)
	assert(FailMarker.new(path).save(event) and store.load_event(event.key).event == event)
	# Simulate a crash after reservation and before the new revision is visible.
	var next := previous.path_join(Store.NEXT)
	assert(DirAccess.make_dir_absolute(next) == OK)
	assert(store.load_event(event.key).issue and store.save(event))
	assert(DirAccess.remove_absolute(next) == OK)
	# Windows keeps the old receipt locked. The independent reservation must
	# still be effective when the entire new slot disappears.
	var held := FileAccess.open(receipt, FileAccess.READ)
	assert(held)
	event.records.append({"id":7})
	assert(store.save(event).is_empty() and store.load_event(event.key).event == event)
	held.close()
	var current := store._slot(home, 2)
	var detached := path.path_join("missing-latest")
	assert(DirAccess.rename_absolute(current, detached) == OK)
	var reopened := Store.new(path)
	assert(reopened.load_event(event.key).issue and reopened.save(event))
	assert(DirAccess.rename_absolute(detached, current) == OK)
	assert(reopened.load_event(event.key).event == event)
	var link := next.path_join(Store.RECEIPT)
	assert(store._write(link, "0".repeat(64).to_ascii_buffer()))
	assert(reopened.load_event(event.key).issue)
	assert(store._write(link, FileAccess.get_file_as_bytes(current.path_join(Store.RECEIPT))))
	assert(store.delete_event(event.key, event.revision).is_empty())
	print("PASS migrated snapshots, incomplete intent, locked receipt, lost latest slot and mismatched digest")
	return true

func _deletion_faults(path: String) -> bool:
	var store := InterruptedDelete.new(path)
	var other := {"title":"保留活动"}
	assert(store.save(other).is_empty())
	# Fail at every file and directory, including the last rmdir.
	while store.fail_at == 0 or store.fail_at < store.count:
		var event := {"title":"清理中断"}
		for i in 3:
			assert(store.save(event).is_empty())
		assert(store.delete_event(event.key, event.revision).begins_with(Store.CLEANUP_PENDING))
		var restarted := Store.new(path)
		assert(not DirAccess.dir_exists_absolute(store._home(event.key)))
		var rows := restarted.list_events()
		assert(rows.size() == 2 and rows[1].cleanup and rows[1].key == event.key and rows[1].can_delete)
		assert(restarted.load_event(event.key).issue and restarted.save(event))
		var extra := path.path_join(".deleting-" + event.key).path_join("keep.txt")
		assert(store._write(extra, "keep".to_ascii_buffer()))
		assert(restarted.delete_event(event.key, rows[1].revision) == Store.UNSAFE)
		assert(FileAccess.get_file_as_string(extra) == "keep")
		assert(DirAccess.remove_absolute(extra) == OK)
		assert(restarted.delete_event(event.key, rows[1].revision).is_empty())
		assert(restarted.load_event(other.key).event == other and restarted.list_events().size() == 1)
		store.fail_at += 1
	assert(Store.new(path).delete_event(other.key, other.revision).is_empty())
	print("PASS interrupted removal at %d steps, quarantine, retry and preservation of other events" % store.count)
	return true

func _staging_faults(path: String) -> bool:
	var store := Store.new(path)
	var event := {"title":"暂存副本", "people":[{"code":"TEST"}]}
	assert(store.save(event).is_empty())
	var original := store._slot(store._home(event.key), 1)
	var nonce := store._id()
	var live := path.path_join(".pending-%s-%d-%s" % [event.key, OS.get_process_id(), nonce])
	# Use an absent process id to represent an interrupted writer.
	var dead := path.path_join(".pending-%s-2147483646-%s" % [event.key, nonce])
	for attempt in 2:
		var slot := store._slot(live, 2)
		assert(DirAccess.make_dir_recursive_absolute(slot) == OK)
		for name in [Store.FILE, Store.BACKUP, Store.RECEIPT]:
			assert(DirAccess.copy_absolute(original.path_join(name), slot.path_join(name)) == OK)
		assert(store.list_events().size() == 1)
		assert(store.delete_event(nonce, Store.DISCARD_PENDING))
		assert(store.delete_event(event.key, event.revision))
		assert(store.load_event(event.key).event == event and DirAccess.dir_exists_absolute(live))
		assert(DirAccess.rename_absolute(live, dead) == OK)
		var reopened := Store.new(path)
		var rows := reopened.list_events()
		assert(rows.size() == 2 and rows[1].cleanup and rows[1].key == nonce)
		if attempt == 0:
			assert(reopened.delete_event(nonce, rows[1].revision).is_empty())
			assert(reopened.load_event(event.key).event == event)
		else:
			assert(reopened.delete_event(event.key, event.revision).is_empty())
		assert(not DirAccess.dir_exists_absolute(dead))
	assert(store.list_events().is_empty())
	print("PASS active writer protected, stale private copies visible and removable with or without their event")
	return true
