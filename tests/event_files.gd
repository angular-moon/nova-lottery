extends SceneTree

const Files = preload("res://scripts/event_files.gd")
const Xlsx = preload("res://scripts/roster_xlsx.gd")
const Paths = preload("res://tests/paths.gd")
var base := Paths.temp("event-files") + "-"
var csv := base + "roster.csv"
var xlsx := base + "roster.xlsx"
var results := base + "records.csv"

func _initialize():
	var ok := check_csv() and check_edits() and check_cast() and check_workbook() and check_roster_xlsx() and check_results() and check_exported_ids()
	for path in [csv, xlsx, results]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if ok:
		print("PASS event CSV / Excel roster, input validation, template and result export")
		print("NOVA_TEST_DONE event_files")
	quit(0 if ok else 1)

func write_csv(text:String) -> Dictionary:
	var file := FileAccess.open(csv, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return Files.read_roster(csv)

func check_edits() -> bool:
	var original := write_csv("编号,姓名,标签,性别,角色编号\n0001,叶清,设计,女,05\n0003,张辰,,,").people as Array
	var added := Files.edit_person(original, 2, {"title":"  叶清 "})
	assert(not added.issue and added.people[2].code == "0002" and added.people[2].title == "叶清")
	var entry := {"title":"叶星", "code":"0001", "tags":" 星河组， 志愿者;甲；乙、星河组,  ,甲 ", "sex":"女", "role":"05"}
	var edited := Files.edit_person(original, 0, entry)
	assert(not edited.issue and edited.people[0].actor == 4 and edited.people[0].tags == ["星河组", "志愿者", "甲", "乙"])
	assert(edited.people[1] == original[1] and original.size() == 2 and original[0].title == "叶清")
	assert(Files.edit_person(original, 1, entry).issue.contains("重复"))
	for change in [{"title":" "}, {"code":""}, {"role":"01"}, {"role":"49"}, {"tags":"多\n行"}, {"tags":"长".repeat(129)}, {"tags":[1]}, {"sex":"x"}, {"code":"a".repeat(65)}]:
		var invalid := Files.edit_person(original, 0, entry.merged(change, true))
		assert(invalid.issue and invalid.people.is_empty())
	var names := Files.paste_roster("叶清\r\n\n张辰", original)
	assert(names.people[2].code == "0002" and names.people[3].code == "0004")
	var header := "编号\t姓名\t标签\n"
	assert(Files.paste_roster(header + "009\t宋清\t晨曦组、志愿者", original).people[2].tags == ["晨曦组", "志愿者"])
	assert(Files.paste_roster(header + "009\t宋清\n0001\t小星", original).issue.contains("重复"))
	assert(original.size() == 2 and Files.paste_roster(" \n", original).issue)
	var full:Array = Files.paste_roster("参与者\n".repeat(Files.MAX_PEOPLE)).people
	assert(Files.edit_person(full, full.size(), {"title":"超员"}).issue.contains("1024"))
	assert(Files.paste_roster("超员", full).issue.contains("1024"))
	assert(not Files.edit_person(full, 0, entry).issue)
	return true

func check_cast() -> bool:
	const Art=Files.Portraits
	assert(Files.write_template(csv,Art.FANREN)=="")
	assert(Files.read_roster(csv).issue)
	var themed:=Files.read_roster(csv,Art.FANREN)
	assert(themed.issue=="" and themed.people.size()==4)
	assert(themed.people[0].tags==["星河组","志愿者"])
	for i in 4:
		assert(themed.people[i].actor==Art.TOTAL+i)
	var rows:=[]
	for i in 4:
		rows.append({"id":i,"rank":0,"round":1,"at":"12:00"})
	assert(Files.write_results(results,{"title":"人界","people":themed.people,"prizes":[{"name":"金奖","gift":""}],"records":rows})=="")
	var file:=FileAccess.open(results,FileAccess.READ)
	file.get_csv_line()
	for i in 4:
		assert(file.get_csv_line()[8]==str(49+i))
	file.close()
	# Import every explicit Fanren ID, including all three slots on the last page.
	var csv_text:="编号,姓名,性别,角色编号\n"
	for id in range(49,108):
		var sex:=Art.gender(id-1)
		assert(sex in ["男","女"])
		csv_text+="P%d,测试%d,%s,%d\n"%[id,id,sex,id]
	assert(write_csv(csv_text).issue)
	var cast:=Files.read_roster(csv,Art.FANREN)
	assert(cast.issue=="" and cast.people.size()==59)
	var back:=Art.for_theme(Art.for_theme(cast.people,Art.NOVA),Art.FANREN)
	rows.clear()
	for i in cast.people.size():
		assert(cast.people[i].actor==48+i and back[i].actor==48+i)
		rows.append({"id":i,"rank":0,"round":i+1,"at":"12:00"})
	assert(Files.write_results(results,{"title":"人界","people":cast.people,"prizes":[{"name":"金奖","gift":""}],"records":rows})=="")
	file=FileAccess.open(results,FileAccess.READ)
	file.get_csv_line()
	for id in range(49,108):
		assert(file.get_csv_line()[8]==str(id))
	file.close()
	for row in ["1,甲,,108","2,乙,男,50","3,丙,女,49","4,丁,,0"]:
		write_csv("编号,姓名,性别,角色编号\n"+row)
		assert(Files.read_roster(csv,Art.FANREN).issue)
	assert(Files.write_template(csv)=="")
	var converted:=Files.read_roster(csv,Art.FANREN)
	assert(converted.issue=="" and converted.people.size()==4)
	for person in converted.people:
		assert(Art.matches(person.actor,Art.FANREN))
		if person.sex:
			assert(Art.gender(person.actor)==person.sex)
	var original:=Art.for_theme(converted.people,Art.NOVA)
	assert(original[0].actor==0 and original[1].actor==4)
	var edit := {"title":"新姓名", "code":converted.people[0].code, "sex":"男", "role":"49"}
	var changed := Files.edit_person(converted.people, 0, edit, Art.FANREN)
	assert(not changed.issue and changed.people[0].actor == 48 and changed.people[0].other_actor == 0)
	edit.sex = "女"
	edit.role = "107"
	changed = Files.edit_person(changed.people, 0, edit, Art.FANREN)
	assert(not changed.issue and changed.people[0].actor == 106 and not changed.people[0].has("other_actor"))
	var mixed := Files.paste_roster("编号\t姓名\t角色编号\n1\t甲\t01\n2\t乙\t107", [], Art.FANREN)
	assert(not mixed.issue and Art.matches(mixed.people[0].actor, Art.FANREN) and mixed.people[0].other_actor == 0)
	assert(mixed.people[1].actor == 106)
	assert(Art.matches(Files.paste_roster("丙", mixed.people, Art.FANREN).people[2].actor, Art.FANREN))
	assert(Files.paste_roster("编号\t姓名\t角色编号\n1\t甲\t108", [], Art.FANREN).issue)
	return true

func check_csv() -> bool:
	assert(Files.write_template(csv) == "")
	var roster := Files.read_roster(csv)
	assert(not roster.issue, roster.issue)
	assert(roster.people.size() == 4)
	assert(roster.people[0].code == "0012" and roster.people[1].actor == 4)
	assert(roster.people[3].sex == "")
	assert(Files.write_template(csv) == "")
	var two := write_csv('\ufeff"姓名",编号\n"叶,清",123\n\n陈星,abc')
	assert(two.people.size() == 2 and two.people[0].title == "叶,清")
	assert(two.people[1].tags == [] and two.people[1].code == "abc")
	assert(write_csv('编号,姓名\n01,"叶""清"').people[0].title == '叶"清')
	assert(write_csv('编号,姓名\n01,"叶清').issue.contains("引号"))
	assert(write_csv("编号,姓名\n01,测试,多余内容").issue.contains("列数"))
	for row in ["001,王五,,男,1", "002,,测试,,", "003,周三,,,49", "004,孙七,,女,01",
			"005,陆谨,,其他,", "006,林清,,,s", "007,测试,,,0", "008,姓名,标签,女,-1",
			"009,\"两行\n姓名\",,,", "010,"+"超".repeat(65)+",,,"]:
		var invalid := write_csv("编号,姓名,标签,性别,角色编号\n001,苏知远,星河组,男,01\n" + row + "\n")
		assert(invalid.issue.contains("第 3 行") and invalid.people.is_empty(), invalid.issue)
	assert(write_csv("姓名,编号,编号\na,1,2").issue.contains("重复"))
	assert(write_csv("姓名\n张三").issue.contains("缺少"))
	assert(not write_csv("编号,姓名\r\n").issue.is_empty())
	var sample := '\ufeff编号,姓名,标签,性别,角色编号\r\n\r\n0007,"林,夏","星""光,晨曦组",女,05'
	var memory := Files.read_csv_bytes(sample.to_utf8_buffer())
	assert(not memory.issue and memory == write_csv(sample))
	assert(memory.people[0] == {"code":"0007","title":"林,夏","tags":['星"光', "晨曦组"],"sex":"女","actor":4})
	var invalid_csv := Files.read_csv_bytes((sample + "\r\n0007,重复").to_utf8_buffer())
	assert(invalid_csv.issue.contains("第 4 行") and not invalid_csv.people)
	assert(Files.read_csv_bytes(PackedByteArray()).issue)
	assert(Files.read_csv_bytes(PackedByteArray([65, 0, 66])).issue.contains("UTF-8"))
	var names := "编号,姓名\n"
	for i in 1024:
		names += "%04d,参与者%d\n" % [i, i]
	assert(write_csv(names).people.size() == 1024)
	assert(write_csv(names + "1024,超员\n").issue.contains("1024"))
	assert(Files.read_roster(base + "no.xlsx").people.is_empty())
	return true

func workbook(sheet_data:String, with_sst := true, other := "") -> Dictionary:
	var package := ZIPPacker.new()
	assert(package.open(xlsx) == OK)
	var parts := {
		"xl/workbook.xml": '<workbook xmlns:r="rel"><sheets><sheet name="名单" r:id="rId2"/><sheet name="另表" r:id="rId1"/></sheets></workbook>',
		"xl/_rels/workbook.xml.rels": '<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Target="/xl/worksheets/sheet2.xml"/></Relationships>',
		"xl/worksheets/sheet1.xml": '<worksheet><sheetData>' + other + '</sheetData></worksheet>',
		"xl/worksheets/sheet2.xml": '<worksheet><sheetData>' + sheet_data + '</sheetData></worksheet>',
		"xl/styles.xml": '<styleSheet><numFmts><numFmt numFmtId="167" formatCode="00000"/></numFmts><cellXfs><xf numFmtId="0"/><xf numFmtId="167"/></cellXfs></styleSheet>',
	}
	if with_sst:
		parts["xl/sharedStrings.xml"] = '<sst><si><t>编号</t></si><si><t>姓名</t></si><si><r><t>宋</t></r><r><t>清</t></r></si></sst>'
	for name in parts:
		assert(package.start_file(name) == OK)
		assert(package.write_file(parts[name].to_utf8_buffer()) == OK)
		assert(package.close_file() == OK)
	assert(package.close() == OK)
	return Files.read_roster(xlsx)

func check_workbook() -> bool:
	var header := '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="D1" t="s"><v>1</v></c></row>'
	var first := '<row r="4"><c r="A4" t="n" s="1"><v>73</v></c><c r="D4" t="s"><v>2</v></c></row>'
	var second := '<row r="6"><c r="A6" t="inlineStr"><is><t>0045</t></is></c><c r="D6" t="inlineStr"><is><t>林沐&amp;杨</t></is></c></row>'
	var roster := workbook(header + first + second)
	assert(not roster.issue, roster.issue)
	assert(roster.people.size() == 2)
	assert(roster.people[0].code == "00073" and roster.people[0].title == "宋清")
	assert(roster.people[1].code == "0045" and roster.people[1].title == "林沐&杨")
	assert(not workbook(header + second, true, header + first).issue)
	var sheets := Xlsx.decode(FileAccess.get_file_as_bytes(xlsx))
	assert(not sheets.issue and sheets.rosters.size() == 2)
	assert(sheets.rosters[0].title == "名单" and sheets.rosters[0].people == [roster.people[1]])
	assert(sheets.rosters[1].title == "另表" and sheets.rosters[1].people == [roster.people[0]])
	# No code column, non-contiguous rows and two independent number sequences.
	var titles := '<row r="1"><c r="D1" t="s"><v>1</v></c></row>'
	var name_only := '<row r="4"><c r="D4" t="s"><v>2</v></c></row>'
	workbook(titles + name_only + name_only.replace("4","7"), true, titles + name_only)
	var imported := Xlsx.decode(FileAccess.get_file_as_bytes(xlsx))
	assert(not imported.issue and imported.report.missing_codes == 3)
	assert(imported.rosters[0].people[1].code == "0002" and imported.rosters[1].people[0].code == "0001")
	assert(imported.report.source_rows[0] == PackedInt32Array([4,7]))
	# A formula in the last tab blocks the entire library import, but not the draft.
	assert(not workbook(header + second, true, header + first.replace("<v>73", "<f>11+62</f><v>73")).issue)
	var failed := Xlsx.decode(FileAccess.get_file_as_bytes(xlsx))
	assert(failed.issue.contains("另表") and failed.issue.contains("公式") and not failed.rosters)
	var inline_header := '<row><c r="A1" t="inlineStr"><is><t>&#32534;&#21495;</t></is></c><c r="D1" t="inlineStr"><is><t>姓名</t></is></c></row>'
	assert(workbook(inline_header + second, false).people.size() == 1)
	assert(workbook(header + first + second.replace("0045", "00073")).issue.contains("第 6 行"))
	assert(workbook(header + first.replace("<v>73", "<f>11+62</f><v>73")).issue.contains("公式"))
	assert(workbook(header + first.replace(">73<", ">1.23E+19<")).issue.contains("编号"))
	assert(workbook(header + first.replace(">2<", ">10<")).issue.contains("索引"))
	var file := FileAccess.open(xlsx, FileAccess.WRITE)
	file.store_string("invalid")
	file.close()
	assert(not Files.read_roster(xlsx).issue.is_empty())
	return true

func check_roster_xlsx() -> bool:
	var people := [{"code":"0007","title":"林<夏>","tags":["嘉宾 & 主持", "星河组"],"sex":"男","actor":0},
		{"code":"=1+2","title":"@叶清","tags":[],"sex":"","actor":47},
		{"code":"00012345678901234567890","title":"=A1","tags":["晨曦组"],"sex":"女","actor":4}]
	var rosters := [{"title":"产品组","people":people}]
	var single := Xlsx.encode(rosters)
	assert(not single.issue, single.issue)
	assert(Xlsx.decode(single.bytes).rosters == rosters)
	for name in ["研/发", "研·发", "周年".repeat(16), "O'Neil & 合作方", "History", "'[A]:?*\\'", "ABC", "abc"]:
		rosters.append({"title":name,"people":[people[1]]})
	var output := Xlsx.encode(rosters)
	assert(not output.issue, output.issue)
	var path := "res://.tmp/tests/roster-sample.xlsx" if "--xlsx-sample" in OS.get_cmdline_user_args() else xlsx
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file and file.store_buffer(output.bytes))
	file.close()
	assert(Files.read_roster(path).people == people)
	var zip := ZIPReader.new()
	assert(zip.open(path) == OK)
	var sheet := zip.read_file("xl/worksheets/sheet1.xml").get_string_from_utf8()
	assert('state="frozen"' in sheet and 't="inlineStr"' in sheet and "<f>" not in sheet)
	zip.close()
	var decoded := Xlsx.decode(output.bytes)
	assert(not decoded.issue, decoded.issue)
	assert(decoded.rosters == rosters, str(decoded.rosters))
	assert(Xlsx.encode([]).issue and Xlsx.decode("not xlsx".to_utf8_buffer()).issue)
	var many := []
	for i in 128:
		many.append({"title":"第 %d 组" % i, "people":[people[0]]})
	assert(Xlsx.decode(Xlsx.encode(many).bytes).rosters == many)
	many.append(rosters[0])
	assert(Xlsx.encode(many).issue)
	many.resize(33)
	many.fill({"title":"全员","people":Files.paste_roster("参与者\n".repeat(1024)).people})
	assert(Xlsx.encode(many).issue)
	print("PASS Excel roster transfers, tab order, original names, literal text, roles and limits")
	return true

func check_results() -> bool:
	var data := {
		"title": "星耀盛典",
		"people": [{"code":"0007","title":"=1+1","tags":["星河组","志愿者"],"actor":0}, {"code":"0008","title":"叶初","tags":["晨曦组"],"actor":5}],
		"prizes": [{"name":"奖项","gift":"奖品"}],
		"records": [
			{"id":0,"rank":0,"at":"12:30","round":1,"void_reason":"  +无效","void_at":"12:32"},
			{"id":1,"rank":0,"at":"12:33","round":2,"void_reason":"","void_at":""}
		]
	}
	assert(Files.write_results(base+"results.xls", data) != "")
	assert(Files.write_results(results, data) == "")
	var file := FileAccess.open(results, FileAccess.READ)
	assert(file.get_buffer(3) == PackedByteArray([239,187,191]))
	var header := file.get_csv_line()
	var first := file.get_csv_line()
	var second := file.get_csv_line()
	assert(header[5] == "编号" and header[7] == "标签")
	assert(header.size() == 12 and first.size() == 12 and second.size() == 12)
	assert(first[5].strip_edges() == "0007" and first[6] == "'=1+1" and first[7] == "星河组、志愿者")
	assert(first[9] == "作废" and first[10] == "12:32" and first[11] == "'+无效")
	assert(second[9] == "有效" and second[8] == "6" and second[2] == "2")
	return true

func check_exported_ids() -> bool:
	var codes := ["+001", "'+001", "''+001", "=", "-7", "@abc", "＝x", "＋8", "－9", "＠a",
		"001", "12345678901234567890", "1/2", "2026-01", "ABC", "'ABC", "'"]
	var input := "编号,姓名\n"
	var records := []
	for i in codes.size():
		input += codes[i] + ",测试\n"
		records.append({"id":i, "rank":0, "at":"12:30", "round":i+1})
	var roster := write_csv(input)
	assert(not roster.issue and roster.people.size() == codes.size())
	var data := {"title":"编号核对", "people":roster.people, "records":records, "prizes":[{"name":"奖项","gift":""}]}
	assert(not Files.write_results(results, data))
	var file := FileAccess.open(results, FileAccess.READ)
	file.get_csv_line()
	var seen := {}
	for original in codes:
		var encoded := file.get_csv_line()[5]
		assert(not seen.has(encoded))
		seen[encoded] = true
		assert(encoded[0] not in "=+-@＝＋－＠")
		var restored := encoded.substr(1) if encoded[0] in ["'", "\t"] else encoded
		assert(restored == original)
	return true
