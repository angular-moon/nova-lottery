extends "res://scripts/desk_style.gd"

const Portraits=preload("res://scripts/portraits.gd")
var role_theme:=Portraits.NOVA
const Files=preload("res://scripts/event_files.gd")
const Store=preload("res://scripts/event_store.gd")
const Session=preload("res://scripts/event_session.gd")
const Motion=preload("res://scripts/motion.gd")
const Pool=preload("res://scripts/draw_pool.gd")
const DeskTable=preload("res://scripts/desk_table.gd")
signal launch(session:Session)
signal outputs_requested
signal music_requested
var output_button:Button
var store:Store
var current:Session
var source:=""
var people:=[]
var prizes:=Session.defaults()
var default_motion:=Motion.ORBIT
var event_title:=Brand.DEFAULT_TITLE
var brand:=Brand.defaults()
var editing_brand:Dictionary
signal identity_changed(title:String,brand:Dictionary)
const PER_PAGE:=4
var prize_page:=0
var prize_panel:Control
var page:="draft"
var modal:Control
var table:DeskTable
var number:int:
	get: return table.number if table else 0
var tally:Label
var practice_button:Button
var create_button:Button
var reset_button:Button
var screen_button:Button
var create_hint:Label
var readiness:Label
var locate_button:Button
var problem:Dictionary={}
const PRIZE_FIELDS:=["name","gift","quota","batch","allow_repeat","teams","motion"]
var sample_people:=Pool.new().people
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
	get_window().size_changed.connect(update_screen_button)
	history=store.list_events()
	if history.is_empty():
		draft()
	else:
		_show_history(0)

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
	if event is InputEventMouseButton and event.pressed and not modal and table and table.get_global_rect().has_point(event.position):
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
	form.clear()
	host=content
	clear(content)
	toast.hide()
	table=null
	tally=null
	var identity:Dictionary=current.data.brand if current else brand
	brand_header(identity,"活动控制台",263)
	identity_changed.emit(current.data.title if current else event_title,identity)
	if page=="summary":
		action("新建活动",701,45,172,59,new_draft,"ghost",22,"plus")
	action("音乐与音效",889,45,191,59,music_requested.emit,"ghost",22,"audio")
	output_button=action("投影与遥控",1096,45,358,59,outputs_requested.emit,"ghost",22,"monitor")
	if page!="events":
		action("历史活动",1470,45,172,59,events,"ghost",22,"history")
	elif current or has_draft():
		action("返回活动" if current else "返回编辑",1470,45,172,59,back,"ghost",22,"back")
	else:
		action("新建活动",1470,45,172,59,new_draft,"primary",22,"plus")
	slab(1666,55,1,39,EDGE,Color.TRANSPARENT,0)
	screen_button=action("",1680,45,149,59,screen_mode,"text",21,"screen")
	screen_button.tooltip_text="F11 切换全屏\nNOVA  ·  %s\nGodot %s  ·  存档格式 %d"%[
		ProjectSettings.get_setting("application/config/build_label","开发版"),Engine.get_version_info().string,Store.FORMAT]
	update_screen_button()

func update_screen_button():
	if is_instance_valid(screen_button):
		var full:=DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
		screen_button.text="退出全屏" if full else "全屏"
		screen_button.icon=Art.texture("restore" if full else "screen")

func back():
	if current:
		summary()
	else:
		draft()

func has_draft() -> bool:
	return not people.is_empty() or not import_issue.is_empty() or changed_prizes or role_theme!=Portraits.NOVA or event_title!=Brand.DEFAULT_TITLE or brand!=Brand.defaults()

func ask_reset():
	confirm("重置当前草稿？","将清空参与名单，恢复默认活动名称、品牌、角色主题和奖项。已存档的活动不受影响。","重置草稿",new_draft,true)

func new_draft():
	reset_draft()
	draft()

func reset_draft():
	current=null
	source=""
	role_theme=Portraits.NOVA
	import_issue=""
	people=[]
	prizes=Session.defaults()
	default_motion=Motion.ORBIT
	changed_prizes=false
	changed_amounts=false
	event_title=Brand.DEFAULT_TITLE
	brand=Brand.defaults()
	prize_page=0

func duplicate_event():
	people=current.data.people.duplicate(true)
	prizes=current.data.prizes.duplicate(true)
	default_motion=current.data.default_motion
	role_theme=current.data.role_theme
	for i in prizes.size():
		prizes[i].tier=Grades.tier(prizes[i],i)
	brand=current.data.brand.duplicate(true)
	prize_page=0
	event_title=current.data.title.left(27)+" · 新场"
	source="复用已存档名单"
	changed_prizes=true
	changed_amounts=true
	import_issue=""
	current=null
	draft()

func draft():
	base("draft")
	caption("活动名称",98,160,144,66,27,WHITE,true)
	title_input=field(event_title,"输入年会或活动名称",245,160,780,66,32)
	title_input.text_changed.connect(func(value):
		event_title=value
		refresh_count()
		identity_changed.emit(value,brand))
	action("品牌与待场",1041,160,210,66,customize,"ghost",23,"brand").tooltip_text="设置品牌名称、图标和观众屏待场文案"
	var selector:=action("角色主题  ·  "+Portraits.THEME_NAMES[role_theme],1271,160,345,66,choose_theme,"gold" if role_theme==Portraits.FANREN else "ghost",23)
	button_icon(selector,"down",GOLD if role_theme==Portraits.FANREN else SUB,21,true)
	selector.tooltip_text="选择本场的角色、卡框与舞台效果。草稿仅在本次运行中保留。"
	reset_button=action("重置草稿",1642,165,187,56,ask_reset,"text",21,"cycle")
	slab(94,258,562,562)
	slab(682,258,1147,562)
	step_heading(1,"参与名单",126,284)
	if people:
		caption("%d 人"%people.size(),311,283,80,54,20,MINT)
		action("重新导入",382,286,113,50,choose_file.bind("import"),"primary" if import_issue else "ghost",20)
	action("下载模板",499,286,143,50,choose_file.bind("template"),"text",20,"download")
	stroke(126,359,498)
	if not people:
		empty_roster()
	else:
		if import_issue:
			caption("导入失败，仍显示原名单",126,371,318,43,21,RED)
			action("保留原名单",451,370,173,45,keep_roster,"ghost",20)
		else:
			caption(source,126,371,498,44,20,SUB)
		make_table(126,482,498,324)
		search(126,425,498)
		table.show_roster(people,true)
	make_prize_panel()
	slab(94,848,1735,144,Color("111c37"))
	step_heading(3,"彩排与开场",126,873)
	readiness=caption("",356,875,440,48,21,MINT)
	locate_button=action("定位问题",846,872,187,52,locate_problem,"ghost",21,"next")
	tally=caption("",127,933,924,42,22,SUB)
	practice_button=action("进入彩排",1074,870,333,68,request_start.bind(true),"ghost",25)
	start_icon(practice_button,"play")
	var sample:="使用当前名单" if people else "1,000 位虚拟员工"
	caption(sample+"  ·  不保存结果",1064,942,353,40,20,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
	create_button=action("创建正式活动",1431,870,365,68,request_start.bind(false),"primary",25)
	create_hint=caption("",1421,942,385,40,20,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
	refresh_count()

func start_icon(button:Button,key:String):
	# Measure the visible glyph, including when the lock changes to a chevron.
	var icon:=Art.texture(key,true)
	if button.icon==icon:
		return
	var width:=roundi(24.*icon.get_width()/icon.get_height())
	style_button_icon(button,icon,button.get_theme_color("font_color"),width,button==create_button,14)
	center_button_icon(button)

func step_heading(step:int,title:String,x:int,y:int):
	slab(x,y+5,42,42,Color("393142"),Color("816a50"),21)
	caption(str(step),x,y+4,42,42,24,GOLD,true,HORIZONTAL_ALIGNMENT_CENTER)
	caption(title,x+58,y,180,52,29,WHITE,true)

func empty_roster():
	var pick:=choose_file.bind("import")
	var area:=action("",125,383,500,408,pick,"text")
	area.focus_mode=Control.FOCUS_NONE
	area.add_theme_stylebox_override("normal",style(Color("0d1730"),Color("3b537c"),16))
	area.add_theme_stylebox_override("hover",style(Color("17294a"),Color("7ba7e2"),16))
	area.add_theme_stylebox_override("pressed",style(FIELD,GOLD,16))
	ornament(375,498,deck).scale=Vector2.ONE*.73
	caption("拖入 Excel 或 CSV 名单",133,605,484,47,27,WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)
	caption("首行需包含工号和姓名  ·  最多 1,024 人",133,655,484,36,20,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
	action("选择名单文件",238,706,274,62,pick,"primary",24,"upload")

func keep_roster():
	import_issue=""
	draft()

func make_prize_panel():
	prize_panel=Control.new()
	prize_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	place(prize_panel,0,0,1920,1080)
	render_prizes()

func turn_prizes(step:int):
	prize_page+=step
	render_prizes()

func render_prizes():
	form.clear()
	clear(prize_panel)
	host=prize_panel
	var editing:=page=="draft"
	var list:Array=prizes if editing else current.data.prizes
	var pages:=ceili(list.size()/float(PER_PAGE))
	prize_page=clampi(prize_page,0,pages-1)
	if editing:
		step_heading(2,"奖项设置",714,284)
		caption("共 %d 项"%list.size(),903,283,114,54,21,SUB)
		var defaults:=action("默认动画  ·  "+Motion.NAMES[default_motion],1020,284,256,54,choose_motion.bind(-1),"ghost",21)
		button_icon(defaults,"down",SUB,19,true)
		defaults.tooltip_text="设置本场默认动画，已指定动画的奖项保持不变"
		action("添加奖项",1626,284,171,54,add_prize,"ghost",22,"plus")
		stroke(714,359,1083)
		for col in [["奖项名称",714,157],["奖品（选填）",881,155],["总名额",1046,78],["每轮人数",1134,128],["特效",1272,90],["抽奖动画",1372,128],["允许复中",1510,92],["候选范围",1612,122]]:
			caption(col[0],col[1],371,col[2],48,20,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
		caption("名额填 0 可停用奖项。开启「允许复中」后，已中过其他奖项的人也能参与。",714,757,1083,42,20,SUB)
	if pages>1:
		var x:=1300 if editing else 945
		var y:=286 if editing else 180
		action("上一页",x,y,94,50,turn_prizes.bind(-1),"ghost",20).disabled=prize_page==0
		caption("%d / %d"%[prize_page+1,pages],x+94,y,112,50,20,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
		action("下一页",x+206,y,94,50,turn_prizes.bind(1),"ghost",20).disabled=prize_page==pages-1
	for i in range(prize_page*PER_PAGE,mini(list.size(),(prize_page+1)*PER_PAGE)):
		if editing:
			edit_row(i,426+83*(i%PER_PAGE))
		else:
			summary_card(i,94+438*(i%PER_PAGE))
	host=content
	if editing and tally:
		refresh_count()

func edit_row(i:int,y:int):
	var spec:Dictionary=prizes[i]
	var tier:=Grades.tier(spec,i)
	var inputs:=[
		field(spec.name,"奖项名称",714,y,157,62,8),
		field(spec.gift,"奖品名称",881,y,155,62,24),
		field(str(spec.quota) if spec.quota>=0 else "","0",1046,y,78,62,4,true),
		batch_field(i,y)]
	inputs[2].tooltip_text="本奖项的总中奖人数，填 0 停用"
	for j in 4:
		inputs[j].add_theme_font_size_override("font_size",21)
		inputs[j].text_changed.connect(edit_spec.bind(i,j))
		if j<2:
			inputs[j].text_changed.connect(fit_prize_text.bind(inputs[j],j==0))
			fit_prize_text(inputs[j].text,inputs[j],j==0)
	var effect:=action(Grades.RARITY[tier],1272,y+2,90,58,choose_tier.bind(i),"ghost",19)
	var tone:=Color(Grades.METALS[tier])
	button_icon(effect,"down",tone,17,true)
	effect.add_theme_constant_override("h_separation",4)
	effect.add_theme_color_override("font_color",tone)
	effect.add_theme_stylebox_override("normal",style(Color(tone,.09),Color(tone,.36),11))
	effect.tooltip_text=Grades.effect_name(tier,role_theme==Portraits.FANREN)+" · 选择开奖特效"
	inputs.append(repeat_switch(i,y,spec.get("allow_repeat",false)))
	var teams:Array=spec.get("teams",[])
	var scope_name:="%d 个部门"%teams.size() if teams else "所有人"
	if teams.size()==1 and scope_text(teams).length()<=4:
		scope_name=scope_text(teams)
	var scope:=action(scope_name,1612,y+2,122,58,select_teams.bind(i),"gold" if teams else "ghost",19)
	button_icon(scope,"next",GOLD if teams else SUB,17,true)
	scope.add_theme_constant_override("h_separation",4)
	scope.clip_text=true
	scope.disabled=people.is_empty()
	scope.tooltip_text="导入名单后可按部门选择候选人" if not people else "按部门设置候选范围 · "+scope_text(teams)
	inputs.append(scope)
	var mode:int=spec.get("motion",Motion.INHERIT)
	var follows:=mode==Motion.INHERIT
	var animation:=action("跟随默认" if follows else Motion.NAMES[mode],1372,y+2,128,58,choose_motion.bind(i),"ghost" if follows else "gold",19)
	button_icon(animation,"down",SUB if follows else GOLD,17,true)
	animation.add_theme_constant_override("h_separation",4)
	animation.tooltip_text="跟随本场默认动画 · "+Motion.NAMES[default_motion] if follows else "本奖项使用「%s」，点击更换或恢复跟随默认"%Motion.NAMES[mode]
	inputs.append(animation)
	form.append(inputs)
	var remove:=action("",1744,y+2,53,58,ask_remove.bind(i),"red",22,"trash")
	remove.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	remove.tooltip_text="删除奖项" if prizes.size()>1 else "至少保留一个奖项"
	remove.disabled=prizes.size()==1

func fit_prize_text(value:String,edit:LineEdit,is_name:bool):
	edit.tooltip_text=value
	if is_name:
		edit.add_theme_font_size_override("font_size",Brand.fit(regular,value,21,129))

func batch_field(i:int,y:int) -> LineEdit:
	var n:int=prizes[i].batch
	slab(1134,y,128,62,FIELD,EDGE,11)
	var less:=action("−",1134,y,42,62,adjust_batch.bind(i,-1),"text",20)
	var edit:=field(str(n) if n>=0 else "","",1176,y,44,62,2,true)
	var more:=action("+",1220,y,42,62,adjust_batch.bind(i,1),"text",20)
	less.tooltip_text="每轮少抽一人，最少 1 人"
	more.tooltip_text="每轮多抽一人，最多 4 人"
	edit.tooltip_text="每轮抽 1 至 4 人，最后一轮按剩余名额抽取"
	var update:=func(value:String):
		less.disabled=value.to_int()<=1
		more.disabled=value.to_int()>=4
	edit.text_changed.connect(update)
	update.call(edit.text)
	return edit

func adjust_batch(i:int,step:int):
	var edit:LineEdit=form[i%PER_PAGE][3]
	edit.text=str(clampi(prizes[i].batch+step,1,4))
	edit.text_changed.emit(edit.text)

func choose_tier(i:int):
	open_modal()
	slab(583,230,754,620)
	caption("选择开奖特效",635,265,540,62,33,GOLD,true)
	caption("仅改变「%s」的揭晓画面，不影响抽奖结果。"%prizes[i].name,635,334,658,50,22,SUB)
	for tier in Grades.RARITY.size():
		var selected:=tier==Grades.tier(prizes[i],i)
		var option:=action(Grades.RARITY[tier]+"   ·   "+Grades.effect_name(tier,role_theme==Portraits.FANREN),635,410+tier*81,650,67,set_tier.bind(i,tier),"gold" if selected else "ghost",24)
		var tone:=Color(Grades.METALS[tier])
		option.add_theme_color_override("font_color",tone)
		option.alignment=HORIZONTAL_ALIGNMENT_LEFT
		if selected:
			button_icon(option,"check",tone,27,true)
	action("取消",1088,752,197,58,close_modal)
	host=content

func set_tier(i:int,tier:int):
	close_modal()
	if Grades.tier(prizes[i],i)==tier:
		return
	prizes[i].tier=tier
	changed_prizes=true
	render_prizes()

func choose_motion(index:int):
	open_modal()
	var global_choice:=index<0
	var active:int=default_motion if global_choice else prizes[index].get("motion",Motion.INHERIT)
	slab(400,262,1120,556)
	var heading:String="本场默认动画" if global_choice else "抽奖动画   ·   "+prizes[index].name
	caption(heading,448,294,1024,58,33,GOLD,true)
	var hint:="所有选择「跟随默认」的奖项都会使用这套动画。" if global_choice else "选择本奖项的动画，或跟随本场默认设置。切换奖项时自动生效。"
	caption(hint,448,355,1024,42,22,SUB)
	var notes:=["沿弧线缓缓汇聚","两颗伴星交错旋入","流星斜向掠过","星光向四周迸发"]
	var tones:=[Color("ffb36d"),Color("c49aff"),Color("70dfff"),Color("ff8670")]
	for i in Motion.NAMES.size():
		var x:=448+i*260
		var selected:=i==active
		var card:=action(Motion.NAMES[i],x,421,244,245,set_motion.bind(index,i),"gold" if selected else "ghost",26)
		for state in ["normal","hover","pressed","focus"]:
			card.get_theme_stylebox(state).content_margin_top=100
		if selected:
			card.get_theme_stylebox("normal").set_border_width_all(2)
			card.get_theme_stylebox("normal").border_color=GOLD
		var scene:=ColorRect.new()
		scene.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var preview:=ShaderMaterial.new()
		preview.shader=preload("res://shaders/motion_preview.gdshader")
		preview.set_shader_parameter("motion",i)
		preview.set_shader_parameter("power",.86)
		preview.set_shader_parameter("grade",tones[i].srgb_to_linear())
		scene.material=preview
		place(scene,x+7,431,230,138)
		caption(notes[i],x,617,244,35,20,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
		if selected:
			ornament(x+217,447,func(c):
				c.draw_circle(Vector2.ZERO,14,GOLD,true,-1.,true)
				c.draw_texture_rect(Art.texture("check"),Rect2(-10,-10,20,20),false,INK))
	if not global_choice:
		var follows:=active==Motion.INHERIT
		var follow:=action("跟随默认  ·  "+Motion.NAMES[default_motion],448,709,320,62,set_motion.bind(index,Motion.INHERIT),"gold" if follows else "ghost",22)
		if follows:
			button_icon(follow,"check",GOLD,23,true)
	action("取消",1282,709,190,62,close_modal)
	host=content

func set_motion(index:int,mode:int):
	close_modal()
	if index<0:
		if default_motion==mode:
			return
		default_motion=mode
	else:
		if prizes[index].get("motion",Motion.INHERIT)==mode:
			return
		if mode==Motion.INHERIT:
			prizes[index].erase("motion")
		else:
			prizes[index].motion=mode
	changed_prizes=true
	render_prizes()

func add_prize():
	var n:=prizes.size()+1
	var names:=prizes.map(func(spec):return spec.name)
	while ("奖项%d"%n) in names:
		n+=1
	prizes.append({"name":"奖项%d"%n,"gift":"","quota":1,"batch":1,"tier":3,"allow_repeat":false,"teams":[]})
	prize_page=(prizes.size()-1)/PER_PAGE
	changed_prizes=true
	changed_amounts=true
	render_prizes()
	form[-1][0].grab_focus()
	form[-1][0].select_all()

func ask_remove(i:int):
	confirm("删除奖项","确定删除「%s」及其抽奖设置？"%prizes[i].name,"删除",remove_prize.bind(i),true)

func remove_prize(i:int):
	if prizes.size()<=1:
		return
	prizes.remove_at(i)
	changed_prizes=true
	changed_amounts=true
	render_prizes()

func scope_text(teams:Array) -> String:
	return "、".join(teams.map(func(t):return t if t else "未填写部门")) if teams else "所有人"

func select_teams(i:int):
	if not people:
		notify("请先导入名单，再按部门选择候选人")
		return
	open_modal()
	var sizes:=Session.departments(people)
	var selected:Array=prizes[i].get("teams",[]).duplicate()
	var choices:=sizes.keys()
	choices.sort()
	for team in selected:
		if not sizes.has(team):
			choices.push_front(team)
	slab(510,140,900,798)
	caption("候选范围   ·   "+prizes[i].name,565,181,790,60,32,GOLD,true)
	caption("可多选部门。未勾选时，所有人都可参与。",565,249,797,44,23,SUB)
	var count:=caption("",565,309,520,52,23,MINT,true)
	var update:=func():
		var total:=people.size() if not selected else 0
		for team in selected:
			total+=sizes.get(team,0)
		count.text=("已选 %d 个部门"%selected.size() if selected else "所有人")+"    ·    %d 人"%total
	update.call()
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	place(scroll,564,383,780,390)
	var rows:=VBoxContainer.new()
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for team in choices:
		var check:=CheckBox.new()
		check.custom_minimum_size.y=57
		check.add_theme_constant_override("h_separation",17)
		check.add_theme_stylebox_override("normal",style(FIELD,EDGE,9))
		check.add_theme_stylebox_override("hover",style(PANEL,DIM,9))
		check.add_theme_stylebox_override("pressed",style(Color("14393e"),MINT,9))
		check.add_theme_stylebox_override("hover_pressed",style(Color("1a4349"),MINT,9))
		check.clip_text=true
		check.text=("%d 人"%sizes[team] if sizes.has(team) else "已失效，请取消")+"     "+(team if team else "未填写部门")
		check.tooltip_text=check.text
		check.button_pressed=team in selected
		check.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		check.add_theme_color_override("font_color",WHITE if sizes.has(team) else RED)
		check.add_theme_color_override("font_pressed_color",MINT if sizes.has(team) else RED)
		check.toggled.connect(func(on):
			if on:
				selected.append(team)
			else:
				selected.erase(team)
			update.call())
		rows.add_child(check)
	action("恢复所有人",1140,309,204,52,func():
		for child in rows.get_children():
			child.button_pressed=false,"ghost",21)
	stroke(565,797,780)
	action("取消",887,832,189,62,close_modal)
	action("保存范围",1094,832,250,62,func():
		for team in selected:
			if not sizes.has(team):
				notify("请取消已失效的部门")
				return
		prizes[i].teams=selected
		changed_prizes=true
		close_modal()
		render_prizes(),"primary")
	host=content

func choose_theme():
	open_modal()
	slab(363,243,1194,594)
	caption("角色主题",413,279,760,60,34,GOLD,true)
	caption("主题随活动保存，只改变角色和演出画面。原名单和中奖概率保持不变。",414,347,1100,45,23,SUB)
	for i in 2:
		var key:String=[Portraits.NOVA,Portraits.FANREN][i]
		var x:=413+i*558
		var selected:=key==role_theme
		var option:=action(Portraits.THEME_NAMES[key],x,418,536,268,set_role_theme.bind(key),"gold" if selected else "ghost",29)
		for state in ["normal","hover","pressed","focus"]:
			option.get_theme_stylebox(state).content_margin_top=87
		var labels:=["星舰领航  ·  星域骑士  ·  天穹神话","人界篇  ·  %d 套造型  ·  编号 49–%d"%[Portraits.NAMES.size(),Portraits.TOTAL+Portraits.NAMES.size()]]
		caption(labels[i],x+10,617,516,46,21,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
		for j in 4:
			var actor:=j+i*Portraits.TOTAL
			var file:=Portraits.portrait_path(actor)
			var image:Texture2D=load(file)
			var region:=Portraits.face(actor)
			ornament(x+91+j*118,502,func(c):
				var points:=PackedVector2Array()
				var uv:=PackedVector2Array()
				for k in 64:
					var v:=Vector2.from_angle(TAU*k/64.)
					points.append(v*51.)
					uv.append(region.get_center()+v*region.size*.5)
				c.draw_circle(Vector2.ZERO,52.,FIELD)
				c.draw_colored_polygon(points,Color.WHITE,uv,image)
				c.draw_arc(Vector2.ZERO,52.,0.,TAU,64,GOLD if selected else DIM,2.,true))
		if selected:
			ornament(x+507,448,func(c):
				c.draw_circle(Vector2.ZERO,15,GOLD,true,-1.,true)
				c.draw_texture_rect(Art.texture("check"),Rect2(-10,-10,20,20),false,INK))
	caption("进入彩排后，按 G 打开闪卡图鉴。",413,730,850,56,22,SUB)
	action("取消",1318,726,188,62,close_modal)
	host=content

func set_role_theme(key:String):
	if modal:
		close_modal()
	if key!=role_theme:
		role_theme=key
		people=Portraits.for_theme(people,key)
		draft()

func customize():
	editing_brand=brand.duplicate(true)
	open_modal()
	render_brand()

func render_brand():
	clear(modal)
	host=modal
	slab(474,157,972,759)
	caption("品牌与待场",535,202,780,57,34,GOLD,true)
	caption("品牌名称",535,290,185,60,24,WHITE,true)
	var name_box:=field(editing_brand.name,"品牌名称，最多 16 个字",732,290,651,62,16)
	name_box.text_changed.connect(func(text):editing_brand.name=text)
	caption("品牌图标",535,399,185,60,24,WHITE,true)
	slab(732,377,103,103,FIELD,EDGE,13)
	var icon:=Brand.texture(editing_brand)
	if icon:
		ornament(783,429,func(c):Brand.paint(c,icon,Vector2.ZERO,88))
	else:
		ornament(783,429,logo)
	action("选择图片",860,379,173,54,choose_file.bind("logo"),"ghost",21)
	action("恢复默认",1045,379,170,54,func():
		editing_brand.logo=PackedByteArray()
		render_brand(),"text",21)
	caption("PNG、JPG 或 WebP，最大 8 MB，建议使用方形透明图",861,438,534,45,19,SUB)
	caption("待场文案",535,525,185,60,24,WHITE,true)
	var message:=field(editing_brand.message,"例如  欢迎各位来宾，盛典即将开始",732,525,651,62,48)
	message.text_changed.connect(func(text):editing_brand.message=text)
	caption("观众待场画面会同时显示品牌、活动名称和这段文案。",535,633,848,53,23,SUB)
	caption("设置随本场活动保存。复用为新场时可继续修改。",535,682,848,53,23,SUB)
	stroke(535,762,846)
	action("取消",935,803,180,66,close_modal)
	action("应用设置",1135,803,248,66,apply_brand,"primary")
	host=content

func apply_brand():
	editing_brand.name=editing_brand.name.strip_edges()
	editing_brand.message=editing_brand.message.strip_edges()
	var issue:=Brand.validate(editing_brand)
	if issue:
		notify(issue)
		return
	brand=editing_brand
	close_modal()
	draft()

func repeat_switch(rank:int,y:int,enabled:bool) -> Button:
	var button:=Button.new()
	button.toggle_mode=true
	button.button_pressed=enabled
	button.text="开" if enabled else "关"
	button.alignment=HORIZONTAL_ALIGNMENT_LEFT if enabled else HORIZONTAL_ALIGNMENT_RIGHT
	button.tooltip_text="关 · 仅未中奖者参与\n开 · 已中过其他奖项的人也能参与，同一奖项限中一次"
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",19)
	button.add_theme_color_override("font_color",SUB)
	button.add_theme_stylebox_override("normal",style(Color("1a2848"),Color("415375"),23))
	button.add_theme_stylebox_override("hover",style(Color("24365a"),DIM,23))
	button.add_theme_stylebox_override("focus",style(Color.TRANSPARENT,GOLD,27))
	for state in ["pressed","hover_pressed"]:
		button.add_theme_stylebox_override(state,style(Color("14393e"),MINT,27))
		button.add_theme_color_override("font_"+state+"_color",MINT)
	button.draw.connect(func():
		var on:=button.button_pressed
		button.draw_circle(Vector2(62 if on else 22,22),14,MINT if on else SUB,true,-1,true))
	button.toggled.connect(func(on:bool):
		button.text="开" if on else "关"
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT if on else HORIZONTAL_ALIGNMENT_RIGHT
		prizes[rank].allow_repeat=on
		changed_prizes=true
		refresh_count())
	place(button,1514,y+9,84,44)
	return button

func edit_spec(value:String,i:int,j:int):
	var attr:String=PRIZE_FIELDS[j]
	if j<2:
		prizes[i][attr]=value.strip_edges()
	else:
		prizes[i][attr]=value.to_int() if value.is_valid_int() and value.find("-")==-1 else -1
		changed_amounts=true
	changed_prizes=true
	refresh_count()

func refresh_count():
	var roster:=sample_people if people.is_empty() else people
	var issue:=Session.title_error(event_title.strip_edges())
	flag_field(title_input,not issue.is_empty())
	problem.clear()
	var failed_replace:=not people.is_empty() and not import_issue.is_empty()
	if failed_replace:
		issue="新名单导入失败，请重新导入或确认保留原名单。"
	elif not issue:
		issue=Session.prize_error(roster,prizes,problem)
		if problem:
			var index:int=problem.index
			var location:="第 %d 行"%(index%PER_PAGE+1)
			if prizes.size()>PER_PAGE:
				location="第 %d 页 "%(index/PER_PAGE+1)+location
			issue=location+"  ·  "+issue
	locate_button.visible=not problem.is_empty()
	for i in form.size():
		var selected:bool=problem.get("index",-1)==prize_page*PER_PAGE+i
		for col in 4:
			flag_field(form[i][col],selected and PRIZE_FIELDS[col]==problem.field)
	var total:=0
	var first:=""
	for spec in prizes:
		total+=spec.quota
		if spec.quota>0:
			first=spec.name
	var hint:="" if issue else Session.order_hint(roster,prizes)
	readiness.size.x=676 if hint else 440
	readiness.add_theme_color_override("font_color",RED if issue else (GOLD if hint else MINT))
	readiness.text="请检查设置" if issue else ("已就绪" if people else "无需名单即可彩排")
	if hint:
		readiness.text=hint
	tally.add_theme_color_override("font_color",RED if issue else SUB)
	var participants:="%d 人参与   ·   "%people.size() if people else ""
	tally.text=issue if issue else participants+"共 %d 个中奖名额   ·   从「%s」开始   ·   F2 返回控制台"%[total,first]
	reset_button.disabled=not has_draft()
	practice_button.disabled=not issue.is_empty()
	create_button.disabled=practice_button.disabled or people.is_empty()
	create_hint.text="锁定名单和奖项  ·  自动保存结果"
	if people.is_empty():
		create_hint.text="请先导入参与名单"
	elif failed_replace:
		create_hint.text="请重新导入或保留原名单"
	elif issue:
		create_hint.text="请先修正活动设置"
	start_icon(create_button,"lock" if create_button.disabled else "next")
	for button in [practice_button,create_button,reset_button]:
		button.mouse_default_cursor_shape=Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
	create_button.tooltip_text=create_hint.text if create_button.disabled else "下一步核对信息，确认后才会创建正式活动"
	practice_button.tooltip_text=issue if issue else "按 F2 退出彩排并返回控制台"

func locate_problem():
	if not problem:
		return
	var index:int=problem.index
	if index/PER_PAGE!=prize_page:
		prize_page=index/PER_PAGE
		render_prizes()
	if problem.field=="teams":
		select_teams(index)
	elif problem.field=="motion":
		choose_motion(index)
	else:
		var edit:LineEdit=form[index%PER_PAGE][PRIZE_FIELDS.find(problem.field)]
		edit.grab_focus()
		edit.select_all()

func flag_field(edit:LineEdit,invalid:bool):
	if edit.get_meta("invalid",false)==invalid:
		return
	edit.set_meta("invalid",invalid)
	edit.add_theme_stylebox_override("normal",style(FIELD,RED if invalid else EDGE,11))
	edit.add_theme_stylebox_override("focus",style(FIELD,RED if invalid else GOLD,11))

func import_roster(path:String):
	var result:=Files.read_roster(path,role_theme)
	import_issue=result.issue
	if import_issue:
		draft()
		notify(import_issue)
		return
	people=result.people
	source=path.get_file()
	roster_dir=ProjectSettings.globalize_path(path).get_base_dir()
	# Keep customized titles and gifts when adapting untouched quotas to a small roster.
	if not changed_amounts:
		var adapted:=Session.defaults(people.size())
		for i in mini(adapted.size(),prizes.size()):
			prizes[i].quota=adapted[i].quota
			prizes[i].batch=adapted[i].batch
	draft()
	notify("导入成功，共 %d 人。请核对工号、姓名和奖项设置。"%people.size(),true)

func choose_file(task:String):
	if filebox or busy or (modal and task!="logo"):
		return
	create_picker(FileDialog.FILE_MODE_OPEN_FILE if task in ["import","logo"] else FileDialog.FILE_MODE_SAVE_FILE)
	filebox.title={"import":"选择参与名单","template":"保存名单模板","export":"导出中奖明细","logo":"选择品牌图标"}[task]
	var package_dir:=OS.get_executable_path().get_base_dir()
	var pictures_dir:=""
	if task=="logo":
		pictures_dir=OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
		if pictures_dir and DirAccess.dir_exists_absolute(pictures_dir):
			filebox.current_dir=pictures_dir
		filebox.add_filter("*.png,*.jpg,*.jpeg,*.webp","品牌图片")
	elif task=="import":
		if roster_dir and DirAccess.dir_exists_absolute(roster_dir):
			filebox.current_dir=roster_dir
		elif FileAccess.file_exists(package_dir.path_join("employees.example.csv")):
			filebox.current_dir=package_dir
		filebox.add_filter("*.xlsx,*.csv","员工名单")
	else:
		filebox.add_filter("*.csv","CSV UTF-8")
		filebox.current_file="NOVA-名单模板.csv" if task=="template" else "NOVA-中奖明细-"+current.data.key.left(8)+".csv"
	var accept:String={"import":"导入名单","logo":"使用图标"}.get(task,"保存")
	show_picker(selected_file.bind(task),accept,roster_dir,package_dir,pictures_dir)

func selected_file(path:String,task:String):
	close_file()
	if task=="logo":
		var issue:=Brand.import_logo(path,editing_brand)
		render_brand()
		if issue:
			notify(issue)
		return
	if task=="import":
		import_roster(path)
		return
	if path.get_extension().is_empty():
		path+=".csv"
	if FileAccess.file_exists(path):
		confirm("覆盖已有文件",path.get_file()+" 已存在，确认用新内容替换？","确认覆盖",save_csv.bind(path,task),true)
	else:
		save_csv(path,task)

func save_csv(path:String,task:String):
	var issue:=""
	if task=="template":
		issue=Files.write_template(path,role_theme)
	else:
		issue=refresh_current()
		if not issue:
			issue=Files.write_results(path,current.data)
	notify(issue if issue else "已保存到 "+path,issue.is_empty())

func request_start(practice:bool):
	if busy or modal:
		return
	if import_issue and (people or not practice):
		notify(import_issue)
		return
	var roster:Array=sample_people if people.is_empty() and practice else people
	if is_same(roster,sample_people) and role_theme==Portraits.FANREN:
		roster=Portraits.for_theme(sample_people,role_theme)
	var issue:=Session.config_error(event_title.strip_edges(),roster,prizes,default_motion,true,role_theme)
	if issue:
		notify(issue)
		return
	if practice:
		start_event(true,roster)
	else:
		var total:=0
		for spec in prizes:
			total+=spec.quota
		var msg:="「%s」\n%d 人参与  ·  %d 个中奖名额  ·  结果自动保存在本机\n确认后锁定名单和奖项，进入舞台后再手动开奖。"%[event_title.strip_edges(),roster.size(),total]
		if source.to_lower().contains("example") or source.contains("模板") or (roster.size()==4 and roster[0].code=="0012" and roster[0].title=="苏知远"):
			msg+="\n检测到示例模板，请确认已替换为真实员工。"
		confirm("确认创建正式活动",msg,"创建并进入舞台",start_event.bind(false,roster))

func start_event(practice:bool,roster:Array):
	var live:=Session.new(store)
	var issue:=live.create(event_title.strip_edges(),roster,prizes,practice,brand,default_motion,role_theme)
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
	back()
	if message:
		notify(message)

func close_modal():
	if modal:
		var shade:=modal.get_parent()
		remove_child(shade)
		shade.queue_free()
		modal=null
		content.process_mode=Node.PROCESS_MODE_INHERIT
		host=content

func open_modal():
	toast.hide()
	modal=Control.new()
	add_shade().add_child(modal)
	center_panel(modal)
	host=modal
	content.process_mode=Node.PROCESS_MODE_DISABLED
	if get_viewport().gui_get_focus_owner():
		get_viewport().gui_release_focus()

func confirm(heading:String,body:String,accept:String,callback:Callable,destructive:=false,reason:=false):
	if modal:
		return
	open_modal()
	slab(532,314,856,452,Color("151f39"),Color("655a49"),25)
	caption(heading,595,354,735,72,35,GOLD,true)
	var words:=caption(body,595,439,728,108 if reason else 193,24,WHITE)
	words.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	words.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	var edit:LineEdit
	if reason:
		edit=field("","作废原因（必填）",595,550,728,58,80)
		edit.grab_focus()
	action("取消",844,660,190,62,close_modal)
	action(accept,1054,660,269,62,proceed.bind(callback,edit),"danger" if destructive else "primary")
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
	_show_history(index)

func _show_history(index:int):
	base("events")
	caption("历史活动",98,156,313,79,39,WHITE,true)
	caption("按最近保存排序   ·   存档只保存在这台电脑",354,175,750,55,22,SUB)
	action("打开存档目录",1580,163,246,62,open_folder)
	slab(94,267,1735,661)
	make_table(133,298,1657,595)
	table.show_archives(history,index)
	caption("重新载入已锁定的轮次会展示原结果，不会再次抽取。",104,950,1440,56,22,SUB)

func open_folder():
	var path:=store.folder()
	if DirAccess.make_dir_recursive_absolute(path)!=OK or OS.shell_open(path)!=OK:
		notify("无法打开存档目录")

func open_record(key:String):
	if not current and has_draft():
		confirm("载入历史活动？","当前草稿还未保存。载入历史活动后，草稿中的名单和设置将被替换。","放弃草稿并载入",load_activity.bind(key),true)
	else:
		load_activity(key)

func load_activity(key:String):
	var live:=Session.new(store)
	var issue:=live.restore(key)
	if issue:
		notify(issue)
		return
	current=live
	summary()

func ask_delete_activity(record:Dictionary):
	var remove:=delete_activity.bind(record.key,record.revision)
	if record.revision==Store.DISCARD_PENDING:
		confirm("清理未提交副本？","「%s」\n临时副本可能包含名单和中奖记录，请先核对并备份。确认后仅删除这份副本，不影响已保存的活动。"%record.title,"清理副本",remove,true)
		return
	if record.get("cleanup",false):
		confirm("继续清理  ·  存档编号 %s"%record.key.left(8),"该活动已删除，仍有本机文件未能移除。确认后将重试清理剩余文件。","继续清理",remove,true)
		return
	var heading:="删除历史活动  ·  存档编号 %s"%record.key.left(8)
	var body:="「%s」\n将永久删除本场的名单、奖项和全部中奖记录，无法撤销。"%record.title
	confirm(heading,body,"确认删除",remove,true)

func delete_activity(key:String,revision:int):
	var temporary:=revision==Store.DISCARD_PENDING
	var issue:=store.delete_event(key,revision)
	if not temporary and (not issue or issue.begins_with(Store.CLEANUP_PENDING)) and current and current.data.key==key:
		reset_draft()
	events(number)
	var success:="已清理未提交副本" if temporary else "已删除该活动的本机存档"
	notify(issue if issue else success,issue.is_empty())

func summary():
	base("summary")
	prize_page=current.pool.prize/PER_PAGE
	var data:=current.data
	var finished:bool=not data.pending and not current.can_draw_any()
	caption(data.title,98,150,822 if data.prizes.size()>PER_PAGE else 1150,70,36,WHITE,true)
	var status:String="正式活动   ·   "+Portraits.THEME_NAMES[data.role_theme]+"   ·   已保存 "+data.updated+"   ·   "+data.key.left(8)
	caption(status,100,215,910,38,20,MINT)
	action("复用为新场",1314,168,225,65,duplicate_event,"ghost",23,"cycle").tooltip_text="复制名单、品牌和奖项，新场的中奖记录为空"
	action("导出中奖明细",1556,168,272,65,export_results,"primary" if finished else "gold",23,"download")
	make_prize_panel()
	slab(94,434,1735,404)
	action("中奖明细",132,457,171,51,select_tab.bind("records"),"ghost",22).name="Results"
	action("参与名单",315,457,171,51,select_tab.bind("people"),"ghost",22).name="Roster"
	make_table(133,523,1656,309)
	search(1275,456,509)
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
	elif finished:
		button="查看舞台"
		tip="已没有可抽人员，作废的工号不会回到奖池。"
	caption(msg,135,877,1160,53,27,GOLD,true)
	caption(tip,135,929,1180,36,20,SUB)
	action(button,1452,887,338,70,resume_event,"ghost" if finished else "primary",25,"play")
	select_tab("records")

func export_results():
	if current.data.pending:
		confirm("存在待揭晓的轮次","导出的文件会包含尚未揭晓的中奖人。请避免在投影屏幕上打开明细。","继续导出",choose_file.bind("export"))
	else:
		choose_file("export")

func summary_card(i:int,x:int):
	var spec:Dictionary=current.data.prizes[i]
	var tier:int=current.pool.tiers[i]
	var tone:=Color(Grades.METALS[tier])
	var card:=slab(x,278,420,128)
	card.mouse_filter=Control.MOUSE_FILTER_PASS
	var source_label:="跟随默认" if spec.get("motion",Motion.INHERIT)==Motion.INHERIT else "指定动画"
	card.tooltip_text=source_label+"  ·  "+Motion.NAMES[current.motion_for(i)]
	mark(tier,x+26,300)
	caption(spec.name,x+119,295,160,54,19 if spec.name.length()>6 else 23,WHITE,true)
	caption("%d / %d"%[current.counts[i],spec.quota],x+278,297,118,48,21,tone,true,HORIZONTAL_ALIGNMENT_RIGHT)
	var detail:String=spec.gift if spec.gift else "每轮 %d 人"%spec.batch
	if spec.get("allow_repeat",false):
		detail+=" · 允许跨奖项中奖"
	detail+=" · "+scope_text(spec.get("teams",[]))
	caption(detail if spec.quota else "本档停用",x+28,352,366,41,20,SUB)
	_progress(i,x+26,398)

func _progress(i:int,x:float,y:float):
	var quota:int=current.data.prizes[i].quota
	stroke(x,y,366)
	if current.counts[i]>0:
		stroke(x,y,366.*current.counts[i]/quota,Color(Grades.METALS[current.pool.tiers[i]]))

func select_tab(name_:String):
	for key in ["Roster","Results"]:
		var b:=content.get_node(key) as Button
		var active:bool=(key=="Roster")==(name_=="people")
		b.add_theme_color_override("font_color",GOLD if active else SUB)
		b.add_theme_stylebox_override("normal",style(Color("2a2934"),Color("8b734f"),11) if active else style(Color.TRANSPARENT,Color.TRANSPARENT,11))
	if name_=="records":
		table.show_results(current.data)
	else:
		table.show_roster(current.data.people)

func ask_void(idx:int):
	var r:Dictionary=current.data.records[idx]
	var p:Dictionary=current.data.people[r.id]
	confirm("作废中奖记录","第 %d 轮   ·   %s   ·   %s   /   %s\n保留原记录并退回名额。该员工不再参与本场抽奖。"%[r.round,current.data.prizes[r.rank].name,p.title,p.code],"确认作废",void_record.bind(idx),true,true)

func void_record(reason:String,idx:int):
	var issue:=current.cancel_award(idx,reason)
	if not issue:
		summary()
		var rank:int=current.data.records[idx].rank
		notify("已作废，该奖项已无人可补抽" if current.pool.candidates_by_rank[rank].is_empty() else "已记录作废原因，返回舞台可补抽该奖项",true)
	else:
		notify(issue)

func make_table(x:float,y:float,w:float,h:float):
	table=DeskTable.new(regular,bold)
	table.open_requested.connect(open_record)
	table.delete_requested.connect(ask_delete_activity)
	table.void_requested.connect(ask_void)
	place(table,x,y,w,h)

func search(x:float,y:float,w:float):
	var box:=field("","搜索姓名、工号、部门",x,y,w,50,128)
	box.text_changed.connect(table.search)

func turn(step:int):
	if table:
		table.turn(step)
