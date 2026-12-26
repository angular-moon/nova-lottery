extends RefCounted

const Store=preload("res://scripts/event_store.gd")
const Pool=preload("res://scripts/draw_pool.gd")
const Portraits=preload("res://scripts/portraits.gd")
const DEFAULT_NAMES:=["特等奖","一等奖","二等奖","三等奖"]
var data:Dictionary={}
var store:Store
var rehearsal:=false
var pool:Pool
var counts:=[0,0,0,0]
var current:Array=[]
var _rng:=Crypto.new()

func _init(files:Store):
	store=files

static func defaults(population:int=1000) -> Array:
	var result:=[]
	var spaces:=population
	var base:=[1,2,5,10]
	for i in 4:
		var quota:=mini(base[i],maxi(0,spaces-(3-i))) if population>=4 else int(i<population)
		result.append({"name":DEFAULT_NAMES[i],"gift":"","quota":quota,"batch":mini(maxi(quota,1),[1,1,2,4][i])})
		spaces-=quota
	return result

static func config_error(title:String, people:Array, prizes:Array) -> String:
	if title.strip_edges().is_empty() or title.length()>32 or title.strip_escapes()!=title:
		return "活动名称请填写 1 至 32 个字"
	if people.is_empty() or people.size()>1024:
		return "请先导入 1 至 1,024 位参与人"
	var used:={}
	for p in people:
		if not p is Dictionary or not p.get("actor") is int or p.actor<0 or p.actor>=Portraits.TOTAL:
			return "名单角色数据异常"
		for field in ["title","code","team","sex"]:
			if not p.get(field) is String or p[field].length()>(128 if field=="team" else 64):
				return "名单信息不完整，请重新导入"
		if not p.title or not p.code or used.has(p.code) or (p.sex and p.sex!=Portraits.gender(p.actor)):
			return "请检查工号、姓名及角色与性别的匹配"
		used[p.code]=true
	if prizes.size()!=4:
		return "需要四档奖项设置"
	var total:=0
	var names:={}
	for i in 4:
		var spec=prizes[i]
		if not spec is Dictionary or not spec.get("quota") is int or not spec.get("batch") is int or not spec.get("name") is String or not spec.get("gift") is String:
			return "奖项数据格式有误"
		if spec.quota<0 or spec.quota>1024 or spec.batch<1 or spec.batch>4:
			return "每档名额可填 0 至 1024，每轮可抽 1 至 4 人"
		if not spec.name.strip_edges() or spec.name.length()>8 or spec.gift.length()>24:
			return "奖项名称限 1 至 8 个字，奖品限 24 个字"
		if names.has(spec.name):
			return "奖项名称不能重复"
		names[spec.name]=true
		total+=spec.quota
	if total==0:
		return "至少为一个奖项设置名额"
	if total>people.size():
		return "共设 %d 个名额，超过名单人数 %d 人，请减少名额"%[total,people.size()]
	return ""

func create(title:String,people:Array,prizes:Array,practice:bool) -> String:
	var error:=config_error(title,people,prizes)
	if error:
		return error
	var draft:={"schema":1,"title":title,"people":people.duplicate(true),"prizes":prizes.duplicate(true),
		"records":[],"pending":false,"key":"","revision":0,"updated":""}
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
	if not event.get("schema") is int or event.schema!=1 or not event.get("records") is Array or not event.get("pending") is bool or not event.get("prizes") is Array or not event.get("people") is Array:
		return "无法识别该活动版本"
	var error:=config_error(event.title,event.people,event.prizes)
	if error:
		return error
	var seen:={}
	var awarded:=[0,0,0,0]
	var last:=0
	var grade:=-1
	var batch:=0
	for r in event.records:
		if not (r is Dictionary and r.get("id") is int and r.get("rank") is int and r.get("round") is int and r.get("at") is String and r.get("void_reason") is String and r.get("void_at") is String):
			return "中奖记录格式不完整"
		if r.id<0 or r.id>=event.people.size() or seen.has(r.id) or r.rank<0 or r.rank>=4:
			return "中奖工号或奖项数据异常"
		if r.round==last+1:
			batch=0
			last=r.round
			grade=r.rank
		batch+=1
		if r.round!=last or grade!=r.rank or batch>event.prizes[grade].batch or r.void_reason.is_empty()!=r.void_at.is_empty():
			return "中奖轮次或作废记录异常"
		seen[r.id]=true
		if not r.void_reason:
			awarded[grade]+=1
			if awarded[grade]>event.prizes[grade].quota:
				return "中奖人数超过名额"
	if event.pending and not last:
		return "缺少待揭晓记录"
	if event.pending:
		for r in event.records.slice(-batch):
			if r.void_reason:
				return "待揭晓轮次包含作废记录"
	rehearsal=false
	_apply(event)
	return ""

func _commit(candidate:Dictionary) -> String:
	if not rehearsal:
		var error:=store.save(candidate)
		if error:
			return error
	_apply(candidate)
	return ""

# Active records populate the wall. Even a voided winner is excluded from the pool.
func _apply(event:Dictionary):
	data=event
	var is_new:=pool==null or not is_same(pool.people,event.people)
	if is_new:
		pool=Pool.new("",data.people)
	counts=[0,0,0,0]
	pool.records.clear()
	current.clear()
	pool.winner=-1
	var seen:={}
	for r in event.records:
		seen[r.id]=true
		if r.void_reason:
			continue
		var view:Dictionary=r.duplicate()
		view.actor=event.people[r.id].actor
		view.prize=event.prizes[r.rank].name
		pool.records.append(view)
		counts[r.rank]+=1
		if event.pending and r.round==event.records[-1].round:
			current.append(view)
	pool.records.reverse()
	pool.remaining=[]
	for i in event.people.size():
		if not seen.has(i):
			pool.remaining.append(i)
	for rank in 4:
		pool.PRIZES[rank]=event.prizes[rank].name
	if event.pending:
		pool.winner=current[0].id
		pool.prize=current[0].rank
	elif is_new:
		pool.prize=event.records[-1].rank if event.records else 3
		advance_rank()

func left(rank:int) -> int:
	return data.prizes[rank].quota-counts[rank]

func total() -> int:
	var n:=0
	for spec in data.prizes:
		n+=spec.quota
	return n

func next_count() -> int:
	return mini(pool.remaining.size(),mini(left(pool.prize),data.prizes[pool.prize].batch))

func advance_rank():
	if data.pending or left(pool.prize)>0:
		return
	for i in range(3,-1,-1):
		if left(i)>0:
			pool.prize=i
			return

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

# The only path that selects people. Commit the entire round before displaying it.
func draw() -> String:
	if data.pending:
		return "上轮已经保存，请先完成揭晓"
	var amount:=next_count()
	if not amount:
		return "本奖项已抽完或没有可抽人员"
	var available:=pool.remaining.duplicate()
	var candidate:=data.duplicate()
	candidate.records=data.records.duplicate()
	var number:int=1 if not data.records else data.records[-1].round+1
	var at:=Time.get_datetime_string_from_system(false,true)
	for i in amount:
		var slot:=_sample(available.size())
		if slot<0:
			return "随机源暂不可用，本轮未开奖"
		var id:int=available.pop_at(slot)
		candidate.records.append({"id":id,"rank":pool.prize,"round":number,"at":at,"void_reason":"","void_at":""})
	candidate.pending=true
	return _commit(candidate)

func acknowledge() -> String:
	if not data.pending:
		return ""
	var candidate:=data.duplicate()
	candidate.pending=false
	return _commit(candidate)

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
	candidate.records[index]=r
	var issue:=_commit(candidate)
	if not issue:
		pool.prize=r.rank
	return issue
