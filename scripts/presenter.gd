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
var motion:Button
var song:Label
var volume:Label
var quieter:Button
var louder:Button
var music:Button
var sfx:Button
var sfx_volume:Label
var sfx_quieter:Button
var sfx_louder:Button
var voice:Button
var mute:Button
var cover:Button
var preview_button:Button
var back:Button
var fullscreen:Button

func _ready():
	init_style()
	brand_header(stage.session.data.brand,"现场导播台",254,33)
	var badge:="彩排模式" if stage.session.rehearsal else "正式活动"
	caption(badge,682,47,170,57,24,GOLD if stage.session.rehearsal else MINT,true)
	pairing=caption("",1060,47,296,57,22,SUB,false,HORIZONTAL_ALIGNMENT_RIGHT)
	action("投影与遥控",1393,45,209,59,app.settings)
	back=action("返回控制台   F2",1621,45,208,59,send.bind("console"),"ghost",21)
	live=caption("",95,145,334,54,24,MINT,true)
	song=caption("",444,145,265,54,21,SUB)
	song.mouse_filter=Control.MOUSE_FILTER_PASS
	output=caption("",718,145,232,54,22,SUB,false,HORIZONTAL_ALIGNMENT_RIGHT)
	fullscreen=action("",971,145,244,54,app.output.toggle_fullscreen,"ghost",21)
	slab(93,213,1124,634,FIELD,EDGE,4)
	preview.texture=app.output.feed.get_texture()
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.mouse_filter=Control.MOUSE_FILTER_IGNORE
	place(preview,95,215,1120,630)
	cover=action("切至待场",95,863,268,56,app.toggle_cover,"gold",22)
	wall=action("中奖名单   H",379,863,268,56,send.bind("history"),"ghost",22)
	motion=action("",663,863,268,56,send.bind("motion"),"ghost",22)
	motion.tooltip_text="抽奖开始前点击或按 A 切换动画，Shift+A 切回上一种"
	preview_button=action("本屏预览   F8",947,863,268,56,app.toggle_preview,"ghost",22)
	music=action("",95,935,150,54,send.bind("music"),"ghost",21)
	quieter=action("−",255,935,52,54,send.bind("music_down"),"ghost",24)
	quieter.tooltip_text="降低音乐音量"
	volume=caption("",307,935,76,54,22,WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)
	louder=action("+",383,935,52,54,send.bind("music_up"),"ghost",24)
	louder.tooltip_text="提高音乐音量"
	sfx=action("",463,935,130,54,send.bind("sfx"),"ghost",21)
	sfx_quieter=action("−",603,935,52,54,send.bind("sfx_down"),"ghost",24)
	sfx_quieter.tooltip_text="降低音效音量"
	sfx_volume=caption("",655,935,76,54,22,WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)
	sfx_louder=action("+",731,935,52,54,send.bind("sfx_up"),"ghost",24)
	sfx_louder.tooltip_text="提高音效音量"
	voice=action("",811,935,188,54,send.bind("voice"),"ghost",21)
	voice.tooltip_text="人声优先时，音乐降到原音量的 20%，保留舞台音效"
	mute=action("",1015,935,200,54,send.bind("audio"),"ghost",21)
	slab(1254,159,575,830)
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

func refresh_audio():
	var manager=app.music
	var enabled:bool=manager.settings.enabled
	var level:int=manager.settings.music_volume
	var title:String=manager.current_title()
	song.text="音乐  ·  "+(title if title else "暂无播放") if enabled else "背景音乐已关闭"
	song.tooltip_text=song.text
	volume.text="%d%%"%level
	quieter.disabled=level<=0
	louder.disabled=level>=100
	music.text="暂停音乐   B" if manager.music_on() else "开启音乐   B"
	music.self_modulate=Color.WHITE if manager.music_on() else GOLD
	sfx.text="关闭音效" if manager.settings.sfx_enabled else "开启音效"
	sfx.self_modulate=Color.WHITE if manager.settings.sfx_enabled else GOLD
	sfx_volume.text="%d%%"%manager.settings.sfx_volume
	sfx_quieter.disabled=manager.settings.sfx_volume<=0
	sfx_louder.disabled=manager.settings.sfx_volume>=100
	voice.text="恢复音量   V" if manager.voice_priority else "人声优先   V"
	voice.self_modulate=GOLD if manager.voice_priority else Color.WHITE
	voice.disabled=not enabled
	mute.text="取消静音   M" if manager.muted else "全部静音   M"
	mute.self_modulate=RED if manager.muted else Color.WHITE

func refresh():
	var frame:=stage.get_viewport().get_visible_rect().size
	var ratio:=minf(preview.size.x/frame.x,preview.size.y/frame.y)
	var point:=(preview.get_local_mouse_position()-preview.size*.5)/ratio
	stage.preview_mouse=point+Vector2(960,540) if Rect2(-frame*.5,frame).has_point(point) else Vector2(-1,-1)
	var off:bool=app.output.screen==null
	var paused:bool=app.output.covered
	var ready:=stage.galaxy.ready_for_show and not stage.pending_replay
	var history:=stage.collection.history
	var session:=stage.session
	var pool:=stage.pool
	var i:=pool.prize
	var spec:Dictionary=session.data.prizes[i]
	var count:int=session.counts[i]
	var shade:=Color(Grades.METALS[pool.tier])
	fullscreen.text="退出观众全屏  F10" if app.output.fullscreen() else "观众全屏  F10"
	fullscreen.disabled=off
	pairing.text="手机已连接" if app.phone.connected_recently() else ("等待手机连接" if app.phone.url else "手机遥控未开启")
	pairing.add_theme_color_override("font_color",MINT if app.phone.connected_recently() else SUB)
	output.text=app.output.label_for(app.output.mode) if not off else "请重新选择投影设备"
	live.text="●   观众画面" if not paused and not off else ("●   输出已断开" if off else "●   待场中    /    仅本机预览")
	live.add_theme_color_override("font_color",RED if off else (GOLD if paused else MINT))
	state_text.text="本档候选 %d 人    ·    已中奖 %d 人次"%[pool.remaining.size(),pool.records.size()]
	rank.text=Grades.RARITY[pool.tier]+"   /   "+Grades.effect_name(pool.tier,stage.library.fanren)
	rank.add_theme_color_override("font_color",shade)
	prize.text=spec.name
	gift.text=spec.gift if spec.gift else session.data.title
	counts.text="本档已抽   %d / %d"%[count,spec.quota]
	batch.text="本轮  %d  人"%(session.current.size() if session.data.pending else session.next_count())
	progress.visible=count>0
	progress.size.x=473.*count/maxi(1,spec.quota)
	refresh_audio()
	wall.text="关闭名单   H" if history else "中奖名单   H"
	cover.text="重新连接" if off else ("恢复直播" if paused else "切至待场")
	preview_button.text="本屏接管   F8" if off else "本屏预览   F8"
	var allowed:Dictionary=app.controls()
	cover.disabled=not off and not allowed.cover
	wall.disabled=not allowed.history
	motion.text="动画  ·  "+Stage.Motion.NAMES[stage.motion]+"    A"
	motion.disabled=not allowed.motion
	back.disabled=not allowed.console
	prev.text="上一页" if history else "上一档"
	next.text="下一页" if history else "下一档"
	prev.disabled=not allowed.prev
	next.disabled=not allowed.next
	var can_draw:=stage.can_draw()
	var top:="开始抽奖"
	var hint:="按空格键开始抽奖"
	if history:
		top="中奖名单   %d / %d"%[stage.collection.page+1,ceili(pool.records.size()/4.)]
		hint="左右键翻页，H 返回舞台"
	elif not ready:
		top="准备舞台中"
	elif stage.show_save_notice():
		top="正在保存"
		hint="请等待本轮结果保存完成"
	elif stage.state==Stage.Mode.SPIN:
		top="锁定并揭晓"
	elif stage.busy() and not stage.saving():
		top="正在揭晓" if stage.state!=Stage.Mode.RESET else "正在进入下一轮"
		hint="请等待动画完成"
	elif stage.done():
		top="下一轮"
		hint="按空格确认本轮并继续"
	elif not can_draw:
		top="无人可抽" if session.left(i)>0 else "已抽完"
		hint="请切换奖项或返回控制台"
	start.text=top
	start.disabled=not allowed.draw
	cancel.visible=allowed.cancel
	prompt.visible=not cancel.visible
	prompt.text="请重新连接，或按 F8 用本屏接管" if off else ("待场中，恢复直播后可操作" if paused else hint)
