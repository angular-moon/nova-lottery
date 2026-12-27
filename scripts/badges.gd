extends Node2D

const CELL = Vector2(128,164)
const MAX_COLUMNS := 32
const PALETTE = ["45baff","926dff","57e2da","ffab48","f773b7","647eff","f88657","94e369"]
var people: Array
var font: Font
var library
var disc := PackedVector2Array()
var crops: Array[PackedVector2Array] = []

static func grid_for(count:int) -> Vector2i:
	var columns:=clampi(count,1,MAX_COLUMNS)
	return Vector2i(columns,maxi(1,ceili(float(count)/columns)))

func _ready():
	for j in 48:
		disc.append(Vector2(64,65)+Vector2.from_angle(TAU*j/48.)*46.)
	for actor in range(library.first,library.first+library.count):
		var area:Rect2 = library.face(actor)
		var uv := PackedVector2Array()
		for j in 48:
			uv.append(area.get_center()+Vector2.from_angle(TAU*j/48.)*area.size*.5)
		crops.append(uv)

func _draw():
	var columns:=grid_for(people.size()).x
	for i in people.size():
		draw_set_transform(Vector2(i%columns,i/columns)*CELL)
		var actor:int=people[i].actor
		var accent := Color(PALETTE[actor%8])
		if library.fanren:
			accent=Color(["ffc96f","b9dfda","d7b5ff","a2e8eb"][(actor-library.first)%4])
		draw_rect(Rect2(Vector2.ZERO,CELL),Color("0a1b24" if library.fanren else "09122b"))
		draw_circle(Vector2(64,65),48,accent*Color(.23,.23,.3))
		draw_colored_polygon(disc,Color.WHITE,crops[actor-library.first],library.texture(actor))
		draw_arc(Vector2(64,65),48,0,TAU,64,Color(accent,.77),1.6,true)
		draw_rect(Rect2(52,5,24,2),accent)
		var size:=mini(21,119/maxi(1,people[i].title.length()))
		draw_string(font,Vector2(0,137),people[i].title,HORIZONTAL_ALIGNMENT_CENTER,128,size,Color.WHITE)
		draw_string(font,Vector2(0,155),"N° "+people[i].code,HORIZONTAL_ALIGNMENT_CENTER,122,12,Color("9eace6"))
