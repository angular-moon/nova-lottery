extends PanelContainer

const MAX_WIDTH:=344.
const FONT_SIZE:=13
const LEFT:=30.
const RIGHT:=12.

var caption:=Label.new()
var surface:=StyleBoxFlat.new()
var fade:Tween
var warning:=false
var accent:Color
var natural_width:=0.

func _ready():
	hide()
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override("font_size",FONT_SIZE)
	caption.add_theme_color_override("font_color",Color("f1f5ff"))
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.max_lines_visible=2
	caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(caption)
	surface.bg_color=Color("111f38f2")
	surface.set_corner_radius_all(15)
	surface.set_border_width_all(1)
	surface.set_content_margin_all(5)
	surface.content_margin_left=LEFT
	surface.content_margin_right=RIGHT
	surface.shadow_color=Color("02091955")
	surface.shadow_size=4
	surface.shadow_offset=Vector2(0,2)
	add_theme_stylebox_override("panel",surface)

func _draw():
	var center:=Vector2(16,size.y*.5)
	draw_circle(center,7,accent,true,-1.,true)
	var ink:=Color("10192d")
	if warning:
		draw_line(center+Vector2(0,-4),center+Vector2(0,1),ink,1.8,true)
		draw_circle(center+Vector2(0,3.5),1.,ink,true,-1.,true)
	else:
		draw_polyline(PackedVector2Array([center+Vector2(-3.5,0),center+Vector2(-1,2.5),
			center+Vector2(4,-2.5)]),ink,1.7,true)

func present(message:String,problem:bool,color:Color):
	# Reuse a single surface. Repeated callbacks must not stack timers or
	# extend an identical message indefinitely.
	if visible and warning==problem and caption.text==message:
		return
	dismiss()
	warning=problem
	accent=color
	surface.border_color=Color(accent,.46)
	caption.text=message
	accessibility_name=message
	var font:=caption.get_theme_font("font")
	natural_width=ceilf(font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,FONT_SIZE).x)+LEFT+RIGHT+2.
	modulate.a=1.
	show()
	queue_redraw()
	var hold:=clampf(.8+message.length()*.035,1.,1.55)
	if problem:
		hold=clampf(1.35+message.length()*.035,1.65,2.25)
	fade=create_tween()
	fade.tween_interval(hold)
	fade.tween_property(self,"modulate:a",0.,.16)
	fade.tween_callback(hide)

func dismiss():
	if fade:
		fade.kill()
		fade=null
	hide()

func place(area:Rect2,gap:Rect2,has_actions:bool):
	var width:=minf(natural_width,minf(MAX_WIDTH,maxf(1.,area.size.x-24.)))
	size=Vector2(width,0)
	if size.x<=gap.size.x and size.y<=gap.size.y and area.encloses(gap):
		position=(gap.get_center()-size*.5).round()
		return
	# Leave space for the action row unless a tall keyboard has hidden it.
	var bottom:=80. if has_actions and area.size.y>=224. else 10.
	position=Vector2(area.get_center().x-size.x*.5,maxf(area.position.y,area.end.y-bottom-size.y)).round()
	var focus:=get_viewport().gui_get_focus_owner()
	if (focus is LineEdit or focus is TextEdit) and get_global_rect().intersects(focus.get_global_rect()):
		position.y=area.position.y+6
