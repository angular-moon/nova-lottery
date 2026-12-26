extends SceneTree

const Store = preload("res://scripts/event_store.gd")
const PREFIX := "res://preview/store-test-"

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

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() == 4 and args[0] == "--store-racer":
		_race_child(args[1], args[2], args[3])
		return
	var token := Crypto.new().generate_random_bytes(12).hex_encode()
	var root_dir := ProjectSettings.globalize_path(PREFIX + token)
	assert(not DirAccess.dir_exists_absolute(root_dir))
	_test(root_dir, token)
	_cleanup(root_dir)
	quit()

func _race_child(token: String, key: String, side: String):
	assert(token.length() == 24 and token.is_valid_hex_number(false))
	assert(side in ["a", "b"])
	var store := Racer.new(PREFIX + token)
	store.side = side
	var event: Dictionary = store.load_event(key).event
	assert(event.revision == 3)
	event.title = side
	var result := store.save(event)
	var output := FileAccess.open(store.folder().path_join(side + ".done"), FileAccess.WRITE)
	output.store_string("OK" if result.is_empty() else result)
	output.close()
	quit()

func _race(root_dir: String, token: String, key: String):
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
	var winners := []
	for side in ["a", "b"]:
		var value := FileAccess.get_file_as_string(root_dir.path_join(side + ".done"))
		assert(value in ["OK", Store.CONFLICT])
		if value == "OK":
			winners.append(side)
	assert(winners.size() == 1)
	var persisted: Dictionary = Store.new(root_dir).load_event(key).event
	assert(persisted.revision == 4 and persisted.title == winners[0])
	print("PASS two separate processes, one committed revision")

func _test(path: String, token: String):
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
	_race(path, token, event.key)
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
	_test_delete(store, current, second)

func _test_delete(store: Store, event: Dictionary, other: Dictionary):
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

func _cleanup(path: String):
	assert(path.begins_with(ProjectSettings.globalize_path(PREFIX)))
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.include_hidden = true
	for file in directory.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	for child in directory.get_directories():
		assert(not directory.is_link(child))
		_cleanup(path.path_join(child))
	DirAccess.remove_absolute(path)
