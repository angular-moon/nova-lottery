extends Control

const INK:=Color("0d142a")
const WHITE:=Color("f0f3ff")
const SUB:=Color("aab5d3")
const DIM:=Color("8494bc")
const GOLD:=Color("ffdb93")
const MINT:=Color("66e4c3")
const RED:=Color("ff948c")
const EDGE:=Color("313f60")
const PANEL:=Color("111b35f5")
const FIELD:=Color("0a1228")
const Tags=preload("res://scripts/tags.gd")
const Grades=preload("res://scripts/grades.gd")
const Brand=preload("res://scripts/branding.gd")
const Art=preload("res://scripts/hud_art.gd")
var regular:=SystemFont.new()
var bold:=SystemFont.new()
var content:Control
var host:Control
var toast:Label
var notice_id:=0
var filebox:FileDialog
var file_shade:ColorRect

func init_style():
	regular.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","DengXian","Noto Sans CJK SC"])
	bold.font_names=regular.font_names
	bold.font_weight=700
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var sky:=Art.backdrop()
	sky.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(sky)
	sky.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	content=Control.new()
	add_child(content)
	center_panel(content)
	host=content
	theme=Theme.new()
	theme.default_font=regular
	theme.default_font_size=23
	toast=Label.new()
	add_child(toast)
	toast.size=Vector2(1530,64)
	toast.set_anchors_and_offsets_preset(PRESET_CENTER,PRESET_MODE_KEEP_SIZE)
	toast.position.y+=486.
	toast.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	toast.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	toast.add_theme_stylebox_override("normal",style(INK,EDGE,15))
	toast.add_theme_font_size_override("font_size",22)
	toast.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	toast.hide()

func center_panel(panel:Control):
	panel.size=Vector2(1920,1080)
	panel.set_anchors_and_offsets_preset(PRESET_CENTER,PRESET_MODE_KEEP_SIZE)

func notify(text:String,ok:=false):
	notice_id+=1
	toast.move_to_front()
	var shown:=notice_id
	toast.add_theme_color_override("font_color",MINT if ok else RED)
	toast.text=text
	toast.show()
	await get_tree().create_timer(5. if ok else 9.).timeout
	if shown==notice_id:
		toast.hide()

func style(fill:Color,border:Color,radius:=12) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=fill
	box.border_color=border
	box.set_corner_radius_all(radius)
	box.corner_detail=16
	box.anti_aliasing_size=1.25
	box.set_border_width_all(0 if not border.a else 1)
	box.content_margin_left=13.
	box.content_margin_right=13.
	return box

func clear(node:Control):
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

func place(c:Control,x:float,y:float,w:float,h:float):
	# Inherit the desk font before Godot computes the control's minimum size.
	host.add_child(c)
	c.position=Vector2(x,y)
	c.size=Vector2(w,h)

func slab(x:float,y:float,w:float,h:float,fill:=PANEL,border:=EDGE,radius:=20) -> Panel:
	var p:=Panel.new()
	p.add_theme_stylebox_override("panel",style(fill,border,radius))
	p.mouse_filter=Control.MOUSE_FILTER_IGNORE
	place(p,x,y,w,h)
	return p

func caption(text:String,x:float,y:float,w:float,h:float,pt:=23,ink:=WHITE,strong:=false,align:=HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l:=Label.new()
	l.add_theme_font_override("font",bold if strong else regular)
	l.add_theme_font_size_override("font_size",pt)
	l.add_theme_color_override("font_color",ink)
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment=align
	l.clip_text=true
	l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	l.text=text
	if regular.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>w-8:
		l.tooltip_text=text
		l.mouse_filter=Control.MOUSE_FILTER_PASS
	place(l,x,y,w,h)
	return l

func action(text:String,x:float,y:float,w:float,h:float,cb:Callable,kind:="ghost",pt:=23,icon:="") -> Button:
	var b:=Button.new()
	var primary:=kind=="primary"
	var fg:Color=INK if primary else (GOLD if kind=="gold" else (RED if kind=="red" else WHITE))
	var bg:Color=GOLD if primary else (Color("201e2c") if kind=="gold" else Color("182441"))
	var border:Color=Color("ffe5b0") if primary else (Color("896d47") if kind=="gold" else EDGE)
	if kind=="text" or kind=="red":
		bg=Color.TRANSPARENT
		border=Color.TRANSPARENT
	elif kind=="danger":
		bg=Color("48242f")
		border=Color("b85d65")
		fg=Color("ffb7b0")
	b.text=text
	b.add_theme_font_override("font",bold if primary else regular)
	b.add_theme_font_size_override("font_size",pt)
	b.add_theme_stylebox_override("normal",style(bg,border,13))
	b.add_theme_stylebox_override("disabled",style(Color("18223b") if primary else bg,EDGE if primary else border,13))
	b.add_theme_color_override("font_disabled_color",DIM if primary else Color(DIM,.72))
	b.add_theme_stylebox_override("hover",style(bg.lightened(.17) if bg.a else Color("25355a"),GOLD if primary else DIM,13))
	b.add_theme_stylebox_override("pressed",style(bg.darkened(.15),GOLD,13))
	b.add_theme_stylebox_override("focus",style(Color.TRANSPARENT,GOLD,13))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:
		b.add_theme_color_override(state,fg)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	if cb.is_valid():
		b.pressed.connect(cb)
	place(b,x,y,w,h)
	if icon:
		button_icon(b,icon,fg,pt+2,icon=="next")
		if text and w>=200 and icon!="monitor":
			center_button_icon(b)
	return b

func center_button_icon(b:Button):
	var font:=b.get_theme_font("font")
	var width:=font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
	var group:=width+b.get_theme_constant("icon_max_width")+b.get_theme_constant("h_separation")
	var inset:=maxf(13.,(b.size.x-group)*.5)
	for state in ["normal","disabled","hover","pressed","focus"]:
		var box:=b.get_theme_stylebox(state)
		box.content_margin_left=inset
		box.content_margin_right=inset

func button_icon(button:Button,key:String,tint:Color,side:int,right:=false):
	style_button_icon(button,Art.texture(key),tint,side,right,9)

func style_button_icon(button:Button,icon:Texture2D,tint:Color,width:int,right:bool,gap:int):
	button.icon=icon
	button.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.expand_icon=true
	button.icon_alignment=HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_constant_override("icon_max_width",width)
	button.add_theme_constant_override("h_separation",gap)
	for state in ["icon_normal_color","icon_hover_color","icon_pressed_color","icon_focus_color","icon_hover_pressed_color"]:
		button.add_theme_color_override(state,tint)
	button.add_theme_color_override("icon_disabled_color",DIM)

func field(value:String,hint:String,x:float,y:float,w:float,h:float,limit:int,center:=false) -> LineEdit:
	var e:=LineEdit.new()
	e.max_length=limit
	e.text=value
	e.placeholder_text=hint
	e.add_theme_stylebox_override("normal",style(FIELD,EDGE,11))
	e.add_theme_stylebox_override("focus",style(FIELD,GOLD,11))
	e.add_theme_color_override("font_color",WHITE)
	e.add_theme_color_override("font_placeholder_color",DIM)
	e.add_theme_color_override("caret_color",GOLD)
	e.add_theme_font_size_override("font_size",23)
	if center:
		e.add_theme_constant_override("minimum_character_width",1)
	e.alignment=HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	e.select_all_on_focus=center
	place(e,x,y,w,h)
	return e

func stroke(x:float,y:float,w:float,color:=EDGE):
	var line:=ColorRect.new()
	line.color=color
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	place(line,x,y,w,1)

func volume_control(value:int,x:int,y:int,width:int,changed:Callable) -> HSlider:
	var slider:=HSlider.new()
	slider.value=value
	slider.scrollable=false
	slider.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	for state in ["slider","grabber_area","grabber_area_highlight"]:
		var rail:=style(EDGE if state=="slider" else GOLD,Color.TRANSPARENT,4)
		rail.content_margin_top=4.
		rail.content_margin_bottom=4.
		slider.add_theme_stylebox_override(state,rail)
	slider.value_changed.connect(changed)
	place(slider,x,y,width,44)
	return slider

func sparkle(c:Control,pos:Vector2,r:float,color:Color):
	c.draw_texture_rect(Art.texture("star"),Rect2(pos-Vector2.ONE*r,Vector2.ONE*2.*r),false,color)

func ornament(x:float,y:float,art:Callable) -> Control:
	var c:=Control.new()
	c.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	c.mouse_filter=Control.MOUSE_FILTER_IGNORE
	place(c,x,y,1,1)
	c.draw.connect(art.bind(c))
	return c

func brand_header(brand:Dictionary,heading:String,width:=310,pt:=34):
	var icon:=Brand.texture(brand)
	if icon:
		ornament(137,76,func(c):Brand.paint(c,icon,Vector2.ZERO,78))
	else:
		ornament(137,76,logo)
	var label:String="N O V A" if brand.name==Brand.DEFAULT_NAME else brand.name
	caption(label,194,43,186,64,Brand.fit(bold,label,40,182),GOLD,true)
	slab(392,57,1,36,Color("566384"),Color.TRANSPARENT,0)
	caption(heading,430,47,width,57,pt,WHITE,true)
	stroke(95,131,1734)

func logo(c:Control):
	c.draw_texture_rect(Art.texture("logo"),Rect2(-41,-41,82,82),false)

func deck(c:Control):
	for r in [91.,116.,146.]:
		c.draw_arc(Vector2.ZERO,r,0.,TAU,124,Color(.37,.58,1.,.16),1.,true)
	for i in 3:
		var off:Vector2=[Vector2(-66,12),Vector2(66,12),Vector2.ZERO][i]
		var col:Color=[Color("83cfff"),Color("c299ff"),GOLD][i]
		c.draw_set_transform(off,[-.35,.35,0.][i])
		var box:=style([Color("173560"),Color("30265b"),Color("243458")][i],col,12)
		box.shadow_color=Color(col,.18)
		box.shadow_size=24
		c.draw_style_box(box,Rect2(-53,-72,106,144))
		c.draw_style_box(style(Color("121c3d"),Color(col,.35),8),Rect2(-46,-65,92,130))
		c.draw_circle(Vector2(0,-10),33,Color(col,.6),false,1.3,true)
		sparkle(c,Vector2(0,-10),29,col)
		c.draw_line(Vector2(-24,38),Vector2(24,38),col,2.3)
	c.draw_set_transform(Vector2.ZERO)
	for i in 14:
		var dir:=Vector2.from_angle(i*2.4)
		sparkle(c,dir*Vector2(190.+38.*sin(i*1.8),109.),3.+4.*fposmod(i*.472,1.),GOLD if i%3==0 else Color("96bdff"))

func mark(rank:int,x:float,y:float):
	var tint:=Color(Grades.METALS[rank])
	slab(x,y,83,43,Color(tint,.10),Color(tint,.49),11)
	caption(Grades.RARITY[rank],x,y,83,43,21,tint,true,HORIZONTAL_ALIGNMENT_CENTER)

func screen_mode():
	var full:=DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)

func add_shade() -> ColorRect:
	var shade:=ColorRect.new()
	shade.color=Color(.013,.023,.066,.83)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return shade

func create_picker(mode:=FileDialog.FILE_MODE_OPEN_FILE):
	filebox=FileDialog.new()
	filebox.access=FileDialog.ACCESS_FILESYSTEM
	# Keep the chooser on the projection surface even after a focus switch.
	filebox.use_native_dialog=false
	filebox.exclusive=true
	filebox.transient=true
	filebox.file_mode=mode
	filebox.current_dir=OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)

func show_picker(callback:Callable,accept:String,roster_dir:="",package_dir:="",pictures_dir:=""):
	file_shade=add_shade()
	style_picker(filebox,roster_dir,package_dir,pictures_dir)
	add_child(filebox)
	filebox.file_selected.connect(callback)
	filebox.canceled.connect(close_file)
	filebox.popup_centered(Vector2i(1200,735))
	filebox.get_ok_button().text=accept
	filebox.get_cancel_button().text="取消"

func close_file():
	if filebox:
		filebox.queue_free()
		filebox=null
		file_shade.queue_free()
		file_shade=null

# Keep the picker centered over the desk.
func style_picker(picker:FileDialog,roster_dir:String,package_dir:String,pictures_dir:String):
	picker.display_mode=FileDialog.DISPLAY_LIST
	picker.favorites_enabled=false
	picker.recent_list_enabled=false
	picker.overwrite_warning_enabled=false # The caller confirms the final path, including the suffix.
	var skin:=Theme.new()
	skin.default_font=regular
	skin.default_font_size=22
	var panel:=style(Color("111c36"),Color.TRANSPARENT,0)
	panel.content_margin_top=16.
	panel.content_margin_bottom=16.
	var frame:=style(Color("192742"),EDGE,12)
	frame.expand_margin_top=43.
	frame.expand_margin_left=6.
	frame.expand_margin_right=6.
	frame.expand_margin_bottom=6.
	skin.set_stylebox("panel","AcceptDialog",panel)
	skin.set_stylebox("embedded_border","Window",frame)
	skin.set_stylebox("embedded_unfocused_border","Window",frame)
	skin.set_constant("title_height","Window",42)
	skin.set_constant("close_v_offset","Window",30)
	skin.set_color("title_color","Window",GOLD)
	skin.set_font("title_font","Window",bold)
	skin.set_font_size("title_font_size","Window",23)
	skin.set_constant("separation","VBoxContainer",12)
	skin.set_constant("separation","HBoxContainer",8)
	skin.set_color("font_color","Label",SUB)
	for kind in ["Button","LineEdit","OptionButton"]:
		for key in ["normal","hover","pressed","focus"]:
			var look:=style(FIELD if key=="normal" else Color("243554"),EDGE if key=="normal" else GOLD,8)
			if key=="focus":
				look.bg_color=Color.TRANSPARENT
			look.content_margin_top=6.
			look.content_margin_bottom=6.
			skin.set_stylebox(key,kind,look)
	skin.set_stylebox("panel","ItemList",style(FIELD,EDGE,9))
	skin.set_stylebox("selected","ItemList",style(Color("253657"),EDGE,6))
	skin.set_stylebox("selected_focus","ItemList",style(Color("253657"),GOLD,6))
	skin.set_constant("v_separation","ItemList",12)
	picker.theme=skin
	var body:=picker.get_vbox()
	var labels:={"Path:":"路径","Directories & Files:":"文件夹和文件","File:":"文件名","Create Folder":"新建文件夹"}
	for label in body.find_children("*","Label",true,false):
		if labels.has(label.text):
			label.text=labels[label.text]
	var places:=HBoxContainer.new()
	body.add_child(places)
	body.move_child(places,0)
	var paths:={}
	if pictures_dir:
		paths["我的图片"]=pictures_dir
		for list in body.find_children("*","ItemList",true,false):
			list.draw.connect(draw_empty_images.bind(list))
	paths["桌面"]=OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)
	paths["文档"]=OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	paths["下载"]=OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if FileAccess.file_exists(package_dir.path_join("participants.example.csv")):
		paths["模板目录"]=package_dir
	if roster_dir:
		paths["名单目录"]=roster_dir
	for title in paths:
		var path:String=paths[title]
		if path and DirAccess.dir_exists_absolute(path):
			var b:=Button.new()
			b.text=title
			b.tooltip_text=path
			b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
			b.pressed.connect(func():picker.current_dir=path)
			places.add_child(b)
	for btn in [picker.get_cancel_button(),picker.get_ok_button()]:
		btn.custom_minimum_size=Vector2(185,54)
	picker.get_ok_button().add_theme_color_override("font_color",GOLD)

func draw_empty_images(list:ItemList):
	if list.item_count==0:
		list.draw_string(regular,Vector2(0,list.size.y*.5+8),"没有匹配的图片，请切换文件夹或检查筛选条件",HORIZONTAL_ALIGNMENT_CENTER,list.size.x,22,SUB)
