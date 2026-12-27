extends MultiMeshInstance3D

# Local axes run from pommel to point (+X), across the cutting edges (+Y)
# and up the blade ridge (+Z). The entire array shares one two-surface mesh.
const Grades=preload("res://scripts/grades.gd")
const COUNT:=72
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

# Twelve curling streams, each with five smaller swords following the lead.
# The tip travels down a spiral in 3D. Its tangent determines the heading,
# so a blade can pass through the hub and leave on the opposite side.
func approach(i:int,phase:float) -> Transform3D:
	var side:=(i+3)%6-3
	var lane:=((i-side)/6)%12
	var rank:=absi(side)
	var seed:=sin(i*13.41)
	var lag:=.065*rank+.046*sin(lane*4.17)+.019*seed
	var arrive:=Grades.BRAKE-.033+.021*rank+.022*seed
	var t:=clampf((phase+.125-lag)/(arrive+.125-lag),-.15,1.)
	var d:=1120.*(1.-t)*(1.-.68*t*(1.-t))
	var curl:=1.18+.25*sin(lane*2.27)
	var angle:=lane*TAU/12.-.29+side*.054-curl*log(1.+d/445.)
	var ray:=Vector3(cos(angle),sin(angle),0.)
	var across:=Vector3(-ray.y,ray.x,0.)
	var slope:=.49+.12*sin(lane*3.46)
	var distance:=d+rank*18.+13.
	var axis:=(ray-across*curl*distance/(445.+d)-Vector3.BACK*slope).normalized()
	var tip:=-ray*distance+Vector3.BACK*(slope*d-170.-47.*rank)
	var length:=(348. if rank==0 else 191.-21.*rank)*(1.+.11*seed)
	var y:=Vector3.BACK.cross(axis).normalized()
	return Transform3D(Basis(axis*length,y,axis.cross(y)),tip-axis*length)

# Fit each wake to earlier points on the lead's path, with its first
# tangent along the grip. Sampling by time keeps replay frame-independent.
func trace_paths(phase:float,amount:float):
	if trails.get_surface_count():
		trails.clear_surfaces()
	if phase>=.526:
		return
	silk.set_shader_parameter("strength",amount*(1.-smoothstep(.382,.526,phase)))
	trails.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,silk)
	const STEPS:=16
	for lane in 12:
		var lead:=approach(lane*6,phase)
		var head:=lead.origin+lead.basis.x*.095
		var control:=lead.origin-lead.basis.x*.53
		var bend:=approach(lane*6,phase-.155).origin
		var tail:=approach(lane*6,phase-.29).origin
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
	var close:=smoothstep(.12,.51,phase)
	var release:=clampf((phase-.527)/.30,0.,1.)
	var bloom:=1.+(2.82*release-1.)*(1.-release)*(1.-release)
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
	trace_paths(phase,amount)

	for i in COUNT:
		var slot:=i%6
		var variation:=sin(float(i)*23.13)
		var size:float=HEIGHTS[slot]+.022*cos(float(i)*17.31)
		var angle:=TAU*i/COUNT+spin-.012*sin(TAU*slot/6.)
		var ray:=Vector3(cos(angle),sin(angle),0.)
		var wave:=3.*angle-clock*1.43
		var root:=radius+(25.*variation+10.*sin(wave)+14.*cos(angle*13.))*zoom*scale_out
		var pos:=ray*root
		pos.z=-182.*(1.-size)+26.*sin(wave)
		var axis:=(ray+Vector3.BACK*.112*cos(wave)).normalized()
		var roll:=.39*sin(wave)+.42*variation
		var span:=size*(345.+7.*sin(wave))*zoom*scale_out
		var fade:=clampf(size+.18,.78,1.)
		var rush:=0.
		if phase<.92:
			# Stop briefly with the tips together, then fire through the
			# center. Follow the primary blades with a staggered second wave.
			var lead:=slot==0
			var launch:=.531 if lead else .569+.023*variation
			var u:=clampf((phase-launch)/.31,0.,1.)
			var reach:=1.+(2.65*u-1.)*(1.-u)*(1.-u)
			var entry:=approach(i,phase)
			var tip:=(entry.origin+entry.basis.x).lerp(pos+axis*span,reach)
			axis=entry.basis.x.normalized().lerp(axis,minf(1.,reach)).normalized()
			span=lerpf(entry.basis.x.length(),span,smoothstep(.0,.68,u))
			pos=tip-axis*span
			rush=1.-smoothstep(.02,.65,u)
			roll=lerpf(roll,.57*sin(i*2.6+phase*11.)+.86*(1.-close),rush)
			fade=lerpf(fade,1. if lead else .46-.26*close,rush)
			rush*=.64 if lead else .26
		pos+=Vector3(center.x,-center.y,0.)
		var y:=Vector3.BACK.cross(axis).normalized().rotated(axis,roll)
		var basis:=Basis(axis,y,axis.cross(y)).scaled(Vector3.ONE*maxf(.001,span))
		multimesh.set_instance_transform(i,Transform3D(basis,pos))
		multimesh.set_instance_custom_data(i,Color(fade,float(i)/COUNT,size,rush))
