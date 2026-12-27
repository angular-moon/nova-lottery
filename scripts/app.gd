extends Node

const Desk=preload("res://scripts/console.gd")
const Stage=preload("res://scripts/stage.gd")
const Projector=preload("res://scripts/projector.gd")
const Presenter=preload("res://scripts/presenter.gd")
const Setup=preload("res://scripts/output_setup.gd")
const Server=preload("res://scripts/phone_server.gd")
const Music=preload("res://scripts/music_manager.gd")
const MusicSetup=preload("res://scripts/music_setup.gd")
const Quality=preload("res://scripts/quality.gd")
var quality:=Quality.new()
var assets:=preload("res://scripts/stage_assets.gd").new()
var music:=Music.new()
var music_setup:MusicSetup
var desk:Desk
var stage:Stage
var operator_layer:=CanvasLayer.new()
var store:=preload("res://scripts/event_store.gd").new()
var output:Projector
var setup:Setup
var phone:Server
var host:Presenter
var local:TextureRect
# Zooming a live preview must never authorize a takeover after a disconnect.
enum View { DESK, PREVIEW, TAKEOVER }
var view:=View.DESK
var generation:=0
var updating:=false
var phone_logo:=""

func _ready():
	if DisplayServer.get_name()=="headless" and "--verify-release" in OS.get_cmdline_user_args():
		if not preload("res://scripts/release_check.gd").prepare(self):
			get_tree().quit(1)
			return
	get_window().title="NOVA  ·  星耀盛典"
	add_child(music)
	music.mix_changed.connect(sync_mix)
	if "--demo" in OS.get_cmdline_user_args():
		# A headless demo has no live audio output.
		if DisplayServer.get_name()=="headless":
			music.settings.enabled=false
		operator_layer.free()
		new_stage()
		add_child(stage)
		return
	operator_layer.layer=9
	add_child(operator_layer)
	output=Projector.new()
	add_child(output)
	output.lost.connect(output_lost)
	output.fullscreen_changed.connect(func():
		generation+=1
		if setup.visible:
			setup.display())
	phone=Server.new()
	add_child(phone)
	desk=Desk.new()
	desk.store=store
	desk.identity_changed.connect(output.set_identity)
	desk.identity_changed.connect(_keep_active_roster)
	desk.launch.connect(play)
	desk.outputs_requested.connect(settings)
	desk.music_requested.connect(open_music)
	operator_layer.add_child(desk)
	setup=Setup.new()
	setup.app=self
	setup.closed.connect(close_settings)
	operator_layer.add_child(setup)
	music_setup=MusicSetup.new()
	music_setup.music=music
	music_setup.closed.connect(close_settings)
	operator_layer.add_child(music_setup)
	if music.library.issue:
		desk.notify(music.library.issue)
	# A preview launch always starts a fresh, unsaved virtual rehearsal.
	if "--preview-fanren" in OS.get_cmdline_user_args():
		desk.new_draft()
		desk.set_role_theme(Desk.Portraits.FANREN)
		desk.request_start(true)
		if stage:
			stage.collection.open()

func _keep_active_roster(_title:String,_brand:Dictionary):
	var roster:Array=desk.current.data.people if desk.current else desk.people
	assets.keep_roster(roster if roster else desk.sample_people)

func new_stage():
	stage=Stage.new()
	assets.attach(stage)
	stage.ready.connect(quality.attach.bind(stage))
	stage.hud.mixer.quality=quality
	stage.hud.mixer.manager=music
	stage.sound.muted=music.muted or not music.settings.sfx_enabled
	stage.mute_requested.connect(command.bind("audio"))
	stage.ready.connect(sync_music)
	stage.phase_changed.connect(sync_music)
	stage.collection.view_changed.connect(sync_music)

func sync_mix():
	generation+=1
	# Discard muted one-shots so their tails cannot return on unmute.
	if stage and stage.sound.muted!=(music.muted or not music.settings.sfx_enabled):
		stage.sound.toggle()

func open_music():
	if stage or setup.visible or desk.modal or desk.filebox:
		return
	desk.hide()
	music_setup.open(desk.current.data.brand if desk.current else desk.brand)

# The audience curtain takes precedence over the underlying draw or history.
# Keep a disconnected, frozen show silent until the operator takes over.
func music_cue() -> Music.Cue:
	if not stage:
		return Music.Cue.STANDBY if output and output.screen else Music.Cue.OFF
	if stage.process_mode==Node.PROCESS_MODE_DISABLED:
		return Music.Cue.OFF
	if output and output.covered:
		return Music.Cue.STANDBY
	if stage.collection.gallery:
		return Music.Cue.HISTORY
	if stage.pending_replay:
		return Music.Cue.REVEAL
	match stage.state:
		Stage.Mode.SPIN: return Music.Cue.DRAWING
		Stage.Mode.COLLAPSE,Stage.Mode.BURST: return Music.Cue.REVEAL
		Stage.Mode.WIN: return Music.Cue.VICTORY
		_: return Music.Cue.STANDBY

func sync_music():
	music.set_cue(music_cue())

func _exit_tree():
	assets.library.finish_request()

func _process(_dt):
	if not desk:
		return
	if desk.visible and is_instance_valid(desk.output_button):
		assets.library.warm_up()
		var name_:=output.label_for(output.mode)
		if output.mode>=0:
			name_="屏幕 %d"%(output.mode+1)
		desk.output_button.text="投影与遥控    ·    "+("手机已连接" if phone.connected_recently() else name_)
	if updating and stage and not stage.leaving and stage.galaxy.ready_for_show and not output.covered:
		updating=false
		output.refresh()

func settings():
	if setup.visible or desk.modal or desk.filebox:
		return
	generation+=1
	desk.hide()
	if host:
		host.hide()
	setup.open()

func close_settings():
	generation+=1
	if host:
		host.visible=view==View.DESK
	else:
		desk.show()

func play(session):
	if stage:
		return
	generation+=1
	new_stage()
	stage.session=session
	output.set_identity(session.data.title,session.data.brand)
	phone_logo=""
	if output.logo:
		var icon:=output.logo.get_image()
		var scale:=64./maxi(icon.get_width(),icon.get_height())
		icon.resize(maxi(1,roundi(icon.get_width()*scale)),maxi(1,roundi(icon.get_height()*scale)))
		phone_logo="data:image/png;base64,"+Marshalls.raw_to_base64(icon.save_png_to_buffer())
	stage.return_requested.connect(finish,CONNECT_DEFERRED)
	desk.hide()
	stage.projected=output.screen!=null
	stage.clean=stage.projected or output.mode==Projector.CLEAN
	if not stage.projected:
		add_child(stage)
		return
	# Render the show once, then sample the same texture in both windows.
	var feed:=SubViewport.new()
	feed.own_world_3d=true
	feed.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	feed.gui_disable_input=true
	add_child(feed)
	output.feed=feed
	feed.add_child(stage)
	stage.set_process_input(false)
	updating=true
	host=Presenter.new()
	host.stage=stage
	host.app=self
	operator_layer.add_child(host)
	local=TextureRect.new()
	local.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	local.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	local.texture=feed.get_texture()
	local.mouse_filter=Control.MOUSE_FILTER_IGNORE
	local.hide()
	operator_layer.add_child(local)
	local.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# A monitor with a different aspect still shows the complete audience frame.
	var backdrop:=Desk.Art.backdrop()
	backdrop.show_behind_parent=true
	backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	local.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func finish(message:String):
	if not stage:
		return
	# Keep the phone paired. Retire this stage's commands and pause until play().
	generation+=1
	updating=false
	view=View.DESK
	if setup.visible:
		setup.dismiss()
	if host:
		host.hide()
		host.queue_free()
		host=null
		local.hide()
		local.queue_free()
		local=null
		var old:=output.feed
		output.feed=null
		output.covered=false
		output.refresh()
		old.queue_free()
	else:
		output.mode=Projector.CLEAN if stage.clean else Projector.SINGLE
		remove_child(stage)
		stage.queue_free()
	stage=null
	sync_music()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	desk.after_stage(message)
	desk.show()

func output_changed():
	generation+=1
	if stage and output.screen:
		set_view(View.DESK)
		host.toast.hide()
		output.refresh()
	sync_music()

func output_lost():
	generation+=1
	if setup.visible:
		setup.open()
	if host:
		# Freeze the current phase, including a committed but unrevealed round.
		set_view(View.DESK)
		if not setup.visible:
			host.notify("观众窗口已关闭或断开。可重新连接，或按 F8 用本屏接管。")
	elif desk.visible:
		desk.notify("观众窗口已关闭，已切回单屏互动")
	sync_music()

func toggle_cover():
	if not output.screen:
		settings()
		return
	if not stage or not controls().cover:
		return
	output.covered=not output.covered
	generation+=1
	output.refresh()
	sync_music()

func awaiting_output() -> bool:
	return host!=null and not output.screen and view!=View.TAKEOVER

func set_view(next:View):
	view=next
	local.visible=view!=View.DESK
	host.visible=view==View.DESK and not setup.visible
	stage.preview_mouse=Vector2(-1,-1)
	if view==View.TAKEOVER:
		output.covered=false
	stage.process_mode=Node.PROCESS_MODE_DISABLED if awaiting_output() else Node.PROCESS_MODE_INHERIT

func toggle_preview():
	if not local or setup.visible or stage.leaving:
		return
	if view!=View.DESK:
		set_view(View.DESK)
	else:
		set_view(View.PREVIEW if output.screen else View.TAKEOVER)
	generation+=1
	sync_music()

# Recompute at execution as well as display time. A delayed click from any
# controller must obey the same output, gallery and phase constraints.
func controls() -> Dictionary:
	var open:=not setup.visible and not stage.leaving
	var ready:=open and stage.galaxy.ready_for_show and not stage.pending_replay and not awaiting_output()
	var resting:=not stage.saving() and (stage.idle() or stage.done())
	var wall:=stage.collection.history
	var live:=ready and not stage.saving() and not output.covered and (not stage.collection.gallery or wall)
	var switchable:=live and not wall and stage.idle() and stage.session.can_switch()
	var focused:=stage.collection.focus>=0
	var more:=(stage.collection.page+1)*4<stage.pool.records.size()
	return {
		"draw":live and not wall and stage.can_draw(),
		"close":live,
		"motion":live and stage.can_select_motion(),
		"history":live and resting and (wall or not stage.pool.records.is_empty()),
		"prev":switchable or (live and wall and (focused or stage.collection.page>0)),
		"next":switchable or (live and wall and (focused or more)),
		"console":open and resting and not stage.collection.gallery and (stage.idle() or ready),
		"cover":ready and output.screen!=null and resting,
		"preview":ready and view!=View.TAKEOVER,
		"cancel":live and stage.state==Stage.Mode.SPIN
	}

func command(action:String):
	if action in Music.ACTIONS:
		music.command(action)
		if stage and not stage.clean:
			stage.hud.show_mix(music.status_text(action))
		elif not stage and desk.visible:
			desk.notify(music.status_text(action),true)
		return
	if not stage or not stage.session or not controls().get("motion" if action=="motion_back" else action,false):
		return
	stage.command(action)

func _input(event):
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if music_setup and music_setup.visible:
		return
	if not stage:
		var focus:=get_viewport().gui_get_focus_owner()
		if not output.screen or desk.filebox or focus is LineEdit or focus is TextEdit:
			return
	match event.keycode:
		KEY_M:
			# In single-screen mode the stage routes M and the speaker icon together.
			if stage and not host:
				return
			command("audio")
		KEY_B: command("music")
		KEY_V: command("voice")
		KEY_PLUS,KEY_EQUAL,KEY_KP_ADD: command("music_up")
		KEY_MINUS,KEY_KP_SUBTRACT: command("music_down")
		_:
			if host and not setup.visible:
				host_input(event)
			return
	get_viewport().set_input_as_handled()

func host_input(event:InputEventKey):
	match event.keycode:
		KEY_F8: toggle_preview()
		KEY_F10: output.toggle_fullscreen()
		KEY_F11: host.screen_mode()
		KEY_F2: command("console")
		KEY_SPACE,KEY_ENTER: command("draw")
		KEY_LEFT: command("prev")
		KEY_RIGHT: command("next")
		KEY_A: command("motion_back" if event.shift_pressed else "motion")
		KEY_H: command("history")
		KEY_ESCAPE:
			if local.visible and not stage.collection.history and stage.state!=Stage.Mode.SPIN:
				toggle_preview()
			else:
				command("close")
		_: return
	get_viewport().set_input_as_handled()

func remote_state() -> Dictionary:
	var rev:=str(generation)
	if stage:
		rev+="-"+str(stage.control_version)
	var result:={"phase":"paused","revision":rev,"available":false,"switchable":false,"muted":false,
		"title":"","prize":"","gift":"","grade":"","count":0,"rehearsal":false}
	if not stage or stage.leaving or setup.visible or not stage.session:
		return result
	if awaiting_output() or (stage.collection.gallery and not stage.collection.history):
		return result
	if not stage.galaxy.ready_for_show or stage.pending_replay:
		result.phase="loading"
		return result
	var session:=stage.session
	var rank:=stage.pool.prize
	var prize:Dictionary=session.data.prizes[rank]
	result.brand=session.data.brand.name
	result.logo=phone_logo
	result.title=session.data.title
	result.prize=prize.name
	result.gift=prize.gift
	result.grade=Stage.Grades.RARITY[stage.pool.tier]
	result.motion=Stage.Motion.NAMES[stage.motion]
	result.count=session.current.size() if session.data.pending else session.next_count()
	result.rehearsal=session.rehearsal
	result.audio_available=true
	result.muted=music.muted
	result.music_paused=music.paused
	result.voice_priority=music.voice_priority
	result.music_enabled=music.settings.enabled
	result.music_volume=music.settings.music_volume
	result.sfx_enabled=music.settings.sfx_enabled
	result.sfx_volume=music.settings.sfx_volume
	# Only public scene labels go to the phone, never local song names or paths.
	result.music_title=Music.LABELS[music.cue] if music.selected>=0 else ""
	result.awarded=session.counts[rank]
	result.quota=prize.quota
	result.candidates=stage.pool.remaining.size()
	result.total=stage.pool.records.size()
	var allowed:=controls()
	var wall:=stage.collection.history
	result.projected=output.screen!=null
	result.fullscreen=output.fullscreen() if output.screen else get_window().mode==Window.MODE_FULLSCREEN
	result.preview=view==View.PREVIEW if host else stage.clean
	result.can_preview=allowed.preview
	result.can_cover=allowed.cover
	result.can_history=allowed.history
	result.can_exit=result.projected and allowed.console
	if stage.saving():
		result.phase="saving"
		return result
	if output.covered:
		result.phase="covered"
		return result
	if wall:
		result.phase="history"
		result.page=stage.collection.page+1
		result.pages=maxi(1,ceili(result.total/4.))
		result.focus=stage.collection.focus+1
		result.can_prev=allowed.prev
		result.can_next=allowed.next
		return result
	result.available=allowed.draw
	match stage.state:
		Stage.Mode.IDLE:
			result.phase="idle"
			result.switchable=allowed.next
		Stage.Mode.SPIN: result.phase="spin"
		Stage.Mode.WIN: result.phase="win"
		Stage.Mode.RESET: result.phase="reset"
		_: result.phase="reveal"
	return result

func remote_action(action:String,revision:String) -> bool:
	var state:=remote_state()
	if revision!=state.revision or state.phase in ["paused","loading"]:
		return false
	match action:
		"cover":
			if not state.can_cover:
				return false
			toggle_cover()
		"fullscreen":
			if state.projected:
				output.toggle_fullscreen()
			else:
				stage.command("screen")
		"preview":
			if not state.can_preview:
				return false
			if host:
				toggle_preview()
			else:
				stage.clean=not stage.clean
				stage.control_version+=1
		"console":
			if not state.can_exit:
				return false
			command("console")
			return stage.leaving or stage.saving()
		"history":
			if not state.can_history:
				return false
			command(action)
		"motion":
			if state.phase!="idle":
				return false
			command(action)
		"prev","next":
			if state.phase=="history":
				if not state["can_"+action]:
					return false
			elif not state.switchable:
				return false
			command(action)
		"start","lock","advance":
			if not state.available or state.phase!={"start":"idle","lock":"spin","advance":"win"}[action]:
				return false
			command("draw")
		"cancel":
			if state.phase!="spin":
				return false
			command("close")
		_ when action in Music.ACTIONS:
			if not state.audio_available or (action=="voice" and not state.music_enabled):
				return false
			command(action)
		_: return false
	return not stage.leaving
