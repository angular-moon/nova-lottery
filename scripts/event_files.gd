extends RefCounted

const Portraits = preload("res://scripts/portraits.gd")
const COLUMNS := ["工号", "姓名", "部门", "性别", "角色编号"]
const MAX_PEOPLE := 1024
const MAX_BYTES := 8 * 1024 * 1024

static func read_roster(path:String, role_theme:=Portraits.NOVA) -> Dictionary:
	var roster := Roster.new()
	roster.role_theme=role_theme
	var ext := path.get_extension().to_lower()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		roster.issue = "无法读取名单，请检查文件是否存在且允许读取"
	elif file.get_length() == 0:
		roster.issue = "名单文件为空"
	elif file.get_length() > MAX_BYTES:
		roster.issue = "名单文件超过 8 MB，请只保留员工表，或另存为 UTF-8 CSV"
	elif ext == "csv":
		roster.read_csv(file)
	elif ext == "xlsx":
		Workbook.new().read(path, file, roster)
	else:
		roster.issue = "请选择 .xlsx 文件或 UTF-8 编码的 .csv 文件"
	if roster.issue.is_empty() and roster.people.is_empty():
		roster.issue = "请在首行写工号和姓名，在下方填写 1 至 1024 人"
	# Never return the valid prefix of an invalid roster.
	if roster.issue:
		return {"people":[], "issue":roster.issue}
	# An original 01–48 assignment can be reused without mixing art styles.
	return {"people":Portraits.for_theme(roster.people,role_theme) if role_theme==Portraits.FANREN else roster.people, "issue":""}

static func write_template(path:String, role_theme:=Portraits.NOVA) -> String:
	if role_theme==Portraits.FANREN:
		return _save(path, [
			COLUMNS,
			["0012", "苏知远", "研发中心", "男", "49"],
			["0013", "林雨桐", "设计中心", "女", "50"],
			["0014", "何云舒", "运营中心", "女", "51"],
			["0015", "叶星辰", "产品部", "", "52"],
		], 0)
	return _save(path, [
		COLUMNS,
		["0012", "苏知远", "研发中心", "男", "01"],
		["0013", "林雨桐", "设计中心", "女", "05"],
		["0014", "何沐阳", "运营中心", "男", ""],
		["0015", "叶星辰", "产品部", "", ""],
	], 0)

static func write_results(path:String, event:Dictionary) -> String:
	var rows := [["活动", "开奖时间", "轮次", "奖项", "奖品", "工号", "姓名", "部门", "角色编号", "状态", "作废时间", "作废原因"]]
	for rec in event.records:
		var person:Dictionary = event.people[int(rec.id)]
		var prize:Dictionary = event.prizes[int(rec.rank)]
		var reason:String = rec.get("void_reason", "")
		var void_at:String = rec.get("void_at", "")
		var valid := reason.is_empty() and void_at.is_empty()
		rows.append([event.title, rec.at, int(rec.round), prize.name, prize.gift,
			person.code, person.title, person.team, int(person.actor) + 1,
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

class Roster:
	var role_theme:=Portraits.NOVA
	var columns := {}
	var people := []
	var issue := ""
	var used := {}

	func read_csv(file:FileAccess):
		var data := file.get_buffer(file.get_length())
		var bom := 3 if data.slice(0, 3) == PackedByteArray([239, 187, 191]) else 0
		var bytes := data.slice(bom)
		if bytes.has(0) or bytes.get_string_from_utf8().to_utf8_buffer() != bytes:
			issue = "CSV 编码不正确，请在 Excel 中另存为 CSV UTF-8（逗号分隔）"
			return
		file.seek(bom)
		var index := 0
		var width := 0
		while file.get_position() < file.get_length() and not issue:
			index += 1
			var cells := _csv_row(file.get_line(), index)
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
	# instead of letting the parser consume the next employee's row.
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

	func add_row(row:Dictionary, index:int):
		if row.is_empty():
			return
		if columns.is_empty():
			for i in row:
				var name:String = row[i].strip_edges()
				if name in COLUMNS:
					if columns.has(name):
						issue = "第 %d 行表头重复，发现多个「%s」列" % [index, name]
						return
					columns[name] = i
			if not columns.has("工号") or not columns.has("姓名"):
				issue = "第 %d 行缺少工号或姓名列，请使用名单模板" % index
			return
		if people.size() >= MAX_PEOPLE:
			issue = "第 %d 行超出上限，名单最多支持 1024 人" % index
			return
		var fields := {}
		for name in COLUMNS:
			var value:String = row.get(columns.get(name, -1), "")
			if value.contains("\r") or value.contains("\n") or value.strip_escapes().strip_edges() != value.strip_edges():
				issue = "第 %d 行「%s」含有换行或控制字符" % [index, name]
				return
			fields[name] = value.strip_edges()
		var code:String = fields["工号"]
		var title:String = fields["姓名"]
		var team:String = fields["部门"]
		var sex:String = fields["性别"]
		var selected:String = fields["角色编号"]
		if not code or not title:
			issue = "第 %d 行缺少姓名或工号" % index
			return
		if code.length() > 64 or title.length() > 64 or team.length() > 128:
			issue = "第 %d 行内容过长，工号和姓名各限 64 字，部门限 128 字" % index
			return
		if used.has(code):
			issue = "第 %d 行工号与第 %d 行重复" % [index, used[code]]
			return
		if sex not in ["男", "女", ""]:
			issue = "第 %d 行性别请填写男、女或留空" % index
			return
		var actor := Portraits.choose(code, sex, role_theme)
		if selected:
			var limit:=Portraits.TOTAL+(Portraits.NAMES.size() if role_theme==Portraits.FANREN else 0)
			if not selected.is_valid_int() or selected.length() > 8 or selected.to_int() < 1 or selected.to_int() > limit:
				issue = "第 %d 行角色编号应为 1 至 %d" % [index,limit]
				return
			actor = selected.to_int() - 1
			if sex and Portraits.gender(actor) != sex:
				issue = "第 %d 行角色与性别不匹配" % index
				return
		used[code] = index
		people.append({"code":code, "title":title, "team":team, "sex":sex, "actor":actor})

# A small OOXML reader for the first worksheet. No macros, evaluation or
# external relationships are needed for reading literal employee records.
class Workbook:
	var archive := ZIPReader.new()
	var roster: Roster
	var strings := PackedStringArray()
	var widths := {}
	var sheet_id := ""
	var sheet_path := ""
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
		roster = target
		if not _check_size(file) or archive.open(path) != OK:
			roster.issue = "无法读取 Excel 文件，请移除加密、精简工作簿或另存为 UTF-8 CSV"
			return
		_parse("xl/workbook.xml", "workbook")
		_parse("xl/_rels/workbook.xml.rels", "Relationships")
		if archive.file_exists("xl/sharedStrings.xml"):
			_parse("xl/sharedStrings.xml", "sst")
		if archive.file_exists("xl/styles.xml"):
			_parse("xl/styles.xml", "styleSheet")
		if not roster.issue and not sheet_path.begins_with("xl/worksheets/"):
			roster.issue = "Excel 的第一个标签页需要是员工工作表"
		_parse(sheet_path, "worksheet")
		archive.close()

	# ZIPReader.read_file allocates the full entry. Inspect central directory
	# sizes before decompression, excluding multipart, ZIP64 and encrypted ZIPs.
	func _check_size(file:FileAccess) -> bool:
		var data := file.get_buffer(file.get_length())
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
			if data.decode_u16(offset + 8) & 1 or length > 12 * 1024 * 1024 or total > 32 * 1024 * 1024:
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
					_start(tag, parent, parser)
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

	func _start(tag:String, parent:String, xml:XMLParser):
		if tag == "sheet" and parent == "sheets" and not sheet_id:
			sheet_id = xml.get_named_attribute_value_safe("r:id")
		elif tag == "Relationship" and xml.get_named_attribute_value_safe("Id") == sheet_id:
			var target := xml.get_named_attribute_value_safe("Target")
			sheet_path = target.trim_prefix("/") if target.begins_with("/") else "xl/" + target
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
				if roster.columns.get("工号", -1) == column:
					if not value.is_valid_int() or value.length() > 15:
						roster.issue = "第 %d 行工号可能存在精度损失，请把原始工号按文本填写" % line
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
