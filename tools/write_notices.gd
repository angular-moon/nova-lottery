extends SceneTree

const Files = preload("res://scripts/event_files.gd")
const Store = preload("res://scripts/event_store.gd")

# Take the notices from the same engine version used for the export.
func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		quit(1)
		return
	var format_file := FileAccess.open(args[2], FileAccess.WRITE)
	if not format_file or not format_file.store_string(str(Store.FORMAT)):
		quit(1)
		return
	format_file.close()
	# Always create fictitious rows. A user may have edited a CSV in the project.
	var issue := Files.write_template(args[1])
	if not issue.is_empty():
		push_error(issue)
		quit(1)
		return
	var output := FileAccess.open(args[0], FileAccess.WRITE)
	if not output:
		quit(1)
		return
	output.store_line("Godot Engine " + Engine.get_version_info().string)
	output.store_line("https://godotengine.org/license/")
	output.store_line(Engine.get_license_text())
	var components := Engine.get_copyright_info()
	var licenses := Engine.get_license_info()
	output.store_line("\nTHIRD-PARTY COMPONENTS\n")
	for item in components:
		output.store_line(item.name)
		for part in item.parts:
			output.store_line("    Files: " + ", ".join(part.files))
			output.store_line("    Copyright: " + "\n               ".join(part.copyright))
			output.store_line("    License: " + part.license)
		output.store_line("")
	output.store_line("\nLICENSE TEXTS\n")
	for key in licenses:
		output.store_line(key)
		output.store_line(licenses[key])
		output.store_line("")
	output.flush()
	var ok := not components.is_empty() and not licenses.is_empty() and output.get_error() == OK
	output.close()
	print("Notices written for %d components and %d licenses" % [components.size(),licenses.size()])
	quit(0 if ok else 1)
