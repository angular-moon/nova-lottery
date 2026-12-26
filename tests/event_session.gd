extends SceneTree

const Session = preload("res://scripts/event_session.gd")
const Store = preload("res://scripts/event_store.gd")
const Portraits = preload("res://scripts/portraits.gd")
const PREFIX := "res://preview/session-test-"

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
	var path := ProjectSettings.globalize_path(PREFIX + Crypto.new().generate_random_bytes(12).hex_encode())
	assert(not DirAccess.dir_exists_absolute(path))
	disk = SimulatedDisk.new(path)
	var ok := _configuration() and _practice() and _rounds() and _repeat_prizes() and _failures() and _invalid_events()
	_cleanup(path)
	if ok:
		print("PASS event_session")
	quit(0 if ok else 1)

func _people(n: int = 11) -> Array:
	var people := []
	for i in n:
		var actor := i % Portraits.TOTAL
		people.append({"code":"%05d" % i, "title":"模拟员工%d" % i, "team":"测试部",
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
		"records":s.pool.records, "people":s.pool.people, "names":s.pool.PRIZES}.duplicate(true)

func _configuration() -> bool:
	for n in [1, 2, 3, 4, 11, 1000, 1024]:
		assert(Session.config_error("测试", _people(n), Session.defaults(n)).is_empty())
	assert(Session.config_error("  ", _people(), _prizes()))
	assert(Session.config_error("测试", [], _prizes()))
	assert(Session.config_error("测试", _people(1025), _prizes()))
	assert(Session.config_error("测试", _people(8), _prizes()))
	for field in [{"code":"00000"}, {"actor":48}, {"sex":"未知"}, {"title":""}]:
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

func _rounds() -> bool:
	var people := _people()
	var prizes := _prizes()
	var live := Session.new(disk)
	assert(live.create("模拟年会", people, prizes, false).is_empty())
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
		{"prizes":open_prizes, "records":[_record(0,2), _record(0,2,2)]},
		{"prizes":open_prizes, "records":[_record(0,2), _record(0,3,2)]},
		{"prizes":open_prizes, "records":[voided, _record(0,2,2)]},
		{"schema":2}, {"schema":"wrong"}, {"pending":true}, {"records":"bad"}, {"records":[null]},
		{"records":[_record(-1)]}, {"records":[_record(11)]}, {"records":[_record(1, 4)]},
		{"records":[_record(0), _record(0)]}, {"records":[_record(0, 3, 2)]},
		{"records":[_record(1), _record(2, 1)]}, {"records":[_record(0, 0), _record(1, 0, 2)]},
		{"records":[_record(0), _record(1), _record(2), _record(3), _record(4)]},
		{"records":[unpaired]}, {"records":[voided], "pending":true},
		{"records":[voided, null], "pending":true}
	]
	for malformed in cases:
		var corrupted := s.data.duplicate(true)
		corrupted.merge(malformed, true)
		assert(disk.save(corrupted).is_empty())
		assert(s.restore(corrupted.key) and _view(s) == original)
	print("PASS rejected ", cases.size(), " malformed snapshots")
	return true

func _cleanup(path: String):
	assert(path.begins_with(ProjectSettings.globalize_path(PREFIX)))
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.include_hidden = true
	for name in directory.get_files():
		DirAccess.remove_absolute(path.path_join(name))
	for name in directory.get_directories():
		assert(not directory.is_link(name))
		_cleanup(path.path_join(name))
	DirAccess.remove_absolute(path)
