extends RefCounted

# Local coordinates follow the fully extended right wing, in 1080p units.
# The wrist is where the leading edge changes direction. Long primaries fan
# out from it, while the shorter secondaries run along the forearm.
const TIPS := [
	# SP upper, middle and trailing flight
	[Vector2(510,438),Vector2(601,402),Vector2(684,380),Vector2(647,324),Vector2(698,308),Vector2(632,261),Vector2(607,231),Vector2(545,196),Vector2(496,169),Vector2(448,119),Vector2(402,83),Vector2(338,36),Vector2(265,5),Vector2(192,-35)],
	[Vector2(810,197),Vector2(869,134),Vector2(816,91),Vector2(851,49),Vector2(793,7),Vector2(795,-32),Vector2(723,-61),Vector2(681,-99),Vector2(617,-111),Vector2(562,-148),Vector2(487,-161),Vector2(421,-175),Vector2(353,-159),Vector2(297,-144),Vector2(229,-113)],
	[Vector2(706,-221),Vector2(738,-282),Vector2(639,-298),Vector2(675,-344),Vector2(564,-335),Vector2(562,-403),Vector2(488,-373),Vector2(440,-428),Vector2(383,-382),Vector2(318,-416),Vector2(291,-367),Vector2(249,-309),Vector2(194,-248)],
	# UR ivory flight
	[Vector2(671,403),Vector2(770,346),Vector2(766,288),Vector2(834,243),Vector2(782,178),Vector2(804,123),Vector2(723,81),Vector2(724,26),Vector2(648,-10),Vector2(621,-65),Vector2(548,-89),Vector2(511,-149),Vector2(451,-150),Vector2(399,-201),Vector2(331,-199),Vector2(285,-222),Vector2(228,-177),Vector2(171,-155)]
]
const WRIST := [Vector2(324,221), Vector2(388,36), Vector2(326,-112), Vector2(362,182)]
const SHOULDER := [Vector2(89,8),Vector2(92,-16),Vector2(90,-39),Vector2(86,-25)]
const CROWN := [Vector2(38,22),Vector2(16,45),Vector2(12,19),Vector2(16,59)]
const DEPTH := [54.,73.,-18.,62.]
var rng := RandomNumberGenerator.new()
var style: int
var mesh: ImmediateMesh

func bone(t:float) -> Vector2:
	return SHOULDER[style].lerp(WRIST[style],t)+CROWN[style]*sin(t*PI)

func build(number:int) -> ImmediateMesh:
	style=number
	rng.seed=38101+number*61
	mesh=ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var tips:Array=TIPS[style]
	var count:int=tips.size()
	# Draw overlapping vanes from the trailing edge towards the leading edge.
	for row in 4:
		var n:int=[count,count+2,count+5,count+6][row]
		for j in range(n-1,-1,-1):
			var u:=float(j)/(n-1)
			var index:=u*(count-1)
			var tip:Vector2=tips[int(index)].lerp(tips[mini(int(index)+1,count-1)],fposmod(index,1.))
			var joint:=1.-smoothstep(.09,1.07,u)
			var root:=bone(joint)
			var span:float=(1. if style==3 else .84)*[94.,77.,58.,41.][row]
			var bend:float=DEPTH[style]*(1.-u*1.35)
			if row>0:
				var reach:float=[1.,.525,.322,.17][row]+rng.randf_range(-.038,.038)
				tip=root.lerp(tip,reach)
				root=bone(joint*[1.,.87,.85,.83][row])
				bend*=reach*.65
				tip+=CROWN[style]*[0.,.24,.46,.62][row]
				tip+=Vector2(rng.randf_range(-12.,12.),rng.randf_range(-12.,12.))
			span*=rng.randf_range(.89,1.09)*(1.-.25*u)
			feather(root,tip,span,bend+rng.randf_range(-11.,11.),u,row)
	# Small shoulder plumes follow the arc of the forearm.
	for i in 18:
		var u:=i/17.
		var root:=bone(u*.84)
		var end:Vector2=bone(.19+u*.81)+CROWN[style]*.65
		end+=Vector2(rng.randf_range(8.,34.),rng.randf_range(-10.,12.))
		feather(root,end,rng.randf_range(24.,37.),-7.,1.-u,4)
	mesh.surface_end()
	return mesh

func feather(root:Vector2,tip:Vector2,width:float,bend:float,order:float,row:int):
	var seed:=rng.randf()
	var shape:=Color(order,row*.25,seed,1.)
	var chord:=tip-root
	var cross_axis:=Vector2(-chord.y,chord.x).normalized()
	var arc:=rng.randf_range(-.15,.15)
	var twist:=rng.randf_range(-.41,.41)
	var steps:int=[24,16,12,9,7][row]
	# Each vane is cambered around a raised quill. The tapered outline and
	# individual barb breaks are cut out in the fragment stage.
	mesh.surface_set_color(shape)
	mesh.surface_set_uv2(root)
	for i in steps:
		for half in 2:
			for corner in [0,1,2,2,1,3]:
				var t:float=(i+corner/2)/float(steps)
				var v:float=half+corner%2-1.
				var bend_at:=bend*t*(1.-t)*(1.+arc*(t-.5))
				var centre:=root+chord*t-cross_axis*bend_at*3.2
				var tangent:=(chord-cross_axis*(bend*3.2*(1.-2.*t))).normalized()
				var vane:=Vector2(-tangent.y,tangent.x)
				var distance:=v*width*(.53-.108*v)
				var point:=centre+vane*distance
				var z:=float(row)*10.+(1.-order)*17.+sin(t*PI)*(9.+10.*seed)
				z+=distance*(twist*(2.*t-1.)-.22*v)
				mesh.surface_set_uv(Vector2(t,.5+.5*v))
				mesh.surface_add_vertex(Vector3(point.x,point.y,z))
