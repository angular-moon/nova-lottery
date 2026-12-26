extends SceneTree

const App=preload("res://scripts/app.gd")
const Stage=preload("res://scripts/stage.gd")
const Pool=preload("res://scripts/draw_pool.gd")
const Store=preload("res://scripts/event_store.gd")
const Files=preload("res://scripts/event_files.gd")
var app:App
var test_dir:="res://preview/onsite-"+str(OS.get_process_id())
var store:=Store.new(test_dir)
var path:=test_dir.path_join("qa.csv")

func _initialize():
	run.call_deferred()

func start():
	app=App.new()
	app.store=store
	root.add_child(app)
	await process_frame

func snap(tag:String):
	for i in 3:
		await process_frame
	if "--stills" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://preview/desk-"+tag+".png")==OK)

func press(key:Key):
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	Input.parse_input_event(event)
	await process_frame
	event.pressed=false
	Input.parse_input_event(event)
	await process_frame

func ready_stage():
	while not app.stage.galaxy.ready_for_show:
		await process_frame
	await process_frame

func remove_test(dir:String):
	assert(dir.begins_with("res://preview/onsite-"))
	var parent:=DirAccess.open(dir)
	for child in parent.get_directories():
		remove_test(dir.path_join(child))
	for file in parent.get_files():
		assert(parent.remove(file)==OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))

func run():
	await start()
	var d:=app.desk
	assert(d.page=="draft")
	await snap("home")
	await press(KEY_F11)
	assert(DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN)
	await press(KEY_F11)
	assert(DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_WINDOWED)
	d.request_start(false)
	assert(not app.stage and not d.modal)
	d.request_start(true)
	await ready_stage()
	assert(app.stage.session.rehearsal and app.stage.pool.people.size()==1000)
	await press(KEY_SPACE)
	await press(KEY_ESCAPE)
	assert(app.stage.idle() and app.stage.pool.records.is_empty())
	await press(KEY_F2)
	await process_frame
	assert(not app.stage and store.list_events().is_empty())
	assert(DirAccess.make_dir_recursive_absolute(store.folder())==OK)
	var sample:=store.folder().path_join("template.csv")
	d.choose_file("template")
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
	file.store_csv_line(["工号","姓名","部门","性别","角色编号"])
	for p in Pool.new().people.slice(0,36):
		file.store_csv_line([p.code,p.title,p.team,p.sex,str(p.actor+1)])
	file.close()
	d.form[3][0].text="星光同行年度纪念"
	d.form[3][0].text_changed.emit(d.form[3][0].text)
	for row in d.form:
		assert(not row[4].button_pressed)
	d.form[0][4].button_pressed=true
	assert(d.prizes[0].allow_repeat)
	d.roster_dir=store.folder()
	d.choose_file("import")
	await snap("chooser")
	assert(d.filebox.is_embedded() and d.filebox.visible)
	await press(KEY_ESCAPE)
	assert(not d.filebox and not d.people)
	d.choose_file("import")
	await process_frame
	d.filebox.current_path=ProjectSettings.globalize_path(path)
	await process_frame
	d.filebox.get_ok_button().pressed.emit()
	await process_frame
	assert(not d.filebox)
	assert(d.people.size()==36)
	assert(d.form[3][0].text=="星光同行年度纪念")
	assert(d.form[0][4].button_pressed and not d.form[1][4].button_pressed)
	d.title_input.text="星耀之夜 · 年度盛典"
	d.title_input.text_changed.emit(d.title_input.text)
	d.form[3][1].text="无线降噪耳机"
	d.form[3][1].text_changed.emit(d.form[3][1].text)
	for column in [2,3]:
		d.form[1][column].text="3"
		d.form[1][column].text_changed.emit("3")
	await snap("setup")
	d.request_start(false)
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
	await snap("stage")
	await press(KEY_SPACE)
	for i in 25:
		await process_frame
	await press(KEY_SPACE)
	await press(KEY_SPACE)
	assert(s.session.current.size()==4 and s.session.data.pending)
	var ids:=s.session.current.map(func(r):return r.id)
	while s.state==Stage.Mode.COLLAPSE and s.age<.22:
		await process_frame
	await snap("lock")
	assert(s.galaxy.selected_cards.filter(func(c):return c.visible).size()==4)
	# Close before the flip, then rebuild from the published snapshot.
	app.queue_free()
	await process_frame
	await process_frame
	await start()
	d=app.desk
	assert(d.page=="events" and d.history.size()==1)
	await snap("events")
	d.load_activity(d.history[0].key)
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
	assert(s.collection.active_cards.size()==4)
	while not s.done():
		if s.phase<1.6:
			for card in s.collection.active_cards:
				assert(not card.face_up)
		await process_frame
	for i in 4:
		var p:Dictionary=s.pool.people[ids[i]]
		var card=s.collection.active_cards[i]
		assert(card.actor==p.actor and card.title==p.title and card.face_up)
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
	for n in [2,3,1]:
		var rank:int=1 if n==3 else (2 if n==2 else 0)
		for step in 4:
			if s.pool.prize==rank:
				break
			await press(KEY_LEFT)
		assert(s.pool.prize==rank)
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
		await snap("result"+str(n))
		for i in 12:
			await process_frame
		if n==1:
			break
		await press(KEY_SPACE)
		while not s.idle():
			await process_frame
	await press(KEY_F2)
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
	d.duplicate_event()
	assert(not d.current and d.people.size()==36)
	assert(d.form[0][4].button_pressed)
	d.form[0][4].button_pressed=false
	assert(not d.prizes[0].allow_repeat)
	assert(store.list_events().size()==1)
	await delete_history(d)
	remove_test(test_dir)
	print("PASS control desk, rehearsal, 4-person commit + restart, history, switching tiers, void, export")
	quit()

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
	assert(d.page=="draft" and d.people.size()==36)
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
	assert(not d.current and not d.people)
	assert(store.list_events().is_empty() and FileAccess.file_exists(test_dir.path_join("results.csv")))
	d.back()
	assert(d.page=="draft" and not d.people)
	print("PASS history deletion, cancel, pagination, drafts, current event and CSV retention")
