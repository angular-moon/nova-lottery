extends Node

# One mix for both windows. Audio is decoded before the show, never on a draw.
const Library = preload("res://scripts/music_library.gd")
enum Cue { OFF, STANDBY, DRAWING, REVEAL, VICTORY, HISTORY }
const LABELS := ["", "待场音乐", "抽奖音乐", "正在揭晓", "中奖音乐", "中奖名单"]
const LEVELS := [0., .50, 1., 1., .90, .40]
const ACTIONS := ["audio", "music", "voice", "music_up", "music_down", "sfx", "sfx_up", "sfx_down"]
signal mix_changed

var library := Library.new()
var settings:Dictionary
var muted := false
var paused := false
var voice_priority := false
var cue := Cue.OFF
var slots:Array[AudioStream] = []
var players:Array[AudioStreamPlayer] = []
var active := -1
var selected := -1
var audition := AudioStreamPlayer.new()
var _crossfade:Tween
var _level:Tween
var _music_bus:int
var _sfx_bus:int

func _ready():
	_music_bus = AudioServer.get_bus_index(&"Music")
	_sfx_bus = AudioServer.get_bus_index(&"SFX")
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = &"Music"
		player.volume_linear = 0.
		add_child(player)
		players.append(player)
	# Audition uses its draft volume, independent of the saved Music bus level.
	add_child(audition)
	_reload()

func defaults() -> Dictionary:
	return library.defaults()

func track_name(index:int, path:String) -> String:
	return library.track_name(index, path)

func check_file(path:String) -> String:
	return library.check_file(path)

func save_settings(draft:Dictionary) -> String:
	var issue := library.save_settings(draft)
	if not issue:
		stop_preview()
		_reload()
		return library.issue
	return issue

func _reload():
	settings = library.load_settings()
	paused = false
	slots.clear()
	for i in 3:
		var path:String = settings.tracks[i]
		var song := library.stream_for(i, path)
		if path and not song:
			library.issue = "部分音乐无法播放，请在「音乐与音效」中重新选择"
		slots.append(song)
	AudioServer.set_bus_mute(_sfx_bus, not settings.sfx_enabled)
	_mix_sfx()
	_mix_volume(false)
	_switch()
	_pause_players()
	mix_changed.emit()

func preview(index:int, path:String, volume:int) -> String:
	var song := library.stream_for(index, path)
	if not song:
		return Library.INVALID
	audition.stream = song
	preview_volume(volume)
	audition.play()
	_pause_players()
	return ""

func preview_volume(volume:int):
	audition.volume_linear = volume * .01

func stop_preview():
	audition.stop()
	audition.stream = null
	_pause_players()

func toggle_mute():
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	mix_changed.emit()

func music_on() -> bool:
	return settings.enabled and not paused

func set_volume(channel:String, value:int):
	var level := clampi(value, 0, 100)
	match channel:
		"music":
			settings.music_volume = level
			_mix_volume()
		"sfx":
			settings.sfx_volume = level
			_mix_sfx()
		_: return
	mix_changed.emit()

func _mix_sfx():
	AudioServer.set_bus_volume_db(_sfx_bus, linear_to_db(settings.sfx_volume * .01))

func command(action:String):
	match action:
		"audio": toggle_mute()
		"music":
			# Resume in place, or start the current cue if disabled at launch.
			if settings.enabled:
				paused = not paused
			else:
				settings.enabled = true
				_switch()
			_pause_players()
			mix_changed.emit()
		"sfx":
			settings.sfx_enabled = not settings.sfx_enabled
			AudioServer.set_bus_mute(_sfx_bus, not settings.sfx_enabled)
			mix_changed.emit()
		"voice":
			if settings.enabled:
				voice_priority = not voice_priority
				_mix_volume()
				mix_changed.emit()
		"music_up", "music_down":
			set_volume("music", settings.music_volume + (5 if action == "music_up" else -5))
		"sfx_up", "sfx_down":
			set_volume("sfx", settings.sfx_volume + (5 if action == "sfx_up" else -5))

func _pause_players():
	for player in players:
		player.stream_paused = not music_on() or audition.playing

func _mix_volume(smooth:=true):
	var gain:float = settings.music_volume * (.002 if voice_priority else .01)
	if _level:
		_level.kill()
	if smooth:
		var before := db_to_linear(AudioServer.get_bus_volume_db(_music_bus))
		_level = create_tween()
		_level.tween_method(_set_gain, before, gain, .18)
	else:
		_set_gain(gain)

func _set_gain(gain:float):
	AudioServer.set_bus_volume_db(_music_bus, linear_to_db(gain))

func current_title() -> String:
	if cue == Cue.REVEAL and settings.duck and selected >= 0:
		return "揭晓中 · 音乐静音"
	return track_name(selected, settings.tracks[selected]) if selected >= 0 else ""

func status_text(action: String = "") -> String:
	if muted:
		return "全部静音    M 恢复"
	if action == "sfx":
		return "音效已开启" if settings.sfx_enabled else "音效已关闭"
	if action in ["sfx_up", "sfx_down"]:
		return "音效音量    %d%%" % settings.sfx_volume
	if action in ["music_up", "music_down"]:
		return "音乐音量    %d%%" % settings.music_volume
	if action == "audio":
		return "已取消全部静音"
	if not settings.enabled:
		return "背景音乐已关闭"
	if paused:
		return "音乐暂停    B 继续"
	if voice_priority:
		return "人声优先    V 恢复"
	return "音乐音量    %d%%" % settings.music_volume

func set_cue(next:Cue):
	if cue != next:
		cue = next
		_switch()

func _slot() -> int:
	if cue == Cue.OFF or not settings.enabled:
		return -1
	var first := -1
	var count := 0
	for i in slots.size():
		if slots[i]:
			if first < 0:
				first = i
			count += 1
	if count <= 1 or not settings.auto_switch:
		return first
	var index := 0
	if cue in [Cue.DRAWING, Cue.REVEAL]:
		index = 1
	elif cue == Cue.VICTORY:
		index = 2
	return index if slots[index] else -1

func _switch():
	selected = _slot()
	var duck:bool = cue == Cue.REVEAL and settings.duck
	var gain:float = 0. if duck else LEVELS[cue]
	if _crossfade:
		_crossfade.kill()
	# Preserve play position through gain-only changes, including a single
	# track running silently under the reveal. A new cue cancels old stops.
	if selected < 0:
		active = -1
	else:
		var song := slots[selected]
		active = _player_for(song)
		var player := players[active]
		if player.stream != song:
			player.stream = song
			player.volume_linear = 0.
			player.play()
			player.stream_paused = paused or audition.playing
	if settings.fade:
		_crossfade = create_tween().set_parallel()
		var duration := .20 if duck else .65
		for i in 2:
			_crossfade.tween_property(players[i], "volume_linear", gain if active == i else 0., duration)
		_crossfade.chain().tween_callback(_stop_unused)
	else:
		if active >= 0:
			players[active].volume_linear = gain
		_stop_unused()

func _player_for(song:AudioStream) -> int:
	for i in 2:
		if players[i].stream == song:
			return i
	for i in 2:
		if not players[i].stream:
			return i
	# A third cue interrupted the crossfade. Replace its quieter side.
	return 0 if players[0].volume_linear < players[1].volume_linear else 1

func _stop_unused():
	for i in 2:
		if i != active:
			players[i].stop()
			players[i].stream = null
			players[i].volume_linear = 0.
