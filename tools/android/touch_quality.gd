extends RefCounted

signal changed
enum { HD, ULTRA, SMOOTH }
const KEYS:=["hd","ultra","smooth"]
const TITLES:=["高清","极致","流畅"]
const STEPS:=[1.,.85,.70]
var preset:=ULTRA
var _path:String
var _step:=0
var _seconds:=0.
var _frames:=0
var _stable:=0

func _init(path:="user://quality.cfg"):
	_path=ProjectSettings.globalize_path(path)
	var file:=FileAccess.open(_path,FileAccess.READ)
	if file and file.get_length()<=6:
		# Only explicit presets override Ultra. Legacy "native" uses the default.
		var index:=KEYS.find(file.get_as_text())
		if index>=0:
			preset=index

func title() -> String:
	return TITLES[preset]

func select(index:int) -> String:
	if index==preset or index<HD or index>SMOOTH:
		return ""
	preset=index
	_reset()
	changed.emit()
	var file:=FileAccess.open(_path,FileAccess.WRITE)
	if file and file.store_string(KEYS[preset]):
		file.flush()
		if file.get_error()==OK:
			return ""
	return "画质已切换，但无法保存到本机。下次启动时请重新选择。"

# The portrait and name plates always use the original assets. Only shrink
# the roster texture if its full-size grid exceeds this GPU's texture limit.
static func badge_cell(cell:Vector2,grid:Vector2i) -> Vector2i:
	var device:=RenderingServer.get_rendering_device()
	var limit:=int(device.limit_get(RenderingDevice.LIMIT_MAX_TEXTURE_SIZE_2D)) if device else 4096
	var size:=cell*Vector2(grid)
	return Vector2i(cell*minf(1.,float(limit)/maxf(size.x,size.y)))

# The stage's camera and UI use logical coordinates. Scale just the feed
# texture once, based on the physical pixels occupied by its TextureRect.
func render_size(rect:Vector2,screen:Vector2,window:Vector2i) -> Vector2i:
	var pixels:=rect/screen.maxf(1.)*Vector2(window)
	var ratio:=1. if preset==ULTRA else .8
	if preset==SMOOTH:
		ratio=minf(2./3.,sqrt(1280.*720./maxf(1.,pixels.x*pixels.y)))*STEPS[_step]
	return Vector2i((pixels*ratio).round()).maxi(2)

func _reset():
	_step=0
	_seconds=0.
	_frames=0
	_stable=0

# Only sustained pressure should reallocate the render target. Ignore long
# pauses, and require three healthy windows before trying a higher step.
func sample(delta:float):
	if preset!=SMOOTH or delta<=0. or delta>.25:
		return
	_seconds+=delta
	_frames+=1
	if _seconds<2.:
		return
	var fps:=_frames/_seconds
	_seconds=0.
	_frames=0
	_stable=_stable+1 if fps>=29. else 0
	if fps<25. and _step<STEPS.size()-1:
		_step+=1
	elif _stable>=3 and _step>0:
		_step-=1
	else:
		return
	_stable=0
	changed.emit()

func attach(stage:Node):
	_reset()
	var original:=Engine.max_fps
	var update:=_apply.bind(stage)
	changed.connect(update)
	stage.tree_exiting.connect(func():
		changed.disconnect(update)
		Engine.max_fps=original
		_reset(),CONNECT_ONE_SHOT)
	update.call()

func _apply(stage:Node):
	Engine.max_fps=30 if preset==SMOOTH else 60
	_particles(stage.crystals.multimesh)
	for layer in stage.galaxy.rig.get_children():
		# Burst visibility is managed by the prize animation itself.
		if layer is MultiMeshInstance3D and layer not in stage.galaxy.burst_layers:
			_particles(layer.multimesh)

func _particles(mesh:MultiMesh):
	mesh.visible_instance_count=int(mesh.instance_count*.65*STEPS[_step]) if preset==SMOOTH else -1
