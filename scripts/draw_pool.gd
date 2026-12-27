extends RefCounted

const Portraits = preload("res://scripts/portraits.gd")
const COUNT := 1000
const DEFAULT_NAMES := ["特等奖", "一等奖", "二等奖", "三等奖"]
var PRIZES := DEFAULT_NAMES.duplicate()
var tiers := [0,1,2,3]
var enabled: Array[bool] = []
var tier:int:
	get: return tiers[prize]
const GROUPS = ["星河组", "晨曦组", "星辰组", "月光组", "流星组", "极光组", "云海组", "晴空组"]
var people := []
var candidates_by_rank := []
var remaining := []:
	get:
		# Standalone demos use a single shuffled list.
		return candidates_by_rank[prize] if candidates_by_rank else remaining
var records := []
var prize := 0
var winner := -1
var issue := ""

func is_enabled(rank:int) -> bool:
	# Standalone demos have no quota restrictions.
	return enabled.is_empty() or enabled[rank]

func prize_for_style(style:int) -> int:
	if tier == style and is_enabled(prize):
		return prize
	for rank in tiers.size():
		if tiers[rank] == style and is_enabled(rank):
			return rank
	return -1

func _init(path:String="", roster:Array=[]):
	if not roster.is_empty():
		people=roster
		remaining=range(people.size())
		return
	if path.is_empty():
		samples()
	else:
		var result:=preload("res://scripts/event_files.gd").read_roster(path)
		people=result.people
		issue=result.issue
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
		var tags := [GROUPS[(id*11+id/11)%GROUPS.size()]]
		if id%5==0:
			tags.append("志愿者")
		people.append({"code":code,"title":family[n%family.length()]+given[n/family.length()],
			"tags":tags,"sex":sex,"actor":Portraits.choose(code,sex)})

func pick():
	if remaining.is_empty():
		return
	winner = remaining.pop_back()
	records.push_front({"id":winner,"rank":prize,"prize":PRIZES[prize],"actor":people[winner].actor})
