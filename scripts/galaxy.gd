extends Node3D
const Grades = preload("res://scripts/grades.gd")
const Motion = preload("res://scripts/motion.gd")
const Assets = preload("res://scripts/stage_assets.gd")
var motion:int = Motion.ORBIT
var motion_fade := 1.
var rank := -1:
	set(value):
		if rank!=value:
			rank=value
			accent=Color(Grades.BASES[rank]).srgb_to_linear().lerp(Color(Grades.METALS[rank]).srgb_to_linear(),.17)
			materials.black_hole.set_shader_parameter("grade",accent)
			materials.dust.set_shader_parameter("accent",accent)
			for badge in selected_cards:
				badge.material_override.set_shader_parameter("gather",rank==3)
var accent: Color
var selected_cards: Array[MeshInstance3D] = []
var _selected_ids := Vector4(-1.,-1.,-1.,-1.)
var _selected_count := 0
var portrait_library
var assets:Assets
var _cancelled:=false

const Badges = preload("res://scripts/badges.gd")
const RINGS = [5.6, 8.3, 11.5]
const TILTS = [.30,.228,.413]
const ROLLS = [.255,.155,.185]
var materials := {}
var camera := Camera3D.new()
var rig := Node3D.new()
var core := Node3D.new()
var sky_plane: MeshInstance3D
var streams := preload("res://scripts/streams.gd").new()
var burst_layers := []
var roster := []
var rng := RandomNumberGenerator.new()
var orbit := 0.0
var time := 0.0
var beat := 0.0
var ready_for_show := false
signal atlas_failed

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

func cancel_loading():
	_cancelled=true

func make_atlas(people: Array, font: Font):
	# Index by the full roster, even when the current prize only covers one team.
	var grid:=Badges.grid_for(people.size())
	if assets:
		var cached:=assets.keep_roster(people)
		if cached:
			# Allow the new stage's nebula to bake before uncovering the feed.
			await RenderingServer.frame_post_draw
			if not _cancelled and is_inside_tree():
				_bind_badges(cached,grid)
			return
	var pixels:=Vector2i(Badges.CELL)*grid
	var atlas := SubViewport.new()
	atlas.size = pixels
	atlas.disable_3d = true
	atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(atlas)
	var badges := Badges.new()
	badges.font = font
	badges.people = people
	badges.library = portrait_library
	atlas.add_child(badges)
	await RenderingServer.frame_post_draw
	if _cancelled or not is_inside_tree():
		atlas.queue_free()
		return
	var texture:=atlas.get_texture()
	var img:=texture.get_image() if texture else null
	atlas.queue_free()
	if not img or img.is_empty() or img.get_size()!=pixels or img.generate_mipmaps()!=OK:
		atlas_failed.emit()
		return
	var badges_tex:=ImageTexture.create_from_image(img)
	if not badges_tex or not badges_tex.get_rid().is_valid():
		atlas_failed.emit()
		return
	if assets:
		assets.remember_badges(people,badges_tex)
	_bind_badges(badges_tex,grid)

func _bind_badges(badges_tex:ImageTexture,grid:Vector2i):
	for card in selected_cards:
		card.material_override.set_shader_parameter("badges",badges_tex)
		card.material_override.set_shader_parameter("badge_grid",Vector2(grid))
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
	env.glow_intensity = .44 if library.fanren else .81
	env.glow_strength = 1.18
	env.glow_bloom = .032
	env.glow_hdr_threshold = .87
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	camera.environment = env
	add_child(rig)
	add_child(core)
	var sky := QuadMesh.new()
	sky_plane = model(self,sky,material("sky"))
	sky_plane.position.z = -26.
	if library.fanren:
		materials.sky.shader=preload("res://shaders/fanren_sky.gdshader")
		materials.sky.set_shader_parameter("landscape",load("res://art/fanren_mountains.png"))
	else:
		_bake_nebula()
	_make_stage(people,font)

func _bake_nebula():
	# Bake the fractal once. Only the gravitational lens and starlight change.
	var clouds := SubViewport.new()
	clouds.size = Vector2i(3072,1152)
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

func _make_stage(people:Array,font:Font):
	var disk := QuadMesh.new()
	disk.size = Vector2.ONE*12.
	model(core,disk,material("black_hole"))
	if portrait_library.fanren:
		materials.black_hole.shader=preload("res://shaders/fanren_core.gdshader")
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
		var badge:=model(camera,chosen,portrait)
		badge.visible=false
		selected_cards.append(badge)
	add_child(streams)
	streams.setup(mat)
	if portrait_library.fanren:
		for badge in selected_cards:
			badge.material_override.set_shader_parameter("fanren",true)
		for layer in [materials.belt,materials.dust,streams.glow]:
			layer.set_shader_parameter("fanren",true)
	make_atlas(people,font)

func fit_canvas(canvas:Vector2):
	# Match the same stage coordinates on 4:3, 16:9 and wide projectors.
	camera.fov = rad_to_deg(2.*atan(tan(deg_to_rad(18.))*canvas.y/1080.))
	streams.spread = maxf(1.,canvas.x/1920.)
	var field:=canvas/1080.
	sky_plane.mesh.size=field*30.55
	materials.sky.set_shader_parameter("field",field)

func assign_cards(ids: Array):
	# Visual order is independent of the actual drawing order.
	roster = ids.duplicate()
	roster.shuffle()
	streams.assign(roster)

func set_motion(index:int):
	motion=index
	streams.configure(index)
	for mat:ShaderMaterial in [materials.black_hole,materials.dust]:
		mat.set_shader_parameter("motion",index)

# Switch geometry only under the fade. Quick repeated taps target the latest
# selection and do not enqueue extra transitions or reshuffle the roster.
func transition_motion(dt:float,index:int):
	if motion!=index:
		motion_fade=move_toward(motion_fade,0.,dt*8.)
		if motion_fade==0.:
			set_motion(index)
	else:
		motion_fade=move_toward(motion_fade,1.,dt*4.4)

func plane(k:int) -> Basis:
	return Basis(Vector3.BACK,ROLLS[k])*Basis(Vector3.RIGHT,TILTS[k])

func make_belts():
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for k in 3:
		for j in (4 if k==0 else 6):
			var rad: float = RINGS[k] + rng.randf_range(-.72,.66)
			var basis := plane(k)*Basis(Vector3.RIGHT,rng.randf_range(-.044,.044))
			var warm := (j%5==0)
			var hue := 1. if warm else rng.randf()*.9
			rings.append([rad,basis,hue,rng.randf_range(.08,.22),rng.randf_range(.11,.33)])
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
		mesh.instance_count = [6100,3700,1800,78,1240][k]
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

func _set_portrait(index:int,actor:int):
	var crop:Rect2=portrait_library.face(actor)
	var mat:ShaderMaterial=selected_cards[index].material_override
	mat.set_shader_parameter("face_tex",portrait_library.texture(actor))
	mat.set_shader_parameter("crop",Vector4(crop.position.x,crop.position.y,crop.size.x,crop.size.y))

func select_group(group:Array):
	_selected_ids=Vector4(-1.,-1.,-1.,-1.)
	_selected_count=mini(group.size(),selected_cards.size())
	for i in _selected_count:
		_selected_ids[i]=float(group[i].id)
		_set_portrait(i,group[i].actor)
	materials.cards.set_shader_parameter("winners",_selected_ids)

# Correct for perspective so the short SR moves ease in screen space.
func _depth_progress(t:float, from_depth:float, to_depth:float) -> float:
	return t*from_depth/lerpf(to_depth,from_depth,t)

# Form each SR portrait near its own seat. Keep the four paths small enough
# that even the outside pair stays on screen while the roster fades away.
func _gather_sr(badge:MeshInstance3D, lane:float, side:float, target:float, t:float):
	var settle:=smoothstep(.035,.46,t)
	var left:=1.-settle
	var arc:=sin(PI*settle)
	var drift:=Vector2(.58*left,.28*left+.13*arc)*side
	var bank:=.14*left
	match motion:
		Motion.HELIX:
			drift=Vector2(.51*cos(left*1.72),.48*sin(left*1.72))*left*side
			bank+=side*.15*arc
		Motion.METEOR:
			drift=Vector2(.57,.43)*left
			bank=-.21*left
		Motion.NOVA:
			drift=Vector2(-lane*.21*left,.24*arc)
			bank=side*.15*arc
	# Interpolate the apparent width and keep each lane fixed as depth changes.
	var approach:=_depth_progress(settle,target+2.4,target)
	var depth:=lerpf(target+2.4,target,approach)
	badge.position=Vector3((lane+drift.x)*depth/target,drift.y*depth/target,-depth)
	badge.rotation=Vector3(.09*arc,-side*.28*left,bank)
	badge.scale=Vector3.ONE*lerpf(.68,1.29,approach)

func lock_badge(progress:float):
	const START_DEPTH := 13.
	const RETREAT := 8.
	materials.cards.set_shader_parameter("lock",progress)
	var drain := smoothstep(.1,.55,progress) if rank==0 else 0.
	materials.cards.set_shader_parameter("drain",drain)
	materials.black_hole.set_shader_parameter("drain",drain)
	var end:=.90 if rank==3 else .82
	var locking:=progress>0. and progress<end
	for i in selected_cards.size():
		selected_cards[i].visible=locking and i<_selected_count
	if not locking:
		return
	var tint:=Color(Grades.METALS[rank]).srgb_to_linear()
	var target:float=[4.8,4.8,5.1,5.6,6.3][_selected_count]
	var exit := smoothstep(.54,end,progress)
	if rank==3:
		exit=_depth_progress(exit,target,target+RETREAT)
	for i in _selected_count:
		var badge:=selected_cards[i]
		var employee:=int(_selected_ids[i])
		var offset:=i-(_selected_count-1)*.5
		var side:float=-1. if offset<0. or (offset==0. and employee%2==0) else 1.
		var lane := offset*1.58
		var delay:=.025*absf(offset)
		var opacity := smoothstep(.045,.245,progress-delay) if rank==3 else smoothstep(.0,.20,progress)
		opacity*=1.-smoothstep(.25,.94,exit)
		badge.set_instance_shader_parameter("badge_data",Vector4(employee,(employee%19)/18.,1.,opacity))
		badge.set_instance_shader_parameter("charging",progress)
		badge.material_override.set_shader_parameter("selected_tint",tint)
		# All seats have settled before the shared retreat starts at .54.
		if rank==3 and exit==0.:
			_gather_sr(badge,lane,side,target,progress-delay)
			continue
		var enter := smoothstep(delay,.37+delay,progress)
		var arc := sin(enter*PI)
		var x := lane+side*(4.95+absf(offset))*(1.-enter)
		var y := .17*x*(1.-enter)+side*.88*arc
		var depth := lerpf(START_DEPTH,target,enter)+exit*RETREAT
		var bank := .21*(1.-enter)-.39*exit
		match motion:
			Motion.HELIX:
				var spin := (1.-enter)*1.88
				x = lane+side*5.1*cos(spin)*(1.-enter)
				y = side*3.4*sin(spin)*(1.-enter)
				bank += side*.45*arc
			Motion.METEOR:
				x = lane+5.4*(1.-enter)-1.35*arc
				y = 4.25*(1.-enter)-.80*arc
				bank = -.45*(1.-enter)+.17*arc+.32*exit
			Motion.NOVA:
				x = lane*enter+side*.6*arc
				y = (1.35+.31*absf(offset))*arc
				depth = lerpf(19.,target,enter)-.91*arc+exit*RETREAT
				bank = side*.49*arc
		badge.position=Vector3(x*(1.-exit),y+lane*.39*sin(exit*PI),-depth)
		badge.rotation=Vector3(.14*arc,-side*(.84*(1.-enter)+exit*PI*.48),bank)
		badge.scale=Vector3.ONE*(.68+.61*enter+.055*arc)*(1.-.87*exit)

func animate(dt:float, energy:float, collapse:float, dark:float, victory:float, phase:float, pace:float, gallery:bool):
	time += dt*pace
	beat += dt*pace*(1.+energy*.87+collapse*.6)
	orbit += dt*pace*(.067+energy*.17)
	var draw := energy*(1.-collapse)
	var stream_fade := (1.-smoothstep(.02,.43,victory))*(1.-smoothstep(.0,.52,collapse))
	if phase>=0. or gallery or not ready_for_show:
		stream_fade = 0.
	streams.advance(dt,draw,collapse,stream_fade*motion_fade,time,accent)

	# The lens grows during the draw, then contracts with the last plaque.
	# Leave it closed behind the emerging award so it cannot pop back on impact.
	var shrink := smoothstep(.50,.91,collapse) if rank==0 else smoothstep(.75,1.,collapse)
	var radius := (1.38+.22*energy+.34*collapse)*(1.-.966*shrink)
	core.scale = Vector3.ONE*radius
	if motion==Motion.HELIX:
		materials.dust.set_shader_parameter("core_scale",radius)
	core.visible = not gallery and phase<0. and dark<.999 and victory<.999
	rig.visible = not gallery
	var lens_radius := 1.31*radius/(42.*tan(deg_to_rad(18.)))
	materials.sky.set_shader_parameter("radius",lens_radius*(1.-victory) if core.visible else 0.)
	var shadow := maxf(dark,collapse*.77)
	if phase>=0.:
		shadow = 1.-smoothstep(.0,.49,phase)
	if portrait_library.fanren:
		materials.sky.set_shader_parameter("gallery",gallery)
	materials.sky.set_shader_parameter("dim",(.14 if portrait_library.fanren else .36) if gallery else shadow)
	materials.black_hole.set_shader_parameter("dim",maxf(maxf(dark,victory),.78*(1.-motion_fade)))
	materials.black_hole.set_shader_parameter("collapse",collapse)
	var shade := maxf(shadow,maxf(victory*.71,collapse*.98))
	if portrait_library.fanren and rank==0 and phase>=0.:
		# Leave the sky behind the circular seal free of orbital trails.
		shade=maxf(shade,.97)
	materials.dust.set_shader_parameter("dim",maxf(shade,1.-motion_fade))
	materials.dust.set_shader_parameter("collapse",collapse)
	materials.belt.set_shader_parameter("dim",shade)
	for mat:ShaderMaterial in [materials.sky,materials.black_hole,materials.belt,materials.dust]:
		mat.set_shader_parameter("power",energy)
		mat.set_shader_parameter("clock",beat)
	materials.cards.set_shader_parameter("clock",beat)
	for mat:ShaderMaterial in [materials.sky,materials.belt,materials.dust]:
		mat.set_shader_parameter("victory",victory)
	materials.dust.set_shader_parameter("orbit",orbit)

func sparks(phase:float,blast:float,opacity:float):
	materials.dust.set_shader_parameter("phase",phase)
	materials.dust.set_shader_parameter("blast",blast)
	materials.dust.set_shader_parameter("spark_fade",opacity)
	for i in burst_layers.size():
		var active := blast>0. and blast<5.5 if i==0 else rank<2 and phase>1.62 and phase<5.1
		burst_layers[i].visible = opacity>0. and active
		burst_layers[i].multimesh.visible_instance_count = int(burst_layers[i].multimesh.instance_count*[1.,.74,.39,.17][rank])

