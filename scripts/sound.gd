extends Node

# Short, stereo one-shots. Keep every stream resident before the first draw.
const COMMON := {
	"tick": preload("res://audio/sfx/tick.ogg"),
	"heart": preload("res://audio/sfx/heart.ogg"),
	"reset": preload("res://audio/sfx/reset.ogg"),
}
# In Motion.NAMES order. The launch crests with the animation's acceleration.
const SPIN := {
	"start": [
		preload("res://audio/sfx/start_orbit.ogg"),
		preload("res://audio/sfx/start_helix.ogg"),
		preload("res://audio/sfx/start_meteor.ogg"),
		preload("res://audio/sfx/start_nova.ogg"),
	],
	"flyby": [
		preload("res://audio/sfx/flyby_orbit.ogg"),
		preload("res://audio/sfx/flyby_helix.ogg"),
		preload("res://audio/sfx/flyby_meteor.ogg"),
		preload("res://audio/sfx/flyby_nova.ogg"),
	],
}
# In Grades.RARITY order. Each attack and release is cut to the stage clock.
# SR goes straight from impact to flip, with the short rush in its impact.
const REVEAL := {
	"charge": [
		preload("res://audio/sfx/charge_sp.ogg"),
		preload("res://audio/sfx/charge_ur.ogg"),
		preload("res://audio/sfx/charge_ssr.ogg"),
		preload("res://audio/sfx/charge_sr.ogg"),
	],
	"burst": [
		preload("res://audio/sfx/burst_sp.ogg"),
		preload("res://audio/sfx/burst_ur.ogg"),
		preload("res://audio/sfx/burst_ssr.ogg"),
		preload("res://audio/sfx/burst_sr.ogg"),
	],
	"brake": [
		preload("res://audio/sfx/brake_sp.ogg"),
		preload("res://audio/sfx/brake_ur.ogg"),
		preload("res://audio/sfx/brake_ssr.ogg"),
		null,
	],
	"flip": [
		preload("res://audio/sfx/flip_sp.ogg"),
		preload("res://audio/sfx/flip_ur.ogg"),
		preload("res://audio/sfx/flip_ssr.ogg"),
		preload("res://audio/sfx/flip_sr.ogg"),
	],
}
const PASS_PITCH := [1., .963, 1.024, .985, 1.043]
const PASS_DB := [0., -2.4, -.5, -3.1, -1.2]

var players: Dictionary[String, AudioStreamPlayer] = {}
var muted := false
var pass_number := 0
var _release: Tween

func _ready():
	for key in COMMON:
		_add_player(key, COMMON[key])
	for key in SPIN:
		_add_player(key, SPIN[key][0])
	for key in REVEAL:
		_add_player(key, REVEAL[key][0])

func _add_player(key:String, stream:AudioStream):
	var source := AudioStreamPlayer.new()
	source.bus = &"SFX"
	source.stream = stream
	add_child(source)
	players[key] = source

func set_grade(rank:int):
	for key in REVEAL:
		players[key].stream = REVEAL[key][rank]

func start_spin(motion:int):
	# A cancelled spin can be restarted during its fade.
	if _release:
		_release.kill()
	for key in SPIN:
		players[key].stop()
		players[key].stream = SPIN[key][motion]
	pass_number = 0
	play("start")

func cancel_spin():
	_fade_out(SPIN.keys(), .09)
	play("tick")

func reset_round():
	_fade_out(["flip"], .26)
	play("reset")

func _fade_out(keys:Array, seconds:float):
	if _release:
		_release.kill()
		_release = null
	for key in keys:
		var player := players[key]
		if player.playing:
			if not _release:
				_release = create_tween().set_parallel()
			_release.tween_property(player, "volume_linear", 0., seconds)
			_release.tween_callback(player.stop).set_delay(seconds)

func play(key:String):
	var player := players[key]
	if muted or not player.stream:
		return
	player.volume_db = 0.
	if key == "charge":
		_fade_out(SPIN.keys(), .075)
	elif key == "flyby":
		# Subtle changes keep a long spin from sounding like a metronome.
		player.pitch_scale = PASS_PITCH[pass_number % PASS_PITCH.size()]
		player.volume_db = PASS_DB[pass_number % PASS_DB.size()]
		# Let the music carry longer draws while the host is speaking.
		player.volume_db -= minf(pass_number * .45, 3.)
		pass_number += 1
	player.play()

func toggle():
	muted = not muted
	if _release:
		_release.kill()
	for player in players.values():
		player.stop()
	if not muted:
		play("tick")
