extends RefCounted

# Local to the operator's computer. Switching quality never changes the event.
signal changed
var smooth:=false
var _path:String

func _init(path:="user://quality.cfg"):
	_path=ProjectSettings.globalize_path(path)
	var file:=FileAccess.open(_path,FileAccess.READ)
	if file and file.get_length()==6:
		smooth=file.get_buffer(6)=="smooth".to_ascii_buffer()

func select(enabled:bool) -> String:
	if smooth==enabled:
		return ""
	smooth=enabled
	changed.emit()
	# Keep the choice usable for this show even on read-only machines.
	var file:=FileAccess.open(_path,FileAccess.WRITE)
	if file and file.store_string("smooth" if enabled else "native"):
		file.flush()
		if file.get_error()==OK:
			return ""
	return "画质已切换，但无法保存到本机。下次启动时请重新选择。"

# Only scale 3D. Keep the full-size canvas for the HUD, pointer and audience feed.
# Render 1080p at 720p and 4K at 1080p, adjusting for window and display changes.
static func render_scale(pixels:Vector2i) -> float:
	return clampf(1280./maxi(1,maxi(pixels.x,pixels.y)),.5,2./3.)

func attach(stage:Node):
	var view:=stage.get_viewport()
	var original:=view.scaling_3d_scale
	var update:=_apply.bind(view,original)
	changed.connect(update)
	view.size_changed.connect(update)
	stage.tree_exiting.connect(func():
		changed.disconnect(update)
		view.size_changed.disconnect(update)
		view.scaling_3d_scale=original,CONNECT_ONE_SHOT)
	update.call()

func _apply(view:Viewport,original:float):
	var scale:=render_scale(view.size) if smooth else original
	if not is_equal_approx(view.scaling_3d_scale,scale):
		view.scaling_3d_scale=scale
