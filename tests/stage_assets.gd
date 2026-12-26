extends SceneTree

const Stage=preload("res://scripts/stage.gd")
const Assets=preload("res://scripts/stage_assets.gd")
var assets:=Assets.new()

func _initialize():
	run.call_deferred()

func session(people:Array) -> Stage.Session:
	var practice:=Stage.Session.new(null)
	assert(practice.create("缓存测试",people,Stage.Session.defaults(people.size()),true)=="")
	return practice

func start(practice:Stage.Session) -> Stage:
	var stage:=Stage.new()
	assets.attach(stage)
	stage.session=practice
	root.add_child(stage)
	assert(not stage.galaxy.ready_for_show)
	return stage

func check_badges(stage:Stage) -> ImageTexture:
	while not stage.galaxy.ready_for_show:
		await process_frame
	var grid:=Stage.Galaxy.Badges.grid_for(stage.pool.people.size())
	var texture:ImageTexture=stage.galaxy.materials.cards.get_shader_parameter("badges")
	assert(texture.get_size()==Vector2(grid)*Stage.Galaxy.Badges.CELL)
	for card in stage.galaxy.selected_cards:
		assert(card.material_override.get_shader_parameter("badges")==texture)
		assert(card.material_override.get_shader_parameter("badge_grid")==Vector2(grid))
	return texture

func run():
	var roster:=Stage.Pool.new().people
	var practice:=session(roster)
	var start_us:=Time.get_ticks_usec()
	var first:=start(practice)
	var atlas:=await check_badges(first)
	var initial:=Time.get_ticks_usec()-start_us
	var sheets:=first.library.sheets.duplicate()
	var forms:=first.regalia.forms.duplicate()
	assert(sheets.size()==12 and forms.size()==4)
	# A draw changes eligibility but never the identity or order of badges.
	assert(first.session.draw()=="")
	assert(first.session.acknowledge()=="")
	assert(assets.keep_roster(roster.duplicate(true))==atlas)
	first.queue_free()
	await process_frame
	start_us=Time.get_ticks_usec()
	var second:=start(practice)
	assert(await check_badges(second)==atlas)
	assert(second.galaxy.roster.size()==996)
	for winner in practice.pool.records:
		assert(not second.galaxy.roster.has(winner.id))
	assert(second.library.sheets==sheets and second.regalia.forms==forms)
	print("Stage ready for 1,000 people (ms), first ",initial/1000.," reused ",(Time.get_ticks_usec()-start_us)/1000.)
	second.queue_free()
	await process_frame
	var small:=roster.slice(0,4)
	assert(assets.keep_roster(small)==null)
	assert(assets.keep_roster(roster)==null)
	atlas=null

	# A failed or interrupted render must never publish a partial atlas.
	var cancelled:=start(session(small))
	cancelled.command("console")
	await RenderingServer.frame_post_draw
	assert(cancelled.leaving and not cancelled.galaxy.ready_for_show)
	assert(not assets.keep_roster(small))
	cancelled.queue_free()
	await process_frame

	for change in ["initial","title","code","actor","order"]:
		match change:
			"title": small[0].title="新名字"
			"code": small[0].code="NEW"
			"actor": small[0].actor=(small[0].actor+12)%48
			"order": small.reverse()
		var next:=start(session(small))
		var replacement:=await check_badges(next)
		assert(replacement!=atlas)
		assert(assets.keep_roster(small)==replacement)
		atlas=replacement
		# Exercise in-place edits of the exact array used for rendering.
		small=next.pool.people
		next.queue_free()
		await process_frame
	print("PASS asset reuse, interrupted load, changed and reordered rosters")
	print("NOVA_TEST_DONE stage_assets")
	quit()
