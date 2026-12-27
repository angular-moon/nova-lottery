extends SceneTree

const Session = preload("res://scripts/event_session.gd")
const Motion = preload("res://scripts/motion.gd")
const Store = preload("res://scripts/event_store.gd")
const Portraits = preload("res://scripts/portraits.gd")
const Paths = preload("res://tests/paths.gd")

class SimulatedDisk extends Store:
	var fail := false
	var writes := 0

	func save(event: Dictionary) -> String:
		writes += 1
		if fail:
			return "测试磁盘写入失败"
		var result:=super.save(event)
		if result and result!=CONFLICT:
			print("Storage returned on write ",writes,": ",result)
		return result

class InterruptedSelection extends Session:
	var calls := 0

	func _sample(_bound: int) -> int:
		calls += 1
		return -1 if calls == 2 else 0

var disk: SimulatedDisk

func _initialize():
	var path := ProjectSettings.globalize_path(Paths.temp("session-test"))
	assert(not DirAccess.dir_exists_absolute(path))
	disk = SimulatedDisk.new(path)
	var ok := _configuration() and _practice() and _quota_scopes() and _multi_tags() and _order_risk() and _rounds() and _repeat_prizes() \
		and _incremental_rounds() and _custom_prizes() and _role_themes() and _motion_settings() and _failures() and _void_timing() and _invalid_events()
	Paths.cleanup(path)
	if ok:
		print("PASS event_session")
		print("NOVA_TEST_DONE event_session")
	quit(0 if ok else 1)

func _people(n: int = 11) -> Array:
	var people := []
	for i in n:
		var actor := i % Portraits.TOTAL
		people.append({"code":"%05d" % i, "title":"模拟参与者%d" % i, "tags":["测试组"],
			"actor":actor, "sex":Portraits.gender(actor)})
	return people

func _prizes() -> Array:
	var prizes := Session.defaults(11)
	for i in 4:
		prizes[i].quota = [1, 1, 2, 5][i]
		prizes[i].batch = [1, 1, 2, 4][i]
	prizes[3].name = "幸运星"
	prizes[3].gift = "耳机"
	return prizes

# Include the UI-facing pool, so restoring the domain object alone can't mask
# an accidental local change to a winner, prize, or eligible roster.
func _view(s: Session) -> Dictionary:
	return {"data":s.data, "rehearsal":s.rehearsal, "counts":s.counts, "current":s.current,
		"remaining":s.pool.remaining, "winner":s.pool.winner, "prize":s.pool.prize,
		"candidates":s.pool.candidates_by_rank,
		"records":s.pool.records, "people":s.pool.people, "names":s.pool.PRIZES}.duplicate(true)

func _configuration() -> bool:
	for n in [1, 2, 3, 4, 11, 1000, 1024]:
		assert(Session.config_error("测试", _people(n), Session.defaults(n)).is_empty())
	assert(Session.config_error("  ", _people(), _prizes()))
	assert(Session.config_error("测试", [], _prizes()))
	assert(Session.config_error("测试", _people(1025), _prizes()))
	assert(Session.config_error("测试", _people(8), _prizes()))
	for field in [{"code":"00000"}, {"actor":48}, {"sex":"未知"}, {"title":""},
			{"tags":"甲"}, {"tags":[null]}, {"tags":[""]}, {"tags":["甲","甲"]}]:
		var bad := _people()
		bad[1].merge(field, true)
		assert(Session.config_error("测试", bad, _prizes()))
	for field in [{"quota":-1}, {"quota":"0"}, {"batch":0}, {"batch":5}, {"name":"幸运星"}, {"allow_repeat":1}]:
		var bad := _prizes()
		bad[0].merge(field, true)
		assert(Session.config_error("测试", _people(), bad))
	var empty := _prizes()
	for spec in empty:
		spec.quota = 0
	assert(Session.config_error("测试", _people(), empty))
	print("PASS default quotas and invalid configurations")
	return true

func _practice() -> bool:
	var s := Session.new(disk)
	assert(s.create("仅彩排", _people(), _prizes(), true).is_empty())
	assert(s.draw().is_empty() and s.acknowledge().is_empty())
	assert(s.cancel_award(0, "未到场").is_empty())
	assert(s.draw().is_empty() and s.acknowledge().is_empty())
	assert(s.rehearsal and not s.data.key and s.data.revision == 0)
	assert(disk.writes == 0 and not DirAccess.dir_exists_absolute(disk.folder()))
	var one := Session.new(disk)
	assert(one.create("单人彩排", _people(1), Session.defaults(1), true).is_empty())
	assert(one.pool.prize == 0 and one.next_count() == 1)
	assert(one.draw().is_empty() and one.acknowledge().is_empty())
	assert(one.cancel_award(0, "缺席").is_empty())
	assert(one.left(0) == 1 and one.next_count() == 0 and one.draw())
	var largest := Session.new(disk)
	var full := _prizes()
	for i in 4:
		full[i].quota = 1024 if i == 3 else 0
	assert(largest.create("千人彩排", _people(1024), full, true).is_empty())
	for i in 256:
		assert(largest.next_count() == 4 and largest.draw().is_empty())
		assert(largest.current.size() == 4 and largest.current[0].round == i + 1)
		assert(largest.acknowledge().is_empty())
	assert(largest.pool.remaining.is_empty() and largest.pool.records.size() == 1024)
	assert(largest.draw())
	assert(disk.writes == 0)
	print("PASS rehearsal never writes, voided participants stay excluded, 1024-person draw")
	return true

func _quota_scopes() -> bool:
	var people := _people(2)
	people[0].tags = ["甲"]
	people[1].tags = ["乙"]
	var prizes := Session.defaults(2).slice(0, 2)
	for spec in prizes:
		spec.tags = ["甲"]
	var problem := {}
	var message := Session.prize_error(people, prizes, problem)
	assert(message.contains("缺 1 人") and message.contains(prizes[0].name) and message.contains(prizes[1].name))
	assert(problem.index == 1 and problem.field == "tags")
	var too_many := prizes.duplicate(true)
	too_many[0].quota = 2
	assert(Session.prize_error(people, too_many, problem).contains("缺 1 人"))
	assert(problem.index == 0 and problem.field == "quota")
	too_many[0].tags = []
	assert(Session.prize_error(people, too_many, problem).contains("缺 1 人"))
	assert(problem.index == 1 and problem.field == "quota")
	var session := Session.new(disk)
	var writes := disk.writes
	assert(session.create("联合超额", people, prizes, false))
	assert(session.create("联合超额彩排", people, prizes, true) and disk.writes == writes)
	prizes[1].allow_repeat = true
	assert(not Session.prize_error(people, prizes, problem) and problem.is_empty())
	assert(not session.create("旧活动", people, prizes, true))
	session.data.prizes[1].allow_repeat = false
	session.data.records = [_record(0, 1)]
	assert(not disk.save(session.data))
	assert(not session.restore(session.data.key) and session.pool.records.size() == 1)
	assert(not session.can_draw_any() and Session.config_error("复用", people, session.data.prizes))

	# The third award can only be placed by moving A to B, then B to C.
	people = _people(4)
	for i in people.size():
		people[i].tags = [["甲"], ["乙"], [], ["丙"]][i]
	prizes = Session.defaults(4)
	prizes[0].tags = ["甲", "乙"]
	prizes[1].tags = ["乙", ""]
	prizes[2].tags = ["甲"]
	assert(not Session.prize_error(people, prizes, problem))
	prizes[3].tags = ["乙", "甲", ""]
	assert(Session.prize_error(people, prizes, problem).contains("缺 1 人"))
	assert(problem.index == 3 and problem.field == "tags")
	prizes[3].quota = 0
	assert(not Session.prize_error(people, prizes, problem))

	people = _people(1024)
	people[0].tags = ["其他"]
	prizes = Session.defaults().slice(0, 2)
	for spec in prizes:
		spec.tags = ["测试组"]
		spec.quota = 512
	assert(Session.config_error("边界名额", people, prizes).contains("缺 1 人"))
	prizes[1].quota = 511
	assert(not Session.config_error("边界名额", people, prizes))
	print("PASS overlapping tag filters, reassignment, repeat exception and legacy access")
	return true

func _multi_tags() -> bool:
	var people := _people(6)
	for i in people.size():
		people[i].tags = [["甲","乙"], ["甲"], ["乙"], [], ["乙","甲"], ["丙"]][i]
	assert(Session.tag_counts(people) == {"甲":3, "乙":3, "丙":1, "":1})
	assert(Session.match_count(people, ["甲","乙"], false) == 4)
	assert(Session.match_count(people, ["甲","乙"], true) == 2)
	assert(Session.match_count(people, ["甲",""], false) == 4)
	assert(Session.match_count(people, ["甲",""], true) == 0)
	assert(Session.match_count(people, [""], true) == 1)
	assert(Session.match_count(people, [], true) == 6)

	var prizes := Session.defaults(6).slice(0, 3)
	prizes[0].tags = ["甲","乙"]
	prizes[0].quota = 5
	prizes[1].tags = [""]
	prizes[1].quota = 1
	prizes[2].tags = ["乙","甲"]
	prizes[2].match_all = true
	var problem := {}
	assert(Session.prize_error(people, prizes, problem).contains("范围内有 4 人"))
	assert(problem == {"index":0, "field":"quota"})
	# Both prizes together require five distinct people, but only four have
	# either tag. The other two participants cannot cover the shortfall.
	prizes[0].quota = 3
	assert(Session.prize_error(people, prizes, problem).contains("参与范围重叠，缺 1 人"))
	assert(problem.field == "tags")
	prizes[0].quota = 2
	assert(not Session.prize_error(people, prizes, problem))
	prizes[2].quota = 3
	assert(Session.prize_error(people, prizes, problem).contains("范围内有 2 人"))
	prizes[2].quota = 2
	prizes[2].match_all = 1
	assert(Session.prize_error(people, prizes, problem) and problem == {"index":2, "field":"tags"})
	prizes[2].match_all = true
	prizes[0].allow_repeat = true
	var s := Session.new(disk)
	assert(not s.create("多标签抽奖", people, prizes, false))
	assert(s.pool.candidates_by_rank == [[0,1,2,4], [3], [0,4]])
	assert(s.data.people == people and people[4].tags == ["乙","甲"])
	assert(not s.draw() and s.current.size() == 2)
	assert(s.pool.candidates_by_rank == [[0,1,2,4], [3], []])
	var replay := Session.new(disk)
	assert(not replay.restore(s.data.key) and _view(replay) == _view(s))
	var invalid := s.data.duplicate(true)
	invalid.records[0].id = 1
	assert(not disk.save(invalid) and replay.restore(invalid.key).contains("不符合奖项参与规则"))
	print("PASS multi-tag counts, unique capacity, any/all filters, untagged entries and saved draws")
	return true

func _order_risk() -> bool:
	var people := _people(4)
	for i in people.size():
		people[i].tags = [["甲"], ["乙"], ["丙"], ["丁"]][i]
	var prizes := Session.defaults(4)
	assert(not Session.order_hint(people, prizes))
	prizes[0].tags = ["甲"]
	var hint := Session.order_hint(people, prizes)
	assert(hint.contains(prizes[0].name) and hint.contains("先抽范围小"))
	var session := Session.new(disk)
	assert(not session.create("顺序提醒", people, prizes, true))
	assert(session.pool.candidates_by_rank[3].size() == 4, "A warning must not reserve winners")
	for i in prizes.size():
		prizes[i].tags = people[i].tags
	assert(not Session.order_hint(people, prizes))

	# Two repeat prizes both draw from tag A. They cannot consume two
	# distinct candidates from the target pool A+B.
	prizes[0].tags = ["甲", "乙"]
	for i in [1, 2]:
		prizes[i].tags = ["甲"]
		prizes[i].allow_repeat = true
	assert(not Session.order_hint(people, prizes))
	prizes[2].tags = ["乙"]
	assert(Session.order_hint(people, prizes).contains(prizes[0].name))
	prizes[2].quota = 0
	assert(not Session.order_hint(people, prizes))

	# Every group is exposed, but a single award across B+C can only take one.
	prizes[0].tags = ["甲", "乙", "丙"]
	prizes[2].quota = 1
	prizes[2].tags = ["甲"]
	prizes[3].tags = ["乙", "丙"]
	prizes[3].allow_repeat = true
	assert(not Session.order_hint(people, prizes))
	prizes[3].quota = 2
	assert(Session.order_hint(people, prizes).contains(prizes[0].name))

	prizes = Session.defaults(4)
	prizes[3].allow_repeat = true
	prizes[3].quota = 2
	assert(not Session.prize_error(people, prizes))
	assert(Session.order_hint(people, prizes).contains("先抽不复中"))
	for spec in prizes:
		spec.allow_repeat = true
	assert(not Session.order_hint(people, prizes))
	# Two different filters reach the same person. Only a switch from
	# intersection to union lets these two prizes take both A participants.
	people[0].tags = ["甲", "乙"]
	people[1].tags = ["甲"]
	prizes = Session.defaults(4).slice(0, 3)
	prizes[0].tags = ["甲"]
	prizes[1].tags = ["乙"]
	prizes[1].allow_repeat = true
	prizes[2].tags = ["甲", "乙"]
	prizes[2].allow_repeat = true
	prizes[2].match_all = true
	assert(not Session.prize_error(people, prizes) and not Session.order_hint(people, prizes))
	prizes[2].match_all = false
	assert(Session.order_hint(people, prizes).contains(prizes[0].name))
	print("PASS nonblocking draw-order advice, disjoint pools and repeat awards")
	return true

func _rounds() -> bool:
	var people := _people()
	var prizes := _prizes()
	var live := Session.new(disk)
	assert(live.create("模拟活动", people, prizes, false).is_empty())
	var key: String = live.data.key
	people[0].code = "changed"
	prizes[3].name = "changed"
	assert(live.pool.people[0].code == "00000" and live.pool.PRIZES[3] == "幸运星")
	assert(live.total() == 9 and live.pool.prize == 3 and live.next_count() == 4)
	var stale := Session.new(disk)
	assert(stale.restore(key).is_empty() and stale.data.prizes[3].gift == "耳机")
	var before := _view(stale)
	assert(live.draw().is_empty())
	assert(stale.draw() and _view(stale) == before)
	assert(live.current.size() == 4 and live.data.pending and live.left(3) == 1)
	for record in live.current:
		assert(record.round == 1 and record.rank == 3 and not live.pool.remaining.has(record.id))
		assert(record.actor == live.data.people[record.id].actor and record.prize == "幸运星")
	before = _view(live)
	assert(live.draw() and live.cancel_award(0, "无效") and _view(live) == before)
	# Simulate interruption after commit but before the reveal and its acknowledgement.
	var resumed := Session.new(Store.new(disk.folder()))
	assert(resumed.restore(key).is_empty() and _view(resumed) == before)
	assert(resumed.acknowledge().is_empty() and resumed.current.is_empty())
	assert(live.acknowledge() and _view(live) == before)
	var version: int = resumed.data.revision
	assert(resumed.acknowledge().is_empty() and resumed.data.revision == version)
	var active := Session.new(disk)
	assert(active.restore(key).is_empty() and not active.data.pending and active.current.is_empty())
	assert(active.next_count() == 1 and active.draw().is_empty() and active.current.size() == 1)
	assert(active.current[0].round == 2 and active.acknowledge().is_empty())
	assert(active.pool.prize == 3 and not active.next_count() and active.draw())
	active.advance_rank()
	assert(active.pool.prize == 2 and active.left(3) == 0)
	var removed: int = active.data.records[0].id
	var available := active.pool.remaining.duplicate()
	before = _view(active)
	assert(active.cancel_award(-1, "错误") and active.cancel_award(5, "错误"))
	assert(active.cancel_award(0, "   ") and active.cancel_award(0, "原因\n换行"))
	assert(active.cancel_award(0, "长".repeat(81)) and _view(active) == before)
	assert(active.cancel_award(0, "  未到场  ").is_empty())
	assert(active.data.records[0].void_reason == "未到场" and active.data.records[0].void_at)
	assert(active.cancel_award(0, "不能重复") and active.data.records.size() == 5)
	assert(active.pool.records.size() == 4 and active.pool.remaining == available)
	assert(active.pool.prize == 3 and active.next_count() == 1)
	assert(active.draw().is_empty() and active.current[0].id != removed and active.current[0].round == 3)
	assert(active.restore(key).is_empty() and active.current.size() == 1 and active.data.pending)
	assert(active.acknowledge().is_empty())
	active.advance_rank()
	assert(resumed.cancel_award(1, "过期窗口") and resumed.data.revision == version)
	for rank in [2, 1, 0]:
		assert(active.pool.prize == rank)
		assert(active.next_count() == (2 if rank == 2 else 1))
		assert(active.draw().is_empty() and active.acknowledge().is_empty())
		active.advance_rank()
	assert(active.counts == [1, 1, 2, 5] and active.pool.records.size() == 9)
	assert(active.pool.remaining.size() == 1 and active.next_count() == 0 and active.draw())
	var ids := {}
	for record in active.data.records:
		assert(not ids.has(record.id))
		ids[record.id] = true
	assert(ids.size() == 10 and ids.has(removed) and not active.pool.remaining.has(removed))
	assert(active.restore(key).is_empty() and active.counts == [1, 1, 2, 5])
	print("PASS immutable source, pending replay, quotas, final batch, replacement, stale windows")
	return true

func _repeat_prizes() -> bool:
	var prizes := Session.defaults(4)
	for spec in prizes:
		assert(not spec.allow_repeat)
	prizes[3].quota = 2
	prizes[3].batch = 2
	assert(Session.config_error("普通奖超额", _people(4), prizes))
	prizes[0].allow_repeat = true
	prizes[0].quota = 5
	assert(Session.config_error("单档超额", _people(4), prizes))
	prizes[0].quota = 4
	prizes[0].batch = 2
	var s := Session.new(disk)
	assert(s.create("全员特等奖", _people(4), prizes, false).is_empty())
	var key: String = s.data.key
	var ordinary := {}
	for rank in [3, 2, 1]:
		assert(s.pool.prize == rank and s.draw().is_empty())
		for record in s.current:
			assert(not ordinary.has(record.id))
			ordinary[record.id] = true
		assert(s.acknowledge().is_empty())
		s.advance_rank()
	assert(ordinary.size() == 4 and s.pool.prize == 0 and s.pool.remaining == range(4))
	s.pool.prize = 2
	assert(s.pool.remaining.is_empty() and not s.next_count() and s.can_draw_any())
	s.pool.prize = 0
	assert(s.draw().is_empty() and s.current.size() == 2)
	var pending := _view(s)
	s = Session.new(disk)
	assert(s.restore(key).is_empty() and _view(s) == pending)
	assert(s.acknowledge().is_empty() and s.pool.remaining.size() == 2)
	assert(s.draw().is_empty() and s.acknowledge().is_empty())
	var grand := {}
	for r in s.data.records.slice(4):
		assert(r.rank == 0 and ordinary.has(r.id) and not grand.has(r.id))
		grand[r.id] = true
	assert(grand.size() == 4 and not s.can_draw_any())
	# An earlier award can be voided after a valid win in another tier.
	assert(s.cancel_award(0,"缺席").is_empty() and s.restore(key).is_empty())
	assert(s.counts == [4,1,1,1] and not s.can_draw_any())

	prizes[0].quota = 2
	prizes[2].allow_repeat = true
	assert(s.create("切换奖项", _people(4), prizes, true).is_empty())
	s.pool.prize = 2
	assert(s.draw().is_empty() and s.acknowledge().is_empty())
	var winner: int = s.data.records[0].id
	s.pool.prize = 3
	assert(not s.pool.remaining.has(winner))
	s.pool.prize = 0
	assert(s.pool.remaining.has(winner))
	assert(s.cancel_award(0,"未到场").is_empty())
	for rank in 4:
		s.pool.prize = rank
		assert(not s.pool.remaining.has(winner))

	var legacy := _prizes()
	for spec in legacy:
		spec.erase("allow_repeat")
	assert(s.create("旧版活动",_people(),legacy,false).is_empty())
	assert(s.draw().is_empty() and s.acknowledge().is_empty() and s.restore(s.data.key).is_empty())
	s.pool.prize = 0
	assert(s.pool.remaining.size() == 7)
	print("PASS cross-tier eligibility, per-tier uniqueness, replay, voids and legacy events")
	return true

func _incremental_rounds() -> bool:
	var people := _people(12)
	for i in people.size():
		people[i].tags = [["甲", "北区"], ["乙", "北区"], ["丙"]][i % 3]
	var prizes := _prizes()
	for i in prizes.size():
		prizes[i].quota = [12, 4, 8, 4][i]
		prizes[i].batch = [3, 2, 3, 4][i]
		prizes[i].tags = [[], ["乙", "丙"], ["甲", "北区"], ["甲", "北区"]][i]
		prizes[i].match_all = i == 3
		prizes[i].allow_repeat = i in [0, 2]
	var s := Session.new(disk)
	assert(not s.create("增量候选", people, prizes, false))
	assert(s.prepare_acknowledge() == {"issue":"", "candidate":{}})
	var replay := Session.new(disk)
	var pools := s.pool.candidates_by_rank.duplicate()
	for round_index in 10:
		for locking in [true, false]:
			var before := _view(s)
			var writes := disk.writes
			var plan := s.prepare_draw() if locking else s.prepare_acknowledge()
			assert(not plan.issue and plan.candidate.pending == locking)
			assert(_view(s) == before and disk.writes == writes)
			assert(not disk.save(plan.candidate) and _view(s) == before)
			s.apply_committed(plan.candidate)
			for rank in pools.size():
				assert(is_same(pools[rank], s.pool.candidates_by_rank[rank]))
			if locking:
				assert(s.current[0].round == round_index + 1)
				assert(s.prepare_draw().candidate.is_empty())
			else:
				assert(s.pool.candidates_by_rank == before.candidates and s.pool.records == before.records)
				s.advance_rank()
			# Compare every pool, reveal order, history order and counts to a full reload.
			assert(not replay.restore(s.data.key) and _view(replay) == _view(s))
	assert(s.counts == [12, 4, 8, 4] and not s.can_draw_any())
	print("PASS staged commits leave live data untouched and match replay across mixed scopes")
	return true

func _custom_prizes() -> bool:
	var roster:=_people(20)
	for i in roster.size():
		roster[i].tags=[["甲"],["乙"],["丙"],[]][i%4]
	var prizes:=_prizes()
	for i in 5:
		prizes.append({"name":"自定义%d"%i,"gift":"","quota":1,"batch":1})
	prizes[8].merge({"tags":["甲","乙"],"quota":4,"batch":4,"tier":1},true)
	prizes[7].tags=[""]
	prizes[6].tags=["甲","乙"]
	prizes[6].allow_repeat=true
	var s:=Session.new(disk)
	var brand:=Session.Brand.defaults()
	brand.name="城光"
	brand.message="欢迎光临"
	assert(s.create("交流会",roster,prizes,false,brand).is_empty())
	assert(s.pool.prize==8 and s.pool.tier==1 and s.counts.size()==9)
	assert(s.pool.remaining==[0,1,4,5,8,9,12,13,16,17])
	assert(s.pool.candidates_by_rank[7]==[3,7,11,15,19])
	assert(s.draw().is_empty() and s.current.size()==4)
	assert(s.restore(s.data.key).is_empty() and s.data.brand==brand)
	assert(s.pool.prize==8 and s.pool.remaining.size()==6 and s.pool.candidates_by_rank[6].size()==10)
	for r in s.current:
		assert(r.rank==8 and roster[r.id].tags in [["甲"],["乙"]])
	assert(s.acknowledge().is_empty())
	s.advance_rank()
	assert(s.pool.prize==7 and s.pool.tier==3)
	assert(s.cancel_award(0,"缺席").is_empty() and s.pool.prize==8 and s.next_count()==1)
	assert(s.pool.candidates_by_rank[6].size()==9 and s.draw().is_empty())
	var invalid:=s.data.duplicate(true)
	invalid.records[-1].id=2
	assert(disk.save(invalid).is_empty() and s.restore(invalid.key))
	for scope in [["不存在"],["甲","甲"],"甲",[null]]:
		prizes[8].tags=scope
		assert(Session.config_error("限定标签",roster,prizes))
	prizes[8].tags=["乙"]
	prizes[8].quota=6
	assert(Session.config_error("标签超额",roster,prizes))
	assert(s.create("单奖项",roster,[prizes[0]],true).is_empty() and s.pool.PRIZES.size()==1)
	var styles := Session.defaults(4)
	styles[0].quota = 0
	styles[1].tier = 0
	assert(not s.create("同档特效", roster, styles, true))
	assert(s.pool.prize_for_style(0) == 1 and s.can_switch())
	styles[1].quota = 0
	styles[2].quota = 0
	assert(not s.create("仅剩一档", roster, styles, true))
	assert(s.pool.prize_for_style(0) == -1 and not s.can_switch())
	var legacy:=s.data.duplicate(true)
	legacy.erase("brand")
	legacy.erase("default_motion")
	legacy.erase("role_theme")
	legacy.prizes=Session.defaults()
	for spec in legacy.prizes:
		spec.erase("tier")
		spec.erase("tags")
		spec.erase("match_all")
		spec.erase("motion")
	assert(disk.save(legacy).is_empty() and s.restore(legacy.key).is_empty())
	assert(s.data.brand==Session.Brand.defaults() and s.pool.tiers==[0,1,2,3] and s.pool.remaining.size()==20)
	assert(s.data.default_motion==Motion.ORBIT and s.motion_for(s.pool.prize)==Motion.ORBIT)
	assert(s.data.role_theme==Portraits.NOVA)
	print("PASS custom prizes, tag filters, shared effects, branding, legacy and out-of-scope replay")
	return true

func _role_themes() -> bool:
	var original:=_people(16)
	var people:=Portraits.for_theme(original,Portraits.FANREN)
	var copy:=Portraits.for_theme(people,Portraits.NOVA)
	for i in people.size():
		assert(people[i].actor==Portraits.choose(people[i].code,people[i].sex,Portraits.FANREN))
		assert(people[i].actor>=Portraits.TOTAL and Portraits.gender(people[i].actor)==people[i].sex)
		assert(copy[i].actor==original[i].actor and original[i].actor==i)
	assert(Portraits.for_theme(copy,Portraits.FANREN)==people)
	var s:=Session.new(disk)
	var prizes:=Session.defaults(people.size())
	assert(s.create("混合错误",people,prizes,true))
	assert(s.create("人界",people,prizes,false,Session.Brand.defaults(),Motion.HELIX,Portraits.FANREN)=="")
	assert(s.draw()=="" and s.current.size()==4)
	var snapshots:=_view(s)
	var replay:=Session.new(disk)
	assert(replay.restore(s.data.key)=="")
	assert(replay.data.role_theme==Portraits.FANREN)
	assert(replay.data.pending and replay.current==snapshots.current)
	assert(replay.pool.remaining==snapshots.remaining and replay.pool.records==snapshots.records)
	assert(replay.acknowledge()=="")
	assert(replay.cancel_award(0,"补抽测试")=="")
	assert(replay.data.role_theme==Portraits.FANREN and replay.pool.records.size()==3)
	# The last roster ID must survive locking and restart without being reassigned.
	var last:=_people(1)
	last[0].actor=106
	last[0].sex=Portraits.gender(106)
	var solo:=Session.new(disk)
	assert(solo.create("末页",last,Session.defaults(1),false,Session.Brand.defaults(),Motion.ORBIT,Portraits.FANREN)=="")
	assert(solo.draw()=="" and solo.current[0].actor==106)
	var resumed:=Session.new(disk)
	assert(resumed.restore(solo.data.key)=="" and resumed.data.pending)
	assert(resumed.current==solo.current and resumed.pool.people[0].actor==106)
	last[0].actor=107
	assert(Session.config_error("越界",last,Session.defaults(1),Motion.ORBIT,true,Portraits.FANREN))
	var broken:=replay.data.duplicate(true)
	broken.people[0].other_actor=Portraits.TOTAL
	assert(disk.save(broken)=="" and replay.restore(broken.key))
	var invalid:=s.data.duplicate(true)
	invalid.key=""
	invalid.revision=0
	invalid.role_theme="unknown"
	assert(disk.save(invalid)=="" and replay.restore(invalid.key))
	print("PASS isolated theme assignments, pending replay, voids and save validation")
	return true

func _motion_settings() -> bool:
	var prizes:=Session.defaults(4)
	prizes[0].motion=Motion.ORBIT
	prizes[1].motion=Motion.INHERIT
	prizes[2].erase("motion")
	prizes[3].motion=Motion.NOVA
	var s:=Session.new(disk)
	var brand:=Session.Brand.defaults()
	var writes:=disk.writes
	assert(s.create("无效默认动画",_people(4),prizes,false,brand,Motion.INHERIT))
	assert(s.create("彩排",_people(4),prizes,true,brand,Motion.METEOR).is_empty())
	assert(s.motion_for(0)==Motion.ORBIT and s.motion_for(1)==Motion.METEOR)
	assert(s.motion_for(2)==Motion.METEOR and s.motion_for(3)==Motion.NOVA)
	assert(disk.writes==writes)
	assert(s.create("正式",_people(4),prizes,false,brand,Motion.HELIX).is_empty())
	prizes[3].motion=Motion.ORBIT
	assert(s.draw().is_empty() and s.restore(s.data.key).is_empty())
	assert(s.data.pending and s.pool.prize==3 and s.motion_for(3)==Motion.NOVA)
	assert(s.acknowledge().is_empty())
	s.advance_rank()
	assert(s.pool.prize==2 and s.motion_for(2)==Motion.HELIX)
	assert(s.motion_for(1)==Motion.HELIX and s.motion_for(0)==Motion.ORBIT)
	print("PASS prize motion overrides, inherited defaults, rehearsal and pending replay")
	return true

func _failures() -> bool:
	var s := Session.new(disk)
	assert(s.create("中断测试", _people(), _prizes(), false).is_empty())
	for action in ["draw", "acknowledge", "cancel_award"]:
		var before := _view(s)
		disk.fail = true
		var args := [0, "缺席"] if action == "cancel_award" else []
		assert(s.callv(action, args) and _view(s) == before)
		assert(disk.load_event(s.data.key).event == before.data)
		disk.fail = false
		assert(s.callv(action, args).is_empty())
	var practice := Session.new(disk)
	assert(practice.create("彩排", _people(), _prizes(), true).is_empty())
	var original := _view(practice)
	disk.fail = true
	assert(practice.create("正式", _people(), _prizes(), false))
	disk.fail = false
	assert(_view(practice) == original, "Failed live creation changed rehearsal mode")
	var interrupted := InterruptedSelection.new(disk)
	assert(interrupted.create("未完成选取", _people(), _prizes(), false).is_empty())
	var previous := _view(interrupted)
	assert(interrupted.draw() and interrupted.calls == 2)
	assert(_view(interrupted) == previous and disk.load_event(interrupted.data.key).event == previous.data)
	print("PASS failed create, draw, acknowledgement and void preserve memory and disk")
	return true

func _record(id: int, rank: int = 3, number: int = 1) -> Dictionary:
	return {"id":id, "rank":rank, "round":number, "at":"2026-12-31 12:00:00", "void_reason":"", "void_at":""}

func _void_timing() -> bool:
	var s := Session.new(disk)
	assert(not s.create("作废时序", _people(), _prizes(), true))
	var before := _view(s)
	var event := s.data.duplicate(true)
	var first := _record(0, 0)
	first.void_reason = "缺席"
	first.void_at = "2026-12-31 12:01:00"
	first.void_after_round = 2
	event.records = [first, _record(1, 0, 2)]
	assert(not disk.save(event))
	assert(s.restore(event.key).contains("超过名额") and _view(s) == before)
	first.void_after_round = 1
	assert(not disk.save(event))
	assert(not s.restore(event.key) and s.counts[0] == 1)
	# Archives without an explicit void round used the award's round.
	first.erase("void_after_round")
	assert(not disk.save(event) and not s.restore(event.key))
	event.prizes[0].quota = 0
	event.records = [first]
	assert(not disk.save(event) and s.restore(event.key).contains("超过名额"))
	print("PASS voids release quota after the indicated round, including legacy voids")
	return true

func _invalid_events() -> bool:
	# All these snapshots have valid storage checksums, but violate business rules.
	var s := Session.new(disk)
	assert(s.create("正常", _people(), _prizes(), true).is_empty())
	var original := _view(s)
	var voided := _record(0)
	voided.void_reason = "作废"
	voided.void_at = "2026-12-31 12:01:00"
	var unpaired := voided.duplicate()
	unpaired.void_reason = ""
	var open_prizes := _prizes()
	open_prizes[2].allow_repeat = true
	var cases := [
		{"default_motion":Motion.INHERIT}, {"default_motion":Motion.NAMES.size()}, {"default_motion":"0"},
		{"prizes":open_prizes, "records":[_record(0,2), _record(0,2,2)]},
		{"prizes":open_prizes, "records":[_record(0,2), _record(0,3,2)]},
		{"prizes":open_prizes, "records":[voided, _record(0,2,2)]},
		{"schema":1}, {"schema":"wrong"}, {"pending":true}, {"records":"bad"}, {"records":[null]},
		{"records":[_record(-1)]}, {"records":[_record(11)]}, {"records":[_record(1, 4)]},
		{"records":[_record(0), _record(0)]}, {"records":[_record(0, 3, 2)]},
		{"records":[_record(1), _record(2, 1)]}, {"records":[_record(0, 0), _record(1, 0, 2)]},
		{"records":[_record(0), _record(1), _record(2), _record(3), _record(4)]},
		{"records":[unpaired]}, {"records":[voided], "pending":true},
		{"records":[voided, null], "pending":true}
	]
	for mode in [-2,Motion.NAMES.size(),"0",null]:
		var prizes:=_prizes()
		prizes[0].motion=mode
		cases.append({"prizes":prizes})
	for malformed in cases:
		var corrupted := s.data.duplicate(true)
		corrupted.merge(malformed, true)
		assert(disk.save(corrupted).is_empty())
		assert(s.restore(corrupted.key) and _view(s) == original)
	print("PASS rejected ", cases.size(), " malformed snapshots")
	return true
