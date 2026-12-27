extends RefCounted

const Tilt=preload("res://scripts/touch_motion.gd")
const G:=9.81
const STEP:=1./60.
var tilt:=Tilt.new()

func _hold(down:Vector3,rate:=Vector3.ZERO,frames:=60) -> Vector2:
	var result:=Vector2.ZERO
	for i in frames:
		result=tilt.sample(STEP,down*G,rate)
		assert(result.is_finite() and result.length()<1.0001)
	return result

func run():
	var flat:=Vector3.FORWARD
	var upright:=Vector3.DOWN
	assert(_hold(flat)==Vector2.ZERO)
	assert(_hold(flat.rotated(Vector3.DOWN,deg_to_rad(1.9)))==Vector2.ZERO)
	var right:=flat.rotated(Vector3.DOWN,deg_to_rad(8.5))
	assert(_hold(right).distance_to(Vector2(.5,0))<.005)
	assert(_hold(flat.rotated(Vector3.UP,deg_to_rad(25.))).x<-.99)
	assert(_hold(flat.rotated(Vector3.LEFT,deg_to_rad(15.))).y>.99)

	# The display has rotated. Discard stale samples and take the new grip
	# as neutral. Check pitch while upright and roll with either hand.
	tilt.reset()
	assert(_hold(flat,Vector3.ZERO,2)==Vector2.ZERO)
	assert(_hold(upright)==Vector2.ZERO)
	assert(_hold(upright.rotated(Vector3.LEFT,deg_to_rad(10.))).y>.6)
	assert(_hold(upright.rotated(Vector3.BACK,deg_to_rad(10.))).x>.6)
	assert(_hold(upright.rotated(Vector3.FORWARD,deg_to_rad(10.))).x<-.6)
	# Yaw briefly responds even when gravity is unchanged. A constant
	# sensor bias must never accumulate into an ever-growing card angle.
	_hold(upright)
	assert(_hold(upright,Vector3.UP*2.,6).x>.12)
	assert(_hold(upright,Vector3.UP*.03,600).length()<.001)
	# The orientation request can finish before the hand turns the phone.
	# A new grip re-centers. A sustained display tilt stays intentional.
	assert(_hold(Vector3.RIGHT,Vector3.ZERO,90).length()<.001)
	assert(_hold(Vector3.RIGHT.rotated(Vector3.BACK,deg_to_rad(16.)),Vector3.ZERO,120).length()>.98)

	tilt.reset()
	for i in 20:
		assert(tilt.sample(STEP,Vector3.ZERO,Vector3.ZERO,flat*G)==Vector2.ZERO)
	var output:=Vector2.ZERO
	for i in 90:
		output=tilt.sample(STEP,Vector3.ZERO,Vector3.ZERO,right*G)
	assert(output.distance_to(Vector2(.5,0))<.005)
	tilt.drag(Vector2(-200,0),Vector2(412,800))
	assert(tilt.dragging and _hold(right).x<-.99)
	tilt.release()
	var first:=tilt.sample(STEP,right*G,Vector3.ZERO)
	assert(not tilt.dragging and first.x>-.99 and first.x<0.)
	assert(_hold(right).x>.49)

	# No sensors: diagonal drags still drive the cards and spring back.
	tilt.reset()
	tilt.drag(Vector2(300,300),Vector2(800,412))
	assert(_hold(Vector3.ZERO).distance_to(Vector2.ONE.normalized())<.001)
	tilt.release()
	assert(_hold(Vector3.ZERO).length()<.001)
	tilt.sensors_enabled=false
	assert(_hold(flat,Vector3.ONE).length()<.001)
	assert(_hold(upright,Vector3.ONE).length()<.001)
	tilt.sensors_enabled=true
	assert(_hold(right)==Vector2.ZERO)

	# Compare the same physical motion across the stage's frame targets.
	for fps:int in [30,60]:
		tilt.reset()
		_hold(flat)
		for i in fps/2:
			var angle:=deg_to_rad(17.)*(i+1.)/fps
			output=tilt.sample(1./fps,flat.rotated(Vector3.DOWN,angle)*G,Vector3.UP*deg_to_rad(17.))
		assert(output.x>.4 and output.x<.5 and is_zero_approx(output.y))
