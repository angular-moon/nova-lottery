extends RefCounted

const Portraits = preload("res://scripts/portraits.gd")
const Tags = preload("res://scripts/tags.gd")
const COLUMNS := ["编号", "姓名", "标签", "性别", "角色编号"]
const OTHER_ROLE := "备用角色编号"
# Shared lists retain their original IDs until the user chooses an event theme.
const LIBRARY := "library"
const MAX_PEOPLE := 1024
const MAX_BYTES := 8 * 1024 * 1024

static func read_roster(path:String, role_theme:=Portraits.NOVA) -> Dictionary:
	var roster := Roster.new(role_theme)
	var ext := path.get_extension().to_lower()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		roster.issue = "无法读取名单，请检查文件是否存在且允许读取"
	elif file.get_length() == 0:
		roster.issue = "名单文件为空"
	elif file.get_length() > MAX_BYTES:
		roster.issue = "名单文件超过 8 MB，请只保留参与名单，或另存为 UTF-8 CSV"
	elif ext == "csv":
		return read_csv_bytes(file.get_buffer(file.get_length()), role_theme)
	elif ext == "xlsx":
		Workbook.new().read(path, file, roster)
	else:
		roster.issue = "请选择 .xlsx 文件或 UTF-8 编码的 .csv 文件"
	return roster.result()

static func read_csv_bytes(data:PackedByteArray, role_theme:=Portraits.NOVA) -> Dictionary:
	var roster := Roster.new(role_theme)
	if role_theme == LIBRARY:
		roster.report = ImportReport.new()
	if data.is_empty():
		roster.issue = "名单文件为空"
	elif data.size() > MAX_BYTES:
		roster.issue = "名单文件超过 8 MB，请分批导入"
	else:
		roster.read_csv(data)
	return roster.result()

# A draft edit uses the same validation and portrait assignment as a file row.
# Keep the original array intact until the entire change has passed validation.
static func edit_person(people:Array, index:int, values:Dictionary, role_theme:=Portraits.NOVA) -> Dictionary:
	if index < 0 or index > people.size():
		return {"issue":"未找到要编辑的人员", "people":[]}
	var roster := Roster.new(role_theme, people, index)
	roster.columns = {"编号":"code", "姓名":"title", "标签":"tags", "性别":"sex", "角色编号":"role"}
	var row := values.duplicate()
	for key in roster.columns.values():
		if not row.get(key, "") is String:
			return {"issue":"人员信息格式有误", "people":[]}
	if not row.get("title", "").strip_edges():
		return {"issue":"请填写姓名", "people":[]}
	if not row.get("code", "").strip_edges():
		if index < people.size():
			return {"issue":"请填写编号", "people":[]}
		row.code = roster.next_code()
	roster.add_row(row, 1)
	if roster.issue:
		return {"issue":roster.issue.trim_prefix("第 1 行"), "people":[]}
	var updated := people.duplicate()
	if index == people.size():
		updated.append(roster.people[0])
	else:
		var person:Dictionary = roster.people[0]
		# Editing a name or tags must not reset the other theme's role.
		if not person.has("other_actor") and people[index].has("other_actor"):
			var other:int = people[index].other_actor
			if not person.sex or person.sex == Portraits.gender(other):
				person.other_actor = other
		updated[index] = person
	return {"issue":"", "people":updated}

static func paste_roster(text:String, existing:=[], role_theme:=Portraits.NOVA) -> Dictionary:
	if text.length() > MAX_BYTES or text.to_utf8_buffer().size() > MAX_BYTES:
		return {"issue":"名单超过 8 MB，请只粘贴名单内容"}
	var roster := Roster.new(role_theme, existing)
	var index := 0
	var width := 0
	for line in text.replace("\r\n","\n").replace("\r","\n").split("\n"):
		index += 1
		if line.strip_edges().is_empty():
			continue
		if not width:
			width = line.count("\t") + 1
			if width == 1:
				roster.add_row({0:"编号", 1:"姓名"}, 0)
		var values := {}
		if width > 1:
			if width > 16384 or line.count("\t") >= width:
				return {"issue":"第 %d 行列数超过表头或表格上限" % index}
			var cells := line.split("\t")
			for i in cells.size():
				values[i] = cells[i]
		else:
			if line.contains("\t"):
				return {"issue":"多列名单需要在首行填写编号和姓名表头"}
			values = {0:roster.next_code(), 1:line}
		roster.add_row(values, index)
		if roster.issue:
			return {"issue":roster.issue}
	if roster.people.is_empty():
		return {"issue":"请每行填写一位参与者的姓名"}
	return {"issue":"", "people":existing + roster.people}

static func write_template(path:String, role_theme:=Portraits.NOVA) -> String:
	if role_theme==Portraits.FANREN:
		return _save(path, [
			COLUMNS,
			["0012", "苏知远", "星河组、志愿者", "男", "49"],
			["0013", "林雨桐", "晨曦组", "女", "50"],
			["0014", "何云舒", "星河组", "女", "51"],
			["0015", "叶星辰", "晨曦组、志愿者", "", "52"],
		], 0)
	return _save(path, [
		COLUMNS,
		["0012", "苏知远", "星河组、志愿者", "男", "01"],
		["0013", "林雨桐", "晨曦组", "女", "05"],
		["0014", "何沐阳", "星河组", "男", ""],
		["0015", "叶星辰", "晨曦组、志愿者", "", ""],
	], 0)

static func write_results(path:String, event:Dictionary) -> String:
	var rows := [["活动", "开奖时间", "轮次", "奖项", "奖品", "编号", "姓名", "标签", "角色编号", "状态", "作废时间", "作废原因"]]
	for rec in event.records:
		var person:Dictionary = event.people[int(rec.id)]
		var prize:Dictionary = event.prizes[int(rec.rank)]
		var reason:String = rec.get("void_reason", "")
		var void_at:String = rec.get("void_at", "")
		var valid := reason.is_empty() and void_at.is_empty()
		rows.append([event.title, rec.at, int(rec.round), prize.name, prize.gift,
			person.code, person.title, "、".join(person.tags), int(person.actor) + 1,
			"有效" if valid else "作废", void_at, reason])
	return _save(path, rows, 5)

static func _csv_cell(value:String, is_code:bool) -> String:
	var text := value.replace("\r", " ").replace("\n", " ").replace("\t", " ").strip_edges()
	if text.is_empty():
		return ""
	# Escape both formula prefixes and the escape itself for identifiers.
	# Removing one leading apostrophe or tab from a raw CSV code gives the
	# original ID, so +001 and '+001 stay distinct. Tabs protect numeric IDs.
	if (is_code and text[0] == "'") or text[0] in ["=", "+", "-", "@", "＝", "＋", "－", "＠"]:
		return "'" + text
	if is_code and (text.is_valid_float() or text.contains("-") or text.contains("/")):
		return "\t" + text
	return text

static func _save(path:String, rows:Array, code_index:int) -> String:
	if path.get_extension().to_lower() != "csv":
		return "文件名需要以 .csv 结尾"
	var target := ProjectSettings.globalize_path(path)
	var temp := target + ".%s-%s.tmp" % [OS.get_process_id(), Time.get_ticks_usec()]
	var out := FileAccess.open(temp, FileAccess.WRITE)
	if out == null:
		return "无法写入所选目录，请选择其他位置"
	var ok := out.store_string("\ufeff")
	for row in rows:
		var line := PackedStringArray()
		for i in row.size():
			line.append(_csv_cell(str(row[i]), i == code_index))
		if not out.store_csv_line(line):
			ok = false
			break
	out.flush()
	ok = ok and out.get_error() == OK
	out.close()
	if not ok or DirAccess.rename_absolute(temp, target) != OK:
		DirAccess.remove_absolute(temp)
		return "保存失败，请确认磁盘空间充足，并关闭正在打开该文件的应用"
	return ""

# Only human-edited spreadsheets opt into corrections. This metadata is
# shared across sheets during preview and is never saved with participants.
class ImportReport:
	var missing_codes := 0
	var duplicate_codes := 0
	var adjusted_roles := 0
	var source_rows := []

class Roster:
	var role_theme:String
	var report:ImportReport
	var _rows := PackedInt32Array()
	var columns := {}
	var people := []
	var issue := ""
	var used := {}
	var _next := 1

	func _init(theme:=Portraits.NOVA, existing:=[], exclude:=-1):
		role_theme = theme
		for i in existing.size():
			if i != exclude:
				used[existing[i].code] = 0

	func next_code() -> String:
		while used.has("%04d" % _next):
			_next += 1
		return "%04d" % _next

	func result() -> Dictionary:
		if not issue and people.is_empty():
			issue = "请在首行写姓名，在下方填写 1 至 1024 人" if report else "请在首行写编号和姓名，在下方填写 1 至 1024 人"
		# Never return the valid prefix of an invalid roster.
		if issue:
			return {"people":[], "issue":issue}
		if report:
			# Reserve even the last row's explicit code before filling any gaps.
			for person in people:
				if not person.code:
					person.code = next_code()
					used[person.code] = 0
					if not person.has("actor"):
						person.actor = Portraits.choose(person.code, person.sex, role_theme)
			report.source_rows.append(_rows)
			return {"people":people, "issue":"", "report":report}
		return {"people":people, "issue":""}

	func read_csv(bytes:PackedByteArray):
		if bytes.slice(0, 3) == PackedByteArray([239, 187, 191]):
			bytes = bytes.slice(3)
		var text := "" if bytes.has(0) else bytes.get_string_from_utf8()
		if text.to_utf8_buffer() != bytes:
			issue = "CSV 编码不正确，请在 Excel 中另存为 CSV UTF-8（逗号分隔）"
			return
		# Scan in place instead of allocating an array for every blank line.
		var start := 0
		var index := 0
		var width := 0
		while start < text.length() and not issue:
			index += 1
			var end := text.find("\n", start)
			if end < 0:
				end = text.length()
			var line := text.substr(start, end - start).trim_suffix("\r")
			start = end + 1
			var cells := _csv_row(line, index)
			if issue:
				return
			var row := {}
			for i in cells.size():
				if not cells[i].strip_edges().is_empty():
					row[i] = cells[i]
			if columns.is_empty():
				width = cells.size()
			elif not row.is_empty() and row.keys()[-1] >= width:
				issue = "第 %d 行列数超过表头，请检查逗号和引号" % index
				return
			add_row(row, index)

	# Fields shown on badges must be single-line. Reject malformed quoting
	# instead of letting the parser consume the next participant's row.
	func _csv_row(line:String, index:int) -> PackedStringArray:
		var cells := PackedStringArray()
		var pos := 0
		while pos < line.length():
			if cells.size() >= 16384:
				issue = "第 %d 行列数超过表格上限" % index
				break
			if line[pos] == '"':
				var end := line.find('"', pos + 1)
				while end >= 0 and end + 1 < line.length() and line[end + 1] == '"':
					end = line.find('"', end + 2)
				if end < 0 or (end + 1 < line.length() and line[end + 1] != ","):
					issue = "第 %d 行引号格式有误或含换行符" % index
					break
				cells.append(line.substr(pos + 1, end - pos - 1).replace('""', '"'))
				pos = end + 2
			else:
				var delim := line.find(",", pos)
				if delim < 0:
					delim = line.length()
				var cell := line.substr(pos, delim - pos)
				if cell.contains('"'):
					issue = "第 %d 行引号格式有误" % index
					break
				cells.append(cell)
				pos = delim + 1
		if line.ends_with(","):
			cells.append("")
		return cells

	# strip_edges() leaves non-breaking and full-width spaces intact.
	static func trim_cell(text:String) -> String:
		const SPACES := " \t\u00a0\u3000"
		return text.strip_edges().lstrip(SPACES).rstrip(SPACES)

	func add_row(row:Dictionary, index:int):
		if row.is_empty():
			return
		if columns.is_empty():
			for i in row:
				var name:String = trim_cell(row[i]) if report else row[i].strip_edges()
				if name in COLUMNS or name == OTHER_ROLE:
					if columns.has(name):
						issue = "第 %d 行表头重复，发现多个「%s」列" % [index, name]
						return
					columns[name] = i
			if not columns.has("姓名"):
				issue = "第 %d 行缺少「姓名」列，请在表头填写「姓名」" % index
			elif not report and not columns.has("编号"):
				issue = "第 %d 行缺少编号或姓名列，请使用名单模板" % index
			return
		if people.size() >= MAX_PEOPLE or used.size() >= MAX_PEOPLE:
			issue = "第 %d 行超出上限，名单最多支持 1024 人" % index
			return
		var fields := {}
		for name in COLUMNS:
			var value:String = row.get(columns.get(name, -1), "")
			if value.contains("\r") or value.contains("\n") or value.strip_escapes().strip_edges() != value.strip_edges():
				issue = "第 %d 行「%s」含有换行或控制字符" % [index, name]
				return
			fields[name] = trim_cell(value) if report else value.strip_edges()
		var code:String = fields["编号"]
		var title:String = fields["姓名"]
		var tag_text:String = fields["标签"]
		var sex:String = fields["性别"]
		if not title:
			issue = "第 %d 行缺少姓名" % index
			return
		if code.length() > 64 or title.length() > 64 or tag_text.length() > Tags.MAX_LENGTH:
			issue = "第 %d 行内容过长，编号和姓名各限 64 字，标签限 128 字" % index
			return
		if report:
			if not code:
				report.missing_codes += 1
			elif used.has(code):
				report.duplicate_codes += 1
				code = ""
			_rows.append(index)
		elif not code:
			issue = "第 %d 行缺少编号" % index
			return
		elif used.has(code):
			issue = "第 %d 行编号与第 %d 行重复" % [index, used[code]] if used[code] else "第 %d 行编号与现有名单重复" % index
			return
		if sex not in ["男", "女", ""]:
			issue = "第 %d 行性别请填写男、女或留空" % index
			return
		var person := {"code":code, "title":title, "tags":Tags.parse(tag_text), "sex":sex}
		var backup:String = row.get(columns.get(OTHER_ROLE, -1), "").strip_edges()
		_assign_roles(person, fields["角色编号"], backup, index)
		if issue:
			return
		if role_theme == Portraits.FANREN and person.actor < Portraits.TOTAL:
			person = Portraits.for_theme([person], role_theme)[0]
		if code:
			used[code] = index
		people.append(person)

	func _role_index(text:String, last:int) -> int:
		if text.length() > 8 or not text.is_valid_int():
			return -1
		var number := text.to_int()
		return number - 1 if number >= 1 and number <= last else -1

	func _assign_roles(person:Dictionary, selected:String, backup:String, index:int):
		var limit := Portraits.TOTAL + Portraits.NAMES.size()
		var last := limit if role_theme in [Portraits.FANREN, LIBRARY] else Portraits.TOTAL
		var actor := _role_index(selected, last)
		var other := _role_index(backup, limit)
		var role_issue := ""
		if selected and actor < 0:
			role_issue = "第 %d 行角色编号应为 1 至 %d" % [index, last]
		elif actor >= 0 and person.sex and Portraits.gender(actor) != person.sex:
			role_issue = "第 %d 行角色与性别不匹配" % index
			actor = -1
		if other >= 0:
			var same_theme := actor >= 0 and (other < Portraits.TOTAL) == (actor < Portraits.TOTAL)
			if same_theme or (person.sex and Portraits.gender(other) != person.sex):
				role_issue = "第 %d 行备用角色与名单不匹配" % index
				other = -1
		if backup and not role_issue and (other < 0 or not selected):
			role_issue = "第 %d 行备用角色编号有误" % index
		if role_issue:
			if not report:
				issue = role_issue
				return
			report.adjusted_roles += 1
		if actor >= 0:
			person.actor = actor
			if other >= 0:
				person.other_actor = other
		elif other >= 0:
			person.actor = other
		elif person.code:
			# A generated code is not known until the whole sheet has been read.
			person.actor = Portraits.choose(person.code, person.sex, role_theme)

# Draft import reads the first tab. Library transfers use the same workbook,
# shared strings and number formats, with an independent Roster for each tab.
class Workbook:
	const MAX_SHEETS := 128
	const MAX_UNPACKED := 32 * 1024 * 1024
	var archive := ZIPReader.new()
	var roster: Roster
	var strings := PackedStringArray()
	var widths := {}
	var sheets := []
	var _all_sheets := false
	var _paths := {}
	var formats := {}
	var style := 0
	var line := 0
	var row := {}
	var column := -1
	var cell_type := ""
	var cell_style := 0
	var value := ""
	var formula := false

	func read(path:String, file:FileAccess, target:Roster):
		if open(path, file.get_buffer(file.get_length()), target):
			read_sheet(sheets[0], target)
			archive.close()

	func open(path:String, data:PackedByteArray, target:Roster, all_sheets := false) -> bool:
		roster = target
		_all_sheets = all_sheets
		if not _check_size(data) or archive.open(path) != OK:
			roster.issue = "无法读取 Excel 文件，请移除加密、精简工作簿或另存为 UTF-8 CSV"
			return false
		_parse("xl/workbook.xml", "workbook")
		_parse("xl/_rels/workbook.xml.rels", "Relationships")
		if not roster.issue and sheets.is_empty():
			roster.issue = "Excel 文件中没有工作表"
		var seen := {}
		for sheet in sheets:
			if roster.issue:
				break
			var part:String = _paths.get(sheet.id, "")
			if not part.begins_with("xl/worksheets/") or ".." in part.split("/") or seen.has(part):
				roster.issue = "Excel 工作表引用有误，请核对「%s」" % sheet.title
				break
			sheet.path = part
			seen[part] = true
		if archive.file_exists("xl/sharedStrings.xml"):
			_parse("xl/sharedStrings.xml", "sst")
		if archive.file_exists("xl/styles.xml"):
			_parse("xl/styles.xml", "styleSheet")
		if roster.issue:
			archive.close()
			return false
		return true

	func read_sheet(sheet:Dictionary, target:Roster):
		roster = target
		line = 0
		_parse(sheet.path, "worksheet")

	# ZIPReader.read_file allocates the full entry. Inspect central directory
	# sizes before decompression, excluding multipart, ZIP64 and encrypted ZIPs.
	func _check_size(data:PackedByteArray) -> bool:
		var end := data.size() - 22
		while end >= maxi(0, data.size() - 65557) and data.decode_u32(end) != 0x06054b50:
			end -= 1
		if end < 0 or end < data.size() - 65557 or data.decode_u32(end + 4) != 0:
			return false
		var entries := data.decode_u16(end + 10)
		var offset := data.decode_u32(end + 16)
		if entries > 512 or offset + data.decode_u32(end + 12) != end:
			return false
		var total := 0
		for _i in entries:
			if offset + 46 > end or data.decode_u32(offset) != 0x02014b50:
				return false
			var length := data.decode_u32(offset + 24)
			total += length
			if data.decode_u16(offset + 8) & 1 or length > 12 * 1024 * 1024 or total > MAX_UNPACKED:
				return false
			offset += 46 + data.decode_u16(offset + 28) + data.decode_u16(offset + 30) + data.decode_u16(offset + 32)
		return offset == end

	func _parse(path:String, root:String):
		if roster.issue:
			return
		var parser := XMLParser.new()
		if not archive.file_exists(path) or parser.open_buffer(archive.read_file(path)) != OK:
			roster.issue = "Excel 文件缺少必要数据，请重新保存工作簿"
			return
		var tags:Array[String] = []
		var closed := false
		while parser.read() == OK:
			if roster.issue:
				return
			match parser.get_node_type():
				XMLParser.NODE_ELEMENT:
					var tag := parser.get_node_name().get_slice(":", parser.get_node_name().count(":"))
					if closed or tags.size() > 48 or (not tags and tag != root):
						break
					var parent := tags.back() as String if tags else ""
					_start(tag, parent, parser, root)
					if parser.is_empty():
						_finish(tag, parent)
						if not tags:
							closed = true
					else:
						tags.push_back(tag)
				XMLParser.NODE_TEXT, XMLParser.NODE_CDATA:
					if tags and tags.back() in ["v", "t"] and "rPh" not in tags:
						value += parser.get_node_data()
				XMLParser.NODE_ELEMENT_END:
					var tag := parser.get_node_name().get_slice(":", parser.get_node_name().count(":"))
					if not tags or tags.pop_back() != tag:
						break
					_finish(tag, tags.back() if tags else "")
					if not tags:
						closed = true
		if not roster.issue and not closed:
			roster.issue = "Excel 文件格式有误，请重新保存工作簿"

	func _start(tag:String, parent:String, xml:XMLParser, root:String):
		if root == "workbook" and tag == "sheet" and parent == "sheets" and (_all_sheets or sheets.is_empty()):
			if sheets.size() >= MAX_SHEETS:
				roster.issue = "Excel 文件最多支持 128 个工作表"
				return
			var id := xml.get_named_attribute_value_safe("r:id")
			if not id:
				for i in xml.get_attribute_count():
					if xml.get_attribute_name(i).ends_with(":id"):
						id = xml.get_attribute_value(i)
						break
			sheets.append({"id":id, "title":xml.get_named_attribute_value_safe("name")})
			_paths[id] = ""
		elif root == "Relationships" and tag == "Relationship" and parent == "Relationships":
			var id := xml.get_named_attribute_value_safe("Id")
			if not id or not _paths.has(id) or xml.get_named_attribute_value_safe("TargetMode") == "External":
				return
			var target := xml.get_named_attribute_value_safe("Target")
			_paths[id] = target.trim_prefix("/") if target.begins_with("/") else "xl/" + target
		elif tag == "numFmt" and parent == "numFmts":
			var fmt := xml.get_named_attribute_value_safe("formatCode").get_slice(";", 0)
			if fmt.length() <= 64 and not fmt.replace("0", ""):
				formats[xml.get_named_attribute_value_safe("numFmtId")] = fmt.length()
		elif tag == "xf" and parent == "cellXfs":
			widths[style] = formats.get(xml.get_named_attribute_value_safe("numFmtId"), 0)
			style += 1
		elif tag == "si":
			value = ""
		elif tag == "row" and parent == "sheetData":
			var row_id := xml.get_named_attribute_value_safe("r")
			line = row_id.to_int() if row_id else line + 1
			row = {}
			column = -1
		elif tag == "c" and parent == "row":
			value = ""
			formula = false
			cell_type = xml.get_named_attribute_value_safe("t")
			cell_style = xml.get_named_attribute_value_safe("s").to_int()
			var ref := xml.get_named_attribute_value_safe("r")
			column = _column(ref) if ref else column + 1
			if column < 0 or column >= 16384 or row.has(column):
				roster.issue = "第 %d 行单元格位置异常，请重新保存工作簿" % line
		elif tag == "f" and parent == "c":
			formula = true

	func _finish(tag:String, parent:String):
		if roster.issue:
			return
		if tag == "si" and parent == "sst":
			strings.push_back(value)
		elif tag == "row" and parent == "sheetData":
			roster.add_row(row, line)
		elif tag == "c" and parent == "row":
			if formula or cell_type == "e":
				roster.issue = "第 %d 行存在公式或错误，请复制并粘贴为值后导入" % line
				return
			if cell_type == "s":
				if not value.is_valid_int() or value.to_int() < 0 or value.to_int() >= strings.size():
					roster.issue = "第 %d 行文本索引无效，请重新保存工作簿" % line
					return
				value = strings[value.to_int()]
			elif cell_type in ["", "n"] and value:
				value = value.trim_suffix(".0")
				if roster.columns.get("编号", -1) == column:
					if not value.is_valid_int() or value.length() > 15:
						roster.issue = "第 %d 行编号可能存在精度损失，请把原始编号按文本填写" % line
						return
					value = value.lpad(widths.get(cell_style, 0), "0")
			if value.strip_edges():
				row[column] = value

	func _column(ref:String) -> int:
		var number := 0
		for ch in ref:
			var digit := ch.unicode_at(0) - 64
			if digit < 1 or digit > 26:
				break
			number = number * 26 + digit
			if number > 16384:
				return -1
		return number - 1
