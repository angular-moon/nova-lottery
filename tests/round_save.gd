extends "res://tests/ui_test.gd"

const App=preload("res://scripts/app.gd")
const Store=preload("res://scripts/event_store.gd")
const Session=preload("res://scripts/event_session.gd")

# Hold the writer at a deterministic point, independent of disk or render speed.
class SlowStore extends Store:
	var release:=Semaphore.new()
	var published:=Semaphore.new()
	var fail:=false

	func save(event:Dictionary) -> String:
		if not event.key:
			return super.save(event)
		if OS.get_thread_caller_id()==OS.get_main_thread_id():
			return "同步存盘阻塞舞台"
		# Software rendering can take over five seconds for the ten input frames.
		var deadline:=Time.get_ticks_msec()+60000
		while not release.try_wait():
			if Time.get_ticks_msec()>=deadline:
				return "测试等待超时"
			OS.delay_msec(1)
		if fail:
			return "模拟存盘失败"
		var issue:=super.save(event)
		published.post()
		return issue

var folder:=Paths.temp("round-save")
var disk:=SlowStore.new(folder)
var app:=App.new()

func _initialize():
	run.call_deferred()

func lock():
	var stage:=app.stage
	while not stage.galaxy.ready_for_show:
		await process_frame
	app.command("draw")
	while not stage.can_draw():
		await process_frame
	var before:=app.remote_state()
	assert(before.phase=="spin" and app.remote_action("lock",before.revision))
	assert(stage.saving() and not stage.can_draw())
	assert(not app.remote_action("lock",before.revision))

func wait_for_desk():
	while app.stage:
		await process_frame
	assert(app.desk.visible and not app.desk.busy)

func run():
	app.store=disk
	app.music.library=App.Music.Library.new(folder.path_join("music"))
	app.quality=App.Quality.new(folder.path_join("quality.cfg"))
	root.add_child(app)
	assert(app.output.select(App.Projector.WINDOWED))
	app.desk.start_event(false,app.desk.sample_people.slice(0,64))
	var live:=app.desk.current
	await lock()
	var stage:=app.stage
	var rev:=app.remote_state()
	assert(rev.phase=="saving" and not rev.available and not rev.can_exit and not rev.can_history)
	for action in ["cancel","advance","lock","cover","console","history","next"]:
		assert(not app.remote_action(action,rev.revision))
	var age:=stage.age
	for key in [KEY_ESCAPE,KEY_SPACE,KEY_H,KEY_F2,KEY_LEFT]:
		await press(key)
		stage.command("close")
	assert(stage.saving() and stage.age>age and not stage.leaving)
	assert(app.host.start.disabled and not app.host.cancel.visible)
	assert(stage.state==App.Stage.Mode.SPIN and not live.data.pending and live.current.is_empty())
	assert(live.pool.records.is_empty() and live.data.revision==1)

	# A published round stays hidden until reconnect or takeover.
	app.output.screen.close_requested.emit()
	age=stage.age
	disk.release.post()
	var deadline:=Time.get_ticks_msec()+30000
	while not disk.published.try_wait():
		assert(Time.get_ticks_msec()<deadline,"The test writer did not publish the locked round")
		await process_frame
	await process_frame
	var saved:Dictionary=disk.load_event(live.data.key).event
	assert(saved.pending and saved.records.size()==4 and saved.revision==2)
	assert(app.awaiting_output() and stage.age==age and live.current.is_empty())
	await press(KEY_F8)
	while not stage.done():
		await process_frame
	assert(live.data==saved and live.current.size()==4)
	for i in 4:
		assert(live.current[i].id==saved.records[i].id)
	while not stage.can_draw():
		await process_frame
	disk.fail=true
	app.command("draw")
	assert(stage.saving() and stage.done())
	stage.command("console")
	stage.command("draw")
	assert(not stage.leaving and live.data.pending)
	disk.release.post()
	await wait_for_desk()
	assert(live.data==saved and app.desk.toast.text=="模拟存盘失败")
	assert(disk.load_event(saved.key).event==saved)

	# Replay exactly the committed group and acknowledge using F2.
	disk.fail=false
	app.desk.resume_event()
	while not app.stage.done():
		await process_frame
	assert(live.data==saved and app.stage.collection.active_cards.size()==4)
	await press(KEY_F2)
	assert(app.stage.saving() and not app.stage.leaving)
	disk.release.post()
	await wait_for_desk()
	assert(not live.data.pending and live.data.revision==3 and live.data.records==saved.records)
	assert(disk.published.try_wait())

	# An unsuccessful lock cannot consume a winner or publish a pending round.
	disk.fail=true
	app.desk.resume_event()
	await lock()
	disk.release.post()
	await wait_for_desk()
	assert(live.data.revision==3 and not live.data.pending and live.data.records==saved.records)
	assert(app.desk.toast.text=="模拟存盘失败" and disk.load_event(saved.key).event==live.data)

	# Closing during a write joins the worker before a fresh process can resume.
	disk.fail=false
	app.desk.resume_event()
	await lock()
	disk.release.post()
	app.free()
	var restored:=Session.new(disk)
	assert(restored.restore(saved.key)=="")
	assert(restored.data.revision==4 and restored.data.pending and restored.current.size()==4)
	Paths.cleanup(folder)
	# Audio releases on a wall clock even with --fixed-fps.
	var until:=Time.get_ticks_msec()+600
	while Time.get_ticks_msec()<until:
		await process_frame
	print("PASS responsive commits, duplicate input, disconnect, failed lock/ack, F2 and shutdown recovery")
	print("NOVA_TEST_DONE round_save")
	quit()
