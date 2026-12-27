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
const DRAG_THRESHOLD:=9.0
var screen:=Control.new()
var safe:=MarginContainer.new()
var desk:VBoxContainer
var head:HBoxContainer
var page_title:Label
var sheet_title:Label
var body:VBoxContainer
var bar:HBoxContainer
var sheet:PanelContainer
var fields:VBoxContainer
var submit:Button
var toast:=preload("res://scripts/touch_notice.gd").new()
var keyboard_height:=-1
var next_inset_check:=0
var insets:=Vector4i.ZERO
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
	screen.add_child(toast)
	toast.minimum_size_changed.connect(_position_notice)
	screen.resized.connect(_position_notice)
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

static func logical_insets(area:Rect2i,pixels:Vector2i,canvas:Vector2,keyboard:int) -> Vector4i:
	if pixels.x<=0 or pixels.y<=0:
		return Vector4i.ZERO
	var scale:=canvas/Vector2(pixels)
	var bounds:=Rect2i(Vector2i.ZERO,pixels)
	# The previous orientation's rectangle can arrive before the new insets.
	if not area.has_area() or not bounds.encloses(area):
		area=bounds
	return Vector4i(ceili(area.position.x*scale.x),ceili(area.position.y*scale.y),
		ceili((pixels.x-area.end.x)*scale.x),ceili(maxi(keyboard,pixels.y-area.end.y)*scale.y))

func update_keyboard():
	var height:=maxi(0,DisplayServer.virtual_keyboard_get_height()) if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else 0
	# Android can move the cutout to the opposite edge without a resize or
	# keyboard event. Poll the platform at low frequency even when idle.
	var now:=Time.get_ticks_msec()
	if height==keyboard_height and (OS.get_name()!="Android" or now<next_inset_check):
		return
	next_inset_check=now+250
	keyboard_height=height
	var area:=DisplayServer.get_display_safe_area() if OS.get_name()=="Android" else Rect2i()
	_apply_insets(logical_insets(area,get_window().size,screen.size,height))

func _apply_insets(margins:Vector4i):
	if margins==insets:
		return
	insets=margins
	pad(safe,insets.x,insets.y,insets.z,insets.w)
	_position_notice()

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
	node.add_theme_constant_override("arrow_margin",12)
	node.fit_to_longest_item=false
	node.clip_text=true
	for value in options:
		node.add_item(str(value))
	node.select(index)
	var popup:=node.get_popup()
	# Keep the dismissing tap out of the scroller so it can't reopen the menu on release.
	popup.exclusive=true
	popup.visibility_changed.connect(_place_menu.bind(node))
	popup.add_theme_constant_override("v_separation",24)
	popup.add_theme_font_size_override("font_size",16)
	popup.add_theme_stylebox_override("panel",style(CARD,EDGE,16,12))
	popup.add_theme_stylebox_override("hover",style(Color("304a74"),Color.TRANSPARENT,8))
	grow(node)
	parent.add_child(node)
	return node

func _place_menu(node:OptionButton):
	var popup:=node.get_popup()
	if not popup.visible:
		return
	var anchor:=node.get_global_rect()
	var bottom:=floori(screen.size.y)-insets.w-popup.size.y
	if anchor.end.y<=bottom:
		return # The default placement below the button fits.
	var above:=floori(anchor.position.y)-popup.size.y
	if above>=insets.y:
		popup.position.y=above
		return
	# A long menu in landscape can cover its own button. Use the adjacent
	# column so tapping the button again dismisses it without choosing a row.
	var x:=ceili(anchor.end.x)+8
	if x+popup.size.x>screen.size.x-insets.z:
		x=floori(anchor.position.x)-popup.size.x-8
	if x>=insets.x:
		var y:=roundi(anchor.get_center().y-popup.size.y*.5)
		popup.position=Vector2i(x,clampi(y,insets.y,maxi(insets.y,bottom)))

func scroll(parent:Node,gap:=10) -> VBoxContainer:
	var scroller:=preload("res://scripts/touch_scroll.gd").new()
	scroller.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroller.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroller.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroller.follow_focus=true
	scroller.scroll_deadzone=int(DRAG_THRESHOLD)
	parent.add_child(scroller)
	var contents:=column(scroller,gap)
	grow(contents)
	return contents

func _center(parent:Control) -> VBoxContainer:
	var margins:=MarginContainer.new()
	parent.add_child(margins)
	var layout:=column(margins,9)
	var fit:=func():
		var side:=maxi(20,roundi((margins.size.x-570)*.5))
		# Leave at least one full input row above a tall landscape keyboard.
		# Restore the same header and actions when the keyboard retracts.
		var room:=screen.size.y-insets.y-insets.w
		var tight:=room<224
		var inset:=clampi(floori((room-48)*.5),0,6)
		pad(margins,side,inset if tight else 14,side,inset if tight else 16)
		for child in layout.get_children():
			if not child is ScrollContainer:
				child.visible=not tight
	margins.resized.connect(fit)
	fit.call()
	return layout

func _input(event:InputEvent):
	# Dismiss on the next interaction without consuming the user's gesture.
	if toast.visible and (event is InputEventScreenDrag or event.is_pressed() and (
			event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey)):
		toast.dismiss()
	# A sheet owns the entire gesture band, including both side gutters.
	var content:=fields if sheet else body
	if is_instance_valid(content) and content.is_inside_tree():
		content.get_parent().handle_pointer(event)

func page(title:String):
	close_sheet()
	clear(safe)
	desk=_center(safe)
	head=row(desk)
	icon(head,MARK,33)
	page_title=label(head,title,20,GOLD)
	page_title.item_rect_changed.connect(_position_notice)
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
	sheet_title=label(line,title,20,GOLD)
	sheet_title.item_rect_changed.connect(_position_notice)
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
		sheet_title=null
		fields=null
		submit=null
	toast.dismiss()

func confirm(title:String,detail:String,accept:String,action:Callable,danger:=false):
	open_sheet(title,accept,action,danger)
	label(box(fields,18),detail,17,PEARL,true)

func _position_notice():
	if not toast.visible or not toast.is_inside_tree():
		return
	var area:=Rect2(Vector2(insets.x,insets.y),screen.size-Vector2(insets.x+insets.z,insets.y+insets.w))
	var controls:Control=submit if sheet else (bar if is_instance_valid(bar) else null)
	# Use the unused part of the expanding title, without relaying out the
	# buttons or shifting the list under the user's finger.
	var title:Label=sheet_title if sheet else (page_title if is_instance_valid(page_title) else null)
	var gap:=Rect2()
	if is_instance_valid(title) and title.is_visible_in_tree():
		var font:=title.get_theme_font("font")
		var text_width:=font.get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,title.get_theme_font_size("font_size")).x
		gap=title.get_global_rect().grow_side(SIDE_LEFT,-ceilf(text_width)-8.)
	toast.place(area,gap,is_instance_valid(controls) and controls.is_visible_in_tree())

func report(issue:String,success:=""):
	notify(issue if issue else success,not issue.is_empty())

func notify(message:String,problem:=false):
	if not message:
		return
	toast.present(message,problem,RED if problem else MINT)
	_position_notice()
