extends "res://scripts/desk_style.gd"

signal closed
const SCENES:=["待场音乐","抽奖音乐","中奖音乐"]
var music
var draft:Dictionary
var brand:Dictionary
var previewing:=-1
var folder:=""

func _ready():
	init_style()
	hide()

func open(identity:Dictionary={}):
	brand=Brand.defaults() if identity.is_empty() else identity
	draft=music.settings.duplicate(true)
	draft.enabled=music.music_on()
	toast.hide()
	show()
	display()

func dismiss():
	stop_preview()
	close_file()
	hide()
	clear(content)
	closed.emit()

func _input(event):
	if not visible or filebox or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ESCAPE: dismiss()
		KEY_F11: screen_mode()
		KEY_M: toggle_mute()
		_: return
	get_viewport().set_input_as_handled()

func display():
	clear(content)
	brand_header(brand,"音乐与音效")
	action("取消静音   M" if music.muted else "全部静音   M",1030,45,210,59,toggle_mute,"gold" if music.muted else "ghost",22)
	action("恢复默认",1260,45,157,59,reset,"text",22)
	action("取消",1437,45,152,59,dismiss)
	action("保存设置",1609,45,220,59,save,"primary",24)

	slab(94,182,1027,783)
	caption("背景音乐",150,221,300,58,32,WHITE,true)
	switch_button("enabled",908,223)
	caption("支持 MP3、Ogg Vorbis 和 WAV，单首上限 64 MB。保存时复制到本机。",151,289,920,45,22,SUB)
	stroke(150,359,916)
	for i in SCENES.size():
		track_row(i,369+151*i)
	var hint:="只保留一首曲目时，所有场景循环播放这一首。"
	if previewing>=0:
		hint="正在试听    /    "+SCENES[previewing]+"    ·    "+music.track_name(previewing,draft.tracks[previewing])
	elif not draft.enabled:
		hint="背景音乐已关闭。仍可试听曲目，舞台音效可单独调节。"
	if music.muted:
		hint="全部声音已静音，按 M 恢复。"+("正在试听"+SCENES[previewing] if previewing>=0 else "")
	caption(hint,151,853,916,58,22,GOLD if music.muted else (MINT if previewing>=0 else SUB))
	caption("本机所有活动共用这些设置。试听会通过现场音响播放。",151,909,916,36,20,DIM)

	slab(1149,182,680,783)
	caption("音量与切换",1205,221,245,58,32,WHITE,true)
	caption("舞台音效",1489,223,120,56,24,WHITE,true)
	switch_button("sfx_enabled",1615,223)
	volume_slider("music_volume","音乐音量",311)
	volume_slider("sfx_volume","音效音量",431)
	stroke(1205,564,568)
	option("auto_switch","自动切换场景音乐","关闭后循环播放首个已设置的曲目",595)
	option("duck","揭晓时降低音乐","为心跳、爆发和翻卡音效留出空间",705)
	option("fade","淡入淡出","切换曲目时平滑过渡",815)

func track_row(index:int,y:int):
	var path:String=draft.tracks[index]
	var active:=previewing==index
	var tint:Color=[Color("97eaff"),Color("dfacff"),GOLD][index]
	slab(151,y+40,65,59,Color(tint,.09),Color(tint,.38),14)
	caption("0%d"%(index+1),151,y+40,65,59,24,tint,true,HORIZONTAL_ALIGNMENT_CENTER)
	caption(SCENES[index],243,y+23,310,44,25,WHITE,true)
	var title:String="未设置"
	if path:
		title=("内置   ·   " if path=="@default" else "")+music.track_name(index,path)
	caption(title,244,y+72,435,44,22,MINT if active else SUB)
	action("停止" if active else "试听",692,y+41,118,57,toggle_preview.bind(index),"primary" if active else "gold",22).disabled=path.is_empty()
	action("更换",825,y+41,118,57,choose_file.bind(index),"ghost",22)
	action("清除" if path else "用内置",950,y+41,116,57,change_track.bind(index,"" if path else "@default"),"text",21)
	stroke(150,y+141,916)

func option(key:String,title:String,tip:String,y:int):
	caption(title,1205,y,385,44,24,WHITE,true)
	caption(tip,1205,y+44,394,39,20,SUB)
	switch_button(key,1615,y+13)

func switch_button(key:String,x:int,y:int):
	var on:bool=draft[key]
	action("已开启" if on else "已关闭",x,y,158,56,func():
		draft[key]=not on
		display(),"gold" if on else "ghost",22)

func volume_slider(key:String,title:String,y:int):
	caption(title,1205,y,340,45,24,WHITE,true)
	var level:=caption("%d%%"%draft[key],1652,y,121,45,24,GOLD,true,HORIZONTAL_ALIGNMENT_RIGHT)
	volume_control(draft[key],1205,y+49,568,func(value):
		draft[key]=int(value)
		level.text="%d%%"%draft[key]
		if key=="music_volume" and previewing>=0:
			music.preview_volume(draft[key]))

func toggle_mute():
	music.toggle_mute()
	display()

func reset():
	stop_preview()
	draft=music.defaults()
	display()

func save():
	stop_preview()
	var issue:String=music.save_settings(draft)
	if issue:
		display()
		notify(issue)
		return
	dismiss()

func stop_preview():
	if previewing>=0:
		music.stop_preview()
		previewing=-1

func toggle_preview(index:int):
	var play:=previewing!=index
	stop_preview()
	if play:
		var issue:String=music.preview(index,draft.tracks[index],draft.music_volume)
		if issue:
			notify(issue)
		else:
			previewing=index
	display()

func change_track(index:int,path:String):
	if previewing==index:
		stop_preview()
	draft.tracks[index]=path
	display()

func choose_file(index:int):
	if filebox:
		return
	toast.hide()
	create_picker()
	filebox.title="选择"+SCENES[index]
	filebox.add_filter("*.mp3,*.ogg,*.wav","音乐文件")
	if not folder:
		folder=OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)
	if folder and DirAccess.dir_exists_absolute(folder):
		filebox.current_dir=folder
	show_picker(selected_file.bind(index),"使用音乐")

func selected_file(path:String,index:int):
	close_file()
	folder=path.get_base_dir()
	var issue:String=music.check_file(path)
	if issue:
		notify(issue)
		return
	change_track(index,path)
