extends "res://tests/ui_test.gd"

const App=preload("res://scripts/app.gd")
const Stage=preload("res://scripts/stage.gd")
const Motion=preload("res://scripts/motion.gd")
const Pool=preload("res://scripts/draw_pool.gd")
const Store=preload("res://scripts/event_store.gd")
const Files=preload("res://scripts/event_files.gd")
var app:App
var test_dir:=Paths.temp("onsite")
var store:=Store.new(test_dir)
var path:=test_dir.path_join("星光派对嘉宾.csv")

func _initialize():
	run.call_deferred()

func start():
	app=App.new()
	app.quality=App.Quality.new(test_dir.path_join("quality.cfg"))
	app.store=store
	app.music.library=App.Music.Library.new(test_dir.path_join("music"))
	root.add_child(app)
	await process_frame

func snap(tag:String):
	for i in 3:
		await process_frame
	if "--stills" in OS.get_cmdline_user_args() and tag in ["home","setup","tags","roster-library","motion","winners","summary"]:
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://preview/desk-"+tag+".png")==OK)
	if "--review" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(Paths.review("desk-"+tag))==OK)

func click(control:Control):
	click_at(control.get_global_rect().get_center())

func find_action(panel:Control,label:String) -> Button:
	for button in panel.find_children("*","Button",true,false):
		if button.text==label:
			return button
	assert(false,"Missing button "+label)
	return null

func fill(edit:LineEdit,value:String):
	edit.text=value
	edit.text_changed.emit(value)

func roster_controls(d:App.Desk):
	click(find_action(d.content,"添加人员"))
	var fields:=d.modal.find_children("*","LineEdit",true,false)
	assert(fields[0].has_focus())
	fill(fields[0],"林夏")
	await snap("add-person")
	click(find_action(d.modal,"添加到名单"))
	assert(d.people.size()==1 and d.people[0].code=="0001" and not d.create_button.disabled)
	assert(d.prizes==App.Desk.Session.defaults(1))
	click(find_action(d.content,"添加人员"))
	click(find_action(d.modal,"批量添加"))
	var text:TextEdit=d.modal.find_children("*","TextEdit",true,false)[0]
	text.text="编号\t姓名\n008\t余宁\n0001\t李星"
	click(find_action(d.modal,"添加到名单"))
	assert(d.modal and d.people.size()==1 and text.text.contains("余宁"))
	text.text="周扬\n王宇\n高月\n徐霖"
	await snap("bulk-add")
	click(find_action(d.modal,"添加到名单"))
	assert(d.people.size()==5 and d.people[4].code=="0005")
	click(find_action(d.table,"下一页"))
	click(find_action(d.table,"编辑"))
	fields=d.modal.find_children("*","LineEdit",true,false)
	assert(fields[0].text=="徐霖" and fields[3].text.to_int()==d.people[4].actor+1)
	fill(fields[1],"0001")
	click(find_action(d.modal,"保存修改"))
	assert(d.modal and d.people[4].code=="0005")
	fill(fields[1],"0007")
	fill(fields[2],"星河组，志愿者、星河组")
	click(find_action(d.modal,"女"))
	fill(fields[3],"05")
	click(find_action(d.modal,"保存修改"))
	assert(d.number==1 and d.people[4].actor==4 and d.people[4].sex=="女")
	assert(d.people[4].tags==["星河组","志愿者"])
	d.table.search("志愿者")
	click(find_action(d.table,"编辑"))
	await snap("edit-person")
	click(find_action(d.modal,"移除此人"))
	await press(KEY_ESCAPE)
	assert(d.people.size()==5)
	d.prizes[0].tags=["志愿者"]
	fill(d.form[0][2],"1")
	var prizes:=d.prizes.duplicate(true)
	click(find_action(d.table,"编辑"))
	click(find_action(d.modal,"移除此人"))
	click(find_action(d.modal,"确认移除"))
	assert(d.people.size()==4 and d.people[0].title=="林夏" and d.people[-1].title=="高月")
	assert(d.prizes==prizes and d.create_button.disabled and d.problem.field=="tags")
	d.new_draft()
	click(find_action(d.content,"添加人员"))
	fill(d.modal.find_children("*","LineEdit",true,false)[0],"张星")
	await press(KEY_ENTER)
	assert(d.people.size()==1)
	click(find_action(d.table,"编辑"))
	click(find_action(d.modal,"移除此人"))
	click(find_action(d.modal,"确认移除"))
	assert(not d.people and d.create_button.disabled and not d.practice_button.disabled)
	assert(d.prizes==App.Desk.Session.defaults())
	print("PASS manual roster entry, batch append, filtered edit, deletion and eligibility")

func library_controls(d:App.Desk):
	click(find_action(d.content,"名单库"))
	assert(d.modal and d.library.list_rosters().entries.is_empty())
	assert(find_action(d.modal,"导出全部").disabled and not find_action(d.modal,"导入名单").disabled)
	assert(not find_action(d.modal,"下载模板").disabled)
	d._files_dropped(PackedStringArray(["res://participants.example.csv"]))
	assert(not d.people and not d.library.list_rosters().entries)
	click(find_action(d.modal,"取消"))
	assert(not d.people and not d.library.list_rosters().entries)
	d._files_dropped(PackedStringArray(["res://participants.example.csv"]))
	click(find_action(d.modal,"导入并选用"))
	assert(d.people.size()==4 and d.saved_name=="participants.example")
	click(find_action(d.content,"名单库"))
	await process_frame
	click(find_action(d.modal,"删除"))
	click(find_action(d.modal,"确认删除"))
	click(find_action(d.modal,"关闭"))
	assert(not d.saved_name and d.library.list_rosters().entries.is_empty())
	var original:=d.people.duplicate(true)
	click(find_action(d.content,"保存名单"))
	click(find_action(d.modal,"保存到名单库"))
	assert(d.modal and d.library.list_rosters().entries.is_empty())
	fill(d.modal.find_children("*","LineEdit",true,false)[0],"  派对嘉宾  ")
	await snap("save-roster")
	await press(KEY_ENTER)
	assert(not d.modal and d.saved_name=="派对嘉宾" and store.list_events().is_empty())
	click(find_action(d.table,"编辑"))
	fill(d.modal.find_children("*","LineEdit",true,false)[0],"新姓名")
	click(find_action(d.modal,"保存修改"))
	click(find_action(d.content,"名单库"))
	await snap("roster-library")
	click(find_action(d.modal,"扫码分享"))
	assert(d.sender and not d.sender.url)
	# Test the active sharing view on loopback only. Never persist a live QR.
	var item:Dictionary=d.library.list_rosters().entries[0]
	d.share_options(item,["127.0.0.1"],0)
	click(find_action(d.modal,"生成二维码"))
	assert(d.sender.url.begins_with("http://127.0.0.1:") and d.sender.code.length()==12)
	var receiver:=d.sender
	click(find_action(d.modal,"结束分享"))
	assert(not d.sender and not receiver.url and not receiver.code)
	await process_frame
	var backup:=test_dir.path_join("guest-list.json")
	click(find_action(d.modal,"导出"))
	await snap("roster-export")
	click(find_action(d.modal,"NOVA JSON"))
	await process_frame
	assert(d.filebox and d.filebox.current_file.ends_with(".json"))
	d.filebox.file_selected.emit(backup.get_basename())
	await process_frame
	var packet:=App.Desk.Library.decode_transfer(FileAccess.get_file_as_bytes(backup))
	assert(not packet.issue and packet.rosters[0].people==original and d.people[0].title=="新姓名")
	click(find_action(d.modal,"选用"))
	click(find_action(d.modal,"取消"))
	assert(d.people[0].title=="新姓名")
	click(find_action(d.content,"名单库"))
	await process_frame
	click(find_action(d.modal,"选用"))
	click(find_action(d.modal,"确认替换"))
	assert(d.people==original)
	click(find_action(d.content,"添加人员"))
	fill(d.modal.find_children("*","LineEdit",true,false)[0],"新嘉宾")
	click(find_action(d.modal,"添加到名单"))
	click(find_action(d.content,"保存名单"))
	click(find_action(d.modal,"保存到名单库"))
	assert(d.modal and d.library.list_rosters().entries[0].count==4)
	click(find_action(d.modal,"确认覆盖"))
	var saved:=d.people.duplicate(true)
	d.new_draft()
	fill(d.title_input,"第二场")
	fill(d.form[0][1],"纪念品")
	fill(d.form[0][2],"2")
	var prizes:=d.prizes.duplicate(true)
	click(find_action(d.content,"名单库"))
	await process_frame
	click(find_action(d.modal,"选用"))
	assert(not d.modal and d.people.size()==5 and d.people==saved)
	assert(d.prizes==prizes and d.event_title=="第二场")
	click(find_action(d.content,"名单库"))
	await process_frame
	click(find_action(d.modal,"删除"))
	click(find_action(d.modal,"确认删除"))
	assert(d.library.list_rosters().entries.is_empty() and d.people==saved)
	click(find_action(d.modal,"导入名单"))
	await process_frame
	assert(d.filebox and d.filebox.file_mode==FileDialog.FILE_MODE_OPEN_FILE)
	d.filebox.file_selected.emit(backup)
	await process_frame
	click(find_action(d.modal,"取消"))
	assert(d.library.list_rosters().entries.is_empty() and d.people==saved)
	d._files_dropped(PackedStringArray([backup]))
	click(find_action(d.modal,"确认导入"))
	await process_frame
	assert(d.library.list_rosters().entries.size()==1 and d.prizes==prizes and d.people==saved)
	click(find_action(d.modal,"导入名单"))
	await process_frame
	d.filebox.file_selected.emit(backup)
	await snap("roster-transfer")
	click(find_action(d.modal,"确认导入"))
	await process_frame
	assert(d.library.list_rosters().entries.size()==2 and store.list_events().is_empty())
	click(find_action(d.modal,"导出全部"))
	click(find_action(d.modal,"NOVA JSON"))
	await process_frame
	d.filebox.file_selected.emit(backup)
	await process_frame
	click(find_action(d.modal,"确认覆盖"))
	await process_frame
	packet=App.Desk.Library.decode_transfer(FileAccess.get_file_as_bytes(backup))
	assert(not packet.issue and packet.rosters.size()==2 and packet.rosters[1].people==original)
	assert(packet.rosters[0].title!=packet.rosters[1].title and d.people==saved)
	assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))==OK)
	click(find_action(d.modal,"导出全部"))
	click(find_action(d.modal,"Excel（.xlsx）"))
	await process_frame
	assert(d.filebox.current_file.ends_with(".xlsx"))
	var excel:=test_dir.path_join("all.xlsx")
	d.filebox.file_selected.emit(excel)
	await process_frame
	var workbook:=App.Desk.Library.decode_transfer(FileAccess.get_file_as_bytes(excel))
	assert(not workbook.issue and workbook.rosters==packet.rosters)
	click(find_action(d.modal,"导入名单"))
	await process_frame
	d.filebox.file_selected.emit(excel)
	await process_frame
	click(find_action(d.modal,"确认导入"))
	await process_frame
	assert(d.library.list_rosters().entries.size()==4 and d.people==saved and d.prizes==prizes)
	# Verify duplicate names before any import action is available, then fit
	# all corrections, a title collision and two wrapping names in the preview.
	var adjusted:Dictionary=original[0].duplicate()
	adjusted.actor=107
	var missing:Dictionary=original[1].duplicate()
	missing.code=""
	var sheets:=[{"title":"星光派对第一场现场工作人员及志愿者名单","people":[adjusted,original[0]]},
		{"title":"星光派对第二场现场工作人员及志愿者名单","people":[adjusted,missing]},packet.rosters[0]]
	var edited:=App.Desk.Library.Excel.encode(sheets)
	assert(not edited.issue and not d.library.write_transfer(excel,edited.bytes))
	d._files_dropped(PackedStringArray([excel]))
	await snap("roster-duplicates")
	var same_names:RichTextLabel=d.modal.find_children("*","RichTextLabel",true,false)[0]
	assert(same_names.text.contains("第 2、3 行") and same_names.text.contains(original[0].title) and not same_names.text.contains("第二场"))
	assert(not d.modal.find_children("*","Button",true,false).any(func(b):return b.text in ["确认导入","导入并选用"]))
	click(find_action(d.modal,"取消"))
	assert(not d.modal and d.library.list_rosters().entries.size()==4 and d.people==saved)
	d._files_dropped(PackedStringArray([excel]))
	click(find_action(d.modal,"确认是不同的人"))
	await snap("roster-adjustments")
	var details:=d.modal.find_children("*","Label",true,false).filter(func(l):return l.text.contains("已自动调整 2 人次的角色"))
	assert(details.size()==1 and details[0].text.contains("同名名单"))
	assert("已补全 1 个缺失编号" in details[0].text and "已重新分配 1 个重复编号" in details[0].text)
	assert(details[0].get_visible_line_count()==details[0].get_line_count())
	click(find_action(d.modal,"取消"))
	assert(d.library.list_rosters().entries.size()==4 and d.people==saved)
	click(find_action(d.content,"名单库"))
	assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(excel))==OK)
	await snap("roster-transferred")
	click(find_action(d.modal,"关闭"))
	d.new_draft()
	print("PASS named roster, draft isolation, deletion, JSON, Excel import/export and QR revocation")

func draft_controls(d:App.Desk):
	click(d.create_button)
	assert(not d.modal and not app.stage)
	click(find_action(d.content,"名单库"))
	click(find_action(d.modal,"导入名单"))
	await process_frame
	assert(d.filebox and d.filebox.visible)
	for ext in ["*.csv","*.xlsx","*.json"]:
		assert(ext in d.filebox.filters[0])
	await press(KEY_ESCAPE)
	assert(not d.filebox and d.modal)
	await press(KEY_ESCAPE)
	fill(d.title_input," ")
	assert(d.practice_button.disabled and d.tally.text.contains("活动名称"))
	fill(d.title_input,"派对")
	click(find_action(d.prize_panel,"+"))
	assert(d.prizes[0].batch==2)
	click(find_action(d.prize_panel,"−"))
	assert(d.prizes[0].batch==1 and find_action(d.prize_panel,"−").disabled)
	click(find_action(d.prize_panel,"SP"))
	assert(d.modal)
	await snap("effects")
	await press(KEY_ESCAPE)
	assert(d.prizes[0].tier==0)
	assert(d.form[0][6].text=="跟随默认")
	click(d.form[0][6])
	click(find_action(d.modal,"星轨汇聚"))
	click(find_action(d.prize_panel,"默认动画  ·  星轨汇聚"))
	await snap("default-motion")
	click(find_action(d.modal,"双星螺旋"))
	assert(d.default_motion==Motion.HELIX and d.prizes[0].motion==Motion.ORBIT)
	assert(d.form[1][6].tooltip_text.contains("双星螺旋"))
	click(d.form[0][6])
	click(find_action(d.modal,"跟随默认  ·  双星螺旋"))
	assert(d.prizes[0].get("motion",Motion.INHERIT)==Motion.INHERIT)
	click(find_action(d.prize_panel,"添加奖项"))
	assert(d.form[0][6].text=="跟随默认")
	click(d.form[0][6])
	click(find_action(d.modal,"流星飞雨"))
	assert(d.prizes[4].motion==Motion.METEOR)
	fill(d.form[0][0],"特等奖")
	d.turn_prizes(-1)
	assert(d.practice_button.disabled and d.tally.text.contains("第 2 页"))
	click(d.locate_button)
	assert(d.prize_page==1 and d.form[0][0].has_focus())
	fill(d.form[0][0],"幸运奖")
	assert(not d.locate_button.visible and not d.practice_button.disabled)
	click(d.reset_button)
	assert(d.modal)
	await press(KEY_ESCAPE)
	assert(d.prizes.size()==5)
	click(d.reset_button)
	click(find_action(d.modal,"重置草稿"))
	assert(d.reset_button.disabled and not d.practice_button.disabled)
	assert(d.default_motion==Motion.ORBIT and d.form[0][6].text=="跟随默认")
	d.preview_import("res://participants.example.csv")
	click(find_action(d.modal,"导入并选用"))
	assert(d.people.size()==4 and not d.create_button.disabled)
	click(d.form[0][5])
	var choices:=d.modal.find_children("*","CheckBox",true,false)
	assert(choices.size()==3)
	for box in choices:
		box.button_pressed=box.text.ends_with("志愿者") or box.text.ends_with("星河组")
	var labels:=d.modal.find_children("*","Label",true,false)
	assert(labels.any(func(l):return l.text.ends_with("3 人可参与")))
	click(find_action(d.modal,"满足全部标签"))
	assert(labels.any(func(l):return l.text.ends_with("1 人可参与")))
	await snap("tags")
	click(find_action(d.modal,"保存范围"))
	assert(d.prizes[0].tags.size()==2 and d.prizes[0].match_all)
	assert("满足全部标签" in d.form[0][5].tooltip_text)
	assert(d.readiness.text.contains("先抽范围小") and not d.locate_button.visible)
	assert(not d.create_button.disabled and not d.practice_button.disabled)
	fill(d.form[1][2],"5")
	assert(d.create_button.disabled and d.practice_button.disabled)
	assert(d.readiness.text=="请检查设置" and d.locate_button.visible)
	assert(d.tally.text.contains("一等奖") and d.form[1][2].get_meta("invalid"))
	await snap("invalid")
	click(d.form[0][5])
	assert(find_action(d.modal,"满足全部标签").button_pressed)
	click(find_action(d.modal,"恢复所有人"))
	click(find_action(d.modal,"保存范围"))
	assert(d.prizes[0].tags.is_empty())
	fill(d.form[1][2],"1")
	assert(not d.create_button.disabled and d.readiness.text=="已就绪")
	var previous:=d.people.duplicate(true)
	d.preview_import(test_dir.path_join("missing.csv"))
	assert(d.people==previous and not d.create_button.disabled and not d.practice_button.disabled)
	click(find_action(d.table,"编辑"))
	assert(d.modal)
	await press(KEY_ESCAPE)
	d._files_dropped(PackedStringArray(["res://participants.example.csv"]))
	assert(d.modal and not d.modal.has_node("ImportAndUse"))
	click(find_action(d.modal,"确认导入"))
	assert(d.people==previous and d.saved_name=="participants.example")
	click(find_action(d.modal,"关闭"))
	d.new_draft()
	print("PASS desk buttons, prize validation, reset and draft isolation on failed import")

func ready_stage():
	while not app.stage.galaxy.ready_for_show:
		await process_frame
	await process_frame

func check_locked_group(stage:Stage):
	var group:=stage.session.current
	assert(stage.galaxy._selected_count==group.size())
	# The visible roster must stay intact even when replaying a saved lock.
	assert(stage.galaxy.roster.size()==stage.pool.remaining.size()+group.size())
	for i in group.size():
		assert(stage.galaxy.roster.has(group[i].id) and not stage.pool.remaining.has(group[i].id))
		var badge:=stage.galaxy.selected_cards[i]
		if badge.visible:
			var data:Vector4=badge.get_instance_shader_parameter("badge_data")
			assert(data==Vector4(0.,0.,1.,data.w))
		if stage.done():
			var card:=stage.collection.active_cards[i]
			var person:Dictionary=stage.pool.people[group[i].id]
			assert(card.face_up and card.actor==person.actor and card.title==person.title)
			assert(card.surfaces[0].get_shader_parameter("serial")==float(group[i].id+1))

func customization(d:App.Desk):
	d.customize()
	var fields:=d.modal.find_children("*","LineEdit",true,false)
	fields[0].text_changed.emit("星轨社团")
	fields[1].text_changed.emit("欢迎各位来宾，盛典即将开始")
	var logo_path:=store.folder().path_join("club.png")
	assert(d.Brand.default_icon().save_png(logo_path)==OK)
	d.choose_file("logo")
	await process_frame
	var picker:=d.filebox
	var pictures:=OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if pictures and DirAccess.dir_exists_absolute(pictures):
		assert(picker.current_dir.simplify_path()==pictures.simplify_path())
		picker.current_dir=store.folder()
		for button in picker.get_vbox().find_children("*","Button",true,false):
			if button.text=="我的图片":
				button.pressed.emit()
				break
		assert(picker.current_dir.simplify_path()==pictures.simplify_path())
	# Select the visible entry instead of bypassing the list with current_path.
	picker.current_dir=store.folder()
	await process_frame
	for list in picker.get_vbox().find_children("*","ItemList",true,false):
		if list.is_visible_in_tree():
			for i in list.item_count:
				if list.get_item_text(i)==logo_path.get_file():
					list.select(i)
					list.item_selected.emit(i)
					break
	assert(picker.current_file==logo_path.get_file())
	picker.get_ok_button().pressed.emit()
	await process_frame
	assert(d.modal and not d.filebox and d.editing_brand.logo)
	await snap("branding")
	d.modal.get_child(-1).pressed.emit()
	assert(not d.modal and d.brand.name=="星轨社团" and app.output.logo)
	d.add_prize()
	d.add_prize()
	assert(d.prizes.size()==6 and d.form.size()==2 and d.prize_page==1)
	d.choose_tier(5)
	assert(d.modal)
	d.modal.find_children("*","Button",true,false)[0].pressed.emit()
	assert(d.prizes[5].tier==0)
	d.form[0][5].pressed.emit()
	var boxes:=d.modal.find_children("*","CheckBox",true,false)
	assert(boxes.size()>2)
	boxes[0].button_pressed=true
	boxes[1].button_pressed=true
	await snap("custom-tags")
	d.modal.get_child(-1).pressed.emit()
	assert(d.prizes[4].tags.size()==2)
	d.ask_remove(5)
	d.modal.get_child(-1).pressed.emit()
	assert(d.prizes.size()==5)
	d.form[0][2].text_changed.emit("0")
	d.turn_prizes(-1)
	assert(d.form.size()==4 and d.form[0][4].button_pressed)
	click(find_action(d.prize_panel,"默认动画  ·  星轨汇聚"))
	click(find_action(d.modal,"双星螺旋"))
	click(d.form[0][6])
	click(find_action(d.modal,"新星迸发"))
	click(d.form[1][6])
	click(find_action(d.modal,"流星飞雨"))
	click(d.form[0][6])
	await snap("motion")
	await press(KEY_ESCAPE)
	assert(d.prizes[0].motion==Motion.NOVA and d.prizes[0].tier==0)

func run():
	await start()
	var d:=app.desk
	assert(d.page=="draft")
	assert(d.create_button.disabled and not d.practice_button.disabled and d.reset_button.disabled)
	await snap("home")
	await roster_controls(d)
	await library_controls(d)
	await draft_controls(d)
	d.music_requested.emit()
	var menu:=app.music_setup
	assert(menu.visible and not d.visible)
	await snap("music")
	menu.toggle_preview(1)
	assert(app.music.audition.playing)
	await press(KEY_M)
	assert(app.music.muted)
	await press(KEY_M)
	menu.draft.music_volume=22
	await press(KEY_ESCAPE)
	assert(not menu.visible and not app.music.audition.playing and app.music.settings.music_volume==35)
	d.music_requested.emit()
	menu.choose_file(0)
	await process_frame
	assert(menu.filebox.visible)
	await press(KEY_ESCAPE)
	assert(not menu.filebox and menu.visible)
	menu.draft.music_volume=40
	menu.save()
	assert(d.visible and app.music.settings.music_volume==40)
	await press(KEY_F11)
	assert(DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN)
	assert(d.screen_button.text=="退出全屏")
	await press(KEY_F11)
	assert(DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_WINDOWED)
	d.request_start(false)
	assert(not app.stage and not d.modal)
	d.practice_button.pressed.emit()
	await ready_stage()
	assert(app.stage.session.rehearsal and app.stage.pool.people.size()==1000)
	await press(KEY_SPACE)
	while app.stage.age<1.6:
		await process_frame
	assert(app.stage.power>.99)
	var mixer:=app.stage.hud.mixer
	mixer.expand.pressed.emit()
	await press(KEY_M)
	assert(app.music.muted and mixer.panel.visible)
	await press(KEY_M)
	await press(KEY_ESCAPE)
	assert(not app.music.muted and not mixer.panel.visible and app.stage.state==Stage.Mode.SPIN)
	await press(KEY_ESCAPE)
	assert(app.stage.idle() and app.stage.pool.records.is_empty())
	assert(app.stage.power>0. and app.stage.power<1.)
	while app.stage.age<.5:
		await process_frame
	assert(app.stage.power==0.)
	await press(KEY_A)
	assert(app.stage.motion==1)
	await press(KEY_A)
	assert(app.stage.motion==Motion.METEOR and d.default_motion==Motion.ORBIT)
	mixer.switches.music.pressed.emit()
	mixer.switches.sfx.pressed.emit()
	mixer.sliders.sfx.value=57
	await press(KEY_F2)
	await process_frame
	assert(not app.stage and store.list_events().is_empty())
	d.music_requested.emit()
	assert(not menu.draft.enabled and not menu.draft.sfx_enabled)
	assert(menu.draft.music_volume==40 and menu.draft.sfx_volume==57)
	menu.save()
	var saved_mix:=app.music.library.load_settings()
	assert(not saved_mix.enabled and not saved_mix.sfx_enabled and saved_mix.sfx_volume==57)
	d.music_requested.emit()
	menu.draft.enabled=true
	menu.draft.sfx_enabled=true
	menu.save()
	assert(app.music.music_on() and not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX")))
	print("PASS live channel switches and levels saved through the desk")
	assert(DirAccess.make_dir_recursive_absolute(store.folder())==OK)
	var sample:=store.folder().path_join("template.csv")
	click(find_action(d.content,"名单库"))
	click(find_action(d.modal,"下载模板"))
	await process_frame
	d.filebox.current_path=sample
	await process_frame
	d.filebox.get_ok_button().pressed.emit()
	await process_frame
	assert(not d.filebox and Files.read_roster(sample).people.size()==4)
	d.selected_file(sample,"template")
	assert(d.modal)
	await press(KEY_ESCAPE)
	assert(not d.modal)
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_csv_line(["编号","姓名","标签","性别","角色编号"])
	for p in Pool.new().people.slice(0,36):
		file.store_csv_line([p.code,p.title,"、".join(p.tags),p.sex,str(p.actor+1)])
	file.close()
	d.form[3][0].text="星光同行特别纪念"
	d.form[3][0].text_changed.emit(d.form[3][0].text)
	for row in d.form:
		assert(not row[4].button_pressed)
	d.form[0][4].button_pressed=true
	assert(d.prizes[0].allow_repeat)
	d.roster_dir=store.folder()
	click(find_action(d.content,"名单库"))
	click(find_action(d.modal,"导入名单"))
	await snap("chooser")
	assert(d.filebox.is_embedded() and d.filebox.visible)
	await press(KEY_ESCAPE)
	assert(not d.filebox and not d.people)
	click(find_action(d.modal,"导入名单"))
	await process_frame
	d.filebox.current_path=ProjectSettings.globalize_path(path)
	await process_frame
	d.filebox.get_ok_button().pressed.emit()
	await process_frame
	assert(not d.filebox and d.modal and not d.people)
	click(find_action(d.modal,"导入并选用"))
	assert(d.people.size()==36 and d.saved_name=="星光派对嘉宾")
	assert(not d.create_button.disabled and not d.reset_button.disabled)
	assert(d.form[3][0].text=="星光同行特别纪念")
	assert(d.form[0][4].button_pressed and not d.form[1][4].button_pressed)
	d.title_input.text="星耀之夜 · 星光派对"
	d.title_input.text_changed.emit(d.title_input.text)
	await customization(d)
	d.form[3][1].text="无线降噪耳机"
	d.form[3][1].text_changed.emit(d.form[3][1].text)
	for column in [2,3]:
		d.form[1][column].text="3"
		d.form[1][column].text_changed.emit("3")
	await snap("setup")
	d.create_button.pressed.emit()
	assert(d.modal and not d.content.can_process())
	await press(KEY_ESCAPE)
	assert(not d.modal and d.content.can_process())
	d.request_start(false)
	await snap("confirm")
	var ok:Button=d.modal.get_child(-1)
	ok.pressed.emit()
	await ready_stage()
	var s:=app.stage
	assert(s.session.data.key and not s.session.rehearsal)
	assert(s.pool.prize==3)
	assert(s.motion==Motion.HELIX and s.galaxy.motion==Motion.HELIX)
	await press(KEY_A)
	assert(s.motion==Motion.METEOR and s.session.motion_for(3)==Motion.HELIX)
	await press(KEY_RIGHT)
	assert(s.pool.prize==0 and s.motion==Motion.NOVA)
	await press(KEY_G)
	assert(s.collection.gallery)
	await press(KEY_RIGHT)
	assert(s.pool.prize==1 and s.motion==Motion.METEOR)
	await press(KEY_LEFT)
	await press(KEY_ESCAPE)
	assert(not s.collection.gallery and s.pool.prize==0 and s.motion==Motion.NOVA)
	await press(KEY_LEFT)
	assert(s.pool.prize==3 and s.motion==Motion.HELIX)
	await snap("stage")
	await press(KEY_SPACE)
	for i in 25:
		await process_frame
	await press(KEY_SPACE)
	await press(KEY_SPACE)
	while s.saving():
		await process_frame
	assert(s.session.current.size()==4 and s.session.data.pending)
	var ids:=s.session.current.map(func(r):return r.id)
	while s.state==Stage.Mode.COLLAPSE and s.age<.22:
		await process_frame
	await snap("lock")
	assert(s.galaxy.selected_cards.filter(func(c):return c.visible).size()==4)
	check_locked_group(s)
	assert(s.busy() and s.hud.mixer.speaker.is_visible_in_tree())
	s.hud.mixer.speaker.pressed.emit()
	assert(s.sound.muted and AudioServer.is_bus_mute(0))
	await press(KEY_M)
	assert(not app.music.muted and not s.sound.muted)
	# Close before the flip, then rebuild from the published snapshot.
	app.queue_free()
	await process_frame
	await process_frame
	await start()
	d=app.desk
	assert(d.page=="events" and d.history.size()==1)
	await snap("events")
	assert(d.content.find_children("*","Button",true,false).any(func(b):return b.text=="新建活动"))
	d.load_activity(d.history[0].key)
	assert(d.current.data.brand.name=="星轨社团" and d.current.data.brand.logo and app.output.logo)
	assert(d.current.data.prizes.size()==5 and d.current.data.prizes[4].tags.size()==2)
	assert(d.current.motion_for(0)==Motion.NOVA and d.current.motion_for(2)==Motion.HELIX)
	d.turn_prizes(1)
	assert(d.prize_page==1)
	d.turn_prizes(-1)
	await snap("pending")
	for cell in d.table.get_children():
		if cell is Label:
			for idx in ids:
				assert(cell.text!=d.current.data.people[idx].code and cell.text!=d.current.data.people[idx].title)
	d.export_results()
	assert(d.modal and not d.filebox)
	await press(KEY_ESCAPE)
	assert(not d.modal)
	d.resume_event()
	await ready_stage()
	s=app.stage
	assert(s.session.current.map(func(r):return r.id)==ids)
	assert(s.motion==Motion.HELIX and s.collection.motion==Motion.HELIX)
	assert(s.collection.active_cards.size()==4)
	check_locked_group(s)
	while not s.done():
		if s.phase<Stage.Grades.FLIP:
			for card in s.collection.active_cards:
				assert(not card.face_up)
				assert(card.surfaces[0].get_shader_parameter("serial")==0.)
		await process_frame
	assert(s.session.current.map(func(r):return r.id)==ids)
	check_locked_group(s)
	await snap("winners")
	await press(KEY_H)
	for i in 16:
		await process_frame
	assert(s.collection.history and s.collection.count()==4)
	await snap("wall")
	await press(KEY_ESCAPE)
	await press(KEY_SPACE)
	while not s.idle():
		await process_frame
	assert(not s.session.data.pending and s.pool.remaining.size()==32)
	assert(s.pool.prize==3 and s.motion==Motion.HELIX)
	await press(KEY_A)
	assert(s.motion==Motion.METEOR)
	for n in [2,3,1]:
		var rank:int=1 if n==3 else (2 if n==2 else 0)
		for step in 4:
			if s.pool.prize==rank:
				break
			await press(KEY_LEFT)
		assert(s.pool.prize==rank)
		assert(s.motion==[Motion.NOVA,Motion.METEOR,Motion.HELIX][rank])
		var expected:=36 if rank==0 else 36-s.pool.records.size()
		assert(s.pool.remaining.size()==expected and s.galaxy.roster.size()==expected)
		if rank==0:
			for id in ids:
				assert(s.galaxy.roster.has(id))
		await press(KEY_SPACE)
		for i in 21:
			await process_frame
		await press(KEY_SPACE)
		while not s.done():
			await process_frame
		assert(s.collection.active_cards.size()==n)
		check_locked_group(s)
		await snap("result"+str(n))
		for i in 12:
			await process_frame
		if n==1:
			break
		await press(KEY_SPACE)
		while not s.idle():
			await process_frame
	await press(KEY_F2)
	while app.stage:
		await process_frame
	assert(d.page=="summary" and not d.current.data.pending)
	await snap("summary")
	d.ask_void(0)
	await snap("void")
	var input:LineEdit=d.modal.get_child(-3)
	input.text="未到场"
	d.modal.get_child(-1).pressed.emit()
	assert(d.current.pool.records.size()==9 and d.current.data.records[0].void_reason=="未到场")
	d.export_results()
	await process_frame
	d.filebox.current_path=store.folder().path_join("results.csv")
	await process_frame
	d.filebox.get_ok_button().pressed.emit()
	await process_frame
	assert(FileAccess.file_exists(test_dir.path_join("results.csv")))
	assert(discard_uncommitted_copy(d))
	d.select_tab("people")
	assert(not d.table.get_children().any(func(c):return c is Button and c.text=="编辑"))
	var original:=d.current
	d.duplicate_event()
	assert(not d.current and d.people.size()==36)
	click(find_action(d.table,"编辑"))
	fill(d.modal.find_children("*","LineEdit",true,false)[0],"新场人员")
	click(find_action(d.modal,"保存修改"))
	assert(d.people[0].title=="新场人员" and original.data.people[0].title!="新场人员")
	assert(d.brand.name=="星轨社团" and d.brand.logo and d.prizes[4].tags.size()==2)
	assert(d.default_motion==Motion.HELIX and d.prizes[0].motion==Motion.NOVA)
	assert(d.form[2][6].text=="跟随默认" and d.form[1][6].text=="流星飞雨")
	assert(d.form[0][4].button_pressed)
	d.form[0][4].button_pressed=false
	assert(not d.prizes[0].allow_repeat)
	assert(store.list_events().size()==1)
	await delete_history(d)
	Paths.cleanup(test_dir)
	print("PASS control desk, rehearsal, 4-person commit + restart, history, switching tiers, void, export")
	print("NOVA_TEST_DONE onsite")
	quit()

func discard_uncommitted_copy(d:App.Desk) -> bool:
	var live:=d.current
	var key:String=live.data.key
	# A staging nonce is independent of the saved key, even if they coincide.
	var copy_path:=store.folder().path_join(".pending-%s-2147483646-%s"%[key,key])
	assert(DirAccess.make_dir_absolute(copy_path)==OK)
	d.events()
	assert(d.history.size()==2 and d.history[1].revision==Store.DISCARD_PENDING)
	find_action(d.table,"清理").pressed.emit()
	assert(d.modal and d.modal.find_children("*","Label",true,false).any(func(l):return l.text.contains("不影响已保存的活动")))
	find_action(d.modal,"清理副本").pressed.emit()
	assert(not d.modal and not DirAccess.dir_exists_absolute(copy_path))
	assert(d.history.size()==1 and d.current==live and store.load_event(key).event==live.data)
	d.back()
	return d.page=="summary"

func click_delete(d:App.Desk):
	for button in d.table.get_children():
		if button is Button and button.text=="删除":
			button.pressed.emit()
			assert(d.modal and not d.content.can_process())
			return
	assert(false,"Missing history delete button")

func delete_history(d:App.Desk):
	var key:String=store.list_events()[0].key
	for i in 7:
		var other:=App.Desk.Session.new(store)
		assert(other.create("同名活动".repeat(8),d.people,d.prizes,false).is_empty())
	d.events()
	await snap("history")
	click(find_action(d.table,"载入活动"))
	assert(d.modal and not d.current)
	await press(KEY_ESCAPE)
	assert(d.page=="events" and d.people.size()==36)
	click_delete(d)
	await snap("delete")
	await press(KEY_ESCAPE)
	assert(not d.modal and store.list_events().size()==8)
	d.turn(1)
	var selected:String=d.history[6].key
	click_delete(d)
	d.modal.get_child(-1).pressed.emit()
	assert(d.number==1 and d.history.size()==7 and store.load_event(selected).issue)
	d.back()
	assert(d.page=="draft" and d.people.size()==36 and d.brand.logo)
	d.load_activity(key)
	d.events()
	click_delete(d)
	d.modal.get_child(-1).pressed.emit()
	assert(d.current.data.key==key and d.history.size()==6)
	d.turn(1)
	assert(d.number==0)
	for remaining in range(5,-1,-1):
		click_delete(d)
		d.modal.get_child(-1).pressed.emit()
		assert(d.history.size()==remaining)
	assert(not d.current and not d.people and not app.output.logo)
	assert(store.list_events().is_empty() and FileAccess.file_exists(test_dir.path_join("results.csv")))
	d.back()
	assert(d.page=="draft" and not d.people)
	print("PASS history deletion, cancel, pagination, drafts, current event and CSV retention")
