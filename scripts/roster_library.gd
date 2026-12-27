extends "res://scripts/event_store.gd"

# Separate namespace, same atomic snapshots and browser sync as event storage.
const Files = preload("res://scripts/event_files.gd")
const Excel = preload("res://scripts/roster_xlsx.gd")
const CHANGED := "名单已修改或删除，请重新打开名单库"
const INVALID := "名单无法读取，请检查存档或使用原始名单"
const UNAVAILABLE := "名单库不可用，请检查存储权限"
const TRANSFER_LIMIT := 8 * 1024 * 1024
const TRANSFER_MAX_ROSTERS := 128
const TRANSFER_MAX_PEOPLE := 32768
const TRANSFER_SIZE := "每个文件最多 8 MB、128 份名单、共 32,768 人。可逐份导出。"
const TRANSFER_INVALID := "无法识别名单文件，请选择 Excel（.xlsx）、UTF-8 CSV（.csv）或 NOVA 名单（.json）"
const ROSTER_FORMAT := 2
const SCAN_PREFIX := "NOVA1:"

func _init(event_folder: String):
	super(event_folder.path_join("rosters"))

static func validate_title(title: String) -> String:
	if not title or title.length() > 32 or title.strip_escapes().strip_edges() != title:
		return "名单名称请填写 1 至 32 个字"
	return ""

static func validate_people(people: Variant) -> String:
	if not people is Array or people.is_empty() or people.size() > Files.MAX_PEOPLE:
		return "参与名单需有 1 至 1,024 人"
	var roster := Files.Roster.new(Files.LIBRARY)
	roster.columns = {"编号":"code", "姓名":"title", "标签":"tags", "性别":"sex", "角色编号":"role", Files.OTHER_ROLE:"backup"}
	var limit := Files.Portraits.TOTAL + Files.Portraits.NAMES.size()
	for i in people.size():
		var p: Variant = people[i]
		if not p is Dictionary or not p.get("actor") is int or p.actor < 0 or p.actor >= limit:
			return "第 %d 行角色编号有误" % (i + 1)
		if p.has("other_actor") and (not p.other_actor is int or p.other_actor < 0 or p.other_actor >= limit):
			return "第 %d 行备用角色编号有误" % (i + 1)
		if not Files.Tags.valid(p.get("tags")):
			return "第 %d 行标签格式有误" % (i + 1)
		for key in ["code", "title", "sex"]:
			if not p.get(key) is String or p[key].strip_edges() != p[key]:
				return "第 %d 行人员信息有误" % (i + 1)
		var backup := str(p.other_actor+1) if p.has("other_actor") else ""
		roster.add_row({"code":p.code, "title":p.title, "tags":"、".join(p.tags), "sex":p.sex, "role":str(p.actor+1), "backup":backup}, i+1)
		if roster.issue:
			return roster.issue
	return ""

func _new_key(record: Dictionary) -> String:
	# Identical names claim the same slot. Never use a display name as a path.
	return record.title.sha256_text().left(32)

func _available() -> bool:
	var parent := DirAccess.open(folder().get_base_dir())
	if not parent:
		return not FileAccess.file_exists(folder().get_base_dir())
	return not parent.is_link("rosters") and not parent.file_exists("rosters")

func _read_roster(key: String) -> Dictionary:
	var snapshot := _snapshot(key)
	var record: Dictionary = snapshot.event
	if snapshot.issue or record.get("roster_format") != ROSTER_FORMAT or validate_title(record.title) or _new_key(record) != key:
		return {"issue":INVALID}
	if not record.get("people") is Array or not record.get("version") is String or not _valid_key(record.version):
		return {"issue":INVALID}
	var entry := {"title":record.title, "updated":record.updated, "count":record.people.size(),
		"version":record.version, "stamp":snapshot.stamp}
	return {"issue":"", "entry":entry, "record":record}

func list_rosters() -> Dictionary:
	var entries := []
	var issue := ""
	if not _available():
		return {"issue":UNAVAILABLE, "entries":[]}
	var directory := DirAccess.open(folder())
	if directory:
		for name in directory.get_directories():
			if not name.ends_with(".nova"):
				continue
			var result := _read_roster(name.trim_suffix(".nova"))
			if result.issue:
				issue = "部分已保存的名单无法读取，请检查本地存档"
			else:
				entries.append(result.entry)
		entries.sort_custom(func(a,b): return a.stamp > b.stamp)
	elif DirAccess.dir_exists_absolute(folder()):
		issue = UNAVAILABLE
	return {"issue":issue, "entries":entries}

func save_roster(title: String, people: Array, expected := "") -> Dictionary:
	var issue := validate_title(title)
	if not issue:
		issue = validate_people(people)
	if issue:
		return {"issue":issue}
	if not _available():
		return {"issue":UNAVAILABLE}
	var record := {"roster_format":ROSTER_FORMAT, "title":title, "people":people, "version":_id()}
	var key := _new_key(record)
	if DirAccess.dir_exists_absolute(_home(key)):
		var old := _read_roster(key)
		if old.issue or old.entry.title != title:
			return {"issue":INVALID}
		if not expected:
			return {"issue":"", "existing":old.entry}
		if old.entry.version != expected:
			return {"issue":CHANGED}
		record.key = key
		record.revision = old.record.revision
	elif expected:
		return {"issue":CHANGED}
	issue = save(record)
	return {"issue":issue.replace("活动","名单")}

func _selected(title: String, version: String) -> Dictionary:
	if not _available():
		return {"issue":UNAVAILABLE}
	var result := _read_roster(_new_key({"title":title}))
	if result.issue or result.entry.title != title or result.entry.version != version:
		return {"issue":CHANGED}
	return result

func load_roster(title: String, version: String) -> Dictionary:
	var result := _selected(title, version)
	if result.issue:
		return {"issue":result.issue, "people":[]}
	var people: Array = result.record.people
	var issue := validate_people(people)
	return {"issue":issue, "people":people if not issue else []}

func delete_roster(title: String, version: String) -> String:
	var result := _selected(title, version)
	if result.issue:
		return result.issue
	return delete_event(result.record.key, result.record.revision).replace("活动","名单")

# The portable format contains just names and validated participants. Keep the
# local snapshot, event history, revisions and browser storage formats private.
static func _transfer_issue(rosters: Array, from_json := false) -> String:
	if rosters.is_empty():
		return "没有可导入或导出的名单"
	if rosters.size() > TRANSFER_MAX_ROSTERS:
		return TRANSFER_SIZE
	var names := {}
	var total := 0
	for item in rosters:
		if not item is Dictionary or item.size() != 2 or not item.get("title") is String or not item.get("people") is Array:
			return TRANSFER_INVALID
		var issue := validate_title(item.title)
		if issue:
			return issue
		if names.has(item.title):
			return "文件中有重名的名单，请检查「%s」" % item.title
		names[item.title] = true
		total += item.people.size()
		if total > TRANSFER_MAX_PEOPLE:
			return TRANSFER_SIZE
		if item.people.size() > Files.MAX_PEOPLE:
			return "「%s」超过 1,024 人" % item.title
		for person in item.people:
			if not person is Dictionary or person.size() != (6 if person.has("other_actor") else 5):
				return TRANSFER_INVALID
			# Godot parses JSON numbers as floats. Never round or coerce a string.
			if from_json:
				for field in ["actor", "other_actor"]:
					if person.get(field) is float:
						var actor: float = person[field]
						if not is_finite(actor) or actor < 0 or actor >= Files.Portraits.TOTAL + Files.Portraits.NAMES.size() or floorf(actor) != actor:
							return "「%s」中有无效的角色编号" % item.title
						person[field] = int(actor)
		issue = validate_people(item.people)
		if issue:
			return "「%s」%s" % [item.title, issue]
	return ""

static func encode_transfer(rosters: Array, excel := false) -> Dictionary:
	var issue := _transfer_issue(rosters)
	if issue:
		return {"issue":issue}
	if excel:
		return Excel.encode(rosters)
	var data := JSON.stringify({"format":"nova-rosters", "version":ROSTER_FORMAT, "rosters":rosters}, "", false).to_utf8_buffer()
	if data.size() > TRANSFER_LIMIT:
		return {"issue":TRANSFER_SIZE}
	return {"issue":"", "bytes":data}

static func _csv_title(filename: String) -> String:
	var path := filename.replace("\\", "/")
	var provider := path.begins_with("content://")
	if provider or path.begins_with("file://"):
		path = path.get_slice("?", 0).get_slice("#", 0).uri_decode()
	var leaf := path.get_file()
	if not leaf.get_extension() and (provider or leaf.is_valid_int()):
		return "导入名单"
	if provider:
		leaf = leaf.rsplit(":", true, 1)[-1]
	var title := leaf.get_basename().strip_escapes().strip_edges().validate_filename().left(32).strip_edges()
	return title if title and title not in [".", ".."] else "导入名单"

static func decode_transfer(data: PackedByteArray, filename: String = "") -> Dictionary:
	if data.size() > TRANSFER_LIMIT:
		return {"issue":TRANSFER_SIZE}
	# Android document providers can return extensionless URIs.
	if data.slice(0, 4) == PackedByteArray([80, 75, 3, 4]):
		var book := Excel.decode(data)
		if not book.issue:
			book.issue = _transfer_issue(book.rosters)
		return {"issue":book.issue, "rosters":[]} if book.issue else book
	# Only a file selection opts into CSV. Scanned data has no filename.
	if filename and filename.get_extension().to_lower() not in ["json", "xlsx"]:
		var start := 3 if data.slice(0, 3) == PackedByteArray([239, 187, 191]) else 0
		while start < data.size() and data[start] in [9, 10, 13, 32]:
			start += 1
		if start == data.size() or data[start] != "{".unicode_at(0):
			var csv := Files.read_csv_bytes(data, Files.LIBRARY)
			if csv.issue:
				return {"issue":csv.issue, "rosters":[]}
			return {"issue":"", "rosters":[{"title":_csv_title(filename), "people":csv.people}], "report":csv.report}
	return decode_json_transfer(data)

static func decode_json_transfer(data: PackedByteArray) -> Dictionary:
	if data.size() > TRANSFER_LIMIT:
		return {"issue":TRANSFER_SIZE}
	if data.slice(0, 3) == PackedByteArray([239, 187, 191]):
		data = data.slice(3)
	if data.is_empty() or data.has(0):
		return {"issue":TRANSFER_INVALID}
	var text := data.get_string_from_utf8()
	if text.to_utf8_buffer() != data:
		return {"issue":TRANSFER_INVALID}
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {"issue":TRANSFER_INVALID}
	var root: Variant = parser.data
	if not root is Dictionary or root.get("format") != "nova-rosters" or not root.get("rosters") is Array:
		return {"issue":TRANSFER_INVALID}
	if root.get("version") != ROSTER_FORMAT:
		return {"issue":"不支持此名单文件版本，请检查 NOVA 版本"}
	var issue := _transfer_issue(root.rosters, true)
	return {"issue":issue, "rosters":[] if issue else root.rosters}

static func scan_text(data: PackedByteArray) -> String:
	return SCAN_PREFIX + data.get_string_from_utf8()

static func scan_bytes(text: String) -> Dictionary:
	text = text.strip_edges()
	if not text.begins_with(SCAN_PREFIX + "{") or text.length() > TRANSFER_LIMIT:
		return {"issue":"请先在扫码打开的网页上点「复制名单」"}
	return {"issue":"", "bytes":text.substr(SCAN_PREFIX.length()).to_utf8_buffer()}

static func transfer_filename(rosters: Array, excel := false) -> String:
	var suffix := ".xlsx" if excel else ".json"
	if rosters.size() == 1:
		return "NOVA-名单-%s" % String(rosters[0].title).validate_filename() + suffix
	return "NOVA-名单库-%s" % Time.get_date_string_from_system() + suffix

static func import_titles(rosters: Array, existing: Array) -> Array:
	# Reserve original names so a conflict cannot rename an unrelated later list.
	var used := {}
	for name in existing:
		used[name] = true
	var reserved := {}
	for item in rosters:
		reserved[item.title] = true
	var titles := []
	for item in rosters:
		var title: String = item.title
		if used.has(title):
			var n := 2
			while true:
				var suffix := "（%d）" % n
				title = item.title.left(32 - suffix.length()) + suffix
				if not used.has(title) and not reserved.has(title):
					break
				n += 1
		used[title] = true
		titles.append(title)
	return titles

func export_transfer(entries: Array, excel := false) -> Dictionary:
	if entries.size() > TRANSFER_MAX_ROSTERS:
		return {"issue":TRANSFER_SIZE}
	var rosters := []
	var total := 0
	for entry in entries:
		var result := _selected(entry.title, entry.version)
		if result.issue:
			return {"issue":result.issue}
		total += result.record.people.size()
		if total > TRANSFER_MAX_PEOPLE:
			return {"issue":TRANSFER_SIZE}
		rosters.append({"title":entry.title, "people":result.record.people})
	var output := encode_transfer(rosters, excel)
	if not output.issue:
		output.filename = transfer_filename(rosters, excel)
	return output

func write_transfer(path: String, data: PackedByteArray) -> String:
	# Verify a private sibling before replacing a previously exported file.
	var target := ProjectSettings.globalize_path(path)
	var temp := target + "." + _id() + ".tmp"
	if not _write(temp, data) or DirAccess.rename_absolute(temp, target) != OK:
		DirAccess.remove_absolute(temp)
		return "导出失败，请检查磁盘空间、文件占用和写入权限"
	return ""

static func import_notices(transfer: Dictionary) -> PackedStringArray:
	var notices := PackedStringArray()
	var report: Files.ImportReport = transfer.get("report")
	if not report:
		return notices
	if report.missing_codes:
		notices.append("已补全 %d 个缺失编号。" % report.missing_codes)
	if report.duplicate_codes:
		notices.append("已重新分配 %d 个重复编号。" % report.duplicate_codes)
	if report.adjusted_roles:
		notices.append("已自动调整 %d 人次的角色（编号无效或不匹配）。" % report.adjusted_roles)
	return notices

# Match within each original list, before resolving library title collisions.
# Spreadsheet row numbers include headers and gaps. JSON uses list positions.
static func duplicate_names(transfer: Dictionary) -> PackedStringArray:
	var duplicates := PackedStringArray()
	var report: Files.ImportReport = transfer.get("report")
	for i in transfer.rosters.size():
		var item: Dictionary = transfer.rosters[i]
		var positions := {}
		for j in item.people.size():
			var name := Files.Roster.trim_cell(item.people[j].title)
			if not positions.has(name):
				positions[name] = []
			positions[name].append(str(report.source_rows[i][j] if report else j + 1))
		for name in positions:
			if positions[name].size() > 1:
				duplicates.append("「%s」%s　　第 %s %s" % [item.title, name, "、".join(positions[name]), "行" if report else "位"])
	return duplicates

func prepare_import(data: PackedByteArray, filename: String = "") -> Dictionary:
	var result := decode_transfer(data, filename)
	if result.issue:
		return result
	if not _available():
		return {"issue":UNAVAILABLE}
	var rosters: Array = result.rosters
	var duplicates := duplicate_names(result)
	var existing: Array = list_rosters().entries.map(func(item): return item.title)
	var titles := import_titles(rosters, existing)
	var examples := PackedStringArray()
	var renamed := 0
	var total := 0
	for i in rosters.size():
		total += rosters[i].people.size()
		if rosters[i].title != titles[i]:
			renamed += 1
			rosters[i].title = titles[i]
		if i < 2:
			var title: String = titles[i]
			examples.append("「%s」" % (title if title.length() <= 18 else title.left(12) + "…" + title.right(5)))
	var preview := "将新增 %d 份名单，共 %d 人次。\n%s%s" % [
		rosters.size(), total, "、".join(examples), " 等" if rosters.size() > 2 else ""]
	for notice in import_notices(result):
		preview += "\n" + notice
	if renamed:
		preview += "\n%d 份同名名单将自动另存，原名单保留。" % renamed
	preview += "\n点「确认导入」只保存到名单库。"
	return {"issue":"", "rosters":rosters, "preview":preview, "duplicates":duplicates}

func import_rosters(rosters: Array) -> Dictionary:
	var issue := _transfer_issue(rosters)
	if issue or not _available():
		return {"issue":issue if issue else UNAVAILABLE, "count":0}
	# The preview may have been open while another window added a list.
	# Claim fresh slots only, never switch to updating an existing record.
	for item in rosters:
		if DirAccess.dir_exists_absolute(_home(_new_key(item))):
			return {"issue":"名单库已有同名名单，请重新导入", "count":0}
	var added := []
	for item in rosters:
		var record := {"roster_format":ROSTER_FORMAT, "title":item.title, "people":item.people, "version":_id()}
		issue = save(record).replace("活动", "名单")
		if issue:
			var remaining := 0
			for prior in added:
				if delete_roster(prior.title, prior.version):
					remaining += 1
			if remaining:
				issue += "。有 %d 份名单未能撤回，请核对名单库" % remaining
			return {"issue":issue, "count":remaining}
		added.append(record)
	return {"issue":"", "count":added.size()}
