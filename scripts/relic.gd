extends Node3D

const Grades = preload("res://scripts/grades.gd")
const METALS = Grades.METALS
const BASES = Grades.BASES
var actor := -1
const ENGRAVING := preload("res://shaders/foil.gdshader")
const FIGURE := preload("res://shaders/portrait.gdshader")
const ENAMEL := preload("res://shaders/gilding.gdshader")
var surfaces: Array[ShaderMaterial] = []
var caption := SubViewport.new()
var letters := Node2D.new()
var title := ""
var subtitle := ""
var tier := -1
var font: Font
var brush: Font
const Portraits=preload("res://scripts/portraits.gd")
var lean := Vector2.ZERO
var lift := 0.
var face_up := false

func layer(shader: Shader, depth: float, order: int) -> ShaderMaterial:
	var sheet := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.76,3.8)
	sheet.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = order
	sheet.material_override = mat
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.position.z = depth
	add_child(sheet)
	surfaces.append(mat)
	return mat

func setup(font_: Font, library: Portraits):
	font = font_
	caption.disable_3d = true
	caption.transparent_bg = true
	caption.size = Vector2i(900,326)
	caption.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(caption)
	caption.add_child(letters)
	letters.draw.connect(inscribe)
	if library.fanren:
		brush=library.calligraphy
		# Reserve a separate strip of the same atlas for the vertical character seal.
		caption.size.x=roundi(caption.size.x*1.2)
		layer(preload("res://shaders/fanren_frame.gdshader"),0.,4).set_shader_parameter("panel",load("res://art/fanren_jade.png"))
		layer(preload("res://shaders/fanren_portrait.gdshader"),.032,5)
		layer(preload("res://shaders/fanren_caption.gdshader"),.023,6)
	else:
		layer(ENGRAVING,0.,4)
		layer(FIGURE,.032,5)
		layer(ENAMEL,.023,6)
	surfaces[1].set_shader_parameter("heroes",library.sheets[0])
	surfaces[2].set_shader_parameter("caption",caption.get_texture())
	visible = false

func variant_art(library, number:int, role:int):
	actor = role
	var uv:Rect2 = library.bounds(role)
	surfaces[1].set_shader_parameter("heroes",library.texture(role))
	surfaces[1].set_shader_parameter("cell_rect",Vector4(uv.position.x,uv.position.y,uv.size.x,uv.size.y))
	if library.fanren:
		surfaces[1].set_shader_parameter("character",role-library.first)
	for mat in surfaces:
		mat.set_shader_parameter("serial",float(number))

func inscribe():
	if tier<0:
		return
	var fg := Color(METALS[tier]).lightened(.27)
	if brush:
		if subtitle.is_empty():
			letters.draw_string(brush,Vector2(0,217),title,HORIZONTAL_ALIGNMENT_CENTER,900,183,Color("fff0ce"))
			return
		var name_:String=Portraits.NAMES[actor-Portraits.TOTAL]
		var top:=163.-name_.length()*43.
		var seal:=PackedVector2Array([Vector2(917,top),Vector2(990,top-19),Vector2(1063,top),Vector2(1063,326-top),Vector2(990,345-top),Vector2(917,326-top),Vector2(917,top)])
		letters.draw_colored_polygon(seal,Color("0b2029f2"))
		letters.draw_polyline(seal,fg,5.,true)
		for i in name_.length():
			letters.draw_string(brush,Vector2(917,top+70.+i*86.),name_[i],HORIZONTAL_ALIGNMENT_CENTER,146,82,Color("ffedc3"))
	var size := mini(147,860/maxi(1,title.length()))
	letters.draw_string(font,Vector2(0,178),title,HORIZONTAL_ALIGNMENT_CENTER,900,size,Color("fff7e2"))
	letters.draw_string(font,Vector2(0,281),subtitle,HORIZONTAL_ALIGNMENT_CENTER,900,mini(53,870/maxi(1,subtitle.length())),fg)

func engrave(rank:int, name_:String, subtitle_:String):
	tier = rank
	title = name_
	subtitle = subtitle_
	lean = Vector2.ZERO
	lift = 0.
	for mat in surfaces:
		mat.set_shader_parameter("tier",float(tier))
		mat.set_shader_parameter("metal",Color(METALS[tier]).srgb_to_linear())
		mat.set_shader_parameter("base",Color(BASES[tier]).srgb_to_linear())
	letters.queue_redraw()
	caption.render_target_update_mode = SubViewport.UPDATE_ONCE

func update_surface(t:float, front:bool, alpha:float=1.):
	face_up = front
	for mat in surfaces:
		mat.set_shader_parameter("tilt",lean)
		mat.set_shader_parameter("clock",t)
		mat.set_shader_parameter("opacity",alpha)
		mat.set_shader_parameter("revealed",front)
	surfaces[0].set_shader_parameter("shine",lift)

func hover(dt:float, t:float, cursor:Vector2, inside:bool):
	# A restrained idle float gives way to two-axis, spring-like tracking.
	var idle := Vector2(sin(t*1.04+tier)*.105,cos(t*1.43+tier)*.092)
	var target := cursor.clamp(Vector2(-1,-1),Vector2.ONE) if inside else idle
	lean = lean.lerp(target,1.-exp(-dt*10.))
	lift = lerpf(lift,1. if inside else 0.,1.-exp(-dt*9.))
	rotation = Vector3(-lean.y*.25,lean.x*.395,-lean.x*.049)
	update_surface(t,true)
