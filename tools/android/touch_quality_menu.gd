extends PanelContainer

const Quality=preload("res://scripts/touch_quality.gd")

var panel:=PanelContainer.new()
var anchor:Button

func open(ui,button:Button,select:Callable):
	# Share the desk's Back handling. The scrim absorbs the whole tap,
	# including presses above a draw button or the full-screen toggle.
	ui.close_sheet()
	ui.sheet=self
	anchor=button
	var scrim:StyleBoxFlat=ui.style(Color("04091980"),Color.TRANSPARENT,0)
	# Dim through the cutout margins, keeping the rows inside the safe area.
	scrim.expand_margin_left=ui.insets.x
	scrim.expand_margin_top=ui.insets.y
	scrim.expand_margin_right=ui.insets.z
	scrim.expand_margin_bottom=ui.insets.w
	add_theme_stylebox_override("panel",scrim)
	mouse_filter=Control.MOUSE_FILTER_STOP
	ui.safe.add_child(self)
	var outside:=Button.new()
	outside.flat=true
	outside.focus_mode=Control.FOCUS_NONE
	outside.accessibility_name="关闭画质选择"
	for mode in ["normal","hover","pressed","hover_pressed"]:
		outside.add_theme_stylebox_override(mode,StyleBoxEmpty.new())
	outside.pressed.connect(ui.close_sheet)
	add_child(outside)
	var surface:StyleBoxFlat=ui.style(Color("101c33"),Color("465c81"),16,10)
	surface.shadow_color=Color("02061588")
	surface.shadow_size=12
	surface.shadow_offset=Vector2(0,5)
	panel.add_theme_stylebox_override("panel",surface)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	outside.add_child(panel)
	var rows:VBoxContainer=ui.column(panel,6)
	var title:HBoxContainer=ui.row(rows)
	ui.label(title," 选择画质",16)
	var target:Label=ui.label(title,"目标帧率  ",12,ui.MUTED)
	target.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_option(ui,rows,Quality.ULTRA,"原生分辨率",60,select)
	_option(ui,rows,Quality.HD,"80% 分辨率",60,select)
	_option(ui,rows,Quality.SMOOTH,"动态分辨率",30,select)
	resized.connect(_place)
	anchor.item_rect_changed.connect(_place)
	panel.minimum_size_changed.connect(_place)
	_place()

func _place():
	if not is_inside_tree() or size.x<=24:
		return
	panel.size=Vector2(minf(304.,size.x-24),panel.get_combined_minimum_size().y)
	var button:=anchor.get_global_rect()
	var x:=button.get_center().x-global_position.x-panel.size.x*.5
	var y:=button.end.y-global_position.y+8
	panel.position=Vector2(clampf(x,12.,size.x-panel.size.x-12.),minf(y,size.y-panel.size.y-10.)).round()

func _option(ui,parent:Control,index:int,detail:String,fps:int,select:Callable):
	var current:bool=ui.quality.preset==index
	var ink:Color=ui.GOLD if current else ui.PEARL
	var button:Button=ui.button(parent,"",select.bind(index),"item",true)
	button.name="Preset%d"%index
	button.custom_minimum_size.y=54
	button.accessibility_name=("%s画质，%s，目标每秒%d帧"%[Quality.TITLES[index],detail,fps])+("，已选中" if current else "")
	if current:
		button.add_theme_stylebox_override("normal",ui.style(Color("323044"),Color("be9b65"),12))
	var line:HBoxContainer=ui.row(button,7)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left=38
	line.offset_right=-12
	var title:Label=ui.label(line,Quality.TITLES[index],16,ink)
	title.size_flags_horizontal=Control.SIZE_FILL
	title.custom_minimum_size.x=38
	ui.label(line,detail,13,ui.MUTED)
	var rate:Label=ui.label(line,"%d 帧"%fps,14,ink)
	rate.size_flags_horizontal=Control.SIZE_FILL
	rate.custom_minimum_size.x=48
	rate.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	ui._ignore_pointer(line)
	button.draw.connect(func():
		var center:=Vector2(19,button.size.y*.5)
		button.draw_circle(center,8,ink if current else ui.MUTED,current,-1. if current else 1.3,true)
		if current:
			var tick:=PackedVector2Array([center+Vector2(-4,0),center+Vector2(-1,3),center+Vector2(4,-3)])
			button.draw_polyline(tick,ui.INK,1.8,true))
