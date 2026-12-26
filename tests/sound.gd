extends SceneTree

const Sound = preload("res://scripts/sound.gd")
const Grades = preload("res://scripts/grades.gd")
const Motion = preload("res://scripts/motion.gd")
var sound := Sound.new()

func _initialize():
	run.call_deferred()

func run():
	root.add_child(sound)
	var players := sound.players
	for player in players.values():
		assert(player.bus == &"SFX" and not player.playing)
		assert(player.stream and not player.stream.loop)

	for rank in Grades.RARITY.size():
		sound.set_grade(rank)
		var until_impact:float = Grades.HEARTBEATS[0] if rank == 0 else Grades.INTRO[rank]
		var reveal:float = Grades.REVEAL[rank]
		var flip_at:float = Grades.FLIP * reveal / Grades.FINISH
		assert(players.charge.stream.get_length() < until_impact)
		assert(players.flip.stream.get_length() > reveal - flip_at)
		for key in Sound.REVEAL:
			var player := players[key]
			if key == "brake" and rank == 3:
				assert(not player.stream)
				continue
			assert(not player.stream.loop and player.pitch_scale == 1.)
			assert(player.stream.resource_path.ends_with(key + "_" + Grades.RARITY[rank].to_lower() + ".ogg"))
		if rank < 3:
			var suspension:float = (Grades.FLIP - Grades.BRAKE) * reveal / Grades.FINISH
			assert(absf(players.brake.stream.get_length() - suspension) < .02)
	print("PASS reveal timing, heartbeat gap and original pitch at all tiers")

	for motion in Motion.NAMES.size():
		sound.start_spin(motion)
		sound.play("flyby")
		for key in Sound.SPIN:
			assert(players[key].stream == Sound.SPIN[key][motion] and not players[key].stream.loop)
		assert(players.start.stream.get_length() > Motion.RAMP[motion])
		assert(players.flyby.stream.get_length() / Sound.PASS_PITCH.min() <= Motion.FLYBY[motion])
		assert(players.flyby.pitch_scale == 1. and players.flyby.volume_db == 0.)
		sound.play("flyby")
		assert(players.flyby.pitch_scale != 1.)
		sound.cancel_spin()
		sound._release.custom_step(.12)
		assert(not players.start.playing and not players.flyby.playing)

	sound.start_spin(Motion.ORBIT)
	sound.cancel_spin()
	var interrupted := sound._release
	sound.start_spin(Motion.NOVA)
	assert(not interrupted.is_valid() and players.start.playing)
	assert(players.start.volume_db == 0.)
	sound.play("flyby")
	sound.play("charge")
	sound._release.custom_step(.12)
	assert(players.charge.playing and not players.flyby.playing and not players.start.playing)
	sound.toggle()
	sound.start_spin(Motion.HELIX)
	sound.play("flip")
	for player in players.values():
		assert(not player.playing)
	sound.toggle()
	assert(players.tick.playing and not players.charge.playing)
	sound.play("flip")
	sound.reset_round()
	sound._release.custom_step(.30)
	assert(players.reset.playing and not players.flip.playing)
	print("PASS flybys, early stop, restart, silent draws, unmute and folding")
	sound.queue_free()
	for i in 8:
		await process_frame
	print("NOVA_TEST_DONE sound")
	quit()
