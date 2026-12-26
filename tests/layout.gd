extends "res://tests/ui_test.gd"

const App=preload("res://scripts/app.gd")
const Store=preload("res://scripts/event_store.gd")
var app:=App.new()
var review:="--review" in OS.get_cmdline_user_args()

func _initialize():
	run.call_deferred()

func snap(tag:String):
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	if "--stills" in OS.get_cmdline_user_args() and tag=="mixer":
		assert(root.get_texture().get_image().save_png("res://preview/stage-settings.png")==OK)
	if review:
		var shot:=root.get_texture().get_image()
		assert(shot.save_png(Paths.review("layout-"+tag))==OK)
		print(tag," ",shot.get_size()," canvas ",root.get_visible_rect().size)

func check_mixer():
	var stage:=app.stage
	var mixer:=stage.hud.mixer
	assert(stage.hud.hit(Vector2(1472,987)).is_empty())
	var speaker:=mixer.speaker.get_global_rect().get_center()
	assert(speaker.is_equal_approx(Vector2(1748,76)))
	click_at(speaker)
	assert(app.music.muted and not mixer.panel.visible)
	click_at(mixer.expand.get_global_rect().get_center())
	assert(mixer.panel.visible)
	var choices:=mixer.motion_buttons
	var initial:=stage.motion
	assert(choices.size()==stage.Motion.NAMES.size() and choices[initial].button_pressed)
	for i in choices.size():
		assert(mixer.panel.get_global_rect().encloses(choices[i].get_global_rect()))
		click_at(choices[i].get_global_rect().get_center())
		assert(stage.motion==i and choices[i].button_pressed and mixer.panel.visible)
	stage.command("motion_back")
	await snap("animation")
	assert(choices[stage.motion].button_pressed and not choices[-1].button_pressed)
	click_at(choices[initial].get_global_rect().get_center())
	assert(stage.motion==initial)
	click_at(mixer.switches.sfx.get_global_rect().get_center())
	click_at(mixer.sliders.music.get_global_rect().get_center())
	assert(app.music.settings.music_volume==50 and app.music.settings.sfx_volume==80)
	assert(app.music.muted and not app.music.settings.sfx_enabled)
	await snap("mixer-muted")
	click_at(speaker)
	assert(not app.music.muted and stage.sound.muted and app.music.music_on())
	click_at(mixer.switches.music.get_global_rect().get_center())
	click_at(mixer.switches.sfx.get_global_rect().get_center())
	assert(not stage.sound.muted and app.music.paused)
	click_at(mixer.sliders.sfx.get_global_rect().get_center())
	assert(app.music.settings.sfx_volume==50)
	app.command("music")
	app.command("music_down")
	assert(mixer.sliders.music.value==45 and mixer.sliders.sfx.value==50)
	await snap("mixer")
	click_at(stage.hud.PRIMARY.get_center())
	assert(not mixer.panel.visible and stage.idle())
	print("PASS animation selection, one-click mute, live switches, slider input, sync and click-away protection")

func check_load_recovery():
	var event:=App.Stage.Session.new(app.store)
	var people:=app.desk.sample_people.slice(0,4)
	assert(event.create("准备中断",people,App.Stage.Session.defaults(4),true)=="")
	assert(event.draw()=="")
	var winners:=event.current.duplicate(true)
	for failure in ["cancel","readback","timeout"]:
		app.play(event)
		assert(app.stage.pending_replay and not app.stage.galaxy.ready_for_show)
		match failure:
			"cancel": app.stage.command("console")
			"readback": app.stage.galaxy.atlas_failed.emit()
			"timeout": app.stage._process(app.stage.LOAD_TIMEOUT)
		assert(app.stage.leaving)
		await process_frame
		await process_frame
		assert(not app.stage and app.desk.visible)
		assert(event.data.pending and event.current==winners)
		if failure!="cancel":
			assert(app.desk.toast.visible and app.desk.toast.text.contains("图集"))

func run():
	var wide:=Vector2i(3440,1351) if review else Vector2i(1376,540)
	root.borderless=true
	root.size=Vector2i(1440,810)
	var test_dir:=Paths.temp("layout")
	app.quality=App.Quality.new(test_dir.path_join("quality.cfg"))
	app.music.library=App.Music.Library.new(test_dir.path_join("music"))
	app.store=Store.new(test_dir)
	root.add_child(app)
	await process_frame
	app.desk.request_start(true)
	var stage:=app.stage
	while not stage.galaxy.ready_for_show:
		await process_frame
	stage.samples_only=true
	stage.preview_mouse=Vector2.ZERO
	await snap("idle")
	await check_mixer()
	for key in stage.hud.Art.ICONS:
		var image:=stage.hud.Art.texture(key).get_image()
		assert(image.has_mipmaps() and image.get_used_rect().has_area(),key)
	stage.command("gallery")
	var gallery:=stage.collection
	gallery.sheet=10
	gallery.refresh()
	for i in 20:
		await process_frame
	for resolution in [Vector2i(1440,810),wide,Vector2i(1280,960)]:
		root.size=resolution
		await snap("gallery-%d"%resolution.x)
		var canvas:=root.get_visible_rect().size
		var hud:=stage.hud
		assert(hud.position.is_equal_approx((canvas-Vector2(1920,1080))*.5))
		assert(stage.lens_rect.size==canvas)
		var right_edge:=Vector2(canvas.x-hud.position.x,76)
		assert(hud.hit(right_edge-Vector2(152,0))=="gallery")
		assert(hud.hit(right_edge-Vector2(364,0))=="style")
		assert(hud.hit(right_edge-Vector2(576,0))=="compare")
		for i in 4:
			var center:=gallery.slot(i)
			var screen:=stage.galaxy.camera.unproject_position(gallery.cards[i].global_position)
			assert(absf(screen.x-center.x-hud.position.x)<1.,str(screen," vs ",center," + ",hud.position))
			assert(gallery.hovered(screen-hud.position)==i)
		if resolution==wide:
			assert(canvas.x>2600 and gallery.slot(0).x<200)
			if review:
				root.size=Vector2i(3440,1440)
				stage.preview_mouse=gallery.slot(1)+Vector2(100,-50)
				for i in 12:
					await process_frame
				await snap("gallery-fullscreen")
				stage.preview_mouse=Vector2.ZERO
			stage.command("compare")
			for i in 18:
				await process_frame
			await snap("compare")
			stage.command("close")
			stage.command("close")
			await snap("wide")
			var mixer:=hud.mixer
			var speaker:=mixer.speaker.get_global_rect().get_center()
			assert(is_equal_approx(speaker.x,root.get_visible_rect().size.x-172))
			click_at(mixer.expand.get_global_rect().get_center())
			assert(mixer.panel.visible)
			stage.command("gallery")
			for i in 18:
				await process_frame
			assert(not mixer.visible and not mixer.panel.visible)
	stage.command("close")
	stage.command("console")
	await process_frame
	root.size=wide
	await snap("desk")
	assert(app.desk.content.get_global_rect().get_center().is_equal_approx(root.get_visible_rect().get_center()))
	app.desk.customize()
	await snap("modal")
	assert(app.desk.modal.get_global_rect()==app.desk.content.get_global_rect())
	app.desk.close_modal()
	await check_load_recovery()
	assert(app.music.cue==App.Music.Cue.OFF)
	await create_timer(.8).timeout
	for player in app.music.players:
		assert(not player.playing and not player.stream)
	# The mixer releases playback in real time, even under --fixed-fps.
	var until:=Time.get_ticks_msec()+600
	while Time.get_ticks_msec()<until:
		await process_frame
	print("PASS stage, toolbar, card positions and desk after aspect changes")
	print("NOVA_TEST_DONE layout")
	quit()
