extends Control

const Stage=preload("res://scripts/stage.gd")
const Session=preload("res://scripts/event_session.gd")
const Music=preload("res://scripts/music_manager.gd")
const Brand=preload("res://scripts/branding.gd")
const Grades=preload("res://scripts/grades.gd")
const Motion=preload("res://scripts/motion.gd")
const Tilt=preload("res://scripts/touch_motion.gd")
const QualityMenu=preload("res://scripts/touch_quality_menu.gd")

var ui
var session:Session
var music:Music
var stage:=Stage.new()
var feed:=SubViewport.new()
var picture:=TextureRect.new()
var header:HBoxContainer
var event_title:Label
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
var available:=0.
var phase:Label
var primary:Button
var secondary:Button
var quality:Button
var rotate_screen:Button
var audio:Button
var previous:Button
var following:Button
var motion:Button
var wall:Button
var leave:Button
var clean:=false
var restore_hint:Label
var hinted:=false
var tap_id:=-1
var tap_start:=Vector2.ZERO
var moved:=false
var tilt:=Tilt.new()
var tracking:=false
var framed_count:=0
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
	feed.size_2d_override_stretch=true
	feed.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	feed.gui_disable_input=true
	add_child(feed)
	picture.texture=feed.get_texture()
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_SCALE
	picture.mouse_filter=Control.MOUSE_FILTER_STOP
	picture.gui_input.connect(_picture_input)
	add_child(picture)
	header=ui.row(self,5)
	leave=ui.button(header,"返回",back,"flat")
	var brand:Dictionary=session.data.brand
	ui.icon(header,Brand.texture(brand) if brand.logo else ui.MARK,26)
	event_title=ui.label(header,"",14,ui.GOLD)
	quality=_display_button(ui.quality.title()+"画质",select_quality,ui.GOLD,9,23)
	quality.draw.connect(func():
		var tip:=Vector2(quality.size.x-13,quality.size.y*.5)
		var points:=PackedVector2Array([tip+Vector2(-4,-2),tip+Vector2(0,2),tip+Vector2(4,-2)])
		quality.draw_polyline(points,ui.GOLD,1.8,true))
	rotate_screen=_display_button("切横屏",turn_screen,ui.BLUE,31,9)
	rotate_screen.draw.connect(_draw_rotation)
	audio=ui.button(header,"静音",mute,"flat",false,14)
	audio.custom_minimum_size.x=50
	info=ui.column(self,6)
	info.alignment=BoxContainer.ALIGNMENT_CENTER
	# A rotation can shrink the column before refresh replaces the grid with
	# compact results. Release the old minimum once the children relayout.
	info.minimum_size_changed.connect(func():info.size.y=available)
	phase=ui.centered(info,"正在准备舞台",14,ui.MINT)
	var rank:HBoxContainer=ui.row(info,6)
	previous=_arrow(rank,-1)
	name_label=ui.centered(rank,"",21,ui.GOLD)
	following=_arrow(rank,1)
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
	hint=ui.centered(info,"轻触放大  ·  揭晓后倾斜手机或拖动卡牌",13,ui.MUTED)
	actions=ui.row(self)
	secondary=ui.button(actions,"取消",command.bind("close"),"soft")
	secondary.custom_minimum_size.x=66
	primary=ui.button(actions,"准备中",command.bind("draw"),"main",true,17)
	extras=ui.row(self)
	motion=ui.button(extras,"动画",select_motion,"flat",true,14)
	wall=ui.button(extras,"中奖名单",history,"flat",true,14)
	restore_hint=ui.label(self,"轻触恢复操作",12)
	restore_hint.clip_text=false
	restore_hint.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	restore_hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var hint_style:StyleBoxFlat=ui.style(Color("10192dc0"),Color.TRANSPARENT,13,4)
	hint_style.content_margin_left=10
	hint_style.content_margin_right=10
	restore_hint.add_theme_stylebox_override("normal",hint_style)
	restore_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM,Control.PRESET_MODE_MINSIZE,10)
	restore_hint.hide()
	item_rect_changed.connect(layout)
	ui.screen.resized.connect(layout)
	get_window().size_changed.connect(_fit_feed)
	ui.quality.changed.connect(_fit_feed)
	layout()
	feed.add_child(stage)
	ui.quality.attach(stage)
	stage.set_process_input(false)
	stage.hud.hide()
	refresh()

func _display_button(caption:String,action:Callable,ink:Color,left:int,right:int) -> Button:
	var button:Button=ui.button(header,caption,action,"soft",false,14)
	for mode in ["normal","hover","pressed","hover_pressed"]:
		var active:bool=mode in ["pressed","hover_pressed"]
		var amount:=.32 if active else (.19 if mode=="hover" else .1)
		var box:StyleBoxFlat=ui.style(ui.INK.lerp(ink,amount),Color(ink,.85 if active else .55),10,6)
		# Inset only the painted frame. The full 46-unit row stays tappable.
		box.expand_margin_top=-5
		box.expand_margin_bottom=-5
		box.content_margin_left=left
		box.content_margin_right=right
		button.add_theme_stylebox_override(mode,box)
		button.add_theme_color_override("font_color" if mode=="normal" else "font_"+mode+"_color",ink)
	return button

func _draw_rotation():
	# A phone and a quarter-turn arrow, independent of the installed emoji font.
	var center:=Vector2(17,rotate_screen.size.y*.5+3.)
	var side:=Vector2(13,8) if ui.screen.size.x>ui.screen.size.y else Vector2(8,13)
	var phone:StyleBoxFlat=ui.style(Color.TRANSPARENT,ui.BLUE,2)
	phone.draw_center=false
	phone.set_border_width_all(2)
	rotate_screen.draw_style_box(phone,Rect2(center-side*.5,side))
	rotate_screen.draw_arc(center,10.,-PI,-PI*.5,16,ui.BLUE,1.6,true)
	rotate_screen.draw_polyline(PackedVector2Array([center+Vector2(-3,-12.5),
		center+Vector2(0,-10),center+Vector2(-3,-7.5)]),ui.BLUE,1.6,true)

func _arrow(parent:Control,direction:int) -> Button:
	var node:Button=ui.button(parent,"",command.bind("prev" if direction<0 else "next"))
	node.accessibility_name="上一个奖项" if direction<0 else "下一个奖项"
	node.custom_minimum_size=Vector2(46,46)
	# A font's baseline and side bearings need not center a chevron.
	node.draw.connect(func():
		var center:=node.size*.5
		var dx:=direction*4.
		var points:=PackedVector2Array([center+Vector2(-dx,-8),center+Vector2(dx,0),center+Vector2(-dx,8)])
		var ink:=node.get_theme_color("font_disabled_color" if node.disabled else "font_color")
		node.draw_polyline(points,ink,2.6,true)
		for end in [points[0],points[2]]:
			node.draw_circle(end,1.3,ink,true,-1.,true))
	return node

func _picture_input(event:InputEvent):
	# Only a release near the press toggles the picture. Ignore the duplicate
	# mouse stream Godot generates for a touchscreen.
	if event.device==InputEvent.DEVICE_ID_EMULATION:
		return
	var touch:=event is InputEventScreenTouch or event is InputEventScreenDrag
	var id:int=event.index if touch else -2
	if event is InputEventScreenDrag or event is InputEventMouseMotion:
		if id!=tap_id:
			return
		var offset:Vector2=event.position-tap_start
		moved=moved or offset.length()>=ui.DRAG_THRESHOLD
		if moved and tracking:
			tilt.drag(offset,picture.size)
	elif event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		if event.pressed:
			restore_hint.hide()
			tilt.release()
			tap_id=id if tap_id==-1 else -1
			tap_start=event.position
			moved=false
		elif tap_id==id:
			tilt.release()
			tap_id=-1
			if not moved and not event.canceled and tap_start.distance_to(event.position)<ui.DRAG_THRESHOLD:
				zoom()

func reset_tilt():
	tap_id=-1
	tilt.reset()
	stage.collection.tilt=Vector2.ZERO

func turn_screen():
	reset_tilt()
	ui.orient(ui.AppOrientation.PORTRAIT if ui.screen.size.x>ui.screen.size.y else ui.AppOrientation.LANDSCAPE)

func _winner_count() -> int:
	if stage.state==Stage.Mode.RESET:
		return stage.collection.active_cards.size()
	return session.current.size() if session.data.pending else 0

func _fit_feed():
	var target:=picture.size
	if target.x<=0 or target.y<=0:
		return
	# Expand the camera and sky to the actual aspect. Keep the reveal within
	# the centered portion clear of either cutout edge. In portrait, avoid
	# reserving four seats for a single winner.
	var usable:=target
	var frame:=Vector2(1920,1080)
	if clean:
		var edges:Vector4i=ui.insets
		usable-=2.*Vector2(maxi(edges.x,edges.z),maxi(edges.y,edges.w))
	if stage.collection.portrait_grid:
		frame=stage.collection.GRID_FRAME
	elif clean and usable.y>usable.x and framed_count>0:
		frame.x=clampf(480.*framed_count+240.,840.,1920.)
	var scale:=maxf(frame.x/maxf(1.,usable.x),frame.y/maxf(1.,usable.y))
	feed.size_2d_override=Vector2i((target*scale).round())
	feed.size=ui.quality.render_size(target,ui.screen.size,get_window().size)
	if stage.is_node_ready():
		# An inset alone can change the camera frame without resizing the texture.
		stage.layout_stage()
		stage.collection.spread=clampf(usable.x*scale/1920.,1.,stage.collection.spread)

func layout():
	reset_tilt()
	framed_count=_winner_count()
	var landscape:bool=ui.screen.size.x>ui.screen.size.y
	event_title.text=(session.data.brand.name+"  ·  " if size.x>=520 else "")+session.data.title
	rotate_screen.text="切竖屏" if landscape else "切横屏"
	stage.collection.portrait_grid=not landscape and framed_count==4
	# A side cutout can bring a 4:3 tablet below an aspect-ratio threshold.
	# Keep the split view whenever both the preview and the actions fit.
	var wide:=size.x>size.y and size.x>=460.
	header.position=Vector2(20,14)
	header.size=Vector2(size.x-40,46)
	var width:=clampf(size.x*.31,224.,305.) if wide else size.x-32
	var left:=size.x-width-20 if wide else 16.
	var bottom:=size.y-16.
	extras.position=Vector2(left,bottom-46)
	extras.size=Vector2(width,46)
	actions.position=Vector2(left,bottom-104)
	actions.size=Vector2(width,54)
	var top:=66.
	if clean:
		# Only the picture bleeds past the safe container. The hint, sheets
		# and all interactive controls keep the system insets.
		picture.position=-position
		picture.size=ui.screen.size
	elif wide:
		picture.position=Vector2(0,top)
		picture.size=Vector2(left-10,size.y-top-8)
	else:
		picture.position=Vector2(0,top)
		var space:=actions.position.y-top-6
		var reserve:=316. if space>=316.+168. else 158.
		if stage.collection.portrait_grid:
			# Give the cards the height of a portrait stage. The controls
			# below still list each winner when the picture is a preview.
			reserve=238. if space>=630. else (178. if space>=430. else 122.)
			picture.size=Vector2(size.x,minf(size.x*1.38,maxf(72.,space-reserve)))
		else:
			picture.size=Vector2(size.x,minf(size.x*.5625,maxf(72.,space-reserve)))
		top+=picture.size.y
	_fit_feed()
	info.position=Vector2(left,top)
	available=actions.position.y-top-6
	info.size=Vector2(width,available)
	# Fit the two-by-two results on a 16:9 phone. Use the compact
	# readout only in landscape or when system insets leave too little room.
	compact=wide or available<(178 if stage.collection.portrait_grid else 316)
	info.add_theme_constant_override("separation",4 if compact or available<360 else 12)
	last.clear()
	for control in [header,info,extras,actions]:
		control.visible=not clean

func zoom():
	clean=not clean
	layout()
	ui.toast.dismiss()
	if clean and not hinted:
		hinted=true
		restore_hint.show()
		var fade:=create_tween()
		fade.tween_interval(.62)
		fade.tween_property(restore_hint,"modulate:a",0.,.18)
		fade.tween_callback(restore_hint.hide)
	else:
		restore_hint.hide()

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

func select_quality():
	QualityMenu.new().open(ui,quality,_set_quality)

func _set_quality(index:int):
	var issue:String=ui.quality.select(index)
	quality.text=ui.quality.title()+"画质"
	ui.close_sheet()
	if issue:
		ui.report(issue)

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

func _process(dt):
	refresh()
	if stage.galaxy.ready_for_show:
		ui.quality.sample(dt)
	var settled:bool=stage.done() and not stage.busy() and not stage.leaving and not ui.sheet
	if settled!=tracking:
		tracking=settled
		reset_tilt()
	if tracking:
		stage.collection.tilt=tilt.update(dt)

func refresh():
	if framed_count!=_winner_count():
		layout()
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
	var grid:bool=stage.collection.portrait_grid
	note.visible=available>=(238 if grid else 158) and (compact or not p.gift.is_empty())
	stats.visible=not compact and not grid
	progress.visible=compact and available>=134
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
				var small:bool=grid and available<238
				var item:PanelContainer=ui.box(cards,5 if small else 7)
				ui.grow(item)
				var block:Container=ui.row(item,4) if small else ui.column(item,1)
				ui.centered(block,person.title,17,ui.GOLD)
				var detail:String=person.code if small else person.code+"  ·  "+(person.team if person.team else "未填部门")
				ui.centered(block,detail,12,ui.MUTED)
	# Break between names, never in the middle of a winner's name.
	var line:String="  ·  ".join(names) if won else session.data.brand.message
	var pt:=18
	if compact and won:
		pt=Brand.fit(winners.get_theme_font("font"),line,18,info.size.x-2.)
		if pt<18 and available>=184 and names.size()>2:
			line="  ·  ".join(names.slice(0,2))+"\n"+"  ·  ".join(names.slice(2))
			pt=18
	winners.add_theme_font_size_override("font_size",maxi(pt,14))
	winners.text=line
	winners.visible=not winners.text.is_empty() and (compact or not won) and (won or available>=158)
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
