extends RefCounted

const Store=preload("res://scripts/event_store.gd")
const Pool=preload("res://scripts/draw_pool.gd")
const Portraits=preload("res://scripts/portraits.gd")
const Brand=preload("res://scripts/branding.gd")
const Grades=preload("res://scripts/grades.gd")
const Motion=preload("res://scripts/motion.gd")
const Capacity=preload("res://scripts/prize_capacity.gd")
const Tags=preload("res://scripts/tags.gd")
var data:Dictionary={}
var store:Store
var rehearsal:=false
var pool:Pool
var counts:=[]
var current:Array=[]
var _rng:=Crypto.new()

# Use the same eligibility rule for live draws and chronological replay.
class Eligibility:
	var won:={}
	var excluded_after:={}

	static func can_repeat(spec:Dictionary,already_won_rank:bool) -> bool:
		return spec.get("allow_repeat",false) and not already_won_rank

	func allows(id:int,tags:Array,rank:int,spec:Dictionary,round_number:int) -> bool:
		if not Tags.matches(tags,spec.get("tags",[]),spec.get("match_all",false)):
			return false
		if excluded_after.has(id) and round_number>excluded_after[id]:
			return false
		return not won.has(id) or can_repeat(spec,won[id].has(rank))

	func record(r:Dictionary):
		if not won.has(r.id):
			won[r.id]={}
		won[r.id][r.rank]=true
		if r.void_reason:
			var after:int=r.get("void_after_round",r.round)
			excluded_after[r.id]=mini(after,excluded_after.get(r.id,after))

func _init(files:Store):
	store=files

static func defaults(population:int=Pool.COUNT) -> Array:
	var result:=[]
	var spaces:=population
	var base:=[1,2,5,10]
	for i in 4:
		var quota:=mini(base[i],maxi(0,spaces-(3-i))) if population>=4 else int(i<population)
		result.append({"name":Pool.DEFAULT_NAMES[i],"gift":"","quota":quota,"batch":mini(maxi(quota,1),[1,1,2,4][i]),"allow_repeat":false,"tags":[],"match_all":false,"tier":i})
		spaces-=quota
	return result

static func title_error(title:String) -> String:
	if title.strip_edges().is_empty() or title.length()>32 or title.strip_escapes()!=title:
		return "活动名称请填写 1 至 32 个字"
	return ""

static func config_error(title:String, people:Array, prizes:Array, default_motion:Variant=Motion.ORBIT, check_overlap:=true, role_theme:Variant=Portraits.NOVA) -> String:
	if not role_theme is String or not Portraits.THEME_NAMES.has(role_theme):
		return "角色主题设置有误"
	var issue:=title_error(title)
	if issue:
		return issue
	if not Motion.valid(default_motion):
		return "默认动画设置有误"
	if people.is_empty() or people.size()>1024:
		return "参与名单需有 1 至 1,024 人"
	var used:={}
	for p in people:
		if not p is Dictionary or not p.get("actor") is int or not Portraits.matches(p.actor,role_theme):
			return "名单角色数据异常"
		if not Tags.valid(p.get("tags")):
			return "参与者标签有误，请检查名单"
		for field in ["title","code","sex"]:
			if not p.get(field) is String or p[field].length()>64:
				return "名单信息不完整，请重新导入"
		if not p.title or not p.code or used.has(p.code) or (p.sex and p.sex!=Portraits.gender(p.actor)):
			return "请检查编号、姓名及角色与性别的匹配"
		if p.has("other_actor"):
			var other:=Portraits.NOVA if role_theme==Portraits.FANREN else Portraits.FANREN
			if not p.other_actor is int or not Portraits.matches(p.other_actor,other) or (p.sex and p.sex!=Portraits.gender(p.other_actor)):
				return "备用角色与名单不匹配"
		used[p.code]=true
	return prize_error(people,prizes,{},check_overlap)

# The desk can focus the offending field without parsing the translated message.
static func _at(location:Dictionary,index:int,field:String,message:String) -> String:
	location.index=index
	location.field=field
	return message

static func prize_error(people:Array,prizes:Array,location:Dictionary={},check_overlap:=true) -> String:
	location.clear()
	if prizes.is_empty():
		return "请至少添加一个奖项"
	var names:={}
	for i in prizes.size():
		var spec:Variant=prizes[i]
		if not spec is Dictionary or not spec.get("quota") is int or not spec.get("batch") is int or not spec.get("name") is String or not spec.get("gift") is String:
			return "奖项数据格式有误"
		if not spec.get("allow_repeat",false) is bool:
			return "奖项参与规则格式有误"
		if not spec.get("tier",0) is int or spec.get("tier",0)<0 or spec.get("tier",0)>=Grades.RARITY.size():
			return "奖项特效设置有误"
		if not Motion.valid(spec.get("motion",Motion.INHERIT),true):
			return _at(location,i,"motion","奖项动画设置有误")
		if spec.quota<0 or spec.quota>1024:
			return _at(location,i,"quota","总名额请填写 0 至 1,024 的整数")
		if spec.batch<1 or spec.batch>4:
			return _at(location,i,"batch","每轮人数请填写 1 至 4 的整数")
		if not spec.name.strip_edges() or spec.name.length()>8:
			return _at(location,i,"name","奖项名称请填写 1 至 8 个字")
		if spec.gift.length()>24:
			return _at(location,i,"gift","奖品名称限 24 个字")
		if names.has(spec.name):
			return _at(location,i,"name","奖项名称「%s」重复，请换一个名称"%spec.name)
		names[spec.name]=true
	return quota_error(people,prizes,location,check_overlap)

static func tag_counts(people:Array) -> Dictionary:
	var sizes:={}
	for person in people:
		for tag in person.tags if person.tags else [""]:
			sizes[tag]=sizes.get(tag,0)+1
	return sizes

static func match_count(people:Array,tags:Array,match_all:bool) -> int:
	if not tags:
		return people.size()
	var count:=0
	for person in people:
		if Tags.matches(person.tags,tags,match_all):
			count+=1
	return count

static func quota_error(people:Array,prizes:Array,location:Dictionary={},check_overlap:=true) -> String:
	location.clear()
	var population:=people.size()
	var sizes:=tag_counts(people)
	for i in prizes.size():
		var spec:Dictionary=prizes[i]
		var scope:Variant=spec.get("tags",[])
		if not scope is Array or not spec.get("match_all",false) is bool:
			return _at(location,i,"tags","「%s」参与范围格式有误"%spec.name)
		var seen:={}
		for tag in scope:
			if not tag is String or not sizes.has(tag) or seen.has(tag):
				return _at(location,i,"tags","「%s」参与范围中的标签已失效或重复，请重新选择"%spec.name)
			seen[tag]=true
	var capacity:=Capacity.new(people,prizes)
	var total:=0
	var exclusive:=0
	var exceeded_at:=-1
	for i in prizes.size():
		var spec:Dictionary=prizes[i]
		var eligible:int=capacity.counts[i]
		if spec.quota>eligible:
			return _at(location,i,"quota","「%s」参与范围内有 %d 人，缺 %d 人"%[spec.name,eligible,spec.quota-eligible])
		total+=spec.quota
		if not spec.get("allow_repeat",false):
			exclusive+=spec.quota
			if exclusive>population and exceeded_at<0:
				exceeded_at=i
	if total==0:
		return "至少为一个奖项设置名额"
	if exceeded_at>=0:
		return _at(location,exceeded_at,"quota","仅限未中奖者的名额共 %d 个，名单 %d 人，缺 %d 人"%[exclusive,population,exclusive-population])
	if check_overlap:
		var conflict:=capacity.conflict()
		if conflict:
			var ranks:Array=conflict.ranks
			var names:="「%s」「%s」"%[prizes[ranks[0]].name,prizes[ranks[1]].name]
			if ranks.size()>2:
				names+="等 %d 项"%ranks.size()
			return _at(location,ranks[0],"tags","参与范围重叠，缺 %d 人，请检查%s"%[conflict.missing,names])
	return ""

# Advisory only, after prize_error has established feasibility.
static func order_hint(people:Array,prizes:Array) -> String:
	var capacity:=Capacity.new(people,prizes)
	var rank:=capacity.order_risk()
	if rank<0:
		return ""
	var target:Dictionary=prizes[rank]
	var advice:="先抽范围小的奖项" if capacity.counts[rank]<people.size() else "先抽不复中奖项"
	return "「%s」可能因其他奖项先抽而人数不足，建议%s"%[target.name,advice]

func create(title:String,people:Array,prizes:Array,practice:bool,brand:Dictionary=Brand.defaults(),default_motion:int=Motion.ORBIT,role_theme:=Portraits.NOVA) -> String:
	var error:=config_error(title,people,prizes,default_motion,true,role_theme)
	if not error:
		error=Brand.validate(brand)
	if error:
		return error
	var draft:={"schema":Store.FORMAT,"title":title,"people":people.duplicate(true),"prizes":prizes.duplicate(true),
		"brand":brand.duplicate(true),"role_theme":role_theme,"default_motion":default_motion,"records":[],"pending":false,"key":"","revision":0,"updated":""}
	if not practice:
		error=store.save(draft)
		if error:
			return error
	rehearsal=practice
	_apply(draft)
	return ""

func restore(key:String) -> String:
	var result:=store.load_event(key)
	if result.issue:
		return result.issue
	var event:Dictionary=result.event
	if not event.get("schema") is int or event.schema!=Store.FORMAT or not event.get("records") is Array or not event.get("pending") is bool or not event.get("prizes") is Array or not event.get("people") is Array:
		return "无法识别该活动版本"
	if not event.has("default_motion"):
		event.default_motion=Motion.ORBIT
	# Older events may have impossible combined quotas. Preserve access to
	# their results and still validate every actual award below.
	if not event.has("role_theme"):
		event.role_theme=Portraits.NOVA
	var error:=config_error(event.title,event.people,event.prizes,event.default_motion,false,event.role_theme)
	if not event.has("brand"):
		event.brand=Brand.defaults()
	if not error:
		error=Brand.validate(event.brand)
	if error:
		return error
	var eligibility:=Eligibility.new()
	var last_void:=0
	var release_after:={}
	var awarded:=[]
	awarded.resize(event.prizes.size())
	awarded.fill(0)
	var last:=0
	var grade:=-1
	var batch:=0
	for r in event.records:
		if not (r is Dictionary and r.get("id") is int and r.get("rank") is int and r.get("round") is int and r.get("at") is String and r.get("void_reason") is String and r.get("void_at") is String):
			return "中奖记录格式不完整"
		if r.id<0 or r.id>=event.people.size() or r.rank<0 or r.rank>=event.prizes.size():
			return "中奖参与者或奖项数据异常"
		if not eligibility.allows(r.id,event.people[r.id].tags,r.rank,event.prizes[r.rank],r.round):
			return "中奖记录不符合奖项参与规则"
		if r.void_reason:
			var after=r.get("void_after_round",r.round)
			if not after is int or after<r.round:
				return "作废轮次异常"
			last_void=maxi(last_void,after)
			if not release_after.has(after):
				release_after[after]=[]
			release_after[after].append(r.rank)
		if r.round==last+1:
			# A void only frees a seat after the round in which it was recorded.
			for rank in release_after.get(last,[]):
				awarded[rank]-=1
			release_after.erase(last)
			batch=0
			last=r.round
			grade=r.rank
		batch+=1
		if r.round!=last or grade!=r.rank or batch>event.prizes[grade].batch or r.void_reason.is_empty()!=r.void_at.is_empty():
			return "中奖轮次或作废记录异常"
		eligibility.record(r)
		awarded[grade]+=1
		if awarded[grade]>event.prizes[grade].quota:
			return "中奖人数超过名额"
	if event.pending and not last:
		return "缺少待揭晓记录"
	if last_void>last-int(event.pending):
		return "作废轮次超出已确认范围"
	rehearsal=false
	_apply(event)
	return ""

func _record_view(r:Dictionary) -> Dictionary:
	var view:=r.duplicate()
	view.actor=data.people[r.id].actor
	view.prize=data.prizes[r.rank].name
	return view

# Active records populate the wall. Even a voided winner is excluded from the pool.
func _apply(event:Dictionary):
	data=event
	var is_new:=pool==null or not is_same(pool.people,event.people)
	if is_new:
		pool=Pool.new("",data.people)
		pool.PRIZES.clear()
		pool.tiers.clear()
		for i in event.prizes.size():
			pool.PRIZES.append(event.prizes[i].name)
			pool.tiers.append(Grades.tier(event.prizes[i],i))
			pool.enabled.append(event.prizes[i].quota>0)
	counts.resize(event.prizes.size())
	counts.fill(0)
	pool.records.clear()
	current.clear()
	pool.winner=-1
	var eligibility:=Eligibility.new()
	for r in event.records:
		eligibility.record(r)
		if r.void_reason:
			continue
		var view:=_record_view(r)
		pool.records.append(view)
		counts[r.rank]+=1
		if event.pending and r.round==event.records[-1].round:
			current.append(view)
	pool.records.reverse()
	var next_round:int=event.records[-1].round+1 if event.records else 1
	pool.candidates_by_rank=[]
	for rank in event.prizes.size():
		var candidates:=[]
		for id in event.people.size():
			if eligibility.allows(id,event.people[id].tags,rank,event.prizes[rank],next_round):
				candidates.append(id)
		pool.candidates_by_rank.append(candidates)
	if event.pending:
		pool.winner=current[0].id
		pool.prize=current[0].rank
	elif is_new:
		pool.prize=event.records[-1].rank if event.records else event.prizes.size()-1
		advance_rank()

func motion_for(rank:int) -> int:
	var mode:int=data.prizes[rank].get("motion",Motion.INHERIT)
	return data.default_motion if mode==Motion.INHERIT else mode

func left(rank:int) -> int:
	return data.prizes[rank].quota-counts[rank]

func total() -> int:
	var n:=0
	for spec in data.prizes:
		n+=spec.quota
	return n

func next_count() -> int:
	return mini(pool.remaining.size(),mini(left(pool.prize),data.prizes[pool.prize].batch))

func _next_rank() -> int:
	for i in range(data.prizes.size()-1,-1,-1):
		if left(i)>0 and pool.candidates_by_rank[i]:
			return i
	return -1

func can_draw_any() -> bool:
	return _next_rank()>=0

func can_switch() -> bool:
	for i in data.prizes.size():
		if i!=pool.prize and pool.is_enabled(i):
			return true
	return false

func advance_rank():
	if data.pending or next_count()>0:
		return
	var rank:=_next_rank()
	if rank>=0:
		pool.prize=rank

func _sample(bound:int) -> int:
	# Discard the incomplete interval to give every available person equal weight.
	var limit:=65536-65536%bound
	while true:
		var bytes:=_rng.generate_random_bytes(2)
		if bytes.size()!=2:
			return -1
		var value:=bytes.decode_u16(0)
		if value<limit:
			return value%bound
	return -1

# Only the draft owns the changes. The live pool stays untouched during the save.
func prepare_draw() -> Dictionary:
	if data.pending:
		return {"issue":"上轮已经保存，请先完成揭晓","candidate":{}}
	var amount:=next_count()
	if not amount:
		return {"issue":"本奖项已抽完或没有符合条件的参与者","candidate":{}}
	var available:=pool.remaining.duplicate()
	var candidate:=data.duplicate()
	candidate.records=data.records.duplicate()
	var number:int=1 if not data.records else data.records[-1].round+1
	var at:=Time.get_datetime_string_from_system(false,true)
	for i in amount:
		var slot:=_sample(available.size())
		if slot<0:
			return {"issue":"随机源暂不可用，本轮未开奖","candidate":{}}
		var id:int=available.pop_at(slot)
		candidate.records.append({"id":id,"rank":pool.prize,"round":number,"at":at,"void_reason":"","void_at":""})
	candidate.pending=true
	return {"issue":"","candidate":candidate}

func prepare_acknowledge() -> Dictionary:
	if not data.pending:
		return {"issue":"","candidate":{}}
	var candidate:=data.duplicate()
	candidate.pending=false
	return {"issue":"","candidate":candidate}

# Apply one successful draw or acknowledgement on the main thread.
# Restoration and voids still rebuild the complete view through _apply.
func apply_committed(candidate:Dictionary) -> void:
	var first:int=data.records.size()
	data=candidate
	current.clear()
	pool.winner=-1
	if not data.pending:
		return
	for i in range(first,data.records.size()):
		var view:=_record_view(data.records[i])
		current.append(view)
		pool.records.push_front(view)
	pool.prize=current[0].rank
	pool.winner=current[0].id
	counts[pool.prize]+=current.size()
	# Only this batch can lose eligibility. Removing in place preserves the
	# exact roster order used for sampling and for replay after a restart.
	for rank in data.prizes.size():
		if Eligibility.can_repeat(data.prizes[rank],rank==pool.prize):
			continue
		var candidates:Array=pool.candidates_by_rank[rank]
		for winner in current:
			candidates.erase(winner.id)

func _commit_round(prepared:Dictionary) -> String:
	if prepared.issue or prepared.candidate.is_empty():
		return prepared.issue
	if not rehearsal:
		var issue:=store.save(prepared.candidate)
		if issue:
			return issue
	apply_committed(prepared.candidate)
	return ""

func draw() -> String:
	return _commit_round(prepare_draw())

func acknowledge() -> String:
	return _commit_round(prepare_acknowledge())

func cancel_award(index:int,reason:String) -> String:
	reason=reason.strip_edges()
	if data.pending:
		return "请先完成本轮揭晓并点击下一轮"
	if index<0 or index>=data.records.size() or data.records[index].void_reason:
		return "该记录不可作废"
	if not reason or reason.length()>80 or reason.strip_escapes()!=reason:
		return "请填写 1 至 80 字的作废原因"
	var candidate:=data.duplicate()
	candidate.records=data.records.duplicate()
	var r:Dictionary=data.records[index].duplicate()
	r.void_reason=reason
	r.void_at=Time.get_datetime_string_from_system(false,true)
	# A later win may already exist when an earlier award is voided.
	r.void_after_round=data.records[-1].round
	candidate.records[index]=r
	if not rehearsal:
		var issue:=store.save(candidate)
		if issue:
			return issue
	_apply(candidate)
	pool.prize=r.rank
	advance_rank()
	return ""
