extends Node

# Only the program texture and this slate ever enter the audience window.
const SINGLE:=-1
const WINDOWED:=-2
const CLEAN:=-3
const Brand=preload("res://scripts/branding.gd")
const Art=preload("res://scripts/hud_art.gd")
var brand:=Brand.defaults()
var logo:Texture2D
var title:=Brand.DEFAULT_TITLE
signal fullscreen_changed
var mode:=SINGLE
var screen:Window
var image:TextureRect
var slate:Control
var feed:SubViewport:
	set(value):
		feed=value
		fit_feed()
var covered:=false
var geometry:=Rect2i()
var check_in:=0.
signal lost

func _ready():
	get_window().size_changed.connect(fit_feed)

func fit_feed():
	if not feed:
		return
	# The audience determines the render aspect. After disconnect F8 takes over locally.
	var target:=screen if screen else get_window()
	var canvas:=target.get_visible_rect().size
	if canvas.x>0 and canvas.y>0:
		# An almost collapsed window can have an enormous logical width or height.
		var scale:=minf(1.,3840./maxf(canvas.x,canvas.y))
		feed.size_2d_override=Vector2i(canvas.round())
		feed.size_2d_override_stretch=true
		feed.size=Vector2i((canvas*scale).round()).maxi(2)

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
		fit_feed()

func disconnected():
	detach()
	mode=SINGLE
	lost.emit()

func select(target:int) -> bool:
	if target>=0 and target not in outputs():
		return false
	if target==mode and screen:
		if mode>=0 and not fullscreen():
			toggle_fullscreen()
		return true
	detach()
	mode=target
	if mode in [SINGLE,CLEAN]:
		return true
	screen=Window.new()
	screen.title=brand.name+"  ·  观众舞台"
	screen.visible=false
	screen.force_native=true
	screen.content_scale_size=Vector2i(1920,1080)
	screen.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	screen.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	screen.size_changed.connect(fit_feed)
	screen.initial_position=Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	var idx:=get_window().current_screen if mode==WINDOWED else mode
	geometry=Rect2i(DisplayServer.screen_get_position(idx),DisplayServer.screen_get_size(idx))
	var area:=DisplayServer.screen_get_usable_rect(idx)
	var width:=mini(1104,mini(int(area.size.x*.72),int(area.size.y*1.1)))
	screen.size=Vector2i(width,width*9/16)
	screen.position=area.position+Vector2i(area.size.x-screen.size.x-32,(area.size.y-screen.size.y)/2)
	screen.close_requested.connect(disconnected)
	screen.window_input.connect(audience_input)
	if mode>=0:
		screen.borderless=true
		screen.unfocusable=true
	add_child(screen)
	slate=make_slate()
	screen.add_child(slate)
	slate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	image=TextureRect.new()
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter=Control.MOUSE_FILTER_IGNORE
	screen.add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()
	screen.show()
	screen.current_screen=idx
	if mode>=0:
		screen.mode=Window.MODE_FULLSCREEN
	fit_feed()
	get_window().grab_focus()
	return true

func fullscreen() -> bool:
	return screen!=null and screen.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]

func toggle_fullscreen():
	if not screen:
		return
	var was_full:=fullscreen()
	screen.mode=Window.MODE_WINDOWED if was_full else Window.MODE_FULLSCREEN
	if mode>=0 and was_full:
		screen.borderless=false
		screen.unfocusable=false
	fullscreen_changed.emit()

func audience_input(event:InputEvent):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_F11,KEY_F10] or (event.keycode==KEY_ESCAPE and fullscreen()):
			toggle_fullscreen()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
		toggle_fullscreen()

func set_identity(event_title:String,identity:Dictionary):
	title=event_title.strip_edges()
	if brand!=identity:
		brand=identity
		logo=Brand.texture(brand)
		if DisplayServer.has_feature(DisplayServer.FEATURE_ICON):
			DisplayServer.set_icon(logo.get_image() if logo else Brand.default_icon())
	get_window().title=brand.name+"  ·  "+title
	if screen:
		screen.title=brand.name+"  ·  观众舞台"
		slate.get_child(0).queue_redraw()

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
	var bg:=Art.backdrop()
	var art:=Control.new()
	art.size=Vector2(1920,1080)
	bg.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	var face:=SystemFont.new()
	face.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","DengXian"])
	face.font_weight=700
	art.draw.connect(paint_slate.bind(art,face))
	return bg

func paint_slate(c:Control,font:Font):
	var gold:=Color("ffde9f")
	var core:=Vector2(960,341)
	if logo:
		Brand.paint(c,logo,core,256)
	else:
		paint_orbit(c,core,gold)
	var wordmark:String="N O V A" if brand.name==Brand.DEFAULT_NAME else brand.name
	var pt:=Brand.fit(font,wordmark,122,1490)
	c.draw_string(font,Vector2(0,575+pt*.34),wordmark,HORIZONTAL_ALIGNMENT_CENTER,1920,pt,Color("fff3db"))
	pt=Brand.fit(font,title,58,1380)
	c.draw_string(font,Vector2(0,694+pt*.34),title,HORIZONTAL_ALIGNMENT_CENTER,1920,pt,gold)
	var half:=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x*.5
	for side in [-1,1]:
		var point:=Vector2(960+side*(half+46),694)
		c.draw_circle(point,5,gold)
		c.draw_line(point+Vector2(side*16,0),point+Vector2(side*137,0),Color(gold,.55),2.,true)
	if brand.message:
		pt=Brand.fit(font,brand.message,39,1600)
		c.draw_string(font,Vector2(0,826),brand.message,HORIZONTAL_ALIGNMENT_CENTER,1920,pt,Color("cdd9fc"))

func paint_orbit(c:Control,core:Vector2,gold:Color):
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
