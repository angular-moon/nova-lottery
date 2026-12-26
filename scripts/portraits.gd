extends RefCounted

const SERIES := ["星舰领航","星域骑士","天穹神话"]
const FILES := ["navigators","knights","myths"]
# Saved actor indices 0–47 always refer to the original NOVA sheets.
const TOTAL := 48
const NOVA := "nova"
const FANREN := "fanren"
const THEME_NAMES := {NOVA:"NOVA 原版", FANREN:"凡人修仙传"}
const NAMES := ["韩立","南宫婉","紫灵","银月"]
const FILE_NAMES := ["hanli","nangongwan","ziling","yinyue"]
const SOURCE := Vector2(1672,941)
# Sample the original bust and a separate square face from each model sheet.
# In particular, Yinyue's eye reference is above her ears, not part of the bust.
const BUSTS := [Rect2(24,0,502,627.5),Rect2(60,0,506,632.5),Rect2(27,0,498,622.5),Rect2(16,255,424,530)]
const FACES := [Rect2(163,104,222,222),Rect2(178,133,302,302),Rect2(199,156,184,184),Rect2(103,369,263,263)]
var fanren := false
var calligraphy:SystemFont
var first:int:
	get: return TOTAL if fanren else 0
var count:int:
	get: return NAMES.size() if fanren else TOTAL

func _init(role_theme:=NOVA):
	fanren=role_theme==FANREN
	if fanren:
		calligraphy=SystemFont.new()
		calligraphy.font_names=PackedStringArray(["KaiTi","Kaiti SC","STKaiti","FangSong","Noto Serif CJK SC","Microsoft YaHei"])
		calligraphy.font_weight=700

func texture(actor:int) -> Texture2D:
	return sheets[actor-TOTAL if fanren else actor/4]

static func _normalized(rect:Rect2) -> Rect2:
	return Rect2(rect.position/SOURCE, rect.size/SOURCE)

static func matches(actor:int,role_theme:String) -> bool:
	if role_theme==FANREN:
		return actor>=TOTAL and actor<TOTAL+NAMES.size()
	return role_theme==NOVA and actor>=0 and actor<TOTAL

# Convert a draft only. Keep explicit assignments when switching back or copying
# a saved event. Do not change the order in which people enter the lottery.
static func for_theme(people:Array,role_theme:String) -> Array:
	var result:=[]
	for person in people:
		var p:Dictionary=person.duplicate()
		if not matches(p.actor,role_theme):
			var previous:int=p.actor
			p.actor=p.other_actor if p.has("other_actor") else choose(p.code,p.sex,role_theme)
			p.other_actor=previous
		result.append(p)
	return result

# Cell bounds in the source sheet and face centres inside individual cells.
const DIVIDERS := {2: .487}
const CENTRES := [
	[Vector2(.568,.321),Vector2(.625,.335),Vector2(.555,.349),Vector2(.504,.378)],
	[Vector2(.505,.31),Vector2(.546,.316),Vector2(.575,.319),Vector2(.495,.313)],
	[Vector2(.591,.35),Vector2(.476,.32),Vector2(.57,.357),Vector2(.471,.341)],
	[Vector2(.55,.46),Vector2(.53,.48),Vector2(.54,.46),Vector2(.55,.48)],
	[Vector2(.52,.25),Vector2(.46,.19),Vector2(.50,.24),Vector2(.54,.20)],
	[Vector2(.55,.31),Vector2(.47,.27),Vector2(.57,.33),Vector2(.50,.28)],
	[Vector2(.54,.40),Vector2(.52,.43),Vector2(.52,.32),Vector2(.53,.38)],
	[Vector2(.64,.27),Vector2(.54,.24),Vector2(.51,.23),Vector2(.49,.23)],
	[Vector2(.54,.36),Vector2(.51,.33),Vector2(.58,.35),Vector2(.56,.32)],
	[Vector2(.53,.40),Vector2(.54,.43),Vector2(.44,.38),Vector2(.55,.40)],
	[Vector2(.58,.25),Vector2(.56,.21),Vector2(.57,.30),Vector2(.50,.22)],
	[Vector2(.55,.36),Vector2(.60,.31),Vector2(.59,.35),Vector2(.54,.34)]
]
var sheets: Array[Texture2D] = []
var _loading:=""

static func portrait_path(actor:int) -> String:
	if actor>=TOTAL:
		return "res://art/fanren_%s.png"%FILE_NAMES[actor-TOTAL]
	return _path(actor/4)

static func _path(i:int) -> String:
	var suffix := "" if i<3 else "_%d"%(1+i/3)
	return "res://art/%s%s.png"%[FILES[i%3],suffix]

# Warm one sheet at a time while the operator is at the desk. Keep the same
# index order even if the stage is opened halfway through a request.
func warm_up():
	if fanren:
		return
	if _loading:
		if ResourceLoader.load_threaded_get_status(_loading)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		finish_request()
	if sheets.size()<TOTAL/4:
		var path:=_path(sheets.size())
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path)==OK:
			_loading=path

func finish_request():
	if _loading:
		var sheet:=ResourceLoader.load_threaded_get(_loading) as Texture2D
		_loading=""
		if sheet:
			sheets.append(sheet)

func load_art():
	finish_request()
	if fanren:
		for i in range(sheets.size(),FILE_NAMES.size()):
			sheets.append(load(portrait_path(TOTAL+i)))
		return
	for i in range(sheets.size(),TOTAL/4):
		var path:=_path(i)
		if ResourceLoader.exists(path):
			sheets.append(load(path))
		else:
			var img := Image.load_from_file(path)
			img.generate_mipmaps()
			sheets.append(ImageTexture.create_from_image(img))

static func bounds(actor:int) -> Rect2:
	if actor>=TOTAL:
		return _normalized(BUSTS[actor-TOTAL])
	var split:float = DIVIDERS.get(actor/4,.5)
	var x0 := 0. if actor%2==0 else split
	var x1 := split if actor%2==0 else 1.
	return Rect2(x0,(actor%4)/2*.5,x1-x0,.5)

static func face(actor:int) -> Rect2:
	if actor>=TOTAL:
		return _normalized(FACES[actor-TOTAL])
	var rect := bounds(actor)
	var centre := Vector2(.5,.335)
	if actor/4<CENTRES.size():
		centre = CENTRES[actor/4][actor%4]
	var half := Vector2(.353,.2824)
	centre = centre.clamp(half+.013*Vector2.ONE,Vector2.ONE*.987-half)
	return Rect2(rect.position+rect.size*(centre-half),rect.size*half*2.)

static func gender(actor:int) -> String:
	if actor>=TOTAL:
		return "男" if actor==TOTAL else "女"
	var masculine := (actor%2==0) == ((actor/4)%3==0)
	return "男" if masculine else "女"

static func choose(code:String, sex:String, role_theme:=NOVA) -> int:
	var options := []
	var actors:=range(TOTAL,TOTAL+NAMES.size()) if role_theme==FANREN else range(TOTAL)
	for actor in actors:
		if sex.is_empty() or gender(actor)==sex:
			options.append(actor)
	var key:=code.hash()
	return options[absi(key^(key>>5)^(key>>11))%options.size()]
