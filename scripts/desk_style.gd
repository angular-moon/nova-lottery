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
const Grades=preload("res://scripts/grades.gd")
var regular:=SystemFont.new()
var bold:=SystemFont.new()
var content:=Control.new()
var host:Control
var toast:Label
var notice_id:=0

func init_style():
	regular.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","DengXian","Noto Sans CJK SC"])
	bold.font_names=regular.font_names
	bold.font_weight=700
	size=Vector2(1920,1080)
	var sky:=ColorRect.new()
	sky.size=size
	sky.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shade:=ShaderMaterial.new()
	shade.shader=preload("res://shaders/desk.gdshader")
	sky.material=shade
	add_child(sky)
	content.size=size
	add_child(content)
	host=content
	theme=Theme.new()
	theme.default_font=regular
	theme.default_font_size=23
	toast=Label.new()
	add_child(toast)
	toast.position=Vector2(195,994)
	toast.size=Vector2(1530,64)
	toast.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	toast.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	toast.add_theme_stylebox_override("normal",style(INK,EDGE,15))
	toast.add_theme_font_size_override("font_size",22)
	toast.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	toast.hide()

func notify(text:String,ok:=false):
	notice_id+=1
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
	box.set_border_width_all(0 if not border.a else 1)
	box.content_margin_left=13.
	box.content_margin_right=13.
	return box

func clear(node:Control):
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

func place(c:Control,x:float,y:float,w:float,h:float):
	c.position=Vector2(x,y)
	c.size=Vector2(w,h)
	host.add_child(c)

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

func action(text:String,x:float,y:float,w:float,h:float,cb:Callable,kind:="ghost",pt:=23) -> Button:
	var b:=Button.new()
	var primary:=kind=="primary"
	var fg:Color=INK if primary else (GOLD if kind=="gold" else (RED if kind=="red" else WHITE))
	var bg:Color=GOLD if primary else (Color("201e2c") if kind=="gold" else Color("182441"))
	var border:Color=Color("ffe5b0") if primary else (Color("896d47") if kind=="gold" else EDGE)
	if kind=="text" or kind=="red":
		bg=Color.TRANSPARENT
		border=Color.TRANSPARENT
	b.text=text
	b.add_theme_font_override("font",bold if primary else regular)
	b.add_theme_font_size_override("font_size",pt)
	b.add_theme_stylebox_override("normal",style(bg,border,13))
	b.add_theme_stylebox_override("disabled",style(bg,border,13))
	b.add_theme_color_override("font_disabled_color",Color(DIM,.62))
	b.add_theme_stylebox_override("hover",style(bg.lightened(.17) if bg.a else Color("25355a"),GOLD if primary else DIM,13))
	b.add_theme_stylebox_override("pressed",style(bg.darkened(.15),GOLD,13))
	b.add_theme_stylebox_override("focus",style(Color.TRANSPARENT,GOLD,13))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:
		b.add_theme_color_override(state,fg)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	place(b,x,y,w,h)
	return b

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
	e.alignment=HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	e.select_all_on_focus=center
	place(e,x,y,w,h)
	return e

func stroke(x:float,y:float,w:float,color:=EDGE):
	var line:=ColorRect.new()
	line.color=color
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	place(line,x,y,w,1)

func sparkle(c:Control,pos:Vector2,r:float,color:Color):
	var points:=PackedVector2Array()
	for i in 8:
		points.append(pos+Vector2.from_angle(i*PI*.25)*r*(.23 if i%2 else 1.))
	c.draw_colored_polygon(points,color)

func ornament(x:float,y:float,art:Callable):
	var c:=Control.new()
	c.mouse_filter=Control.MOUSE_FILTER_IGNORE
	place(c,x,y,1,1)
	c.draw.connect(art.bind(c))

func logo(c:Control):
	sparkle(c,Vector2.ZERO,34.,GOLD)
	var pts:=PackedVector2Array()
	for j in 72:
		var a:=TAU*(j/71.*.89+.04)
		pts.append(Vector2(cos(a)*40.,sin(a)*11.).rotated(-.6))
	c.draw_polyline(pts,Color("fff2ce"),2.,true)
	sparkle(c,Vector2(24.,-23.),6.,WHITE)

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

# Keep the picker inside the same 16:9 canvas as the rest of the desk.
func style_picker(picker:FileDialog,roster_dir:String,package_dir:String):
	picker.display_mode=FileDialog.DISPLAY_LIST
	picker.favorites_enabled=false
	picker.recent_list_enabled=false
	picker.overwrite_warning_enabled=false # selected_file confirms the final .csv path.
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
	var paths:={"桌面":OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP),"文档":OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS),"下载":OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)}
	if FileAccess.file_exists(package_dir.path_join("employees.example.csv")):
		paths["模板目录"]=package_dir
	if roster_dir:
		paths["名单目录"]=roster_dir
	for title in paths:
		var path:String=paths[title]
		if path and DirAccess.dir_exists_absolute(path):
			var b:=Button.new()
			b.text=title
			b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
			b.pressed.connect(func():picker.current_dir=path)
			places.add_child(b)
	for btn in [picker.get_cancel_button(),picker.get_ok_button()]:
		btn.custom_minimum_size=Vector2(185,54)
	picker.get_ok_button().add_theme_color_override("font_color",GOLD)
