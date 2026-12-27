extends RefCounted

const Quality=preload("res://scripts/touch_quality.gd")

func _pick(show,index:int):
	show.quality.pressed.emit()
	assert(show.ui.sheet)
	var row:Button=show.ui.sheet.find_child("Preset%d"%index,true,false)
	assert(row and not row.disabled)
	row.pressed.emit()
	assert(not show.ui.sheet and show.ui.quality.preset==index)
	assert(Quality.new(show.ui.quality._path).preset==index)

func run(show):
	var q:Quality=show.ui.quality
	var crystals:MultiMesh=show.stage.crystals.multimesh
	var pixels:=Vector2i(1080,2400)
	var logical:=Vector2(412,915)
	assert(q.preset==Quality.ULTRA and Engine.max_fps==60)
	assert(q.render_size(logical*.5,logical,pixels)==pixels/2)
	assert(show.stage.collection.prize.caption.size==Vector2i(900,326))
	for sheet in show.stage.library.sheets:
		assert(sheet.get_size()==Vector2(1122,1402))
	assert(Quality.badge_cell(Vector2(128,164),Vector2i(32,4))==Vector2i(128,164))
	var canvas:Vector2i=show.feed.size_2d_override
	var ultra:Vector2i=show.feed.size
	var records:Array=show.stage.pool.records.duplicate(true)
	var actual:Vector2=show.picture.size/show.ui.screen.size*Vector2(show.get_window().size)
	assert(ultra==Vector2i(actual.round()) and show.feed.scaling_3d_scale==1.)
	show.quality.pressed.emit()
	assert(show.ui.sheet)
	show.ui.back()
	assert(not show.ui.sheet and q.preset==Quality.ULTRA and show.feed.size==ultra)
	_pick(show,Quality.HD)
	var hd:Vector2i=show.feed.size
	assert(Engine.max_fps==60 and hd.x<ultra.x)
	assert(q.render_size(logical,logical,pixels)==Vector2i(864,1920))
	assert(show.feed.size_2d_override==canvas and show.feed.scaling_3d_scale==1.)
	_pick(show,Quality.SMOOTH)
	assert(Engine.max_fps==30)
	var smooth:Vector2i=show.feed.size
	var count:=crystals.visible_instance_count
	assert(smooth.x<hd.x and count>0 and count<crystals.instance_count)
	# Ignore one long pause. A sustained slowdown reduces both costs.
	q.sample(3.)
	for i in 30:
		q.sample(.05)
	assert(show.feed.size==smooth)
	for i in 12:
		q.sample(.05)
	assert(show.feed.size.x<smooth.x and crystals.visible_instance_count<count)
	for i in 125:
		q.sample(1./30.)
	assert(show.feed.size.x<smooth.x)
	for i in 60:
		q.sample(1./30.)
	assert(show.feed.size==smooth and crystals.visible_instance_count==count)
	_pick(show,Quality.ULTRA)
	await show.get_tree().process_frame
	assert(q.preset==Quality.ULTRA and Engine.max_fps==60)
	assert(show.feed.size==ultra and show.feed.size_2d_override==canvas)
	assert(crystals.visible_instance_count==-1 and show.stage.pool.records==records)
	var old:=q._path+".legacy"
	for value in ["","native","bad","unknown"]:
		var file:=FileAccess.open(old,FileAccess.WRITE)
		if value:
			assert(file.store_string(value))
		file.close()
		assert(Quality.new(old).preset==Quality.ULTRA)
	assert(DirAccess.remove_absolute(old)==OK)
