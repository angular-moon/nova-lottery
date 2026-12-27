extends "res://tests/ui_test.gd"

const App=preload("res://scripts/app.gd")
const Projector=preload("res://scripts/projector.gd")
const Page=preload("res://scripts/phone_page.gd")
const Pool=preload("res://scripts/draw_pool.gd")
var app:App
var desk
var output:Projector
var paired_url:String
var paired_code:String

func _initialize():
	run.call_deferred()

func snap(tag:String,viewport:Viewport):
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	if "--stills" in OS.get_cmdline_user_args() and tag in ["setup","standby","host","audience","winning","directing"]:
		var shot:=viewport.get_texture().get_image()
		assert(shot.save_png("res://preview/show-"+tag+".png")==OK)
	if "--review" in OS.get_cmdline_user_args():
		assert(viewport.get_texture().get_image().save_png(Paths.review("show-"+tag))==OK)

func remote(action:String,rev:="",expected:=200) -> Dictionary:
	var peer:=StreamPeerTCP.new()
	var url:=paired_url.trim_prefix("http://").trim_suffix("/")
	assert(peer.connect_to_host("127.0.0.1",url.get_slice(":",1).to_int())==OK)
	while peer.get_status()==StreamPeerTCP.STATUS_CONNECTING:
		peer.poll()
		await process_frame
	var request:="GET /state" if not action else "POST /command"
	var body:="" if not action else JSON.stringify({"action":action,"revision":rev})
	request+=" HTTP/1.1\r\nHost: "+url+"\r\nX-Nova-Key: "+paired_code+"\r\n"
	request+="Content-Length: %d\r\n\r\n"%body.length()+body
	assert(peer.put_data(request.to_utf8_buffer())==OK)
	var raw:=PackedByteArray()
	for i in 60:
		await process_frame
		peer.poll()
		if peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
			break
		var n:=peer.get_available_bytes()
		if n:
			raw.append_array(peer.get_data(n)[1])
		if raw.size()>0:
			break
	var response:=raw.get_string_from_utf8()
	assert(response.begins_with("HTTP/1.1 %d "%expected),action+" "+str(expected))
	var data:Dictionary=JSON.parse_string(response.get_slice("\r\n\r\n",1))
	assert(not data.has("people") and not data.has("winner"))
	return data

func check_desk_pairing():
	assert(not app.stage and desk.visible)
	assert(app.phone.url==paired_url and app.phone.code==paired_code)
	var paused:=await remote("")
	assert(paused.phase=="paused" and not paused.available and not paused.title and not paused.prize)
	await remote("start",paused.revision,409)
	await remote("audio",paused.revision,409)

func check_preview_loss(phase:String):
	await press(KEY_F8)
	assert(app.local.visible and app.view==App.View.PREVIEW)
	var before:=app.remote_state()
	assert(before.phase==phase and before.can_preview)
	output.screen.close_requested.emit()
	var age:=app.stage.age
	await press(KEY_SPACE)
	var paused:=await remote("")
	assert(paused.phase=="paused" and app.stage.age==age)
	assert(app.host.visible and not app.local.visible and app.host.start.disabled)
	assert(app.music.cue==App.Music.Cue.OFF and app.awaiting_output())
	await remote("start" if phase=="idle" else "lock",paused.revision,409)
	await remote("preview",before.revision,409)
	await press(KEY_F8)
	var takeover:=await remote("")
	assert(takeover.phase==phase and not takeover.projected and not takeover.can_preview)
	assert(app.view==App.View.TAKEOVER and app.local.visible)
	await remote("preview",takeover.revision,409)
	assert(app.local.visible and not app.awaiting_output())
	await press(KEY_F8)
	assert(app.awaiting_output() and app.remote_state().phase=="paused")
	app.settings()
	app.setup.choose(Projector.WINDOWED)
	app.setup.dismiss()
	assert(app.view==App.View.DESK and app.remote_state().phase==phase)

func check_clock():
	var stage:=app.stage
	stage.sound.muted=true
	stage.pool.prize=0
	stage.command("draw")
	for i in 5:
		stage._process(.1)
	assert(stage.can_draw() and is_equal_approx(stage.age,.5))
	stage.command("draw")
	var ids:=stage.session.current.duplicate(true)
	for fps in [10,15,24,60]:
		if stage.done():
			stage.reveal()
		var duration:=0.
		while not stage.done() and duration<10.:
			var step:=1./float(fps)
			if fps==24 and duration>=3. and duration<3.2:
				step=.4
			stage._process(step)
			duration+=step
		var expected:float=stage.Grades.INTRO[0]+stage.Grades.REVEAL[0]
		assert(stage.done() and absf(duration-expected)<=1./fps+.001,str([fps,duration]))
		assert(stage.session.current==ids and stage.session.data.pending)

func run():
	app=App.new()
	var test_dir:=Paths.temp("projection")
	app.quality=App.Quality.new(test_dir.path_join("quality.cfg"))
	app.music.library=App.Music.Library.new(test_dir.path_join("music"))
	app.store=preload("res://scripts/event_store.gd").new(test_dir)
	root.add_child(app)
	await process_frame
	desk=app.desk
	output=app.output
	assert(not app.phone.url and not output.screen)
	assert(not output.select(root.current_screen))
	desk.output_button.pressed.emit()
	assert(app.setup.visible and not desk.visible)
	if "--stills" in OS.get_cmdline_user_args():
		app.setup.networks=["192.168.1.103"]
		app.setup.display()
		await snap("setup",root)
	app.setup.choose(Projector.WINDOWED)
	await snap("standby",output.screen)
	assert(app.music.cue==App.Music.Cue.STANDBY)
	assert(not output.screen.is_embedded() and output.slate.visible)
	var dbl:=InputEventMouseButton.new()
	dbl.pressed=true
	dbl.double_click=true
	dbl.button_index=MOUSE_BUTTON_LEFT
	output.screen.window_input.emit(dbl)
	await process_frame
	assert(output.fullscreen() and root.mode==Window.MODE_WINDOWED)
	var escape:=InputEventKey.new()
	escape.pressed=true
	escape.keycode=KEY_ESCAPE
	output.screen.window_input.emit(escape)
	await process_frame
	assert(not output.fullscreen())
	assert(app.phone.start("127.0.0.1",Page.html(),app.remote_state,app.remote_action)=="")
	# A paired browser keeps its original address and key across stage changes.
	paired_url=app.phone.url
	paired_code=app.phone.code
	app.setup.display()
	assert((await remote("")).phase=="paused")
	# Keep pairing credentials out of test captures.
	app.setup.dismiss()
	desk.people=Pool.new().people.slice(0,48)
	desk.prizes[3].gift="无线降噪耳机"
	desk.prizes[3].quota=4
	desk.prizes[2].allow_repeat=true
	desk.prizes[2].motion=app.Stage.Motion.METEOR
	desk.event_title="星耀之夜 · 星光派对"
	desk.brand.name="星辉"
	desk.brand.message="欢迎各位来宾"
	desk.brand.logo=Projector.Brand.default_icon().save_png_to_buffer()
	desk.request_start(true)
	while not app.stage.galaxy.ready_for_show:
		await process_frame
	assert(app.host and app.stage.clean and app.stage.projected)
	assert(app.stage.hud.hit()=="")
	await snap("host",root)
	await snap("audience",output.screen)
	assert(output.image.texture==output.feed.get_texture() and not output.slate.visible)
	var initial_size:=output.screen.size
	output.screen.size=Vector2i(1240,500)
	await snap("ultrawide",output.screen)
	var canvas:=output.screen.get_visible_rect()
	assert(canvas.size.x>2500 and output.image.get_rect()==canvas)
	assert(output.feed.get_visible_rect()==canvas and app.stage.lens_rect.size==canvas.size)
	assert(output.slate.get_child(0).get_rect().get_center().is_equal_approx(canvas.get_center()))
	assert(app.host.preview.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	output.screen.size=Vector2i(1024,240)
	await snap("panorama",output.screen)
	assert(output.feed.size.x<=3840 and output.feed.get_visible_rect()==output.screen.get_visible_rect())
	assert(app.stage.lens_rect.size==output.screen.get_visible_rect().size)
	output.screen.size=initial_size
	await process_frame
	await check_preview_loss("idle")
	var s:=await remote("")
	assert(s.phase=="idle" and s.count==4 and s.rehearsal)
	assert(s.motion=="星轨汇聚" and not app.host.motion.disabled)
	var old_motion:String=s.revision
	s=await remote("motion",old_motion)
	assert(s.motion=="双星螺旋" and app.stage.motion==1)
	await remote("motion",old_motion,409)
	await remote("start",old_motion,409)
	assert(app.stage.idle() and app.stage.motion==1)
	app.host.motion.pressed.emit()
	await press(KEY_A)
	s=await remote("")
	assert(s.motion=="新星迸发" and app.stage.motion==3)
	assert(s.audio_available and s.music_enabled and s.music_title=="待场音乐")
	assert(not s.music_paused and not s.voice_priority and s.music_volume==35)
	assert(s.sfx_enabled and s.sfx_volume==80)
	s=await remote("sfx",s.revision)
	assert(not s.sfx_enabled and app.stage.sound.muted and not s.muted)
	s=await remote("sfx_down",s.revision)
	assert(s.sfx_volume==75 and s.music_volume==35,str([s.sfx_volume,s.music_volume]))
	await process_frame
	assert(app.host.sfx_volume.text=="75%",app.host.sfx_volume.text)
	app.host.mute.pressed.emit()
	app.host.sfx_louder.pressed.emit()
	await press(KEY_M)
	assert(app.stage.sound.muted and not app.music.muted)
	app.host.sfx.pressed.emit()
	s=await remote("")
	assert(s.sfx_volume==80 and s.sfx_enabled and not app.stage.sound.muted)
	var old_mix:String=s.revision
	s=await remote("voice",s.revision)
	assert(s.voice_priority and app.music.voice_priority)
	await remote("voice",old_mix,409)
	s=await remote("music_down",s.revision)
	assert(s.music_volume==30)
	await press(KEY_EQUAL)
	assert(app.music.settings.music_volume==35)
	s=app.remote_state()
	assert(output.title==desk.event_title and s.brand==desk.brand.name and output.brand.message==desk.brand.message)
	assert(s.logo.begins_with("data:image/png;base64,"))
	assert(not s.can_history and s.can_cover and s.total==0)
	await remote("history",s.revision,409)
	s=await remote("fullscreen",s.revision)
	assert(s.fullscreen and output.fullscreen())
	await press(KEY_F10)
	assert(not output.fullscreen())
	s=await remote("preview",app.remote_state().revision)
	assert(s.preview and app.local.visible)
	s=await remote("preview",s.revision)
	assert(not s.preview and app.host.visible)
	var old:String=s.revision
	await press(KEY_LEFT)
	assert(app.stage.pool.prize==2 and app.remote_state().motion=="流星飞雨")
	await remote("start",old,409)
	s=await remote("next",app.remote_state().revision)
	assert(s.grade=="SR" and s.motion=="星轨汇聚")
	app.host.cover.pressed.emit()
	assert(output.slate.visible and app.remote_state().phase=="covered")
	await remote("motion",app.remote_state().revision,409)
	s=await remote("audio",app.remote_state().revision)
	assert(s.muted and app.stage.sound.muted and AudioServer.is_bus_mute(0))
	await press(KEY_M)
	assert(not app.stage.sound.muted and not app.music.muted)
	s=await remote("music",app.remote_state().revision)
	assert(s.music_paused)
	await press(KEY_B)
	assert(not app.music.paused)
	await snap("custom-slate",output.screen)
	await press(KEY_SPACE)
	assert(app.stage.idle())
	await remote("start",app.remote_state().revision,409)
	s=await remote("cover",app.remote_state().revision)
	assert(s.phase=="idle" and not output.slate.visible)
	s=await remote("start",app.remote_state().revision)
	assert(s.phase=="spin")
	await check_preview_loss("spin")
	s=app.remote_state()
	await remote("motion",s.revision,409)
	assert(app.host.motion.disabled and app.stage.motion==app.Stage.Motion.ORBIT)
	assert(app.music.cue==App.Music.Cue.DRAWING and s.voice_priority)
	await press(KEY_V)
	assert(not app.music.voice_priority)
	await remote("cover",s.revision,409)
	await remote("start",old,409)
	await press(KEY_ESCAPE)
	assert(app.stage.idle())
	app.host.start.pressed.emit()
	assert(app.stage.state==app.stage.Mode.SPIN)
	assert(not app.remote_state().available)
	app.stage.command("draw")
	assert(app.stage.state==app.stage.Mode.SPIN)
	while not app.remote_state().available:
		await process_frame
	s=await remote("lock",app.remote_state().revision)
	assert(s.phase=="reveal")
	assert(app.music.cue==App.Music.Cue.REVEAL)
	var ids:=app.stage.session.current.duplicate(true)
	assert(ids.size()==4)
	output.screen.close_requested.emit()
	var age:=app.stage.age
	for i in 5:
		await process_frame
	assert(app.stage.age==age and app.remote_state().phase=="paused")
	assert(app.music.cue==App.Music.Cue.OFF)
	app.settings()
	app.setup.choose(Projector.WINDOWED)
	app.setup.dismiss()
	await check_preview_loss("reveal")
	while not app.stage.done():
		await process_frame
	assert(app.stage.session.current==ids)
	await snap("winning",output.screen)
	assert(app.music.cue==App.Music.Cue.VICTORY)
	await snap("directing",root)
	await press(KEY_H)
	assert(app.stage.collection.history and app.remote_state().phase=="history")
	s=await remote("")
	assert(s.page==1 and s.pages==1 and not s.can_next and not s.available)
	assert(app.music.cue==App.Music.Cue.HISTORY)
	s=await remote("audio",s.revision)
	assert(s.muted)
	s=await remote("audio",s.revision)
	assert(not s.muted)
	await remote("next",s.revision,409)
	await remote("advance",s.revision,409)
	s=await remote("history",s.revision)
	assert(not app.stage.collection.gallery)
	await press(KEY_F8)
	assert(app.local.visible)
	await press(KEY_F8)
	assert(app.host.visible and not app.local.visible)
	s=await remote("advance",app.remote_state().revision)
	assert(s.phase=="reset")
	while not app.stage.idle():
		if app.stage.galaxy.streams.visible:
			assert(app.stage.pool.prize==2 and app.stage.galaxy.roster.size()==48)
		await process_frame
	assert(app.stage.pool.prize==2 and app.stage.pool.remaining.size()==48)
	assert(app.remote_state().motion=="流星飞雨" and app.stage.galaxy.motion==app.Stage.Motion.METEOR)
	assert(app.stage.galaxy.roster.size()==48 and app.remote_state().count==2)
	await remote("next",app.remote_state().revision)
	assert(app.stage.pool.prize==3 and app.stage.galaxy.roster.size()==44)
	assert(app.remote_state().motion=="星轨汇聚")
	s=await remote("prev",app.remote_state().revision)
	assert(s.motion=="流星飞雨")
	s=await remote("start",s.revision)
	while not app.remote_state().available:
		await process_frame
	s=await remote("lock",s.revision)
	while not app.stage.done():
		await process_frame
	s=await remote("history",app.remote_state().revision)
	assert(s.pages==2 and s.can_next and not s.can_prev)
	s=await remote("next",s.revision)
	assert(s.page==2 and not s.can_next and s.can_prev and app.stage.collection.page==1)
	s=await remote("cover",s.revision)
	assert(s.phase=="covered" and not s.can_history)
	s=await remote("cover",s.revision)
	assert(s.phase=="history" and s.page==2)
	s=await remote("prev",s.revision)
	assert(s.page==1)
	s=await remote("history",s.revision)
	assert(s.phase=="win" and s.can_exit)
	assert((await remote("console",s.revision)).phase=="paused")
	await process_frame
	assert(not app.host and output.slate.visible and not output.image.texture)
	await check_desk_pairing()
	assert(app.music.cue==App.Music.Cue.STANDBY)
	print("PASS audience window, shared preview, HTTP/keyboard controls, stale click, curtain, disconnect, replay and paired return")
	app.settings()
	app.setup.choose(Projector.CLEAN)
	assert(not output.screen)
	app.setup.dismiss()
	desk.prizes.append({"name":"幸运星","gift":"特别礼","quota":1,"batch":1,"tier":3,"tags":desk.people[0].tags,"match_all":true})
	desk.default_motion=app.Stage.Motion.HELIX
	desk.prizes[4].motion=app.Stage.Motion.NOVA
	desk.request_start(true)
	while not app.stage.galaxy.ready_for_show:
		await process_frame
	assert(app.stage.clean and not app.host)
	var before_theme_change:=await remote("")
	assert(before_theme_change.phase=="idle" and before_theme_change.available)
	await press(KEY_M)
	assert(app.music.muted and app.stage.sound.muted)
	await press(KEY_M)
	assert(not app.music.muted and not app.stage.sound.muted)
	assert(app.stage.pool.prize==4 and app.remote_state().grade=="SR")
	assert(app.remote_state().motion=="新星迸发")
	assert(app.stage.galaxy.roster.size()==desk.people.filter(func(p):return desk.people[0].tags.all(func(tag):return tag in p.tags)).size())
	await press(KEY_F8)
	assert(not app.stage.clean)
	await press(KEY_F8)
	assert(app.stage.clean)
	await press(KEY_SPACE)
	var rev:String=app.remote_state().revision
	s=await remote("cancel",rev)
	assert(s.phase=="idle" and app.stage.idle())
	assert((await remote("start",s.revision)).phase=="spin")
	while not app.remote_state().available:
		await process_frame
	assert(app.remote_action("lock",app.remote_state().revision))
	while not app.stage.done():
		await process_frame
	assert(app.stage.collection.prize.tier==3 and app.stage.pool.records[0].rank==4)
	assert(app.remote_action("history",app.remote_state().revision))
	assert(app.stage.collection.cards[0].tier==3)
	assert(app.remote_action("history",app.remote_state().revision))
	while not app.remote_state().available:
		await process_frame
	assert(app.remote_action("advance",app.remote_state().revision))
	while not app.stage.idle():
		await process_frame
	assert(app.stage.pool.prize==3 and app.stage.galaxy.roster.size()==47)
	assert(app.remote_state().grade=="SR" and app.remote_state().motion=="双星螺旋")
	check_clock()
	await press(KEY_F2)
	await process_frame
	assert(app.desk.visible and not app.stage and not app.store.list_events())
	await check_desk_pairing()
	desk.set_role_theme(App.Desk.Portraits.FANREN)
	desk.request_start(true)
	while not app.stage.galaxy.ready_for_show:
		await process_frame
	s=await remote("")
	assert(s.phase=="idle" and app.stage.library.fanren)
	await remote("start",before_theme_change.revision,409)
	assert((await remote("start",s.revision)).phase=="spin")
	await press(KEY_ESCAPE)
	await press(KEY_F2)
	await check_desk_pairing()
	app.settings()
	app.setup.stop_phone()
	assert(not app.phone.url and not app.phone.code and not app.phone.connected_recently())
	app.setup.dismiss()
	print("PASS paired F2 return, paused controls, theme change, automatic resume and explicit stop")
	assert(app.music.cue==App.Music.Cue.OFF)
	await create_timer(.8).timeout
	for player in app.music.players:
		assert(not player.playing and not player.stream)
	# --fixed-fps accelerates the tree but audio playback is released in real time.
	var until:=Time.get_ticks_msec()+600
	while Time.get_ticks_msec()<until:
		await process_frame
	print("PASS single-screen clean switch, original interaction, rehearsal isolation")
	print("NOVA_TEST_DONE projection")
	quit()
