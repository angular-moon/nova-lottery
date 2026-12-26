extends Node2D

const DESK:=Rect2(1310,46,178,60)
const GALLERY := Rect2(1510,46,184,60)
const RETURN := Rect2(1676,46,184,60)
const SHUFFLE := Rect2(1458,46,196,60)
const COMPARE := Rect2(1252,46,184,60)
const GOLD := Color("ffdd9d")
const PEARL := Color("fff3ce")
const WHITE := Color("e6eeff")
const SUB := Color("acbbdb")
const PANEL := Color(.04,.058,.14,.85)
const PRIMARY := Rect2(793,922,334,86)
const HOT := {
	"audio": Rect2(1718,46,60,60),
	"screen": Rect2(1800,46,60,60),
	"prev": Rect2(694,122,58,58),
	"next": Rect2(1168,122,58,58),
	"draw": PRIMARY,
	"history": Rect2(1646,950,219,76)
}
var stage
var font: Font
var small := SystemFont.new()
var latin := SystemFont.new()
var pool
var hover := ""
const Grades=preload("res://scripts/grades.gd")
var fade := 1.
var gold_fill := GradientTexture2D.new()

func setup(owner_stage):
	stage = owner_stage
	pool = stage.pool
	font = stage.font
	small.font_names = stage.font.font_names
	latin.font_names = PackedStringArray(["Bahnschrift","Arial"])
	latin.font_weight = 600
	var g := Gradient.new()
	g.colors = PackedColorArray([Color("fff5cb"),Color("ffde97"),Color("f3b75e")])
	g.offsets = PackedFloat32Array([0.,.48,1.])
	gold_fill.gradient = g
	gold_fill.width = 4
	gold_fill.height = 128
	gold_fill.fill_to = Vector2.DOWN

func hit() -> String:
	if stage.clean:
		return ""
	var m := get_local_mouse_position()
	if stage.collection.gallery:
		if stage.collection.history:
			if RETURN.has_point(m):
				return "close"
			if m.distance_to(Vector2(776,982))<41.:
				return "page_left"
			if m.distance_to(Vector2(1144,982))<41.:
				return "page_right"
			if stage.collection.hovered(m)>=0:
				return "choose"
			return ""
		if SHUFFLE.has_point(m):
			return "style"
		if COMPARE.has_point(m):
			return "compare"
		if RETURN.has_point(m):
			return "gallery"
		if stage.collection.hovered(m)>=0:
			return "choose"
		return ""
	if stage.session and (stage.idle() or stage.done()) and DESK.has_point(m):
		return "console"
	if stage.idle() and GALLERY.has_point(m):
		return "gallery"
	if stage.busy():
		return ""
	for key in HOT:
		if HOT[key].has_point(m):
			if key=="draw" and stage.idle() and stage.session and not stage.session.next_count():
				return ""
			if key in ["prev","next"] and not stage.idle():
				continue
			if key=="history" and not (stage.idle() or stage.done()):
				continue
			return key
	return ""

func _process(_dt):
	hover = hit()
	if not stage.projected:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if hover else Input.CURSOR_ARROW)
	queue_redraw()

func label(s:String,x:float,y:float,size:int,c:Color=WHITE,f:Font=font,spacing:=0.):
	var w := f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x+spacing*(s.length()-1)
	var pos := Vector2(round(x-w*.5),round(y+(f.get_ascent(size)-f.get_descent(size))*.5))
	if spacing==0.:
		draw_string(f,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)
	else:
		for ch in s:
			draw_string(f,pos,ch,HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)
			pos.x+=f.get_string_size(ch,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x+spacing

func line(a:Vector2,b:Vector2,c:Color,w:=1.4):
	draw_line(a,b,c,w,true)

func path(points:Array,c:Color,width:=2.):
	draw_polyline(PackedVector2Array(points),c,width,true)

func box(rect:Rect2,radius:int,c:Color,edge:=Color.TRANSPARENT,glow:=Color.TRANSPARENT,strength:=0):
	var style := StyleBoxFlat.new()
	style.bg_color = c
	style.set_corner_radius_all(radius)
	style.border_color = edge
	style.set_border_width_all(1)
	style.shadow_color = glow
	style.shadow_size = strength
	draw_style_box(style,rect)

func twinkle(p:Vector2,r:float,c:Color,aspect:=1.):
	var poly := PackedVector2Array()
	for i in 8:
		var a := TAU*i/8.
		poly.append(p+Vector2(cos(a)*aspect,sin(a))*r*(.27 if i%2 else 1.))
	draw_colored_polygon(poly,c)

func arrow(p:Vector2,dir:float,on:bool):
	var col := PEARL if on else Color(GOLD,.69)
	if on:
		draw_circle(p,26,Color(GOLD,.12))
	path([p+Vector2(-4*dir,-10),p+Vector2(6*dir,0),p+Vector2(-4*dir,10)],col,2.5)

func _draw():
	if not stage.galaxy.ready_for_show:
		return
	var t:float = stage.galaxy.time
	if fade<.01:
		return
	self_modulate.a = fade
	# Orbital emblem.
	var logo := Vector2(86,77)
	twinkle(logo,36,GOLD,.74)
	for s in [-1,1]:
		var points := []
		for j in 41:
			var a := (.08+j/40.*.8)*PI
			points.append(logo+Vector2(cos(a)*39.,sin(a)*11.).rotated(-.6)*s)
		path(points,PEARL,2.2)
	twinkle(logo+Vector2(22,-25),6.,PEARL)
	label("NOVA",208,77,45,PEARL,latin,6.)
	line(Vector2(312,60),Vector2(312,94),Color(WHITE,.36))
	if stage.session:
		var session=stage.session
		var title:String=session.data.title
		var point_size:=mini(27,int(8600./maxf(1.,font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,27).x)))
		if point_size<17:
			title=title.left(17)+"…"
			point_size=17
		draw_string(font,Vector2(332,86),title,HORIZONTAL_ALIGNMENT_LEFT,336,point_size,WHITE)
		if session.rehearsal and not stage.clean:
			box(Rect2(64,126,158,43),20,Color("4b321c"),GOLD)
			label("彩排模式",143,147,22,GOLD)
		if not stage.clean and not stage.collection.gallery and (stage.idle() or stage.done()):
			box(DESK,30,Color(WHITE,.14 if hover=="console" else .045),Color(WHITE,.45))
			label("控制台  F2",DESK.get_center().x,76,22,WHITE,small)
			if stage.done():
				var gift:String=session.data.prizes[pool.prize].gift
				if gift:
					label(gift,960,882,mini(26,650/gift.length()),PEARL,small)
	else:
		label("星耀盛典",407,76,29,WHITE,font,5.)
	if stage.clean:
		audience(t)
		return
	if stage.idle() or stage.collection.gallery:
		gallery_button()
	if stage.collection.gallery:
		collection_page()
		return
	for k in ["audio","screen"]:
		var p:Vector2 = HOT[k].get_center()
		draw_circle(p,29,Color(WHITE,.17 if hover==k else .05))
		draw_circle(p,29,Color(WHITE,.5 if hover==k else .23),false,1.4,true)
		if k=="screen":
			for sx in [-1,1]:
				for sy in [-1,1]:
					path([p+Vector2(5*sx,12*sy),p+Vector2(12*sx,12*sy),p+Vector2(12*sx,5*sy)],WHITE,2.4)
		else:
			path([p+Vector2(-14,-5),p+Vector2(-8,-5),p+Vector2(-1,-11),p+Vector2(-1,11),p+Vector2(-8,5),p+Vector2(-14,5),p+Vector2(-14,-5)],WHITE,2.)
			if stage.sound.muted:
				line(p+Vector2(5,-5),p+Vector2(15,5),WHITE,2.2)
				line(p+Vector2(5,5),p+Vector2(15,-5),WHITE,2.2)
			else:
				for r in [8,14]:
					draw_arc(p+Vector2(-1,0),r,-.82,.82,16,WHITE,2.3,true)
	if stage.done() or stage.phase>=Grades.FLIP:
		win_header(t)
		trigger(t)
		footer()
		return
	if not stage.idle():
		trigger(t)
		return
	prize_heading(true)
	if stage.session:
		var spec:Dictionary=stage.session.data.prizes[pool.prize]
		var remaining:int=stage.session.left(pool.prize)
		var batch:int=stage.session.next_count()
		var hint:="已抽 %d / %d    ·    本轮 %d 人"%[spec.quota-remaining,spec.quota,batch]
		if not batch:
			if stage.session.total()==pool.records.size():
				hint="全部奖项已抽完   ·   F2 导出结果"
			elif not stage.session.can_draw_any():
				hint="没有可抽人员   ·   F2 返回控制台"
			elif remaining>0:
				hint="本档无人可抽   ·   左右键切换奖项"
			else:
				hint=("本档未启用" if spec.quota==0 else "本档已抽完")+"   ·   左右键切换奖项"
		box(Rect2(705,838,510,54),27,Color(.012,.023,.06,.81),Color(GOLD,.26))
		label(hint,960,865,24,PEARL,small)
	trigger(t)
	footer()

func audience(t:float):
	if stage.collection.history:
		collection_page()
	elif stage.done() or stage.phase>=Grades.FLIP:
		win_header(t)
		var gift:String=stage.session.data.prizes[pool.prize].gift
		if gift:
			label(gift,960,941,mini(38,910/gift.length()),PEARL,font,2.)
	elif stage.idle():
		prize_heading(false)

func prize_heading(interactive:bool):
	for side in [-1,1]:
		var diamond := Vector2(960+side*134,85)
		twinkle(diamond,7,GOLD)
		line(diamond+Vector2(side*14,0),diamond+Vector2(side*107,0),Color(GOLD,.51))
		if interactive:
			var key := "prev" if side==-1 else "next"
			arrow(HOT[key].get_center(),side,hover==key)
	label(Grades.RARITY[pool.prize]+"  ·  "+Grades.NAMES[pool.prize],960,85,21,Color(Grades.METALS[pool.prize]),font,4.)
	label(pool.PRIZES[pool.prize],960,152,mini(70,325/pool.PRIZES[pool.prize].length()),PEARL,font,5.)
	if stage.session:
		var spec:Dictionary=stage.session.data.prizes[pool.prize]
		if spec.gift:
			label(spec.gift,960,223,mini(29,600/spec.gift.length()),PEARL,small)

func trigger(t:float):
	var resting:bool = stage.idle()
	var done:bool = stage.done()
	var msg := "开始抽奖" if resting else ("下一轮" if done else "揭晓大奖")
	if (pool.remaining.is_empty() or (stage.session and not stage.session.next_count())) and resting:
		msg="未启用" if stage.session and stage.session.data.prizes[pool.prize].quota==0 else "已抽完"
		if stage.session and stage.session.left(pool.prize)>0:
			msg="无人可抽"
	if stage.state==stage.Mode.SPIN and stage.session:
		label("Esc  取消本轮",960,1040,21,SUB,small)
	var rect := PRIMARY
	if hover=="draw":
		rect=rect.grow(3.)
	box(rect.grow(6),52,Color(GOLD,.06),Color(GOLD,.58),Color(1.,.62,.12,.19+.08*sin(t*2.)),30)
	
	# Rounded gold fill, drawn in horizontal strips.
	for j in int(rect.size.y):
		var r := rect.size.y*.5
		var d := r-sqrt(maxf(0.,r*r-pow(j+.5-r,2.)))
		draw_rect(Rect2(rect.position+Vector2(d,j),Vector2(rect.size.x-d*2.,1.12)),gold_fill.gradient.sample(j/rect.size.y))
	box(rect,48,Color(1.,1.,1.,.12 if hover=="draw" else 0.),PEARL)
	var ink := Color("43260e")
	if resting:
		draw_colored_polygon(PackedVector2Array([Vector2(841,952),Vector2(841,978),Vector2(862,965)]),ink)
	else:
		twinkle(Vector2(851,965),16,ink)
	label(msg,945,964,33,ink,font,3.)
	box(Rect2(1033,949,68,33),7,Color(ink,.02),Color(ink,.55))
	label("SPACE",1067,966,16,ink,latin,1.)

func footer():
	var p := Vector2(81,987)
	for s in [0,1]:
		var q := p+Vector2(12*s,-3*s)
		var c := WHITE if s==0 else SUB
		draw_circle(q+Vector2(0,-8),6,c,false,2.,true)
		draw_arc(q+Vector2(0,11),10.,PI,TAU,18,c,2.2,true)
	label("本档候选",168,987,23,SUB,small,2.)
	label("1,000" if pool.remaining.size()==1000 else str(pool.remaining.size()),282,988,34,WHITE,latin)
	p = Vector2(1697,987)
	var tint := GOLD if hover=="history" else WHITE
	draw_arc(p,14,-PI*.82,PI*1.07,42,tint,2.2,true)
	path([p+Vector2(-15,-13),p+Vector2(-14,-5),p+Vector2(-6,-7)],tint,2.2)
	path([p+Vector2(0,-8),p,p+Vector2(6,4)],tint,2.2)
	label("中奖收藏",1788,987,24,tint,small,2.)

func gallery_button():
	var open:bool = stage.collection.gallery
	var selected := hover=="gallery" or hover=="close"
	var pos := RETURN if open else GALLERY
	box(pos,30,Color(GOLD,.19 if selected else .065),Color(GOLD,.6 if selected else .33))
	var o:=pos.position+Vector2(34,30)
	if open:
		if not stage.collection.history:
			var comparing:bool=stage.collection.comparison>=0
			box(COMPARE,30,Color(GOLD,.2 if hover=="compare" or comparing else .08),Color(GOLD,.6))
			label("返回图鉴" if comparing else "对比四档",COMPARE.get_center().x,75,23,PEARL,small,2.)
			box(SHUFFLE,30,Color(GOLD,.2 if hover=="style" else .08),Color(GOLD,.6))
			var c:=SHUFFLE.position+Vector2(35,30)
			draw_arc(c,11,-.42,PI*1.45,36,PEARL,2.2,true)
			path([c+Vector2(4,-7),c+Vector2(11,-3),c+Vector2(13,-11)],PEARL,2.)
			label("下一位" if comparing else "下一组",SHUFFLE.position.x+114,75,23,PEARL,small,2.)
		path([o+Vector2(1,-10),o+Vector2(-9,0),o+Vector2(1,10)],PEARL,2.)
		line(o-Vector2(9,0),o+Vector2(12,0),PEARL,2.)
	else:
		path([o+Vector2(-12,8),o+Vector2(-17,-10),o+Vector2(-5,-14)],GOLD,2.)
		draw_set_transform(o,.18)
		draw_rect(Rect2(-8,-12,19,25),GOLD,false,1.8,true)
		twinkle(Vector2(1.5,.5),6,PEARL,.76)
		draw_set_transform(Vector2.ZERO)
	label(("返回收藏" if stage.collection.focus>=0 else "返回抽奖") if open else "闪卡图鉴",pos.position.x+111,75,23,PEARL,small,2.)

func collection_page():
	var gallery=stage.collection
	var wall:bool = gallery.history
	var total:int=pool.records.size()
	var detail:bool=gallery.focus>=0
	var comparing:bool=gallery.comparison>=0
	var title := "中奖收藏" if wall else ("四档对比" if comparing else "闪卡图鉴")
	label(title,960,89,49,PEARL,font,10.)
	for s in [-1,1]:
		twinkle(Vector2(960+s*167,92),10,GOLD)
		line(Vector2(960+s*187,92),Vector2(960+s*258,92),Color(GOLD,.45))
	if wall:
		if total==0:
			twinkle(Vector2(960,489),51,PEARL)
			label("还没有中奖记录",960,612,32,WHITE,font,3.)
			return
		if not stage.clean:
			label("本场已抽出 %d 人次"%total,960,153,24,SUB,small,2.)
		for i in gallery.count():
			if detail and i!=gallery.focus:
				continue
			var rank:int=pool.records[gallery.page*4+i].rank
			var x:float=960. if detail else gallery.slot(i).x
			label(Grades.RARITY[rank]+"  ·  "+pool.PRIZES[rank],x,902 if detail else 881,28,Color(Grades.METALS[rank]),font,3.)
		var pages:int=ceili(total/4.)
		if stage.clean:
			return
		if detail:
			label("点击卡片返回收藏",960,989,22,SUB,small,2.)
		else:
			if gallery.page>0:
				arrow(Vector2(776,982),-1,hover=="page_left")
			if gallery.page<pages-1:
				arrow(Vector2(1144,982),1,hover=="page_right")
			label("%d  /  %d"%[gallery.page+1,pages],960,982,24,WHITE,latin,3.)
	else:
		var heading := "%s    %02d / 12"%[gallery.library.SERIES[gallery.sheet%3],gallery.sheet+1]
		if comparing:
			heading="%s    角色 %02d  ·  %s"%[gallery.library.SERIES[(gallery.comparison/4)%3],gallery.comparison+1,gallery.library.gender(gallery.comparison)]
		label(heading,960,158,24,GOLD,small,3.)
		for i in 4:
			var card=gallery.cards[i]
			var x:float=gallery.slot(i).x
			var tint:=Color(Grades.METALS[i])
			var detail_text := "角色 %02d  ·  %s"%[card.actor+1,gallery.library.gender(card.actor)]
			if comparing:
				detail_text="演出 %.1f 秒"%[Grades.INTRO[i]+Grades.REVEAL[i]]
			label(detail_text,x,884,22,WHITE,small,2.)
			if i==pool.prize:
				twinkle(Vector2(x-90,884),8,tint)
				twinkle(Vector2(x+90,884),8,tint)
		var instructions := "滚轮切换造型   ·   右键对比该角色的四档闪卡   ·   左键选择奖项"
		if comparing:
			instructions="滚轮切换角色   ·   右键返回图鉴   ·   左键选择奖项"
		label(instructions,960,989,25,WHITE,small,2.)

func win_header(t:float):
	var rank:int=pool.prize
	var tint:=Color(Grades.METALS[rank])
	label(Grades.RARITY[rank]+"  ·  "+Grades.NAMES[rank],960,43,22,tint,font,4.)
	label(pool.PRIZES[rank],960,103,mini(58,312/pool.PRIZES[rank].length()),PEARL,font,5.)
	for s in [-1,1]:
		twinkle(Vector2(960+209*s,105),11.,tint)
		line(Vector2(960+s*225,105),Vector2(960+s*296,105),Color(tint,.6))
	if rank==0:
		draw_set_transform(Vector2(960,181+sin(t*2.)*4.),sin(t*1.64)*.044)
		var pts:=[Vector2(-58,-19),Vector2(-25,1),Vector2(0,-31),Vector2(25,1),Vector2(58,-19),Vector2(43,17),Vector2(-43,17)]
		draw_polygon(PackedVector2Array(pts),PackedColorArray([PEARL,GOLD,Color.WHITE,GOLD,PEARL,GOLD,Color("e48323")]))
		path(pts,PEARL,1.6)
		line(Vector2(-42,23),Vector2(42,23),GOLD,4.)
		twinkle(Vector2(0,3),13.,Color("d63328"),.85)
		for i in [0,2,4]:
			twinkle(pts[i],10.,PEARL)
		draw_set_transform(Vector2.ZERO)
