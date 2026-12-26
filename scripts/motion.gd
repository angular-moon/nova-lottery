extends RefCounted

# Choreography is independent of the prize tier, roster and drawing order.
const INHERIT := -1
enum { ORBIT, HELIX, METEOR, NOVA }
const NAMES := ["星轨汇聚","双星螺旋","流星飞雨","新星迸发"]
const RAMP := [1.52,1.18,.94,.83]
const FLYBY := [.78,.64,.53,.46]
const SPEED := [.155,.215,.32,.39]

static func valid(value:Variant,allow_inherit:bool=false) -> bool:
	return value is int and value>=(INHERIT if allow_inherit else 0) and value<NAMES.size()
