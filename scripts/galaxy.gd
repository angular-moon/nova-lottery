extends Node3D
const Grades = preload("res://scripts/grades.gd")
var rank := 0
var selected: MeshInstance3D
var selected_cards: Array[MeshInstance3D] = []
var _selected_ids := Vector4(-1.,-1.,-1.,-1.)
var _selected_count := 1
var portrait_library

const Badges = preload("res://scripts/badges.gd")
const RINGS = [5.6, 8.3, 11.5]
const SLOTS = [0, 21, 25]
const SIZES = [.65, 1.06, 1.38]
const TILTS = [.30,.228,.413]
const ROLLS = [.255,.155,.185]
var materials := {}
var camera := Camera3D.new()
var rig := Node3D.new()
var core := Node3D.new()
var sky_plane: MeshInstance3D
var tunnel := preload("res://scripts/tunnel.gd").new()
var world := Node3D.new()
var drift := 0.
var flight_speed := 0.
var drive := 0.
var cards := []
var burst_layers := []
var roster := []
var seats := []
var laps := []
var cursor := 0
var atlas: SubViewport
var rng := RandomNumberGenerator.new()
var orbit := 0.0
var time := 0.0
var beat := 0.0
var ready_for_show := false

func material(name_: String, priority := 0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/"+name_+".gdshader")
	mat.render_priority = priority
	materials[name_] = mat
	return mat

func model(parent: Node3D, geometry: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = geometry
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func make_atlas(people: Array, font: Font):
	atlas = SubViewport.new()
	atlas.size = Vector2i(Badges.CELL * 32.)
	atlas.disable_3d = true
	atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(atlas)
	var badges := Badges.new()
	badges.font = font
	badges.people = people
	badges.library = portrait_library
	atlas.add_child(badges)
	await RenderingServer.frame_post_draw
	var img := atlas.get_texture().get_image()
	img.generate_mipmaps()
	var badges_tex:=ImageTexture.create_from_image(img)
	for card in selected_cards:
		card.material_override.set_shader_parameter("badges",badges_tex)
	atlas.queue_free()
	ready_for_show = true

func setup(people: Array, font: Font, library):
	portrait_library = library
	rng.seed = 51523
	add_child(camera)
	camera.position.z = 21.
	camera.fov = 36.
	camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("06091e")
	env.glow_enabled = true
	env.glow_intensity = .81
	env.glow_strength = 1.18
	env.glow_bloom = .032
	env.glow_hdr_threshold = .87
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	camera.environment = env
	add_child(world)
	world.add_child(rig)
	world.add_child(core)
	var sky := QuadMesh.new()
	sky.size = Vector2(2.22,1.25)*30.55
	sky_plane = model(world,sky,material("sky"))
	sky_plane.position.z = -26.
	# Bake the expensive fractal once. Camera parallax and star shimmer remain live.
	var clouds := SubViewport.new()
	clouds.size = Vector2i(2048,1152)
	clouds.disable_3d = true
	clouds.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(clouds)
	var fog := ColorRect.new()
	fog.size = clouds.size
	var shader := ShaderMaterial.new()
	shader.shader = preload("res://shaders/nebula.gdshader")
	fog.material = shader
	clouds.add_child(fog)
	materials.sky.set_shader_parameter("clouds",clouds.get_texture())
	var disk := QuadMesh.new()
	disk.size = Vector2.ONE*12.
	model(core,disk,material("black_hole"))
	make_belts()
	make_dust()
	var mat := material("cards",1)
	var chosen := QuadMesh.new()
	chosen.size=Vector2(1.24,1.536)
	# Shared shader, separate high-resolution portrait and crop for each seat.
	for i in 4:
		var portrait:=mat
		if i>0:
			portrait=ShaderMaterial.new()
			portrait.shader=mat.shader
			portrait.render_priority=mat.render_priority
			materials["selected_%d"%i]=portrait
		var badge:=model(camera,chosen,portrait)
		badge.visible=false
		selected_cards.append(badge)
	selected=selected_cards[0]
	for k in SLOTS.size():
		for j in SLOTS[k]:
			var quad := QuadMesh.new()
			quad.size = Vector2(1.24,1.536)*SIZES[k]
			var card := model(rig,quad,mat)
			cards.append(card)
	add_child(tunnel)
	tunnel.setup(mat)
	assign_cards(range(people.size()))
	make_atlas(people,font)

func assign_cards(ids: Array):
	# Visual order is independent of the actual drawing order.
	roster = ids.duplicate()
	roster.shuffle()
	tunnel.set_roster(roster)
	cursor = 0
	seats.clear()
	laps.clear()
	for i in cards.size():
		var filled := roster.size()>=cards.size() or (i+1)*roster.size()/cards.size()>i*roster.size()/cards.size()
		seats.append(next_entrant() if filled else -1)
		laps.append(-1)

func next_entrant() -> int:
	if cursor >= roster.size():
		return -1
	var id:int = roster[cursor]
	cursor += 1
	if roster.size()>cards.size():
		cursor %= roster.size()
	return id

func plane(k:int) -> Basis:
	return Basis(Vector3.BACK,ROLLS[k])*Basis(Vector3.RIGHT,TILTS[k])

func make_belts():
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for k in 3:
		for j in (5 if k==0 else 10):
			var rad: float = RINGS[k] + rng.randf_range(-.72,.66)
			var basis := plane(k)*Basis(Vector3.RIGHT,rng.randf_range(-.044,.044))
			var warm := (j%5==0)
			var hue := 1. if warm else rng.randf()*.9
			rings.append([rad,basis,hue,rng.randf_range(.07,.24),rng.randf_range(.15,.6)])
	for j in 6:
		rings.append([9.7+j*.055,Basis(Vector3.BACK,-.31)*Basis(Vector3.RIGHT,.4+j*.003),.31,.12,.17])
	for ring in rings:
		var tone := Color(ring[2],rng.randi_range(1,4)*.2,rng.randf_range(.08,.32),ring[4])
		for j in 256:
			for index in [0,1,2,2,1,3]:
				var u := float(j+index/2)/256.
				var v := float(index%2)
				var dir := Vector3(cos(TAU*u),0,sin(TAU*u))
				mesh.surface_set_uv(Vector2(u,v))
				mesh.surface_set_color(tone)
				mesh.surface_add_vertex(ring[1]*(dir*ring[0]+Vector3.UP*(v-.5)*ring[3]*2.))
	mesh.surface_end()
	model(rig,mesh,material("belt",-2))

func make_dust():
	var mat := material("dust",-1)
	for k in 5:
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_custom_data = true
		mesh.mesh = QuadMesh.new()
		mesh.instance_count = [9800,5300,3200,135,2400][k]
		mesh.custom_aabb = AABB(Vector3.ONE*-30.,Vector3.ONE*60.)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(node)
		if k==2 or k==4:
			burst_layers.append(node)
			node.visible = false
		if k != 2:
			node.basis = plane(k%3)
		for j in mesh.instance_count:
			var radius := rng.randf_range(4.7,13.5)
			var height := rng.randfn(0.,.42)
			if k==1:
				radius = rng.randf_range(2.18,5.6)
				height *= .49
			if k==2:
				radius = rng.randf_range(2.,18.)
				height *= 2.3
			if k==3:
				height *= 2.8
			mesh.set_instance_transform(j,Transform3D.IDENTITY)
			mesh.set_instance_custom_data(j,Color(rng.randf()*TAU,radius,height,k+rng.randf()*.999))

func select_portrait(actor:int):
	_selected_count=1
	_selected_ids=Vector4(-1.,-1.,-1.,-1.)
	_set_portrait(0,actor)

func _set_portrait(index:int,actor:int):
	var crop:Rect2=portrait_library.face(actor)
	var mat:ShaderMaterial=selected_cards[index].material_override
	mat.set_shader_parameter("face_tex",portrait_library.sheets[actor/4])
	mat.set_shader_parameter("crop",Vector4(crop.position.x,crop.position.y,crop.size.x,crop.size.y))

func select_group(group:Array):
	_selected_ids=Vector4(-1.,-1.,-1.,-1.)
	_selected_count=mini(group.size(),selected_cards.size())
	for i in _selected_count:
		_selected_ids[i]=float(group[i].id)
		_set_portrait(i,group[i].actor)

func lock_badge(id:int, progress:float):
	materials.cards.set_shader_parameter("lock",progress)
	if _selected_count==1:
		_selected_ids.x=float(id)
	materials.cards.set_shader_parameter("winners",_selected_ids)
	var drain := (smoothstep(0.,.34,progress)*(1.-smoothstep(.58,.8,progress))) if rank==0 else 0.
	materials.cards.set_shader_parameter("drain",drain)
	materials.black_hole.set_shader_parameter("drain",drain)
	var locking:=progress>=0. and progress<.82
	for i in selected_cards.size():
		selected_cards[i].visible=locking and i<_selected_count
	if not locking:
		return
	var enter := smoothstep(.01,.41,progress)
	var exit := smoothstep(.54,.82,progress)
	var target:float=[4.8,4.8,5.1,5.6,6.3][_selected_count]
	var depth:=lerpf(12.,target,enter)+exit*10.
	var tint:=Color(Grades.METALS[rank]).srgb_to_linear()
	for i in _selected_count:
		var badge:=selected_cards[i]
		var employee:=int(_selected_ids[i])
		var offset:=i-(_selected_count-1)*.5
		var side:float=-1. if offset<0. or (offset==0. and employee%2==0) else 1.
		var lane:=offset*1.58*(1.-exit)
		badge.position=Vector3(lane+side*4.8*(1.-enter),(.42+absf(offset)*.18)*sin(enter*PI),-depth)
		badge.rotation=Vector3(.22*(1.-enter),-.7*side*(1.-enter)+exit*PI*.5,side*(1.-enter)*.55)
		badge.scale=Vector3.ONE*(1.+.29*enter)*(1.-.88*exit)
		badge.set_instance_shader_parameter("badge_data",Vector4(employee,(employee%19)/18.,1.,smoothstep(0.,.15,progress)*(1.-exit)))
		badge.set_instance_shader_parameter("charging",progress)
		badge.material_override.set_shader_parameter("selected_tint",tint)

func animate(dt:float, energy:float, collapse:float, dark:float, victory:float, blast:float, phase:float, pace:float, gallery:bool):
	time += dt*pace
	beat += dt*pace*(1.+energy*2.)
	orbit += dt*pace*(.115+energy*.71)
	var kick := exp(-phase*6.) if phase>=0. else 0.
	if phase>1.6 and rank<3:
		kick += .55*exp(-(phase-1.6)*7.)
	# Travel along the curved tunnel, with the background at optical infinity.
	flight_speed = 23.*energy*(1.-smoothstep(.18,1.,collapse))
	drive = smoothstep(.0,.86,energy)*(1.-smoothstep(.0,1.,collapse))
	drift += dt*flight_speed
	if dark>.997 or phase>=0.:
		drift = 0.
	world.position.z = -drift
	var view := tunnel.path(drift) * drive
	var bank := sin(drift*.117)*.168*drive
	var arc := .0
	if phase>=0.:
		arc = sin(smoothstep(.19,1.58,phase)*PI)*Grades.ARC[rank]
	var z := 21.+sin(time*.34)*.46*(1.-victory)*(1.-drive)-kick*1.3
	if gallery:
		z = 21.
	camera.position = view + Vector3(kick*.09*sin(154.*phase),kick*.10*cos(127.*phase),z-drift)
	# The camera moves on a short arc around the rising card during the time ramp.
	camera.position += Vector3(sin(arc)*9.,sin(arc)*1.2,(cos(arc)-1.)*9.)
	camera.rotation = Vector3(-.018*drive*sin(.09*drift)-.10*arc,arc+view.x*.04,bank-.27*arc)
	camera.fov = 36.+drive*25.+kick*6.
	sky_plane.scale = Vector3.ONE*(1.+drive*1.35+absf(arc)*1.9)
	sky_plane.position.x = -arc*28.
	tunnel.advance(drift,drive,collapse,beat)
	rig.rotation = Vector3(.012*sin(time*.35),0,.033*sin(time*.29)+energy*.13)
	rig.scale = Vector3.ONE*maxf(.002,(1.-collapse)*(1.+victory*.26))
	var size := (1.+.017*sin(beat*1.8)+energy*.25+collapse*.85)
	if phase>=0.:
		size *= 1.+smoothstep(.25,1.75,phase)*.72
	core.scale = Vector3.ONE*size
	core.visible = not gallery and dark<.999 and victory<.999
	rig.visible = not gallery
	for key in materials:
		var mat: ShaderMaterial = materials[key]
		mat.set_shader_parameter("power",energy)
		mat.set_shader_parameter("clock",beat)
		var shade := dark
		if key=="black_hole":
			shade = maxf(dark,victory)
		elif key=="sky" and gallery:
			shade = .36
		elif key=="belt" or key=="dust":
			shade = maxf(dark,maxf(drive*.75,victory*(.75 if rank<=1 else .52)))
		mat.set_shader_parameter("dim",shade)
		mat.set_shader_parameter("victory",victory)
	materials.dust.set_shader_parameter("orbit",orbit)
	materials.dust.set_shader_parameter("phase",phase)
	materials.dust.set_shader_parameter("blast",blast)
	# Inactive streaks would otherwise stack thousands of transparent quads at the origin.
	for i in burst_layers.size():
		burst_layers[i].visible = not gallery and blast>0. and blast<5.5 and (i==0 or rank<2)
		burst_layers[i].multimesh.visible_instance_count = int(burst_layers[i].multimesh.instance_count*[1.,.74,.39,.14][rank])
	var idx := 0
	for k in 3:
		var b := plane(k)
		var cycle:float = orbit*[1.45,1.,.69][k]
		for j in SLOTS[k]:
			var card:MeshInstance3D = cards[idx]
			var angle:float = TAU*(float(j)/SLOTS[k]+.013*k)+cycle
			var dir := Vector3(cos(angle),0,sin(angle))
			var pos:Vector3 = b*(dir*RINGS[k]+Vector3.UP*.108*sin(beat*.8+j*17.))
			var front := smoothstep(-.87,.86,dir.z)
			var fade := (1.-smoothstep(.0,.43,victory))*(1.-collapse)*(1.-drive)
			
			# Change a seat's occupant only at the far end, while invisible.
			var back := fposmod(angle+PI*.5,TAU)
			var lap := floori((angle+PI*.5)/TAU)
			if laps[idx]!=lap and laps[idx]>=0 and roster.size()>cards.size():
				seats[idx] = next_entrant()
			laps[idx] = lap
			var id:int = seats[idx]
			fade *= smoothstep(0.,.21,min(back,TAU-back))
			fade *= smoothstep(1.66,2.68,Vector2(pos.x,pos.y).length())
			fade *= (.73+.27*front)*(.56+.44*smoothstep(.05,.42,abs(dir.z)))
			var projected := rig.transform * pos
			projected *= 21./(z-projected.z)
			fade *= 1.-smoothstep(3.65,5.1,abs(projected.y))
			fade *= 1.-(1.-smoothstep(1.45,3.95,abs(projected.x)))*smoothstep(3.52,4.25,abs(projected.y))
			card.visible = phase<0. and id>=0 and fade>.005 and ready_for_show
			card.position = pos
			card.rotation = Vector3(-.06-.18*dir.z,-.65*dir.x,.09*dir.x+.094*sin(angle*3.+j*6.))
			card.set_instance_shader_parameter("badge_data",Vector4(id, (id%19)/18.,.42+.58*front,fade))
			idx+=1

