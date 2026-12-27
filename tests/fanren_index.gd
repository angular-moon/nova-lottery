extends SceneTree

# The review run captures every live gallery page. Reuse its actual card faces,
# including the in-engine matte and typography, for the printable ID reference.
const Library=preload("res://scripts/portraits.gd")
const Paths=preload("res://tests/paths.gd")
const ROW:=362
const WIDTH:=1920
const HEIGHT:=3060
var viewport:=SubViewport.new()
var canvas:=Node2D.new()
var font:=SystemFont.new()
var lib:=Library.new(Library.FANREN)
var pages:Array[Texture2D]=[]
var faces:="--faces" in OS.get_cmdline_user_args()

func _initialize():
	run.call_deferred()

func run():
	if faces:
		lib.load_art()
	else:
		for page in ceili(lib.count/4.):
			var path:=Paths.review("fanren-gallery"+("-%02d"%(page+1) if page>0 else ""))
			var jpg:=Image.load_from_file(path)
			assert(jpg and jpg.get_size()==Vector2i(1440,810),"Run tests/fanren.gd with --review first")
			jpg.generate_mipmaps()
			pages.append(ImageTexture.create_from_image(jpg))
	font.font_names=PackedStringArray(["Microsoft YaHei","DengXian","Noto Sans CJK SC"])
	font.font_weight=600
	viewport.size=Vector2i(WIDTH,HEIGHT) if not faces else Vector2i(1440,1440)
	viewport.disable_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	root.add_child(viewport)
	viewport.add_child(canvas)
	canvas.draw.connect(layout)
	await RenderingServer.frame_post_draw
	var render:=viewport.get_texture().get_image()
	if faces:
		assert(render.save_png(Paths.review("fanren-faces"))==OK)
	else:
		assert(render.save_jpg("res://preview/fanren-roles.jpg",.94)==OK)
	quit()

func layout():
	canvas.draw_rect(Rect2(Vector2.ZERO,viewport.size),Color("06141a"))
	var ivory:=Color("ffe5b1")
	var blue:=Color("9ecdcf")
	if not faces:
		canvas.draw_string(lib.calligraphy,Vector2(55,81),"凡人修仙传  ·  人界篇",HORIZONTAL_ALIGNMENT_LEFT,-1,57,ivory)
		canvas.draw_string(font,Vector2(0,73),"N O V A     /     角色编号      49 – 107",HORIZONTAL_ALIGNMENT_RIGHT,1858,29,blue)
		canvas.draw_line(Vector2(60,115),Vector2(1860,115),Color("856e4e"),2.)
	for i in lib.count:
		var actor:=lib.first+i
		if faces:
			var c:=Vector2(90+(i%8)*180,81+(i/8)*180)
			var area:=lib.face(actor)
			var disc:=PackedVector2Array()
			var uv:=PackedVector2Array()
			for j in 64:
				var v:=Vector2.from_angle(TAU*j/64.)
				disc.append(c+v*72.)
				uv.append(area.get_center()+v*.5*area.size)
			canvas.draw_colored_polygon(disc,Color.WHITE,uv,lib.texture(actor))
			canvas.draw_string(font,c+Vector2(-85,92),str(actor+1),HORIZONTAL_ALIGNMENT_CENTER,170,17,ivory)
			continue
		var count:=mini(4,lib.count-(i/4)*4)
		var remaining:=mini(8,lib.count-(i/8)*8)
		var cx:=720.+(i%4-(count-1.)*.5)*447.*.75
		var pos:=Vector2(WIDTH*.5+(i%8-(remaining-1.)*.5)*227.,141+(i/8)*ROW)
		var rect:=Rect2(pos-Vector2(103,0),Vector2(206,307))
		canvas.draw_texture_rect_region(pages[i/4],rect,Rect2(cx-161.,147.,322.,480.))
		canvas.draw_string(font,pos+Vector2(-100,334),"%d   ·   %s"%[actor+1,lib.gender(actor)],HORIZONTAL_ALIGNMENT_CENTER,200,23,ivory if i%4<2 else blue)
