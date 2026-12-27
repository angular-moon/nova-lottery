extends Node3D

const Grades = preload("res://scripts/grades.gd")
const Relic = preload("res://scripts/relic.gd")
const Flight = preload("res://scripts/flight_feathers.gd")
const BambooArray = preload("res://scripts/bamboo_swords.gd")
const Blade = preload("res://shaders/plume.gdshader")
const Orbit = preload("res://shaders/orrery.gdshader")
var fanren:=false
var seats:=1
var swords:BambooArray
var sword_seal:=ShaderMaterial.new()
var seal_plane:MeshInstance3D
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
	seal.shader = preload("res://shaders/fanren_seal.gdshader") if fanren else Orbit
	seal.render_priority = 2
	var quad := QuadMesh.new()
	quad.size=Vector2(1960,1120)
	seal_plane=part(quad,seal)
	add_child(frame)
	if fanren:
		sword_seal.shader=preload("res://shaders/bamboo_seal.gdshader")
		sword_seal.render_priority=1
		swords=BambooArray.new()
		frame.add_child(swords)
		visible=false
		return
	feathers.shader = Blade
	feathers.render_priority = 3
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

func animate(dt:float, rank:int, phase:float, amount:float, card:Relic, folding:float, anchor:Vector3):
	if fanren and rank==0 and not visible:
		# Start each draw at the same azimuth, even after a long previous win.
		age=0.
	visible=amount>.001
	if not visible:
		return
	if not fanren and last_rank!=rank:
		for i in 2:
			wings[i].mesh=forms[3 if rank==1 else 0]
		last_rank=rank
	age+=dt
	var target:Vector2=card.lean*smoothstep(1.86,2.35,phase)*(1.-folding)
	drift=drift.lerp(target,1.-exp(-dt*4.8))
	# Center the whole wheel on the camera axis, independent of the
	# winner's approach and the number of cards entering the foreground.
	if fanren and rank==0:
		seal_plane.material_override=sword_seal
		sword_seal.set_shader_parameter("clock",age)
		sword_seal.set_shader_parameter("intensity",amount)
		sword_seal.set_shader_parameter("phase",phase)
		frame.visible=true
		frame.position=Vector3.ZERO
		swords.advance(age,phase,amount,folding,seats,drift,sword_seal)
		return
	# Keep the shoulder socket aligned with the moving card as the wings unfold.
	var emerging:=1.-smoothstep(1.24,2.13,phase)
	var depth:=11.+2.65*emerging+14.*folding
	var follow:=maxf(emerging,smoothstep(.0,.33,folding))
	var attach:=Vector3(anchor.x,anchor.y,0.)*(depth*follow/maxf(.1,-anchor.z))
	frame.position=Vector3(attach.x,attach.y,11.-depth)/scale.x
	if fanren:
		seal_plane.material_override=seal
		seal.set_shader_parameter("tier",rank)
		seal.set_shader_parameter("clock",age)
		seal.set_shader_parameter("intensity",amount)
		seal.set_shader_parameter("phase",phase)
		seal.set_shader_parameter("tilt",drift)
		seal.set_shader_parameter("seats",seats)
		frame.visible=false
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
