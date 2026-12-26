extends RefCounted

const Portraits = preload("res://scripts/portraits.gd")
const COUNT := 1000
const PRIZES = ["特等奖", "一等奖", "二等奖", "三等奖"]
const ENGLISH = ["GRAND PRIZE", "FIRST PRIZE", "SECOND PRIZE", "THIRD PRIZE"]
const TEAMS = ["研发中心", "产品设计部", "市场部", "客户成功部", "运营中心", "人力资源部", "财务部", "销售中心"]
var people := []
var remaining := []
var records := []
var prize := 0
var winner := -1
var issue := ""

func _init(path:String=""):
	if path.is_empty():
		samples()
	else:
		issue = read_csv(path)
		if issue:
			people.clear()
			return
	remaining=range(people.size())
	remaining.shuffle()

func samples():
	var family := "陈林李王杨苏许张周罗袁郑赵谢吴宋韩方唐肖叶黄何徐江白孙冯高胡顾吕梁齐郭刘卢陆秦程"
	var men := "知远 星野 亦然 宇航 思源 子墨 沐阳 泽宇 景行 明轩 逸飞 文博 星辰".split(" ")
	var women := "雨桐 晨曦 嘉宁 云舒 清扬 诗涵 予安 书言 梦琪 若晴 一诺 佳怡 雨霏".split(" ")
	for id in COUNT:
		var n := ((id/2)*337 + 42) % (COUNT/2)
		var code := "%04d"%(id+1)
		var sex := "男" if id%2==0 else "女"
		var given := men if sex=="男" else women
		people.append({"code":code,"title":family[n%family.length()]+given[n/family.length()],
			"team":TEAMS[(id*11+id/11)%TEAMS.size()],"sex":sex,"actor":Portraits.choose(code,sex)})

func read_csv(path:String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file==null:
		return "无法打开员工名单"
	var header := file.get_csv_line()
	for i in header.size():
		header[i] = header[i].trim_prefix("\ufeff").strip_edges()
	if not header.has("工号") or not header.has("姓名"):
		return "缺少工号或姓名列"
	var used := {}
	var line := 1
	while file.get_position()<file.get_length():
		var row := file.get_csv_line()
		line+=1
		if row.size()==1 and row[0].strip_edges().is_empty():
			continue
		var fields := {}
		for i in mini(header.size(),row.size()):
			fields[header[i]]=row[i].strip_edges()
		var code:String = fields.get("工号","")
		var title:String = fields.get("姓名","")
		var team:String = fields.get("部门","")
		var sex:String = fields.get("性别","")
		var selection:String = fields.get("角色编号","")
		if not code or not title or used.has(code):
			return "第 %d 行缺少姓名、工号或工号重复"%line
		if sex not in ["男","女",""]:
			return "第 %d 行性别请填写男、女或留空"%line
		var actor := Portraits.choose(code,sex)
		if selection:
			actor = selection.to_int()-1
			if not selection.is_valid_int() or actor<0 or actor>=Portraits.TOTAL:
				return "第 %d 行角色编号应为 1 至 48"%line
			if sex and Portraits.gender(actor)!=sex:
				return "第 %d 行角色与性别不匹配"%line
		used[code]=true
		people.append({"code":code,"title":title,"team":team,"sex":sex,"actor":actor})
	if people.is_empty() or people.size()>1024:
		return "名单人数应为 1 至 1024"
	return ""

func pick():
	if remaining.is_empty():
		return
	winner = remaining.pop_back()
	records.push_front({"id":winner,"rank":prize,"prize":PRIZES[prize],"actor":people[winner].actor})
