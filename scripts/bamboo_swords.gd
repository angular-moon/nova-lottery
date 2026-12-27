extends MultiMeshInstance3D

# Local axes run from pommel to point (+X), across the cutting edges (+Y)
# and up the blade ridge (+Z). The entire array shares one two-surface mesh.
const Grades=preload("res://scripts/grades.gd")
const LEAD:=12
const GUARD:=24
const STREAM:=36
const COUNT:=LEAD+GUARD+STREAM
var metal:=ShaderMaterial.new()
var aura:=ShaderMaterial.new()

func _ready():
	metal.shader=preload("res://shaders/fanren_sword.gdshader")
	metal.render_priority=3
	aura.shader=preload("res://shaders/bamboo_light.gdshader")
	aura.render_priority=2
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=forge()
	batch.instance_count=COUNT
	batch.custom_aabb=AABB(Vector3(-1460,-840,-960),Vector3(2920,1680,1920))
	multimesh=batch
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# A faceted loft through sections (distance, half width, half depth, offset).
# Four sides give the jade blade its central ridge. The fittings are octagonal.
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
	# Polished central arris, double bevel, spear point.
	loft(mesh,[Vector4(.208,.016,.008,0),Vector4(.255,.024,.010,0),
		Vector4(.83,.015,.006,0),Vector4(.922,.011,.004,0),Vector4(1.,.0001,.0001,0)],0.,4)
	loft(mesh,[Vector4(.002,.001,.001,0),Vector4(.048,.014,.014,0),
		Vector4(.184,.013,.013,0),Vector4(.218,.022,.017,0)],1.)
	# Bamboo joints in gold, spearhead pommel and a pair of swept leaf quillons.
	for x:float in [.046,.09,.134,.176]:
		loft(mesh,[Vector4(x-.005,.013,.013,0),Vector4(x,.018,.018,0),Vector4(x+.005,.013,.013,0)],2.)
	loft(mesh,[Vector4(0,.001,.001,0),Vector4(.028,.026,.02,0),Vector4(.053,.011,.011,0)],2.,6)
	for side:float in [-1.,1.]:
		loft(mesh,[Vector4(.164,.002,.002,.045*side),Vector4(.207,.014,.008,.041*side),
			Vector4(.23,.019,.012,.026*side),Vector4(.31,.001,.001,.017*side)],2.,4)
		loft(mesh,[Vector4(.20,.010,.008,.018*side),Vector4(.225,.014,.01,.041*side),
			Vector4(.27,.008,.005,.054*side),Vector4(.3,.001,.001,.067*side)],2.,4)
	loft(mesh,[Vector4(.176,.013,.013,0),Vector4(.209,.033,.018,0),
		Vector4(.235,.030,.018,0),Vector4(.326,.001,.011,0)],2.)
	# Brass collar and convex green stone at the guard.
	var coin:=Vector3(.213,0,0)
	for i in 24:
		var a:=TAU*i/24.
		var b:=TAU*(i+1)/24.
		for face:float in [1.,-1.]:
			var u:=Vector3(cos(a),face*sin(a),0.)
			var v:=Vector3(cos(b),face*sin(b),0.)
			var front:=Vector3.BACK*face
			var rim:=coin+front*.026
			var outside:=coin+front*.016
			for p in [outside+.034*u,outside+.034*v,rim+.027*u,rim+.027*u,outside+.034*v,rim+.027*v]:
				mesh.surface_set_uv(Vector2(p.x,2.))
				mesh.surface_set_normal((front+u).normalized())
				mesh.surface_add_vertex(p)
			for p in [rim+.027*u,rim+.027*v,coin+front*.035]:
				mesh.surface_set_uv(Vector2(p.x,3.))
				mesh.surface_set_normal((p-coin).normalized())
				mesh.surface_add_vertex(p)
	mesh.surface_end()
	# A soft sheath of light, independent of the geometry's metal highlights.
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,aura)
	for i in [0,1,2,2,1,3]:
		var uv:=Vector2(-.45 if i<2 else 1.18,-.145 if i%2==0 else .145)
		mesh.surface_set_uv(uv)
		mesh.surface_add_vertex(Vector3(uv.x,uv.y,0.))
	mesh.surface_end()
	return mesh

func advance(clock:float,phase:float,amount:float,fold:float,seats:int,drift:Vector2):
	var ignite:=smoothstep(Grades.FLIP-.12,Grades.FLIP+.04,phase)*(1.-smoothstep(Grades.FLIP+.04,2.15,phase))
	for mat in [metal,aura]:
		mat.set_shader_parameter("clock",clock)
		mat.set_shader_parameter("intensity",amount)
		mat.set_shader_parameter("ignite",ignite)
	var gather:=1.-smoothstep(.63,1.68,phase)
	var group:=seats>2
	for i in COUNT:
		var hero:=i<LEAD
		var outer:=i>=LEAD+GUARD
		var j:=i if hero else (i-LEAD-GUARD if outer else i-LEAD)
		var count:=LEAD if hero else (STREAM if outer else GUARD)
		var step_angle:=TAU*j/count
		var seed:=step_angle*3.+clock*1.6
		var origin:Vector3
		var heading:Vector3
		var span:float
		var light:float
		var start:float
		if hero:
			# Six pairs sweep from bottom to top. With three or four winners
			# reserve the area above the card crests for the main blades.
			var side:=-1. if j%2==0 else 1.
			var u:=float(j/2)/5.
			var arc:=lerpf(-.89,.415,u)+.022*sin(seed)
			var angle:=lerpf(-.08,1.27,u)+.027*sin(seed*.74)
			origin=Vector3(side*340.*cos(arc),306.*sin(arc)-9.,24.*sin(seed))
			span=403.+79.*sin(u*PI)-139.*u
			if seats==2:
				angle=lerpf(-.34,1.16,u)+.023*sin(seed)
				origin=Vector3(side*(476.+65.*sin(PI*u)),-198.+380.*u,19.*sin(seed))
				span=329.-124.*u+15.*sin(PI*u)
			elif group:
				origin=Vector3(side*(251.+u*445.),264.-u*29.,34.*sin(seed))
				angle=.85-.5*u+.026*sin(seed)
				span=166.+34.*sin(PI*u)
			heading=Vector3(side*cos(angle),sin(angle),.09*cos(seed))
			light=1.
			start=.69+.30*u
		else:
			# Two inclined counter-rotating orbits. The far tips bank along
			# the tangent while the nearer swords stand on guard.
			var spin:=(-1. if outer else 1.)*(clock*(.33 if outer else .219)-2.42*gather)
			var a:=step_angle+spin
			var c:=cos(a)
			var s:=sin(a)
			var rx:=794. if outer else (677. if seats==2 else 546.)
			var ry:=308. if outer else 203.
			var shear:=-.082 if outer else .046
			if group:
				rx=845. if outer else 739.
				ry=324. if outer else 285.
				shear*=.4
			var depth:=(194. if outer else -154.)*s-113.
			origin=Vector3(rx*c,ry*s+shear*rx*c+8.*sin(seed),depth)
			var bright:=1.-smoothstep(1.24,1.92,phase)
			light=((.48 if outer else .36)+.42*bright)*smoothstep(.14,.46,absf(c))
			if outer:
				heading=Vector3(s,-.39*c+shear*s,-.24*c)
				span=82.+13.*(1.+s)
			else:
				heading=Vector3(-s,.397*c-shear*s,-.28*c)
				span=104.+17.*(1.-s)
				if group:
					span*=.81
			start=.39+.28*float(j%6)/5.+(.09 if outer else 0.)
		# Launch from depth in staggered streams, brake at the flip and
		# flare out with the impact. Reverse into the seal on reset.
		var open:=smoothstep(start,start+(.88 if hero else .83),phase)*(1.-fold)
		var turn:=(1.-open)*(1.12 if hero else 1.26)
		if hero and j%2==1:
			turn=-turn
		var spring:=sin(open*PI)
		origin=origin.rotated(Vector3.BACK,turn)*open
		origin.z-=440.*(1.-open)
		origin+=Vector3(drift.x,-drift.y,0.)*(24. if hero else -14.)
		origin*=1.+.046*ignite
		heading=heading.rotated(Vector3.BACK,turn+spring*(signf(turn)*.35 if hero else .67))
		heading.z+=spring*.56
		var x:=heading.normalized()
		var y:=Vector3.BACK.cross(x).normalized()
		y=y.rotated(x,.28*sin(seed*.72)+1.26*spring)
		var length:=span*maxf(open,.001)*(1.+.065*ignite)
		var pose:=Transform3D(Basis(x,y,x.cross(y)).scaled(Vector3.ONE*length),origin)
		# Transparent instances are submitted in index order. Draw the
		# primary blades last so the distant rings pass behind them.
		var slot:=(COUNT-LEAD+i) if hero else i-LEAD
		multimesh.set_instance_transform(slot,pose)
		multimesh.set_instance_custom_data(slot,Color(light*open,float(i)/COUNT,spring,1. if hero else 0.))
