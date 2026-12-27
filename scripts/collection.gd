extends Node3D

signal view_changed

const Relic = preload("res://scripts/relic.gd")
const Grades = preload("res://scripts/grades.gd")
const Motion = preload("res://scripts/motion.gd")
var motion:int = Motion.ORBIT
const FLIP = Grades.FLIP
const FINISH = Grades.FINISH
const SPACING = 447.
var spread := 1.
const CARD_Y = 559.
var cards: Array[Relic] = []
var prize := Relic.new()
var active_cards: Array[Relic] = []
var _award_cards: Array[Relic] = []
const AWARD_SPACING := [0.,0.,502.,480.,444.]
const HALF_WIDTH := [0.,0.,201.,191.,178.]
const REST_Z := 12.86
const REST_Y := 572.
var pointed := -1
var gallery := false
var history := false
var elapsed := 0.
var pool
var library
var sheet := 0
var page := 0
var focus := -1
var comparison := -1

func setup(font:Font, data, art):
	pool = data
	library = art
	for i in 4:
		var card := Relic.new()
		cards.append(card)
		add_child(card)
		card.setup(font,library)
	# Keep the current draw alive while the collector reuses its four slots.
	for i in 4:
		var award := prize if i==0 else Relic.new()
		_award_cards.append(award)
		add_child(award)
		award.setup(font,library)

func bind_winner(card:Relic,rec:Dictionary):
	var p:Dictionary = pool.people[rec.id]
	var details:String = ("N° "+p.code) if not p.team else (p.team+"   ·   N° "+p.code)
	card.engrave(pool.tiers[rec.rank],p.title,details)
	card.variant_art(library,rec.id+1,rec.actor)

func sheet_count() -> int:
	return ceili(library.count/4.)

func count() -> int:
	if history:
		return mini(4,pool.records.size()-page*4)
	if comparison>=0:
		return 4
	return mini(4,library.count-sheet*4)

func refresh():
	elapsed = 0.
	focus = -1
	for i in 4:
		var card := cards[i]
		card.visible = false
		if i>=count():
			continue
		if history:
			bind_winner(card,pool.records[page*4+i])
			continue
		# NOVA rotates styles across sets. The Fanren index follows roster numbers.
		var slot_index:=i if library.fanren else posmod(i+sheet/3,4)
		var role:int=comparison if comparison>=0 else library.first+sheet*4+slot_index
		if library.fanren:
			card.engrave(i,library.NAMES[role-library.first],"")
		else:
			var index:int=pool.prize_for_style(i)
			card.engrave(i,pool.PRIZES[index] if index>=0 else "特效预览",Grades.RARITY[i]+"    ·    "+Grades.NAMES[i])
		card.variant_art(library,role+1,role)

func compare(index:int):
	if not gallery or history:
		return
	if comparison>=0:
		sheet=(comparison-library.first)/4
		comparison=-1
	else:
		# A partial last sheet may not include the active prize's slot.
		if index<0 or index>=count():
			index=mini(pool.tier,count()-1)
		comparison=cards[index].actor
	refresh()

func cycle(direction:int=1):
	if history:
		if focus>=0:
			focus = posmod(focus+direction,count())
		else:
			page = clampi(page+direction,0,maxi(0,(pool.records.size()-1)/4))
			refresh()
	elif comparison>=0:
		comparison=library.first+posmod(comparison-library.first+direction,library.count)
		refresh()
	elif sheet_count()>1:
		sheet = posmod(sheet+direction,sheet_count())
		refresh()

func slot(i:int) -> Vector2:
	return Vector2(960.+(i-(count()-1.)*.5)*SPACING*spread,CARD_Y)

func hovered(point:Vector2) -> int:
	if focus>=0:
		return focus
	for i in count():
		if Rect2(slot(i)-Vector2(203,325),Vector2(406,602)).has_point(point):
			return i
	return -1

func display(dt:float,t:float,mouse:Vector2):
	elapsed += dt
	pointed = hovered(mouse)
	var factor := 17.2*2.*tan(deg_to_rad(18.))/1080.
	for i in cards.size():
		var card := cards[i]
		if i>=count() or (focus>=0 and focus!=i):
			card.visible=false
			continue
		var k := smoothstep(.0,.38,elapsed-i*.034)
		var seat := slot(i) if focus<0 else Vector2(960.,551.)
		if library.fanren:
			seat.y-=13.
		var width:=189. if library.fanren else 183.
		var offset := (mouse-seat)/Vector2(185.,267.)
		card.visible = k>.001
		card.hover(dt,t,offset,pointed==i and absf(offset.x)<1.35)
		card.scale = Vector3.ONE*factor*(width if focus<0 else 218.)*(.89+.11*k+.073*card.lift)
		card.position = Vector3((seat.x-960.)*factor,(540.-seat.y+14.*card.lift-64.*(1.-k)+sin(t*1.6+i)*5.)*factor,3.8)
		card.rotation.y += (1.-k)*1.32
		card.update_surface(t,true,k)

func open(wall:=false):
	gallery = true
	history = wall
	page = 0
	for card in active_cards:
		card.visible = false
	refresh()
	view_changed.emit()

func close():
	gallery = false
	history = false
	comparison = -1
	pointed = -1
	focus = -1
	for card in cards:
		card.visible = false
	view_changed.emit()

func prepare(group:Array):
	active_cards.clear()
	for i in _award_cards.size():
		var card := _award_cards[i]
		card.visible=false
		card.update_surface(0.,false)
		if i<group.size():
			bind_winner(card,group[i])
			active_cards.append(card)

func award_slot(index:int) -> Vector2:
	var n:=active_cards.size()
	if n<2:
		return Vector2(960.,562.)
	return Vector2(960.+(index-(n-1)*.5)*AWARD_SPACING[n]*spread,REST_Y)

func _group_emerge(age:float, t:float):
	var n:=active_cards.size()
	var factor:=(21.-REST_Z)*2.*tan(deg_to_rad(18.))/1080.
	var leap:=1.-pow(1.-clampf(age/.61,0.,1.),2.15)
	var hang:=smoothstep(.41,FLIP,age)
	var twist:=smoothstep(FLIP-.36,FLIP+.36,age)
	var travel:=.83*leap+.085*hang+.085*twist
	var tail:=sin(PI*smoothstep(1.96,FINISH,age))
	var size:float=HALF_WIDTH[n]*factor*(.09+.91*leap)
	for i in n:
		var card:=active_cards[i]
		card.visible=age>.025
		var slot_x:=award_slot(i).x-960.
		var sign_x:float=-1. if slot_x<0. else 1.
		var edge:=absf(slot_x)/730.
		var offset:=slot_x*factor*(leap+.19*sin(PI*leap))
		var depth:=REST_Z*travel+(.25-.09*edge)*tail
		# Only turn towards the lens near the edge-on instant. A uniform yaw
		# would show the outer faces earlier than those near the optical axis.
		var toe:=atan2(-offset,21.-depth)*sin(PI*twist)
		var yaw:=toe+sign_x*(PI*(1.-twist)+.33*(1.-leap)-.14*sin(PI*hang))
		var pitch:=.24*(1.-leap)+.09*sin(PI*hang)
		var roll:=sign_x*(.33*(1.-leap)+.09*edge*sin(PI*hang)+.038*tail)
		var lift:=(.43+.52*edge)*sin(PI*travel)
		var accent:=sin(PI*leap)
		match motion:
			Motion.HELIX:
				lift+=sign_x*1.38*accent
				roll+=sign_x*.34*accent
			Motion.METEOR:
				offset+=2.31*accent
				lift+=1.36*accent
				roll-=.29*accent
			Motion.NOVA:
				offset+=sign_x*.44*accent
				depth+=1.47*accent
				pitch+=.34*accent
		card.position=Vector3(offset,lift+(540.-REST_Y)*factor*travel,depth)
		card.rotation=Vector3(pitch,yaw,roll)
		card.scale=Vector3.ONE*size
		card.lean=Vector2(sin(yaw),pitch)
		card.surfaces[2].set_shader_parameter("assemble",smoothstep(FLIP,FLIP+.366,age))
		card.update_surface(t,age>=FLIP,smoothstep(.03,.155,age))

func _group_present(dt:float,t:float,mouse:Vector2,exit_time:float):
	var n:=active_cards.size()
	var width:float=HALF_WIDTH[n]
	var k:=smoothstep(0.,.48,exit_time)
	for i in n:
		var card:=active_cards[i]
		var seat:=award_slot(i)
		var cursor:=(mouse-seat)/Vector2(width,width*1.47)
		var active:=absf(cursor.x)<1.04 and absf(cursor.y)<1.08 and exit_time<0.
		card.hover(dt,t,cursor,active)
		var depth:=REST_Z+.24*card.lift-9.*k
		var factor:=(21.-depth)*2.*tan(deg_to_rad(18.))/1080.
		var drift:=sin(t*1.6+i*.91)*6.+card.lift*9.
		card.position=Vector3((seat.x-960.)*factor*(1.-k),(540.-seat.y+drift)*factor*(1.-k),depth)
		card.scale=Vector3.ONE*factor*width*(1.+.055*card.lift)*(1.-.94*k)
		card.visible=k<.999
		if exit_time>=0.:
			card.rotation.y+=k*(1.48 if seat.x>=960. else -1.48)
			card.update_surface(t,true,1.-k)

func emerge(age:float, t:float):
	if active_cards.size()>1:
		_group_emerge(age,t)
		return
	# Let the engraved back settle, then cross the edge exactly at FLIP.
	prize.visible = age>.025
	var leap := 1.-pow(1.-clampf(age/.61,0.,1.),2.15)
	var hang := smoothstep(.41,FLIP,age)
	var twist := smoothstep(FLIP-.36,FLIP+.36,age)
	var tail := smoothstep(1.96,FINISH,age)
	var travel := .83*leap+.085*hang+.085*twist
	var front := age>=FLIP
	var pitch := .42*(1.-leap)+.15*sin(PI*hang)
	var yaw := PI*(1.-twist)+.48*(1.-leap)-.26*sin(hang*PI)
	var roll := -.46*(1.-leap)-.11*sin(PI*hang)+.045*sin(PI*tail)
	var lift := sin(travel*PI)
	var x := .29*lift
	var y := .39*lift
	match prize.tier:
		1: y += .42*lift
		2:
			x = -.81*lift
			roll += .24*lift
		3:
			x = -.38*lift
			y = -.53*lift
			pitch *= .25
			roll *= .38
	var accent:=sin(PI*leap)
	var depth:=12.86*travel+.31*sin(PI*tail)
	match motion:
		Motion.HELIX:
			x+=1.51*accent*cos(PI*leap)
			y+=1.12*accent
			roll+=.54*accent
		Motion.METEOR:
			x+=2.64*accent
			y+=1.50*accent
			roll-=.32*accent
		Motion.NOVA:
			depth+=1.84*accent
			pitch+=.58*accent
	prize.position = Vector3(x,y-.185*travel,depth)
	prize.rotation = Vector3(pitch,yaw,roll)
	prize.scale = Vector3.ONE*(.09+.91*leap)
	prize.lean = Vector2(sin(yaw),pitch)
	prize.surfaces[2].set_shader_parameter("assemble",smoothstep(FLIP,FLIP+.366,age))
	prize.update_surface(t,front,smoothstep(.03,.155,age))

func present(dt:float,t:float,mouse:Vector2,exit_time:float):
	if active_cards.size()>1:
		_group_present(dt,t,mouse,exit_time)
		return
	prize.visible = true
	var offset := (mouse-Vector2(960,562))/Vector2(213,326)
	var active := offset.abs().x<=1.06 and offset.abs().y<1.1 and exit_time<0.
	prize.hover(dt,t,offset,active)
	prize.position.y = -.185+.044*sin(t*1.63)
	prize.position.z = 12.86+.24*prize.lift
	if exit_time>=0.:
		var k := smoothstep(0.,.48,exit_time)
		prize.rotation.y += k*1.5
		prize.position.z -= k*9.
		prize.scale = Vector3.ONE*(1.-.89*k)
		prize.update_surface(t,true,1.-k)
		prize.visible = k<.999
