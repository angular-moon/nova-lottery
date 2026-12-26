extends Node3D

signal return_requested(message:String)
const Session=preload("res://scripts/event_session.gd")
var session:Session
var pending_replay:=false
var leaving:=false
var clean:=false
var projected:=false
var control_version:=0

const Pool = preload("res://scripts/draw_pool.gd")
const Galaxy = preload("res://scripts/galaxy.gd")
const HUD = preload("res://scripts/hud.gd")
const Sound = preload("res://scripts/sound.gd")
enum Mode { IDLE, SPIN, COLLAPSE, BURST, WIN, RESET }

const Grades = preload("res://scripts/grades.gd")
var library := preload("res://scripts/portraits.gd").new()
var regalia := preload("res://scripts/regalia.gd").new()
var phase := -1.
var galaxy := Galaxy.new()
var pool: Pool
var hud := HUD.new()
var sound := Sound.new()
var lens := ShaderMaterial.new()
var font := SystemFont.new()
var state := Mode.IDLE
var age := 0.
var elapsed := 0.
var collection := preload("res://scripts/collection.gd").new()
var crystals := preload("res://scripts/crystals.gd").new()
var next_pass := 0.
var preview_mouse := Vector2(-1,-1)
var action_age := 0.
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
		pending_replay=session.data.pending
	else:
		pool=Pool.new()
	library.load_art()
	add_child(galaxy)
	galaxy.setup(pool.people,font,library)
	if session:
		galaxy.assign_cards(pool.remaining)
	galaxy.camera.add_child(regalia)
	add_child(sound)
	add_child(collection)
	add_child(crystals)
	collection.setup(font,pool,library)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	var rect := ColorRect.new()
	rect.size = Vector2(1920,1080)
	lens.shader = preload("res://shaders/lens.gdshader")
	rect.material = lens
	overlay.add_child(rect)
	overlay.add_child(hud)
	hud.setup(self)
	if demo:
		pool.prize=3

func idle() -> bool:
	return state == Mode.IDLE

func done() -> bool:
	return state == Mode.WIN

func busy() -> bool:
	return state in [Mode.COLLAPSE,Mode.BURST,Mode.RESET]

func enter(next: Mode):
	control_version+=1
	state = next
	age = 0.

func leave(message:String=""):
	if leaving:
		return
	leaving=true
	set_process_input(false)
	set_process(false)
	return_requested.emit(message)

func reveal():
	var group:Array=session.current if session else [pool.records[0]]
	collection.prepare(group)
	galaxy.select_group(group)
	sound.set_grade(pool.prize)
	var gold := Color(collection.prize.METALS[pool.prize]).srgb_to_linear()
	crystals.mat.set_shader_parameter("tint",gold)
	galaxy.materials.dust.set_shader_parameter("grade",gold)
	galaxy.materials.belt.set_shader_parameter("grade",gold)
	sound.play("charge")
	enter(Mode.COLLAPSE)

func command(action: String):
	if not galaxy.ready_for_show or pending_replay or leaving:
		return
	control_version+=1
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
		var prior:=pool.prize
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
				var target := collection.hovered(hud.get_local_mouse_position())
				if target>=0:
					pool.prize = target
					collection.close()
					sound.play("tick")
			"next","prev":
				pool.prize = posmod(pool.prize+(1 if action=="next" else -1),4)
				sound.play("tick")
			"draw":
				collection.close()
		if session and prior!=pool.prize:
			galaxy.assign_cards(pool.remaining)
		return
	match action:
		"console":
			if session and (idle() or done()):
				if done():
					var message:=session.acknowledge()
					session.advance_rank()
					leave(message)
				else:
					leave()
		"close":
			if state==Mode.SPIN and session:
				# Nothing has been selected yet, so a mistaken start is reversible.
				power=0.
				galaxy.drift=0.
				enter(Mode.IDLE)
				sound.play("tick")
			elif DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		"screen":
			var full := DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		"audio": sound.toggle()
		"gallery":
			if idle() and not clean:
				collection.open()
		"history":
			if idle() or done():
				collection.open(true)
		"prev","next":
			if idle():
				for step in pool.PRIZES.size():
					pool.prize = posmod(pool.prize+(1 if action=="next" else -1),pool.PRIZES.size())
					if not session or session.data.prizes[pool.prize].quota>0:
						break
				if session:
					galaxy.assign_cards(pool.remaining)
				sound.play("tick")
		"draw":
			if idle() and not pool.remaining.is_empty():
				if session and not session.next_count():
					return
				enter(Mode.SPIN)
				next_pass = .62
				sound.play("start")
			elif state==Mode.SPIN:
				if session:
					if age<.5:
						return
					var failed:=session.draw()
					if failed:
						leave(failed)
						return
				else:
					pool.pick()
				reveal()
			elif done():
				if session:
					if age<.32:
						return
					var failed:=session.acknowledge()
					if failed:
						leave(failed)
						return
				galaxy.assign_cards(pool.remaining)
				enter(Mode.RESET)
				sound.play("tick")

func _input(event):
	if demo:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode==KEY_ESCAPE:
				get_tree().quit()
			elif event.keycode==KEY_M:
				sound.toggle()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F8:
				if session and not projected and not collection.gallery:
					clean=not clean
			KEY_SPACE,KEY_ENTER: command("draw")
			KEY_F11: command("screen")
			KEY_F2: command("console")
			KEY_ESCAPE: command("close")
			KEY_LEFT: command("prev")
			KEY_RIGHT: command("next")
			KEY_H: command("history")
			KEY_M: command("audio")
			KEY_G: command("gallery")
			KEY_C: command("compare")
			KEY_TAB: command("style")
	if event is InputEventMouseButton and event.pressed and not clean:
		if event.button_index==MOUSE_BUTTON_LEFT:
			command(hud.hit())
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

func _process(dt):
	if not galaxy.ready_for_show:
		return
	dt = minf(.05,dt)
	age+=dt
	elapsed+=dt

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
	var rank := pool.prize
	phase = -1.
	hud.fade=1.
	if collection.gallery:
		collection.display(dt,elapsed,mouse)
	else:
		match state:
			Mode.SPIN:
				power=smoothstep(0.,1.28,age)
				if age>=next_pass:
					sound.play("flyby")
					next_pass=age+.414
			Mode.COLLAPSE:
				power=minf(1.,power+dt*2.)
				var progress:float=age/Grades.INTRO[rank]
				hud.fade=1.-smoothstep(0.,.27,progress)
				collapse=smoothstep(0.,.86,progress)
				lock=progress*(1.23 if rank==0 else .98)
				if rank==0:
					dark=smoothstep(.58,.746,progress)
					for mark in [3.17,3.86]:
						if age>=mark and age-dt<mark:
							sound.play("heart")
						if age>=mark:
							pulse+=exp(-(age-mark)*7.)
				else:
					dark=smoothstep(.72,.965,progress)
				if progress>=1.:
					enter(Mode.BURST)
					action_age=0.
					sound.play("burst")
			Mode.BURST:
				# Keep the back and face keyed to a common edge-on angle at
				# every speed. UI/audio use real seconds, physics has its own ramp.
				var rate:float=Grades.FINISH/Grades.REVEAL[rank]
				phase=age*rate
				power=0.
				pace=1.-(1.-Grades.SLOW[rank])*smoothstep(.24,.51,phase)*(1.-smoothstep(1.49,1.74,phase))
				action_age+=dt*pace*rate
				blast=action_age
				victory=smoothstep(.36,1.88,phase)
				collection.emerge(phase,elapsed)
				if rank<3 and phase>=.48 and phase-dt*rate<.48:
					sound.play("brake")
				if phase>=Grades.FLIP and phase-dt*rate<Grades.FLIP:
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
				if age>1.:
					if session:
						session.advance_rank()
						if rank!=pool.prize:
							galaxy.assign_cards(pool.remaining)
					enter(Mode.IDLE)
	galaxy.rank=rank
	galaxy.lock_badge(pool.winner,lock)
	crystals.advance(phase if rank<3 else -1.,blast)
	galaxy.animate(dt,power,collapse,dark,victory,blast,phase,pace,collection.gallery)
	var unfold:=smoothstep(.52,1.67,phase)
	var folding:=0.
	if state==Mode.RESET:
		folding=smoothstep(.01,.63,age)
		unfold=1.-smoothstep(.08,.55 if rank<2 else .41,age)
	var anchor:=galaxy.camera.to_local(collection.prize.global_position)
	if collection.active_cards.size()>1:
		anchor.x=0.
	regalia.animate(dt,rank,phase if state!=Mode.RESET else 3.,unfold,collection.prize,folding,anchor)
	lens.set_shader_parameter("clock",elapsed)
	lens.set_shader_parameter("power",galaxy.drive)
	lens.set_shader_parameter("dim",dark)
	lens.set_shader_parameter("blast",blast)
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
