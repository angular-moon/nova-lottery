extends SceneTree

const Stage = preload("res://scripts/stage.gd")
const Pool = preload("res://scripts/draw_pool.gd")
const Portraits = preload("res://scripts/portraits.gd")
const Grades = preload("res://scripts/grades.gd")
const Relic = preload("res://scripts/relic.gd")

func _initialize():
	test.call_deferred()

func press(key: Key):
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame

func uv(rect:Rect2) -> Vector4:
	return Vector4(rect.position.x,rect.position.y,rect.size.x,rect.size.y)

func check_art(card:Relic, stage:Stage, actor:int):
	assert(card.actor==actor)
	assert(card.surfaces[1].get_shader_parameter("heroes")==stage.library.sheets[actor/4])
	assert(card.surfaces[1].get_shader_parameter("cell_rect").is_equal_approx(uv(Portraits.bounds(actor))))

func check_roster():
	var example := Pool.new("res://employees.example.csv")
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
	var path := "res://preview/test-roster-%d.csv"%OS.get_process_id()
	for row in ["001,张三,女,1","001,张三,男,49","001,张三,男,1\n001,李四,女,2","002,,男,"]:
		var file := FileAccess.open(path,FileAccess.WRITE)
		file.store_string("工号,姓名,性别,角色编号\n"+row)
		file.close()
		var invalid := Pool.new(path)
		assert(not invalid.issue.is_empty() and invalid.remaining.is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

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
	await press(KEY_G)
	var gallery := stage.collection
	assert(gallery.gallery and stage.library.sheets.size()==12)
	var inspected := {}
	for sheet in 12:
		assert(gallery.sheet==sheet)
		for i in 4:
			var center := gallery.slot(i)
			var card := gallery.cards[i]
			assert(card.tier==i)
			check_art(card,stage,sheet*4+(i+sheet/3)%4)
			inspected[card.actor]=true
			gallery.display(.5,0.,center+Vector2(-140,120))
			assert(gallery.pointed==i and card.rotation.y<-.2 and card.rotation.x<-.08)
			gallery.display(.5,0.,center+Vector2(140,-120))
			assert(card.rotation.y>.2 and card.lift>.9 and card.rotation.x>.08)
		await press(KEY_TAB)
	assert(inspected.size()==48)
	await press(KEY_C)
	assert(gallery.comparison>=0)
	await press(KEY_ESCAPE)
	assert(gallery.gallery and gallery.comparison==-1)
	gallery.compare(1)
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
	await press(KEY_ESCAPE)
	for rank in 4:
		if rank>0:
			await press(KEY_RIGHT)
		assert(pool.prize==rank)
		await press(KEY_SPACE)
		if rank==0:
			while stage.age<1.65:
				await process_frame
			assert(stage.galaxy.tunnel.visible and stage.galaxy.drift>10.)
			assert(stage.galaxy.camera.fov>50.)
		await press(KEY_LEFT)
		assert(pool.prize==rank)
		await press(KEY_SPACE)
		await press(KEY_SPACE)
		assert(pool.records.size()==rank+1)
		assert(not pool.remaining.has(pool.winner))
		var expected:Dictionary=pool.people[pool.winner]
		assert(not gallery.prize.face_up)
		var locked := false
		var back_seen := false
		var face_seen := false
		while not stage.done():
			if stage.galaxy.selected.visible:
				var mat:ShaderMaterial=stage.galaxy.materials.cards
				assert(mat.get_shader_parameter("face_tex")==stage.library.sheets[expected.actor/4])
				assert(mat.get_shader_parameter("crop").is_equal_approx(uv(Portraits.face(expected.actor))))
				assert(stage.galaxy.selected.get_instance_shader_parameter("badge_data").x==pool.winner)
				locked=true
			if stage.phase<Grades.FLIP:
				assert(not gallery.prize.face_up)
				if stage.phase>.58:
					back_seen=gallery.prize.visible
			else:
				face_seen=gallery.prize.face_up
			await process_frame
		assert(locked and back_seen and face_seen)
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
			await process_frame
		assert(not stage.galaxy.roster.has(pool.winner))
		print("PASS ",Grades.RARITY[rank]," lock, flip, award, wall, reset")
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
	print("PASS all 192 role/grade combinations, CSV validation, hover, flight, identity, history and 1000 unique draws")
	quit()
