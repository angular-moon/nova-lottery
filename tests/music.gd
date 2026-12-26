extends SceneTree

const Paths = preload("res://tests/paths.gd")
const Music = preload("res://scripts/music_manager.gd")
const Cue = Music.Cue
var music := Music.new()
var folder := ProjectSettings.globalize_path(Paths.temp("music"))

class RejectConfig extends Music.Library:
	func _write(path: String, data: PackedByteArray) -> bool:
		return false if path.get_file() == SETTINGS else super._write(path, data)

func check_transactions():
	var destination := folder.path_join("transaction")
	var lib := Music.Library.new(destination)
	var draft := lib.defaults()
	var source := "res://audio/sfx/tick.ogg"
	var managed := destination.path_join(FileAccess.get_sha256(source) + ".ogg")
	draft.tracks = [source, "missing.ogg", ""]
	assert(lib.save_settings(draft) and not FileAccess.file_exists(managed))
	draft.tracks = [source, source, ""]
	assert(RejectConfig.new(destination).save_settings(draft) and not FileAccess.file_exists(managed))
	assert(not lib.save_settings(draft))
	var restored := lib.load_settings()
	assert(restored.tracks == [managed, managed, ""])
	restored.tracks[0] = ""
	assert(not lib.save_settings(restored) and FileAccess.file_exists(managed))
	var lock := destination.path_join(".saving")
	assert(DirAccess.make_dir_absolute(lock) == OK)
	assert(lib.save_settings(lib.defaults()) and FileAccess.file_exists(managed))
	assert(DirAccess.remove_absolute(lock) == OK)
	var other := "res://audio/sfx/reset.ogg"
	var unrelated := destination.path_join(FileAccess.get_sha256(other) + ".ogg")
	assert(DirAccess.copy_absolute(ProjectSettings.globalize_path(other), unrelated) == OK)
	assert(not lib.save_settings(lib.defaults()))
	assert(not FileAccess.file_exists(managed) and FileAccess.file_exists(unrelated))
	assert(lib.load_settings() == lib.defaults())

func _initialize():
	run.call_deferred()

func run():
	assert(DirAccess.make_dir_absolute(folder) == OK)
	check_transactions()
	music.library = Music.Library.new(folder)
	root.add_child(music)
	assert(music.cue == Cue.OFF and music.active == -1)
	for i in 3:
		var song := music.slots[i] as AudioStreamOggVorbis
		assert(song and song.loop and song.get_length() > 20.)
	assert(music.players.size() == 2 and music.players[0].bus == &"Music")
	assert(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"SFX"))), .8))
	music.set_cue(Cue.STANDBY)
	var first := music.active
	assert(music.players[first].playing and music.selected == 0)
	music.set_cue(Cue.DRAWING)
	assert(music.players[1-first].playing and music.players[first].playing)
	music.set_cue(Cue.STANDBY)
	assert(music.active == first)
	# Resolve interrupted transitions deterministically, even in headless mode.
	music._crossfade.custom_step(1.)
	assert(music.players[first].playing and not music.players[1-first].playing)
	assert(is_equal_approx(music.players[first].volume_linear, .5))
	music.set_cue(Cue.DRAWING)
	music._crossfade.custom_step(1.)
	music.set_cue(Cue.REVEAL)
	music._crossfade.custom_step(.25)
	assert(music.players[music.active].volume_linear < .001)
	music.command("voice")
	music._level.custom_step(.3)
	assert(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music"))), .07))
	music.command("music")
	music.set_cue(Cue.VICTORY)
	assert(music.selected == 2 and music.players[music.active].stream_paused)
	music.command("audio")
	assert(AudioServer.is_bus_mute(0))
	music.command("audio")
	assert(not AudioServer.is_bus_mute(0) and music.paused and music.voice_priority)
	music.command("music")
	assert(not music.players[music.active].stream_paused)
	assert(not music.preview(0, "@default", 23))
	assert(music.audition.playing and music.players[music.active].stream_paused)
	music.stop_preview()
	assert(not music.audition.playing and not music.players[music.active].stream_paused)
	music.command("voice")
	for i in 25:
		music.command("music_down")
	assert(music.settings.music_volume == 0)
	music.command("music_up")
	assert(music.settings.music_volume == 5)
	print("PASS bundled loops, interrupted fades, reveal, mute, pause, voice priority and audition")
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	music.command("sfx")
	assert(AudioServer.is_bus_mute(sfx_bus) and not music.muted and music.music_on())
	music.command("audio")
	music.set_volume("sfx", 43)
	music.set_volume("music", 62)
	music._level.custom_step(.3)
	assert(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(sfx_bus)), .43))
	assert(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music"))), .62))
	assert(AudioServer.is_bus_mute(0) and AudioServer.is_bus_mute(sfx_bus))
	music.command("audio")
	assert(not AudioServer.is_bus_mute(0) and AudioServer.is_bus_mute(sfx_bus))
	music.command("sfx")
	assert(not AudioServer.is_bus_mute(sfx_bus) and music.settings.sfx_volume == 43)
	music.set_volume("sfx", 99)
	music.command("sfx_up")
	assert(music.settings.sfx_volume == 100)
	music.set_volume("sfx", 2)
	music.command("sfx_down")
	assert(music.settings.sfx_volume == 0 and music.settings.music_volume == 62)
	print("PASS independent live levels, effects toggle and master mute restoration")
	var draft := music.defaults()
	draft.fade = false
	draft.tracks = ["", "@default", ""]
	draft.sfx_volume = 0
	assert(not music.save_settings(draft))
	var only := music.active
	for cue in [Cue.STANDBY, Cue.DRAWING, Cue.REVEAL, Cue.VICTORY, Cue.HISTORY]:
		music.set_cue(cue)
		assert(music.active == only and music.selected == 1)
		assert((music.players[only].volume_linear < .001) == (cue == Cue.REVEAL))
	draft.auto_switch = false
	draft.duck = false
	draft.tracks = ["@default", "@default", ""]
	assert(not music.save_settings(draft))
	music.set_cue(Cue.REVEAL)
	assert(music.selected == 0 and music.players[music.active].volume_linear > .9)
	draft.enabled = false
	draft.sfx_enabled = false
	assert(not music.save_settings(draft))
	assert(music.active == -1 and not music.players[0].playing and not music.players[1].playing)
	assert(not music.library.load_settings().sfx_enabled and AudioServer.is_bus_mute(sfx_bus))
	music.command("sfx")
	music.command("sfx_up")
	assert(not music.music_on() and music.settings.sfx_volume == 5 and not AudioServer.is_bus_mute(sfx_bus))
	music.command("music")
	assert(music.music_on() and music.active >= 0)
	var legacy := draft.duplicate(true)
	legacy.erase("sfx_enabled")
	assert(music.library._options(legacy).sfx_enabled)
	assert(not music.preview(1, "@default", 25))
	music.stop_preview()
	var path := folder.path_join("测试音乐.wav")
	var sample := AudioStreamWAV.new()
	sample.data = PackedByteArray([0,1,2,3,4,5,6,7,8,9,8,7,6,5,4,3,2,1,0,0])
	assert(sample.save_to_wav(path) == OK)
	assert(not music.check_file(path))
	draft = music.defaults()
	draft.tracks = [path, "res://audio/drawing.ogg", ""]
	draft.music_volume = 42
	assert(not music.save_settings(draft))
	assert(DirAccess.remove_absolute(path) == OK)
	assert(not music.save_settings(music.settings))
	var restored := Music.Library.new(folder)
	var copy := restored.load_settings()
	assert(not restored.issue and copy.music_volume == 42 and not copy.tracks[2])
	assert(restored.track_name(0, copy.tracks[0]) == path.get_file())
	assert(restored.stream_for(0, copy.tracks[0]).loop_mode == AudioStreamWAV.LOOP_FORWARD)
	assert(restored.stream_for(1, copy.tracks[1]).loop)
	assert(music.check_file(path) and music.save_settings(draft))
	assert(restored.load_settings() == copy)
	var bad := FileAccess.open(copy.tracks[0], FileAccess.WRITE)
	bad.store_string("broken")
	bad.close()
	assert(restored.load_settings().tracks[0] == "@default" and restored.issue)
	assert(restored.check_file(copy.tracks[0]))
	print("PASS one-track mode, mix settings, offline imports, invalid files and damaged copy fallback")
	Paths.cleanup(folder)
	music.queue_free()
	for i in 8:
		await process_frame
	print("NOVA_TEST_DONE music")
	quit()
