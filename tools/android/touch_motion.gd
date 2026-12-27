extends RefCounted

# Screen space, like a drag: right and down are positive. Godot's Android
# input handler already remaps all three sensors for each display rotation.
const DEAD_ZONE:=deg_to_rad(2.)
const FULL_TILT:=deg_to_rad(15.)

var sensors_enabled:=true:
	set(value):
		if sensors_enabled!=value:
			sensors_enabled=value
			reset()
var dragging:=false
var _finger:=Vector2.ZERO
var _output:=Vector2.ZERO
var _settle:=.1
var _grip:=Vector3.ZERO
var _align:=Quaternion.IDENTITY
var _angle:=Vector2.ZERO
var _new_grip:=Vector3.ZERO
var _held:=0.

func reset():
	dragging=false
	_output=Vector2.ZERO
	# The first samples after a rotation can belong to the previous screen.
	_settle=.1
	_grip=Vector3.ZERO
	_angle=Vector2.ZERO
	_held=0.

# A user can press the orientation button before physically turning the
# phone. Treat a sustained, much larger movement as a new resting position.
func _changed_grip(down:Vector3,dt:float) -> bool:
	if _grip.angle_to(down)<deg_to_rad(40.):
		_held=0.
		return false
	if _held==0. or _new_grip.angle_to(down)>DEAD_ZONE:
		_new_grip=down
		_held=0.
	_held+=dt
	return _held>=.35

func drag(offset:Vector2,area:Vector2):
	dragging=true
	var radius:=clampf(minf(area.x,area.y)*.32,56.,170.)
	_finger=(offset/radius).limit_length()

func release():
	dragging=false

func update(dt:float) -> Vector2:
	if not sensors_enabled:
		return sample(dt,Vector3.ZERO,Vector3.ZERO)
	return sample(dt,Input.get_gravity(),Input.get_gyroscope(),Input.get_accelerometer())

func sample(dt:float,gravity:Vector3,gyro:Vector3,accel:=Vector3.ZERO) -> Vector2:
	dt=clampf(dt,0.,.1)
	var target:=Vector2.ZERO
	# Fall back to the accelerometer on phones without fused gravity.
	# Ignore samples far from 1 g, e.g. when the phone is picked up.
	var down:=gravity if not gravity.is_zero_approx() else accel
	if sensors_enabled and absf(down.length()-9.81)<1.65:
		down=down.normalized()
		if _grip.is_zero_approx() or _settle>0. or _changed_grip(down,dt):
			_settle-=dt
			_grip=down
			_align=Quaternion(_grip,Vector3.FORWARD)
			_angle=Vector2.ZERO
			_held=0.
		else:
			# Express gravity relative to the grip, including an upright phone
			# where the screen's Y reading alone barely changes with pitch.
			var local:=_align*down
			var direction:=Vector2(local.x,-local.y).normalized()
			var measured:=direction*Vector3.FORWARD.angle_to(local)
			# Pitch/yaw plus the roll component visible in this grip. Anchor
			# integration to gravity so bias and unobservable yaw decay away.
			var rate:=Vector2(gyro.y,gyro.x)+Vector2(_grip.y,_grip.x)*gyro.z
			var correction:=5. if gravity.is_zero_approx() else 9.
			_angle=(_angle+rate.limit_length(4.)*dt).lerp(measured,1.-exp(-correction*dt))
			var amount:=inverse_lerp(DEAD_ZONE,FULL_TILT,_angle.length())
			target=_angle.normalized()*clampf(amount,0.,1.)
	_output=_output.lerp(_finger if dragging else target,1.-exp(-16.*dt))
	return _output
