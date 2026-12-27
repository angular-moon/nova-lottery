extends "res://tests/ui_test.gd"

const Stage = preload("res://scripts/stage.gd")
const Pool = preload("res://scripts/draw_pool.gd")
const Portraits = preload("res://scripts/portraits.gd")
const Grades = preload("res://scripts/grades.gd")
const Relic = preload("res://scripts/relic.gd")

func _initialize():
	test.call_deferred()

func uv(rect:Rect2) -> Vector4:
	return Vector4(rect.position.x,rect.position.y,rect.size.x,rect.size.y)

func check_art(card:Relic, stage:Stage, actor:int):
	assert(card.actor==actor)
	assert(card.surfaces[1].get_shader_parameter("heroes")==stage.library.sheets[actor/4])
	assert(card.surfaces[1].get_shader_parameter("cell_rect").is_equal_approx(uv(Portraits.bounds(actor))))

func check_roster():
	var example := Pool.new("res://participants.example.csv")
	assert(example.issue.is_empty() and example.people.size()==4)
	assert(example.people[0].code=="0012" and example.people[0].actor==0)
	assert(example.people[1].actor==4)
	assert(Portraits.gender(example.people[2].actor)=="男")
	assert(example.people[3].actor==Portraits.choose("0015",""))
	var counts := {"男":0,"女":0}
	for actor in Portraits.TOTAL:
		counts[Portraits.gender(actor)] += 1
		assert(Portraits.bounds(actor).encloses(Portraits.face(actor)))
	assert(counts["男"]==24 and counts["女"]==24)
	var path := Paths.temp("roster") + ".csv"
	for row in ["001,张三,女,1","001,张三,男,49","001,张三,男,1\n001,李四,女,2","002,,男,"]:
		var file := FileAccess.open(path,FileAccess.WRITE)
		file.store_string("编号,姓名,性别,角色编号\n"+row)
		file.close()
		var invalid := Pool.new(path)
		assert(not invalid.issue.is_empty() and invalid.remaining.is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func check_streams(stage:Stage):
	var tracks := stage.galaxy.streams
	var original := tracks.spread
	for index in Stage.Motion.NAMES.size():
		stage.galaxy.set_motion(index)
		for spread in [1.,1.44]:
			tracks.spread=spread
			check_tracks(stage,index)
	tracks.spread=original
	stage.galaxy.set_motion(stage.motion)
	stage.galaxy.assign_cards(stage.pool.remaining)

func check_atlas(stage:Stage):
	var material:ShaderMaterial=stage.galaxy.materials.cards
	var cases:={1:Vector2(1,1),32:Vector2(32,1),33:Vector2(32,2),1024:Vector2(32,32)}
	assert(material.get_shader_parameter("badge_grid")==cases[1024])
	for n in cases:
		var grid:Vector2=cases[n]
		assert(Vector2(Stage.Galaxy.Badges.grid_for(n))==grid)
		# The 1,000-person show already exercised the largest texture.
		if n<1024:
			await stage.galaxy.make_atlas(stage.pool.people.slice(0,n),stage.font)
			assert(material.get_shader_parameter("badge_grid")==grid)
			var atlas:Texture2D=material.get_shader_parameter("badges")
			assert(atlas.get_size()==grid*Stage.Galaxy.Badges.CELL)

func check_tracks(stage:Stage,index:int):
	var tracks := stage.galaxy.streams
	for n in [0,1,4,tracks.COUNT+1]:
		stage.galaxy.assign_cards(range(n))
		# Exercise many wraps with just one more person than there are slots.
		for frame in 240:
			tracks.advance(.25,1.,0.,1.,frame*.25,Color.WHITE)
			var seen := {}
			for card in tracks.cards:
				if not card.visible:
					continue
				var id := int(card.get_instance_shader_parameter("badge_data").x)
				assert(id>=0 and id<n and not seen.has(id))
				seen[id]=true
				var screen := stage.galaxy.camera.unproject_position(card.global_position)
				assert(screen.distance_to(root.get_visible_rect().get_center())>245.)
			if n<=4:
				assert(seen.size()==n)
			elif index==Stage.Motion.ORBIT:
				assert(seen.size()>10)
			else:
				assert(seen.size()>=4)

func check_sealed_badge(badge:MeshInstance3D):
	var data:Vector4=badge.get_instance_shader_parameter("badge_data")
	assert(data==Vector4(0.,0.,1.,data.w))
	assert(data.w>=0. and data.w<=1.)

func check_sr_gather(stage:Stage):
	var galaxy:=stage.galaxy
	assert(galaxy.rank==3)
	# Sample the approach independently of the display test's frame rate.
	for motion in Stage.Motion.NAMES.size():
		galaxy.set_motion(motion)
		for count in range(1,5):
			galaxy.select_group(count)
			var previous:Array[Vector2]=[]
			for frame in range(1,33):
				galaxy.lock_badge(frame/60.)
				for i in count:
					var badge:=galaxy.selected_cards[i]
					assert(badge.visible)
					check_sealed_badge(badge)
					var point:=galaxy.camera.unproject_position(badge.global_position)
					assert(root.get_visible_rect().has_point(point))
					if frame==1:
						assert(is_zero_approx(badge.get_instance_shader_parameter("badge_data").w))
						previous.append(point)
					else:
						assert(point.distance_to(previous[i])<22.)
						previous[i]=point
	galaxy.lock_badge(-1.)
	galaxy.set_motion(stage.motion)

func test():
	check_roster()
	var stage := Stage.new()
	stage.samples_only=true
	root.add_child(stage)
	while not stage.galaxy.ready_for_show:
		await process_frame
	var covered := {}
	var pool := stage.pool
	for p in pool.people:
		assert(Portraits.gender(p.actor)==p.sex and Portraits.choose(p.code,p.sex)==p.actor)
		covered[p.actor]=true
	assert(covered.size()==48)
	await press(KEY_M)
	assert(stage.sound.muted)
	assert(stage.motion==0)
	await press(KEY_G)
	var gallery := stage.collection
	assert(gallery.gallery and stage.library.sheets.size()==12)
	await press(KEY_A)
	assert(stage.motion==0 and gallery.gallery)
	var inspected := {}
	for sheet in 12:
		assert(gallery.sheet==sheet)
		for i in 4:
			var center := gallery.slot(i)
			var card := gallery.cards[i]
			assert(card.tier==i)
			check_art(card,stage,sheet*4+i)
			inspected[card.actor]=true
			gallery.display(.5,0.,center+Vector2(-140,120))
			assert(gallery.pointed==i and card.rotation.y<-.2 and card.rotation.x<-.08)
			gallery.display(.5,0.,center+Vector2(140,-120))
			assert(card.rotation.y>.2 and card.lift>.9 and card.rotation.x>.08)
		await press(KEY_TAB)
	assert(inspected.size()==48)
	await press(KEY_UP)
	assert(gallery.sheet==gallery.sheet_count()-1)
	await press(KEY_DOWN)
	assert(gallery.sheet==0)
	await press(KEY_C)
	assert(gallery.comparison>=0)
	await press(KEY_ESCAPE)
	assert(gallery.gallery and gallery.comparison==-1)
	gallery.compare(1)
	await press(KEY_UP)
	assert(gallery.comparison==0)
	await press(KEY_DOWN)
	for i in 48:
		var role := (i+1)%48
		assert(gallery.comparison==role)
		for rank in 4:
			assert(gallery.cards[rank].tier==rank)
			check_art(gallery.cards[rank],stage,role)
		if role==22:
			gallery.display(.6,2.,Vector2(-1,-1))
			await stage.capture("compare")
		gallery.cycle(1)
	await press(KEY_ESCAPE)
	await press(KEY_ESCAPE)
	assert(not gallery.gallery and pool.records.is_empty())
	await press(KEY_H)
	assert(gallery.history and gallery.count()==0)
	await press(KEY_A,true)
	assert(stage.motion==0 and gallery.history)
	await press(KEY_ESCAPE)
	check_streams(stage)
	var settings:=stage.hud.mixer
	assert(not settings.manager and settings.expand.visible)
	settings.expand.pressed.emit()
	assert(settings.panel.visible and settings.motion_buttons[0].button_pressed)
	await press(KEY_A,true)
	assert(stage.motion==3 and settings.motion_buttons[3].button_pressed)
	await press(KEY_A)
	assert(stage.motion==0 and pool.prize==0 and pool.records.is_empty())
	await press(KEY_ESCAPE)
	assert(not settings.panel.visible)
	var camera := stage.galaxy.camera
	var resting_view := camera.global_transform
	var resting_fov := camera.fov
	for rank in 4:
		if rank>0:
			await press(KEY_RIGHT)
			assert(stage.motion==rank-1)
			await press(KEY_A)
		assert(stage.motion==rank)
		assert(pool.prize==rank)
		var start := stage.galaxy.streams.travel
		await press(KEY_SPACE)
		if rank==0:
			while stage.age<1.65:
				assert(camera.global_transform.is_equal_approx(resting_view))
				assert(is_equal_approx(camera.fov,resting_fov))
				await process_frame
			assert(stage.galaxy.streams.visible and stage.galaxy.streams.travel>start+.13)
			assert(stage.galaxy.core.visible and stage.power>.99)
		await press(KEY_LEFT)
		assert(pool.prize==rank)
		await press(KEY_A)
		assert(stage.motion==rank and stage.state==Stage.Mode.SPIN)
		settings.toggle()
		for choice in settings.motion_buttons:
			assert(choice.disabled)
		settings.toggle()
		await press(KEY_SPACE)
		await press(KEY_SPACE)
		assert(pool.records.size()==rank+1)
		assert(not pool.remaining.has(pool.winner))
		var expected:Dictionary=pool.people[pool.winner]
		var selected := stage.galaxy.selected_cards[0]
		assert(not gallery.prize.face_up)
		var locked := false
		var wave_fading_in := false
		var back_seen := false
		var face_seen := false
		while not stage.done():
			assert(camera.global_transform.is_equal_approx(resting_view))
			assert(is_equal_approx(camera.fov,resting_fov))
			if stage.phase>=0.:
				assert(not stage.galaxy.core.visible and not stage.galaxy.streams.visible)
				if rank==3:
					# SR must pass through partial light before the card back settles.
					var dim:float=stage.lens.get_shader_parameter("dim")
					if dim>0. and dim<1.:
						wave_fading_in=true
					if stage.phase>.58:
						assert(wave_fading_in and is_zero_approx(dim))
						assert(stage.action_age<stage.phase)
			if stage.phase>1.7:
				assert(stage.galaxy.burst_layers[1].visible==(rank<2))
			if selected.visible:
				check_sealed_badge(selected)
				locked=true
			var front:=stage.phase>=Grades.FLIP
			for surface in gallery.prize.surfaces:
				assert(surface.get_shader_parameter("revealed")==front)
				assert(surface.get_shader_parameter("serial")==float(pool.winner+1 if front else 0))
			assert(gallery.prize.face_up==front)
			if front:
				face_seen=true
			elif stage.phase>.58:
				back_seen=gallery.prize.visible
			await process_frame
		assert(locked and back_seen and face_seen)
		stage.command("motion_back")
		assert(stage.motion==rank)
		assert(gallery.prize.title==expected.title and gallery.prize.tier==rank)
		assert(stage.regalia.wings.filter(func(w):return w.visible).size()==[6,2,0,0][rank])
		check_art(gallery.prize,stage,expected.actor)
		gallery.present(.5,0.,Vector2(1135,545),-1.)
		assert(gallery.prize.rotation.y>.25)
		await press(KEY_H)
		assert(gallery.history and gallery.count()==rank+1)
		assert(gallery.cards[0].title==expected.title and gallery.cards[0].tier==rank)
		check_art(gallery.cards[0],stage,expected.actor)
		await press(KEY_SPACE)
		assert(stage.done())
		await press(KEY_ESCAPE)
		await press(KEY_SPACE)
		while not stage.idle():
			assert(camera.global_transform.is_equal_approx(resting_view))
			assert(is_equal_approx(camera.fov,resting_fov))
			if stage.age>.45:
				assert(not stage.galaxy.burst_layers[0].visible and not stage.galaxy.burst_layers[1].visible)
			await process_frame
		assert(not stage.galaxy.roster.has(pool.winner))
		print("PASS ",Grades.RARITY[rank]," lock, flip, award, wall, reset")
	check_sr_gather(stage)
	while not pool.remaining.is_empty():
		pool.pick()
	pool.pick()
	var seen := {}
	for record in pool.records:
		assert(not seen.has(record.id))
		seen[record.id]=true
	assert(seen.size()==1000)
	gallery.open(true)
	gallery.cycle(1)
	assert(gallery.page==1 and gallery.cards[0].actor==pool.records[4].actor)
	gallery.focus=0
	gallery.cycle(-1)
	assert(gallery.focus==3)
	await check_atlas(stage)
	print("PASS all 192 role/grade combinations, CSV validation, hover, stable camera, streams, identity, history and 1000 unique draws")
	print("NOVA_TEST_DONE flow")
	quit()
