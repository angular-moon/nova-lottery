extends SceneTree

const Stage = preload("res://scripts/stage.gd")
const Grades = preload("res://scripts/grades.gd")
const STEPS := {
	"lift": 1.04,
	"spread": 1.39,
	"flip": Grades.FLIP,
	"flare": 1.84,
	"settle": 2.16,
}
var stage := Stage.new()
var stills := false

func _initialize():
	run.call_deferred()

func capture(grade:String, label:String):
	if not stills:
		return
	await RenderingServer.frame_post_draw
	var path := "res://preview/wing-%s-%s.png" % [grade, label]
	var result := root.get_texture().get_image().save_png(path)
	if result != OK:
		push_error("Could not write " + path)
		quit(1)

func run():
	stills = "--stills" in OS.get_cmdline_user_args()
	stage.samples_only = true
	stage.preview_mouse = Vector2.ZERO
	root.add_child(stage)
	stage.set_process_input(false)
	stage.pool.prize = 1
	while not stage.galaxy.ready_for_show or stage.age < .44:
		await process_frame
	await draw(1)
	stage.command("prev")
	while stage.age < .42:
		await process_frame
	await draw(0)
	assert(stage.pool.records.size() == 2 and stage.pool.records[0].id != stage.pool.records[1].id)
	while stage.age < .25:
		await process_frame
	print("PASS UR + SP wing preview, %.2f seconds" % stage.elapsed)
	quit()

func draw(rank:int):
	var grade:String = Grades.RARITY[rank]
	assert(stage.idle() and stage.pool.prize == rank)
	stage.command("draw")
	while stage.age < 1.32:
		await process_frame
	stage.command("draw")
	assert(stage.pool.records[0].rank == rank)
	# Phase advances at the chosen rank's speed. Keep the camera and all
	# effects on the live timeline, including during the slow-motion turn.
	for label in STEPS:
		while stage.phase < STEPS[label] and not stage.done():
			await process_frame
		assert(stage.collection.prize.face_up == (stage.phase >= Grades.FLIP))
		capture(grade, label)
	while not stage.done() or stage.age < .40:
		await process_frame
	var wings := stage.regalia.wings.filter(func(wing): return wing.visible)
	assert(stage.regalia.visible and wings.size() == 2 * Grades.WINGS[rank])
	assert(stage.collection.prize.actor == stage.pool.people[stage.pool.winner].actor)
	capture(grade, "open")
	while stage.age < 1.86:
		if stage.age>.69:
			stage.preview_mouse=Vector2(960.+154.*cos((stage.age-.69)*3.34),541.+136.*sin((stage.age-.69)*3.34))
		await process_frame
	assert(stage.regalia.hovering and stage.regalia.hover_age<1.6)
	capture(grade, "hover")
	stage.preview_mouse=Vector2.ZERO
	while stage.age < (2.52 if rank == 1 else 3.04):
		await process_frame
	stage.command("draw")
	while stage.age < .20:
		await process_frame
	capture(grade, "fold")
	while not stage.idle():
		await process_frame
	assert(not stage.regalia.visible)
	print("PASS ", grade, " spread, flip, hold, fold")
