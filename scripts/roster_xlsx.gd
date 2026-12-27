extends RefCounted

const Files = preload("res://scripts/event_files.gd")
const MAX_PEOPLE := 32768
const SIZE_ERROR := "Excel 文件最多 8 MB、解压后 32 MB，最多 128 份名单、共 32,768 人。请分批操作。"
const WRITE_ERROR := "无法生成 Excel 文件，请检查可用空间与写入权限"
const XML := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
const SCHEMA := "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
const REL := "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
const RELS := '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
const MIME := "application/vnd.openxmlformats-officedocument.spreadsheetml."
const CUSTOM := "docProps/custom.xml"
const TITLE_PREFIX := "NOVA.Title."
const STYLES := """<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<fonts count="2">
 <font><sz val="11"/><color rgb="FF1D3149"/><name val="Microsoft YaHei"/></font>
 <font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Microsoft YaHei"/></font>
</fonts>
<fills count="4">
 <fill><patternFill patternType="none"/></fill>
 <fill><patternFill patternType="gray125"/></fill>
 <fill><patternFill patternType="solid"><fgColor rgb="FF203758"/><bgColor indexed="64"/></patternFill></fill>
 <fill><patternFill patternType="solid"><fgColor rgb="FFF0F6FC"/><bgColor indexed="64"/></patternFill></fill>
</fills>
<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="4">
 <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
 <xf numFmtId="49" fontId="1" fillId="2" borderId="0" xfId="0" applyFill="1" applyFont="1" applyAlignment="1"><alignment vertical="center" indent="1" horizontal="left"/></xf>
 <xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment vertical="center" indent="1" horizontal="left"/></xf>
 <xf numFmtId="49" fontId="0" fillId="3" borderId="0" xfId="0" applyNumberFormat="1" applyFill="1" applyAlignment="1"><alignment vertical="center" indent="1" horizontal="left"/></xf>
</cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>"""

# ZIPReader and ZIPPacker need a local path, including on Web's in-memory FS.
static func _temporary() -> String:
	var folder := "/tmp" if OS.has_feature("web") else OS.get_cache_dir()
	if not DirAccess.dir_exists_absolute(folder):
		DirAccess.make_dir_recursive_absolute(folder)
	return folder.path_join("nova-" + Crypto.new().generate_random_bytes(16).hex_encode() + ".xlsx")

static func encode(rosters:Array) -> Dictionary:
	if rosters.is_empty() or rosters.size() > Files.Workbook.MAX_SHEETS:
		return {"issue":SIZE_ERROR, "bytes":PackedByteArray()}
	var total := 0
	for item in rosters:
		total += item.people.size()
		if item.people.is_empty() or item.people.size() > Files.MAX_PEOPLE or total > MAX_PEOPLE:
			return {"issue":SIZE_ERROR, "bytes":PackedByteArray()}
	var path := _temporary()
	var issue := _write(path, rosters)
	var data := PackedByteArray()
	if not issue:
		var file := FileAccess.open(path, FileAccess.READ)
		if not file or not file.get_length():
			issue = WRITE_ERROR
		elif file.get_length() > Files.MAX_BYTES:
			issue = SIZE_ERROR
		else:
			data = file.get_buffer(file.get_length())
			if data.size() != file.get_length():
				issue = WRITE_ERROR
		if file:
			file.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return {"issue":issue, "bytes":PackedByteArray() if issue else data}

# Excel counts UTF-16 units, disallows an apostrophe at either end, and
# compares names without regard to case. Store aliases only when necessary.
static func _tab_name(title:String, used:Dictionary) -> String:
	var base := ""
	for ch in title:
		base += "·" if ch in ":\\/?*[]" else ch
	if base.to_lower() in ["history", "历史记录"]:
		base += "·"
	var n := 1
	while true:
		var suffix := "" if n == 1 else " (%d)" % n
		var tab := ""
		var units := suffix.length()
		for ch in base:
			units += 2 if ch.unicode_at(0) > 65535 else 1
			if units > 31:
				break
			tab += ch
		tab = tab.strip_edges()
		if tab.begins_with("'"):
			tab = "’" + tab.substr(1)
		if tab.ends_with("'"):
			tab = tab.left(-1) + "’"
		tab += suffix
		if not used.has(tab.to_lower()):
			used[tab.to_lower()] = true
			return tab
		n += 1
	return ""

static func _write(path:String, rosters:Array) -> String:
	var book := '<workbook xmlns="%s" xmlns:r="%s"><bookViews><workbookView/></bookViews><sheets>' % [SCHEMA, REL]
	var root := RELS + '<Relationship Id="rId1" Type="%s/officeDocument" Target="xl/workbook.xml"/>' % REL
	var links := RELS + '<Relationship Id="styles" Type="%s/styles" Target="styles.xml"/>' % REL
	var types := '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
	types += '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
	types += '<Default Extension="xml" ContentType="application/xml"/>'
	types += '<Override PartName="/xl/workbook.xml" ContentType="%ssheet.main+xml"/>' % MIME
	types += '<Override PartName="/xl/styles.xml" ContentType="%sstyles+xml"/>' % MIME
	var used := {}
	var properties := ""
	for i in rosters.size():
		var title:String = rosters[i].title
		var tab := _tab_name(title, used)
		var id := i + 1
		book += '<sheet name="%s" sheetId="%d" r:id="rId%d"/>' % [tab.xml_escape(true), id, id]
		links += '<Relationship Id="rId%d" Type="%s/worksheet" Target="worksheets/sheet%d.xml"/>' % [id, REL, id]
		types += '<Override PartName="/xl/worksheets/sheet%d.xml" ContentType="%sworksheet+xml"/>' % [id, MIME]
		if tab != title:
			properties += '<property fmtid="{D5CDD505-2E9C-101B-9397-08002B2CF9AE}" pid="%d" name="%s"><vt:lpwstr>%s</vt:lpwstr></property>' % [
				id+1, TITLE_PREFIX + tab.xml_escape(true), title.xml_escape()]
	var parts := {"xl/workbook.xml":book + "</sheets></workbook>", "xl/styles.xml":STYLES,
		"xl/_rels/workbook.xml.rels":links + "</Relationships>"}
	if properties:
		root += '<Relationship Id="rId2" Type="%s/custom-properties" Target="%s"/>' % [REL, CUSTOM]
		types += '<Override PartName="/%s" ContentType="application/vnd.openxmlformats-officedocument.custom-properties+xml"/>' % CUSTOM
		parts[CUSTOM] = '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/custom-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">' + properties + "</Properties>"
	parts["_rels/.rels"] = root + "</Relationships>"
	parts["[Content_Types].xml"] = types + "</Types>"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return WRITE_ERROR
	var size := 0
	var issue := ""
	# Only one worksheet is materialised at a time.
	var paths := parts.keys()
	for i in rosters.size():
		paths.append("xl/worksheets/sheet%d.xml" % (i+1))
	for i in paths.size():
		var part:String = parts[paths[i]] if i < parts.size() else _sheet(rosters[i-parts.size()].people)
		var bytes := (XML + part).to_utf8_buffer()
		size += bytes.size()
		if size > Files.Workbook.MAX_UNPACKED:
			issue = SIZE_ERROR
			break
		if zip.start_file(paths[i]) != OK or zip.write_file(bytes) != OK or zip.close_file() != OK:
			issue = WRITE_ERROR
			break
	if zip.close() != OK and not issue:
		issue = WRITE_ERROR
	return issue

static func _sheet(people:Array) -> String:
	var paired := people.any(func(person): return person.has("other_actor"))
	var area := "A1:%s%d" % ["F" if paired else "E", people.size()+1]
	var rows := PackedStringArray()
	rows.append('<worksheet xmlns="%s"><dimension ref="%s"/>' % [SCHEMA, area])
	rows.append('<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>')
	rows.append('<sheetFormatPr defaultRowHeight="23"/><cols>')
	var widths := [25, 22, 28, 13, 17]
	if paired:
		widths.append(19)
	for j in widths.size():
		rows.append('<col min="%d" max="%d" width="%d" customWidth="1" style="2"/>' % [j+1, j+1, widths[j]])
	rows.append("</cols><sheetData>")
	for i in people.size()+1:
		var fields := Files.COLUMNS
		if i:
			var person:Dictionary = people[i-1]
			fields = [person.code, person.title, "、".join(person.tags), person.sex, "%02d" % (person.actor+1)]
			if paired:
				fields.append("%02d" % (person.other_actor+1) if person.has("other_actor") else "")
		elif paired:
			fields = Files.COLUMNS + [Files.OTHER_ROLE]
		var row := '<row r="%d" ht="%d" customHeight="1">' % [i+1, 23 if i else 28]
		for j in fields.size():
			# Explicit inline strings keep leading zeroes and formula-like input literal.
			row += '<c r="%s%d" s="%d" t="inlineStr"><is><t>%s</t></is></c>' % [
				"ABCDEF"[j], i+1, 2+(i-1)%2 if i else 1, fields[j].xml_escape()]
		rows.append(row + "</row>")
	rows.append('</sheetData><autoFilter ref="%s"/></worksheet>' % area)
	return "".join(rows)

static func decode(data:PackedByteArray) -> Dictionary:
	if data.is_empty():
		return {"issue":"Excel 文件为空", "rosters":[]}
	if data.size() > Files.MAX_BYTES:
		return {"issue":SIZE_ERROR, "rosters":[]}
	var path := _temporary()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return {"issue":WRITE_ERROR, "rosters":[]}
	var ok := file.store_buffer(data)
	file.close()
	var book := Files.Workbook.new()
	var target := Files.Roster.new()
	var result := {"issue":WRITE_ERROR, "rosters":[]}
	if ok and book.open(path, data, target, true):
		result = _read(book)
		book.archive.close()
	elif target.issue:
		result.issue = target.issue
	DirAccess.remove_absolute(path)
	return result

static func _read(book:Files.Workbook) -> Dictionary:
	var rosters := []
	var total := 0
	var report := Files.ImportReport.new()
	var titles := _original_titles(book.archive)
	for sheet in book.sheets:
		var roster := Files.Roster.new(Files.LIBRARY)
		roster.report = report
		book.read_sheet(sheet, roster)
		var result := roster.result()
		if result.issue:
			return {"issue":"「%s」%s" % [sheet.title, result.issue], "rosters":[]}
		total += result.people.size()
		if total > MAX_PEOPLE:
			return {"issue":SIZE_ERROR, "rosters":[]}
		var title:String = titles.get(sheet.title, sheet.title)
		rosters.append({"title":title.strip_edges(), "people":result.people})
	return {"issue":"", "rosters":rosters, "report":report}

# Keeping the occasional original name in a standard custom property avoids
# extra cells or tabs. A renamed tab no longer matches and uses its new name.
static func _original_titles(archive:ZIPReader) -> Dictionary:
	var names := {}
	if not archive.file_exists(CUSTOM):
		return names
	var xml := XMLParser.new()
	if xml.open_buffer(archive.read_file(CUSTOM)) != OK:
		return names
	var key := ""
	while xml.read() == OK:
		if xml.get_node_type() == XMLParser.NODE_ELEMENT and xml.get_node_name() == "property":
			var name := xml.get_named_attribute_value_safe("name")
			key = name.trim_prefix(TITLE_PREFIX) if name.begins_with(TITLE_PREFIX) else ""
		elif key and xml.get_node_type() == XMLParser.NODE_TEXT:
			var value := xml.get_node_data()
			if value.length() <= 32 and value.strip_escapes().strip_edges() == value and value:
				names[key] = value
				key = ""
	return names
