extends RefCounted

# Native exports do not run external test scripts. Exercise the shipped desk
# in two processes, with a fresh directory supplied by the build tool.
const Store = preload("res://scripts/event_store.gd")
const Session = preload("res://scripts/event_session.gd")
const Files = preload("res://scripts/event_files.gd")
const Library = preload("res://scripts/music_library.gd")

static func prepare(app: Node) -> bool:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or args[0] != "--verify-release" or args[1] not in ["lock", "resume"]:
		return false
	var folder := args[2].replace("\\", "/").simplify_path()
	if not folder.is_absolute_path() or not folder.get_file().begins_with("smoke-") or not DirAccess.dir_exists_absolute(folder):
		return false
	app.store = Store.new(folder.path_join("events"))
	app.music.library = Library.new(folder.path_join("music"))
	app.ready.connect(_run.bind(app, args[1], folder), CONNECT_DEFERRED)
	return true

static func _run(app: Node, step: String, folder: String):
	var ok := _check(app, step, folder)
	if not ok:
		push_error("NOVA release check failed during " + step)
	app.get_tree().quit(0 if ok else 1)

static func _check(app: Node, step: String, folder: String) -> bool:
	if not app.desk.visible or app.music.library.issue or app.phone.url:
		return false
	# Exercise the desk's normal create/resume paths up to the stage handoff.
	# A headless release cannot render the audience window.
	app.desk.launch.disconnect(app.play)
	if step == "lock":
		if app.desk.page != "draft":
			return false
		app.desk.preview_import(folder.path_join("sample.csv"))
		if not app.desk.modal or not app.desk.modal.has_node("ImportAndUse"):
			return false
		app.desk.modal.get_node("ImportAndUse").pressed.emit()
		if app.desk.people.size() != 4 or app.desk.create_button.disabled:
			return false
		app.desk.start_event(false, app.desk.people)
	else:
		if app.desk.page != "events" or app.desk.history.size() != 1:
			return false
		app.desk.load_activity(app.desk.history[0].key)
		if not app.desk.current:
			return false
		app.desk.resume_event()
	var session: Session = app.desk.current
	if not session or session.rehearsal or not app.desk.busy:
		return false
	if step == "lock" and session.draw():
		return false
	if not session.data.pending or session.data.records.size() != 1 or session.current.size() != 1:
		return false
	var record: Dictionary = session.data.records[0]
	if session.current[0].id != record.id or session.pool.winner != record.id:
		return false
	if step == "resume":
		if session.acknowledge() or Files.write_results(folder.path_join("results.csv"), session.data):
			return false
	var receipt := FileAccess.open(folder.path_join(step + ".json"), FileAccess.WRITE)
	if not receipt:
		return false
	var result := {"key":session.data.key, "code":session.data.people[record.id].code,
		"pending":session.data.pending, "revision":session.data.revision,
		"saveFormat":Store.FORMAT, "build":ProjectSettings.get_setting("application/config/build_label", "")}
	return receipt.store_string(JSON.stringify(result))
