extends Node

# Only the program texture and this slate ever enter the audience window.
const SINGLE:=-1
const WINDOWED:=-2
const CLEAN:=-3
var mode:=SINGLE
var screen:Window
var image:TextureRect
var slate:Control
var feed:SubViewport
var covered:=false
var geometry:=Rect2i()
var check_in:=0.
signal lost

func outputs() -> Array:
	var list:=[]
	for idx in DisplayServer.get_screen_count():
		if idx!=get_window().current_screen:
			list.append(idx)
	return list

func label_for(idx:int) -> String:
	match idx:
		SINGLE: return "单屏互动"
		CLEAN: return "单屏纯净"
		WINDOWED: return "独立窗口"
	if idx not in outputs():
		return "屏幕已断开"
	var res:=DisplayServer.screen_get_size(idx)
	return "屏幕 %d    %d × %d"%[idx+1,res.x,res.y]

func detach():
	if screen:
		screen.hide()
		screen.queue_free()
		screen=null
		image=null
		slate=null

func disconnected():
	detach()
	mode=SINGLE
	lost.emit()

func select(target:int) -> bool:
	if target>=0 and target not in outputs():
		return false
	if target==mode and screen:
		return true
	detach()
	mode=target
	if mode in [SINGLE,CLEAN]:
		return true
	screen=Window.new()
	screen.title="NOVA  ·  观众舞台"
	screen.visible=false
	screen.force_native=true
	screen.content_scale_size=Vector2i(1920,1080)
	screen.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	screen.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	screen.initial_position=Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	var idx:=get_window().current_screen if mode==WINDOWED else mode
	geometry=Rect2i(DisplayServer.screen_get_position(idx),DisplayServer.screen_get_size(idx))
	var area:=DisplayServer.screen_get_usable_rect(idx)
	var width:=mini(1104,mini(int(area.size.x*.72),int(area.size.y*1.1)))
	screen.size=Vector2i(width,width*9/16)
	screen.position=area.position+Vector2i(area.size.x-screen.size.x-32,(area.size.y-screen.size.y)/2)
	screen.close_requested.connect(disconnected)
	if mode>=0:
		screen.borderless=true
		screen.unfocusable=true
	add_child(screen)
	slate=make_slate()
	screen.add_child(slate)
	image=TextureRect.new()
	image.size=Vector2(1920,1080)
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter=Control.MOUSE_FILTER_IGNORE
	screen.add_child(image)
	refresh()
	screen.show()
	screen.current_screen=idx
	if mode>=0:
		screen.mode=Window.MODE_FULLSCREEN
	get_window().grab_focus()
	return true

func _process(dt:float):
	if not screen or mode<0:
		return
	check_in-=dt
	if check_in>0.:
		return
	check_in=.45
	# Never silently retarget a detached projector to the operator monitor.
	if mode not in outputs() or screen.current_screen!=mode or geometry!=Rect2i(DisplayServer.screen_get_position(mode),DisplayServer.screen_get_size(mode)):
		disconnected()

func refresh():
	if not screen:
		return
	var live:=feed!=null and not covered
	image.texture=feed.get_texture() if live else null
	image.visible=live
	slate.visible=not live

func make_slate() -> Control:
	var bg:=ColorRect.new()
	bg.size=Vector2(1920,1080)
	var material:=ShaderMaterial.new()
	material.shader=preload("res://shaders/desk.gdshader")
	bg.material=material
	var art:=Control.new()
	art.size=bg.size
	bg.add_child(art)
	var face:=SystemFont.new()
	face.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","DengXian"])
	face.font_weight=700
	art.draw.connect(paint_slate.bind(art,face))
	return bg

func paint_slate(c:Control,font:Font):
	var gold:=Color("ffde9f")
	var core:=Vector2(960,360)
	for i in 4:
		var ring:=PackedVector2Array()
		for j in 201:
			var angle:=TAU*j/200.
			ring.append(core+Vector2(cos(angle)*(136.+i*13.),sin(angle)*(31.+7.*i)).rotated(-.38))
		c.draw_polyline(ring,Color(gold,1.-i*.235),2.3,true)
	var star:=PackedVector2Array()
	for i in 8:
		star.append(core+Vector2.from_angle(PI*i/4.)*(104. if i%2==0 else 22.))
	c.draw_colored_polygon(star,gold)
	c.draw_string(font,Vector2(0,613),"N O V A",HORIZONTAL_ALIGNMENT_CENTER,1920,128,Color("fff3db"))
	c.draw_string(font,Vector2(0,726),"星   耀   盛   典",HORIZONTAL_ALIGNMENT_CENTER,1920,51,gold)
	for side in [-1,1]:
		var point:=Vector2(960+side*233,705)
		c.draw_circle(point,5,gold)
		c.draw_line(point+Vector2(side*16,0),point+Vector2(side*193,0),Color(gold,.55),2.,true)
