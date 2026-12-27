extends SceneTree

const Store = preload("res://scripts/event_store.gd")
const Library = preload("res://scripts/roster_library.gd")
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

class InterruptedImport extends Library:
	var writes := 0

	func _publish(pending: String, destination: String) -> Error:
		writes += 1
		return ERR_CANT_CREATE if writes == 2 else super._publish(pending, destination)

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
	ok = ok and _rosters(root_dir.path_join("library-test"))
	ok = ok and _roster_transfer(root_dir.path_join("transfer-test"))
	ok = ok and _themed_transfer(root_dir.path_join("theme-test"))
	ok = ok and _import_codes(root_dir.path_join("code-test"))
	ok = ok and _role_fallback(root_dir.path_join("role-test"))
	ok = ok and _csv_transfer(root_dir.path_join("csv-test"))
	Paths.cleanup(root_dir)
	if ok:
		print("NOVA_TEST_DONE event_store")
	quit(0 if ok else 1)

func _rosters(path:String) -> bool:
	var library := Library.new(path)
	var events := Store.new(path)
	var original:Array = Library.Files.read_roster("res://participants.example.csv").people
	var name := "星河 / 派对"
	var event := {"title":name, "people":original, "records":[{"id":1}]}
	assert(not events.save(event))
	assert(library.list_rosters().entries.is_empty())
	for bad in ["", "  ", "A\nB", "长".repeat(33)]:
		assert(library.save_roster(bad, original).issue)
	assert(library.save_roster(name, []).issue)
	assert(library.save_roster(name, [original[0],original[0]]).issue)
	assert(not library.save_roster(name, original).issue)
	assert(events.list_events().size() == 1)
	var reopened := Library.new(path)
	var item:Dictionary = reopened.list_rosters().entries[0]
	assert(item.title == name and item.count == 4 and item.updated)
	var copy:Array = reopened.load_roster(name, item.version).people
	assert(copy == original)
	copy[0].title = "草稿修改"
	assert(library.load_roster(name, item.version).people == original)
	assert(reopened.save_roster(name, copy).existing.version == item.version)
	assert(not library.save_roster(name, copy, item.version).issue)
	assert(reopened.save_roster(name, original, item.version).issue)
	assert(reopened.load_roster(name, item.version).issue)
	assert(reopened.delete_roster(name, item.version))
	var newer:Dictionary = reopened.list_rosters().entries[0]
	assert(reopened.load_roster(name, newer.version).people == copy)
	assert(not reopened.delete_roster(name, newer.version))
	assert(not reopened.save_roster(name, original).issue)
	assert(library.delete_roster(name, item.version))
	assert(events.load_event(event.key).event == event)
	assert(not events.delete_event(event.key, event.revision))
	assert(events.list_events().is_empty() and library.list_rosters().entries.size() == 1)
	var full:Array = Library.Files.paste_roster("参与者\n".repeat(1024)).people
	assert(not library.save_roster("全员", full).issue)
	var large:Dictionary = reopened.list_rosters().entries.filter(func(row):return row.title=="全员")[0]
	assert(reopened.load_roster("全员", large.version).people == full)
	var slot := library._slot(library._home(library._new_key({"title":name})), 1)
	var broken := FileAccess.open(slot.path_join(Store.FILE), FileAccess.WRITE)
	broken.store_string("broken")
	broken.close()
	var listing := reopened.list_rosters()
	assert(listing.issue and listing.entries.size() == 1 and listing.entries[0].title == "全员")
	assert(reopened.save_roster(name, original).issue)
	assert(reopened.load_roster(name, item.version).people.is_empty())
	assert(Library.new(slot.path_join(Store.FILE)).save_roster(name, original).issue)
	print("PASS roster library, restart, isolation, stale update/delete, recreation, corruption and 1024 people")
	return true

func _roster_transfer(path:String) -> bool:
	var source := Library.new(path)
	var events := Store.new(path)
	var target_path := path.path_join("other")
	var target := Library.new(target_path)
	var name := "派对".repeat(16)
	var people := [{"code":"0007","title":"林,夏","tags":["星河组","志愿者"],"sex":"男","actor":0},
		{"code":"A-09","title":"林,夏","tags":[],"sex":"","actor":47}]
	var local := [people[1]]
	var event := {"title":name, "people":people, "records":[{"id":1}], "prizes":[{"name":"抽奖专用"}]}
	assert(not events.save(event) and not source.save_roster(name, people).issue)
	var first:Dictionary = source.list_rosters().entries[0]
	assert(not source.save_roster("运营 / 一组", local).issue)
	var single := source.export_transfer([first])
	assert(not single.issue and single.filename and single.bytes.slice(0,3) != PackedByteArray([239,187,191]))
	var packet:Dictionary = JSON.parse_string(single.bytes.get_string_from_utf8())
	assert(packet.size() == 3 and packet.format == "nova-rosters" and packet.version == Library.ROSTER_FORMAT)
	assert(packet.rosters.size() == 1 and packet.rosters[0].size() == 2 and packet.rosters[0].title == name)
	var decoded := Library.decode_transfer(single.bytes)
	assert(not decoded.issue and decoded.rosters[0].people == people and decoded.rosters[0].people[1].actor is int)
	assert(target.prepare_import(single.bytes).rosters == decoded.rosters)
	var aliases := Library.import_titles(decoded.rosters + decoded.rosters, [name])
	assert(aliases.size() == 2 and name not in aliases and aliases[0] != aliases[1])
	assert(aliases[0].length() <= 32 and aliases[1].length() <= 32)
	var bundle := source.export_transfer(source.list_rosters().entries)
	assert(not bundle.issue and bundle.filename and source.export_transfer([]).issue)
	var excess := []
	for i in Library.TRANSFER_MAX_ROSTERS + 1:
		excess.append({"title":str(i), "people":local})
	assert(Library.encode_transfer(excess).issue)
	var bom := PackedByteArray([239, 187, 191])
	assert(target.prepare_import(bom + single.bytes).rosters == decoded.rosters)
	assert(not source.save_roster(name, local, first.version).issue and source.export_transfer([first]).issue)

	# A bad second roster must not install the valid first one, even if submitted directly.
	var invalid:Array = decoded.rosters.duplicate(true)
	invalid.append({"title":"另一组","people":[people[0],people[0]]})
	assert(Library.encode_transfer(invalid).issue and target.import_rosters(invalid).issue)
	for bad in [[], invalid, [{"title":name,"people":[]}]]:
		assert(target.prepare_import(JSON.stringify(packet.merged({"rosters":bad},true)).to_utf8_buffer()).issue)
	for actor in [-1, 107, 1.5, "0", true, 1, 49]:
		var changed := packet.duplicate(true)
		changed.rosters[0].people[0].actor = actor
		assert(target.prepare_import(JSON.stringify(changed).to_utf8_buffer()).issue)
	for tags in [null, "单个", [1], [""], ["重复","重复"], ["空格 "], ["甲,乙"], ["甲、乙"], ["甲".repeat(126),"乙丙"]]:
		var changed := packet.duplicate(true)
		changed.rosters[0].people[0].tags = tags
		assert(target.prepare_import(JSON.stringify(changed).to_utf8_buffer()).issue)
	for patch in [{"version":1}, {"format":"activity"}]:
		assert(target.prepare_import(JSON.stringify(packet.merged(patch,true)).to_utf8_buffer()).issue)
	var large := PackedByteArray()
	large.resize(Library.TRANSFER_LIMIT + 1 - single.bytes.size())
	large.fill(32)
	large.append_array(single.bytes)
	assert(target.prepare_import(large).issue and target.prepare_import("[".to_utf8_buffer()).issue)
	assert(target.list_rosters().entries.is_empty())

	assert(not target.save_roster(name, local).issue)
	var original:Dictionary = target.list_rosters().entries[0]
	var plan := target.prepare_import(bundle.bytes)
	assert(not plan.issue and plan.preview and plan.rosters.size() == 2)
	# Another window claims the last proposed name after preview.
	var other := Library.new(target_path)
	assert(not other.save_roster(plan.rosters[1].title, people).issue)
	var before := other.list_rosters()
	var conflict := target.import_rosters(plan.rosters)
	assert(conflict.issue and conflict.count == 0 and other.list_rosters() == before)
	plan = target.prepare_import(bundle.bytes)
	# If a later snapshot cannot be published, only roll back this batch.
	var interrupted := InterruptedImport.new(target_path)
	var failure := interrupted.import_rosters(plan.rosters)
	assert(interrupted.writes == 2 and failure.issue and failure.count == 0)
	assert(other.list_rosters() == before)
	var result := target.import_rosters(plan.rosters)
	var saved := {}
	for item in other.list_rosters().entries:
		saved[item.title] = other.load_roster(item.title, item.version).people
	assert(not result.issue and result.count == 2 and saved.size() == 4)
	assert(other.load_roster(name, original.version).people == local)
	var imported := []
	for row in plan.rosters:
		assert(row.title != name and row.title.length() <= 32)
		assert(saved[row.title] == row.people)
		imported.append(row.people)
	assert(imported.has(people) and imported.has(local))
	assert(Store.new(target_path).list_events().is_empty() and events.load_event(event.key).event == event)
	print("PASS roster JSON transfer, validation, collision handling, concurrent imports and event isolation")
	return true

func _themed_transfer(path:String) -> bool:
	const Art = Library.Files.Portraits
	var library := Library.new(path)
	var csv := "编号,姓名,性别,角色编号,备用角色编号\n01,甲,男,49,01\n02,乙,女,05,107\n03,丙,女,73,".to_utf8_buffer()
	var result := Library.decode_transfer(csv, "两种主题.csv")
	assert(not result.issue and result.rosters.size() == 1)
	var people:Array = result.rosters[0].people
	assert(people[0].actor == 48 and people[0].other_actor == 0)
	assert(people[1].actor == 4 and people[1].other_actor == 106)
	assert(people[2].actor == 72 and not people[2].has("other_actor"))
	assert(not library.save_roster("两种主题", people).issue)
	var entry:Dictionary = library.list_rosters().entries[0]
	var restored := Library.new(path).load_roster(entry.title, entry.version)
	assert(not restored.issue and restored.people == people)
	var cast := Art.for_theme(restored.people, Art.FANREN)
	assert(cast[0].actor == 48 and cast[1].actor == 106 and cast[2].actor == 72)
	var original := Art.for_theme(cast, Art.NOVA)
	assert(original[0].actor == 0 and original[1].actor == 4)
	for i in cast.size():
		assert(original[i].other_actor == cast[i].actor)
	for excel in [false, true]:
		var packet := Library.encode_transfer(result.rosters, excel)
		assert(not packet.issue)
		var decoded := Library.decode_transfer(packet.bytes)
		assert(not decoded.issue and decoded.rosters == result.rosters and decoded.rosters[0].people[0].other_actor is int)
	for invalid in [-1, 1, 48, 107, 0.5, "0", true]:
		var bad:Array = result.rosters.duplicate(true)
		bad[0].people[0].other_actor = invalid
		assert(Library.encode_transfer(bad).issue)
		var packet := {"format":"nova-rosters", "version":Library.ROSTER_FORMAT, "rosters":bad}
		assert(Library.decode_json_transfer(JSON.stringify(packet).to_utf8_buffer()).issue)
	print("PASS themed library entries, CSV, Excel and JSON transfers, alternate role validation")
	return true

func _import_codes(path:String) -> bool:
	const Art = Library.Files.Portraits
	var library := Library.new(path)
	var names := "姓名　\n林清\n王宇\n\n　 林清\u00a0".to_utf8_buffer()
	var simple := library.prepare_import(names, "一组.csv")
	assert(not simple.issue, simple.issue)
	assert(simple.preview.contains("已补全 3 个缺失编号") and simple.duplicates.size() == 1)
	assert("林清" in simple.duplicates[0] and "第 2、5 行" in simple.duplicates[0])
	assert(simple.rosters[0].people.map(func(p):return p.code) == ["0001","0002","0003"])
	assert(library.list_rosters().entries.is_empty())
	var csv := ("姓名,编号,性别,角色编号\n甲,　,女,01\n乙,A,,\n丙,A\u00a0,男,49\n丁,0001,,\n戊,0003,,\n乙,1,,").to_utf8_buffer()
	var plan := library.prepare_import(csv, "二组.csv")
	assert(not plan.issue and plan.preview.contains("已补全 1 个缺失编号") and plan.preview.contains("已重新分配 1 个重复编号"))
	assert(plan.duplicates.size() == 1 and "乙" in plan.duplicates[0] and "第 3、7 行" in plan.duplicates[0])
	var people:Array = plan.rosters[0].people
	assert(people.map(func(p):return p.code) == ["0002","A","0004","0001","0003","1"])
	assert(people[0].actor == Art.choose("0002","女") and people[2].actor == 48)
	assert(library.prepare_import(csv, "二组.csv").rosters == plan.rosters)
	assert(library.import_rosters(plan.rosters).count == 1)
	var entry:Dictionary = library.list_rosters().entries[0]
	assert(library.load_roster(entry.title,entry.version).people == people)
	var packet := Library.encode_transfer(plan.rosters)
	assert(library.prepare_import(packet.bytes).duplicates.size() == 1)
	var missing := library.prepare_import("编号,姓名\n0001,甲\n0002,".to_utf8_buffer(), "错误.csv")
	assert("第 3 行缺少姓名" in missing.issue and not missing.rosters)
	assert("姓名" in library.prepare_import("编号\n1".to_utf8_buffer(), "错误.csv").issue)
	var full := "姓名\n" + "甲\n".repeat(1024)
	assert(library.prepare_import(full.to_utf8_buffer(), "全员.csv").rosters[0].people[-1].code == "1024")
	assert("1024" in library.prepare_import((full + "乙").to_utf8_buffer(), "全员.csv").issue)
	print("PASS names-only import, reserved IDs, automatic numbering, source rows and same-name review")
	return true

func _role_fallback(path:String) -> bool:
	const Art = Library.Files.Portraits
	var library := Library.new(path)
	var header := "编号,姓名,标签,性别,角色编号,备用角色编号\n"
	var csv := (header + "001,甲,一组,女,01,\n002,乙,,男,108,\n003,丙,,女,错误,107\n" +
		"004,丁,,男,49,50\n005,戊,,男,01,03\n006,己,,,0,-1\n007,庚,,女,,\n008,辛,,女,05,107").to_utf8_buffer()
	var plan := library.prepare_import(csv, "嘉宾.csv")
	assert(not plan.issue, plan.issue)
	assert(plan.preview.contains("已自动调整 6 人次的角色") and not library.list_rosters().entries)
	var people:Array = plan.rosters[0].people
	assert(people.size() == 8 and people[0] == {"code":"001","title":"甲","tags":["一组"],"sex":"女","actor":Art.choose("001","女")})
	assert(people[1].actor == Art.choose("002","男") and people[2].actor == 106)
	assert(people[3].actor == 48 and people[4].actor == 0 and people[5].actor == Art.choose("006",""))
	assert(people[6].actor == Art.choose("007","女") and people[7].actor == 4 and people[7].other_actor == 106)
	assert(library.import_rosters(plan.rosters).count == 1)
	var entry:Dictionary = library.list_rosters().entries[0]
	assert(library.load_roster(entry.title, entry.version).people == people)
	var bad := library.prepare_import(csv + "\n001,".to_utf8_buffer(), "嘉宾.csv")
	assert(bad.issue.contains("缺少姓名") and not bad.rosters)

	# Simulate edits to both sheets of a workbook. Saved rosters must still reject them.
	var sheets := [{"title":"一组","people":[people[0].duplicate()]},{"title":"二组","people":[people[1].duplicate()]}]
	sheets[0].people[0].actor = 0
	sheets[1].people[0].actor = 107
	assert(Library.validate_people(sheets[0].people) and Library.encode_transfer(sheets, true).issue)
	var excel := library.prepare_import(Library.Excel.encode(sheets).bytes, "嘉宾.xlsx")
	assert(not excel.issue and excel.preview.contains("已自动调整 2 人次的角色"))
	assert(excel.rosters[0].people == [people[0]] and excel.rosters[1].people == [people[1]])
	assert(not library.prepare_import(Library.encode_transfer(plan.rosters,true).bytes).preview.contains("已自动调整"))
	print("PASS automatic role adjustments in CSV and multi-sheet Excel, strict saved data")
	return true

func _csv_transfer(path:String) -> bool:
	var library := Library.new(path)
	var csv := '\ufeff姓名,编号,性别,角色编号,标签\r\n"林,夏",0007,女,05,星河组、志愿者'.to_utf8_buffer()
	var people := [{"title":"林,夏","code":"0007","sex":"女","actor":4,"tags":["星河组","志愿者"]}]
	assert(Library.decode_transfer(csv).issue and Library.decode_json_transfer(csv).issue)
	var names := {
		"C:\\标签\\派对.一组.CSV":"派对.一组", "123.csv":"123", "166":"导入名单",
		"content://provider/document/8821":"导入名单",
		"content://provider/document/primary%3ADownload%2F%E8%BF%90%E8%90%A5.csv?x=1":"运营",
		"运\n营.csv":"运营", "长".repeat(40)+".csv":"长".repeat(32)
	}
	for filename in names:
		var result := Library.decode_transfer(csv, filename)
		assert(not result.issue and result.rosters == [{"title":names[filename],"people":people}])
	var repeated := library.prepare_import(csv + "\n小何,0007".to_utf8_buffer(), "派对.csv")
	assert(not repeated.issue and not repeated.duplicates and repeated.rosters[0].people[1].code == "0001")
	var plan := library.prepare_import(csv, "派对.csv")
	assert(not plan.issue and plan.preview.contains("只保存到名单库") and not library.list_rosters().entries)
	assert(library.import_rosters(plan.rosters).count == 1)
	var again := library.prepare_import(csv, "派对.csv")
	assert(again.preview.contains("同名名单") and again.rosters[0].title != "派对")
	assert(library.import_rosters(again.rosters).count == 1 and library.list_rosters().entries.size() == 2)
	var json := Library.encode_transfer(plan.rosters)
	var excel := Library.encode_transfer(plan.rosters + again.rosters, true)
	assert(Library.decode_transfer(json.bytes, "166").rosters == plan.rosters)
	assert(Library.decode_transfer(excel.bytes, "166").rosters == plan.rosters + again.rosters)
	assert(Library.decode_json_transfer(excel.bytes).issue and Store.new(path).list_events().is_empty())
	print("PASS named CSV transfers, provider URIs, safe preview, duplicate names and JSON-only scans")
	return true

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
		people.append({"code": "%05d" % n, "title": "测试参与者 %d" % n, "actor": n % 48})
	var event := {"title": "测试派对", "people": people, "records": [], "enabled": true, "large": 9007199254740993}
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
