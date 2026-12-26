extends "res://scripts/desk_style.gd"

const Files=preload("res://scripts/event_files.gd")
const Store=preload("res://scripts/event_store.gd")
const Session=preload("res://scripts/event_session.gd")
const Pool=preload("res://scripts/draw_pool.gd")
signal launch(session:Session)
signal outputs_requested
var output_button:Button
var store:=Store.new()
var current:Session
var source:=""
var people:=[]
var prizes:=Session.defaults()
var event_title:="星耀盛典"
var page:="draft"
var tab:="records"
var number:=0
var filter_text:=""
var filebox:FileDialog
var file_shade:ColorRect
var modal:Control
var table:Control
var tally:Label
var history:=[]
var import_issue:=""
var roster_dir:=""
var busy:=false
var changed_prizes:=false
var changed_amounts:=false
var form:=[]
var title_input:LineEdit

func _ready():
	init_style()
	get_window().files_dropped.connect(_files_dropped)
	history=store.list_events()
	if history.is_empty():
		draft()
	else:
		events()

func _input(event):
	if not is_visible_in_tree() or busy or filebox:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ESCAPE:
			if modal:
				close_modal()
			elif get_viewport().gui_get_focus_owner() is LineEdit:
				get_viewport().gui_release_focus()
			elif page=="events":
				back()
			elif DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN:
				screen_mode()
		elif event.keycode==KEY_F11:
			screen_mode()
	if event is InputEventMouseButton and event.pressed and not modal:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:
			turn(-1)
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:
			turn(1)

func _files_dropped(paths:PackedStringArray):
	if not is_visible_in_tree() or modal or filebox or busy:
		return
	if page!="draft":
		notify("请先新建活动，再拖入员工名单")
	elif paths.size()!=1:
		notify("每次请拖入一份名单")
	else:
		import_roster(paths[0])

func base(mode:String):
	page=mode
	number=0
	filter_text=""
	form.clear()
	host=content
	clear(content)
	toast.hide()
	table=null
	ornament(137,76,logo)
	caption("N O V A",194,43,204,64,40,GOLD,true)
	caption("活动控制台",430,47,263,57,34,WHITE,true)
	slab(392,57,1,36,Color("566384"),Color.TRANSPARENT,0)
	output_button=action("投影与遥控",998,45,345,59,outputs_requested.emit,"gold",22)
	if page!="events":
		action("历史活动",1360,45,178,59,events)
		action("新建活动",1554,45,160,59,new_activity,"gold")
	else:
		action("返回",1554,45,160,59,back)
	action("全屏",1730,45,99,59,screen_mode)
	stroke(95,131,1734)

func back():
	if current:
		summary()
	else:
		draft()

func new_activity():
	if page=="draft" and (people or changed_prizes or event_title!="星耀盛典"):
		confirm("新建活动","当前未保存的设置将被清空，已存档的活动不受影响。","新建活动",new_draft)
	else:
		new_draft()

func new_draft():
	reset_draft()
	draft()

func reset_draft():
	current=null
	source=""
	import_issue=""
	people=[]
	prizes=Session.defaults()
	changed_prizes=false
	changed_amounts=false
	event_title="星耀盛典"

func duplicate_event():
	people=current.data.people.duplicate(true)
	prizes=current.data.prizes.duplicate(true)
	event_title=current.data.title.left(27)+" · 新场"
	source="复用已存档名单"
	changed_prizes=true
	changed_amounts=true
	import_issue=""
	current=null
	draft()

func draft():
	base("draft")
	caption("活动名称",99,163,164,64,28,WHITE,true)
	title_input=field(event_title,"输入年会或活动名称",255,159,780,70,32)
	title_input.text_changed.connect(func(value):event_title=value)
	slab(1325,184,12,12,MINT,Color.TRANSPARENT,6)
	caption("本机离线    /    同奖不重复    /    正式开奖自动保存",1351,163,490,54,21,SUB)
	slab(94,267,685,555)
	slab(808,267,1021,555)
	caption("参与名单",133,291,180,59,30,WHITE,true)
	if people:
		caption("%d 人"%people.size(),286,295,100,54,21,MINT)
		action("重新导入",435,297,145,48,choose_file.bind("import"),"ghost",21)
	action("下载模板",590,297,151,48,choose_file.bind("template"),"text",21)
	stroke(132,368,608)
	if not people:
		ornament(433,514,deck)
		caption("拖入 Excel 或 CSV 名单",125,644,623,48,29,WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)
		caption("首行包含工号和姓名   ·   最多 1,024 人",120,694,634,36,21,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
		action("选择名单文件",313,744,249,54,choose_file.bind("import"),"gold",23)
	else:
		caption(source.get_file(),133,378,575,38,20,DIM)
		search(133,427,608)
		table=Control.new()
		place(table,132,483,610,324)
		render_table()
	caption("奖项设置",849,291,220,59,30,WHITE,true)
	caption("名额填 0 可停用该档",1408,297,380,48,21,SUB,false,HORIZONTAL_ALIGNMENT_RIGHT)
	stroke(847,368,943)
	for item in [["特效",849,94],["奖项名称",950,191],["奖品（选填）",1158,197],["名额",1399,70],["每轮人数",1480,102]]:
		caption(item[0],item[1],385,item[2],48,21,SUB)
	caption("允许已中奖人员参与",1584,385,210,48,21,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
	for i in 4:
		var y:=437+84*i
		var spec:Dictionary=prizes[i]
		mark(i,848,y+9)
		var inputs:=[
			field(str(spec.name),"奖项",946,y,194,62,8),
			field(str(spec.gift),"奖品名称",1154,y,209,62,24),
			field(str(spec.quota),"0",1377,y,88,62,4,true),
			field(str(spec.batch),"1–4",1479,y,88,62,2,true),
			repeat_switch(i,y,spec.get("allow_repeat",false))]
		inputs[0].add_theme_font_size_override("font_size",20)
		form.append(inputs)
		for j in 4:
			inputs[j].text_changed.connect(edit_spec.bind(i,j))
	caption("每轮 1 至 4 人。开启后，其他奖项的中奖者也能参与本档，同一奖项每人限中一次。",849,765,950,37,20,DIM)
	slab(94,859,1735,128,Color("101932f5"))
	tally=caption("",135,877,940,53,27,WHITE,true)
	caption("彩排不保存结果。未导入名单时，彩排使用 1,000 位虚拟员工。",135,929,990,36,20,SUB)
	action("进入彩排",1268,887,211,70,request_start.bind(true),"ghost",25)
	action("创建正式活动",1498,887,292,70,request_start.bind(false),"primary",26)
	refresh_count()

func repeat_switch(rank:int,y:int,enabled:bool) -> Button:
	var button:=Button.new()
	button.toggle_mode=true
	button.button_pressed=enabled
	button.text="已开启" if enabled else "已关闭"
	button.tooltip_text="允许已中奖人员参与本档，同一工号在本档最多中一次"
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",21)
	button.add_theme_color_override("font_color",SUB)
	button.add_theme_stylebox_override("normal",style(FIELD,EDGE,27))
	button.add_theme_stylebox_override("hover",style(PANEL,DIM,27))
	button.add_theme_stylebox_override("focus",style(Color.TRANSPARENT,GOLD,27))
	for state in ["pressed","hover_pressed"]:
		button.add_theme_stylebox_override(state,style(Color("14393e"),MINT,27))
		button.add_theme_color_override("font_"+state+"_color",MINT)
	button.toggled.connect(func(on:bool):
		button.text="已开启" if on else "已关闭"
		prizes[rank].allow_repeat=on
		changed_prizes=true
		refresh_count())
	place(button,1615,y+4,148,54)
	return button

func edit_spec(value:String,i:int,j:int):
	var attr:String=["name","gift","quota","batch"][j]
	if j<2:
		prizes[i][attr]=value.strip_edges()
	else:
		prizes[i][attr]=value.to_int() if value.is_valid_int() and value.find("-")==-1 else -1
		changed_amounts=true
	changed_prizes=true
	refresh_count()

func refresh_count():
	var total:=0
	for spec in prizes:
		if spec.quota<0 or spec.quota>1024 or spec.batch<1 or spec.batch>4:
			tally.text="名额请填 0 至 1024，每轮人数请填 1 至 4"
			tally.add_theme_color_override("font_color",RED)
			return
		total+=spec.quota
	var issue:=Session.quota_error(people.size(),prizes) if people else ""
	tally.text="名单 %d 人    /    共 %d 个中奖名额"%[people.size(),total]
	if issue:
		tally.text=issue
	if import_issue:
		tally.text="导入未成功，请重新选择名单"
	tally.add_theme_color_override("font_color",RED if issue or import_issue else GOLD)

func import_roster(path:String):
	var result:=Files.read_roster(path)
	import_issue=result.issue
	if import_issue:
		refresh_count()
		notify(import_issue)
		return
	people=result.people
	source=path.get_file()
	roster_dir=ProjectSettings.globalize_path(path).get_base_dir()
	# Keep customized titles and gifts when adapting untouched quotas to a small roster.
	if not changed_amounts:
		var adapted:=Session.defaults(people.size())
		for i in 4:
			prizes[i].quota=adapted[i].quota
			prizes[i].batch=adapted[i].batch
	draft()
	notify("导入成功，共 %d 人。请核对工号、姓名和奖项设置。"%people.size(),true)

func choose_file(task:String):
	if filebox or busy or modal:
		return
	var dialog:=FileDialog.new()
	filebox=dialog
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	# Keep the chooser on the projection surface even after a focus switch.
	dialog.use_native_dialog=false
	dialog.exclusive=true
	dialog.transient=true
	dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE if task=="import" else FileDialog.FILE_MODE_SAVE_FILE
	dialog.title={"import":"选择参与名单","template":"保存名单模板","export":"导出中奖明细"}[task]
	dialog.current_dir=OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)
	if task=="import":
		var package_dir:=OS.get_executable_path().get_base_dir()
		if roster_dir and DirAccess.dir_exists_absolute(roster_dir):
			dialog.current_dir=roster_dir
		elif FileAccess.file_exists(package_dir.path_join("employees.example.csv")):
			dialog.current_dir=package_dir
		dialog.add_filter("*.xlsx,*.csv","员工名单")
	else:
		dialog.add_filter("*.csv","CSV UTF-8")
		dialog.current_file="NOVA-名单模板.csv" if task=="template" else "NOVA-中奖明细-"+current.data.key.left(8)+".csv"
	file_shade=ColorRect.new()
	file_shade.color=Color(.013,.023,.066,.83)
	file_shade.size=size
	add_child(file_shade)
	style_picker(dialog,roster_dir,OS.get_executable_path().get_base_dir())
	add_child(dialog)
	dialog.file_selected.connect(selected_file.bind(task))
	dialog.canceled.connect(close_file)
	dialog.popup_centered(Vector2i(1200,735))
	dialog.get_ok_button().text="导入名单" if task=="import" else "保存"
	dialog.get_cancel_button().text="取消"

func close_file():
	if filebox:
		filebox.queue_free()
		filebox=null
		file_shade.queue_free()
		file_shade=null

func selected_file(path:String,task:String):
	close_file()
	if task=="import":
		import_roster(path)
		return
	if path.get_extension().is_empty():
		path+=".csv"
	if FileAccess.file_exists(path):
		confirm("覆盖已有文件",path.get_file()+" 已存在，确认用新内容替换？","确认覆盖",save_csv.bind(path,task))
	else:
		save_csv(path,task)

func save_csv(path:String,task:String):
	var issue:=""
	if task=="template":
		issue=Files.write_template(path)
	else:
		issue=refresh_current()
		if not issue:
			issue=Files.write_results(path,current.data)
	notify(issue if issue else "已保存到 "+path,issue.is_empty())

func request_start(practice:bool):
	if busy or modal:
		return
	if import_issue:
		notify(import_issue)
		return
	var roster:Array=Pool.new().people if people.is_empty() and practice else people
	var issue:=Session.config_error(event_title.strip_edges(),roster,prizes)
	if issue:
		notify(issue)
		return
	if practice:
		start_event(true,roster)
	else:
		var total:=0
		for spec in prizes:
			total+=spec.quota
		var msg:="「%s」  ·  %d 人  ·  %d 个名额\n名单和奖项将锁定，结果自动保存在本机。"%[event_title.strip_edges(),roster.size(),total]
		if source.to_lower().contains("example") or source.contains("模板") or (roster.size()==4 and roster[0].code=="0012" and roster[0].title=="苏知远"):
			msg+="\n检测到示例模板，请确认已替换为真实员工。"
		confirm("确认创建正式活动",msg,"创建并进入",start_event.bind(false,roster))

func start_event(practice:bool,roster:Array):
	var live:=Session.new(store)
	var issue:=live.create(event_title.strip_edges(),roster,prizes,practice)
	if issue:
		notify(issue)
		return
	if not practice:
		current=live
	launch_now(live)

func launch_now(live:Session):
	if busy:
		return
	busy=true
	launch.emit(live)

func resume_event():
	var issue:=refresh_current()
	if issue:
		notify(issue)
		return
	launch_now(current)

func refresh_current() -> String:
	var result:=store.load_event(current.data.key)
	if result.issue:
		return result.issue
	if current.data.revision!=result.event.revision:
		return "活动已在其他窗口更新，请从历史活动重新载入"
	return ""

func after_stage(message:String):
	busy=false
	if current:
		summary()
	else:
		draft()
	if message:
		notify(message)

func close_modal():
	if modal:
		remove_child(modal)
		modal.queue_free()
		modal=null
		content.process_mode=Node.PROCESS_MODE_INHERIT
		host=content

func confirm(heading:String,body:String,accept:String,callback:Callable,reason:=false):
	if modal:
		return
	toast.hide()
	var shade:=ColorRect.new()
	shade.size=size
	shade.color=Color(.013,.023,.066,.83)
	add_child(shade)
	modal=shade
	host=shade
	content.process_mode=Node.PROCESS_MODE_DISABLED
	if get_viewport().gui_get_focus_owner():
		get_viewport().gui_release_focus()
	slab(532,314,856,452,Color("151f39"),Color("655a49"),25)
	caption(heading,595,354,735,72,35,GOLD,true)
	var words:=caption(body,595,439,728,130,24,WHITE)
	words.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	words.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	var edit:LineEdit
	if reason:
		edit=field("","作废原因（必填）",595,550,728,58,80)
		edit.grab_focus()
	action("取消",844,660,190,62,close_modal)
	action(accept,1054,660,269,62,proceed.bind(callback,edit),"primary")
	host=content

func proceed(cb:Callable,edit:LineEdit):
	if not modal:
		return
	if edit:
		var why:=edit.text.strip_edges()
		if not why:
			edit.placeholder_text="请先填写作废原因"
			edit.grab_focus()
			return
		close_modal()
		cb.call(why)
	else:
		close_modal()
		cb.call()

func events(index:=0):
	history=store.list_events()
	base("events")
	number=index
	caption("历史活动",98,156,313,79,39,WHITE,true)
	caption("按最近保存排序   ·   存档只保存在这台电脑",354,175,750,55,22,SUB)
	action("打开存档目录",1580,163,246,62,open_folder)
	slab(94,267,1735,661)
	table=Control.new()
	place(table,133,298,1657,595)
	render_table()
	caption("重新载入已锁定的轮次会展示原结果，不会再次抽取。",104,950,1440,56,22,SUB)

func open_folder():
	var path:=store.folder()
	if DirAccess.make_dir_recursive_absolute(path)!=OK or OS.shell_open(path)!=OK:
		notify("无法打开存档目录")

func load_activity(key:String):
	var live:=Session.new(store)
	var issue:=live.restore(key)
	if issue:
		notify(issue)
		return
	current=live
	summary()

func ask_delete_activity(record:Dictionary):
	var heading:="删除历史活动  ·  存档编号 %s"%record.key.left(8)
	var body:="「%s」\n将永久删除本场的名单、奖项和全部中奖记录，无法撤销。"%record.title
	confirm(heading,body,"确认删除",delete_activity.bind(record.key,record.revision))

func delete_activity(key:String,revision:int):
	var issue:=store.delete_event(key,revision)
	if not issue and current and current.data.key==key:
		reset_draft()
	events(number)
	notify(issue if issue else "已删除该活动的本机存档",issue.is_empty())

func summary():
	base("summary")
	var data:=current.data
	tab="records"
	caption(data.title,98,150,1010,70,36,WHITE,true)
	var status:String="正式活动   ·   已保存 "+data.updated+"   ·   "+data.key.left(8)
	caption(status,100,215,910,38,20,MINT)
	action("复用为新场",1314,168,225,65,duplicate_event)
	action("导出中奖明细",1556,168,272,65,export_results,"gold")
	for i in 4:
		var x:=94+i*438
		var spec:Dictionary=data.prizes[i]
		var tone:=Color(Grades.METALS[i])
		slab(x,278,420,128)
		mark(i,x+26,300)
		caption(spec.name,x+119,295,160,54,19 if spec.name.length()>6 else 23,WHITE,true)
		caption("%d / %d"%[current.counts[i],spec.quota],x+284,297,112,48,21,tone,true,HORIZONTAL_ALIGNMENT_RIGHT)
		var repeat:bool=spec.quota>0 and spec.get("allow_repeat",false)
		caption(spec.gift if spec.gift else ("每轮 %d 人"%spec.batch if spec.quota else "本档停用"),x+28,352,216 if repeat else 361,41,20,SUB)
		if repeat:
			caption("允许跨奖项中奖",x+246,352,148,41,18,MINT,false,HORIZONTAL_ALIGNMENT_RIGHT)
		_progress(i,x+26,398)
	slab(94,434,1735,404)
	action("中奖明细",132,457,171,51,select_tab.bind("records"),"ghost",22).name="Results"
	action("参与名单",315,457,171,51,select_tab.bind("people"),"ghost",22).name="Roster"
	search(1275,456,509)
	table=Control.new()
	place(table,133,523,1656,309)
	slab(94,859,1735,128)
	var msg:="已抽 %d / %d 个名额     ·     %s候选 %d 人"%[current.pool.records.size(),current.total(),data.prizes[current.pool.prize].name,current.pool.remaining.size()]
	var tip:="同一奖项每人限中一次。作废会退回名额并保留原记录，该工号不再参与。"
	var button:="继续抽奖"
	if data.pending:
		button="重播已锁定轮次"
		tip="已隐藏待揭晓的 %d 人。返回舞台重播原结果，点击下一轮或按 F2 完成确认。"%current.current.size()
	elif current.pool.records.size()==current.total():
		button="查看舞台"
		tip="所有名额已抽完，可导出中奖明细。"
	elif not current.can_draw_any():
		button="查看舞台"
		tip="已没有可抽人员，作废的工号不会回到奖池。"
	caption(msg,135,877,1160,53,27,GOLD,true)
	caption(tip,135,929,1180,36,20,SUB)
	action(button,1452,887,338,70,resume_event,"primary",25)
	select_tab("records")

func export_results():
	if current.data.pending:
		confirm("存在待揭晓的轮次","导出的文件会包含尚未揭晓的中奖人。请避免在投影屏幕上打开明细。","继续导出",choose_file.bind("export"))
	else:
		choose_file("export")

func _progress(i:int,x:float,y:float):
	var quota:int=current.data.prizes[i].quota
	stroke(x,y,366)
	if current.counts[i]>0:
		stroke(x,y,366.*current.counts[i]/quota,Color(Grades.METALS[i]))

func select_tab(name_:String):
	tab=name_
	number=0
	for key in ["Roster","Results"]:
		var b:=content.get_node(key) as Button
		var active:bool=(key=="Roster")==(name_=="people")
		b.add_theme_color_override("font_color",GOLD if active else SUB)
		b.add_theme_stylebox_override("normal",style(Color("2a2934"),Color("8b734f"),11) if active else style(Color.TRANSPARENT,Color.TRANSPARENT,11))
	render_table()

func ask_void(idx:int):
	var r:Dictionary=current.data.records[idx]
	var p:Dictionary=current.data.people[r.id]
	confirm("作废中奖记录","第 %d 轮   ·   %s   ·   %s   /   %s\n保留原记录并退回名额。该员工不再参与本场抽奖。"%[r.round,current.data.prizes[r.rank].name,p.title,p.code],"确认作废",void_record.bind(idx),true)

func void_record(reason:String,idx:int):
	var issue:=current.cancel_award(idx,reason)
	if not issue:
		summary()
		var rank:int=current.data.records[idx].rank
		notify("已作废，该奖项已无人可补抽" if current.pool.candidates_by_rank[rank].is_empty() else "已记录作废原因，返回舞台可补抽该奖项",true)
	else:
		notify(issue)

func search(x:float,y:float,w:float):
	var box:=field("","搜索姓名、工号、部门",x,y,w,50,128)
	box.text_changed.connect(filter)

func filter(text:String):
	filter_text=text.strip_edges().to_lower()
	number=0
	render_table()

func turn(step:int):
	if table:
		number+=step
		render_table()

func render_table():
	clear(table)
	host=table
	var draft_page:=page=="draft"
	var archive:=page=="events"
	var listing:=not draft_page and tab=="records"
	var rows:=[]
	if archive:
		rows=history
	else:
		var roster:Array=people if draft_page else current.data.people
		var list:Array=current.data.records if listing else roster
		for k in list.size():
			var idx:int=list.size()-1-k if listing else k
			# Exclude unrevealed winners before matching, even when searching by ID.
			if listing and current.data.pending and list[idx].round==list[-1].round:
				continue
			var p:Dictionary=roster[list[idx].id] if listing else roster[idx]
			var label:String=(p.title+" "+p.code+" "+p.team).to_lower()
			if listing:
				label+=" "+current.data.prizes[list[idx].rank].name.to_lower()
			if filter_text and not label.contains(filter_text):
				continue
			rows.append([idx,p])
	var per:=6 if archive else 4
	var pages:=maxi(1,ceili(rows.size()/float(per)))
	number=clampi(number,0,pages-1)
	var width:=table.size.x
	var bottom:=table.size.y-54.
	var start:=number*per
	var cols:=[]
	if draft_page:
		cols=[["工号",0],["姓名",145],["部门",311],["角色",509]]
	elif archive:
		cols=[["活动名称",0],["保存时间",731],["存档编号",1144]]
	elif listing:
		cols=[["轮次",0],["姓名",110],["工号",326],["部门",584],["奖项",860],["开奖时间",1122],["状态",1406]]
	else:
		cols=[["序号",0],["工号",172],["姓名",518],["部门",888],["角色",1411]]
	for col in cols:
		caption(col[0],col[1],0.,213,39,20,DIM)
	stroke(0,43,width)
	if not rows:
		var empty:="未找到匹配的人员" if filter_text else ("还没有已存档的活动" if archive else "还没有中奖记录")
		if listing and not archive and current.data.pending and not filter_text:
			empty="本轮已锁定，重播确认后显示明细"
		caption(empty,0,76,width,bottom-106,25,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
	for i in mini(per,rows.size()-start):
		var y:=49.+i*(77. if archive else 49.)
		if archive:
			var record:Dictionary=rows[start+i]
			caption(record.title,0,y,677,58,27,WHITE,true)
			if record.issue:
				caption(record.issue,731,y,782,61,21,RED)
			else:
				caption(record.updated,731,y,359,60,23,SUB)
				caption(record.key.left(8),1144,y,180,60,23,DIM)
				action("载入活动",1344,y+3,175,54,load_activity.bind(record.key),"gold",22)
			if record.get("can_delete",false):
				action("删除",1540,y+3,112,54,ask_delete_activity.bind(record),"red",22)
			stroke(0,y+67,width)
		else:
			var idx:int=rows[start+i][0]
			var p:Dictionary=rows[start+i][1]
			var v:="%02d  %s"%[p.actor+1,p.sex]
			if draft_page:
				for cell in [[p.code,0,128],[p.title,145,153],[p.team,311,180],[v,509,96]]:
					caption(cell[0],cell[1],y,cell[2],44,21,WHITE)
			elif listing:
				var r:Dictionary=current.data.records[idx]
				var active:bool=not r.void_reason
				var ink:=WHITE if active else DIM
				caption(str(r.round),0,y,100,44,22,DIM)
				caption(p.title,110,y,200,44,23,ink,true)
				caption(p.code,326,y,243,44,22,ink)
				caption(p.team,584,y,257,44,22,ink)
				caption(current.data.prizes[r.rank].name,860,y,245,44,22,Color(Grades.METALS[r.rank]))
				caption(r.at,1122,y,265,44,21,SUB)
				caption("有效" if active else "作废",1406,y,90,44,21,MINT if active else RED)
				if active and not current.data.pending:
					action("作废",1508,y,142,42,ask_void.bind(idx),"red",20)
				if not active:
					caption(r.void_reason,1508,y,137,44,19,DIM)
			else:
				for cell in [[str(idx+1),0,111],[p.code,172,324],[p.title,518,320],[p.team,888,485],[v,1411,160]]:
					caption(cell[0],cell[1],y,cell[2],44,22,WHITE)
	stroke(0,bottom-5,width)
	caption("共 %d 条"%rows.size(),0,bottom,166,48,20,SUB)
	action("上一页",width-336,bottom+2,111,45,turn.bind(-1),"text",20).disabled=number==0
	caption("%d / %d"%[number+1,pages],width-229,bottom,122,48,20,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
	action("下一页",width-110,bottom+2,111,45,turn.bind(1),"text",20).disabled=number+1>=pages
	host=content
