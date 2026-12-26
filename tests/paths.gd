extends RefCounted

const DATA := "res://.tmp/tests/"
const REVIEW := "res://.tmp/review/"

# Individual tests can run directly without the Node.js launcher.
static func temp(name: String, token := "") -> String:
	_ensure(DATA)
	# A failed run may have left files behind, even if the OS reuses its PID.
	if token.is_empty():
		token = Crypto.new().generate_random_bytes(12).hex_encode()
	return DATA + name + "-" + token

static func cleanup(path: String):
	var target := ProjectSettings.globalize_path(path).simplify_path()
	var base := ProjectSettings.globalize_path(DATA).trim_suffix("/")
	var token := target.get_file().rsplit("-", true, 1)[-1]
	assert(target.get_base_dir() == base and token.length() == 24 and token.is_valid_hex_number(false))
	_remove_tree(DirAccess.open(base), target.get_file())

static func _remove_tree(parent: DirAccess, name: String):
	assert(not parent.is_link(name))
	var directory := DirAccess.open(parent.get_current_dir().path_join(name))
	assert(directory, "Cannot open test directory " + name)
	directory.include_hidden = true
	for file in directory.get_files():
		assert(directory.remove(file) == OK)
	for child in directory.get_directories():
		_remove_tree(directory, child)
	assert(parent.remove(name) == OK)

static func review(name: String) -> String:
	_ensure(REVIEW)
	return REVIEW + name + ".png"

static func _ensure(directory: String):
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	assert(err == OK, "Cannot create " + directory + ": " + error_string(err))
