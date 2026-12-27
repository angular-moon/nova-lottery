extends Node

const Session=preload("res://scripts/event_session.gd")
const Store=preload("res://scripts/event_store.gd")
const RosterLibrary=preload("res://scripts/roster_library.gd")
const Files=preload("res://scripts/event_files.gd")
const Stage=preload("res://scripts/stage.gd")
const Brand=preload("res://scripts/branding.gd")
const Music=preload("res://scripts/music_manager.gd")
const Pool=preload("res://scripts/draw_pool.gd")
var assets:=preload("res://scripts/stage_assets.gd").new()
var music:=Music.new()
var store:=Store.new()
var session:Session
var stage:Stage
var people:=[]
var brand:=Brand.defaults()
var bridge:JavaScriptObject
var handler:JavaScriptObject
var last_state:={}
var waiting:=""

func _ready():
	bridge=JavaScriptBridge.get_interface("NovaPhone")
	handler=JavaScriptBridge.create_callback(_request)
	add_child(music)
	for player in music.players:
		player.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
	music.toggle_mute()
	bridge.connectGame(handler,JSON.stringify(Session.defaults()),RosterLibrary.TRANSFER_LIMIT,
		RosterLibrary.TRANSFER_MAX_ROSTERS,RosterLibrary.TRANSFER_MAX_PEOPLE,
		Session.Portraits.TOTAL,Session.Portraits.NAMES.size())

func _exit_tree():
	assets.library.finish_request()

func _request(args:Array):
	var msg:Dictionary=JSON.parse_string(args[0])
	var result:=_dispatch(msg,args)
	bridge.reply(JSON.stringify(result))

func _error(reason:String) -> Dictionary:
	return {"error":reason}

func _logo(profile:Dictionary) -> String:
	return Marshalls.raw_to_base64(profile.logo) if profile.logo else ""

func _roster() -> Dictionary:
	return {"people":people,"defaults":Session.defaults(people.size()) if people else Session.defaults()}

func _pack_roster(title:String,participants:Array) -> Dictionary:
	var issue:=RosterLibrary.validate_title(title)
	if not issue:
		issue=RosterLibrary.validate_people(participants)
	if issue:
		return {"error":issue}
	# A new id also invalidates a stale confirmation after deleting and
	# recreating the same named roster with identical participants.
	var bytes:=var_to_bytes({"title":title,"id":store._id(),"people":participants})
	if bytes.is_empty() or bytes.size()>Store.MAX_BYTES:
		return {"error":"名单数据超出大小限制"}
	return {"key":title,"count":participants.size(),"revision":store._digest(bytes),"payload":Marshalls.raw_to_base64(bytes)}

func _unpack_roster(record:Dictionary) -> Dictionary:
	var invalid:={"issue":"名单损坏，无法载入"}
	var payload:Variant=record.get("payload")
	if not payload is String or payload.length()>Store.MAX_BYTES*2:
		return invalid
	var bytes:=Marshalls.base64_to_raw(payload)
	if bytes.is_empty() or bytes.size()>Store.MAX_BYTES or store._digest(bytes)!=record.get("revision"):
		return invalid
	var data:Variant=bytes_to_var(bytes)
	if not data is Dictionary or not data.get("title") is String or data.title!=record.get("key"):
		return invalid
	if RosterLibrary.validate_title(data.title) or RosterLibrary.validate_people(data.get("people")):
		return invalid
	if data.people.size()!=record.get("count"):
		return invalid
	return {"issue":"","people":data.people}

func _export_rosters(records:Array,excel:bool) -> Dictionary:
	var rosters:=[]
	for record in records:
		var result:=_unpack_roster(record)
		if result.issue:
			return _error(result.issue)
		rosters.append({"title":record.key,"people":result.people})
	var transfer:=RosterLibrary.encode_transfer(rosters,excel)
	if transfer.issue:
		return _error(transfer.issue)
	return {"filename":RosterLibrary.transfer_filename(rosters,excel),
		"data":Marshalls.raw_to_base64(transfer.bytes) if excel else transfer.bytes.get_string_from_utf8()}

func _preview_rosters(data:PackedByteArray,msg:Dictionary) -> Dictionary:
	var transfer:=RosterLibrary.decode_json_transfer(data) if msg.scan else RosterLibrary.decode_transfer(data,msg.filename)
	if transfer.issue:
		if msg.scan and transfer.issue==RosterLibrary.TRANSFER_INVALID:
			return _error("无法识别扫码内容，请重新复制完整的 NOVA 名单")
		return _error(transfer.issue)
	var names:=RosterLibrary.import_titles(transfer.rosters,msg.existing)
	var records:=[]
	var titles:=[]
	for i in transfer.rosters.size():
		var item:Dictionary=transfer.rosters[i]
		var record:=_pack_roster(names[i],item.people)
		if record.has("error"):
			return record
		titles.append(item.title)
		records.append(record)
	return {"titles":titles,"records":records,"notices":RosterLibrary.import_notices(transfer),
		"duplicates":RosterLibrary.duplicate_names(transfer)}

func _file(msg:Dictionary,args:Array) -> Dictionary:
	var path_:="/tmp/picked."+String(msg.ext).to_lower()
	if msg.ext not in ["png","jpg","jpeg","webp","ogg","wav","mp3"] or args.size()<2:
		return _error("不支持的文件格式")
	var data:=JavaScriptBridge.js_buffer_to_packed_byte_array(args[1])
	var out:=FileAccess.open(path_,FileAccess.WRITE)
	if not out or not out.store_buffer(data):
		return _error("无法读取所选文件")
	out.close()
	var issue:=""
	if msg.action=="logo":
		issue=Brand.import_logo(path_,brand)
	else:
		issue=music.check_file(path_)
		if not issue:
			var settings:=music.settings.duplicate(true)
			settings.tracks[int(msg.index)]=path_
			issue=music.save_settings(settings)
	DirAccess.remove_absolute(path_)
	if issue:
		return _error(issue)
	return {"logo":_logo(brand)}

func _csv(template:bool,role_theme:=Session.Portraits.NOVA) -> Dictionary:
	var path_:="/tmp/NOVA.csv"
	var issue:=Files.write_template(path_,role_theme) if template else Files.write_results(path_,session.data)
	if issue:
		return _error(issue)
	var csv:=FileAccess.get_file_as_bytes(path_)
	DirAccess.remove_absolute(path_)
	return {"csv":Marshalls.raw_to_base64(csv)}

func _dispatch(msg:Dictionary,args:Array) -> Dictionary:
	var action:String=msg.action
	if action=="failed":
		waiting=""
		store.staged={}
		_stop()
		session=null
		return {}
	if waiting:
		if action!="saved":
			return _error("正在保存，请稍候")
		store.staged={}
		var next:=waiting
		waiting=""
		return _after(next)
	var role_theme:String=msg.get("roleTheme",Session.Portraits.NOVA)
	match action:
		"template": return _csv(true,role_theme)
		"change_theme":
			people=Session.Portraits.for_theme(people,role_theme)
			return {"people":people}
		"logo","track": return _file(msg,args)
		"save_roster": return _pack_roster(msg.title,people)
		"export_rosters": return _export_rosters(msg.records,msg.excel)
		"preview_rosters": return _preview_rosters(JavaScriptBridge.js_buffer_to_packed_byte_array(args[1]),msg)
		"load_roster","paste","edit_person":
			var result:Dictionary
			if action=="load_roster":
				result=_unpack_roster(msg.record)
			elif action=="paste":
				result=Files.paste_roster(msg.text,[] if msg.replace else people,role_theme)
			else:
				result=Files.edit_person(people,int(msg.index),msg.person,role_theme)
			if result.issue:
				return _error(result.issue)
			people=Session.Portraits.for_theme(result.people,role_theme) if action=="load_roster" else result.people
			return _roster()
		"remove_person":
			var index:=int(msg.index)
			if index<0 or index>=people.size():
				return _error("请选择名单中的人员")
			people.remove_at(index)
			return _roster()
		"clear_logo":
			brand.logo=PackedByteArray()
		"quality":
			if stage:
				Engine.max_fps=int(bridge.stageFPS)
		"sound":
			if music.muted==msg.enabled:
				music.toggle_mute()
			if stage:
				stage.sound.muted=music.muted
		"mix":
			music.set_volume("music",int(msg.music))
			music.set_volume("sfx",int(msg.sfx))
		"reset_music":
			var issue:=music.save_settings(music.defaults())
			if issue:
				return _error(issue)
		"new":
			people=[]
			brand=Brand.defaults()
			session=null
			return {"prizes":Session.defaults()}
		"create":
			var roster:Array=Pool.new().people if msg.practice and people.is_empty() else people
			for spec in msg.prizes:
				for k in ["quota","batch","tier","motion"]:
					spec[k]=int(spec.get(k,-1))
			brand.name=msg.brand
			brand.message=msg.message
			var draft:=Session.new(store)
			roster=Session.Portraits.for_theme(roster,role_theme)
			var issue:=draft.create(msg.title,roster,msg.prizes,msg.practice,brand,int(msg.motion),role_theme)
			if issue:
				return _error(issue)
			session=draft
			return _commit("open")
		"restore":
			store.loaded=msg.record
			var live:=Session.new(store)
			var issue:=live.restore(msg.record.key)
			store.loaded={}
			if issue:
				return _error(issue)
			session=live
			return _summary()
		"copy":
			people=session.data.people.duplicate(true)
			brand=session.data.brand.duplicate(true)
			return {"people":people,"prizes":session.data.prizes,"title":session.data.title,
				"brand":brand.name,"message":brand.message,"logo":_logo(brand),"motion":session.data.default_motion,"roleTheme":session.data.role_theme}
		"void":
			var issue:=session.cancel_award(int(msg.index),msg.reason)
			if issue:
				return _error(issue)
			return _commit("summary")
		"resume":
			return _after("open")
		"export":
			return _csv(false)
		"records":
			return _summary()
		"start","cancel","lock","next","exit","prevPrize","nextPrize","motion":
			if not stage or not stage.galaxy.ready_for_show or stage.pending_replay or not stage.is_processing():
				return _error("舞台正在准备，请稍候")
			match action:
				"start":
					if stage.idle() and stage.can_draw():
						stage.command("draw")
				"cancel":
					if stage.state==Stage.Mode.SPIN:
						stage.command("close")
				"lock":
					if stage.state==Stage.Mode.SPIN and stage.can_draw():
						var issue:=session.draw()
						if issue:
							return _error(issue)
						return _commit("reveal")
				"next","exit":
					if stage.done() and stage.can_draw():
						var issue:=session.acknowledge()
						if issue:
							return _error(issue)
						return _commit(action)
					if action=="exit" and stage.idle():
						return _after("exit")
				"prevPrize","nextPrize":
					if stage.idle() and session.can_switch():
						stage.command("prev" if action=="prevPrize" else "next")
				"motion":
					if stage.idle():
						stage.select_motion(int(msg.index))
	return {}

func _commit(next:String) -> Dictionary:
	if store.staged.is_empty():
		return _after(next)
	waiting=next
	return {"write":store.staged}

func _after(next:String) -> Dictionary:
	match next:
		"open":
			if stage:
				return _error("舞台已打开")
			Engine.max_fps=int(bridge.stageFPS)
			stage=Stage.new()
			stage.clean=true
			stage.session=session
			assets.attach(stage)
			stage.sound.muted=music.muted
			stage.return_requested.connect(_interrupted,CONNECT_DEFERRED)
			add_child(stage)
			for player in stage.sound.players.values():
				player.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
			stage.hud.hide()
			stage.set_process_input(false)
			last_state={}
			return {"screen":"stage","practice":session.rehearsal,"title":session.data.title,"brand":session.data.brand.name,
				"message":session.data.brand.message,"logo":_logo(session.data.brand)}
		"reveal":
			stage.reveal()
		"next":
			stage._reset_round()
		"exit":
			session.advance_rank()
			_stop()
			if session.rehearsal:
				return {"screen":"draft"}
			return _summary()
		"summary":
			return _summary()
	return {}

func _summary() -> Dictionary:
	var data:=session.data
	var records:=[]
	for i in data.records.size():
		var rec:Dictionary=data.records[i]
		if data.pending and rec.round==data.records[-1].round:
			continue
		var row:Dictionary=rec.duplicate()
		row.index=i
		records.append(row)
	records.reverse()
	return {"screen":"summary","title":data.title,"people":data.people,"records":records,
		"prizes":data.prizes,"counts":session.counts,"key":data.key,"updated":data.updated,"pending":data.pending}

func _interrupted(message:String):
	_stop()
	bridge.interrupted(message)

func _stop():
	if stage:
		remove_child(stage)
		stage.queue_free()
		stage=null
		Engine.max_fps=30
	music.set_cue(Music.Cue.OFF)

func _process(_dt):
	if not stage or waiting or not stage.is_processing() or not stage.galaxy.ready_for_show or stage.pending_replay:
		return
	stage.set_process_input(false)
	var phase:String=["idle","spin","reveal","reveal","win","reset"][stage.state]
	var rank:=stage.pool.prize
	var status:={"phase":phase,"rank":rank,"motion":stage.motion,"enabled":stage.can_draw()}
	if status==last_state:
		return
	last_state=status.duplicate()
	var prize:Dictionary=session.data.prizes[rank]
	status.prize=prize.name
	status.gift=prize.gift
	status.tier=stage.pool.tier
	status.quota=prize.quota
	status.count=session.current.size() if session.data.pending else session.next_count()
	status.awarded=session.counts[rank]
	status.remaining=stage.pool.remaining.size()
	status.switchable=session.can_switch() and session.data.prizes.size()>1
	status.winners=[]
	if phase=="win":
		for rec in session.current:
			status.winners.append(session.data.people[rec.id])
	music.set_cue({"idle":Music.Cue.STANDBY,"spin":Music.Cue.DRAWING,"win":Music.Cue.VICTORY}.get(phase,Music.Cue.REVEAL))
	bridge.update(JSON.stringify(status))
