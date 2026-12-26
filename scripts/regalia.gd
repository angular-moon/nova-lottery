extends Node3D

const Grades = preload("res://scripts/grades.gd")
const Relic = preload("res://scripts/relic.gd")
const Flight = preload("res://scripts/flight_feathers.gd")
const Blade = preload("res://shaders/plume.gdshader")
const Orbit = preload("res://shaders/orrery.gdshader")
var fanren:=false
var seats:=1
var wings: Array[MeshInstance3D] = []
var forms: Array[ImmediateMesh] = []
var frame := Node3D.new()
var feathers := ShaderMaterial.new()
var seal := ShaderMaterial.new()
var air := ShaderMaterial.new()
var wake: MeshInstance3D
var drift_time := 0.
var age := 0.
var last_rank := -1
var drift := Vector2.ZERO
var hover_age := 3.
var hovering := false

func _ready():
	position.z = -11.
	scale = Vector3.ONE*(22.*tan(deg_to_rad(18.))/1080.)
	feathers.shader = preload("res://shaders/fanren_sword.gdshader") if fanren else Blade
	feathers.render_priority = 3
	seal.shader = preload("res://shaders/fanren_seal.gdshader") if fanren else Orbit
	seal.render_priority = 2
	var quad := QuadMesh.new()
	quad.size=Vector2(1960,1120)
	part(quad,seal)
	add_child(frame)
	if fanren:
		make_swords()
		visible=false
		return
	if forms.is_empty():
		var sculpt:=Flight.new()
		for style in 4:
			forms.append(sculpt.build(style))
	for pair in 3:
		for side in [-1.,1.]:
			var wing:=part(forms[pair],feathers,frame)
			wing.scale.x=side
			wing.position.z=-float(pair)*14.
			wing.custom_aabb=AABB(Vector3(-440,-780,-1120),Vector3(1510,1560,1560))
			wing.set_instance_shader_parameter("hand",side)
			wing.set_instance_shader_parameter("flight",float(pair))
			wings.append(wing)
	air.shader=preload("res://shaders/downdraft.gdshader")
	air.render_priority=4
	wake=part(shedding(),air)
	wake.custom_aabb=AABB(Vector3(-1160,-700,-410),Vector3(2320,1400,940))
	wake.visible=false
	visible=false

# A single buffer for airborne down and smaller glints. Each detached feather
# has a flexible vane, with enough segments to twist along the shaft.
func shedding() -> ImmediateMesh:
	var mesh:=ImmediateMesh.new()
	var rng:=RandomNumberGenerator.new()
	rng.seed=721005
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 442:
		var large:=i<22
		var n:=12 if large else 1
		mesh.surface_set_color(Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
		mesh.surface_set_uv2(Vector2(-1. if i%2==0 else 1.,1. if large else 0.))
		for j in n:
			for c in [0,1,2,2,1,3]:
				var uv:=Vector2((j+c/2)/float(n),c%2)
				mesh.surface_set_uv(uv)
				mesh.surface_add_vertex(Vector3(uv.x-.5,uv.y-.5,0.))
	mesh.surface_end()
	return mesh

func part(mesh:Mesh,mat:Material,parent:Node3D=self) -> MeshInstance3D:
	var m:=MeshInstance3D.new()
	m.mesh=mesh
	m.material_override=mat
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m

func make_swords():
	feathers.set_shader_parameter("blade",load("res://art/fanren_sword.png"))
	var sword:=QuadMesh.new()
	sword.size=Vector2(520.,216.)
	for pair in 3:
		for side in 2:
			var mesh:=part(sword,feathers,frame)
			mesh.set_instance_shader_parameter("jade",pair==1)
			wings.append(mesh)

func formation(phase:float,amount:float,folding:float,rank:int):
	# The hilts leave the seal in pairs. Use a shallower fan above a group,
	# so even a four-seat reveal leaves all the names and faces unobstructed.
	frame.visible=rank==0
	seal.set_shader_parameter("seats",seats)
	if not frame.visible:
		return
	feathers.set_shader_parameter("clock",age)
	feathers.set_shader_parameter("intensity",amount)
	for i in wings.size():
		var pair:=i/2
		var side:=1. if i%2 else -1.
		var reveal:=smoothstep(.64+.16*pair,1.78+.16*pair,phase)*(1.-folding)
		var fan:=sin(reveal*PI)*.21
		var lean:=.012*sin(age*1.4+pair*1.2)
		var angle:=.48-.39*pair+lean
		var distance:=555.
		var rise:=26.
		if seats>1:
			angle=.16-.046*pair+lean
			distance=497.+pair*40.
			# Fit the three pairs between the branding row and the card crests.
			rise=384.-35.*pair-distance*sin(angle)
		angle+=fan
		var reach:=distance*reveal
		var sword:=wings[i]
		sword.visible=reveal>.001
		sword.position=Vector3(side*reach*cos(angle),reach*sin(angle)+rise*reveal+6.*sin(age*1.7+pair),-14.*pair)
		sword.rotation=Vector3(0.,side*fan,angle if side>0 else PI-angle)
		sword.scale=Vector3.ONE*reveal*(1. if seats==1 else .68)

func animate(dt:float, rank:int, phase:float, amount:float, card:Relic, folding:float, anchor:Vector3):
	visible=amount>.001
	if not visible:
		return
	if not fanren and last_rank!=rank:
		for i in 2:
			wings[i].mesh=forms[3 if rank==1 else 0]
		last_rank=rank
	age+=dt
	# Keep the shoulder socket aligned with the moving card as the wings unfold.
	var emerging:=1.-smoothstep(1.24,2.13,phase)
	var depth:=11.+2.65*emerging+14.*folding
	var follow:=maxf(emerging,smoothstep(.0,.33,folding))
	var attach:=Vector3(anchor.x,anchor.y,0.)*(depth*follow/maxf(.1,-anchor.z))
	frame.position=Vector3(attach.x,attach.y,11.-depth)/scale.x
	var target:Vector2=card.lean*smoothstep(1.86,2.35,phase)*(1.-folding)
	drift=drift.lerp(target,1.-exp(-dt*4.8))
	if fanren:
		seal.set_shader_parameter("tier",rank)
		seal.set_shader_parameter("clock",age)
		seal.set_shader_parameter("intensity",amount)
		seal.set_shader_parameter("phase",phase)
		seal.set_shader_parameter("tilt",drift)
		formation(phase,amount,folding,rank)
		return
	hover_age+=dt
	if card.lift>.48 and not hovering and phase>=Grades.FINISH and folding==0.:
		if hover_age>1.55:
			hover_age=0.
		hovering=true
	elif card.lift<.1:
		hovering=false
	feathers.set_shader_parameter("hover_age",hover_age)
	for mat in [feathers,seal]:
		mat.set_shader_parameter("tier",float(rank))
		mat.set_shader_parameter("clock",age)
		mat.set_shader_parameter("intensity",amount)
		mat.set_shader_parameter("phase",phase)
		mat.set_shader_parameter("tilt",drift)
	feathers.set_shader_parameter("fold",folding)
	wake.visible=rank<2 and phase>1.46
	if wake.visible:
		drift_time+=dt
		air.set_shader_parameter("life",drift_time)
		air.set_shader_parameter("tier",float(rank))
		air.set_shader_parameter("opacity",amount)
	elif phase>0.:
		drift_time=0.
	for i in wings.size():
		var pair:=i/2
		wings[i].visible=pair<Grades.WINGS[rank] and phase>.61+pair*.165
