extends Node3D

const SECTIONS := 11
const LANES := 6
const GAP := 4.85
var tiles: Array[MeshInstance3D] = []
var roster: Array = []
var trails := ShaderMaterial.new()

# z distance along the route maps directly to world coordinates. Only recycle
# a section behind the lens, when all its cards are outside the frustum.
func path(d: float) -> Vector3:
	return Vector3(1.08*sin(.125*d),.66*sin(.17*d),0.)

func setup(mat: ShaderMaterial):
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.24,1.536)*1.72
	for i in SECTIONS*LANES:
		var card := MeshInstance3D.new()
		card.mesh = mesh
		card.material_override = mat
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(card)
		tiles.append(card)
	var stream := MultiMeshInstance3D.new()
	var swarm := MultiMesh.new()
	swarm.transform_format = MultiMesh.TRANSFORM_3D
	swarm.mesh = QuadMesh.new()
	swarm.instance_count = 1550
	swarm.custom_aabb = AABB(Vector3.ONE*-70., Vector3.ONE*140.)
	for i in swarm.instance_count:
		swarm.set_instance_transform(i,Transform3D.IDENTITY)
	trails.shader = preload("res://shaders/warp.gdshader")
	trails.render_priority = 2
	stream.multimesh = swarm
	stream.material_override = trails
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stream)
	visible = false

func set_roster(ids: Array):
	roster = ids

func advance(travel: float, drive: float, collapse: float, beat: float):
	visible = drive>.001 and not roster.is_empty()
	if not visible:
		return
	var base := floori(travel/GAP)
	trails.set_shader_parameter("travel",travel)
	trails.set_shader_parameter("drive",drive)
	for section in SECTIONS:
		var row := base + section
		for i in LANES:
			var index := row*LANES+i
			var card := tiles[(row%SECTIONS)*LANES+i]
			var distance := row*GAP + .66*i
			var depth := distance-travel
			var a := TAU*i/LANES+row*.39+beat*.12
			var f := smoothstep(.6,2.1,depth)*(1.-smoothstep(24.,44.,depth))*drive
			var radius := (3.5+.45*sin(index*12.63))*(1.-.65*collapse)
			var delta := Vector3(cos(a)*1.17,sin(a)*.85,0.)*radius
			card.position = path(distance)+delta+Vector3(0,0,21.-distance)
			card.rotation = Vector3(.44*sin(a),-.49*cos(a),.21*sin(a+row))
			card.scale = Vector3.ONE*(.91+.16*cos(index*2.4))
			var id: int = roster[posmod(index,roster.size())]
			if roster.size()<tiles.size():
				var seat := index*roster.size()/tiles.size()
				if seat==(index+1)*roster.size()/tiles.size():
					card.visible=false
					continue
				id = roster[seat%roster.size()]
			card.visible = f>.005
			card.set_instance_shader_parameter("badge_data",Vector4(id,(id%19)/18.,1.1-.63*smoothstep(6.,29.,depth),f))
