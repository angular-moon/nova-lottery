extends MultiMeshInstance3D

var mat := ShaderMaterial.new()

func _ready():
	var gem := ImmediateMesh.new()
	gem.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts := [Vector3(.44,0,0),Vector3(0,.24,0),Vector3(-.4,0,0),Vector3(0,-.57,0)]
	for tip in [Vector3(.18,.02,1.36),Vector3(.0,-.13,-.62)]:
		for i in 4:
			var b:Vector3 = verts[i]
			var c:Vector3 = verts[(i+1)%4]
			var n:Vector3 = (b-tip).cross(c-tip).normalized()
			var tri := [tip,b,c]
			for j in 3:
				gem.surface_set_normal(n)
				gem.surface_set_uv([Vector2(1,0),Vector2(0,1),Vector2.ZERO][j])
				gem.surface_add_vertex(tri[j])
	gem.surface_end()
	var particles := MultiMesh.new()
	particles.transform_format = MultiMesh.TRANSFORM_3D
	particles.mesh = gem
	particles.instance_count = 395
	particles.custom_aabb = AABB(Vector3.ONE*-35.,Vector3.ONE*70.)
	for i in particles.instance_count:
		particles.set_instance_transform(i,Transform3D.IDENTITY)
	multimesh = particles
	mat.shader = preload("res://shaders/crystals.gdshader")
	mat.render_priority = 2
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false

func advance(phase:float,age:float,fade:float):
	visible = phase>0. and age<2.72 and fade>0.
	if visible:
		mat.set_shader_parameter("fade",fade)
		mat.set_shader_parameter("age",age)
		mat.set_shader_parameter("phase",phase)
