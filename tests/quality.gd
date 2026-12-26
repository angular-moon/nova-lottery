extends "res://tests/ui_test.gd"

const App=preload("res://scripts/app.gd")
const Store=preload("res://scripts/event_store.gd")
const Quality=preload("res://scripts/quality.gd")
var app:=App.new()
var directory:=Paths.temp("stage-quality")
var config:=directory.path_join("quality.cfg")

func _initialize():
	run.call_deferred()

func choose(label:String):
	for button in app.setup.content.find_children("*","Button",true,false):
		if button.text==label:
			click_at(button.get_global_rect().get_center())
			return
	assert(false,"Missing quality choice "+label)

func snap(tag:String):
	for i in 4:
		await process_frame
	if "--review" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(Paths.review("quality-"+tag))==OK)

func check_live_quality(original:float):
	var stage:=app.stage
	var mixer:=stage.hud.mixer
	var expand:=mixer.expand.get_global_rect().get_center()
	click_at(expand)
	var buttons:=mixer.quality_buttons
	assert(mixer.panel.visible and buttons.size()==2 and buttons[1].button_pressed)
	for button in buttons:
		assert(mixer.panel.get_global_rect().encloses(button.get_global_rect()))
	click_at(buttons[0].get_global_rect().get_center())
	assert(stage.idle() and buttons[0].button_pressed and not buttons[1].button_pressed)
	assert(root.scaling_3d_scale==original and not Quality.new(config).smooth)
	await press(KEY_ESCAPE)
	await press(KEY_SPACE)
	click_at(expand)
	assert(mixer.panel.visible and buttons[0].button_pressed and mixer.motion_buttons[0].disabled)
	var before:=stage.session.data.duplicate(true)
	var audio:=app.music.settings.duplicate(true)
	var motion:=stage.motion
	click_at(buttons[1].get_global_rect().get_center())
	await snap("live")
	assert(mixer.panel.visible and buttons[1].button_pressed and not buttons[0].button_pressed)
	assert(is_equal_approx(root.scaling_3d_scale,2./3.) and Quality.new(config).smooth)
	assert(stage.state==App.Stage.Mode.SPIN and stage.session.data==before)
	assert(stage.motion==motion and mixer.motion_buttons[0].disabled)
	assert(app.music.settings==audio and app.music.cue==App.Music.Cue.DRAWING)
	await press(KEY_ESCAPE)
	assert(not mixer.panel.visible and stage.state==App.Stage.Mode.SPIN)
	await press(KEY_ESCAPE)
	assert(stage.idle())

func run():
	assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(directory))==OK)
	assert(not Quality.new(config).smooth)
	var file:=FileAccess.open(config,FileAccess.WRITE)
	assert(file.store_string("broken"))
	file.close()
	app.quality=Quality.new(config)
	assert(not app.quality.smooth)
	var unavailable:=Quality.new(config.path_join("unwritable"))
	assert(unavailable.select(true) and unavailable.smooth)
	root.size=Vector2i(1440,810)
	app.music.library=App.Music.Library.new(directory.path_join("music"))
	app.store=Store.new(directory.path_join("events"))
	root.add_child(app)
	await process_frame
	app.music.settings.enabled=false
	app.desk.people=app.desk.sample_people.slice(0,48)
	app.desk.output_button.pressed.emit()
	app.setup.networks=["192.0.2.42"]
	choose("流畅")
	assert(app.quality.smooth and Quality.new(config).smooth)
	await snap("settings")
	app.setup.dismiss()
	var original:=root.scaling_3d_scale
	app.desk.request_start(true)
	while not app.stage.galaxy.ready_for_show:
		await process_frame
	assert(is_equal_approx(root.scaling_3d_scale,2./3.))
	assert(app.stage.lens_rect.size==root.get_visible_rect().size)
	await snap("single")
	await check_live_quality(original)
	await press(KEY_F2)
	assert(not app.stage and root.scaling_3d_scale==original)
	app.settings()
	app.setup.choose(App.Projector.WINDOWED)
	app.setup.dismiss()
	app.desk.request_start(true)
	while not app.stage.galaxy.ready_for_show:
		await process_frame
	var view:=app.output.feed
	assert(view and view==app.stage.get_viewport() and root.scaling_3d_scale==original)
	assert(is_equal_approx(view.scaling_3d_scale,2./3.))
	view.size=Vector2i(3840,2160)
	assert(is_equal_approx(view.scaling_3d_scale,.5))
	app.output.fit_feed()
	var canvas:=view.get_visible_rect()
	var stage_data:=app.stage.session.data.duplicate(true)
	app.settings()
	choose("原画")
	assert(not app.quality.smooth and not Quality.new(config).smooth)
	assert(is_equal_approx(view.scaling_3d_scale,1.))
	choose("流畅")
	assert(is_equal_approx(view.scaling_3d_scale,2./3.))
	assert(view.get_visible_rect()==canvas and app.stage.lens_rect.size==canvas.size)
	assert(app.stage.session.data==stage_data)
	app.setup.dismiss()
	app.output.screen.close_requested.emit()
	await press(KEY_F8)
	assert(app.view==App.View.TAKEOVER and app.output.feed==view)
	assert(is_equal_approx(view.scaling_3d_scale,2./3.))
	await press(KEY_F2)
	await process_frame
	assert(not app.stage and not app.quality.changed.has_connections())
	assert(root.scaling_3d_scale==original)
	Paths.cleanup(directory)
	print("PASS live quality during a draw, saved preference, single-screen, projection, resize and takeover")
	print("NOVA_TEST_DONE quality")
	quit()
