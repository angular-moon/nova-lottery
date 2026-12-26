extends SceneTree

const App=preload("res://scripts/app.gd")
const Projector=preload("res://scripts/projector.gd")
const Page=preload("res://scripts/phone_page.gd")
const Pool=preload("res://scripts/draw_pool.gd")
var app:App
var desk
var output:Projector

func _initialize():
	run.call_deferred()

func snap(tag:String,viewport:Viewport):
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	if "--stills" in OS.get_cmdline_user_args():
		var shot:=viewport.get_texture().get_image()
		assert(shot.save_png("res://preview/show-"+tag+".png")==OK)

func key(code:Key):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	Input.parse_input_event(e)
	await process_frame
	e.pressed=false
	Input.parse_input_event(e)
	await process_frame

func remote(action:String,rev:="",expected:=200) -> Dictionary:
	var peer:=StreamPeerTCP.new()
	var url:String=app.phone.url.trim_prefix("http://").trim_suffix("/")
	assert(peer.connect_to_host("127.0.0.1",url.get_slice(":",1).to_int())==OK)
	while peer.get_status()==StreamPeerTCP.STATUS_CONNECTING:
		peer.poll()
		await process_frame
	var request:="GET /state" if not action else "POST /command"
	var body:="" if not action else JSON.stringify({"action":action,"revision":rev})
	request+=" HTTP/1.1\r\nHost: "+url+"\r\nX-Nova-Key: "+app.phone.code+"\r\n"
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

func run():
	app=App.new()
	app.store=preload("res://scripts/event_store.gd").new("res://preview/projection-test")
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
	assert(not output.screen.is_embedded() and output.slate.visible)
	assert(app.phone.start("127.0.0.1",Page.html(),app.remote_state,app.remote_action)=="")
	app.setup.display()
	assert((await remote("")).phase=="paused")
	# Keep pairing credentials out of test captures.
	app.setup.dismiss()
	desk.people=Pool.new().people.slice(0,48)
	desk.prizes[3].gift="无线降噪耳机"
	desk.prizes[3].quota=4
	desk.prizes[2].allow_repeat=true
	desk.event_title="星耀之夜 · 年度盛典"
	desk.request_start(true)
	while not app.stage.galaxy.ready_for_show:
		await process_frame
	assert(app.host and app.stage.clean and app.stage.projected)
	assert(app.stage.hud.hit()=="")
	await snap("host",root)
	await snap("audience",output.screen)
	assert(output.image.texture==output.feed.get_texture() and not output.slate.visible)
	var s:=await remote("")
	assert(s.phase=="idle" and s.count==4 and s.rehearsal)
	var old:String=s.revision
	await key(KEY_LEFT)
	assert(app.stage.pool.prize==2)
	await remote("start",old,409)
	s=await remote("next",app.remote_state().revision)
	assert(s.grade=="SR")
	app.host.cover.pressed.emit()
	assert(output.slate.visible and app.remote_state().phase=="paused")
	await key(KEY_SPACE)
	assert(app.stage.idle())
	app.toggle_cover()
	s=await remote("start",app.remote_state().revision)
	assert(s.phase=="spin")
	await remote("start",old,409)
	await key(KEY_ESCAPE)
	assert(app.stage.idle())
	app.host.start.pressed.emit()
	assert(app.stage.state==app.stage.Mode.SPIN)
	for i in 19:
		await process_frame
	s=await remote("lock",app.remote_state().revision)
	assert(s.phase=="reveal")
	var ids:=app.stage.session.current.duplicate(true)
	assert(ids.size()==4)
	output.screen.close_requested.emit()
	var age:=app.stage.age
	for i in 5:
		await process_frame
	assert(app.stage.age==age and app.remote_state().phase=="paused")
	app.settings()
	app.setup.choose(Projector.WINDOWED)
	app.setup.dismiss()
	while not app.stage.done():
		await process_frame
	assert(app.stage.session.current==ids)
	await snap("winning",output.screen)
	await snap("directing",root)
	await key(KEY_H)
	assert(app.stage.collection.history and app.remote_state().phase=="paused")
	await key(KEY_H)
	assert(not app.stage.collection.gallery)
	await key(KEY_F8)
	assert(app.local.visible)
	await key(KEY_F8)
	assert(app.host.visible and not app.local.visible)
	s=await remote("advance",app.remote_state().revision)
	assert(s.phase=="reset")
	while not app.stage.idle():
		await process_frame
	assert(app.stage.pool.prize==2 and app.stage.pool.remaining.size()==48)
	assert(app.stage.galaxy.roster.size()==48 and app.remote_state().count==2)
	await remote("next",app.remote_state().revision)
	assert(app.stage.pool.prize==3 and app.stage.galaxy.roster.size()==44)
	await key(KEY_F2)
	await process_frame
	assert(not app.phone.url and not app.host and output.slate.visible and not output.image.texture)
	print("PASS audience window, shared preview, HTTP/keyboard controls, stale click, curtain, disconnect, replay and revocation")
	app.settings()
	app.setup.choose(Projector.CLEAN)
	assert(not output.screen)
	app.setup.dismiss()
	desk.request_start(true)
	while not app.stage.galaxy.ready_for_show:
		await process_frame
	assert(app.stage.clean and not app.host)
	await key(KEY_F8)
	assert(not app.stage.clean)
	await key(KEY_F8)
	assert(app.stage.clean)
	await key(KEY_SPACE)
	var rev:String=app.remote_state().revision
	assert(app.remote_action("cancel",rev))
	assert(app.stage.idle())
	await key(KEY_F2)
	await process_frame
	assert(app.desk.visible and not app.stage and not app.store.list_events())
	print("PASS single-screen clean switch, original interaction, rehearsal isolation")
	quit()
