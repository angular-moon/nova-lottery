extends RefCounted

# Exercise the actual award meshes without advancing the session or drawing
# another winner. This runs in the display test after a four-person reveal.
func run(stage):
	var group=stage.collection
	var cards:Array=group.active_cards
	assert(stage.done() and cards.size()==4)
	var records:Array=stage.session.data.records.duplicate(true)
	var grid:bool=group.portrait_grid
	var spread:float=group.spread
	var tilt:Vector2=group.tilt
	group.spread=1.
	for portrait in [true,false]:
		group.portrait_grid=portrait
		var bounds:Vector2=group.GRID_FRAME if portrait else Vector2(1920,1080)
		for age in [group.FLIP-.2,group.FLIP+.2,group.FINISH]:
			group.emerge(age,stage.elapsed)
			for i in cards.size():
				var card=cards[i]
				assert(card.visible and card.face_up==(age>=group.FLIP))
				if portrait:
					assert((card.position.x<0.)==(i%2==0))
					assert((card.position.y>0.)==(i<2))
				else:
					assert(i==0 or card.position.x>cards[i-1].position.x)
		var landed:=PackedVector3Array()
		for card in cards:
			landed.append(card.position)
		for direction:Vector2 in [Vector2.LEFT,Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE,-Vector2.ONE]:
			group.tilt=direction
			group.present(.016,stage.elapsed,Vector2(960,540),-1.)
			for i in cards.size():
				var card=cards[i]
				assert(card.position.distance_to(landed[i])<.04)
				assert(card.lean.is_equal_approx(direction.normalized()))
				assert(is_equal_approx(rad_to_deg(card.rotation.length()),8.) and card.lift==0.)
				assert(is_equal_approx(card.surfaces[0].get_shader_parameter("shine"),1.))
				assert(card.surfaces[1].get_shader_parameter("tilt").is_equal_approx(card.lean))
				assert(card.surfaces[2].get_shader_parameter("tilt").length()<1.)
				var face:MeshInstance3D=card.find_children("*","MeshInstance3D",false,false)[1]
				for corner in [Vector2.ONE,-Vector2.ONE,Vector2(-1,1),Vector2(1,-1)]:
					var v:Vector2=corner*face.mesh.size*.5
					var p:Vector2=stage.galaxy.camera.unproject_position(face.to_global(Vector3(v.x,v.y,0.)))
					assert(Rect2((stage.lens_rect.size-bounds)*.5,bounds).has_point(p))
		group.tilt=Vector2.ZERO
		group.present(.016,stage.elapsed,Vector2.ZERO,0.)
		assert(cards[0].lean.is_equal_approx(-Vector2.ONE.normalized()))
		group.present(.016,stage.elapsed,Vector2.ZERO,.5)
		for card in cards:
			assert(not card.visible and card.lean.is_zero_approx())
	group.portrait_grid=grid
	group.spread=spread
	group.tilt=tilt
	group.present(.016,stage.elapsed,Vector2.ZERO,-1.)
	assert(stage.done() and stage.session.data.records==records)
