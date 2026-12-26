extends RefCounted

# Shared only by successive stages in the same app. Materials, nodes and
# animation state still belong to the individual performance.
var library:=preload("res://scripts/portraits.gd").new()
var forms:Array[ImmediateMesh]=[]
var _people:Array=[]
var _badges:ImageTexture

func attach(stage):
	stage.library=library
	stage.regalia.forms=forms
	stage.galaxy.assets=self
	stage.return_requested.connect(stage.galaxy.cancel_loading.unbind(1))

# Hold one atlas at most. A draft can be reimported with the same number
# of people, and each badge's index depends on the exact roster order.
func keep_roster(people:Array) -> ImageTexture:
	if _badges and (_people!=people or not _badges.get_rid().is_valid()):
		_badges=null
		_people.clear()
	return _badges

func remember_badges(people:Array,texture:ImageTexture):
	_people=people.duplicate(true)
	_badges=texture
