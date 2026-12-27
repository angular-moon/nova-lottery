extends Node

# The desk and each editor keep independent scroll positions. All dimensions
# below are logical units on a 412-unit short edge, including in landscape.
const GOLD:=Color("ffdb91")
const PEARL:=Color("f1f5ff")
const MUTED:=Color("a5b7d8")
const MINT:=Color("7eedd2")
const RED:=Color("ff979e")
const BLUE:=Color("a4ceff")
const INK:=Color("10192d")
const CARD:=Color("142340")
const EDGE:=Color("2b4063")
const FIELD:=Color("0b162f")
const MARK:=preload("res://art/nova.svg")
var screen:=Control.new()
var safe:=MarginContainer.new()
var desk:VBoxContainer
var head:HBoxContainer
var body:VBoxContainer
var bar:HBoxContainer
var sheet:PanelContainer
var fields:VBoxContainer
var submit:Button
var toast:PanelContainer
var notice_id:=0
var keyboard_height:=-1
var glow:=GradientTexture2D.new()
var unchecked:ImageTexture

func setup_ui():
	get_tree().quit_on_go_back=false
	get_window().content_scale_size=Vector2i(412,412)
	glow.fill=GradientTexture2D.FILL_RADIAL
	glow.fill_from=Vector2(.5,.5)
	glow.fill_to=Vector2(1.,.5)
	glow.gradient=Gradient.new()
	glow.gradient.colors=PackedColorArray([Color("26396a"),Color("090f21")])
	glow.width=256
	glow.height=256
	var square:=Image.create_empty(18,18,false,Image.FORMAT_RGBA8)
	square.fill(MUTED)
	square.fill_rect(Rect2i(2,2,14,14),FIELD)
	unchecked=ImageTexture.create_from_image(square)
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.draw.connect(_paint)
	screen.resized.connect(_resize)
	screen.add_child(safe)
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_resize()

func _paint():
	var s:=screen.size
	screen.draw_rect(Rect2(Vector2.ZERO,s),Color("090f21"))
	# Soft light behind the wordmark, a small star field above the desk.
	screen.draw_texture_rect(glow,Rect2(s.x*.73-432,-477,864,864),false)
	var rng:=RandomNumberGenerator.new()
	rng.seed=42
	for i in 65:
		screen.draw_circle(Vector2(rng.randf()*s.x,rng.randf()*260.),rng.randf_range(.35,1.1),Color(.8,.88,1.,rng.randf_range(.15,.64)))

func _resize():
	screen.queue_redraw()
	keyboard_height=-1
	update_keyboard()

func update_keyboard():
	var height:=maxi(0,DisplayServer.virtual_keyboard_get_height()) if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else 0
	if height==keyboard_height:
		return
	keyboard_height=height
	var margin:=Vector4i(0,0,0,0)
	var pixels:=get_window().size
	if OS.get_name()=="Android" and pixels.x>0 and pixels.y>0:
		var scale:=screen.size/Vector2(pixels)
		var area:=DisplayServer.get_display_safe_area()
		if area.has_area():
			margin.x=ceili(area.position.x*scale.x)
			margin.y=ceili(area.position.y*scale.y)
			margin.z=ceili((pixels.x-area.end.x)*scale.x)
			margin.w=ceili((pixels.y-area.end.y)*scale.y)
		margin.w=maxi(margin.w,ceili(height*scale.y))
	pad(safe,maxi(margin.x,0),maxi(margin.y,0),maxi(margin.z,0),maxi(margin.w,0))
	if height>0:
		var focused:=get_viewport().gui_get_focus_owner()
		if focused:
			var node:=focused.get_parent()
			while node and not node is ScrollContainer:
				node=node.get_parent()
			if node:
				node.call_deferred("ensure_control_visible",focused)

func style(tint:Color,edge:=Color.TRANSPARENT,radius:=14,inset:=0) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=tint
	box.set_corner_radius_all(radius)
	if edge.a>0:
		box.border_color=edge
		box.set_border_width_all(1)
	box.set_content_margin_all(inset)
	return box

func pad(node:MarginContainer,left:int,top:int,right:int,bottom:int):
	node.add_theme_constant_override("margin_left",left)
	node.add_theme_constant_override("margin_top",top)
	node.add_theme_constant_override("margin_right",right)
	node.add_theme_constant_override("margin_bottom",bottom)

func clear(node:Node):
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func row(parent:Node,gap:=8) -> HBoxContainer:
	var node:=HBoxContainer.new()
	node.add_theme_constant_override("separation",gap)
	parent.add_child(node)
	return node

func column(parent:Node,gap:=8) -> VBoxContainer:
	var node:=VBoxContainer.new()
	node.add_theme_constant_override("separation",gap)
	parent.add_child(node)
	return node

func grow(node:Control):
	node.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func box(parent:Node,inset:=12,tint:=CARD) -> PanelContainer:
	var node:=PanelContainer.new()
	node.add_theme_stylebox_override("panel",style(tint,EDGE,16,inset))
	parent.add_child(node)
	return node

func label(parent:Node,caption:String,pt:=15,color:=PEARL,wrap:=false) -> Label:
	var node:=Label.new()
	node.text=caption
	node.add_theme_font_size_override("font_size",pt)
	node.add_theme_color_override("font_color",color)
	if wrap:
		node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	else:
		node.clip_text=true
		node.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	grow(node)
	parent.add_child(node)
	return node

func centered(parent:Node,caption:String,pt:=15,color:=PEARL) -> Label:
	var node:=label(parent,caption,pt,color)
	node.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return node

func icon(parent:Node,texture:Texture2D,side:=36) -> TextureRect:
	var view:=TextureRect.new()
	view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.custom_minimum_size=Vector2.ONE*side
	view.texture=texture
	parent.add_child(view)
	return view

func decorate(node:Button,kind:String,pt:=15):
	var bg:Color={"main":GOLD,"flat":Color.TRANSPARENT,"link":Color.TRANSPARENT,"danger":Color("462435"),"item":CARD}.get(kind,Color("203454"))
	var ink:Color={"main":INK,"link":GOLD,"danger":RED,"flat":BLUE}.get(kind,PEARL)
	var border:=EDGE if kind in ["item","soft"] else Color.TRANSPARENT
	var inset:=4 if kind in ["link","flat"] else 10
	for mode in ["normal","hover","pressed","disabled","hover_pressed"]:
		var tint:=bg
		if mode in ["pressed","hover_pressed"]:
			tint=bg.lerp(Color("678bd2"),.4)
		elif mode=="disabled":
			tint.a*=.35
		var panel:=style(tint,border,13,6)
		panel.content_margin_left=inset
		panel.content_margin_right=inset
		node.add_theme_stylebox_override(mode,panel)
		node.add_theme_color_override("font_"+mode+"_color" if mode!="normal" else "font_color",Color(ink,.55) if mode=="disabled" else ink)
	node.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	node.add_theme_font_size_override("font_size",pt)
	node.custom_minimum_size.y=46
	node.focus_mode=Control.FOCUS_NONE

func button(parent:Node,caption:String,action:Callable,kind:="soft",expand:=false,pt:=15) -> Button:
	var node:=Button.new()
	node.text=caption
	decorate(node,kind,pt)
	if expand:
		grow(node)
		node.clip_text=true
	if action.is_valid():
		node.pressed.connect(action)
	parent.add_child(node)
	return node

func entry(parent:Node,value:String,hint:String,limit:int,numeric:=false) -> LineEdit:
	var input:=LineEdit.new()
	input.text=value
	input.placeholder_text=hint
	input.max_length=limit
	input.custom_minimum_size=Vector2(0,48)
	input.expand_to_text_length=false
	input.add_theme_stylebox_override("normal",style(FIELD,EDGE,12,10))
	input.add_theme_stylebox_override("focus",style(FIELD,GOLD,12,10))
	input.add_theme_color_override("font_color",PEARL)
	input.add_theme_font_size_override("font_size",16)
	if numeric:
		input.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER
	input.text_submitted.connect(func(_text):input.release_focus())
	grow(input)
	parent.add_child(input)
	return input

func group(parent:Node,title:String) -> VBoxContainer:
	var node:=column(parent,5)
	grow(node)
	label(node,title,14,MUTED)
	return node

func toggle(parent:Node,caption:String,enabled:bool) -> CheckBox:
	var node:=CheckBox.new()
	node.text=caption
	node.button_pressed=enabled
	node.custom_minimum_size.y=46
	node.clip_text=true
	node.add_theme_font_size_override("font_size",15)
	node.add_theme_constant_override("h_separation",10)
	node.add_theme_icon_override("unchecked",unchecked)
	node.add_theme_color_override("font_color",PEARL)
	parent.add_child(node)
	return node

func select(parent:Node,options:Array,index:int) -> OptionButton:
	var node:=OptionButton.new()
	decorate(node,"soft")
	node.fit_to_longest_item=false
	node.clip_text=true
	for value in options:
		node.add_item(str(value))
	node.select(index)
	var popup:=node.get_popup()
	popup.add_theme_constant_override("v_separation",24)
	popup.add_theme_font_size_override("font_size",16)
	popup.add_theme_stylebox_override("panel",style(CARD,EDGE,16,12))
	popup.add_theme_stylebox_override("hover",style(Color("304a74"),Color.TRANSPARENT,8))
	grow(node)
	parent.add_child(node)
	return node

func scroll(parent:Node,gap:=10) -> VBoxContainer:
	var scroller:=ScrollContainer.new()
	scroller.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroller.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroller.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroller.follow_focus=true
	scroller.scroll_deadzone=9
	parent.add_child(scroller)
	var contents:=column(scroller,gap)
	grow(contents)
	return contents

func _center(parent:Control) -> VBoxContainer:
	var margins:=MarginContainer.new()
	parent.add_child(margins)
	var fit:=func():
		var side:=maxi(18,roundi((margins.size.x-570)*.5))
		pad(margins,side,7,side,14)
	margins.resized.connect(fit)
	fit.call()
	return column(margins,9)

func page(title:String):
	close_sheet()
	clear(safe)
	desk=_center(safe)
	head=row(desk)
	icon(head,MARK,33)
	label(head,title,20,GOLD)
	body=scroll(desk)
	bar=row(desk,10)

func open_sheet(title:String,confirm_text:="",action:=Callable(),danger:=false):
	close_sheet()
	sheet=PanelContainer.new()
	sheet.add_theme_stylebox_override("panel",style(Color("0b1429")))
	sheet.mouse_filter=Control.MOUSE_FILTER_STOP
	safe.add_child(sheet)
	var layout:=_center(sheet)
	var line:=row(layout)
	label(line,title,20,GOLD)
	button(line,"取消" if confirm_text else "关闭",close_sheet,"flat")
	fields=scroll(layout,13)
	if confirm_text:
		submit=button(layout,confirm_text,action,"danger" if danger else "main",true,17)
		submit.custom_minimum_size.y=54

func close_sheet():
	if sheet:
		safe.remove_child(sheet)
		sheet.queue_free()
		sheet=null
		fields=null
		submit=null
	if toast:
		toast.hide()

func confirm(title:String,detail:String,accept:String,action:Callable,danger:=false):
	open_sheet(title,accept,action,danger)
	label(box(fields,18),detail,17,PEARL,true)

func notify(message:String):
	if not message:
		return
	if toast:
		toast.queue_free()
	toast=box(screen,14,Color("263957"))
	toast.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var text:=label(toast,message,15,PEARL,true)
	text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	toast.offset_left=20
	toast.offset_right=-20
	toast.offset_top=60
	toast.set_deferred("offset_bottom",106)
	notice_id+=1
	var id:=notice_id
	await get_tree().create_timer(3.7).timeout
	if id==notice_id:
		toast.hide()
