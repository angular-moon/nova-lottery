extends Node3D

# Mirrored tracks in the central 1920 x 1080 stage. Depth changes the perspective
# of the plaques without moving the horizon, the backdrop or the audience.
const FRONT := 8
const BACK := 11
const COUNT := (FRONT+BACK)*2
const UNIT := 2.*tan(PI/10.)/1080.
const Motion = preload("res://scripts/motion.gd")
var motion:int = Motion.ORBIT
var cards: Array[MeshInstance3D] = []
var seats: Array[int] = []
var laps: Array[int] = []
var waiting: Array = []
var cursor := 0
var travel := 0.
var spread := 1.:
	set(value):
		spread = value
		rebuild_tracks()
var tracks := MeshInstance3D.new()
var glow := ShaderMaterial.new()
var foreground := PackedVector4Array()

func setup(material:ShaderMaterial):
	var quad := QuadMesh.new()
	quad.size = Vector2(1.24,1.536)
	for i in COUNT:
		var card := MeshInstance3D.new()
		card.mesh = quad
		card.material_override = material
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		card.visible = false
		add_child(card)
		cards.append(card)
		laps.append(-1)
	glow.shader = preload("res://shaders/streams.gdshader")
	glow.render_priority = -1
	tracks.material_override = glow
	tracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tracks)

func assign(ids:Array):
	travel = 0.
	cursor = 0
	laps.fill(-1)
	seats.assign(ids.slice(0,COUNT))
	waiting = ids.slice(COUNT)
	for card in cards:
		card.visible = false

func configure(index:int):
	if motion==index:
		return
	motion=index
	glow.set_shader_parameter("motion",motion)
	laps.fill(-1)
	rebuild_tracks()

func lanes(front:bool) -> int:
	match motion:
		Motion.METEOR: return 2 if front else 3
		Motion.NOVA: return 4 if front else 5
	return 1

func path(t:float, front:bool, side:float, lane:int) -> Vector2:
	if motion==Motion.HELIX:
		# Two tapered arms on each depth plane. The inner turns pass
		# below the prize heading and clear the central silhouette.
		var theta := (.69 if front else -.68)-t*3.65
		var rx := lerpf(1120.*spread,236.,t)
		var ry := lerpf(376.,192.,t) if front else lerpf(488.,243.,t)
		return Vector2(cos(theta)*rx,sin(theta)*ry)*side
	if motion==Motion.METEOR:
		var intercept := (487.+lane*504.) if front else (238.+lane*504.)
		var y := lerpf(-554.,554.,t)
		return Vector2(intercept*side*spread-1.62*y,y)
	if motion==Motion.NOVA:
		var slope:float = [-.57,-.17,.21,.64][lane] if front else [-.93,-.37,.027,.40,1.02][lane]
		var x := lerpf(169.,1100.*spread,t*(.57+.43*t))
		return Vector2(x,(x-16.)*slope+29.*sin(t*PI))*side
	var point:Vector2
	if front:
		point = Vector2(1310,-146).bezier_interpolate(Vector2(984,186),Vector2(312,455),Vector2(128,42),t)
	else:
		point = Vector2(1310,-330).bezier_interpolate(Vector2(913,-360),Vector2(345,-300),Vector2(138,-67),t)
	point.x *= lerpf(spread,1.,smoothstep(.44,1.,t))
	return point*side

# The light trails use the very same curves as their cards. Only rebuild
# on resize. The GPU advances their moving reflections between frames.
func rebuild_tracks():
	var mesh := ImmediateMesh.new()
	for front in [true,false]:
		for side in [-1.,1.]:
			for lane in lanes(front):
				mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
				var steps:=96 if lanes(front)==1 else 16
				for j in steps+1:
					var t:=float(j)/steps
					var p:=path(t,front,side,lane)
					var normal:=(path(t+.001,front,side,lane)-path(t-.001,front,side,lane)).normalized().orthogonal()
					for edge in [-1.,1.]:
						var point:Vector2 = p+normal*edge*51.
						mesh.surface_set_uv(Vector2(t,edge))
						mesh.surface_set_uv2(Vector2(1. if front else .73,side*(lane+1)))
						mesh.surface_add_vertex(Vector3(point.x,-point.y,0.)*(21.*UNIT))
				mesh.surface_end()
	tracks.mesh = mesh

func advance(dt:float, energy:float, collapse:float, fade:float, time:float, accent:Color):
	visible = fade>.001
	if not visible:
		return
	travel += dt*(.029+Motion.SPEED[motion]*energy)
	var pull := smoothstep(.0,.72,collapse)
	rotation.z = (.84 if motion==Motion.HELIX else -.27)*pull
	scale = Vector3(1.-.79*pull,1.-.79*pull,1.)
	glow.set_shader_parameter("travel",travel)
	glow.set_shader_parameter("power",energy)
	glow.set_shader_parameter("fade",fade)
	glow.set_shader_parameter("grade",accent)
	foreground.clear()
	for i in seats.size():
		var front := i<FRONT*2
		var total := mini(seats.size(),FRONT*2) if front else seats.size()-FRONT*2
		var side := 1. if i%2==0 else -1.
		var slot := i if front else i-FRONT*2
		var count := lanes(front)
		var lane := (slot/2)%count
		var u := (slot+.42)/total
		if count>1:
			var row := slot/(2*count)
			var rows := 1+(total-1-slot%(2*count))/(2*count)
			u = (row+fposmod(.34+lane*.618+side*.11+(.0 if front else .41),1.))/rows
		u += travel*(1. if front else .73)
		var lap := floori(u)
		# Swap with the waiting queue only in the invisible gap. The two
		# tracks run at different speeds, so a cyclic list could show duplicates.
		if lap!=laps[i] and laps[i]>=0 and not waiting.is_empty():
			var outgoing := seats[i]
			seats[i] = waiting[cursor]
			waiting[cursor] = outgoing
			cursor = (cursor+1)%waiting.size()
		laps[i] = lap
		var t := u-lap
		if seats.size()<=4:
			# A finalist should never spend half the draw outside the frame.
			t = .48+.195*(i/2)+.065*energy
			if motion==Motion.HELIX:
				t = .288+.142*(i/2)+.025*energy
			elif motion==Motion.METEOR:
				t = .50+side*(.015+.135*lane)+.042*energy
			elif motion==Motion.NOVA:
				lane += 1
				t = .525+.08*energy
		var point := path(t,front,side,lane)
		point.y += sin(time*.72+i*5.1)*(6. if front else 4.)
		var dist := point.length()*scale.x
		var opacity := fade*smoothstep(207.+45.*energy,345.+53.*energy,dist)
		opacity *= 1.-smoothstep(820.*spread,1020.*spread,absf(point.x))
		var near := smoothstep(220.,690.,dist)
		var width := lerpf(63.,144.,near) if front else lerpf(48.,91.,near)
		if motion!=Motion.ORBIT:
			opacity *= smoothstep(.0,.085,t)*(1.-smoothstep(.905,1.,t))
			var center:=1.-smoothstep(235.,436.,absf(point.x))
			opacity *= 1.-smoothstep(279.-center*63.,393.-center*84.,absf(point.y))
			# Suppress a rear portrait before it can cross a foreground name.
			if front:
				foreground.append(Vector4(point.x,point.y,width,opacity))
			elif opacity>.005:
				for focus in foreground:
					var d:=Vector2(point.x-focus.x,(point.y-focus.y)*.76).length()
					opacity*=lerpf(1.-focus.w,1.,smoothstep(.40,.65,d/(focus.z+width)))
		var card := cards[i]
		card.visible = opacity>.005
		if not card.visible:
			continue
		var depth := (14. if front else 23.) + 5.*t
		var roll := .12*(t-.5)+.05*sin(i*2.4+time*.52)
		if motion==Motion.HELIX:
			roll += .26*sin(3.65*t-.69)
			width *= .91
		elif motion==Motion.METEOR:
			roll += -.16-.07*energy
			width *= .91
		elif motion==Motion.NOVA:
			roll = -.18*point.y/point.x
			depth = lerpf(21.,10.,t)+(0. if front else 12.)
			width *= .74+.53*t
		var unit := depth*UNIT
		card.position = Vector3(point.x*unit,-point.y*unit,21.-depth)
		card.scale = Vector3.ONE*width*unit
		card.rotation = Vector3(-.06*side,-side*(.09+.24*near),roll)
		var id := seats[i]
		card.set_instance_shader_parameter("badge_data",Vector4(id,(id%19)/18.,.96 if front else .65,opacity if front else opacity*.77))
