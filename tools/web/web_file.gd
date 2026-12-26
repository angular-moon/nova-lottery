extends RefCounted

# Only the selected bytes enter WASM. Temporary imports stay off persistent user://.
var _callback:JavaScriptObject
var _path:=""
var _pending:=false

func pick(owner:Control,accept:String,limit:int,on_file:Callable):
	if _pending:
		return
	_pending=true
	var shade:=ColorRect.new()
	shade.color=Color(.013,.023,.066,.55)
	owner.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mode:=owner.process_mode
	owner.process_mode=Node.PROCESS_MODE_DISABLED
	_callback=JavaScriptBridge.create_callback(_received.bind(owner,shade,mode,on_file))
	JavaScriptBridge.get_interface("NOVAWeb").pick(accept,limit,_callback)

func _received(args:Array,owner:Control,shade:Control,mode:int,on_file:Callable):
	_pending=false
	owner.process_mode=mode
	shade.queue_free()
	if args.size()>1 and args[1]:
		owner.notify(args[1])
		return
	if not args[0]:
		return
	var name_:=String(args[0]).get_file().validate_filename()
	if not name_.is_valid_filename():
		owner.notify("文件名无效，请重命名后再试")
		return
	clear()
	# Separate temporary directories let different music cues use identically named files.
	var folder:="/tmp/nova-%d"%get_instance_id()
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		owner.notify("无法创建临时目录")
		return
	_path=folder.path_join(name_)
	var file:=FileAccess.open(_path,FileAccess.WRITE)
	var data:=JavaScriptBridge.js_buffer_to_packed_byte_array(args[2])
	if not file or not file.store_buffer(data):
		owner.notify("无法读取所选文件")
		return
	file.close()
	on_file.call(_path)

func clear():
	if _path and FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	_path=""
