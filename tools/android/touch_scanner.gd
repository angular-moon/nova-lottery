extends Node

# This node lives only while the receiving sheet is open. The Java bridge
# owns the preview and returns only the decoded text, never camera frames.
signal scanned(qr:String)
signal failed(message:String)

const DENIED:="未获得相机权限。请在系统设置中允许 NOVA 使用相机，或从文件导入名单。"
const UNAVAILABLE:="无法打开相机，请重试或从文件导入名单。"
var _camera
var _waiting:=false

func _ready():
	set_process(false)

func begin():
	if OS.get_name()!="Android" or not Engine.has_singleton("JavaClassWrapper") or not Engine.has_singleton("AndroidRuntime"):
		failed.emit(UNAVAILABLE)
		return
	_waiting=true
	get_tree().on_request_permissions_result.connect(_permission)
	if OS.request_permission("CAMERA"):
		_permission("CAMERA",true)

func _permission(permission:String,granted:bool):
	if not _waiting or permission not in ["CAMERA","android.permission.CAMERA"]:
		return
	_waiting=false
	get_tree().on_request_permissions_result.disconnect(_permission)
	if not granted:
		failed.emit(DENIED)
		return
	var wrapper=Engine.get_singleton("JavaClassWrapper")
	_camera=wrapper.wrap("org.novalottery.scan.RosterScanner")
	if not _camera:
		failed.emit(UNAVAILABLE)
		return
	_camera.start(Engine.get_singleton("AndroidRuntime").getActivity())
	if wrapper.get_exception():
		_camera=null
		failed.emit(UNAVAILABLE)
		return
	set_process(true)

func _process(_dt):
	var result=_camera.poll()
	if result=="":
		return
	set_process(false)
	_camera=null
	if result is String and result.begins_with("ok:"):
		scanned.emit(result.substr(3))
	elif result=="cancel":
		failed.emit("已取消扫码")
	elif result is String and result.begins_with("error:"):
		failed.emit(result.substr(6))
	else:
		failed.emit(UNAVAILABLE)

func _exit_tree():
	if _waiting:
		get_tree().on_request_permissions_result.disconnect(_permission)
		_waiting=false
	if _camera:
		_camera.stop()
		_camera=null
