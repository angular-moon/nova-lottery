extends MultiMeshInstance3D

# Local axes run from pommel to point (+X), across the cutting edges (+Y)
# and up the blade ridge (+Z). The entire array shares one two-surface mesh.
const Grades=preload("res://scripts/grades.gd")
const COUNT:=72
const FORMED:=.93
const BEND_RADIUS:=770.
const HEIGHTS:=[1.,.93,.66,.72,.65,.93]
var metal:=ShaderMaterial.new()
var aura:=ShaderMaterial.new()
var trails:=ImmediateMesh.new()
var silk:=ShaderMaterial.new()

func _ready():
	metal.shader=preload("res://shaders/fanren_sword.gdshader")
	metal.render_priority=3
	aura.shader=preload("res://shaders/bamboo_light.gdshader")
	aura.render_priority=2
	silk.shader=preload("res://shaders/bamboo_trail.gdshader")
	silk.render_priority=2
	var wake:=MeshInstance3D.new()
	wake.mesh=trails
	wake.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wake)
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=forge()
	batch.instance_count=COUNT
	batch.custom_aabb=AABB(Vector3(-1460,-840,-960),Vector3(2920,1680,1920))
	multimesh=batch
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# A faceted loft through sections (distance, half width, half depth, offset).
# The blade, brass edges and hilt use the same normalized length scale.
func loft(mesh:ImmediateMesh,sections:Array,kind:float,sides:=8):
	var prev:=PackedVector3Array()
	for s:Vector4 in sections:
		var ring:=PackedVector3Array()
		for i in sides:
			var angle:=TAU*i/sides
			ring.append(Vector3(s.x,s.w+s.y*cos(angle),s.z*sin(angle)))
		if not prev.is_empty():
			for i in sides:
				var j:=(i+1)%sides
				var normal:=(prev[j]-prev[i]).cross(ring[i]-prev[i]).normalized()
				mesh.surface_set_normal(normal)
				for v:Vector3 in [prev[i],prev[j],ring[i],ring[i],prev[j],ring[j]]:
					mesh.surface_set_uv(Vector2(v.x,kind))
					mesh.surface_add_vertex(v)
		prev=ring

func forge() -> ImmediateMesh:
	var mesh:=ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,metal)
	# Flat pommel, carved jade grip and low circular guard. X is measured
	# from the pommel, with the guard a quarter of the way to the point.
	loft(mesh,[Vector4(0,.0001,.0001,0),Vector4(.001,.034,.034,0),
		Vector4(.009,.034,.034,0),Vector4(.014,.028,.028,0),
		Vector4(.036,.019,.019,0),Vector4(.206,.018,.018,0),
		Vector4(.229,.021,.021,0),Vector4(.242,.029,.029,0)],1.,12)
	for joint:float in [.012,.101,.115,.127,.184,.198,.212,.226]:
		var radius:=.031 if joint<.02 else .022
		loft(mesh,[Vector4(joint-.004,radius-.004,radius-.004,0),Vector4(joint-.002,radius,radius,0),
			Vector4(joint+.002,radius,radius,0),Vector4(joint+.005,radius-.004,radius-.004,0)],3.,10)
	loft(mesh,[Vector4(.235,.021,.021,0),Vector4(.238,.066,.066,0),
		Vector4(.241,.070,.070,0),Vector4(.254,.069,.069,0),
		Vector4(.258,.066,.066,0),Vector4(.259,.042,.041,0)],3.,20)
	loft(mesh,[Vector4(.244,.069,.069,0),Vector4(.246,.071,.071,0),
		Vector4(.251,.071,.071,0),Vector4(.253,.069,.069,0)],2.,20)

	# Waisted throat and straight double-edged blade, tapering into a
	# green point. The gold cutting edges end before the point.
	var profile:=[Vector4(.256,.047,.033,0),Vector4(.264,.036,.027,0),
		Vector4(.276,.027,.021,0),Vector4(.284,.026,.019,0),
		Vector4(.294,.032,.016,0),Vector4(.306,.032,.016,0),
		Vector4(.90,.020,.010,0),Vector4(.925,.019,.009,0),
		Vector4(.947,.015,.007,0),Vector4(1.,.001,.001,0)]
	loft(mesh,profile,0.,8)
	for side:float in [-1.,1.]:
		var bevel:=[]
		for p:Vector4 in profile.slice(0,-1):
			var w:=.004 if p.x<.9 else .004*clampf((.947-p.x)/.047,.01,1.)
			bevel.append(Vector4(p.x,w,w*1.42,p.y*side))
		loft(mesh,bevel,2.,6)
	# Bamboo spine. Each raised collar has a narrow lip and a recessed
	# shoulder. Internodes become shorter and narrower towards the tip.
	var spine:=[Vector4(.292,.019,.016,0)]
	for joint:float in [.298,.40,.486,.56,.63,.69,.745,.80,.86,.912]:
		var w:=lerpf(.0135,.0052,(joint-.298)/.614)
		var h:=w+.007
		spine.append_array([Vector4(joint-.009,w,h,0),Vector4(joint-.003,w*1.29,h+.002,0),
			Vector4(joint,w*1.32,h+.003,0),Vector4(joint+.004,w,h,0),
			Vector4(joint+.019,w*.89,h-.001,0)])
	spine.append(Vector4(.992,.0001,.0001,0))
	loft(mesh,spine,4.,8)
	mesh.surface_end()
	# A soft sheath of light, independent of the geometry's metal highlights.
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,aura)
	for i in [0,1,2,2,1,3]:
		var uv:=Vector2(-.45 if i<2 else 1.18,-.145 if i%2==0 else .145)
		mesh.surface_set_uv(uv)
		mesh.surface_add_vertex(Vector3(uv.x,uv.y,0.))
	mesh.surface_end()
	return mesh

func blade_size(i:int) -> float:
	return HEIGHTS[i%6]+.022*cos(float(i)*17.31)

# Every blade follows a continuous path past the seal. Adjacent streams
# cross at different times and depths, with space between their tips.
func crossing(i:int) -> float:
	var side:=(i+3)%6-3
	var lane:=((i+3)/6)%12
	return Grades.BRAKE-.023+.041*absi(side)+.039*sin(lane*2.17)+.012*sin(i*13.41)

# Position along the stream, negative on the way in. The outgoing curve
# starts with the incoming velocity and settles into the rotating wheel
# with zero relative velocity and acceleration.
func travel(dt:float,speed:float,duration:float,distance:float) -> float:
	if dt<0.:
		var t:=maxf(-1.15,dt*speed/1120.)
		return 1120.*t*(1.+.68*t*(1.+t))
	var u:=minf(dt/duration,1.)
	var rest:=1.-u
	var slope:=speed*duration/distance
	return distance*(1.-rest*rest*rest*(1.+(3.-slope)*u-2.15*u*u))

func pose_at(i:int,phase:float,clock:float,zoom:float,scale_out:float) -> Transform3D:
	var slot:=i%6
	var variation:=sin(float(i)*23.13)
	var size:=blade_size(i)
	var angle:=TAU*i/COUNT+clock*.071-.26*(1.-smoothstep(1.12,1.91,phase))+.44*(1.-scale_out)-.012*sin(TAU*slot/6.)
	var wave:=3.*angle-clock*1.43
	var root:=(204.+25.*variation+10.*sin(wave)+14.*cos(angle*13.))*zoom*scale_out
	var ray:=Vector3(cos(angle),sin(angle),0.)
	var pos:=ray*root
	pos.z=-182.*(1.-size)+26.*sin(wave)
	var axis:=(ray+Vector3.BACK*.112*cos(wave)).normalized()
	var roll:=.39*sin(wave)+.42*variation
	var span:=size*(345.+7.*sin(wave))*zoom*scale_out
	if phase<FORMED:
		var lane:=((i+3)/6)%12
		var rank:=absi((i+3)%6-3)
		var seed:=sin(i*13.41)
		var lag:=.065*rank+.046*sin(lane*4.17)+.019*seed
		var pass_time:=crossing(i)
		var dt:=phase-pass_time
		var duration:=.385-.038*rank
		var settle:=smoothstep(0.,duration,dt)
		var target:=pos+axis*span
		var distance:=target.dot(ray)
		var speed:=1120./(pass_time+.125-lag)
		var s:=travel(dt,speed,duration,distance)

		# Turn through the hub on a shallow arc. Offset the path along
		# its normal so the leading swords skim the core in a spiral.
		var curl:=1.12+.13*sin(lane*2.27)
		var end_angle:=asinh(distance/BEND_RADIUS)
		var turn:=curl*(asinh(s/BEND_RADIUS)-end_angle)
		var direction:=ray.rotated(Vector3.BACK,turn)
		var tangent:=Vector3.BACK.cross(direction)
		var offset:=(49.+13.*seed+16.*rank)*(1.-settle)
		var slope:=.44+.12*sin(lane*3.46)
		var depth:=-145.-38.*rank-77.*seed+slope*.5*(sqrt(s*s+90.*90.)-s)
		var tip:=direction*s-tangent*offset
		tip.z=lerpf(depth,target.z,smoothstep(-.09,duration*.84,dt))

		# Bank at the blade's midpoint. The grip follows the tip around
		# the bend and straightens as the blade slides into its socket.
		var length:=(348. if rank==0 else 191.-21.*rank)*(1.+.11*seed)
		length*=1.-.18*smoothstep(-.16,.04,dt)
		span=lerpf(length,span,settle)
		var mid:=s-span*.42
		var bank:=atan(curl*mid/sqrt(BEND_RADIUS*BEND_RADIUS+mid*mid))
		var heading:=curl*(asinh(mid/BEND_RADIUS)-end_angle)+bank
		var flight:=(ray.rotated(Vector3.BACK,heading)-Vector3.BACK*slope).normalized()
		axis=flight.lerp(axis,smoothstep(-.02,duration*.94,dt)).normalized()
		pos=tip-axis*span
		var twist:=.57*sin(i*2.6+phase*11.)+.86*(1.-smoothstep(.12,.51,phase))
		roll=lerpf(twist,roll,settle)
	var y:=Vector3.BACK.cross(axis).normalized().rotated(axis,roll)
	return Transform3D(Basis(axis,y,axis.cross(y)).scaled(Vector3.ONE*maxf(.001,span)),pos)

# Fit each wake to earlier points on the lead's path, with its first
# tangent along the grip. Sampling by time keeps replay frame-independent.
func trace_paths(phase:float,clock:float,amount:float):
	if trails.get_surface_count():
		trails.clear_surfaces()
	if phase>=.74:
		return
	silk.set_shader_parameter("strength",amount*(1.-smoothstep(.38,.74,phase)))
	trails.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,silk)
	const STEPS:=16
	var rate:float=Grades.REVEAL[0]/Grades.FINISH
	for lane in 12:
		var lead:=pose_at(lane*6,phase,clock,.85,1.)
		var head:=lead.origin+lead.basis.x*.095
		var bend:=pose_at(lane*6,phase-.155,clock-.155*rate,.85,1.).origin
		var tail:=pose_at(lane*6,phase-.29,clock-.29*rate,.85,1.).origin
		var control:=head-lead.basis.x.normalized()*head.distance_to(tail)*.34
		for j in STEPS+1:
			var u:=float(j)/STEPS
			var p:=head.bezier_interpolate(control,bend,tail,u)
			var tangent:=head.bezier_derivative(control,bend,tail,u)
			var w:=tangent.cross(Vector3.BACK).normalized()*(31.+46.*u)
			# Duplicate endpoints separate adjacent ribbons in the strip.
			trails.surface_set_uv(Vector2(u,-1.))
			if j==0:
				trails.surface_add_vertex(p-w)
			trails.surface_add_vertex(p-w)
			trails.surface_set_uv(Vector2(u,1.))
			trails.surface_add_vertex(p+w)
			if j==STEPS:
				trails.surface_add_vertex(p+w)
	trails.surface_end()

func advance(clock:float,phase:float,amount:float,fold:float,seats:int,drift:Vector2,seal:ShaderMaterial):
	var ignite:=smoothstep(Grades.FLIP-.12,Grades.FLIP+.04,phase)*(1.-smoothstep(Grades.FLIP+.04,2.04,phase))
	var reveal:=smoothstep(1.12,1.91,phase)
	var close:=smoothstep(.12,.53,phase)
	var bloom:=smoothstep(.435,.72,phase)+.062*smoothstep(.5,.69,phase)*(1.-smoothstep(.69,.86,phase))
	var impact:=smoothstep(.505,.56,phase)*(1.-smoothstep(.56,.84,phase))
	var scale_out:=1.-fold
	var zoom:=lerpf(.85,1.25+.085*mini(seats-1,2),reveal)+.062*ignite
	var radius:=lerpf(155.-98.*close,204.,bloom)*zoom*scale_out
	var spin:=clock*.071-.38*(1.-bloom)-.26*(1.-reveal)+fold*.44
	var center:=drift*12.
	seal.set_shader_parameter("radius",radius)
	seal.set_shader_parameter("spin",spin)
	seal.set_shader_parameter("ignite",ignite+impact)
	seal.set_shader_parameter("tilt",center)
	for mat in [metal,aura]:
		mat.set_shader_parameter("clock",clock)
		mat.set_shader_parameter("intensity",amount)
		mat.set_shader_parameter("ignite",ignite+impact)
	trace_paths(phase,clock,amount)

	for i in COUNT:
		var pose:=pose_at(i,phase,clock,zoom,scale_out)
		pose.origin+=Vector3(center.x,-center.y,0.)
		var size:=blade_size(i)
		var fade:=clampf(size+.18,.78,1.)
		var rush:=0.
		if phase<FORMED:
			var lead:=i%6==0
			var mix_out:=smoothstep(-.012,.205,phase-crossing(i))
			fade=lerpf(1. if lead else .48-.19*close,fade,mix_out)
			rush=(.64 if lead else .26)*(1.-mix_out)
		multimesh.set_instance_transform(i,pose)
		multimesh.set_instance_custom_data(i,Color(fade,float(i)/COUNT,size,rush))
