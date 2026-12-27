extends "res://tests/ui_test.gd"

const App=preload("res://scripts/app.gd")
const Session=preload("res://scripts/event_session.gd")
const Files=preload("res://scripts/event_files.gd")
const Art=preload("res://scripts/portraits.gd")
const Stage=App.Stage
var app:=App.new()
var folder:=Paths.temp("fanren")
var review:="--review" in OS.get_cmdline_user_args()
var stills:="--stills" in OS.get_cmdline_user_args()

func _initialize():
	run.call_deferred()

func settle(n:int=4):
	for i in n:
		await process_frame

func snap(tag:String,frames:=4):
	await settle(frames)
	await RenderingServer.frame_post_draw
	if review:
		var image:=root.get_texture().get_image()
		assert(image.save_png(Paths.review("fanren-"+tag))==OK)
		print("Captured ",tag," ",image.get_size())

func wait_ready():
	for i in 300:
		if app.stage.galaxy.ready_for_show:
			app.stage.samples_only=true
			app.stage.preview_mouse=Vector2.ZERO
			return
		await process_frame
	assert(false,"stage did not load")

func wait_state(mode:Stage.Mode):
	for i in 500:
		if app.stage.state==mode:
			return
		await process_frame
	assert(false,"stage did not reach "+str(mode))

func stop():
	await settle(10)
	app.stage.command("console")
	await settle()
	assert(not app.stage and app.desk.visible)

# Each of the twelve streams has one lead sword. Measure the tip in
# the screen plane so depth changes alone cannot satisfy the approach.
func lead_tip_radius(blades:MultiMesh,incoming:=false) -> float:
	var radius:=0.
	for stream in 12:
		var pose:=blades.get_instance_transform(stream*6)
		var hilt:=Vector2(pose.origin.x,pose.origin.y)
		var blade:=Vector2(pose.basis.x.x,pose.basis.x.y)
		assert(pose.is_finite() and not blade.is_zero_approx())
		if incoming:
			assert(hilt.dot(blade)<0.,"each lead sword must point inwards")
		radius+=(hilt+blade).length()
	return radius/12.

# Step through the crossing independently of the render frame rate.
# Each tip must keep moving, even when its radius reaches a minimum.
func check_sword_crossing():
	var swords:=preload("res://scripts/bamboo_swords.gd").new()
	var seal:=ShaderMaterial.new()
	seal.shader=preload("res://shaders/bamboo_seal.gdshader")
	swords.visible=false
	root.add_child(swords)
	var previous:=PackedVector2Array()
	previous.resize(swords.multimesh.instance_count)
	var velocity:=PackedVector2Array()
	velocity.resize(previous.size())
	var overlap:=0
	# The first tip passes at .41 and the last at .62.
	for step in 57:
		var phase:=.38+.005*step
		var clock:=phase*Stage.Grades.REVEAL[0]/Stage.Grades.FINISH
		swords.advance(clock,phase,1.,0.,1,Vector2.ZERO,seal)
		var inward:=0
		var outward:=0
		for i in previous.size():
			var pose:=swords.multimesh.get_instance_transform(i)
			var point:=pose.origin+pose.basis.x
			var tip:=Vector2(point.x,point.y)
			if step>0:
				var movement:=tip-previous[i]
				assert(movement.length()>.1,"sword %d stalled at phase %.3f"%[i,phase])
				if step>1:
					assert(movement.distance_to(velocity[i])<velocity[i].length()*.2,"sword %d jerked at phase %.3f"%[i,phase])
				velocity[i]=movement
				var change:=tip.length()-previous[i].length()
				if change<-.1:
					inward+=1
				elif change>.1:
					outward+=1
			previous[i]=tip
		if inward>=3 and outward>=3:
			overlap+=1
	swords.free()
	assert(overlap>=2,"departing swords must overlap the incoming streams")

# At rest every point faces away from the seal. Check the whole circle,
# including its seam, regardless of the submission order of the blades.
func check_sword_ring(blades:MultiMesh) -> float:
	assert(blades.instance_count==72 and blades.visible_instance_count in [-1,72])
	var angles:Array[float]=[]
	var shortest:=INF
	var longest:=0.
	for i in blades.instance_count:
		var pose:=blades.get_instance_transform(i)
		assert(pose.is_finite() and not pose.basis.y.is_zero_approx())
		var hilt:=Vector2(pose.origin.x,pose.origin.y)
		var blade:=Vector2(pose.basis.x.x,pose.basis.x.y)
		assert(not hilt.is_zero_approx() and not blade.is_zero_approx())
		assert(absf(hilt.angle_to(blade))<deg_to_rad(4.),"sword must point away from the seal")
		angles.append(blade.angle())
		shortest=minf(shortest,blade.length())
		longest=maxf(longest,blade.length())
	assert(longest>shortest*1.05,"swords must vary in length")
	var first:=angles[0]
	angles.sort()
	angles.append(angles[0]+TAU)
	for i in blades.instance_count:
		assert(absf(angles[i+1]-angles[i]-TAU/72.)<deg_to_rad(1.),"expected one sword every five degrees")
	return first

func draw(tag:String):
	var stage:=app.stage
	stage.command("draw")
	await settle(22)
	assert(stage.can_draw())
	stage.command("draw")
	assert(stage.state==Stage.Mode.COLLAPSE)
	var rank:=stage.pool.tier
	await settle(4)
	for i in stage.session.current.size():
		var record:Dictionary=stage.session.current[i]
		var card=stage.collection.active_cards[i]
		var person:Dictionary=stage.pool.people[record.id]
		assert(card.actor==record.actor and card.title==person.title)
		assert(card.subtitle=="、".join(person.tags)+"   ·   N° "+person.code)
		# Like the original theme, every seat flies in with the same anonymous seal.
		var badge:=stage.galaxy.selected_cards[i]
		var data:Vector4=badge.get_instance_shader_parameter("badge_data")
		assert(badge.visible and data==Vector4(0.,0.,1.,data.w))
		assert(badge.material_override==stage.galaxy.materials.cards)
		assert(not card.face_up)
	if tag=="SP":
		await settle(29)
		await snap("lock")
	await wait_state(Stage.Mode.BURST)
	if tag=="SP":
		while stage.state==Stage.Mode.BURST and stage.phase<.26:
			await process_frame
		var blades:=stage.regalia.swords.multimesh
		var incoming:=lead_tip_radius(blades,true)
		assert(not stage.collection.prize.visible)
		await snap("sword",0)
		while stage.state==Stage.Mode.BURST and stage.phase<Stage.Grades.BRAKE:
			await process_frame
		var gathered:=lead_tip_radius(blades)
		assert(gathered<incoming*.7,"incoming swords must close on the seal")
		assert(not stage.collection.prize.visible)
		await snap("gather",0)
		while stage.state==Stage.Mode.BURST and stage.phase<.93:
			await process_frame
		check_sword_ring(blades)
		assert(lead_tip_radius(blades)>gathered*1.5,"the gathered swords must burst outwards")
		assert(not stage.collection.prize.visible)
		await snap("array",0)
		if review:
			while stage.state==Stage.Mode.BURST and stage.phase<1.30:
				await process_frame
			await snap("back")
	await wait_state(Stage.Mode.WIN)
	await settle(25)
	assert(stage.collection.prize.face_up and stage.regalia.fanren)
	assert(stage.regalia.frame.visible==(rank==0))
	var swords:MultiMeshInstance3D=stage.regalia.swords
	assert(swords.is_visible_in_tree()==(rank==0))
	var direction:float
	if rank==0:
		assert(Stage.Grades.effect_name(rank,true)=="青竹蜂云剑阵")
		direction=check_sword_ring(swords.multimesh)
	await snap(tag)
	if rank==0:
		# The entire ring keeps rotating after the flip, including shared awards.
		var rotated:=check_sword_ring(swords.multimesh)
		assert(not is_zero_approx(angle_difference(direction,rotated)))
	if stills and tag in ["SP","shared-sp","trio-award","revised","green-red"]:
		var filename:String={"SP":"win","shared-sp":"winners"}.get(tag,tag)
		var initial:=root.size
		if tag in ["SP","shared-sp","trio-award"]:
			root.size=Vector2i(1920,1080)
		await settle()
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://preview/fanren-"+filename+".png")==OK)
		root.size=initial
		await settle()
	if tag=="SP" and review:
		root.size=Vector2i(1920,1080)
		await snap("win-hd")
		root.size=Vector2i(1440,810)
		await settle()

func check_gallery(stage:Stage):
	var gallery:=stage.collection
	assert(gallery.sheet_count()==15)
	assert(stage.hud.hit(stage.hud.SHUFFLE.get_center())=="style")
	assert(stage.hud.hit(stage.hud.COMPARE.get_center())=="compare")
	assert(stage.hud.hit(stage.hud.FANREN_PREV)=="style_back")
	assert(stage.hud.hit(stage.hud.FANREN_NEXT)=="style")
	for page in gallery.sheet_count():
		assert(gallery.sheet==page and gallery.count()==(3 if page==14 else 4))
		await settle(17 if review else 6)
		for slot in 4:
			var card:=gallery.cards[slot]
			if slot>=gallery.count():
				assert(not card.visible)
				continue
			var index:=page*4+slot
			assert(card.visible and card.actor==Art.TOTAL+index)
			assert(card.title==Art.NAMES[index] and not card.title.is_empty())
			assert(gallery.hovered(gallery.slot(slot))==slot)
			assert(card.surfaces[1].get_shader_parameter("heroes")==stage.library.texture(card.actor))
			assert(card.surfaces[1].get_shader_parameter("role_number")==card.actor+1)
			assert(Art.bounds(card.actor).encloses(Art.face(card.actor)))
			assert(Art.face(card.actor).has_area())
			if card.actor==50:
				var front:=stage.library.texture(card.actor)
				var cutout:Texture2D=card.surfaces[1].get_shader_parameter("ziling_cutout")
				assert(front.resource_path=="res://art/fanren_ziling_ref.png")
				assert(cutout.resource_path=="res://art/fanren_ziling.png")
				assert(Art.bounds(card.actor)==Rect2(0,0,1,1))
				var crop:=Art.face(card.actor).size*front.get_size()
				assert(is_equal_approx(crop.x,crop.y))
		if review:
			await snap("gallery" if page==0 else "gallery-%02d"%(page+1))
			if page==0:
				root.size=Vector2i(1920,1080)
				await snap("gallery-hd")
				root.size=Vector2i(1440,810)
				await settle()
		stage.command("style")
	assert(gallery.sheet==0)
	gallery.compare(0)
	for i in stage.library.count:
		assert(gallery.comparison==Art.TOTAL+i and gallery.count()==4)
		for j in 4:
			var card:=gallery.cards[j]
			assert(card.actor==Art.TOTAL+i and card.tier==j and card.title==Art.NAMES[i])
			assert(card.surfaces[1].get_shader_parameter("heroes")==stage.library.texture(card.actor))
		if review and (i==0 or gallery.comparison==72):
			await settle(14)
			await snap("compare" if i==0 else "green-compare")
		else:
			await process_frame
		stage.command("style")
	assert(gallery.comparison==Art.TOTAL)
	# Crossing a page boundary in comparison mode should return to that page.
	stage.command("style_back")
	assert(gallery.comparison==106)
	stage.command("close")
	assert(gallery.sheet==14 and gallery.count()==3 and gallery.comparison<0)
	assert(gallery.slot(1).x==960. and gallery.hovered(gallery.slot(3))==-1)
	# The active prize is SR, whose fourth slot is absent on the last page.
	assert(stage.pool.tier==3)
	gallery.compare(-1)
	assert(gallery.comparison==106 and gallery.count()==4)
	stage.command("close")
	stage.command("style")
	assert(gallery.sheet==0 and gallery.comparison<0)

func run():
	check_sword_crossing()
	root.borderless=true
	root.size=Vector2i(1440,810)
	app.quality=App.Quality.new(folder.path_join("quality.cfg"))
	app.music.library=App.Music.Library.new(folder.path_join("music"))
	app.store=Session.Store.new(folder)
	root.add_child(app)
	app.music.settings.enabled=false
	await settle()
	var desk:=app.desk
	assert(desk.role_theme==Art.NOVA)
	click_at(Vector2(1450,194))
	assert(desk.modal)
	await snap("chooser")
	click_at(Vector2(1230,563))
	assert(not desk.modal and desk.role_theme==Art.FANREN and desk.has_draft())
	await snap("desk")
	desk.request_start(true)
	await wait_ready()
	var stage:=app.stage
	assert(stage.library.fanren and stage.library.count==59)
	assert(Art.NAMES.slice(0,4)==["韩立","南宫婉","紫灵","银月"])
	assert(Art.NAMES[96-49]=="柳眉·青衣" and Art.NAMES[107-49]=="慕沛灵·红衣")
	assert(Art.NAMES[73-49]=="慕沛灵·绿衣")
	assert(Art.NAMES[67-49]=="仲神师" and Art.bounds(66)==Rect2(0,0,1,1))
	assert(stage.library.texture(66).resource_path=="res://art/fanren_zhongshenshi.png")
	assert(stage.pool.people.size()==1000 and stage.session.rehearsal)
	for person in stage.pool.people:
		assert(Art.matches(person.actor,Art.FANREN) and Art.gender(person.actor)==person.sex)
	await settle(20)
	await snap("idle")
	await press(KEY_G)
	var gallery:=stage.collection
	assert(gallery.gallery and not gallery.history)
	await check_gallery(stage)
	stage.command("close")
	await draw("group")
	assert(stage.collection.active_cards.size()==4)
	stage.command("history")
	await settle(17)
	await snap("wall")
	for i in 4:
		var record:Dictionary=stage.pool.records[i]
		assert(gallery.cards[i].actor==record.actor)
		assert(gallery.cards[i].title==stage.pool.people[record.id].title)
	stage.command("history")
	await stop()

	# A single eligible person per tag gives a reproducible capture of
	# each art/grade combination without overriding the real draw or reveal.
	assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))==OK)
	var path:=folder.path_join("cast.csv")
	assert(Files.write_template(path,Art.FANREN)=="")
	desk.preview_import(path)
	assert(desk.modal and desk.modal.has_node("ImportAndUse"))
	desk.modal.get_node("ImportAndUse").pressed.emit()
	assert(desk.people.size()==4)
	assert(desk.library.list_rosters().entries.size()==1)
	await snap("roster")
	# Both the switch label and its chevron open the same theme picker.
	click_at(Vector2(1564,193))
	assert(desk.modal)
	click_at(Vector2(670,563))
	assert(not desk.modal and desk.role_theme==Art.NOVA)
	await process_frame
	click_at(Vector2(1593,193))
	assert(desk.modal)
	click_at(Vector2(1230,563))
	assert(not desk.modal and desk.role_theme==Art.FANREN)
	var prizes:=Session.defaults(4)
	for i in 4:
		assert(desk.people[i].actor==Art.TOTAL+i)
		desk.people[i].tags.append("第%d组"%(i+1))
		prizes[i].tags=[desk.people[i].tags[-1]]
	desk.prizes=prizes
	desk.request_start(true)
	await wait_ready()
	assert(app.stage.pool.people[0].actor==Art.TOTAL)
	for i in [3,2,1,0]:
		assert(app.stage.pool.prize==i)
		await draw(Stage.Grades.RARITY[i])
		assert(app.stage.collection.prize.actor==Art.TOTAL+i)
		if i:
			app.stage.command("draw")
			await wait_state(Stage.Mode.IDLE)
	app.stage.command("history")
	await settle(19)
	await snap("all-winners")
	app.stage.command("history")
	await stop()

	# A custom prize may give all four people the special effect together.
	# Reuse the same roster to exercise the badge atlas cache as well.
	var shared:=[{"name":"同门奖","gift":"","quota":4,"batch":4,"allow_repeat":false,"tags":[],"tier":0}]
	for person in desk.people:
		person.tags.pop_back()
	desk.prizes=shared.duplicate(true)
	desk.request_start(true)
	await wait_ready()
	assert(app.stage.pool.tier==0 and app.stage.pool.prize_for_style(2)==-1)
	await draw("shared-sp")
	assert(app.stage.regalia.seats==4 and app.stage.collection.active_cards.size()==4)
	var seen:={}
	for card in app.stage.collection.active_cards:
		seen[card.actor]=true
	assert(seen.size()==4)
	await stop()

	if stills:
		var trio:=Files.paste_roster("编号\t姓名\t标签\t角色编号\nF016\t方奕辰\t流星组\t64\nF019\t乔一帆\t星河组\t67\nF043\t郑诗韵\t星河组、志愿者\t91",[],Art.FANREN)
		assert(not trio.issue)
		desk.apply_roster("三人示例",trio.people)
		desk.prizes=shared.duplicate(true)
		desk.prizes[0].quota=3
		desk.prizes[0].batch=3
		desk.request_start(true)
		await wait_ready()
		await draw("trio-award")
		await stop()

	# Mixed atlas / transparent portrait batch. The IDs must survive a roster
	# replacement, selection, reveal and reuse in the history wall.
	var updated:=FileAccess.open(path,FileAccess.WRITE)
	updated.store_line("编号,姓名,标签,性别,角色编号")
	updated.store_line("F020,陆潇潇,星月组,女,68")
	updated.store_line("F022,罗钧泽,云海组,男,70")
	updated.store_line("F030,易远舟,晨曦组,男,78")
	updated.store_line("F059,金书瑶,流星组,女,107")
	updated.close()
	var revised_roster:=desk.library.prepare_import(FileAccess.get_file_as_bytes(path),path.get_file())
	assert(not revised_roster.issue)
	desk.apply_roster("更新造型",revised_roster.rosters[0].people)
	assert(desk.people.size()==4 and desk.people[3].actor==106)
	desk.prizes=shared.duplicate(true)
	desk.request_start(true)
	await wait_ready()
	var red:=app.stage.library.texture(106) as Texture2D
	assert(red.resource_path=="res://art/fanren_mupeiling_red.png")
	assert(Art.face(106).end.x<=1. and Art.face(106).end.y<=1.)
	assert(Art.bounds(106)==Rect2(0,0,1,1))
	assert(app.stage.library.texture(104)==app.stage.library.texture(105))
	assert(app.stage.library.texture(105)!=red)
	await draw("revised")
	app.stage.command("history")
	await settle(19)
	var revised:={}
	for card in app.stage.collection.cards:
		revised[card.actor+1]=card.title
	assert(revised=={68:"陆潇潇",70:"罗钧泽",78:"易远舟",107:"金书瑶"})
	app.stage.command("history")
	await stop()

	# The two costumes must keep their own face crops and names through a
	# shared SP reveal, regardless of which participant is drawn first.
	var pair:=FileAccess.open(path,FileAccess.WRITE)
	pair.store_line("编号,姓名,标签,性别,角色编号")
	pair.store_line("F025,唐忆南,星河组,女,73")
	pair.store_line("F059,金书瑶,晨曦组,女,107")
	pair.close()
	var costumes_roster:=desk.library.prepare_import(FileAccess.get_file_as_bytes(path),path.get_file())
	assert(not costumes_roster.issue)
	desk.apply_roster("慕沛灵",costumes_roster.rosters[0].people)
	assert(desk.people.size()==2 and desk.people[0].actor==72 and desk.people[1].actor==106)
	desk.prizes=[{"name":"同门奖","gift":"","quota":2,"batch":2,"allow_repeat":false,"tags":[],"tier":0}]
	desk.request_start(true)
	await wait_ready()
	var green:=app.stage.library.texture(72) as Texture2D
	assert(green.resource_path=="res://art/fanren_mupeiling_green_ref.png")
	assert(Art.bounds(72)==Rect2(0,0,1,1))
	# Both eyes must sit inside the circular badge after a costume change.
	for eye in [Vector2(443,276),Vector2(586,291)]:
		assert(((eye/Vector2(814,841)-Art.face(72).get_center())/Art.face(72).size).length()<.5)
	var crop_size:=Art.face(72).size*green.get_size()
	assert(is_equal_approx(crop_size.x,crop_size.y))
	assert(green!=app.stage.library.texture(106))
	assert(Art.bounds(72).encloses(Art.face(72)) and Art.face(72).has_area())
	await draw("green-red")
	assert(app.stage.regalia.seats==2 and app.stage.collection.active_cards.size()==2)
	var costumes:={}
	for card in app.stage.collection.active_cards:
		assert(card.tier==0 and card.surfaces[1].get_shader_parameter("role_number")==card.actor+1)
		assert(card.surfaces[1].get_shader_parameter("heroes")==app.stage.library.texture(card.actor))
		if card.actor==72:
			var cutout:Texture2D=card.surfaces[1].get_shader_parameter("green_cutout")
			assert(cutout.resource_path=="res://art/fanren_mupeiling_green.png")
		costumes[card.actor+1]=card.title
	assert(costumes=={73:"唐忆南",107:"金书瑶"})
	await stop()

	desk.set_role_theme(Art.NOVA)
	desk.request_start(true)
	await wait_ready()
	assert(not app.stage.library.fanren and app.stage.library.sheets.size()==12)
	assert(not app.stage.regalia.swords or not app.stage.regalia.swords.is_visible_in_tree())
	assert(Stage.Grades.effect_name(0,false)=="宇宙重生")
	app.stage.command("gallery")
	await settle(18)
	await snap("nova")
	for card in app.stage.collection.cards:
		assert(card.actor<Art.TOTAL)
	app.stage.command("close")
	await stop()
	Paths.cleanup(folder)
	print("PASS theme selector, 15 gallery pages, 236 comparisons, all four reveals, winner wall and return to NOVA")
	print("NOVA_TEST_DONE fanren")
	quit()
