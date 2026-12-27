extends "res://scripts/touch_ui.gd"

const Session=preload("res://scripts/event_session.gd")
const Files=preload("res://scripts/event_files.gd")
const Portraits=preload("res://scripts/portraits.gd")
const Library=preload("res://scripts/roster_library.gd")
const Store=preload("res://scripts/event_store.gd")
const Pool=preload("res://scripts/draw_pool.gd")
const Brand=preload("res://scripts/branding.gd")
const Grades=preload("res://scripts/grades.gd")
const Motion=preload("res://scripts/motion.gd")
const Music=preload("res://scripts/music_manager.gd")
const Quality=preload("res://scripts/touch_quality.gd")
const Documents=preload("res://scripts/touch_files.gd")
const Scanner=preload("res://scripts/touch_scanner.gd")
const Receiver=preload("res://scripts/touch_receiver.gd")
const Show=preload("res://scripts/touch_stage.gd")
var assets:=preload("res://scripts/stage_assets.gd").new()
var music:=Music.new()
var quality:Quality
var store:=Store.new()
var library:Library
var docs:=Documents.new()
var session:Session
var show:Show
var route:="draft"
var choosing:=false
var title:=Brand.DEFAULT_TITLE
var brand:=Brand.defaults()
var people:=[]
var role_theme:=Portraits.NOVA
var prizes:=Session.defaults()
var edited:=false
var motion:=0
var editing_brand:Dictionary
var draft_scroll:=0
var logo_view:TextureRect

func _ready():
	orient(AppOrientation.USER)
	library=Library.new(store.folder())
	if not quality:
		quality=Quality.new()
	setup_ui()
	add_child(music)
	if store.list_events():
		history()
	else:
		draft()
	report(music.library.issue)

func _process(_dt):
	update_keyboard()
	if not show:
		assets.library.warm_up()

func _exit_tree():
	assets.library.finish_request()

func _notification(what):
	if what==NOTIFICATION_WM_GO_BACK_REQUEST:
		back()
	if what==NOTIFICATION_APPLICATION_PAUSED and show:
		show.process_mode=Node.PROCESS_MODE_DISABLED
	if what==NOTIFICATION_APPLICATION_RESUMED:
		if choosing:
			RenderingServer.set_render_loop_enabled(true)
		if show:
			show.reset_tilt()
			show.process_mode=Node.PROCESS_MODE_INHERIT

# Android ActivityInfo values. LOCKED preserves the display's actual rotation,
# including reverse landscape. USER respects the system auto-rotate switch.
enum AppOrientation { LANDSCAPE=0, PORTRAIT=1, USER=2, LOCKED=14 }

func orient(mode:AppOrientation):
	if OS.get_name()!="Android":
		return
	var runtime=Engine.get_singleton("AndroidRuntime")
	if runtime:
		var activity=runtime.getActivity()
		var request:=func():activity.setRequestedOrientation(mode)
		activity.runOnUiThread(runtime.createRunnableFromGodotCallable(request))
	else:
		if mode==AppOrientation.USER:
			DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)
		else:
			var wide:=get_window().size.x>get_window().size.y if mode==AppOrientation.LOCKED else mode==AppOrientation.LANDSCAPE
			DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE if wide else DisplayServer.SCREEN_PORTRAIT)

func _unhandled_key_input(event):
	if event.is_pressed() and not event.is_echo() and event.keycode==KEY_ESCAPE:
		back()

func back():
	if choosing:
		return
	if sheet:
		close_sheet()
	elif show:
		show.back()
	elif route=="summary":
		history()
	elif route=="history":
		draft()
	else:
		confirm("退出 NOVA","未创建的活动设置将丢失，正式活动仍保存在本机。","退出应用",get_tree().quit)

func section(caption:String) -> HBoxContainer:
	var line:=row(body)
	label(line,caption,18)
	return line

func draft(keep_position:=false):
	route="draft"
	page("N O V A")
	button(head,"声音",audio_settings,"flat")
	button(head,"历史活动",history,"link")
	var line:=section("新建活动")
	button(line,"品牌设置",edit_brand,"link")
	var name_row:=row(box(body,6),6)
	var tag:=centered(name_row,"活动名称",14,MUTED)
	tag.size_flags_horizontal=Control.SIZE_FILL
	tag.custom_minimum_size.x=78
	var input:=entry(name_row,title,"填写活动名称",32)
	input.text_changed.connect(func(value):title=value)
	line=section("参与名单")
	button(line,"添加人员",edit_person.bind(people.size()),"link").disabled=people.size()>=Files.MAX_PEOPLE
	var roster:=column(box(body,9),4)
	if people:
		line=row(roster)
		button(line,"%d 人 · 编辑名单"%people.size(),func():roster_list(people),"soft",true)
		button(line,"保存名单",save_roster_sheet,"link")
	line=row(roster)
	button(line,"名单库",roster_library,"soft" if people else "main",true,16)
	button(line,"粘贴名单",paste_sheet,"link")
	label(roster,"在名单库中导入 Excel / CSV 或扫码接收。",13,MUTED,true)
	line=row(body)
	label(line,"角色主题",15,MUTED)
	var themes:=Portraits.THEME_NAMES.keys()
	var selector:=select(line,Portraits.THEME_NAMES.values(),themes.find(role_theme))
	selector.name="RoleTheme"
	for state in ["normal","hover","pressed","hover_pressed"]:
		selector.get_theme_stylebox(state).border_color=GOLD
	selector.item_selected.connect(func(index:int):
		role_theme=themes[index]
		people=Portraits.for_theme(people,role_theme))
	var total:=0
	for spec in prizes:
		total+=spec.quota
	line=section("奖项设置")
	label(line,"%d 个名额"%total,13,MUTED)
	button(line,"＋ 添加",edit_prize.bind(prizes.size()),"link")
	var rows:=column(box(body,5),3)
	for i in prizes.size():
		var p:Dictionary=prizes[i]
		var tile:=button(rows,"",edit_prize.bind(i),"item",true)
		tile.custom_minimum_size.y=67
		var contents:=row(tile,9)
		contents.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		contents.offset_left=10
		contents.offset_right=-10
		var tier:int=Grades.tier(p,i)
		var medal:=centered(contents,Grades.RARITY[tier],16,Color(Grades.METALS[tier]))
		medal.size_flags_horizontal=Control.SIZE_FILL
		medal.custom_minimum_size.x=42
		var text:=column(contents,1)
		text.alignment=BoxContainer.ALIGNMENT_CENTER
		grow(text)
		label(text,p.name,16)
		var note:=str(p.gift+" · " if p.gift else "")+Files.Tags.scope_text(p)
		label(text,note+(" · 可复中" if p.get("allow_repeat",false) else ""),12,MUTED)
		var amounts:=column(contents,0)
		amounts.alignment=BoxContainer.ALIGNMENT_CENTER
		amounts.custom_minimum_size.x=82
		centered(amounts,"%d 人"%p.quota if p.quota else "停用",15,GOLD if p.quota else MUTED)
		centered(amounts,"每轮 %d 人"%p.batch,12,MUTED)
		_ignore_pointer(contents)
	line=row(body)
	label(line,"默认动画",15,MUTED)
	var animation:=select(line,Motion.NAMES,motion)
	animation.item_selected.connect(func(value): motion=value)
	label(body,"活动保存在本机，请及时导出结果。" if people else "名单为空时，可用 1,000 位虚拟参与者彩排。",13,MUTED,true)
	button(body,"关于 NOVA 与许可",about,"flat",true,13)
	button(bar,"进入彩排",begin.bind(true),"soft",true,17).custom_minimum_size.y=55
	var create:=button(bar,"创建正式活动",ask_create,"main",true,17)
	create.size_flags_stretch_ratio=1.45
	create.disabled=people.is_empty()
	if keep_position:
		body.get_parent().set_deferred("scroll_vertical",draft_scroll)

func _ignore_pointer(node:Control):
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_pointer(child)

func paste_sheet():
	var text:=TextEdit.new()
	open_sheet("粘贴名单","导入名单")
	label(fields,"每行填写一个姓名或昵称，自动分配编号。也可以粘贴含编号、姓名表头的 Excel 表格。",15,MUTED,true)
	var replace:=toggle(fields,"替换现有名单（默认追加）",false) if people else null
	submit.pressed.connect(func():
		import_result(Documents.paste(text.text,[] if replace and replace.button_pressed else people,role_theme)))
	var area:=fields.get_parent() as ScrollContainer
	var fit:=func():text.custom_minimum_size.y=clampf(area.size.y,48.,235.)
	area.resized.connect(fit)
	fit.call()
	text.placeholder_text="林雨桐\n何沐阳\n叶星辰"
	text.add_theme_font_size_override("font_size",16)
	text.add_theme_stylebox_override("normal",style(FIELD,EDGE,12,12))
	text.add_theme_stylebox_override("focus",style(FIELD,GOLD,12,12))
	fields.add_child(text)
	button(fields,"从剪贴板粘贴",func():text.text=DisplayServer.clipboard_get(),"soft")

func edit_person(index:int):
	if route!="draft":
		return
	draft_scroll=body.get_parent().scroll_vertical
	var adding:=index==people.size()
	var person:Dictionary={} if adding else people[index]
	open_sheet("添加人员" if adding else "编辑人员","添加到名单" if adding else "保存修改")
	var person_name:=entry(group(fields,"姓名"),person.get("title",""),"填写姓名或昵称",64)
	var code:=entry(group(fields,"编号"),person.get("code",""),"留空自动生成" if adding else "填写唯一编号",64)
	var tags:=entry(group(fields,"标签（选填，多个用逗号分隔）"),"、".join(person.get("tags",[])),"例如 星河组，志愿者",Files.Tags.MAX_LENGTH)
	var line:=row(fields)
	var sexes:=["","男","女"]
	var sex:=select(group(line,"性别"),["未填写","男","女"],sexes.find(person.get("sex","")))
	var limits:="1 至 %d"%Portraits.TOTAL
	if role_theme==Portraits.FANREN:
		limits="%d 至 %d"%[Portraits.TOTAL+1,Portraits.TOTAL+Portraits.NAMES.size()]
	var role:=entry(group(line,"角色编号 · "+limits),"" if adding else str(person.actor+1),"留空自动分配",8,true)
	if not adding:
		button(fields,"移除此人",func():
			confirm("移除人员","从本场名单移除「%s」（%s）？"%[person.title,person.code],"确认移除",func():
				people.remove_at(index)
				refresh_roster(true),true),"danger")
	submit.pressed.connect(func():
		var result:=Files.edit_person(people,index,{"title":person_name.text,"code":code.text,
			"tags":tags.text,"sex":sexes[sex.selected],"role":role.text},role_theme)
		if result.issue:
			report(result.issue)
			return
		people=result.people
		refresh_roster(true)
		notify("已添加 %s · 编号 %s"%[people[index].title,people[index].code] if adding else "已保存修改"))

func refresh_roster(keep_position:=false):
	if not edited:
		prizes=Session.defaults(people.size()) if people else Session.defaults()
	draft(keep_position)

func save_roster_sheet():
	open_sheet("保存名单","保存到本机")
	var input:=entry(group(fields,"名单名称（最多 32 字）"),"","例如 星光聚会",0)
	label(fields,"保存当前 %d 人的名单副本。之后编辑草稿不会改动副本。"%people.size(),15,MUTED,true)
	submit.pressed.connect(func():save_roster(input.text.strip_edges()))

func save_roster(name_:String,expected:=""):
	var result:=library.save_roster(name_,people,expected)
	if result.issue:
		report(result.issue)
	elif result.has("existing"):
		var item:Dictionary=result.existing
		confirm("覆盖同名名单","「%s」已有 %d 人，保存于 %s。确认用当前 %d 人的名单覆盖？"%[
			item.title,item.count,item.updated,people.size()],"确认覆盖",save_roster.bind(name_,item.version),true)
	else:
		close_sheet()
		notify("已将「%s」保存到名单库"%name_)

func roster_library():
	open_sheet("名单库")
	var result:=library.list_rosters()
	var tools:=column(fields,4)
	var actions:=row(tools)
	button(actions,"导入名单",choose.bind("library_import"),"main",true)
	button(actions,"扫码接收",scan_roster_sheet,"soft",true)
	actions=row(tools)
	button(actions,"下载模板",choose.bind("template"),"flat",true)
	var export_all:=button(actions,"导出全部",export_roster_sheet.bind(result.entries),"flat",true)
	export_all.disabled=result.entries.is_empty() or not result.issue.is_empty()
	label(fields,"支持 Excel（.xlsx）、UTF-8 CSV 和 NOVA JSON。表格只需「姓名」列，缺失或重复的编号会自动分配。文件含明文人员信息，请妥善保管。",14,MUTED,true)
	if result.issue:
		label(fields,result.issue,15,RED,true)
	elif not result.entries:
		label(fields,"还没有保存的名单。可导入文件、扫码接收，或在活动草稿中添加人员后点「保存名单」。",15,MUTED,true)
	for item in result.entries:
		var line:=row(box(fields))
		var info:=column(line,3)
		grow(info)
		label(info,item.title,16,PEARL,true)
		label(info,"%d 人 · %s"%[item.count,item.updated],13,MUTED,true)
		button(line,"选用",ask_use_roster.bind(item),"soft")
		button(line,"导出",export_roster_sheet.bind([item]),"flat")
		button(line,"删除",ask_delete_roster.bind(item),"danger")

func export_roster_sheet(entries:Array):
	open_sheet("导出名单")
	var caption:="「%s」"%entries[0].title if entries.size()==1 else "共 %d 份名单"%entries.size()
	label(fields,caption,17,GOLD,true)
	button(fields,"Excel（.xlsx）",choose.bind("library_export",-1,entries,true),"main",true,17)
	label(fields,"每份名单一个工作表，可在 Excel 中编辑后重新导入。",14,MUTED,true)
	button(fields,"NOVA JSON",choose.bind("library_export",-1,entries,false),"soft",true,17)
	label(fields,"适合在不同设备的 NOVA 名单库之间转移。两种文件均含明文人员信息，请妥善保管。",14,MUTED,true)

func scan_roster_sheet():
	open_sheet("扫码接收")
	var scanner:=Scanner.new()
	var receiver:=Receiver.new()
	scanner.name="RosterScanner"
	receiver.name="RosterReceiver"
	sheet.add_child(scanner)
	sheet.add_child(receiver)
	var status:=label(box(fields,18),"正在打开相机…",17,GOLD,true)
	label(fields,"手机和电脑连接同一可信局域网。在电脑「名单库」点「扫码分享」，用手机对准二维码。",16,PEARL,true)
	label(fields,"画面仅在手机上识别。名单通过局域网明文传输，确认导入后才保存。",14,MUTED,true)
	var fallback:=column(fields)
	fallback.hide()
	button(fallback,"重新扫码",scan_roster_sheet,"main",true)
	button(fallback,"导入名单",choose.bind("library_import"),"soft",true)
	button(fallback,"粘贴已复制的名单",func():receive_scan(DisplayServer.clipboard_get()),"flat",true)
	var retry:=func(message:String):
		status.text=message
		fallback.show()
	scanner.failed.connect(retry)
	scanner.scanned.connect(func(qr:String):
		status.text="正在从电脑接收名单…"
		var issue:=receiver.receive(qr)
		if issue:
			retry.call(issue))
	receiver.completed.connect(func(result:Dictionary):
		if result.issue:
			retry.call(result.issue)
			return
		preview_rosters(result.bytes,"",retry))
	scanner.begin()

func receive_scan(text:String):
	var result:=Library.scan_bytes(text)
	if result.issue:
		report(result.issue)
		return
	preview_rosters(result.bytes)

func preview_rosters(bytes:PackedByteArray,filename:="",on_error:=Callable()):
	var prepared:=library.prepare_import(bytes,filename)
	if prepared.issue:
		if on_error.is_valid():
			on_error.call(prepared.issue)
		else:
			report(prepared.issue)
		return
	if not prepared.duplicates.is_empty():
		var warning:="同一人重复报名会增加中奖机会。请核对以下记录，如有误，请取消并修改原名单。\n\n"
		confirm("核对同名人员",warning+"\n".join(prepared.duplicates),"确认是不同的人",_confirm_roster_import.bind(prepared))
		return
	_confirm_roster_import(prepared)

func _confirm_roster_import(prepared:Dictionary):
	confirm("导入名单",prepared.preview,"确认导入",import_rosters.bind(prepared.rosters))
	if not people and prepared.rosters.size()==1:
		button(fields,"导入并选用",import_rosters.bind(prepared.rosters,true),"soft",true,17)

func import_rosters(rosters:Array,use_now:=false):
	var result:=library.import_rosters(rosters)
	if not result.issue and use_now and not people and rosters.size()==1:
		apply_roster(rosters[0].people,rosters[0].title)
		return
	roster_library()
	report(result.issue,"已导入 %d 份名单，点「选用」加入草稿"%result.count)

func ask_use_roster(item:Dictionary):
	if people:
		confirm("替换当前名单","选用「%s」（%d 人）将替换草稿中的 %d 人。尚未保存的名单修改将丢失。"%[
			item.title,item.count,people.size()],"确认替换",use_roster.bind(item))
	else:
		use_roster(item)

func use_roster(item:Dictionary):
	var result:=library.load_roster(item.title,item.version)
	if result.issue:
		report(result.issue)
		return
	apply_roster(result.people,item.title)

func apply_roster(roster:Array,name_:String):
	people=Portraits.for_theme(roster,role_theme)
	refresh_roster()
	notify("已选用「%s」，请核对名单和名额"%name_)

func ask_delete_roster(item:Dictionary):
	var message:="删除名单库中的「%s」（%d 人）？当前草稿和历史活动不受影响。"%[item.title,item.count]
	confirm("删除名单",message,"确认删除",func():
		var issue:=library.delete_roster(item.title,item.version)
		roster_library()
		report(issue,"已删除名单"),true)

func import_result(result:Dictionary):
	if result.issue:
		report(result.issue)
		return
	people=result.people
	refresh_roster()
	notify("已导入 %d 人，请核对名单和名额"%people.size())

func choose(kind:String,index:=-1,entries:=[],excel:=false):
	if choosing:
		return
	var save:=kind in ["template","export","library_export"]
	var filename:="NOVA-名单模板.csv"
	if kind=="export":
		filename="NOVA-中奖明细-"+session.data.key.left(8)+".csv"
	var data:=PackedByteArray()
	var prompt:="选择文件"
	var filters:PackedStringArray
	match kind:
		"library_import":
			prompt="选择 Excel、CSV 或 NOVA JSON 名单"
			# Android providers may return a generic MIME type and no suffix.
			filters=PackedStringArray(["*.*;Excel、CSV 或 NOVA JSON;*/*"])
		"library_export":
			var result:=library.export_transfer(entries,excel)
			if result.issue:
				report(result.issue)
				return
			filename=result.filename
			data=result.bytes
			if excel:
				prompt="保存 Excel 名单"
				filters=PackedStringArray(["*.xlsx;Excel;application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"])
			else:
				prompt="保存 NOVA JSON 名单"
				filters=PackedStringArray(["*.json;NOVA 名单;application/json"])
		"template","export":
			prompt="下载名单模板" if kind=="template" else "导出中奖明细"
			filters=PackedStringArray(["*.csv;CSV;text/csv"])
		"logo": filters=PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp;图片;image/*"])
		"track": filters=PackedStringArray(["*.mp3,*.wav,*.ogg;音乐;audio/*"])
		_: return
	choosing=true
	var mode:=DisplayServer.FILE_DIALOG_MODE_SAVE_FILE if save else DisplayServer.FILE_DIALOG_MODE_OPEN_FILE
	# Android can detach the Vulkan surface while the last frame is still
	# being submitted. Stop presenting before handing off to DocumentsUI.
	RenderingServer.set_render_loop_enabled(false)
	var error:=DisplayServer.file_dialog_show(prompt,"",filename if save else "",
		false,mode,filters,_selected.bind(kind,index,data))
	if error!=OK:
		RenderingServer.set_render_loop_enabled(true)
		choosing=false
		report("无法打开系统文件选择器，请检查文件管理应用")

func _selected(ok:bool,paths:PackedStringArray,_filter:int,kind:String,index:int,data:PackedByteArray):
	RenderingServer.set_render_loop_enabled(true)
	choosing=false
	if not ok or paths.is_empty():
		return
	if kind=="library_export":
		var issue:=docs.write_document(paths[0],data)
		if not issue:
			roster_library()
		report(issue,"已导出名单，请妥善保管含人员信息的文件")
		return
	if kind in ["template","export"]:
		var issue:=docs.export_csv(paths[0],{} if kind=="template" else session.data,role_theme)
		report(issue,"名单模板已下载" if kind=="template" else "已导出中奖明细，请核对文件")
		return
	var result:=docs.read_document(paths[0],kind,editing_brand,music,index)
	if result.issue:
		report(result.issue)
		return
	match kind:
		"library_import": preview_rosters(result.bytes,paths[0])
		"logo": logo_view.texture=Brand.texture(editing_brand)
		"track": audio_settings()

func edit_brand():
	editing_brand=brand.duplicate(true)
	open_sheet("品牌设置","保存设置")
	var line:=row(fields)
	logo_view=icon(line,Brand.texture(editing_brand) if editing_brand.logo else MARK,64)
	button(line,"选择图标",choose.bind("logo"),"soft",true)
	button(line,"恢复默认",func():
		editing_brand.logo=PackedByteArray()
		logo_view.texture=MARK,"link")
	label(fields,"支持 PNG、JPG 和 WebP，最大 8 MB。",13,MUTED)
	var name_input:=entry(group(fields,"品牌名称"),brand.name,"品牌名称",16)
	var message_input:=entry(group(fields,"活动文案（选填）"),brand.message,"显示在舞台待机页",48)
	submit.pressed.connect(func():
		editing_brand.name=name_input.text.strip_edges()
		editing_brand.message=message_input.text.strip_edges()
		var issue:=Brand.validate(editing_brand)
		if issue:
			report(issue)
			return
		brand=editing_brand
		close_sheet())

func _tag_picker(counts:Dictionary,selected:Array,match_all:bool) -> OptionButton:
	if not counts and not selected:
		return null
	var heading:=row(fields)
	label(heading,"参与范围",15,GOLD)
	label(fields,"不选标签时所有人都可参与。每人只计一次。",13,MUTED,true)
	var line:=row(fields)
	var mode:=select(line,["满足任一标签","满足全部标签"],int(match_all))
	mode.name="TagMatch"
	mode.size_flags_stretch_ratio=1.6
	var count:=centered(line,"",14,MINT)
	count.name="MatchCount"
	var refresh:=func():
		var total:=Session.match_count(people,selected,mode.selected==1)
		count.text="%d 人可参与"%total
		count.add_theme_color_override("font_color",MINT if total else RED)
	mode.item_selected.connect(func(_index):refresh.call())
	var choices:=counts.keys()
	choices.sort()
	for tag in selected:
		if not counts.has(tag):
			choices.push_front(tag)
	var list:=column(fields,2)
	button(heading,"恢复所有人",func():
		selected.clear()
		for check in list.get_children():
			check.set_pressed_no_signal(false)
		refresh.call(),"link")
	for tag in choices:
		var title_:=Files.Tags.display(tag)
		var text:="%s  ·  %d 人"%[title_,counts[tag]] if counts.has(tag) else "已失效，请取消 · "+title_
		var check:=toggle(list,text,tag in selected)
		check.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		check.toggled.connect(func(enabled:bool):
			if enabled:
				selected.append(tag)
			else:
				selected.erase(tag)
			refresh.call())
	refresh.call()
	return mode

func edit_prize(index:int):
	draft_scroll=body.get_parent().scroll_vertical
	var adding:=index>=prizes.size()
	var item:Dictionary={"name":"","gift":"","tier":3,"quota":1,"batch":1} if adding else prizes[index]
	open_sheet("添加奖项" if adding else "编辑奖项","保存奖项")
	var prize_name:=entry(group(fields,"奖项名称"),item.name,"如 幸运奖",8)
	var gift:=entry(group(fields,"奖品（选填）"),item.gift,"填写奖品名称",24)
	var line:=row(fields)
	var quota:=entry(group(line,"总名额 · 0 停用"),str(item.quota),"0 至 1024",4,true)
	var batch:=select(group(line,"每轮人数"),["1 人","2 人","3 人","4 人"],item.batch-1)
	line=row(fields)
	var tier:=select(group(line,"揭晓特效"),Grades.RARITY,Grades.tier(item,index))
	var animation:=select(group(line,"抽奖动画"),["跟随默认"]+Motion.NAMES,item.get("motion",-1)+1)
	var repeat:=toggle(fields,"允许已中过其他奖项的人员参与",item.get("allow_repeat",false))
	var counts:=Session.tag_counts(people)
	var selected:Array=item.get("tags",[]).duplicate()
	var mode:=_tag_picker(counts,selected,item.get("match_all",false))
	if not adding and prizes.size()>1:
		button(fields,"移除此奖项",func():
			confirm("移除奖项","移除「%s」及当前设置？"%item.name,"确认移除",func():
				prizes.remove_at(index)
				edited=true
				draft(true),true),"danger")
	submit.pressed.connect(func():
		var value:=prize_name.text.strip_edges()
		if not value or not quota.text.is_valid_int() or quota.text.to_int()<0 or quota.text.to_int()>1024:
			report("请填写奖项名称，总名额为 0 至 1,024 的整数")
			return
		for i in prizes.size():
			if i!=index and prizes[i].name==value:
				report("奖项名称重复，请换一个名称")
				return
		for tag in selected:
			if not counts.has(tag):
				report("请取消已失效的标签并核对参与范围")
				return
		var spec:={"name":value,"gift":gift.text.strip_edges(),"quota":quota.text.to_int(),
			"batch":batch.selected+1,"tier":tier.selected,"motion":animation.selected-1,
			"allow_repeat":repeat.button_pressed,"tags":selected,"match_all":mode!=null and mode.selected==1}
		if adding:
			prizes.append(spec)
		else:
			prizes[index]=spec
		edited=true
		draft(true))

func ask_create():
	var issue:=Session.config_error(title.strip_edges(),people,prizes,motion,true,role_theme)
	if issue:
		report(issue)
		return
	var count:=0
	for p in prizes:
		count+=p.quota
	var hint:=Session.order_hint(people,prizes)
	confirm("创建正式活动","%s\n角色主题 · %s\n\n%d 人参与，共 %d 个名额。\n确认后名单和奖项将锁定，记录仅保存在本机。%s"%[
		title,Portraits.THEME_NAMES[role_theme],people.size(),count,"\n\n"+hint if hint else ""],"确认并进入舞台",begin.bind(false))

func begin(practice:bool):
	var roster:=Portraits.for_theme(Pool.new().people,role_theme) if practice and not people else people
	var next:=Session.new(store)
	var issue:=next.create(title.strip_edges(),roster,prizes,practice,brand,motion,role_theme)
	if issue:
		report(issue)
		return
	session=next
	play()

func play():
	close_sheet()
	orient(AppOrientation.LOCKED)
	clear(safe)
	route="stage"
	show=Show.new()
	show.setup(self,session,music,assets)
	safe.add_child(show)

func finish(issue:String):
	music.set_cue(Music.Cue.OFF)
	orient(AppOrientation.USER)
	show.queue_free()
	show=null
	if session.rehearsal:
		draft()
	elif issue:
		history()
	else:
		summary()
	report(issue)

func history():
	route="history"
	page("历史活动")
	button(head,"返回设置",draft,"link")
	var rows:=store.list_events()
	if not rows:
		label(box(body,18),"还没有正式活动。彩排不会写入历史记录。",16,MUTED,true)
	for item in rows:
		var block:=column(box(body))
		label(block,item.title,18,PEARL,true)
		label(block,item.issue if item.issue else item.updated,13,RED if item.issue else MUTED,true)
		var line:=row(block)
		if item.get("can_delete",false):
			button(line,"清理" if item.get("cleanup",false) else "删除",ask_delete.bind(item),"danger")
		if not item.issue:
			button(line,"载入活动",restore.bind(item.key),"soft",true)
	button(bar,"新建活动",new_draft,"main",true,17).custom_minimum_size.y=54

func ask_delete(item:Dictionary):
	confirm("删除活动","确认永久删除「%s」及其记录？删除后无法恢复。"%item.title,"确认删除",func():
		var issue:=store.delete_event(item.key,item.revision)
		if session and session.data.key==item.key:
			session=null
		history()
		report(issue,"已删除"),true)

func restore(key:String):
	var live:=Session.new(store)
	var issue:=live.restore(key)
	if issue:
		report(issue)
	else:
		session=live
		summary()

func new_draft():
	title=Brand.DEFAULT_TITLE
	brand=Brand.defaults()
	prizes=Session.defaults()
	people=[]
	role_theme=Portraits.NOVA
	motion=0
	edited=false
	session=null
	draft()

func duplicate_draft():
	title=session.data.title
	brand=session.data.brand.duplicate(true)
	people=session.data.people.duplicate(true)
	role_theme=session.data.role_theme
	prizes=session.data.prizes.duplicate(true)
	motion=session.data.default_motion
	edited=true
	draft()

func summary():
	route="summary"
	page("活动明细")
	button(head,"历史活动",history,"flat")
	button(head,"复用为新场",duplicate_draft,"link")
	var intro:=column(box(body,16))
	label(intro,session.data.title,21,GOLD,true)
	label(intro,"角色主题 · "+Portraits.THEME_NAMES[session.data.role_theme],14,MUTED)
	label(intro,"%d 人参与   ·   共 %d 个名额"%[session.data.people.size(),session.total()],14,MUTED)
	for i in session.data.prizes.size():
		var p:Dictionary=session.data.prizes[i]
		var line:=row(intro)
		label(line,p.name,15)
		var amount:=label(line,"%d / %d"%[session.counts[i],p.quota],15,MINT)
		amount.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		if p.get("tags",[]):
			label(intro,Files.Tags.scope_text(p),13,MUTED,true)
	if session.data.pending:
		label(body,"上轮已锁定。重播并确认后显示中奖人。",15,GOLD,true)
	var line:=section("中奖记录")
	button(line,"核对参与名单",roster_list.bind(session.data.people),"link")
	record_list(body,true)
	button(bar,"导出明细",ask_export,"soft",true,16).custom_minimum_size.y=54
	var resume:bool=session.can_draw_any() or session.data.pending
	var caption:="重播原结果" if session.data.pending else ("返回舞台" if resume else "已无可抽人选")
	var play_button:=button(bar,caption,play,"main",true,17)
	play_button.disabled=not resume
	play_button.size_flags_stretch_ratio=1.3

func ask_export():
	if session.data.pending:
		confirm("包含未揭晓结果","导出表将包含已锁定但尚未确认的中奖人。请妥善保管。","继续导出",func():
			close_sheet()
			choose("export"))
	else:
		choose("export")

func roster_list(roster:Array):
	open_sheet("参与名单 · %d 人"%roster.size())
	_search_list(fields,roster,range(roster.size()),false,false)

func record_list(parent:Node,allow_void:bool):
	var visible_records:=[]
	# Latest rounds first, with each group in its original reveal order.
	var records:Array=session.data.records
	var end:=records.size()
	while end>0:
		var start:=end-1
		while start>0 and records[start-1].round==records[end-1].round:
			start-=1
		if not session.data.pending or end<records.size():
			visible_records.append_array(range(start,end))
		end=start
	if not visible_records:
		label(parent,"暂无已确认的记录",15,MUTED)
	else:
		_search_list(parent,session.data.people,visible_records,true,allow_void)

func _search_list(parent:Node,roster:Array,indices:Array,records:bool,allow_void:bool):
	# Keep lists bounded, including a 1,024-person event or repeated prizes.
	var query:=entry(parent,"","搜索姓名、编号、标签"+("或奖项" if records else ""),128)
	var items:=column(parent,7)
	var matches:=[]
	var render:=func(offset:int):_list_page(items,roster,matches,offset,records,allow_void)
	var refresh:=func(value:String):
		matches.clear()
		var text:=value.strip_edges()
		for item in indices:
			var record:Dictionary=session.data.records[item] if records else {}
			var p:Dictionary=roster[record.id if records else item]
			var name_:String=session.data.prizes[record.rank].name if records else ""
			if not text or " ".join([p.title,p.code,Files.Tags.text(p.tags),name_]).findn(text)>=0:
				matches.append(item)
		render.call(0)
	query.text_changed.connect(refresh)
	refresh.call("")

func _list_page(items:VBoxContainer,roster:Array,values:Array,offset:int,records:bool,allow_void:bool):
	clear(items)
	if not values:
		label(items,"未找到匹配记录",14,MUTED)
		return
	const LIMIT:=16
	if values.size()>LIMIT:
		var line:=row(items)
		var turn:=func(start:int):_list_page(items,roster,values,start,records,allow_void)
		button(line,"上一页",turn.bind(offset-LIMIT),"soft",true).disabled=offset<=0
		centered(line,"%d / %d"%[1+offset/LIMIT,ceili(values.size()/float(LIMIT))],14,MUTED)
		button(line,"下一页",turn.bind(offset+LIMIT),"soft",true).disabled=offset+LIMIT>=values.size()
	for i in range(offset,mini(offset+LIMIT,values.size())):
		var item:int=values[i]
		var r:Dictionary=session.data.records[item] if records else {}
		var p:Dictionary=roster[r.id if records else item]
		var line:=row(box(items))
		var text:=column(line,3)
		grow(text)
		label(text,p.title,17,PEARL,true)
		label(text,p.code+"  ·  "+Files.Tags.text(p.tags),13,MUTED,true)
		if records:
			label(text,"第 %d 轮  ·  %s"%[r.round,session.data.prizes[r.rank].name],14,GOLD,true)
			if r.void_reason:
				label(text,"已作废 · "+r.void_reason,13,RED,true)
			elif allow_void and not session.data.pending:
				button(line,"作废",ask_void.bind(item),"danger")
		else:
			label(text,"角色编号 · %d"%(p.actor+1),13,MUTED)
			if route=="draft":
				button(line,"编辑",edit_person.bind(item),"soft")

func ask_void(index:int):
	var r:Dictionary=session.data.records[index]
	open_sheet("作废中奖记录","确认作废",Callable(),true)
	label(fields,"「%s」 · %s"%[session.data.prizes[r.rank].name,session.data.people[r.id].title],18,GOLD,true)
	label(fields,"将退回该档一个名额，保留原记录。此人本场不再参与抽奖。此操作无法撤销。",15,MUTED,true)
	var reason:=entry(fields,"","填写作废原因",80)
	submit.pressed.connect(func():
		var issue:=session.cancel_award(index,reason.text)
		if issue:
			report(issue)
		else:
			summary()
			notify("已作废，名额已退回"))

func audio_settings():
	open_sheet("音乐与音效")
	label(fields,"调整会立即生效并保存在本机。",14,MUTED)
	var settings:=music.settings
	for key in ["music","sfx"]:
		var channel:=str(key)
		var enabled:="enabled" if channel=="music" else "sfx_enabled"
		var group_:=column(box(fields))
		var check:=toggle(group_,"背景音乐" if channel=="music" else "舞台音效",settings[enabled])
		check.toggled.connect(func(on):_audio_change(enabled,on))
		var line:=row(group_,13)
		var volume:=HSlider.new()
		volume.value=settings[channel+"_volume"]
		volume.custom_minimum_size.y=46
		grow(volume)
		line.add_child(volume)
		var value:=centered(line,"%d%%"%volume.value,14,BLUE)
		value.size_flags_horizontal=Control.SIZE_FILL
		value.custom_minimum_size.x=50
		volume.value_changed.connect(func(amount):
			value.text="%d%%"%amount
			music.set_volume(channel,int(amount)))
		volume.drag_ended.connect(func(changed):
			if changed:
				_audio_change(channel+"_volume",int(volume.value)))
	label(fields,"更换配乐 · MP3 / OGG / WAV，每首最多 64 MB",13,MUTED,true)
	for i in 3:
		var line:=row(box(fields,9))
		var text:=column(line,2)
		grow(text)
		label(text,["待场","抽奖","中奖"][i],16)
		var song:String=music.settings.tracks[i]
		var caption:="自选音乐 · "+song.get_extension().to_upper() if song and song!="@default" else music.track_name(i,song)
		label(text,caption,13,MUTED)
		button(line,"更换",choose.bind("track",i),"flat")
	button(fields,"恢复默认音乐与音量",func():
		var issue:=music.save_settings(music.defaults())
		audio_settings()
		report(issue),"soft")

func _audio_change(key:String,value:Variant):
	var settings:=music.settings.duplicate(true)
	settings[key]=value
	report(music.save_settings(settings))

func about():
	open_sheet("关于 NOVA")
	label(fields,"NOVA  ·  星耀盛典",21,GOLD)
	label(fields,ProjectSettings.get_setting("application/config/build_label","开发版"),14,MUTED,true)
	label(fields,"名单和活动保存在本机。卸载应用或清除数据会删除记录。CSV 仅供核对，无法用于恢复。",15,PEARL,true)
	var licenses:={"应用许可":"LICENSE","素材声明":"ASSET_LICENSES","第三方声明":"THIRD_PARTY_NOTICES",
		"字体许可":"NotoSansSC-OFL","Godot 引擎":"GODOT_NOTICES"}
	for key in licenses:
		button(fields,key,license_text.bind(key,licenses[key]),"soft")

func license_text(heading:String,file:String):
	open_sheet(heading)
	var text:=FileAccess.get_file_as_string("res://legal/"+file+".txt")
	var content:=TextEdit.new()
	content.editable=false
	content.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	content.custom_minimum_size.y=maxf(240,screen.size.y-185)
	content.text=text
	fields.add_child(content)
