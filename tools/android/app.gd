extends "res://scripts/touch_ui.gd"

const Session=preload("res://scripts/event_session.gd")
const Store=preload("res://scripts/event_store.gd")
const Pool=preload("res://scripts/draw_pool.gd")
const Brand=preload("res://scripts/branding.gd")
const Grades=preload("res://scripts/grades.gd")
const Motion=preload("res://scripts/motion.gd")
const Music=preload("res://scripts/music_manager.gd")
const Quality=preload("res://scripts/quality.gd")
const Documents=preload("res://scripts/touch_files.gd")
const Show=preload("res://scripts/touch_stage.gd")
var assets:=preload("res://scripts/stage_assets.gd").new()
var music:=Music.new()
var quality:Quality
var store:=Store.new()
var docs:=Documents.new()
var session:Session
var show:Show
var route:="draft"
var choosing:=false
var title:=Brand.DEFAULT_TITLE
var brand:=Brand.defaults()
var people:=[]
var prizes:=Session.defaults()
var edited:=false
var motion:=0
var editing_brand:Dictionary
var draft_scroll:=0
var logo_view:TextureRect

func _ready():
	if not quality:
		quality=Quality.new()
	setup_ui()
	add_child(music)
	if store.list_events():
		history()
	else:
		draft()
	notify(music.library.issue)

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
			show.process_mode=Node.PROCESS_MODE_INHERIT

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
	button(line,"保存模板",choose.bind("template"),"link")
	var roster:=row(box(body,9))
	if people:
		button(roster,"%d 人 · 核对名单"%people.size(),roster_list.bind(people),"soft",true)
		button(roster,"重新导入",choose.bind("roster"),"flat")
	else:
		button(roster,"导入 Excel / CSV",choose.bind("roster"),"soft",true)
	button(roster,"粘贴名单",paste_sheet,"link")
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
		var note:=str(p.gift+" · " if p.gift else "")+("%d 个部门"%p.teams.size() if p.get("teams",[]) else "所有人")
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
	label(body,"活动保存在本机，请及时导出结果。" if people else "未导入名单时，可用 1,000 位虚拟员工彩排。",13,MUTED,true)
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
	open_sheet("粘贴名单","导入名单",func():import_result(Documents.paste(text.text)))
	label(fields,"每行填写一个姓名，自动分配工号。也可以粘贴含工号、姓名表头的 Excel 表格。",15,MUTED,true)
	text.custom_minimum_size.y=235
	text.placeholder_text="林雨桐\n何沐阳\n叶星辰"
	text.add_theme_font_size_override("font_size",16)
	text.add_theme_stylebox_override("normal",style(FIELD,EDGE,12,12))
	text.add_theme_stylebox_override("focus",style(FIELD,GOLD,12,12))
	fields.add_child(text)
	button(fields,"从剪贴板粘贴",func():text.text=DisplayServer.clipboard_get(),"soft")

func import_result(result:Dictionary):
	if result.issue:
		notify(result.issue)
		return
	people=result.people
	if not edited:
		prizes=Session.defaults(people.size())
	draft()
	notify("已导入 %d 人，请核对名单和名额"%people.size())

func choose(kind:String,index:=-1):
	if choosing:
		return
	var save:=kind in ["template","export"]
	var filename:="NOVA-名单模板.csv"
	if kind=="export":
		filename="NOVA-中奖明细-"+session.data.key.left(8)+".csv"
	var filters:PackedStringArray
	match kind:
		"template","export": filters=PackedStringArray(["*.csv;CSV;text/csv"])
		"logo": filters=PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp;图片;image/*"])
		"track": filters=PackedStringArray(["*.mp3,*.wav,*.ogg;音乐;audio/*"])
		_: filters=PackedStringArray(["*.*;名单;*/*"])
	choosing=true
	var mode:=DisplayServer.FILE_DIALOG_MODE_SAVE_FILE if save else DisplayServer.FILE_DIALOG_MODE_OPEN_FILE
	# Android can detach the Vulkan surface while the last frame is still
	# being submitted. Stop presenting before handing off to DocumentsUI.
	RenderingServer.set_render_loop_enabled(false)
	var error:=DisplayServer.file_dialog_show("保存 CSV" if save else "选择文件","",filename if save else "",
		false,mode,filters,_selected.bind(kind,index))
	if error!=OK:
		RenderingServer.set_render_loop_enabled(true)
		choosing=false
		notify("无法打开系统文件选择器，请检查文件管理应用")

func _selected(ok:bool,paths:PackedStringArray,_filter:int,kind:String,index:int):
	RenderingServer.set_render_loop_enabled(true)
	choosing=false
	if not ok or paths.is_empty():
		return
	if kind in ["template","export"]:
		var issue:=docs.export_csv(paths[0],{} if kind=="template" else session.data)
		notify(issue if issue else "已保存 CSV，请核对文件")
		return
	var result:=docs.read_document(paths[0],kind,editing_brand,music,index)
	if result.issue:
		notify(result.issue)
		return
	match kind:
		"roster": import_result(result)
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
			notify(issue)
			return
		brand=editing_brand
		close_sheet())

func edit_prize(index:int):
	draft_scroll=body.get_parent().scroll_vertical
	var adding:=index>=prizes.size()
	var item:Dictionary={"name":"","gift":"","tier":3,"quota":1,"batch":1} if adding else prizes[index]
	var choices:={}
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
	if people:
		label(fields,"可选部门 · 不勾选即所有人",14,GOLD)
		var departments:=Session.departments(people)
		for team in departments:
			var text:="%s  ·  %d 人"%[team if team else "未填部门",departments[team]]
			choices[team]=toggle(fields,text,team in item.get("teams",[]))
	if not adding and prizes.size()>1:
		button(fields,"移除此奖项",func():
			confirm("移除奖项","移除「%s」及当前设置？"%item.name,"确认移除",func():
				prizes.remove_at(index)
				edited=true
				draft(true),true),"danger")
	submit.pressed.connect(func():
		var value:=prize_name.text.strip_edges()
		if not value or not quota.text.is_valid_int() or quota.text.to_int()<0 or quota.text.to_int()>1024:
			notify("请填写奖项名称，总名额为 0 至 1,024 的整数")
			return
		for i in prizes.size():
			if i!=index and prizes[i].name==value:
				notify("奖项名称重复，请换一个名称")
				return
		var teams:=[]
		for team in choices:
			if choices[team].button_pressed:
				teams.append(team)
		var spec:={"name":value,"gift":gift.text.strip_edges(),"quota":quota.text.to_int(),
			"batch":batch.selected+1,"tier":tier.selected,"motion":animation.selected-1,
			"allow_repeat":repeat.button_pressed,"teams":teams}
		if adding:
			prizes.append(spec)
		else:
			prizes[index]=spec
		edited=true
		draft(true))

func ask_create():
	var issue:=Session.config_error(title.strip_edges(),people,prizes,motion)
	if issue:
		notify(issue)
		return
	var count:=0
	for p in prizes:
		count+=p.quota
	var hint:=Session.order_hint(people,prizes)
	confirm("创建正式活动","%s\n\n%d 人参与，共 %d 个名额。\n确认后名单和奖项将锁定，记录仅保存在本机。%s"%[
		title,people.size(),count,"\n\n"+hint if hint else ""],"确认并进入舞台",begin.bind(false))

func begin(practice:bool):
	var roster:Array=Pool.new().people if practice and not people else people
	var next:=Session.new(store)
	var issue:=next.create(title.strip_edges(),roster,prizes,practice,brand,motion)
	if issue:
		notify(issue)
		return
	session=next
	play()

func play():
	close_sheet()
	clear(safe)
	route="stage"
	show=Show.new()
	show.setup(self,session,music,assets)
	safe.add_child(show)

func finish(issue:String):
	music.set_cue(Music.Cue.OFF)
	show.queue_free()
	show=null
	if session.rehearsal:
		draft()
	elif issue:
		history()
	else:
		summary()
	notify(issue)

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
		notify(issue if issue else "已删除"),true)

func restore(key:String):
	var live:=Session.new(store)
	var issue:=live.restore(key)
	if issue:
		notify(issue)
	else:
		session=live
		summary()

func new_draft():
	title=Brand.DEFAULT_TITLE
	brand=Brand.defaults()
	prizes=Session.defaults()
	people=[]
	motion=0
	edited=false
	session=null
	draft()

func duplicate_draft():
	title=session.data.title
	brand=session.data.brand.duplicate(true)
	people=session.data.people.duplicate(true)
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
	label(intro,"%d 人参与   ·   共 %d 个名额"%[session.data.people.size(),session.total()],14,MUTED)
	for i in session.data.prizes.size():
		var p:Dictionary=session.data.prizes[i]
		var line:=row(intro)
		label(line,p.name,15)
		var amount:=label(line,"%d / %d"%[session.counts[i],p.quota],15,MINT)
		amount.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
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
	_search_list(fields,roster,false,false)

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
		_search_list(parent,visible_records,true,allow_void)

func _search_list(parent:Node,values:Array,records:bool,allow_void:bool):
	# Keep lists bounded, including a 1,024-person event or repeated prizes.
	var query:=entry(parent,"","搜索姓名、工号、部门"+("或奖项" if records else ""),128)
	var items:=column(parent,7)
	var matches:=[]
	var render:=func(offset:int):_list_page(items,matches,offset,records,allow_void)
	var refresh:=func(value:String):
		matches.clear()
		var text:=value.strip_edges()
		for item in values:
			var record:Dictionary=session.data.records[item] if records else {}
			var p:Dictionary=session.data.people[record.id] if records else item
			var name_:String=session.data.prizes[record.rank].name if records else ""
			if not text or " ".join([p.title,p.code,p.team,name_]).findn(text)>=0:
				matches.append(item)
		render.call(0)
	query.text_changed.connect(refresh)
	refresh.call("")

func _list_page(items:VBoxContainer,values:Array,offset:int,records:bool,allow_void:bool):
	clear(items)
	if not values:
		label(items,"未找到匹配记录",14,MUTED)
		return
	const LIMIT:=16
	if values.size()>LIMIT:
		var line:=row(items)
		var turn:=func(start:int):_list_page(items,values,start,records,allow_void)
		button(line,"上一页",turn.bind(offset-LIMIT),"soft",true).disabled=offset<=0
		centered(line,"%d / %d"%[1+offset/LIMIT,ceili(values.size()/float(LIMIT))],14,MUTED)
		button(line,"下一页",turn.bind(offset+LIMIT),"soft",true).disabled=offset+LIMIT>=values.size()
	for i in range(offset,mini(offset+LIMIT,values.size())):
		var item:Variant=values[i]
		var r:Dictionary=session.data.records[item] if records else {}
		var p:Dictionary=session.data.people[r.id] if records else item
		var line:=row(box(items))
		var text:=column(line,3)
		grow(text)
		label(text,p.title,17,PEARL,true)
		label(text,p.code+"  ·  "+(p.team if p.team else "未填部门"),13,MUTED,true)
		if records:
			label(text,"第 %d 轮  ·  %s"%[r.round,session.data.prizes[r.rank].name],14,GOLD,true)
			if r.void_reason:
				label(text,"已作废 · "+r.void_reason,13,RED,true)
			elif allow_void and not session.data.pending:
				button(line,"作废",ask_void.bind(item),"danger")

func ask_void(index:int):
	var r:Dictionary=session.data.records[index]
	open_sheet("作废中奖记录","确认作废",Callable(),true)
	label(fields,"「%s」 · %s"%[session.data.prizes[r.rank].name,session.data.people[r.id].title],18,GOLD,true)
	label(fields,"将退回该档一个名额，保留原记录。该工号本场不再参与抽奖。此操作无法撤销。",15,MUTED,true)
	var reason:=entry(fields,"","填写作废原因",80)
	submit.pressed.connect(func():
		var issue:=session.cancel_award(index,reason.text)
		if issue:
			notify(issue)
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
		notify(issue),"soft")

func _audio_change(key:String,value:Variant):
	var settings:=music.settings.duplicate(true)
	settings[key]=value
	notify(music.save_settings(settings))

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
