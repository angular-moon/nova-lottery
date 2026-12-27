extends "res://scripts/desk_style.gd"

const Projector=preload("res://scripts/projector.gd")
const Server=preload("res://scripts/phone_server.gd")
const Page=preload("res://scripts/phone_page.gd")
const QR=preload("res://scripts/pair_qr.gd")
var app
var output:Projector
var phone:Server
var screens:=[]
var networks:=[]
var index:=0
var network:=0
var status:Label
signal closed

func _ready():
	init_style()
	hide()

func open():
	output=app.output
	phone=app.phone
	networks=Server.addresses()
	network=0
	screens=output.outputs()
	index=maxi(0,screens.find(output.mode))
	show()
	display()

func dismiss():
	hide()
	clear(content)
	status=null
	closed.emit()

func _input(event):
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		dismiss()

func option(target:int,title:String,caption_:String,y:int):
	var selected:=output.mode==target and (app.stage==null or output.screen!=null)
	var b:=action(title,158,y,236,68,choose.bind(target),"gold" if selected else "ghost",24)
	if not selected and target in [Projector.SINGLE,Projector.CLEAN] and app.stage:
		b.disabled=true
	caption(caption_,422,y-1,459,72,22,SUB)

func display():
	clear(content)
	status=null
	brand_header(output.brand,"投影与遥控")
	action("完成",1626,41,201,66,dismiss,"primary",25)
	slab(94,189,854,763)
	slab(976,189,852,763)
	caption("舞台输出",156,229,320,60,33,WHITE,true)
	action("刷新设备",701,231,183,55,open,"text",22)
	var name_:String="已断开" if app.stage and not output.screen else output.label_for(output.mode)
	caption("当前输出    /    "+name_,157,309,484,42,23,MINT)
	if output.screen:
		action("退出观众全屏" if output.fullscreen() else "观众全屏",653,302,231,56,output.toggle_fullscreen,"gold",22)
	stroke(156,380,728)
	option(Projector.SINGLE,"单屏互动","保留舞台按钮，适合电脑直接操作",405)
	option(Projector.CLEAN,"单屏纯净","隐藏按钮，用手机或键盘控制",489)
	option(Projector.WINDOWED,"独立窗口","拖动观众窗口，双击或按 F11 全屏",573)
	if screens:
		var id:int=screens[index]
		action("投至屏幕 %d"%(id+1),158,657,236,68,choose.bind(id),"gold" if id==output.mode else "ghost",24)
		caption(output.label_for(id),422,657,302,68,23,WHITE)
		if screens.size()>1:
			action("换一块",735,657,144,68,cycle_screen,"ghost",22)
	else:
		var hint:="按 Win + P 选「扩展」" if OS.get_name()=="Windows" else "在显示设置中启用扩展桌面"
		caption("未检测到扩展屏。接入投影后"+hint+"，再刷新设备。",157,661,733,60,21,GOLD)
	var tip:="开场后按 F8 切换纯净画面，按 F2 返回控制台。"
	if app.stage:
		tip="演出中可重新连接投影。切回单屏模式前请先返回控制台。"
	caption(tip,156,736,730,60,22,SUB)
	stroke(156,815,728)
	caption("舞台画质",156,846,115,63,24,WHITE,true)
	var smooth:bool=app.quality.smooth
	action("原画",283,846,116,63,choose_quality.bind(false),"ghost" if smooth else "gold").tooltip_text="使用原始 3D 渲染分辨率"
	action("流畅",412,846,116,63,choose_quality.bind(true),"gold" if smooth else "ghost").tooltip_text="降低 3D 渲染分辨率，保留完整动画"
	caption("低配电脑建议选择「流畅」",554,846,330,63,22,SUB)
	caption("手机遥控",1037,229,310,60,33,WHITE,true)
	caption("仅在可信局域网内使用，手机与电脑需连接同一网络。",1039,309,740,42,22,SUB)
	stroke(1037,380,728)
	if phone.url:
		pairing()
	else:
		start_panel()
	stroke(1037,815,728)
	caption("返回控制台会暂停遥控并保留配对，重新进入舞台后自动恢复。",1038,846,745,63,22,SUB)

func cycle_screen():
	index=(index+1)%screens.size()
	display()

func choose_quality(smooth:bool):
	var issue:String=app.quality.select(smooth)
	display()
	if issue:
		notify(issue)

func choose(target:int):
	if not output.select(target):
		open()
		notify("显示器已变化，请重新选择")
		return
	app.output_changed()
	display()

func start_panel():
	caption("01   选择电脑的局域网地址",1039,410,720,60,25,WHITE,true)
	slab(1037,487,727,77,FIELD,EDGE,13)
	caption("未发现可用的局域网地址" if not networks else networks[network],1060,492,510,67,27,GOLD)
	if networks.size()>1:
		action("切换地址",1560,497,188,58,cycle_ip,"ghost",21)
	caption("02   开启后扫码，或在手机浏览器输入地址和配对码",1039,597,737,60,24,WHITE,true)
	caption("连接采用本地 HTTP 明文传输，请勿将配对码投到大屏。",1039,658,717,44,21,SUB)
	action("开启手机遥控",1038,723,277,65,enable_phone,"primary",24).disabled=networks.is_empty()

func cycle_ip():
	network=(network+1)%networks.size()
	display()

func enable_phone():
	if not networks:
		return
	var error:=phone.start(networks[network],Page.html(),app.remote_state,app.remote_action)
	if error:
		notify(error)
	else:
		display()

func stop_phone():
	phone.stop()
	display()

func pairing():
	var image:=TextureRect.new()
	image.texture=QR.make(phone.url+"#"+phone.code)
	image.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	place(image,1038,418,296,296)
	status=caption("",1377,410,394,46,24,MINT,true)
	caption("手机浏览器地址",1377,483,389,43,21,SUB)
	caption(phone.url,1377,525,401,48,22,WHITE,true)
	caption("手动配对码",1377,600,389,40,21,SUB)
	caption(phone.code,1377,643,388,55,34,GOLD,true)
	caption("扫码连接   ·   请勿分享此码",1039,734,397,56,21,SUB)
	action("关闭遥控",1519,727,242,60,stop_phone,"ghost",22)

func _process(_dt):
	if visible and status:
		status.text="手机已连接" if phone.connected_recently() else "等待手机扫码"
