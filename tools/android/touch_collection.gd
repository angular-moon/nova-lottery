extends "res://scripts/collection.gd"

# Keep the full meshes (including the transparent edge and foil halo) inside
# the safe frame even at maximum tilt. Coordinates share the stage's origin.
const GRID_FRAME:=Vector2(1080,1480)
const MAX_ANGLE:=8.*PI/180.
var portrait_grid:=false
var tilt:=Vector2.ZERO
var _held_tilt:=Vector2.ZERO

func award_slot(index:int) -> Vector2:
	if portrait_grid and active_cards.size()==4:
		return Vector2(960.+(index%2-.5)*480.,540.+(index/2-.5)*660.)
	return super.award_slot(index)

func _group_emerge(age:float,t:float):
	super._group_emerge(age,t)
	if portrait_grid and active_cards.size()==4:
		# The shared reveal already flies to each column. Open the rows in
		# proportion to the growing cards so the backs separate before the flip.
		for i in active_cards.size():
			var card:=active_cards[i]
			card.position.y+=(REST_Y-award_slot(i).y)*card.scale.x/HALF_WIDTH[4]

func present(_dt:float,t:float,mouse:Vector2,exit_time:float):
	# Use the shared positions, bob and exit turn, with no desktop hover.
	# The phone input is already filtered. Freeze it as the cards fold away.
	for card in active_cards:
		card.lean=Vector2.ZERO
	super.present(0.,t,mouse,exit_time)
	if exit_time<0.:
		_held_tilt=tilt.limit_length()
	var direction:=_held_tilt*(1.-smoothstep(0.,.32,exit_time))
	for card in active_cards:
		card.rotation+=Vector3(-direction.y,direction.x,0.)*MAX_ANGLE
		# Use the full excursion for the foil and portrait (their shaders
		# scroll in opposite directions), keeping the engraving legible.
		card.lean=direction
		card.surfaces[0].set_shader_parameter("tilt",direction)
		card.surfaces[0].set_shader_parameter("shine",direction.length())
		card.surfaces[1].set_shader_parameter("tilt",direction)
		card.surfaces[2].set_shader_parameter("tilt",direction*.65)
