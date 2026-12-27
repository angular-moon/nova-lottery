extends RefCounted

# Never reorder these entries. Roster numbers 49 and up are stable across releases.
# Each line holds a display name, gender, reference filename, bust and face rectangle.
# Coordinates are in the unmodified source sheet. Standalone textures keep their full resolution.
const CELL:=Vector2i(576,720)
# Standalone portraits keyed by roster index. The other slots use page atlases.
const STANDALONE:={
	0:["hanli",Vector2(1672,941)],1:["nangongwan",Vector2(1672,941)],
	2:["ziling_ref",Vector2(800,1163)],3:["yinyue",Vector2(1672,941)],
	18:["zhongshenshi",Vector2(1122,1402)],
	24:["mupeiling_green_ref",Vector2(513,605)],
	58:["mupeiling_red",Vector2(1122,1402)],
}
const ROLES:=[
	["韩立","男","韩立新装.png",Rect2(24,0,502,627.5),Rect2(163,104,222,222)], # 49
	["南宫婉","女","南宫婉新装.png",Rect2(60,0,506,632.5),Rect2(178,133,302,302)], # 50
	["紫灵","女","fanren_ziling_ref.png",Rect2(0,0,800,1163),Rect2(130,306,536,536)], # 51
	["银月","女","银月人形态_横版三视图_异瞳设定.png",Rect2(16,255,424,530),Rect2(103,369,263,263)], # 52
	["温天仁","男","温天仁.png",Rect2(71,0,528,660),Rect2(231,183,209,209)], # 53
	["燕如嫣","女","燕如嫣1.png",Rect2(78,5,456,570),Rect2(199,116,205,205)], # 54
	["玄骨","男","玄骨中式造型.png",Rect2(53,2,432,540),Rect2(189,122,179,179)], # 55
	["元瑶","女","元瑶黑.png",Rect2(55,0,544,680),Rect2(238,208,205,205)], # 56
	["辛如音","女","辛如音1.png",Rect2(99,2,396,495),Rect2(220,144,159,159)], # 57
	["吕洛","男","吕洛.png",Rect2(57,0,504,630),Rect2(206,169,209,209)], # 58
	["凌玉灵","女","灵玉凌2.png",Rect2(0,0,456,570),Rect2(108,133,248,248)], # 59
	["程天坤","男","程天坤.png",Rect2(62,0,508,635),Rect2(216,145,212,212)], # 60
	["凤冰","女","凤冰.png",Rect2(2,9,568,710),Rect2(143,217,277,277)], # 61
	["魏无牙","男","魏无牙.png",Rect2(57,0,552,690),Rect2(210,112,237,237)], # 62
	["钟卫娘","女","钟卫娘.png",Rect2(25,0,540,675),Rect2(175,208,236,236)], # 63
	["火龙童子","男","火龙童子.png",Rect2(69,5,520,650),Rect2(218,129,221,221)], # 64
	["云露老魔","男","合欢老魔.png",Rect2(138,0,388,485),Rect2(247,105,173,173)], # 65
	["梅凝","女","梅凝1.png",Rect2(87,0,444,555),Rect2(218,126,184,184)], # 66
	["仲神师","男","fanren_zhongshenshi.png",Rect2(0,0,1122,1402),Rect2(329,435,505,505)], # 67
	["宋玉","女","冰霜华裳四视图角色设定稿.png",Rect2(0,5,552,690),Rect2(140,200,271,271)], # 68
	["慕兰圣女","女","圣女1.png",Rect2(37,0,548,685),Rect2(174,137,269,269)], # 69
	["风希","男","贵人鸟风息.png",Rect2(23,0,548,685),Rect2(178,223,239,239)], # 70
	["温夫人","女","温夫人.png",Rect2(126,0,416,520),Rect2(238,130,191,191)], # 71
	["王蝉","男","王婵.jpg",Rect2(507,105,348,435),Rect2(613,207,134,134)], # 72
	["慕沛灵·绿衣","女","fanren_mupeiling_green_ref.png",Rect2(0,0,513,605),Rect2(110,137,260,260)], # 73
	["钟吾","男","肿吴.png",Rect2(122,0,388,485),Rect2(234,68,164,164)], # 74
	["陈巧倩","女","青绿汉服女子角色设定图.png",Rect2(30,0,524,655),Rect2(175,150,239,239)], # 75
	["青易","男","青易.png",Rect2(30,5,424,530),Rect2(156,131,175,175)], # 76
	["范夫人","女","范夫人f.png",Rect2(21,0,552,690),Rect2(161,171,220,220)], # 77
	["天恨","男","天恨.png",Rect2(149,0,364,455),Rect2(266,70,128,128)], # 78
	["陆夫人","女","陆夫人.png",Rect2(29,0,560,700),Rect2(228,181,225,225)], # 79
	["龙晗","男","轮椅角色多视图设定稿.png",Rect2(45,82,372,465),Rect2(157,155,145,145)], # 80
	["白凝","女","凝.png",Rect2(115,0,456,570),Rect2(243,123,198,198)], # 81
	["柳眉","女","柳眉新装.png",Rect2(97,0,540,675),Rect2(290,188,207,207)], # 82
	["玉儿","女","玉儿.png",Rect2(30,9,560,700),Rect2(183,160,269,269)], # 83
	["南宫阙","女","南宫阙.png",Rect2(7,0,564,705),Rect2(131,251,266,266)], # 84
	["玄骨·蓝袍","男","蓝袍长发角色设定图.png",Rect2(7,9,520,650),Rect2(171,181,205,205)], # 85
	["双剑侍女","女","双剑侍女.png",Rect2(51,0,556,695),Rect2(200,207,253,253)], # 86
	["温天仁·战损","男","温天仁战损版.png",Rect2(76,2,552,690),Rect2(232,103,248,248)], # 87
	["赤焰师姐","女","赤焰幽冥女剑士角色设定图.png",Rect2(7,0,560,700),Rect2(166,138,244,244)], # 88
	["南宫婉·金丹","女","南宫婉金丹装.png",Rect2(30,0,564,705),Rect2(192,181,237,237)], # 89
	["紫灵·白衣","女","紫灵白.png",Rect2(64,0,540,675),Rect2(207,200,253,253)], # 90
	["银月·白衣","女","银月_白衣金饰赤足_横版三视图.png",Rect2(0,0,480,600),Rect2(182,150,221,221)], # 91
	["元瑶·蓝衣","女","东方古风女角色四视图设定稿.png",Rect2(83,0,472,590),Rect2(220,178,195,195)], # 92
	["李缨宁","女","大侄女古风.png",Rect2(1212,50,376,470),Rect2(1329,129,144,144)], # 93
	["梅凝·双髻","女","梅凝2.png",Rect2(87,0,468,585),Rect2(230,152,179,179)], # 94
	["金饰舞姬","女","华裳金饰舞姬角色转身图.png",Rect2(0,0,560,700),Rect2(164,211,241,241)], # 95
	["柳眉·青衣","女","金饰青绿华服角色设定集.png",Rect2(12,5,440,550),Rect2(151,210,214,214)], # 96
	["毕神师","男","穆兰元后.png",Rect2(78,18,556,695),Rect2(241,126,230,230)], # 97
	["覃温","男","穆兰元婴.png",Rect2(101,7,404,505),Rect2(220,102,173,173)], # 98
	["房坤","男","元后2.png",Rect2(97,0,560,700),Rect2(286,317,181,181)], # 99
	["祝神师","男","元后3.png",Rect2(120,0,412,515),Rect2(230,67,189,189)], # 100
	["合欢老魔","男","元婴后期1.png",Rect2(51,0,560,700),Rect2(194,195,274,274)], # 101
	["怜门主","男","元婴中1.png",Rect2(37,0,556,695),Rect2(185,183,260,260)], # 102
	["天煞真君","男","元婴中2.png",Rect2(69,0,488,610),Rect2(207,110,212,212)], # 103
	["碎魂真人","男","元婴中3.png",Rect2(48,0,564,705),Rect2(225,189,216,216)], # 104
	["东门图","男","元婴中4.png",Rect2(21,0,564,705),Rect2(204,247,218,218)], # 105
	["杜宗主","男","元婴中5.png",Rect2(90,0,444,555),Rect2(238,195,150,150)], # 106
	["慕沛灵·红衣","女","fanren_mupeiling_red.png",Rect2(0,0,1122,1402),Rect2(231,357,538,538)], # 107
]

static func names() -> Array[String]:
	var result:Array[String]=[]
	for entry in ROLES:
		result.append(entry[0])
	return result

static func path(index:int) -> String:
	if STANDALONE.has(index):
		return "res://art/fanren_%s.png"%STANDALONE[index][0]
	return "res://art/fanren_cast_%02d.png"%(index/4+1)

static func origin(index:int) -> Vector2i:
	return Vector2i(index%2,(index/2)%2)*CELL+Vector2i(4,4)

static func region(index:int,face:bool) -> Rect2:
	var bust:Rect2=ROLES[index][3]
	var rect:Rect2=ROLES[index][4] if face else bust
	var size:=Vector2(CELL)*2.
	if STANDALONE.has(index):
		size=STANDALONE[index][1]
	else:
		rect.position+=Vector2(origin(index))-bust.position
	return Rect2(rect.position/size,rect.size/size)
