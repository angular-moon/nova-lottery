extends SceneTree

# Run only inside the disposable Android project prepared by nova.js. No
# Android SDK or connected phone is required for this host-side regression.
const Store=preload("res://scripts/event_store.gd")
const Session=preload("res://scripts/event_session.gd")
const Library=preload("res://scripts/music_library.gd")
const Rosters=preload("res://scripts/roster_library.gd")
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
	assert(docs.read_document(root_path.path_join("missing"),"library_import",{},null,-1).issue)
	app=load("res://scripts/app.gd").new()
	app.store=disk
	app.quality=load("res://scripts/quality.gd").new(root_path.path_join("quality.cfg"))
	app.music.library=Library.new(root_path.path_join("music"))
	app.docs=docs
	root.add_child(app)
	await process_frame
	assert(app.route=="draft" and app.bar.get_child(1).disabled)
	check_insets()
	await load(get_script().resource_path.get_base_dir().path_join("android_notices.gd")).new().run(app)
	await load(get_script().resource_path.get_base_dir().path_join("android_receiver.gd")).new().run(app)
	await load(get_script().resource_path.get_base_dir().path_join("android_gestures.gd")).new().run(app)
	check_documents()
	check_roster_editor()
	tap(app.body,"粘贴名单")
	var input_area:TextEdit=app.fields.find_children("*","TextEdit",true,false)[0]
	input_area.text="小可\n小凡\n小京"
	app.submit.pressed.emit()
	assert(app.people.size()==3 and app.sheet==null)
	tap(app.body,"粘贴名单")
	app.fields.find_children("*","TextEdit",true,false)[0].text="新同事"
	app.submit.pressed.emit()
	assert(app.people.size()==4 and app.people[-1].code=="0004")
	tap(app.body,"粘贴名单")
	app.fields.find_children("*","CheckBox",true,false)[0].button_pressed=true
	app.fields.find_children("*","TextEdit",true,false)[0].text="替换测试"
	app.submit.pressed.emit()
	assert(app.people.size()==1 and app.people[0].title=="替换测试")
	check_roster_library()
	var roster:=check_csv_import()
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
	tap(app.body,"核对参与名单")
	for button in app.fields.find_children("*","Button",true,false):
		assert(button.text!="编辑")
	app.back()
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
	tap(app.body,"4 人 · 编辑名单")
	tap(app.fields,"编辑")
	app.fields.find_children("*","LineEdit",true,false)[0].text="新场人员"
	app.submit.pressed.emit()
	assert(app.people[0].title=="新场人员" and app.prizes==[prize])
	assert(app.session.data.people==roster.people and disk.load_event(key).event.people==roster.people)
	app.prizes[0].teams=["旧部门"]
	app.edit_prize(0)
	app.submit.pressed.emit()
	assert(app.sheet and app.prizes[0].teams==["旧部门"])
	for box in app.fields.find_children("*","CheckBox",true,false):
		if box.text.contains("已失效"):
			box.button_pressed=false
	app.submit.pressed.emit()
	assert(not app.sheet and not app.prizes[0].teams)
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

func check_roster_editor():
	tap(app.body,"添加人员")
	app.submit.pressed.emit()
	assert(app.sheet and app.people.is_empty())
	var edits:Array=app.fields.find_children("*","LineEdit",true,false)
	edits[0].text="小可"
	app.submit.pressed.emit()
	assert(not app.sheet and app.people[0].code and not app.bar.get_child(1).disabled)
	assert(app.prizes==Session.defaults(1))
	tap(app.body,"添加人员")
	edits=app.fields.find_children("*","LineEdit",true,false)
	edits[0].text="小凡"
	edits[1].text=app.people[0].code
	edits[2].text="产品部"
	edits[-1].text="05"
	app.fields.find_children("*","OptionButton",true,false)[0].select(2)
	app.submit.pressed.emit()
	assert(app.sheet and app.people.size()==1)
	edits[1].text="0021"
	app.submit.pressed.emit()
	assert(app.people.size()==2 and app.people[1].actor==4 and app.people[1].sex=="女")
	tap(app.body,"2 人 · 编辑名单")
	app.fields.get_child(0).text_changed.emit("产品部")
	tap(app.fields,"编辑")
	edits=app.fields.find_children("*","LineEdit",true,false)
	assert(edits[0].text=="小凡" and edits[1].text=="0021" and edits[-1].text=="5")
	edits[0].text="小帆"
	app.submit.pressed.emit()
	assert(app.people[0].title=="小可" and app.people[1].title=="小帆")
	tap(app.body,"2 人 · 编辑名单")
	tap(app.fields,"编辑")
	tap(app.fields,"移除此人")
	app.back()
	assert(app.people.size()==2)
	for count in [2,1]:
		tap(app.body,"%d 人 · 编辑名单"%count)
		tap(app.fields,"编辑")
		tap(app.fields,"移除此人")
		app.submit.pressed.emit()
		assert(app.people.size()==count-1)
	assert(app.bar.get_child(1).disabled and app.prizes==Session.defaults())

func check_roster_library():
	var original:Array=app.people.duplicate(true)
	tap(app.body,"保存名单")
	var input:LineEdit=app.fields.find_children("*","LineEdit",true,false)[0]
	for invalid in ["  ","甲".repeat(33)]:
		input.text=invalid
		app.submit.pressed.emit()
		assert(app.sheet and app.library.list_rosters().entries.is_empty())
	input.text="  研发中心  "
	app.submit.pressed.emit()
	assert(not app.sheet and disk.list_events().is_empty())
	var saved:Dictionary=app.library.list_rosters().entries[0]
	assert(saved.title=="研发中心" and saved.count==1 and saved.updated)
	app.new_draft()
	tap(app.body,"名单库")
	tap(app.fields,"选用")
	assert(not app.sheet and app.people==original and app.prizes==Session.defaults(1))
	tap(app.body,"添加人员")
	app.fields.find_children("*","LineEdit",true,false)[0].text="新成员"
	app.submit.pressed.emit()
	assert(app.people.size()==2 and app.library.load_roster(saved.title,saved.version).people==original)
	tap(app.body,"名单库")
	tap(app.fields,"选用")
	assert(app.submit.text=="确认替换" and app.people.size()==2)
	app.back()
	tap(app.body,"保存名单")
	app.fields.find_children("*","LineEdit",true,false)[0].text=saved.title
	app.submit.pressed.emit()
	assert(app.submit.text=="确认覆盖" and app.library.list_rosters().entries[0].count==1)
	app.submit.pressed.emit()
	assert(not app.sheet and app.library.list_rosters().entries[0].count==2)
	app.new_draft()
	app.import_result(app.docs.paste("甲组"))
	app.title="自定义活动"
	app.prizes[0].gift="保留奖品"
	app.edited=true
	tap(app.body,"名单库")
	tap(app.fields,"选用")
	app.submit.pressed.emit()
	assert(app.people.size()==2 and app.title=="自定义活动" and app.prizes[0].gift=="保留奖品")
	tap(app.body,"保存名单")
	app.fields.find_children("*","LineEdit",true,false)[0].text="第二份"
	app.submit.pressed.emit()
	tap(app.body,"名单库")
	check_roster_transfer()
	for count in range(app.library.list_rosters().entries.size(),0,-1):
		tap(app.fields,"删除")
		assert(app.submit.text=="确认删除" and app.library.list_rosters().entries.size()==count)
		app.submit.pressed.emit()
	assert(app.library.list_rosters().entries.is_empty() and app.people.size()==2)
	app.new_draft()

func check_csv_import() -> Dictionary:
	for button in app.body.find_children("*","Button",true,false):
		assert(button.text not in ["导入 Excel / CSV","重新导入","保存模板","下载模板","导入名单"])
	tap(app.body,"名单库")
	var actions:=[]
	for button in app.fields.find_children("*","Button",true,false):
		if not button.disabled:
			actions.append(button.text)
	assert("下载模板" in actions and "导入名单" in actions and "扫码接收" in actions)
	# Simulate the system picker returning a numeric document ID, with no suffix.
	var paths:=PackedStringArray([root_path.path_join("166")])
	var empty:=PackedByteArray()
	app._selected(true,paths,0,"template",-1,empty)
	var doc:Dictionary=app.docs.read_document(paths[0],"library_import",{},null,-1)
	assert(not doc.issue and app.docs.read_document(paths[0],"logo",{},null,-1).issue)
	var encoded:Dictionary=app.library.prepare_import(doc.bytes,"content://test/document/primary%3ADownload%2FGroup%20A.csv?x=1")
	assert(not encoded.issue and encoded.rosters[0].title=="Group A")
	assert(app.library.prepare_import(doc.bytes).issue)
	app._selected(true,paths,0,"library_import",-1,empty)
	assert(app.submit.text=="确认导入" and app.library.list_rosters().entries.is_empty())
	app.submit.pressed.emit()
	assert(not app.people and app.bar.get_child(1).disabled)
	var saved:Dictionary=app.library.list_rosters().entries[0]
	var roster:Dictionary=app.library.load_roster(saved.title,saved.version)
	assert(not roster.issue and roster.people.size()==4 and roster.people[0].code=="0012")
	paths[0]=root_path.path_join("测试一组.csv")
	assert(not app.docs.write_document(paths[0],doc.bytes))
	app._selected(true,paths,0,"library_import",-1,empty)
	assert(app.submit.text=="确认导入" and not app.people)
	var preview:Label=app.fields.find_children("*","Label",true,false)[0]
	assert("测试一组" in preview.text)
	tap(app.fields,"导入并选用")
	assert(not app.sheet and app.people==roster.people and app.prizes==Session.defaults(4))
	tap(app.body,"名单库")
	assert(not app.docs.write_document(paths[0],"工号,姓名\n0007,新同事".to_utf8_buffer()))
	app._selected(true,paths,0,"library_import",-1,empty)
	preview=app.fields.find_children("*","Label",true,false)[0]
	assert("同名" in preview.text)
	for button in app.fields.find_children("*","Button",true,false):
		assert(button.text!="导入并选用")
	app.submit.pressed.emit()
	assert(app.people==roster.people and app.library.list_rosters().entries.size()==3)
	tap(app.fields,"选用")
	assert(app.submit.text=="确认替换" and app.people==roster.people)
	app.back()
	return roster

func check_roster_transfer():
	var entries:Array=app.library.list_rosters().entries
	for action in ["导出","导出全部"]:
		tap(app.fields,action)
		var formats:Array=app.fields.find_children("*","Button",true,false)
		assert(formats.size()==2 and formats[0].text=="Excel（.xlsx）" and formats[1].text=="NOVA JSON")
		app.back()
		tap(app.body,"名单库")
	var path:=root_path.path_join("351")
	var paths:=PackedStringArray([path])
	var empty:=PackedByteArray()
	var single:Dictionary=app.library.export_transfer([entries[0]])
	assert(not single.issue and single.filename.ends_with(".json"))
	app._selected(false,paths,0,"library_export",-1,single.bytes)
	assert(not FileAccess.file_exists(path))
	app._selected(true,paths,0,"library_export",-1,single.bytes)
	assert(FileAccess.get_file_as_bytes(path)==single.bytes)
	app._selected(true,paths,0,"library_import",-1,empty)
	assert(app.submit.text=="确认导入" and app.library.list_rosters().entries.size()==2)
	app.back()
	tap(app.body,"名单库")
	# Reject duplicate IDs and oversized provider documents before any import.
	assert(not app.docs.write_document(path,"工号,姓名\n001,小甲\n001,小乙".to_utf8_buffer()))
	app._selected(true,paths,0,"library_import",-1,empty)
	assert(not app.submit)
	var file:=FileAccess.open(path,FileAccess.WRITE)
	assert(file.resize(app.library.TRANSFER_LIMIT+1)==OK)
	file.close()
	assert(app.docs.read_document(path,"library_import",{},null,-1).issue)
	assert(app.library.list_rosters().entries.size()==2)
	app.people[0].title="仅保留在草稿"
	for excel in [false,true]:
		var bundle:Dictionary=app.library.export_transfer(entries,excel)
		assert(not bundle.issue and bundle.filename.ends_with(".xlsx" if excel else ".json"))
		app._selected(true,paths,0,"library_export",-1,bundle.bytes)
		app._selected(true,paths,0,"library_import",-1,empty)
		var before:=4 if excel else 2
		assert(app.submit.text=="确认导入" and app.library.list_rosters().entries.size()==before)
		var preview:Label=app.fields.find_children("*","Label",true,false)[0]
		assert("研发中心" in preview.text and "第二份" in preview.text and "同名" in preview.text)
		app.submit.pressed.emit()
		assert(not app.submit and app.library.list_rosters().entries.size()==before+2)
	# The host has no Android camera. Exercise retry, rejection and the
	# completed transfer without touching the host camera or clipboard.
	tap(app.fields,"扫码接收")
	assert(not app.submit)
	var closed:Node=app.sheet
	tap(app.fields,"重新扫码")
	assert(not closed.is_inside_tree())
	var scanner:Node=app.sheet.get_node("RosterScanner")
	var receiver:Node=app.sheet.get_node("RosterReceiver")
	scanner.scanned.emit("https://example.invalid/")
	assert(not app.submit and not receiver._request)
	receiver.completed.emit({"issue":"已过期"})
	assert(not app.submit and app.library.list_rosters().entries.size()==6)
	app.receive_scan("https://example.invalid/")
	assert(not app.submit)
	app.receive_scan(Rosters.scan_text(single.bytes))
	assert(app.submit.text=="确认导入")
	app.back()
	tap(app.body,"名单库")
	tap(app.fields,"扫码接收")
	app.sheet.get_node("RosterReceiver").completed.emit({"issue":"", "bytes":single.bytes})
	assert(app.submit.text=="确认导入" and app.library.list_rosters().entries.size()==6)
	app.submit.pressed.emit()
	assert(not app.submit and app.library.list_rosters().entries.size()==7)
	for item in entries:
		assert(not app.library.load_roster(item.title,item.version).issue)
	assert(app.people[0].title=="仅保留在草稿" and app.prizes[0].gift=="保留奖品" and disk.list_events().is_empty())
	for name in DirAccess.get_files_at(root_path):
		assert(not name.begins_with("nova-"))

func check_insets():
	var pixels:=Vector2i(2400,1080)
	var canvas:=Vector2(916,412)
	var area:=Rect2i(93,17,2307,1029)
	assert(app.logical_insets(area,pixels,canvas,0)==Vector4i(36,7,0,13))
	assert(app.logical_insets(area,pixels,canvas,700)==Vector4i(36,7,0,268))
	pixels=Vector2i(1080,2400)
	canvas=Vector2(412,916)
	assert(app.logical_insets(area,pixels,canvas,0)==Vector4i.ZERO)
	assert(app.logical_insets(Rect2i(0,98,1080,2260),pixels,canvas,0)==Vector4i(0,38,0,17))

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
