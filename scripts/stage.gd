extends Node3D

signal return_requested(message:String)
signal mute_requested
signal phase_changed
const Session=preload("res://scripts/event_session.gd")
var session:Session
var pending_replay:=false
var leaving:=false
var clean:=false
var projected:=false
var control_version:=0
# Keep the stage on SPIN or WIN while the worker publishes this round.
var _writer:Thread
var _candidate:Dictionary
var _return_after_save:=false
var _notice_at:=0

const Pool = preload("res://scripts/draw_pool.gd")
const Galaxy = preload("res://scripts/galaxy.gd")
const HUD = preload("res://scripts/hud.gd")
const Sound = preload("res://scripts/sound.gd")
enum Mode { IDLE, SPIN, COLLAPSE, BURST, WIN, RESET }

const Grades = preload("res://scripts/grades.gd")
const Motion = preload("res://scripts/motion.gd")
var motion:int = Motion.ORBIT
var library := preload("res://scripts/portraits.gd").new()
var regalia := preload("res://scripts/regalia.gd").new()
var phase := -1.
var galaxy := Galaxy.new()
var pool: Pool
var hud := HUD.new()
var sound := Sound.new()
var lens := ShaderMaterial.new()
var lens_rect := ColorRect.new()
var font := SystemFont.new()
var state := Mode.IDLE
const LOAD_TIMEOUT := 30.
var loading_time := 0.
var age := 0.
var elapsed := 0.
var collection := preload("res://scripts/collection.gd").new()
var crystals := preload("res://scripts/crystals.gd").new()
var next_pass := 0.
var preview_mouse := Vector2(-1,-1)
var action_age := 0.
var hold_time := 0.
var power := 0.
var demo := false
var samples_only := false
var shot := 0

func _ready():
	font.font_names = PackedStringArray(["Microsoft YaHei","DengXian","Noto Sans CJK SC"])
	font.font_weight = 700
	demo = "--demo" in OS.get_cmdline_user_args()
	if session:
		pool=session.pool
		if session.data.role_theme==Session.Portraits.FANREN:
			# The shared NOVA library can still be warming on the desk.
			library=Session.Portraits.new(Session.Portraits.FANREN)
		motion=session.motion_for(pool.prize)
		pending_replay=session.data.pending
	else:
		pool=Pool.new()
	library.load_art()
	add_child(galaxy)
	galaxy.atlas_failed.connect(loading_failed)
	galaxy.setup(pool.people,font,library)
	galaxy.set_motion(motion)
	# A restored pool already excludes this round. Replay the same full field
	# as a live draw so a missing badge cannot give away a winner.
	var backdrop:=pool.remaining
	if pending_replay:
		backdrop=backdrop.duplicate()
		for record in session.current:
			backdrop.append(record.id)
	galaxy.assign_cards(backdrop)
	regalia.fanren=library.fanren
	galaxy.camera.add_child(regalia)
	add_child(sound)
	add_child(collection)
	add_child(crystals)
	collection.setup(font,pool,library)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	lens.shader = preload("res://shaders/lens.gdshader")
	lens.set_shader_parameter("fanren",library.fanren)
	lens_rect.material = lens
	overlay.add_child(lens_rect)
	overlay.add_child(hud)
	hud.setup(self)
	get_viewport().size_changed.connect(layout_stage)
	layout_stage()
	if demo:
		pool.prize=3

func layout_stage():
	# Keep card, pointer and heading coordinates relative to the central 1080p frame.
	var canvas:=get_viewport().get_visible_rect().size
	hud.position=(canvas-Vector2(1920,1080))*.5
	collection.spread=clampf(canvas.x/1920.,1.,1.32)
	lens_rect.size=canvas
	lens.set_shader_parameter("span",canvas/1080.)
	galaxy.fit_canvas(canvas)

func idle() -> bool:
	return state == Mode.IDLE

func done() -> bool:
	return state == Mode.WIN

func busy() -> bool:
	return saving() or state in [Mode.COLLAPSE,Mode.BURST,Mode.RESET]

func saving() -> bool:
	return _writer!=null

func show_save_notice() -> bool:
	# A fast save normally completes in one frame. Avoid flashing a new label.
	return saving() and Time.get_ticks_msec()>=_notice_at

func can_draw() -> bool:
	if saving():
		return false
	match state:
		Mode.IDLE: return session.next_count()>0 if session else not pool.remaining.is_empty()
		Mode.SPIN: return not session or age>=.5
		Mode.WIN: return not session or age>=.32
		_: return false

func enter(next: Mode):
	control_version+=1
	state = next
	age = 0.
	phase_changed.emit()

func leave(message:String=""):
	if leaving:
		return
	leaving=true
	set_process_input(false)
	set_process(false)
	return_requested.emit(message)

func loading_failed():
	var message:="舞台图集加载失败，请检查显卡和显示设置后重新进入。已锁定的结果会保留。"
	if session:
		leave(message)
	else:
		push_error(message)
		get_tree().quit(1)

func reveal():
	var group:Array=session.current if session else [pool.records[0]]
	collection.motion=motion
	collection.prepare(group)
	regalia.seats=group.size()
	galaxy.select_group(group.size())
	sound.set_grade(pool.tier)
	var gold := Color(collection.prize.METALS[pool.tier]).srgb_to_linear()
	crystals.mat.set_shader_parameter("tint",gold)
	galaxy.materials.dust.set_shader_parameter("grade",gold)
	galaxy.materials.belt.set_shader_parameter("grade",gold)
	sound.play("charge")
	enter(Mode.COLLAPSE)

func can_select_motion() -> bool:
	return galaxy.ready_for_show and not pending_replay and not leaving and idle() and not collection.gallery

func select_motion(index:int):
	if not can_select_motion() or not Motion.valid(index) or index==motion:
		return
	motion=index
	control_version+=1
	if not clean:
		hud.show_mix("动画  ·  "+Motion.NAMES[motion])
	sound.play("tick")

# A live selection lasts through successive rounds of the same prize.
# Resolve again when the actual prize changes, even if it shares a tier.
func refresh_prize(previous:int):
	if session and previous!=pool.prize:
		motion=session.motion_for(pool.prize)
		hud.mix_until=0
		control_version+=1
	galaxy.assign_cards(pool.remaining)

func switch_prize(direction:int):
	var previous:=pool.prize
	for step in pool.PRIZES.size():
		pool.prize=posmod(pool.prize+direction,pool.PRIZES.size())
		if pool.is_enabled(pool.prize):
			break
	if session:
		refresh_prize(previous)
	if collection.gallery:
		collection.refresh()
	sound.play("tick")

# Select once on the main thread. Only the worker touches the new snapshot's
# revision fields. The existing session and its shared roster stay read-only.
func _commit_round(return_to_desk:=false):
	var prepared:=session.prepare_draw() if state==Mode.SPIN else session.prepare_acknowledge()
	if prepared.issue:
		leave(prepared.issue)
		return
	_return_after_save=return_to_desk
	_candidate=prepared.candidate
	if session.rehearsal or _candidate.is_empty():
		_finish_commit()
		return
	_notice_at=Time.get_ticks_msec()+150
	_writer=Thread.new()
	if _writer.start(session.store.save.bind(_candidate))!=OK:
		_writer=null
		_candidate={}
		leave("无法启动存档任务，已暂停抽奖。请检查系统资源并重新进入舞台。")

func _finish_commit():
	if _writer:
		var result:Variant=_writer.wait_to_finish()
		_writer=null
		if not result is String or result:
			_candidate={}
			leave(result if result is String else "存档任务异常，请重新载入活动核对本轮结果。")
			return
	if _candidate:
		session.apply_committed(_candidate)
		_candidate={}
	if _return_after_save:
		session.advance_rank()
		leave()
	elif state==Mode.SPIN:
		reveal()
	else:
		_reset_round()

func _reset_round():
	hold_time=age
	enter(Mode.RESET)
	sound.reset_round()

func _exit_tree():
	# Closing the application must not abandon an in-flight atomic publication.
	if _writer:
		_writer.wait_to_finish()
		_writer=null

func command(action: String):
	if action=="audio":
		if mute_requested.has_connections():
			mute_requested.emit()
		else:
			sound.toggle()
		return
	if leaving or (saving() and action!="screen"):
		return
	if not galaxy.ready_for_show or pending_replay:
		# A cancelled load must leave any saved, unrevealed round pending.
		if action=="console" and session:
			leave()
		return
	if action in ["motion","motion_back"]:
		select_motion(posmod(motion+(-1 if action=="motion_back" else 1),Motion.NAMES.size()))
		return
	control_version+=1
	if action=="screen":
		var full:=get_window().mode==Window.MODE_FULLSCREEN
		get_window().mode=Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN
		return
	if collection.history:
		match action:
			"close","history":
				if action=="close" and collection.focus>=0:
					collection.focus=-1
				else:
					collection.close()
			"page_left","prev": collection.cycle(-1)
			"page_right","next": collection.cycle(1)
			"choose":
				if collection.focus>=0:
					collection.focus=-1
				else:
					collection.focus=collection.hovered(hud.get_local_mouse_position())
		return
	if collection.gallery:
		match action:
			"compare":
				collection.compare(collection.hovered(hud.get_local_mouse_position()))
				sound.play("tick")
			"close":
				if collection.comparison>=0:
					collection.compare(-1)
				else:
					collection.close()
			"gallery":
				collection.close()
			"style","style_back":
				collection.cycle(-1 if action=="style_back" else 1)
				sound.play("tick")
			"choose":
				var style := collection.hovered(hud.get_local_mouse_position())
				var target := pool.prize_for_style(style) if style>=0 else -1
				if target>=0:
					var previous:=pool.prize
					pool.prize = target
					if session:
						refresh_prize(previous)
					collection.close()
					sound.play("tick")
			"next","prev":
				switch_prize(1 if action=="next" else -1)
			"draw":
				collection.close()
		return
	match action:
		"console":
			if session and (idle() or done()):
				if done():
					_commit_round(true)
				else:
					leave()
		"close":
			if state==Mode.SPIN and session:
				# Nothing has been selected yet, so a mistaken start is reversible.
				enter(Mode.IDLE)
				sound.cancel_spin()
			elif DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		"gallery":
			if idle() and not clean:
				collection.open()
		"history":
			if idle() or done():
				collection.open(true)
		"prev","next":
			if idle():
				switch_prize(1 if action=="next" else -1)
		"draw":
			if not can_draw():
				return
			if idle():
				enter(Mode.SPIN)
				next_pass = .62
				sound.start_spin(motion)
			elif state==Mode.SPIN:
				if session:
					_commit_round()
				else:
					pool.pick()
					reveal()
			elif done():
				if session:
					_commit_round()
				else:
					_reset_round()

func _input(event):
	if demo:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode==KEY_ESCAPE:
				get_tree().quit()
			elif event.keycode==KEY_M:
				command("audio")
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ESCAPE and hud.mixer.panel.visible:
			hud.mixer.toggle()
			get_viewport().set_input_as_handled()
			return
		match event.keycode:
			KEY_F8:
				if session and not projected and not collection.gallery:
					clean=not clean
					control_version+=1
			KEY_SPACE,KEY_ENTER: command("draw")
			KEY_F11: command("screen")
			KEY_F2: command("console")
			KEY_ESCAPE: command("close")
			KEY_LEFT: command("prev")
			KEY_RIGHT: command("next")
			KEY_H: command("history")
			KEY_A: command("motion_back" if event.shift_pressed else "motion")
			KEY_M: command("audio")
			KEY_G: command("gallery")
			KEY_C: command("compare")
			KEY_TAB,KEY_UP,KEY_DOWN:
				if collection.gallery and not collection.history:
					command("style_back" if event.keycode==KEY_UP else "style")
	if event is InputEventMouseButton and event.pressed and not clean:
		if event.button_index==MOUSE_BUTTON_LEFT:
			if hud.mixer.panel.visible:
				if hud.mixer.dismiss_outside(event.position):
					get_viewport().set_input_as_handled()
				return
			var action:=hud.hit(event.position-hud.position)
			if action:
				command(action)
		elif collection.gallery and not collection.history:
			if event.button_index==MOUSE_BUTTON_RIGHT:
				command("compare")
			elif event.button_index==MOUSE_BUTTON_WHEEL_UP:
				command("style_back")
			elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:
				command("style")
		elif collection.history:
			if event.button_index==MOUSE_BUTTON_WHEEL_UP:
				command("page_left")
			elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:
				command("page_right")

func _process(frame_delta:float):
	# Poll only on active frames. A disconnected projector stays frozen even
	# when the disk has already committed the result.
	if _writer and not _writer.is_alive():
		_finish_commit()
		if leaving:
			return
	if not galaxy.ready_for_show:
		loading_time+=frame_delta
		if loading_time>=LOAD_TIMEOUT:
			loading_failed()
		return
	# Only limit the visual simulation step. Input guards and sound cues follow
	# the whole active frame, with no time added while the stage is suspended.
	var dt:=minf(.05,frame_delta)
	var previous_age:=age
	var previous_phase:=phase
	age+=frame_delta
	elapsed+=frame_delta

	if pending_replay:
		pending_replay=false
		reveal()
	if demo:
		presentation()
	var mouse := preview_mouse if demo or projected or (samples_only and preview_mouse.x>=0.) else hud.get_local_mouse_position()
	var dark := 0.
	var collapse := 0.
	var lock := -1.
	var pulse := 0.
	var victory := 0.
	var pace := 1.
	var blast := -1.
	var rank := pool.tier
	var sword_array:=library.fanren and rank==0
	phase = -1.
	hud.fade=1.
	if collection.gallery:
		collection.display(dt,elapsed,mouse)
	else:
		match state:
			Mode.IDLE:
				power=move_toward(power,0.,dt*2.5)
			Mode.SPIN:
				power=maxf(power,smoothstep(0.,Motion.RAMP[motion],age))
				if age>=next_pass:
					sound.play("flyby")
					next_pass=age+Motion.FLYBY[motion]
			Mode.COLLAPSE:
				power=minf(1.,power+dt*2.)
				var progress:float=age/Grades.INTRO[rank]
				hud.fade=1.-smoothstep(0.,.27,progress)
				collapse=smoothstep(0.,.86,progress)
				lock=progress*(1.23 if rank==0 else .98)
				if rank==0:
					dark=smoothstep(.62,.752,progress)
					for mark in Grades.HEARTBEATS:
						if age>=mark and previous_age<mark:
							sound.play("heart")
						if age>=mark:
							pulse+=exp(-(age-mark)*7.)
				else:
					dark=smoothstep(.72,.965,progress)
				if progress>=1.:
					var excess:float=age-Grades.INTRO[rank]
					enter(Mode.BURST)
					age=excess
					action_age=0.
					sound.play("flyby" if sword_array else "burst")
			Mode.BURST:
				# Keep the back and face keyed to a common edge-on angle at
				# every speed. UI/audio use real seconds, physics has its own ramp.
				var rate:float=Grades.FINISH/Grades.REVEAL[rank]
				phase=age*rate
				power=0.
				# Let SR's last point of light grow into the wave as the card appears.
				if rank==3:
					dark=1.-smoothstep(0.,.12,phase)
				pace=1.-(1.-Grades.SLOW[rank])*smoothstep(.24,.51,phase)*(1.-smoothstep(1.49,1.74,phase))
				action_age+=dt*pace*rate
				blast=action_age
				victory=smoothstep(.36,1.88,phase)
				# Hold the backs inside the array until the blades are in place.
				# Rejoin the regular card animation before the flip cue.
				var card_phase:=phase
				if sword_array:
					card_phase*=smoothstep(1.13,1.49,phase)
				collection.emerge(card_phase,elapsed)
				if rank<3 and phase>=Grades.BRAKE and previous_phase<Grades.BRAKE:
					sound.play("brake")
					if sword_array:
						sound.play("burst")
				if phase>=Grades.FLIP and previous_phase<Grades.FLIP:
					sound.play("flip")
				hud.fade=smoothstep(1.78,2.19,phase)
				if phase>=Grades.FINISH:
					enter(Mode.WIN)
			Mode.WIN:
				phase=Grades.FINISH+age
				blast=action_age+age
				victory=1.
				collection.present(dt,elapsed,mouse,-1.)
			Mode.RESET:
				hud.fade=absf(2.*smoothstep(0.,.92,age)-1.)
				victory=1.-smoothstep(.35,1.,age)
				collection.present(dt,elapsed,mouse,age)
				# Swap the roster exactly once, after the wings fold and before
				# the next set of portraits becomes visible.
				if previous_age<.60 and age>=.60:
					var previous:=pool.prize
					if session:
						session.advance_rank()
					refresh_prize(previous)
				if age>1.:
					enter(Mode.IDLE)
	galaxy.rank=rank
	galaxy.transition_motion(dt,motion)
	galaxy.lock_badge(lock)
	galaxy.animate(dt,power,collapse,dark,victory,phase,pace,collection.gallery)
	# Continue the outgoing particles on their own clock, without retriggering
	# the flip or keeping the black hole hidden during reset.
	var particle_phase:=phase
	var opacity:=1.
	if state==Mode.RESET:
		particle_phase=Grades.FINISH+hold_time+age
		blast=action_age+hold_time+age
		opacity=1.-smoothstep(.0,.43,age)
	galaxy.sparks(particle_phase,blast,0. if sword_array else opacity)
	crystals.advance(particle_phase if rank<3 and not sword_array else -1.,blast,opacity)
	var unfold:=smoothstep(.0,.095,phase) if sword_array else smoothstep(.52,1.67,phase)
	var folding:=0.
	if state==Mode.RESET:
		folding=smoothstep(.01,.63,age)
		unfold=1.-smoothstep(.08,.55 if rank<2 else .41,age)
	var anchor:=galaxy.camera.to_local(collection.prize.global_position)
	if collection.active_cards.size()>1:
		anchor.x=0.
	regalia.animate(dt,rank,phase if state!=Mode.RESET else 3.,unfold,collection.prize,folding,anchor)
	lens.set_shader_parameter("clock",elapsed)
	lens.set_shader_parameter("motion",galaxy.motion)
	lens.set_shader_parameter("power",power)
	lens.set_shader_parameter("dim",dark)
	lens.set_shader_parameter("blast",blast if phase>=0. else -1.)
	lens.set_shader_parameter("phase",phase)
	lens.set_shader_parameter("victory",victory)
	lens.set_shader_parameter("tier",float(rank))
	lens.set_shader_parameter("pulse",pulse)
	lens.set_shader_parameter("collapse",collapse)

# Tour all four presentations using the normal inputs and a sample-only pool.
var saved := {}
var wall_time:=0.
func capture(label:String):
	if not "--stills" in OS.get_cmdline_user_args() or saved.has(label):
		return
	saved[label]=true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://preview/nova-"+label+".png")

func presentation():
	var rank:=pool.prize
	var suffix:String=Grades.RARITY[rank]
	preview_mouse=Vector2.ZERO
	if collection.history:
		wall_time+=get_process_delta_time()
		preview_mouse=Vector2(1520.-wall_time*527.,500.)
		if wall_time>1.:
			capture("wall")
		if wall_time>2.2:
			command("history")
			command("draw")
	elif collection.gallery:
		preview_mouse=Vector2(270.+collection.elapsed*498.,523.)
		if collection.elapsed>1.36:
			capture("compare")
		if collection.elapsed>3.2:
			get_tree().quit()
	elif idle():
		if pool.records.size()==4:
			command("gallery")
			collection.comparison=pool.records[0].actor
			collection.refresh()
			return
		if age>.57 and rank==3:
			capture("idle")
		if age>(1.28 if rank==3 else .44):
			command("draw")
	elif state==Mode.SPIN:
		if age>1.54:
			capture("flight")
		if age>(2.46 if rank==3 else 1.82):
			command("draw")
	elif state==Mode.COLLAPSE and age>.458*Grades.INTRO[rank]:
		capture("lock-"+suffix)
	elif state==Mode.BURST and phase>.84:
		capture("back-"+suffix)
	elif done():
		preview_mouse=Vector2(960.+168.*sin(age*3.73),548.+155.*sin(age*4.))
		if age>.21:
			capture(suffix)
		if age>(2.9 if rank==0 else 1.54):
			if rank==0:
				command("history")
			else:
				command("draw")
	elif state==Mode.RESET and rank>0 and age>.91 and shot==pool.records.size()-1:
		pool.prize-=1
		shot+=1
		motion=shot%Motion.NAMES.size()
