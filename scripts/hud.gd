extends Node2D

const DESK:=Rect2(1268,46,158,60)
const GALLERY := Rect2(1442,46,174,60)
const RETURN := Rect2(1676,46,184,60)
const SHUFFLE := Rect2(1458,46,196,60)
const COMPARE := Rect2(1252,46,184,60)
const FANREN_PREV := Vector2(680,157)
const FANREN_NEXT := Vector2(1240,157)
const GOLD := Color("ffdd9d")
const PEARL := Color("fff3ce")
const WHITE := Color("e6eeff")
const SUB := Color("acbbdb")
const PANEL := Color(.04,.058,.14,.85)
const PRIMARY := Rect2(793,922,334,86)
const HOT := {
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
var mixer:=preload("res://scripts/live_mixer.gd").new()
var mix_text := ""
var mix_until := 0
const Grades=preload("res://scripts/grades.gd")
const Brand=preload("res://scripts/branding.gd")
var brand_name:=Brand.DEFAULT_NAME
var brand_icon:Texture2D
var fade := 1.
const Art = preload("res://scripts/hud_art.gd")

func setup(owner_stage):
	stage = owner_stage
	pool = stage.pool
	font = stage.font
	if stage.session:
		brand_name=stage.session.data.brand.name
		brand_icon=Brand.texture(stage.session.data.brand)
	small.font_names = stage.font.font_names
	latin.font_names = PackedStringArray(["Bahnschrift","Arial"])
	latin.font_weight = 600
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(mixer)
	mixer.setup(stage)
	mixer.hide()

func icon(key:String,center:Vector2,color:Color,side:=32.):
	var size:=Vector2.ONE*side
	draw_texture_rect(Art.texture(key),Rect2(center-size*.5,size),false,color)

# The right toolbar and its hit boxes move together when the view grows wider.
func right(rect:Rect2) -> Rect2:
	return Rect2(rect.position+Vector2(position.x,0),rect.size)

func hot_rect(key:String) -> Rect2:
	return right(HOT[key]) if key in ["screen","history"] else HOT[key]

func hit(m:Vector2=get_local_mouse_position()) -> String:
	if stage.clean:
		return ""
	if stage.saving():
		return "screen" if hot_rect("screen").has_point(m) else ""
	if stage.collection.gallery:
		if stage.collection.history:
			if right(RETURN).has_point(m):
				return "close"
			if m.distance_to(Vector2(776,982))<41.:
				return "page_left"
			if m.distance_to(Vector2(1144,982))<41.:
				return "page_right"
			if stage.collection.hovered(m)>=0:
				return "choose"
			return ""
		if stage.library.fanren:
			if m.distance_to(FANREN_PREV)<34.:
				return "style_back"
			if m.distance_to(FANREN_NEXT)<34.:
				return "style"
		if right(SHUFFLE).has_point(m):
			return "style"
		if right(COMPARE).has_point(m):
			return "compare"
		if right(RETURN).has_point(m):
			return "gallery"
		if stage.collection.hovered(m)>=0:
			return "choose"
		return ""
	if stage.session and (stage.idle() or stage.done()) and right(DESK).has_point(m):
		return "console"
	if stage.idle() and right(GALLERY).has_point(m):
		return "gallery"
	if stage.busy():
		return ""
	for key in HOT:
		if hot_rect(key).has_point(m):
			if key=="draw" and stage.idle() and not stage.can_draw():
				return ""
			if key in ["prev","next"] and not stage.idle():
				continue
			if key=="history" and not (stage.idle() or stage.done()):
				continue
			return key
	return ""

func _process(_dt):
	mixer.visible=stage.galaxy.ready_for_show and not stage.clean and not stage.collection.gallery and not stage.demo
	if not mixer.visible and mixer.panel.visible:
		mixer.toggle()
	if mixer.panel.visible:
		mixer.sync_motion()
	mixer.position=Vector2(1360+position.x,46)
	if not mixer.manager:
		mixer.speaker.icon=Art.texture("mute" if stage.sound.muted else "audio")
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
	style.corner_detail = 24
	style.anti_aliasing_size = 1.35
	style.border_color = edge
	style.set_border_width_all(2)
	style.shadow_color = glow
	style.shadow_size = strength
	draw_style_box(style,rect)

func twinkle(p:Vector2,r:float,c:Color):
	icon("star",p,c,2.*r)

func arrow(p:Vector2,dir:float,on:bool):
	var col := PEARL if on else Color(GOLD,.69)
	if on:
		draw_circle(p,26,Color(GOLD,.12),true,-1.,true)
	icon("next" if dir>0 else "prev",p,col)

func draw_logo():
	var logo := Vector2(86,77)
	if brand_icon:
		Brand.paint(self,brand_icon,logo,76)
		return
	icon("logo",logo,Color.WHITE,82.)

func show_mix(text:String):
	mix_text = text
	mix_until = 0 if mixer.panel.visible else Time.get_ticks_msec()+1800

func _draw():
	if not stage.galaxy.ready_for_show:
		return
	var t:float = stage.galaxy.time
	if fade<.01:
		return
	self_modulate.a = fade
	draw_set_transform(Vector2(-position.x,0))
	draw_logo()
	if brand_name==Brand.DEFAULT_NAME:
		label(brand_name,208,77,45,PEARL,latin,6.)
	else:
		label(brand_name,215,77,Brand.fit(font,brand_name,42,164),PEARL,font)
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
	else:
		label("星耀盛典",407,76,29,WHITE,font,5.)
	draw_set_transform(Vector2.ZERO)
	if stage.clean:
		audience(t)
		return
	if Time.get_ticks_msec()<mix_until:
		var notice:=right(Rect2(1596,124,264,49))
		box(notice,22,PANEL,Color(GOLD,.46))
		label(mix_text,notice.get_center().x,notice.get_center().y,21,GOLD,small)
	if stage.session and not stage.collection.gallery and (stage.idle() or stage.done()):
		var desk:=right(DESK)
		box(desk,30,Color(WHITE,.14 if hover=="console" else .045),Color(WHITE,.4))
		label("控制台  F2",desk.get_center().x,76,22,WHITE,small)
		if stage.done():
			var gift:String=stage.session.data.prizes[pool.prize].gift
			if gift:
				label(gift,960,882,mini(26,650/gift.length()),PEARL,small)
	if stage.idle() or stage.collection.gallery:
		gallery_button()
	if stage.collection.gallery:
		collection_page()
		return
	var rect:=hot_rect("screen")
	box(rect,30,Color(WHITE,.17 if hover=="screen" else .05),Color(WHITE,.5 if hover=="screen" else .26))
	icon("restore" if get_window().mode==Window.MODE_FULLSCREEN else "screen",rect.get_center(),WHITE,29.)
	if stage.done() or stage.phase>=Grades.FLIP:
		win_header(t)
		if stage.done():
			trigger(t)
			footer()
		return
	if stage.state==stage.Mode.RESET:
		return
	if not stage.idle():
		var tone:=Color(Grades.METALS[pool.tier])
		for side in [-1,1]:
			twinkle(Vector2(960+side*147,79),7.,tone)
			line(Vector2(960+side*165,79),Vector2(960+side*233,79),Color(tone,.52))
		label(stage.Motion.NAMES[stage.motion],960,79,32,PEARL,font,6.)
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
	label(Grades.RARITY[pool.tier]+"  ·  "+Grades.effect_name(pool.tier,stage.library.fanren),960,85,21,Color(Grades.METALS[pool.tier]),font,4.)
	label(pool.PRIZES[pool.prize],960,152,mini(70,325/pool.PRIZES[pool.prize].length()),PEARL,font,5.)
	if stage.session:
		var spec:Dictionary=stage.session.data.prizes[pool.prize]
		if spec.gift:
			label(spec.gift,960,223,mini(29,600/spec.gift.length()),PEARL,small)

func trigger(t:float):
	var resting:bool = stage.idle()
	var done:bool = stage.done()
	var msg := "开始抽奖" if resting else ("下一轮" if done else "揭晓大奖")
	if resting and not stage.can_draw():
		msg="未启用" if stage.session and stage.session.data.prizes[pool.prize].quota==0 else "已抽完"
		if stage.session and stage.session.left(pool.prize)>0:
			msg="无人可抽"
	var saving:bool=stage.show_save_notice()
	if saving:
		msg="正在保存"
	elif stage.state==stage.Mode.SPIN and stage.session and not stage.saving():
		label("Esc  取消本轮",960,1040,21,SUB,small)
	var rect := PRIMARY
	if hover=="draw":
		rect=rect.grow(3.)
	box(rect.grow(6),52,Color(GOLD,.06),Color(GOLD,.58),Color(1.,.62,.12,.19+.08*sin(t*2.)),30)
	draw_texture_rect(Art.texture("primary"),rect.grow(2.),false)
	var ink := Color("43260e")
	if saving:
		label(msg,960,964,33,ink,font,3.)
		return
	if resting:
		icon("play",Vector2(851,965),ink)
	else:
		twinkle(Vector2(851,965),16,ink)
	label(msg,945,964,33,ink,font,3.)
	box(Rect2(1033,949,68,33),7,Color(ink,.02),Color(ink,.55))
	label("SPACE",1067,966,16,ink,latin,1.)

func footer():
	icon("people",Vector2(87-position.x,987),WHITE,36.)
	label("本档候选",168-position.x,987,23,SUB,small,2.)
	label("1,000" if pool.remaining.size()==1000 else str(pool.remaining.size()),282-position.x,988,34,WHITE,latin)
	var rect:=hot_rect("history")
	var tint := GOLD if hover=="history" else WHITE
	icon("history",rect.position+Vector2(51,37),tint,35.)
	label("中奖名单",rect.position.x+142,987,24,tint,small,2.)

func gallery_button():
	var open:bool = stage.collection.gallery
	var selected := hover=="gallery" or hover=="close"
	var title := ("返回名单" if stage.collection.focus>=0 else "返回抽奖") if open else "闪卡图鉴"
	tool_button(RETURN if open else GALLERY,"back" if open else "gallery",title,selected)
	if open and not stage.collection.history:
		var comparing:bool=stage.collection.comparison>=0
		tool_button(COMPARE,"gallery" if comparing else "compare","返回图鉴" if comparing else "对比四档",hover=="compare" or comparing)
		tool_button(SHUFFLE,"cycle","下一位" if comparing else "下一组",hover=="style")

func tool_button(base:Rect2,key:String,title:String,active:bool):
	var rect:=right(base)
	box(rect,30,Color(GOLD,.2 if active else .08),Color(GOLD,.8 if active else .48))
	var center:=rect.get_center()
	var width:=small.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x+2.*(title.length()-1)
	icon(key,center-Vector2(width*.5+7,0),PEARL,30.)
	label(title,center.x+21,center.y-1,23,PEARL,small,2.)

func collection_page():
	var gallery=stage.collection
	var wall:bool = gallery.history
	var total:int=pool.records.size()
	var detail:bool=gallery.focus>=0
	var comparing:bool=gallery.comparison>=0
	var title := "中奖名单" if wall else ("四档对比" if comparing else "闪卡图鉴")
	label(title,960,89,54 if stage.library.fanren else 49,PEARL,stage.library.calligraphy if stage.library.fanren else font,10.)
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
			var tier:int=pool.tiers[rank]
			label(Grades.RARITY[tier]+"  ·  "+pool.PRIZES[rank],x,902 if detail else 881,28,Color(Grades.METALS[tier]),font,3.)
		var pages:int=ceili(total/4.)
		if stage.clean:
			return
		if detail:
			label("点击卡片返回名单",960,989,22,SUB,small,2.)
		else:
			if gallery.page>0:
				arrow(Vector2(776,982),-1,hover=="page_left")
			if gallery.page<pages-1:
				arrow(Vector2(1144,982),1,hover=="page_right")
			label("%d  /  %d"%[gallery.page+1,pages],960,982,24,WHITE,latin,3.)
	else:
		if stage.library.fanren:
			fanren_page(comparing)
			return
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
			if i==pool.tier:
				twinkle(Vector2(x-90,884),8,tint)
				twinkle(Vector2(x+90,884),8,tint)
		var instructions := "滚轮切换造型   ·   右键对比该角色的四档闪卡   ·   左键选择奖项"
		if comparing:
			instructions="滚轮切换角色   ·   右键返回图鉴   ·   左键选择奖项"
		label(instructions,960,989,25,WHITE,small,2.)

func fanren_page(comparing:bool):
	var gallery=stage.collection
	var title:="凡人修仙传  ·  人界篇    %02d / %02d"%[gallery.sheet+1,gallery.sheet_count()]
	if comparing:
		title="编号 %d  ·  %s"%[gallery.comparison+1,stage.library.NAMES[gallery.comparison-stage.library.first]]
	arrow(FANREN_PREV,-1,hover=="style_back")
	arrow(FANREN_NEXT,1,hover=="style")
	label(title,960,157,Brand.fit(stage.library.calligraphy,title,27,416),GOLD,stage.library.calligraphy,2.)
	for i in gallery.count():
		var x:float=gallery.slot(i).x
		var index:int=pool.prize_for_style(i)
		var prize:String=pool.PRIZES[index] if index>=0 else "特效预览"
		var text:String=Grades.RARITY[i]+"  ·  "+prize
		var tint:=Color(Grades.METALS[i]) if index>=0 else SUB
		var size:=Brand.fit(font,text,29,312)
		label(text,x,878,size,tint,font,1.)
		if comparing:
			var duration:float=Grades.INTRO[i]+Grades.REVEAL[i]
			label("%s  ·  %.1f 秒"%[Grades.effect_name(i,true),duration],x,928,23,WHITE,small,2.)
		else:
			var actor:int=gallery.cards[i].actor
			label("编号 %d  ·  %s"%[actor+1,stage.library.gender(actor)],x,928,22,SUB,small,2.)
		if i==pool.tier:
			var w:float=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x*.5+26.
			twinkle(Vector2(x-w,878),9,tint)
			twinkle(Vector2(x+w,878),9,tint)
	var instructions:="滚轮或 Tab 翻页   ·   右键对比四档   ·   左键选择奖项"
	if comparing:
		instructions="滚轮或 Tab 切换角色   ·   右键返回图鉴   ·   左键选择奖项"
	label(instructions,960,1002,24,WHITE,small,2.)

func win_header(t:float):
	var rank:int=pool.tier
	var tint:=Color(Grades.METALS[rank])
	label(Grades.RARITY[rank]+"  ·  "+Grades.effect_name(rank,stage.library.fanren),960,43,22,tint,font,4.)
	label(pool.PRIZES[pool.prize],960,103,mini(58,312/pool.PRIZES[pool.prize].length()),PEARL,font,5.)
	for s in [-1,1]:
		twinkle(Vector2(960+209*s,105),11.,tint)
		line(Vector2(960+s*225,105),Vector2(960+s*296,105),Color(tint,.6))
	if rank==0 and not stage.library.fanren:
		draw_set_transform(Vector2(960,181+sin(t*2.)*4.),sin(t*1.64)*.044)
		var pts:=[Vector2(-58,-19),Vector2(-25,1),Vector2(0,-31),Vector2(25,1),Vector2(58,-19),Vector2(43,17),Vector2(-43,17)]
		draw_polygon(PackedVector2Array(pts),PackedColorArray([PEARL,GOLD,Color.WHITE,GOLD,PEARL,GOLD,Color("e48323")]))
		path(pts,PEARL,1.6)
		line(Vector2(-42,23),Vector2(42,23),GOLD,4.)
		twinkle(Vector2(0,3),13.,Color("d63328"))
		for i in [0,2,4]:
			twinkle(pts[i],10.,PEARL)
		draw_set_transform(Vector2.ZERO)
