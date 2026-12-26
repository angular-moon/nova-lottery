extends Node

const Desk=preload("res://scripts/console.gd")
const Stage=preload("res://scripts/stage.gd")
const Projector=preload("res://scripts/projector.gd")
const Presenter=preload("res://scripts/presenter.gd")
const Setup=preload("res://scripts/output_setup.gd")
const Server=preload("res://scripts/phone_server.gd")
var desk:Desk
var stage:Stage
var operator_layer:=CanvasLayer.new()
var store:=preload("res://scripts/event_store.gd").new()
var output:Projector
var setup:Setup
var phone:Server
var host:Presenter
var local:TextureRect
var generation:=0
var updating:=false

func _ready():
	get_window().title="NOVA  ·  星耀盛典"
	if "--demo" in OS.get_cmdline_user_args():
		operator_layer.free()
		stage=Stage.new()
		add_child(stage)
		return
	operator_layer.layer=9
	add_child(operator_layer)
	output=Projector.new()
	add_child(output)
	output.lost.connect(output_lost)
	phone=Server.new()
	add_child(phone)
	desk=Desk.new()
	desk.store=store
	desk.launch.connect(play)
	desk.outputs_requested.connect(settings)
	operator_layer.add_child(desk)
	setup=Setup.new()
	setup.app=self
	setup.closed.connect(close_settings)
	operator_layer.add_child(setup)

func _process(_dt):
	if not desk:
		return
	if desk.visible and is_instance_valid(desk.output_button):
		var name_:=output.label_for(output.mode)
		if output.mode>=0:
			name_="屏幕 %d"%(output.mode+1)
		desk.output_button.text="投影与遥控    ·    "+("手机已连接" if phone.connected_recently() else name_)
	if updating and stage and stage.galaxy.ready_for_show and not output.covered:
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
		host.show()
	else:
		desk.show()

func play(session):
	if stage:
		return
	generation+=1
	stage=Stage.new()
	stage.session=session
	stage.return_requested.connect(finish,CONNECT_DEFERRED)
	desk.hide()
	stage.projected=output.screen!=null
	stage.clean=stage.projected or output.mode==Projector.CLEAN
	if not stage.projected:
		add_child(stage)
		return
	# Render the show once, then sample the same texture in both windows.
	var feed:=SubViewport.new()
	feed.size=Vector2i(1920,1080)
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
	local.size=Vector2(1920,1080)
	local.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	local.texture=feed.get_texture()
	local.mouse_filter=Control.MOUSE_FILTER_IGNORE
	local.hide()
	operator_layer.add_child(local)

func finish(message:String):
	if not stage:
		return
	generation+=1
	updating=false
	phone.stop()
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
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	desk.after_stage(message)
	desk.show()

func output_changed():
	generation+=1
	if stage and output.screen:
		stage.process_mode=Node.PROCESS_MODE_INHERIT
		output.refresh()

func output_lost():
	generation+=1
	if setup.visible:
		setup.open()
	if host:
		# Freeze the current phase, including a committed but unrevealed round.
		if not local.visible:
			stage.process_mode=Node.PROCESS_MODE_DISABLED
		if not setup.visible and not local.visible:
			host.notify("观众窗口已关闭或断开。可重新连接，或按 F8 用本屏接管。")
	elif desk.visible:
		desk.notify("观众窗口已关闭，已切回单屏互动")

func toggle_cover():
	if not output.screen:
		settings()
		return
	if not output.covered and not (stage.idle() or stage.done()):
		return
	output.covered=not output.covered
	generation+=1
	output.refresh()

func toggle_preview():
	if not local:
		return
	local.visible=not local.visible
	host.visible=not local.visible
	stage.preview_mouse=Vector2(-1,-1)
	if not output.screen:
		output.covered=false
		stage.process_mode=Node.PROCESS_MODE_INHERIT if local.visible else Node.PROCESS_MODE_DISABLED
	generation+=1

func blocked() -> bool:
	return not stage or stage.leaving or setup.visible or (host!=null and (output.covered or (not output.screen and not local.visible)))

func command(action:String):
	if not stage or setup.visible:
		return
	if action=="console" and stage.session and (stage.done() or stage.idle()) and not stage.collection.gallery:
		stage.command(action)
		return
	if blocked():
		return
	if action=="history" and not stage.pool.records:
		return
	stage.command(action)

func _input(event):
	if not host or setup.visible or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_F8: toggle_preview()
		KEY_F11: host.screen_mode()
		KEY_F2: command("console")
		KEY_SPACE,KEY_ENTER: command("draw")
		KEY_LEFT: command("prev")
		KEY_RIGHT: command("next")
		KEY_H: command("history")
		KEY_M: command("audio")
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
	if blocked() or stage.collection.gallery:
		return result
	if not stage.galaxy.ready_for_show or stage.pending_replay:
		result.phase="loading"
		return result
	var session:=stage.session
	var rank:=stage.pool.prize
	var prize:Dictionary=session.data.prizes[rank]
	result.title=session.data.title
	result.prize=prize.name
	result.gift=prize.gift
	result.grade=Stage.Grades.RARITY[rank]
	result.count=session.current.size() if session.data.pending else session.next_count()
	result.rehearsal=session.rehearsal
	result.muted=stage.sound.muted
	match stage.state:
		Stage.Mode.IDLE:
			result.phase="idle"
			result.available=session.next_count()>0
			result.switchable=session.data.prizes.filter(func(p):return p.quota>0).size()>1
		Stage.Mode.SPIN:
			result.phase="spin"
			result.available=stage.age>=.5
		Stage.Mode.WIN:
			result.phase="win"
			result.available=stage.age>=.32
		Stage.Mode.RESET: result.phase="reset"
		_: result.phase="reveal"
	return result

func remote_action(action:String,revision:String) -> bool:
	var state:=remote_state()
	if revision!=state.revision or state.phase in ["paused","loading"]:
		return false
	match action:
		"prev","next":
			if not state.switchable:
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
		"audio": command("audio")
		_: return false
	return not stage.leaving
