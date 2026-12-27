extends SceneTree

# Run only inside the disposable Android project prepared by nova.js. No
# Android SDK or connected phone is required for this host-side regression.
const Store=preload("res://scripts/event_store.gd")
const Session=preload("res://scripts/event_session.gd")
const Portraits=preload("res://scripts/portraits.gd")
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
	assert(docs.paste("编号\t姓名\n001\t小方\n001\t小严").issue)
	assert(docs.paste("编号\t姓名\n001\t小方\t多余列").issue)
	assert(docs.paste("小方\n002\t小严").issue)
	assert(docs.paste("人员\n".repeat(1024)).people.size()==1024)
	assert(docs.paste("人员\n".repeat(1025)).issue)
	var table:Dictionary=docs.paste("编号\t姓名\t标签\n001\t小方\t星河组，志愿者\n002\t小严\t晨曦组")
	assert(not table.issue and table.people[0].tags==["星河组","志愿者"] and table.people[1].tags==["晨曦组"])
	assert(docs.read_document(root_path.path_join("missing"),"library_import",{},null,-1).issue)
	app=load("res://scripts/app.gd").new()
	app.store=disk
	app.quality=load("res://scripts/touch_quality.gd").new(root_path.path_join("quality.cfg"))
	app.music.library=Library.new(root_path.path_join("music"))
	app.docs=docs
	root.add_child(app)
	await process_frame
	assert(app.route=="draft" and app.bar.get_child(1).disabled)
	check_insets()
	await load(get_script().resource_path.get_base_dir().path_join("android_notices.gd")).new().run(app)
	load(get_script().resource_path.get_base_dir().path_join("android_motion.gd")).new().run()
	await load(get_script().resource_path.get_base_dir().path_join("android_receiver.gd")).new().run(app)
	await load(get_script().resource_path.get_base_dir().path_join("android_gestures.gd")).new().run(app)
	check_documents()
	check_roster_editor()
	check_tag_picker()
	tap(app.body,"粘贴名单")
	var input_area:TextEdit=app.fields.find_children("*","TextEdit",true,false)[0]
	input_area.text="小可\n小凡\n小京"
	app.submit.pressed.emit()
	assert(app.people.size()==3 and app.sheet==null)
	tap(app.body,"粘贴名单")
	app.fields.find_children("*","TextEdit",true,false)[0].text="新朋友"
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
	app.prizes[0].tags=["旧标签"]
	app.edit_prize(0)
	app.submit.pressed.emit()
	assert(app.sheet and app.prizes[0].tags==["旧标签"])
	for box in app.fields.find_children("*","CheckBox",true,false):
		if box.text.contains("已失效"):
			box.button_pressed=false
	app.submit.pressed.emit()
	assert(not app.sheet and not app.prizes[0].tags)
	if DisplayServer.get_name()!="headless":
		await practice()
		await other_batches()
	app.history()
	tap(app.body,"删除")
	assert(disk.list_events().size()==1)
	app.submit.pressed.emit()
	assert(disk.list_events().is_empty())
	await check_role_theme()
	app.queue_free()
	await process_frame
	# As in the layout test, the dummy audio mixer releases the last victory
	# playback in real time, independently of the fixed render clock.
	if DisplayServer.get_name()!="headless":
		var until:=Time.get_ticks_msec()+600
		while Time.get_ticks_msec()<until:
			await process_frame
	print("NOVA_TEST_DONE android")
	quit()

func choose_theme(key:String):
	var picker:OptionButton=app.body.find_child("RoleTheme",true,false)
	var index:=Portraits.THEME_NAMES.keys().find(key)
	assert(picker.get_item_text(index)==Portraits.THEME_NAMES[key])
	picker.select(index)
	picker.item_selected.emit(index)
	assert(app.role_theme==key)

func check_portrait_sky(show):
	show.zoom()
	await process_frame
	await RenderingServer.frame_post_draw
	var image:Image=show.feed.get_texture().get_image()
	show.zoom()
	var size:=image.get_size()
	assert(size.y>size.x)
	# A stretched highlight stays bright down the column, unlike scattered stars.
	var dimmest:=1.
	var brightest:=0.
	for x in range(int(size.x*.8),size.x):
		var base:=1.
		for y in range(int(size.y*.2),int(size.y*.3),4):
			base=minf(base,image.get_pixel(x,y).get_luminance())
		dimmest=minf(dimmest,base)
		brightest=maxf(brightest,base)
	assert(brightest-dimmest<.05,"Vertical highlight in portrait sky")

func check_role_theme():
	tap(app.bar,"新建活动")
	assert(app.role_theme==Portraits.NOVA)
	choose_theme(Portraits.FANREN)
	if DisplayServer.get_name()!="headless":
		# Empty drafts use the virtual roster, never the last live event.
		app.prizes=[Session.defaults()[0]]
		tap(app.bar,"进入彩排")
		var show=app.show
		assert(app.session.rehearsal and app.session.data.people.size()==1000)
		assert(show.stage.library.fanren and show.stage.pool.tier==0)
		while not show.stage.galaxy.ready_for_show:
			await process_frame
		await check_portrait_sky(show)
		show.command("draw")
		while not show.stage.can_draw():
			await process_frame
		show.command("draw")
		while not show.stage.done() or not show.stage.can_draw():
			await process_frame
		assert(show.stage.regalia.swords.is_visible_in_tree())
		assert(Portraits.matches(show.stage.collection.prize.actor,Portraits.FANREN))
		app.back()
		app.submit.pressed.emit()
		while app.show:
			await process_frame
		assert(app.people.is_empty() and disk.list_events().is_empty())
		assert(app.role_theme==Portraits.FANREN)
	var paths:=PackedStringArray([root_path.path_join("凡人模板.csv")])
	tap(app.body,"名单库")
	app._selected(true,paths,0,"template",-1,PackedByteArray())
	app._selected(true,paths,0,"library_import",-1,PackedByteArray())
	tap(app.fields,"导入并选用")
	assert(app.people.size()==4 and app.people[0].actor==48)
	tap(app.body,"粘贴名单")
	app.fields.find_children("*","TextEdit",true,false)[0].text="编号\t姓名\t角色编号\n0099\t小雨\t73"
	app.submit.pressed.emit()
	assert(app.people[-1].actor==72)
	choose_theme(Portraits.NOVA)
	assert(app.people[-1].actor<Portraits.TOTAL)
	choose_theme(Portraits.FANREN)
	assert(app.people[-1].actor==72)
	app.edit_person(4)
	app.fields.find_children("*","LineEdit",true,false)[-1].text="107"
	app.submit.pressed.emit()
	assert(app.people[-1].actor==106)
	tap(app.bar,"创建正式活动")
	assert(app.submit.text=="确认并进入舞台")
	if DisplayServer.get_name()=="headless":
		app.back()
		var live:=Session.new(disk)
		assert(not live.create(app.title,app.people,app.prizes,false,app.brand,app.motion,app.role_theme))
	else:
		app.submit.pressed.emit()
		while not app.show.stage.galaxy.ready_for_show:
			await process_frame
		assert(app.show.stage.library.fanren)
		app.back()
		while app.show:
			await process_frame
	app.new_draft()
	assert(app.role_theme==Portraits.NOVA)
	app.history()
	tap(app.body,"载入活动")
	tap(app.head,"复用为新场")
	assert(app.role_theme==Portraits.FANREN and app.people[-1].actor==106)
	choose_theme(Portraits.NOVA)
	assert(app.people[-1].actor<Portraits.TOTAL and app.session.data.people[-1].actor==106)
	app.history()
	tap(app.body,"删除")
	app.submit.pressed.emit()
	assert(disk.list_events().is_empty())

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
	edits[2].text="星河组，志愿者、星河组"
	edits[-1].text="05"
	app.fields.find_children("*","OptionButton",true,false)[0].select(2)
	app.submit.pressed.emit()
	assert(app.sheet and app.people.size()==1)
	edits[1].text="0021"
	app.submit.pressed.emit()
	assert(app.people.size()==2 and app.people[1].actor==4 and app.people[1].sex=="女")
	tap(app.body,"2 人 · 编辑名单")
	app.fields.get_child(0).text_changed.emit("志愿者")
	tap(app.fields,"编辑")
	edits=app.fields.find_children("*","LineEdit",true,false)
	assert(edits[0].text=="小凡" and edits[1].text=="0021" and edits[-1].text=="5")
	assert(edits[2].text=="星河组、志愿者")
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

func check_tag_picker():
	app.import_result(app.docs.paste("编号\t姓名\t标签\n1\t甲\t星河组、志愿者\n2\t乙\t星河组\n3\t丙\t志愿者\n4\t丁\t"))
	app.edit_prize(0)
	var count:Label=app.fields.find_child("MatchCount",true,false)
	var mode:OptionButton=app.fields.find_child("TagMatch",true,false)
	assert(count.text=="4 人可参与" and mode.selected==0)
	for box in app.fields.find_children("*","CheckBox",true,false):
		if box.text.begins_with("星河组") or box.text.begins_with("志愿者"):
			box.button_pressed=true
	assert(count.text=="3 人可参与")
	mode.select(1)
	mode.item_selected.emit(1)
	assert(count.text=="1 人可参与")
	app.submit.pressed.emit()
	assert(app.prizes[0].match_all and app.prizes[0].tags==["志愿者","星河组"])
	app.edit_prize(0)
	count=app.fields.find_child("MatchCount",true,false)
	assert(count.text=="1 人可参与" and app.fields.find_child("TagMatch",true,false).selected==1)
	tap(app.fields,"恢复所有人")
	assert(count.text=="4 人可参与")
	for box in app.fields.find_children("*","CheckBox",true,false):
		box.button_pressed=box.text.begins_with("无标签")
	assert(count.text=="1 人可参与")
	app.submit.pressed.emit()
	assert(app.prizes[0].tags==[""])
	app.new_draft()

func check_roster_library():
	var original:Array=app.people.duplicate(true)
	tap(app.body,"保存名单")
	var input:LineEdit=app.fields.find_children("*","LineEdit",true,false)[0]
	for invalid in ["  ","甲".repeat(33)]:
		input.text=invalid
		app.submit.pressed.emit()
		assert(app.sheet and app.library.list_rosters().entries.is_empty())
	input.text="  星光聚会  "
	app.submit.pressed.emit()
	assert(not app.sheet and disk.list_events().is_empty())
	var saved:Dictionary=app.library.list_rosters().entries[0]
	assert(saved.title=="星光聚会" and saved.count==1 and saved.updated)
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
	var names:="姓名\n小林\n小林\n小苏\n小苏".to_utf8_buffer()
	app.preview_rosters(names,"同名测试.csv")
	assert(app.sheet_title.text=="核对同名人员" and app.submit.text=="确认是不同的人")
	var warning:Label=app.fields.find_children("*","Label",true,false)[0]
	assert("增加中奖机会" in warning.text and "同名测试" in warning.text)
	assert("小林" in warning.text and "第 2、3 行" in warning.text and "小苏" in warning.text and "第 4、5 行" in warning.text)
	for button in app.fields.find_children("*","Button",true,false):
		assert(button.text!="导入并选用")
	tap(app.sheet,"取消")
	assert(not app.sheet and not app.people and app.library.list_rosters().entries.is_empty())
	tap(app.body,"名单库")
	app.preview_rosters(names,"同名测试.csv")
	app.submit.pressed.emit()
	assert(app.submit.text=="确认导入" and not app.people and app.library.list_rosters().entries.is_empty())
	assert("已补全 4 个缺失编号。" in app.fields.find_children("*","Label",true,false)[0].text)
	tap(app.fields,"导入并选用")
	assert(app.people.size()==4 and app.people[0].title==app.people[1].title and app.people[0].code!=app.people[1].code)
	app.new_draft()
	tap(app.body,"名单库")
	tap(app.fields,"删除")
	app.submit.pressed.emit()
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
	assert(not app.docs.write_document(paths[0],"编号,姓名,性别,角色编号\n0007,新朋友,女,01".to_utf8_buffer()))
	app._selected(true,paths,0,"library_import",-1,empty)
	preview=app.fields.find_children("*","Label",true,false)[0]
	assert("同名" in preview.text and "已自动调整 1 人次的角色" in preview.text)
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
	# A provider document can have missing or repeated IDs. Preview never writes.
	assert(not app.docs.write_document(path,"编号,姓名\n001,小甲\n001,小乙\n,小丙".to_utf8_buffer()))
	app._selected(true,paths,0,"library_import",-1,empty)
	assert(app.submit.text=="确认导入")
	var adjustments:Label=app.fields.find_children("*","Label",true,false)[0]
	assert("已重新分配 1 个重复编号。" in adjustments.text and "已补全 1 个缺失编号。" in adjustments.text)
	app.back()
	tap(app.body,"名单库")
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
		assert("星光聚会" in preview.text and "第二份" in preview.text and "同名" in preview.text)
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
	await load(get_script().resource_path.get_base_dir().path_join("android_quality.gd")).new().run(show)
	root.size=Vector2i(868,412)
	for i in 8:
		await process_frame
	assert(show.size.x>show.size.y and show.actions.get_rect().end.x<=show.size.x)
	assert(not show.cards.visible and show.winners.visible)
	assert(show.info.get_rect().end.y<=show.actions.position.y)
	assert(show.stage.session.data.records==saved)
	await check_zoom(show)
	check_frame(show,2)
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
	var extra:Dictionary=Session.defaults()[0]
	extra.allow_repeat=true
	app.prizes.push_front(extra)
	tap(app.bar,"进入彩排")
	var show=app.show
	while not show.stage.galaxy.ready_for_show:
		await process_frame
	await process_frame
	assert(show.primary.text=="开始抽奖" and not show.primary.disabled)
	assert(show.quality.text=="极致画质" and show.feed.scaling_3d_scale==1.)
	await check_arrows(show)
	await check_quality_touch(show,true)
	assert(app.quality.title()=="极致" and show.feed.size==Vector2i(show.picture.size.round()))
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
	load(get_script().resource_path.get_base_dir().path_join("android_cards.gd")).new().run(show.stage)
	await check_drag(show)
	await check_rotation(show)
	app.back()
	app.submit.pressed.emit()
	while app.show:
		await process_frame
	assert(app.route=="draft" and disk.list_events().size()==1)

func check_arrows(show):
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	var density:Vector2=Vector2(image.get_size())/app.screen.size
	for button:Button in [show.previous,show.following]:
		# Measure the actual rendered icon independently of its font or padding.
		var center:=button.get_global_rect().get_center()*density
		var bounds:=Rect2i()
		for y in range(int(center.y-16*density.y),int(center.y+16*density.y)):
			for x in range(int(center.x-16*density.x),int(center.x+16*density.x)):
				if image.get_pixel(x,y).r>.6:
					var pixel:=Rect2i(x,y,1,1)
					bounds=bounds.merge(pixel) if bounds.has_area() else pixel
		assert(bounds.size.y>=15 and bounds.size.x>=9,str(bounds))
		assert(Rect2(bounds).get_center().distance_to(center)<1.5,str(bounds," vs ",center))
	var rank:int=show.stage.pool.prize
	var point:Vector2=show.following.get_global_rect().get_center()
	finger(point,true)
	finger(point,false)
	assert(show.stage.pool.prize!=rank)
	point=show.previous.get_global_rect().get_center()
	finger(point,true)
	finger(point,false)
	assert(show.stage.pool.prize==rank)

func finger(point:Vector2,pressed:bool,cancel:=false):
	var event:=InputEventScreenTouch.new()
	event.position=point
	event.pressed=pressed
	event.canceled=cancel
	root.push_input(event,true)

func check_quality_touch(show,change:=false):
	var state=show.stage.state
	var center:Vector2=show.quality.get_global_rect().get_center()
	var records:Array=app.session.data.records.duplicate(true)
	for preset in ([-1,app.quality.HD,app.quality.ULTRA] if change else [-1]):
		# The 36-unit face leaves a live strip above and below the border.
		var origin:=center+Vector2(0,-21 if preset==-1 else 21)
		finger(origin,true)
		finger(origin,false)
		for i in 3:
			await process_frame
		assert(app.sheet and show.get_global_rect().encloses(app.sheet.panel.get_global_rect()))
		assert(app.sheet.panel.global_position.y>=show.header.get_global_rect().end.y)
		var previous:float=0.
		for index in [app.quality.ULTRA,app.quality.HD,app.quality.SMOOTH]:
			var option:Button=app.sheet.find_child("Preset%d"%index,true,false)
			assert(option.size.y>=48 and option.global_position.y>=previous)
			assert(option.accessibility_name.contains("已选中")==(index==app.quality.preset))
			previous=option.get_global_rect().end.y
		# The scrim must absorb taps over the draw / confirm button.
		var target:Control=show.primary if preset==-1 else app.sheet.find_child("Preset%d"%preset,true,false)
		var point:Vector2=target.get_global_rect().get_center()
		if preset==-1 and app.sheet.panel.get_global_rect().has_point(point):
			point.x=show.global_position.x+9
		finger(point,true)
		finger(point,false)
		await process_frame
		assert(not app.sheet and not show.clean and show.stage.state==state)
		assert(show.quality.text==app.quality.title()+"画质")
		assert(app.quality.preset==(app.quality.ULTRA if preset==-1 else preset))
		assert(app.session.data.records==records)

func check_zoom(show):
	app.report("画质已切换，但无法保存到本机")
	await process_frame
	assert(app.toast.visible and app.toast.warning)
	var center:Vector2=show.picture.get_global_rect().get_center()
	finger(center,true)
	assert(not show.clean)
	var move:=InputEventScreenDrag.new()
	move.relative=Vector2(1,-50)
	move.position=center+move.relative
	root.push_input(move,true)
	finger(center,false)
	assert(not show.clean)
	finger(center,true)
	finger(center,false,true)
	assert(not show.clean)
	finger(center,true)
	finger(center+Vector2(2,1),false)
	assert(show.clean and not show.actions.visible and show.restore_hint.visible)
	assert(not app.toast.visible and show.restore_hint.mouse_filter==Control.MOUSE_FILTER_IGNORE)
	assert(show.restore_hint.size.x<115 and show.restore_hint.size.y<=30)
	await create_timer(.92).timeout
	assert(not show.restore_hint.visible)
	for pressed in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=center
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=pressed
		root.push_input(click,true)
	assert(not show.clean)
	show.zoom()
	assert(not show.restore_hint.visible)

func check_drag(show):
	var center:Vector2=show.picture.get_global_rect().get_center()
	var records:Array=app.session.data.records.duplicate(true)
	var move:=InputEventScreenDrag.new()
	assert(show.tracking and show.stage.collection.portrait_grid)
	for end in [center,show.primary.get_global_rect().get_center()]:
		finger(center,true)
		move.relative=Vector2(112,22)
		move.position=center+move.relative
		root.push_input(move,true)
		for i in 5:
			await process_frame
		assert(show.tilt.dragging and show.stage.collection.tilt.x>.7)
		for card in show.stage.collection.active_cards:
			assert(card.lean.x>.7 and card.rotation.y>deg_to_rad(5.))
		move.relative=end-move.position
		move.position=end
		root.push_input(move,true)
		finger(end,false)
		for i in 12:
			await process_frame
		assert(not show.clean and not show.tilt.dragging and show.stage.collection.tilt.length()<.01)
		assert(app.session.data.records==records and app.session.data.pending and show.stage.done())
	# Rotation should discard the old pointer and neutralize the old grip.
	for offset in [-21,21]:
		show.tilt.drag(Vector2(120,0),show.picture.size)
		await process_frame
		var point:Vector2=show.rotate_screen.get_global_rect().get_center()+Vector2(0,offset)
		finger(point,true)
		finger(point,false)
		assert(not show.tilt.dragging and show.stage.collection.tilt.is_zero_approx())
		assert(not show.clean and not app.sheet and app.session.data.records==records)

func check_frame(show,count:int):
	var picture:Rect2=show.picture.get_global_rect()
	var safe:Rect2=show.get_global_rect()
	if show.clean:
		assert(picture.is_equal_approx(app.screen.get_global_rect()))
	else:
		assert(safe.encloses(picture))
	var canvas:Vector2=show.feed.get_visible_rect().size
	assert(show.stage.lens_rect.size==canvas and canvas.y>=1080)
	var grid:bool=count==4 and app.screen.size.y>=app.screen.size.x
	assert(show.stage.collection.portrait_grid==grid)
	if grid:
		assert(canvas.x>=1080 and canvas.y>=1480)
	elif count==4 or picture.size.x>=picture.size.y:
		assert(canvas.x>=1920)
	elif count==1 and show.clean:
		assert(canvas.x<=960)
	for source:Vector2 in [canvas,Vector2(show.feed.size)]:
		var scale:=source/picture.size
		assert(absf(scale.x/scale.y-1.)<.004,str(source," vs ",picture))
	var camera:Camera3D=show.stage.galaxy.camera
	var active:Array=show.stage.collection.active_cards
	assert(active.size()==count)
	if grid:
		assert(active[0].position.x==active[2].position.x and active[0].position.y>active[2].position.y)
		assert(active[1].position.x==active[3].position.x and active[1].position.y>active[3].position.y)
	elif count==4:
		for i in 3:
			assert(active[i].position.x<active[i+1].position.x)
	# Project the four corners of the front layer, including its tilt and
	# depth. A full-screen image can still crop an outer winner at the notch.
	for card in active:
		assert(card.visible)
		var face:MeshInstance3D=card.find_children("*","MeshInstance3D",false,false)[1]
		for direction in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			var corner:Vector2=direction*face.mesh.size*.5
			var point:=camera.unproject_position(face.to_global(Vector3(corner.x,corner.y,0.)))
			var pixel:=picture.position+point*picture.size/canvas
			assert(picture.has_point(pixel) and safe.has_point(pixel),str(pixel," outside ",safe," / ",picture))

func check_rotation(show):
	var records:Array=app.session.data.records.duplicate(true)
	for pixels in [Vector2i(732,412),Vector2i(916,412),Vector2i(962,412),Vector2i(1100,824),
			Vector2i(412,412),Vector2i(412,549),Vector2i(412,916),Vector2i(412,732)]:
		root.size=pixels
		for i in 4:
			await process_frame
		var wide:bool=pixels.x>pixels.y
		var edges:=Vector4i(0,9,39,17) if wide else Vector4i(0,28,0,14)
		if pixels==Vector2i(1100,824):
			edges=Vector4i(0,0,32,0)
		app._apply_insets(edges)
		for i in 4:
			await process_frame
		var audio:Rect2=show.audio.get_global_rect()
		assert(show.rotate_screen.text==("切竖屏" if wide else "切横屏"))
		assert(show.quality.size.y>=46 and show.rotate_screen.size.y>=46)
		assert(show.quality.get_global_rect().end.x<show.rotate_screen.global_position.x)
		assert(show.header.get_global_rect().encloses(show.rotate_screen.get_global_rect()))
		assert(audio.end.x<=show.get_global_rect().end.x-19 and audio.position.y>=show.global_position.y+14)
		assert(show.info.get_rect().end.y<=show.actions.position.y,str(pixels," ",show.info.get_rect()))
		assert(show.extras.get_rect().end.y<=show.size.y-16)
		if wide:
			assert(show.picture.get_rect().end.x<show.info.position.x)
			for line in show.winners.text.split("\n"):
				var font:Font=show.winners.get_theme_font("font")
				var pt:int=show.winners.get_theme_font_size("font_size")
				assert(font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x<=show.winners.size.x)
		check_frame(show,4)
		await check_quality_touch(show)
		show.zoom()
		await process_frame
		await process_frame
		check_frame(show,4)
		if wide:
			app._apply_insets(Vector4i(edges.z,edges.y,0,edges.w))
			for i in 3:
				await process_frame
			check_frame(show,4)
		app.back()
		assert(not show.clean and show.actions.visible)
		assert(app.session.data.records==records)
	app._apply_insets(Vector4i.ZERO)

func other_batches():
	# Rotate during the reveal, with the controls already hidden.
	for count in [1,3]:
		app.prizes[-1].batch=count
		app.begin(true)
		var show=app.show
		while not show.stage.galaxy.ready_for_show:
			await process_frame
		show.command("draw")
		while not show.stage.can_draw():
			await process_frame
		show.command("draw")
		show.zoom()
		root.size=Vector2i(916,412)
		while not show.stage.done() or not show.stage.can_draw():
			await process_frame
		check_frame(show,count)
		root.size=Vector2i(412,916)
		for i in 5:
			await process_frame
		check_frame(show,count)
		app.back()
		app.back()
		app.submit.pressed.emit()
		while app.show:
			await process_frame
		assert(app.route=="draft" and disk.list_events().size()==1)
