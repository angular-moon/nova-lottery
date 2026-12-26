extends "res://scripts/desk_style.gd"

# A child of the HUD so the reveal can fade the stage labels independently.
const Music=preload("res://scripts/music_manager.gd")
const Quality=preload("res://scripts/quality.gd")
var manager:Music
var quality:Quality
var speaker:Button
var expand:Button
var panel:=Panel.new()
var status:Label
var switches:Dictionary
var sliders:Dictionary
var levels:Dictionary
var stage
var motion_buttons:Array[Button]=[]
var motion_hint:Label
var quality_buttons:Array[Button]=[]
var quality_hint:Label

func setup(owner_stage):
	stage=owner_stage
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	host=self
	regular.font_names=stage.font.font_names
	bold.font_names=regular.font_names
	bold.font_weight=700
	speaker=tool(358,"audio",stage.command.bind("audio"))
	speaker.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
	speaker.tooltip_text="全部静音  M"
	panel.hide()
	add_child(panel)
	expand=tool(276,"mix",toggle)
	expand.tooltip_text="现场设置 · 抽奖动画、舞台画质和现场调音" if manager else "现场设置 · 抽奖动画"
	panel.add_theme_stylebox_override("panel",style(Color("0c142dfc"),Color("536384"),22))
	panel.position=Vector2(0,78)
	var offset:=143 if quality else 0
	panel.size=Vector2(500,offset+(358 if manager else 144))
	host=panel
	add_motions()
	if quality:
		add_quality()
	if not manager:
		return
	stroke(26,144+offset,448)
	caption("现场调音",26,157+offset,150,44,25,WHITE,true)
	status=caption("",181,157+offset,293,44,20,SUB,false,HORIZONTAL_ALIGNMENT_RIGHT)
	add_channel("music","音乐",211+offset)
	add_channel("sfx","音效",280+offset)
	manager.mix_changed.connect(refresh)
	refresh()

func choice_button(group:ButtonGroup,title:String,x:int,y:int,width:int,callback:Callable) -> Button:
	var button:=action(title,x,y,width,54,callback,"ghost",20)
	button.focus_mode=Control.FOCUS_NONE
	button.toggle_mode=true
	button.button_group=group
	var active:=style(GOLD,Color("ffe5b0"),12)
	button.add_theme_stylebox_override("pressed",active)
	button.add_theme_stylebox_override("hover_pressed",active)
	button.add_theme_color_override("font_pressed_color",INK)
	button.add_theme_color_override("font_hover_pressed_color",INK)
	return button

func add_motions():
	caption("抽奖动画",26,15,150,44,25,WHITE,true)
	motion_hint=caption("",181,15,293,44,20,SUB,false,HORIZONTAL_ALIGNMENT_RIGHT)
	var group:=ButtonGroup.new()
	for i in stage.Motion.NAMES.size():
		var choice:=choice_button(group,stage.Motion.NAMES[i],26+114*i,68,106,stage.select_motion.bind(i))
		if stage.session:
			choice.tooltip_text="临时切换本奖项动画，切换奖项后恢复预设"
		motion_buttons.append(choice)

func add_quality():
	stroke(26,144,448)
	caption("舞台画质",26,157,150,44,25,WHITE,true)
	quality_hint=caption("",181,157,293,44,20,SUB,false,HORIZONTAL_ALIGNMENT_RIGHT)
	var group:=ButtonGroup.new()
	quality_buttons.append(choice_button(group,"原画",26,211,220,select_quality.bind(false)))
	quality_buttons.append(choice_button(group,"流畅",254,211,220,select_quality.bind(true)))
	quality_buttons[0].tooltip_text="使用原始 3D 渲染分辨率"
	quality_buttons[1].tooltip_text="降低 3D 渲染分辨率，保留完整动画"
	quality.changed.connect(sync_quality)
	sync_quality()

func sync_quality():
	quality_buttons[0].set_pressed_no_signal(not quality.smooth)
	quality_buttons[1].set_pressed_no_signal(quality.smooth)
	quality_hint.text="低配电脑推荐「流畅」"
	quality_hint.add_theme_color_override("font_color",SUB)

func select_quality(smooth:bool):
	if quality.select(smooth):
		quality_hint.text="已切换，未能保存到本机"
		quality_hint.add_theme_color_override("font_color",GOLD)

func sync_motion():
	var locked:bool=not stage.can_select_motion()
	if motion_buttons[stage.motion].button_pressed and motion_buttons[0].disabled==locked:
		return
	motion_hint.text="本轮已锁定" if locked else "A 切换   ·   Shift+A 反向"
	for i in motion_buttons.size():
		var choice:=motion_buttons[i]
		var active:bool=i==stage.motion
		choice.set_pressed_no_signal(active)
		choice.disabled=locked
		if locked:
			choice.add_theme_stylebox_override("disabled",choice.get_theme_stylebox("pressed" if active else "normal"))
			choice.add_theme_color_override("font_disabled_color",INK if active else DIM)

func tool(x:int,key:String,callback:Callable) -> Button:
	var button:=action("",x,0,60,60,callback)
	button.focus_mode=Control.FOCUS_NONE
	button.icon=Art.texture(key)
	button.expand_icon=true
	button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for state in ["normal","hover","pressed"]:
		var hover:bool=state!="normal"
		var bg:=Color(WHITE,.17 if hover else .05)
		var ring:=style(bg,Color(WHITE,.5 if hover else .28),30)
		ring.set_border_width_all(2)
		ring.content_margin_left=14
		ring.content_margin_right=14
		button.add_theme_stylebox_override(state,ring)
	return button

func add_channel(key:String,title:String,y:int):
	var button:=action("",26,y,127,54,manager.command.bind(key),"ghost",22)
	button.focus_mode=Control.FOCUS_NONE
	button.tooltip_text="切换"+title+("  B" if key=="music" else "")
	switches[key]=button
	var slider:=volume_control(0,174,y+5,217,func(value): manager.set_volume(key,int(value)))
	slider.focus_mode=Control.FOCUS_NONE
	slider.tooltip_text=title+"音量"
	sliders[key]=slider
	levels[key]=caption("",397,y,77,54,23,WHITE,true,HORIZONTAL_ALIGNMENT_RIGHT)

func refresh():
	speaker.icon=Art.texture("mute" if manager.muted else "audio")
	speaker.self_modulate=RED if manager.muted else Color.WHITE
	speaker.tooltip_text="取消静音  M" if manager.muted else "全部静音  M"
	status.text="全部静音  ·  M 恢复" if manager.muted else ("人声优先  ·  20%" if manager.voice_priority else "M  全部静音")
	status.add_theme_color_override("font_color",RED if manager.muted else SUB)
	update_channel("music","音乐",manager.music_on(),manager.settings.music_volume)
	update_channel("sfx","音效",manager.settings.sfx_enabled,manager.settings.sfx_volume)

func update_channel(key:String,title:String,on:bool,volume:int):
	switches[key].text=title+("  开" if on else "  关")
	switches[key].self_modulate=MINT if on else SUB
	sliders[key].set_value_no_signal(volume)
	levels[key].text="%d%%"%volume

func toggle():
	panel.visible=not panel.visible
	if panel.visible:
		sync_motion()
	expand.self_modulate=GOLD if panel.visible else Color.WHITE

func dismiss_outside(point:Vector2) -> bool:
	for control in [panel,speaker,expand]:
		if control.get_global_rect().has_point(point):
			return false
	toggle()
	return true
