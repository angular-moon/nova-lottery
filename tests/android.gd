extends SceneTree

# Run only inside the disposable Android project prepared by nova.js. No
# Android SDK or connected phone is required for this host-side regression.
const Store=preload("res://scripts/event_store.gd")
const Session=preload("res://scripts/event_session.gd")
const Library=preload("res://scripts/music_library.gd")
var app
var root_path:String
var disk:Store

func _initialize():
	run.call_deferred()

func tap(parent:Node,text:String):
	for button in parent.find_children("*","Button",true,false):
		if button.text==text and not button.disabled:
			button.pressed.emit()
			return
	assert(false,"Missing enabled button: "+text)

func run():
	root_path=OS.get_cmdline_user_args()[0].replace("\\","/")
	assert(root_path.get_file().begins_with("test-android-"))
	disk=Store.new(root_path.path_join("events"))
	var docs=load("res://scripts/touch_files.gd").new(root_path)
	var names:Dictionary=docs.paste("晓云\r\n芷晴\n\n阿迪")
	assert(not names.issue and names.people.size()==3 and names.people[0].code=="0001")
	assert(docs.paste("工号\t姓名\n001\t小方\n001\t小严").issue)
	assert(docs.paste("工号\t姓名\n001\t小方\t多余列").issue)
	assert(docs.paste("小方\n002\t小严").issue)
	assert(docs.paste("人员\n".repeat(1024)).people.size()==1024)
	assert(docs.paste("人员\n".repeat(1025)).issue)
	var table:Dictionary=docs.paste("工号\t姓名\t部门\n001\t小方\t研发\n002\t小严\t采购")
	assert(not table.issue and table.people[1].team=="采购")
	# A document provider can supply a numeric URI with no extension.
	var input:=root_path.path_join("166")
	assert(not docs.export_csv(input,{}))
	var roster:Dictionary=docs.read_document(input,"roster",{},null,-1)
	assert(not roster.issue and roster.people.size()==4 and roster.people[0].code=="0012")
	assert(docs.read_document(input,"logo",{},null,-1).issue)
	assert(docs.read_document(root_path.path_join("missing"),"roster",{},null,-1).issue)
	app=load("res://scripts/app.gd").new()
	app.store=disk
	app.quality=load("res://scripts/quality.gd").new(root_path.path_join("quality.cfg"))
	app.music.library=Library.new(root_path.path_join("music"))
	app.docs=docs
	root.add_child(app)
	await process_frame
	assert(app.route=="draft" and app.bar.get_child(1).disabled)
	check_documents()
	tap(app.body,"粘贴名单")
	var input_area:TextEdit=app.fields.find_children("*","TextEdit",true,false)[0]
	input_area.text="小可\n小凡\n小京"
	app.submit.pressed.emit()
	assert(app.people.size()==3 and app.sheet==null)
	app.import_result(roster)
	app.import_result({"issue":"预期的无效导入"})
	assert(app.people==roster.people and not app.bar.get_child(1).disabled)
	tap(app.body,"品牌设置")
	app.fields.find_children("*","LineEdit",true,false)[0].text="测试品牌"
	app.submit.pressed.emit()
	assert(app.brand.name=="测试品牌")
	app.edit_prize(3)
	app.submit.pressed.emit()
	assert(app.prizes[3].batch==1 and app.edited)
	app.edit_prize(4)
	var inputs:Array=app.fields.find_children("*","LineEdit",true,false)
	inputs[0].text="三等奖"
	app.submit.pressed.emit()
	assert(app.sheet and app.prizes.size()==4)
	inputs[0].text="加奖"
	inputs[2].text="0"
	app.submit.pressed.emit()
	assert(not app.sheet and app.prizes.size()==5)
	app.roster_list(app.people)
	app.back()
	tap(app.head,"声音")
	app.fields.find_children("*","CheckBox",true,false)[0].button_pressed=false
	assert(not app.music.settings.enabled)
	app.back()
	app.ask_create()
	assert(app.sheet and disk.list_events().is_empty())
	app.back()
	var live:=Session.new(disk)
	var prize:Dictionary=app.prizes[3].duplicate(true)
	prize.batch=2
	prize.quota=2
	assert(not live.create("测试活动",app.people,[prize],false,app.brand))
	assert(not live.draw())
	var key:String=live.data.key
	var saved:Array=live.data.records.duplicate(true)
	app.history()
	tap(app.body,"载入活动")
	assert(app.route=="summary" and app.session.data.pending and app.session.data.records==saved)
	assert(app.bar.get_child(1).text=="重播原结果")
	app.ask_export()
	assert(app.sheet and app.submit.text=="继续导出")
	app.back()
	if DisplayServer.get_name()!="headless":
		await replay(saved)
	else:
		assert(not app.session.acknowledge())
		app.summary()
	assert(not disk.load_event(key).event.pending)
	app.ask_void(0)
	app.fields.find_children("*","LineEdit",true,false)[0].text="测试作废"
	app.submit.pressed.emit()
	assert(app.session.counts[0]==1 and app.session.can_draw_any())
	assert(not docs.export_csv(root_path.path_join("209"),app.session.data))
	var csv:=FileAccess.get_file_as_string(root_path.path_join("209"))
	assert("测试作废" in csv and "有效" in csv and csv.strip_edges().split("\n").size()==3)
	app.duplicate_draft()
	assert(app.people==roster.people and app.brand.name=="测试品牌")
	if DisplayServer.get_name()!="headless":
		await practice()
	app.history()
	tap(app.body,"删除")
	assert(disk.list_events().size()==1)
	app.submit.pressed.emit()
	assert(disk.list_events().is_empty())
	app.queue_free()
	await process_frame
	print("NOVA_TEST_DONE android")
	quit()

func check_documents():
	# Exercise providers which supply no name, including a file spanning
	# several copy blocks. The imported music must outlive the provider URI.
	var source:=root_path.path_join("178")
	var file:=FileAccess.open(source,FileAccess.WRITE)
	var image:=Image.create_empty(360,180,false,Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	assert(file.store_buffer(image.save_png_to_buffer()))
	file.close()
	var brand:Dictionary=app.brand.duplicate(true)
	assert(not app.docs.read_document(source,"logo",brand,null,-1).issue)
	assert(not brand.logo.is_empty() and app.brand.logo.is_empty())
	assert(app.docs.read_document(source,"track",{},app.music,0).issue)
	file=FileAccess.open(source,FileAccess.WRITE)
	assert(file.store_buffer(FileAccess.get_file_as_bytes(Library.BUNDLED[0])))
	file.close()
	assert(not app.docs.read_document(source,"track",{},app.music,0).issue)
	var saved:String=app.music.settings.tracks[0]
	assert(saved.begins_with(root_path) and saved!=source)
	assert(FileAccess.get_sha256(saved)==FileAccess.get_sha256(source))
	assert(DirAccess.remove_absolute(source)==OK)
	assert(app.music.library.stream_for(0,saved))
	assert(not app.music.save_settings(app.music.defaults()))
	for name in DirAccess.get_files_at(root_path):
		assert(not name.begins_with("nova-"))

func replay(saved:Array):
	tap(app.bar,"重播原结果")
	var show=app.show
	while not show.stage.done() or not show.stage.can_draw():
		await process_frame
	assert(show.stage.session.data.records==saved and show.stage.session.current.size()==2)
	await process_frame
	assert(show.cards.visible and show.cards.get_child_count()==2)
	show.quality.pressed.emit()
	assert(app.quality.smooth and show.feed.scaling_3d_scale<1.0)
	root.size=Vector2i(868,412)
	for i in 8:
		await process_frame
	assert(show.size.x>show.size.y and show.actions.get_rect().end.x<=show.size.x)
	assert(not show.cards.visible and show.winners.visible)
	assert(show.info.get_rect().end.y<=show.actions.position.y)
	assert(show.stage.session.data.records==saved)
	show.zoom()
	assert(not show.actions.visible)
	app.back()
	assert(show.actions.visible)
	show.primary.pressed.emit()
	while app.show:
		await process_frame
	assert(app.route=="summary" and not app.session.data.pending)
	root.size=Vector2i(412,824)
	await process_frame

func practice():
	app.prizes[0].quota=4
	app.prizes[0].batch=4
	app.prizes[0].gift="纪念礼盒"
	tap(app.bar,"进入彩排")
	var show=app.show
	while not show.stage.galaxy.ready_for_show:
		await process_frame
	await process_frame
	assert(show.primary.text=="开始抽奖" and not show.primary.disabled)
	assert(show.feed.scaling_3d_scale<1.0)
	show.quality.pressed.emit()
	assert(is_equal_approx(show.feed.scaling_3d_scale,1.0))
	root.size=Vector2i(412,732)
	for i in 6:
		await process_frame
	show.primary.pressed.emit()
	assert(show.primary.disabled)
	app.back()
	assert(show.stage.idle())
	show.primary.pressed.emit()
	while not show.stage.can_draw():
		await process_frame
	show.primary.pressed.emit()
	while not show.stage.done() or not show.stage.can_draw():
		await process_frame
	for i in 3:
		await process_frame
	assert(show.cards.visible and show.cards.get_child_count()==4)
	assert(show.info.get_rect().end.y<=show.actions.position.y)
	app.back()
	app.submit.pressed.emit()
	while app.show:
		await process_frame
	assert(app.route=="draft" and disk.list_events().size()==1)
