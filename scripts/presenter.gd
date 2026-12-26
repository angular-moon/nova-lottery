extends "res://scripts/desk_style.gd"

const Stage=preload("res://scripts/stage.gd")
var app
var stage:Stage
var preview:=TextureRect.new()
var live:Label
var pairing:Label
var output:Label
var state_text:Label
var prize:Label
var rank:Label
var gift:Label
var counts:Label
var batch:Label
var progress:Panel
var prompt:Label
var start:Button
var cancel:Button
var prev:Button
var next:Button
var wall:Button
var mute:Button
var cover:Button
var back:Button

func _ready():
	init_style()
	ornament(137,76,logo)
	caption("N O V A",194,43,204,64,40,GOLD,true)
	slab(392,57,1,36,Color("566384"),Color.TRANSPARENT,0)
	caption("现场导播台",430,47,254,57,33,WHITE,true)
	var badge:="彩排模式" if stage.session.rehearsal else "正式活动"
	caption(badge,682,47,170,57,24,GOLD if stage.session.rehearsal else MINT,true)
	pairing=caption("",1060,47,296,57,22,SUB,false,HORIZONTAL_ALIGNMENT_RIGHT)
	action("投影与遥控",1393,45,209,59,app.settings)
	back=action("返回控制台   F2",1621,45,208,59,send.bind("console"),"ghost",21)
	stroke(95,131,1734)
	live=caption("",95,164,457,58,24,MINT,true)
	output=caption("",555,164,658,58,22,SUB,false,HORIZONTAL_ALIGNMENT_RIGHT)
	slab(93,237,1124,634,FIELD,EDGE,4)
	preview.texture=app.output.feed.get_texture()
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.mouse_filter=Control.MOUSE_FILTER_IGNORE
	place(preview,95,239,1120,630)
	cover=action("切至待场",94,908,254,68,app.toggle_cover,"gold",23)
	wall=action("中奖收藏   H",364,908,275,68,send.bind("history"),"ghost",23)
	mute=action("关闭音效   M",655,908,275,68,send.bind("audio"),"ghost",23)
	action("本屏预览   F8",946,908,269,68,app.toggle_preview,"ghost",23)
	slab(1254,176,575,800)
	state_text=caption("",1303,213,475,49,24,SUB,true)
	stroke(1303,282,477)
	rank=caption("",1305,313,473,49,24,GOLD,true,HORIZONTAL_ALIGNMENT_CENTER)
	prize=caption("",1277,371,530,85,51,WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)
	gift=caption("",1285,470,516,55,24,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
	prev=action("上一档",1303,556,223,61,send.bind("prev"),"ghost",22)
	next=action("下一档",1555,556,224,61,send.bind("next"),"ghost",22)
	counts=caption("",1303,650,301,50,22,SUB)
	batch=caption("",1570,650,210,50,23,WHITE,true,HORIZONTAL_ALIGNMENT_RIGHT)
	slab(1304,712,473,7,EDGE,Color.TRANSPARENT,3)
	progress=slab(1304,712,0,7,GOLD,Color.TRANSPARENT,3)
	start=action("",1303,764,476,92,send.bind("draw"),"primary",31)
	cancel=action("取消本轮    Esc",1303,884,476,59,send.bind("close"),"text",22)
	prompt=caption("",1285,882,515,61,21,SUB,false,HORIZONTAL_ALIGNMENT_CENTER)
	refresh()

func send(key:String):
	app.command(key)

func _process(_dt):
	if is_visible_in_tree() and is_instance_valid(stage):
		refresh()

func refresh():
	var point:=preview.get_local_mouse_position()
	stage.preview_mouse=point*1920./1120. if Rect2(Vector2.ZERO,preview.size).has_point(point) else Vector2(-1,-1)
	var off:bool=app.output.screen==null
	var paused:bool=app.output.covered
	var ready:=stage.galaxy.ready_for_show and not stage.pending_replay
	var history:=stage.collection.history
	var session:=stage.session
	var pool:=stage.pool
	var i:=pool.prize
	var spec:Dictionary=session.data.prizes[i]
	var count:int=session.counts[i]
	var shade:=Color(Grades.METALS[i])
	pairing.text="手机已连接" if app.phone.connected_recently() else ("等待手机连接" if app.phone.url else "手机遥控未开启")
	pairing.add_theme_color_override("font_color",MINT if app.phone.connected_recently() else SUB)
	output.text=app.output.label_for(app.output.mode) if not off else "请重新选择投影设备"
	live.text="●   观众画面" if not paused and not off else ("●   输出已断开" if off else "●   待场中    /    仅本机预览")
	live.add_theme_color_override("font_color",RED if off else (GOLD if paused else MINT))
	state_text.text="本档候选 %d 人    ·    已中奖 %d 人次"%[pool.remaining.size(),pool.records.size()]
	rank.text=Grades.RARITY[i]+"   /   "+Grades.NAMES[i]
	rank.add_theme_color_override("font_color",shade)
	prize.text=spec.name
	gift.text=spec.gift if spec.gift else session.data.title
	counts.text="本档已抽   %d / %d"%[count,spec.quota]
	batch.text="本轮  %d  人"%(session.current.size() if session.data.pending else session.next_count())
	progress.visible=count>0
	progress.size.x=473.*count/maxi(1,spec.quota)
	mute.text="打开音效   M" if stage.sound.muted else "关闭音效   M"
	mute.disabled=off or paused or history or not ready
	wall.text="关闭收藏   H" if history else "中奖收藏   H"
	cover.text="重新连接" if off else ("恢复直播" if paused else "切至待场")
	var blocked:=paused or off or not ready
	var resting:=stage.idle() or stage.done()
	cover.disabled=not off and not (paused or resting)
	wall.disabled=blocked or not resting or not pool.records
	back.disabled=not ready or not resting or history
	prev.text="上一页" if history else "上一档"
	next.text="下一页" if history else "下一档"
	prev.disabled=blocked or (stage.collection.page==0 if history else not stage.idle())
	next.disabled=blocked or ((stage.collection.page+1)*4>=pool.records.size() if history else not stage.idle())
	var can:=not blocked and not history
	var top:="开始抽奖"
	var hint:="按空格键开始抽奖"
	if history:
		top="正在展示收藏"
		hint="左右键翻页，H 返回舞台"
	elif not ready:
		top="准备舞台中"
	elif stage.state==Stage.Mode.SPIN:
		top="锁定并揭晓"
		can=can and stage.age>=.5
	elif stage.busy():
		top="正在揭晓" if stage.state!=Stage.Mode.RESET else "正在进入下一轮"
		hint="请等待动画完成"
		can=false
	elif stage.done():
		top="下一轮"
		hint="按空格确认本轮并继续"
		can=can and stage.age>=.32
	elif not session.next_count():
		top="无人可抽" if session.left(i)>0 else "已抽完"
		hint="请切换奖项或返回控制台"
		can=false
	start.text=top
	start.disabled=not can
	cancel.visible=stage.state==Stage.Mode.SPIN and not blocked
	prompt.visible=not cancel.visible
	prompt.text="请重新连接，或按 F8 用本屏接管" if off else ("待场中，恢复直播后可操作" if paused else hint)
