extends Control

const Stage=preload("res://scripts/stage.gd")
const Session=preload("res://scripts/event_session.gd")
const Music=preload("res://scripts/music_manager.gd")
const Brand=preload("res://scripts/branding.gd")
const Grades=preload("res://scripts/grades.gd")
const Motion=preload("res://scripts/motion.gd")

var ui
var session:Session
var music:Music
var stage:=Stage.new()
var feed:=SubViewport.new()
var picture:=TextureRect.new()
var header:HBoxContainer
var info:VBoxContainer
var actions:HBoxContainer
var extras:HBoxContainer
var name_label:Label
var note:Label
var winners:Label
var progress:Label
var stats:PanelContainer
var numbers:Array[Label]=[]
var cards:GridContainer
var hint:Label
var compact:=false
var phase:Label
var primary:Button
var secondary:Button
var quality:Button
var audio:Button
var previous:Button
var following:Button
var motion:Button
var wall:Button
var leave:Button
var clean:=false
var last:=[]

func setup(app,event:Session,manager:Music,assets):
	ui=app
	session=event
	music=manager
	stage.session=event
	stage.clean=true
	stage.projected=true
	stage.sound.muted=music.muted or not music.settings.sfx_enabled
	assets.attach(stage)
	stage.return_requested.connect(ui.finish,CONNECT_DEFERRED)

func _ready():
	# A fixed logical camera frame keeps the entire four-card reveal visible
	# while the phone rotates. Never recreate a session or a stage on resize.
	feed.size_2d_override=Vector2i(1920,1080)
	feed.size_2d_override_stretch=true
	feed.size=Vector2i(1024,576)
	feed.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	feed.gui_disable_input=true
	add_child(feed)
	picture.texture=feed.get_texture()
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter=Control.MOUSE_FILTER_STOP
	picture.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
			zoom())
	add_child(picture)
	header=ui.row(self,6)
	leave=ui.button(header,"返回",back,"flat")
	var brand:Dictionary=session.data.brand
	ui.icon(header,Brand.texture(brand) if brand.logo else ui.MARK,30)
	ui.label(header,brand.name+"  ·  "+session.data.title,15,ui.GOLD)
	quality=ui.button(header,"流畅画质" if ui.quality.smooth else "标准画质",toggle_quality,"flat")
	audio=ui.button(header,"静音",mute,"flat")
	info=ui.column(self,6)
	info.alignment=BoxContainer.ALIGNMENT_CENTER
	phase=ui.centered(info,"正在准备舞台",14,ui.MINT)
	var rank:HBoxContainer=ui.row(info,6)
	previous=ui.button(rank,"‹",command.bind("prev"),"soft",false,23)
	previous.custom_minimum_size.x=46
	name_label=ui.centered(rank,"",21,ui.GOLD)
	following=ui.button(rank,"›",command.bind("next"),"soft",false,23)
	following.custom_minimum_size.x=46
	note=ui.centered(info,"",14)
	progress=ui.centered(info,"",13,ui.MUTED)
	stats=ui.box(info,12)
	var metrics:HBoxContainer=ui.row(stats)
	for title in ["本轮人数","已抽 / 名额","剩余候选"]:
		var metric:VBoxContainer=ui.column(metrics,1)
		ui.grow(metric)
		numbers.append(ui.centered(metric,"",21,ui.PEARL))
		ui.centered(metric,title,13,ui.MUTED)
	cards=GridContainer.new()
	cards.columns=2
	cards.add_theme_constant_override("h_separation",8)
	cards.add_theme_constant_override("v_separation",8)
	info.add_child(cards)
	winners=ui.centered(info,"",18,ui.PEARL)
	hint=ui.centered(info,"轻触画面放大  ·  横屏可并排操作",13,ui.MUTED)
	actions=ui.row(self)
	secondary=ui.button(actions,"取消",command.bind("close"),"soft")
	secondary.custom_minimum_size.x=66
	primary=ui.button(actions,"准备中",command.bind("draw"),"main",true,17)
	extras=ui.row(self)
	motion=ui.button(extras,"动画",select_motion,"flat",true,14)
	wall=ui.button(extras,"中奖名单",history,"flat",true,14)
	resized.connect(layout)
	layout()
	feed.add_child(stage)
	ui.quality.attach(stage)
	stage.set_process_input(false)
	stage.hud.hide()
	refresh()

func layout():
	var wide:=size.x>size.y*1.28
	header.position=Vector2(10,4)
	header.size=Vector2(size.x-20,46)
	var width:=clampf(size.x*.31,224.,305.) if wide else size.x-32
	var left:=size.x-width-12 if wide else 16.
	var bottom:=size.y-12.
	extras.position=Vector2(left,bottom-46)
	extras.size=Vector2(width,46)
	actions.position=Vector2(left,bottom-104)
	actions.size=Vector2(width,54)
	var top:=56.
	if clean:
		picture.position=Vector2.ZERO
		picture.size=size
	elif wide:
		picture.position=Vector2(0,top)
		picture.size=Vector2(left-10,size.y-top-8)
	else:
		picture.position=Vector2(0,top)
		picture.size=Vector2(size.x,minf(size.x*.5625,maxf(72.,size.y-392.)))
		top+=picture.size.y
	info.position=Vector2(left,top)
	var available:=actions.position.y-top-6
	info.size=Vector2(width,available)
	# Fit the two-by-two results on a 16:9 phone. Use the single-line
	# readout only in landscape or when system insets leave too little room.
	compact=wide or available<316
	info.add_theme_constant_override("separation",4 if compact or available<360 else 12)
	last.clear()
	for control in [header,info,extras,actions]:
		control.visible=not clean

func zoom():
	clean=not clean
	layout()
	if clean:
		ui.notify("轻触舞台恢复操作")

func back():
	if clean:
		zoom()
	elif stage.saving() or stage.leaving:
		return
	elif stage.state==Stage.Mode.SPIN:
		command("close")
	elif stage.idle():
		command("console")
	elif stage.done() and stage.can_draw():
		ui.confirm("返回活动明细" if not session.rehearsal else "退出彩排","确认本轮结果后离开舞台？","确认并返回",func():
			ui.close_sheet()
			command("console"))

func command(action:String):
	if stage.leaving or stage.saving():
		return
	if action=="draw" and stage.done() and not session.can_draw_any() and not session.rehearsal:
		action="console"
	stage.command(action)
	refresh()

func mute():
	music.toggle_mute()
	if stage.sound.muted!=(music.muted or not music.settings.sfx_enabled):
		stage.sound.toggle()
	refresh()

func toggle_quality():
	var issue:String=ui.quality.select(not ui.quality.smooth)
	quality.text="流畅画质" if ui.quality.smooth else "标准画质"
	ui.notify(issue if issue else "已切换到"+quality.text)

func select_motion():
	if not stage.can_select_motion():
		return
	ui.open_sheet("本奖项动画")
	for i in Motion.NAMES.size():
		ui.button(ui.fields,Motion.NAMES[i]+("   ✓" if i==stage.motion else ""),func():
			stage.select_motion(i)
			ui.close_sheet()
			refresh(),"soft",true)

func history():
	if not stage.saving() and (stage.done() or stage.idle()):
		ui.open_sheet("已确认中奖名单")
		ui.record_list(ui.fields,false)

func _process(_dt):
	refresh()

func refresh():
	var ready:=stage.galaxy.ready_for_show and not stage.pending_replay and not stage.leaving
	var state:=[ready,stage.state,stage.can_draw(),stage.saving(),stage.pool.prize,stage.motion,music.muted]
	if last==state:
		return
	last=state
	var idle:=stage.idle()
	var spin:=stage.state==Stage.Mode.SPIN
	var won:=stage.done()
	var rank:=stage.pool.prize
	var p:Dictionary=session.data.prizes[rank]
	var status:="待开奖"
	var action:="开始抽奖"
	var cue:=Music.Cue.STANDBY
	if not ready:
		action="正在准备舞台"
		status="正在加载角色与特效"
	elif spin:
		action="锁定揭晓"
		status="抽取中"
		cue=Music.Cue.DRAWING
	elif won:
		action="确认 · 下一轮" if session.can_draw_any() or session.rehearsal else "确认并返回"
		status="本轮中奖"
		cue=Music.Cue.VICTORY
	elif idle:
		if not stage.can_draw():
			action="此奖项已抽完" if session.left(rank)==0 else "暂无可抽人员"
			status="可切换奖项或返回" if session.can_switch() else "抽奖结束"
	elif stage.state==Stage.Mode.RESET:
		action="准备下一轮"
	else:
		action="正在揭晓"
		status="揭晓中"
		cue=Music.Cue.REVEAL
	if stage.saving():
		action="正在保存"
	music.set_cue(cue)
	phase.text=("彩排  ·  " if session.rehearsal else "正式  ·  ")+status
	audio.text="开声音" if music.muted else "静音"
	name_label.text=Grades.RARITY[stage.pool.tier]+"  "+p.name
	name_label.add_theme_color_override("font_color",Color(Grades.METALS[stage.pool.tier]))
	note.text=p.gift if p.gift else ("本轮 %d 人"%(session.current.size() if session.data.pending else session.next_count()))
	progress.text="已抽 %d / %d   ·   候选 %d 人"%[session.counts[rank],p.quota,stage.pool.remaining.size()]
	numbers[0].text=str(session.current.size() if session.data.pending else session.next_count())
	numbers[1].text="%d / %d"%[session.counts[rank],p.quota]
	numbers[2].text=str(stage.pool.remaining.size())
	note.visible=compact or not p.gift.is_empty()
	stats.visible=not compact
	progress.visible=compact
	hint.visible=idle and not compact
	ui.clear(cards)
	cards.visible=won and not compact
	cards.columns=1 if session.current.size()==1 else 2
	var names:=PackedStringArray()
	if won:
		for record in session.current:
			var person:Dictionary=session.data.people[record.id]
			names.append(person.title)
			if not compact:
				var item:PanelContainer=ui.box(cards,7)
				ui.grow(item)
				var block:VBoxContainer=ui.column(item,1)
				ui.centered(block,person.title,17,ui.GOLD)
				ui.centered(block,person.code+"  ·  "+(person.team if person.team else "未填部门"),12,ui.MUTED)
	winners.text="  ·  ".join(names) if won else session.data.brand.message
	winners.visible=not winners.text.is_empty() and (compact or not won)
	primary.text=action
	primary.disabled=not ready or not stage.can_draw()
	secondary.visible=spin and not stage.saving()
	leave.disabled=stage.busy()
	leave.text="取消" if spin else "返回"
	previous.disabled=not ready or not idle or not session.can_switch()
	following.disabled=previous.disabled
	motion.disabled=not stage.can_select_motion()
	motion.text=Motion.NAMES[stage.motion]+"  ▾"
	wall.disabled=not ready or stage.busy() or not (idle or won)
