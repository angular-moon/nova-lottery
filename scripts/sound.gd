extends Node

# One-shot stereo effects, generated once. No audio is played until the user acts.
const HZ := 24000
const LENGTH := {
	"tick": .18, "start": 2.05, "flyby": .42, "flyby_reverse": .42,
	"charge": 1.30, "burst": .83, "brake": .99, "flip": 2.12, "heart": .65
}
# Leave headroom for overlapping passes and for the impact decaying into the brake.
const PEAK := {
	"tick": .16, "start": .37, "flyby": .23, "flyby_reverse": .23,
	"charge": .61, "burst": .71, "brake": .39, "flip": .55, "heart": .52
}
var players := {}
var muted := false
var pass_number := 0

func _ready():
	var rng := RandomNumberGenerator.new()
	rng.seed = 882
	for key in LENGTH:
		var source := AudioStreamPlayer.new()
		source.stream = synthesize(key, rng)
		add_child(source)
		players[key] = source

func synthesize(key: String, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = LENGTH[key]
	var gain: float = PEAK[key] * 32767.
	var frames := int(HZ * duration)
	var data := PackedByteArray()
	data.resize(frames * 4)
	var low := 0.
	var mid := 0.
	var pan := 0.
	var reverse := key == "flyby_reverse"
	for i in frames:
		var t := float(i) / HZ
		var x := t / duration
		var white := rng.randf_range(-1., 1.)
		low = lerpf(low, white, .047)
		mid = lerpf(mid, white, .28)
		var air := mid - low
		var v := 0.
		var side := 0.
		match key:
			"heart":
				for offset in [0.,.175]:
					var d:float=t-offset
					if d>=0.:
						v+=sin(TAU*(69.-offset*80.)*d+1.-exp(-d*50.))*exp(-d*15.)*smoothstep(0.,.017,d)
			"tick":
				v = .77 * sin(t * TAU * 970.) * exp(-24. * t)
			"start":
				# Launch impulse under a rising turbine and gathering wind.
				v = (.93 * sin(TAU * 63. * t - 4. * exp(-t * 58.)) + mid) * exp(-6. * t)
				v += (.44 * sin(TAU * (49. + 24. * t) * t) + low * 1.7 + air * .62) * sin(PI * x)
			"flyby", "flyby_reverse":
				# Doppler shift and stereo crossing peak about 155 ms after trigger.
				var pass_time := x - .37
				var envelope := 1. / (1. + 54. * pass_time * pass_time)
				pan = tanh(5.6 * pass_time) * (-.8 if reverse else .8)
				var phase := TAU * (345. - 275. * x + 90. * x * x) * t
				v = (2.5 * air + low + .21 * sin(phase)) * envelope
				v += .53 * white * exp(-absf(pass_time) * 63.)
			"charge":
				# The last 300 ms before ignition are silent.
				v = (low * 2. + air * (x + .3) + .39 * sin(TAU * (78. + 208. * x * x) * t)) * x * x
				v += .19 * sin(TAU * 54. * t) * sin(PI * x)
			"burst":
				# Initial crack, descending bass impulse and fast-fading debris.
				v = (.99 * sin(TAU * 48. * t - 13. * exp(-31. * t)) + low * 3.) * exp(-4.7 * t)
				v += (mid * 1.45 + white * exp(-36. * t)) * exp(-6.4 * t)
				side = .23 * (white - mid) * exp(-7. * t)
			"brake":
				# Time stretches into a low suspended rumble before the reveal.
				var phase := TAU * (41. * t + 13. * (1. - exp(-28. * t)))
				v = (.62 * sin(phase) + 1.6 * low + air) * exp(-5.4 * t)
				v += .3 * sin(TAU * 43. * t) * sin(PI * x)
				v += air * .82 * x * x * x
			"flip":
				# A sharp foil snap and an inharmonic glass resonance. Offset the
				# reflected partials slightly in stereo to leave room in the center.
				v = (white * .98 + sin(TAU * t * (2010. - 910. * x))) * exp(-78. * t)
				v += .67 * sin(TAU * t * 92. - 3. * exp(-63. * t)) * exp(-11. * t)
				v += (.25 * sin(TAU * 1261. * t) + .14 * sin(TAU * 2165. * t)) * exp(-2.47 * t)
				v += (.13 * sin(TAU * 3390. * t) + air * .43) * exp(-4.8 * t)
				side = .13 * sin(TAU * 1263. * t) * sin(t * 16.) * exp(-1.96 * t)
		var fade := gain * smoothstep(0., .002, t) * smoothstep(0., .037, duration - t)
		data.encode_s16(i * 4, int(tanh(v * (1. - pan) + side) * fade))
		data.encode_s16(i * 4 + 2, int(tanh(v * (1. + pan) - side) * fade))

	var audio := AudioStreamWAV.new()
	audio.mix_rate = HZ
	audio.stereo = true
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.data = data
	return audio

func play(key: String):
	if muted:
		return
	if key == "start":
		pass_number = 0
	elif key == "flyby":
		if pass_number % 2:
			key = "flyby_reverse"
		pass_number += 1
	elif key == "charge":
		# Fast double taps should still produce silence when the core collapses.
		players.start.stop()
		players.flyby.stop()
		players.flyby_reverse.stop()
	players[key].play()

func toggle():
	muted = not muted
	for p in players.values():
		p.stop()
	if not muted:
		play("tick")

func set_grade(rank:int):
	players.charge.pitch_scale=[.56,1.,1.29,2.1][rank]
	players.burst.pitch_scale=[.76,.93,1.32,1.77][rank]
	players.burst.volume_db=[0.,-1.,-3.,-8.][rank]
	players.flip.pitch_scale=[.85,1.,1.29,1.57][rank]
	players.brake.pitch_scale=[.54,.8,1.3,1.][rank]
