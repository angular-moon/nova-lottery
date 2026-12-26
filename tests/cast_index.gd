extends SceneTree

const Library = preload("res://scripts/portraits.gd")
var lib:=Library.new()
var sheet:=SubViewport.new()
var canvas:=Node2D.new()
var font:=SystemFont.new()

func _initialize():
	build.call_deferred()

func build():
	lib.load_art()
	font.font_names=PackedStringArray(["Microsoft YaHei","DengXian"])
	font.font_weight=600
	sheet.size=Vector2i(1920,1438)
	sheet.disable_3d=true
	sheet.render_target_update_mode=SubViewport.UPDATE_ONCE
	root.add_child(sheet)
	sheet.add_child(canvas)
	canvas.draw.connect(layout)
	await RenderingServer.frame_post_draw
	sheet.get_texture().get_image().save_png("res://preview/roles.png")
	quit()

func layout():
	canvas.draw_rect(Rect2(0,0,1920,1438),Color("070b20"))
	canvas.draw_string(font,Vector2(62,80),"N O V A    /    角色编号",HORIZONTAL_ALIGNMENT_LEFT,-1,43,Color("ffe2ac"))
	canvas.draw_string(font,Vector2(0,77),"星耀盛典    ·    48 位角色",HORIZONTAL_ALIGNMENT_RIGHT,1858,26,Color("acbee9"))
	for i in 48:
		var c:=Vector2(148+(i%8)*232,237+(i/8)*213)
		var color := Color(["f8c982","bd96ff","84daff"][(i/4)%3])
		canvas.draw_circle(c,79,color.darkened(.67))
		var area:=lib.face(i)
		var disc:=PackedVector2Array()
		var uv:=PackedVector2Array()
		for j in 96:
			var dir:= Vector2.from_angle(TAU*j/96.)
			disc.append(c+dir*78.)
			uv.append(area.get_center()+dir*.5*area.size)
		canvas.draw_colored_polygon(disc,Color.WHITE,uv,lib.sheets[i/4])
		canvas.draw_circle(c,79,color,false,2.,true)
		canvas.draw_string(font,c+Vector2(-113.,113),"%02d   ·   %s"%[i+1,lib.gender(i)],HORIZONTAL_ALIGNMENT_CENTER,226,25,color)
