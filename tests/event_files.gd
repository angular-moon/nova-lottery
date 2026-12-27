extends SceneTree

const Files = preload("res://scripts/event_files.gd")
const Paths = preload("res://tests/paths.gd")
var base := Paths.temp("event-files") + "-"
var csv := base + "roster.csv"
var xlsx := base + "roster.xlsx"
var results := base + "records.csv"

func _initialize():
	var ok := check_csv() and check_cast() and check_workbook() and check_results() and check_exported_ids()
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

func check_cast() -> bool:
	const Art=Files.Portraits
	assert(Files.write_template(csv,Art.FANREN)=="")
	assert(Files.read_roster(csv).issue)
	var themed:=Files.read_roster(csv,Art.FANREN)
	assert(themed.issue=="" and themed.people.size()==4)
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
	var csv_text:="工号,姓名,性别,角色编号\n"
	for id in range(49,108):
		var sex:=Art.gender(id-1)
		assert(sex in ["男","女"])
		csv_text+="EMP%d,测试%d,%s,%d\n"%[id,id,sex,id]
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
		write_csv("工号,姓名,性别,角色编号\n"+row)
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
	return true

func check_csv() -> bool:
	assert(Files.write_template(csv) == "")
	var roster := Files.read_roster(csv)
	assert(not roster.issue, roster.issue)
	assert(roster.people.size() == 4)
	assert(roster.people[0].code == "0012" and roster.people[1].actor == 4)
	assert(roster.people[3].sex == "")
	assert(Files.write_template(csv) == "")
	var two := write_csv('\ufeff"姓名",工号\n"叶,清",123\n\n陈星,abc')
	assert(two.people.size() == 2 and two.people[0].title == "叶,清")
	assert(two.people[1].team == "" and two.people[1].code == "abc")
	assert(write_csv('工号,姓名\n01,"叶""清"').people[0].title == '叶"清')
	assert(write_csv('工号,姓名\n01,"叶清').issue.contains("引号"))
	assert(write_csv("工号,姓名\n01,测试,多余内容").issue.contains("列数"))
	for row in ["001,王五,,男,1", "002,,测试,,", "003,周三,,,49", "004,孙七,,女,01",
			"005,陆谨,,其他,", "006,林清,,,s", "007,测试,,,0", "008,姓名,部门,女,-1",
			"009,\"两行\n姓名\",,,", "010,"+"超".repeat(65)+",,,"]:
		var invalid := write_csv("工号,姓名,部门,性别,角色编号\n001,苏知远,销售部,男,01\n" + row + "\n")
		assert(invalid.issue.contains("第 3 行") and invalid.people.is_empty(), invalid.issue)
	assert(write_csv("姓名,工号,工号\na,1,2").issue.contains("重复"))
	assert(write_csv("姓名\n张三").issue.contains("缺少"))
	assert(not write_csv("工号,姓名\r\n").issue.is_empty())
	var names := "工号,姓名\n"
	for i in 1024:
		names += "%04d,员工%d\n" % [i, i]
	assert(write_csv(names).people.size() == 1024)
	assert(write_csv(names + "1024,超员\n").issue.contains("1024"))
	assert(Files.read_roster(base + "no.xlsx").people.is_empty())
	return true

func workbook(sheet_data:String, with_sst := true) -> Dictionary:
	var package := ZIPPacker.new()
	assert(package.open(xlsx) == OK)
	var parts := {
		"xl/workbook.xml": '<workbook xmlns:r="rel"><sheets><sheet name="名单" r:id="rId2"/><sheet name="另表" r:id="rId1"/></sheets></workbook>',
		"xl/_rels/workbook.xml.rels": '<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Target="/xl/worksheets/sheet2.xml"/></Relationships>',
		"xl/worksheets/sheet1.xml": '<worksheet><sheetData/></worksheet>',
		"xl/worksheets/sheet2.xml": '<worksheet><sheetData>' + sheet_data + '</sheetData></worksheet>',
		"xl/styles.xml": '<styleSheet><numFmts><numFmt numFmtId="167" formatCode="00000"/></numFmts><cellXfs><xf numFmtId="0"/><xf numFmtId="167"/></cellXfs></styleSheet>',
	}
	if with_sst:
		parts["xl/sharedStrings.xml"] = '<sst><si><t>工号</t></si><si><t>姓名</t></si><si><r><t>宋</t></r><r><t>清</t></r></si></sst>'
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
	var inline_header := '<row><c r="A1" t="inlineStr"><is><t>&#24037;&#21495;</t></is></c><c r="D1" t="inlineStr"><is><t>姓名</t></is></c></row>'
	assert(workbook(inline_header + second, false).people.size() == 1)
	assert(workbook(header + first + second.replace("0045", "00073")).issue.contains("第 6 行"))
	assert(workbook(header + first.replace("<v>73", "<f>11+62</f><v>73")).issue.contains("公式"))
	assert(workbook(header + first.replace(">73<", ">1.23E+19<")).issue.contains("工号"))
	assert(workbook(header + first.replace(">2<", ">10<")).issue.contains("索引"))
	var file := FileAccess.open(xlsx, FileAccess.WRITE)
	file.store_string("invalid")
	file.close()
	assert(not Files.read_roster(xlsx).issue.is_empty())
	return true

func check_results() -> bool:
	var data := {
		"title": "星耀盛典",
		"people": [{"code":"0007","title":"=1+1","team":"设计,研发","actor":0}, {"code":"0008","title":"叶初","team":"市场","actor":5}],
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
	assert(header.size() == 12 and first.size() == 12 and second.size() == 12)
	assert(first[5].strip_edges() == "0007" and first[6] == "'=1+1" and first[7] == "设计,研发")
	assert(first[9] == "作废" and first[10] == "12:32" and first[11] == "'+无效")
	assert(second[9] == "有效" and second[8] == "6" and second[2] == "2")
	return true

func check_exported_ids() -> bool:
	var codes := ["+001", "'+001", "''+001", "=", "-7", "@abc", "＝x", "＋8", "－9", "＠a",
		"001", "12345678901234567890", "1/2", "2026-01", "ABC", "'ABC", "'"]
	var input := "工号,姓名\n"
	var records := []
	for i in codes.size():
		input += codes[i] + ",测试\n"
		records.append({"id":i, "rank":0, "at":"12:30", "round":i+1})
	var roster := write_csv(input)
	assert(not roster.issue and roster.people.size() == codes.size())
	var data := {"title":"工号核对", "people":roster.people, "records":records, "prizes":[{"name":"奖项","gift":""}]}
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
