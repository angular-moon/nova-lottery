extends Node3D

const Relic = preload("res://scripts/relic.gd")
const Grades = preload("res://scripts/grades.gd")
const FLIP = Grades.FLIP
const FINISH = Grades.FINISH
const SPACING = 447.
const CARD_Y = 559.
var cards: Array[Relic] = []
var prize := Relic.new()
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
		card.setup(font,library.sheets[0])
	add_child(prize)
	prize.setup(font,library.sheets[0])

func bind_winner(card:Relic,rec:Dictionary):
	var p:Dictionary = pool.people[rec.id]
	var details:String = ("N° "+p.code) if not p.team else (p.team+"   ·   N° "+p.code)
	card.engrave(rec.rank,p.title,details)
	card.variant_art(library,rec.id+1,rec.actor)

func count() -> int:
	return mini(4,pool.records.size()-page*4) if history else 4

func refresh():
	elapsed = 0.
	focus = -1
	for i in 4:
		var card := cards[i]
		card.visible = false
		if history:
			if i<count():
				bind_winner(card,pool.records[page*4+i])
		else:
			var role := comparison if comparison>=0 else sheet*4+posmod(i+sheet/3,4)
			card.engrave(i,pool.PRIZES[i],Grades.RARITY[i]+"    ·    "+Grades.NAMES[i])
			card.variant_art(library,role+1,role)

func compare(index:int):
	if not gallery or history:
		return
	if comparison>=0:
		sheet=comparison/4
		comparison=-1
	else:
		comparison=cards[index if index>=0 else pool.prize].actor
	refresh()

func cycle(direction:int=1):
	if history:
		if focus>=0:
			focus = posmod(focus+direction,count())
		else:
			page = clampi(page+direction,0,maxi(0,(pool.records.size()-1)/4))
			refresh()
	elif comparison>=0:
		comparison=posmod(comparison+direction,library.TOTAL)
		refresh()
	else:
		sheet = posmod(sheet+direction,library.sheets.size())
		refresh()

func slot(i:int) -> Vector2:
	return Vector2(960.+(i-(count()-1.)*.5)*SPACING,CARD_Y)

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
		var offset := (mouse-seat)/Vector2(185.,267.)
		card.visible = k>.001
		card.hover(dt,t,offset,pointed==i and absf(offset.x)<1.35)
		card.scale = Vector3.ONE*factor*(183. if focus<0 else 218.)*(.89+.11*k+.073*card.lift)
		card.position = Vector3((seat.x-960.)*factor,(540.-seat.y+14.*card.lift-64.*(1.-k)+sin(t*1.6+i)*5.)*factor,3.8)
		card.rotation.y += (1.-k)*1.32
		card.update_surface(t,true,k)

func open(wall:=false):
	gallery = true
	history = wall
	page = 0
	prize.visible = false
	refresh()

func close():
	gallery = false
	history = false
	comparison = -1
	pointed = -1
	focus = -1
	for card in cards:
		card.visible = false

func prepare():
	bind_winner(prize,pool.records[0])
	prize.update_surface(0.,false)
	prize.visible = false

func emerge(age:float, t:float):
	# Start in the event horizon. Hold the engraved back during the camera
	# orbit, then cross the edge-on orientation exactly at FLIP.
	prize.visible = age>.025
	var leap := 1.-pow(1.-clampf(age/.61,0.,1.),2.15)
	var hang := smoothstep(.41,FLIP,age)
	var twist := smoothstep(FLIP-.36,FLIP+.36,age)
	var tail := smoothstep(1.96,FINISH,age)
	var travel := .83*leap+.085*hang+.085*twist
	var front := age>=FLIP
	var pitch := .42*(1.-leap)+.15*sin(PI*hang)
	var yaw := PI*(1.-twist)+.63*(1.-leap)-.42*sin(hang*PI)
	var roll := -.84*(1.-leap)-.14*sin(PI*hang)+.09*sin(PI*tail)
	var lift := sin(travel*PI)
	var x := .58*lift
	var y := .49*lift
	match prize.tier:
		1: y += .82*lift
		2:
			x = -1.25*lift
			roll += .34*lift
		3:
			x = -.38*lift
			y = -.53*lift
			pitch *= .25
			roll *= .38
	prize.position = Vector3(x,y-.185*travel,12.86*travel+.31*sin(PI*tail))
	prize.rotation = Vector3(pitch,yaw,roll)
	prize.scale = Vector3.ONE*(.09+.91*leap)
	prize.lean = Vector2(sin(yaw),pitch)
	prize.surfaces[2].set_shader_parameter("assemble",smoothstep(FLIP,FLIP+.366,age))
	prize.update_surface(t,front,smoothstep(.03,.155,age))

func present(dt:float,t:float,mouse:Vector2,exit_time:float):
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
