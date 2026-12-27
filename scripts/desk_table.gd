extends "res://scripts/desk_style.gd"

# The table owns filtering and pagination. Mutations and their confirmation
# dialogs stay in the desk. Buttons always refer to the original record.
signal open_requested(key: String)
signal delete_requested(record: Dictionary)
signal void_requested(index: int)
signal edit_requested(index: int)

enum View { DRAFT, ARCHIVES, ROSTER, RESULTS }
const ROWS_PER_PAGE := 4
const COLUMNS := {
	View.DRAFT: [["编号", 0], ["姓名", 98], ["标签", 208], ["角色", 324]],
	View.ARCHIVES: [["活动名称", 0], ["保存时间", 731], ["存档编号", 1144]],
	View.ROSTER: [["序号", 0], ["编号", 172], ["姓名", 518], ["标签", 888], ["角色", 1411]],
	View.RESULTS: [["轮次", 0], ["姓名", 110], ["编号", 326], ["标签", 584], ["奖项", 860], ["开奖时间", 1122], ["状态", 1406]]
}

var number := 0
var _view := View.DRAFT
var _entries := []
var _event := {}
var _query := ""
var _indices := PackedInt32Array()

func _init(body_font: SystemFont, strong_font: SystemFont):
	regular = body_font
	bold = strong_font
	host = self

func show_archives(history: Array, page: int):
	_view = View.ARCHIVES
	_event = {}
	_query = ""
	_entries = history
	_indices = PackedInt32Array(range(history.size()))
	_render(page)

func show_roster(people: Array, compact := false):
	_view = View.DRAFT if compact else View.ROSTER
	_event = {}
	_entries = people
	_refresh()

func show_results(event: Dictionary):
	_view = View.RESULTS
	_event = event
	_entries = event.records
	_refresh()

func search(text: String):
	if _view == View.ARCHIVES:
		return
	_query = text.strip_edges().to_lower()
	_refresh()

func turn(step: int):
	_render(number + step)

func reveal(index: int):
	_render(index / ROWS_PER_PAGE)

func _refresh():
	_indices.clear()
	var results := _view == View.RESULTS
	for i in _entries.size():
		var idx := _entries.size() - 1 - i if results else i
		var entry: Dictionary = _entries[idx]
		# Hide the entire pending round before searching, counting or paging.
		if results and _event.pending and entry.round == _entries[-1].round:
			continue
		if _query:
			var person: Dictionary = _event.people[entry.id] if results else entry
			var label: String = " ".join([person.title, person.code, Tags.text(person.tags)])
			if results:
				label += " " + _event.prizes[entry.rank].name
			if not label.to_lower().contains(_query):
				continue
		_indices.append(idx)
	_render(0)

func _empty_message() -> String:
	if _view == View.ARCHIVES:
		return "还没有已存档的活动"
	if _query or _view != View.RESULTS:
		return "未找到匹配的人员"
	return "本轮已锁定，重播确认后显示明细" if _event.pending else "还没有中奖记录"

func _render(page: int):
	clear(self)
	var archive := _view == View.ARCHIVES
	var per := 6 if archive else ROWS_PER_PAGE
	var pages := maxi(1, ceili(_indices.size() / float(per)))
	number = clampi(page, 0, pages - 1)
	var width := size.x
	var bottom := size.y - 54.
	for column in COLUMNS[_view]:
		caption(column[0], column[1], 0., 213, 39, 20, DIM)
	stroke(0, 43, width)
	if _indices.is_empty():
		caption(_empty_message(), 0, 76, width, bottom - 106, 25, SUB, false, HORIZONTAL_ALIGNMENT_CENTER)
	var start := number * per
	for i in mini(per, _indices.size() - start):
		var idx := _indices[start + i]
		var y := 49. + i * (77. if archive else 49.)
		match _view:
			View.ARCHIVES: _archive_row(_entries[idx], y)
			View.RESULTS: _result_row(idx, _entries[idx], y)
			_: _person_row(idx, _entries[idx], y)
	stroke(0, bottom - 5, width)
	caption("共 %d 条" % _indices.size(), 0, bottom, 166, 48, 20, SUB)
	action("上一页", width - 336, bottom + 2, 111, 45, turn.bind(-1), "text", 20).disabled = number == 0
	caption("%d / %d" % [number + 1, pages], width - 229, bottom, 122, 48, 20, SUB, false, HORIZONTAL_ALIGNMENT_CENTER)
	action("下一页", width - 110, bottom + 2, 111, 45, turn.bind(1), "text", 20).disabled = number + 1 >= pages

func _archive_row(record: Dictionary, y: float):
	caption(record.title, 0, y, 677, 58, 27, WHITE, true)
	if record.issue:
		caption(record.issue, 731, y, 782, 61, 21, RED)
	else:
		caption(record.updated, 731, y, 359, 60, 23, SUB)
		caption(record.key.left(8), 1144, y, 180, 60, 23, DIM)
		action("载入活动", 1344, y + 3, 175, 54, open_requested.emit.bind(record.key), "gold", 22, "next")
	if record.get("can_delete", false):
		var label := "清理" if record.get("cleanup", false) else "删除"
		action(label, 1540, y + 3, 112, 54, delete_requested.emit.bind(record), "red", 22)
	stroke(0, y + 67, size.x)

func _person_row(idx: int, person: Dictionary, y: float):
	var role := "%02d  %s" % [person.actor + 1, person.sex]
	const Portraits = preload("res://scripts/portraits.gd")
	if person.actor >= Portraits.TOTAL:
		role = Portraits.NAMES[person.actor-Portraits.TOTAL]
	if _view == View.DRAFT:
		for cell in [[person.code, 0, 90], [person.title, 98, 102]]:
			caption(cell[0], cell[1], y, cell[2], 44, 21, WHITE)
		var tags := Tags.text(person.tags)
		var cell := caption(tags, 208, y, 108, 44, 21, WHITE)
		if person.tags.size() > 1 and cell.tooltip_text:
			var summary := "%s +%d" % [person.tags[0], person.tags.size()-1]
			cell.text = summary if regular.get_string_size(summary,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x <= 108 else "%d 个标签" % person.tags.size()
		var point := mini(21, 100 / role.length()) if person.actor >= Portraits.TOTAL else 21
		caption(role, 324, y, 100, 44, point, WHITE)
		var edit := action("编辑", 426, y, 72, 44, edit_requested.emit.bind(idx), "text", 20)
		edit.add_theme_color_override("font_color", GOLD)
		edit.tooltip_text = "编辑或移除「%s」" % person.title
	else:
		for cell in [[str(idx + 1), 0, 111], [person.code, 172, 324], [person.title, 518, 320], [Tags.text(person.tags), 888, 485], [role, 1411, 160]]:
			caption(cell[0], cell[1], y, cell[2], 44, 22, WHITE)

func _result_row(idx: int, record: Dictionary, y: float):
	var person: Dictionary = _event.people[record.id]
	var prize: Dictionary = _event.prizes[record.rank]
	var tier := Grades.tier(prize, record.rank)
	var active: bool = not record.void_reason
	var ink := WHITE if active else DIM
	caption(str(record.round), 0, y, 100, 44, 22, DIM)
	caption(person.title, 110, y, 200, 44, 23, ink, true)
	caption(person.code, 326, y, 243, 44, 22, ink)
	caption(Tags.text(person.tags), 584, y, 257, 44, 22, ink)
	caption(prize.name, 860, y, 245, 44, 22, Color(Grades.METALS[tier]))
	caption(record.at, 1122, y, 265, 44, 21, SUB)
	caption("有效" if active else "作废", 1406, y, 90, 44, 21, MINT if active else RED)
	if active and not _event.pending:
		action("作废", 1508, y, 142, 42, void_requested.emit.bind(idx), "red", 20)
	elif not active:
		caption(record.void_reason, 1508, y, 137, 44, 19, DIM)
