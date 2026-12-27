extends ScrollContainer

# A touch produces both a mouse event and a ScreenTouch in Godot 4.8. Buttons
# use the latter, while LineEdit and Slider still need mouse events.
# Hold both until we know whether the finger is tapping or dragging.
var down:InputEvent
var mouse_down:InputEventMouseButton
var mouse_event:InputEventMouse
var editor:Control
var origin_scroll:=0
var dragging:=false
var forwarding:=false
var moving:=false
var braking:=false

func _ready():
	scroll_started.connect(func():moving=true)
	scroll_ended.connect(func():moving=false)
	resized.connect(_queue_reveal)

func _queue_reveal():
	# A keyboard resize changes the scroll range after the focus event.
	# Recheck once, after all nested containers have finished resizing.
	var frame:=get_tree().process_frame
	if not frame.is_connected(_reveal_focus):
		frame.connect(_reveal_focus,CONNECT_ONE_SHOT)

func _reveal_focus():
	if is_inside_tree():
		var focused:=get_viewport().gui_get_focus_owner()
		if focused and is_ancestor_of(focused):
			ensure_control_visible(focused)

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_RESIZED:
		_reset()

func _reset():
	down=null
	mouse_down=null
	mouse_event=null
	editor=null

func _has_point(point:Vector2) -> bool:
	# Extend the hit area across the unused margins beside the centered form.
	return point.y>=0 and point.y<size.y

func _editor_at(node:Control,point:Vector2) -> Control:
	for child in node.get_children():
		if child is Control and child.visible and child.get_global_rect().has_point(point):
			if child is LineEdit or child is TextEdit or child is Slider:
				return child
			return _editor_at(child,point)
	return null

func handle_pointer(event:InputEvent):
	if forwarding or not (event is InputEventScreenTouch or event is InputEventScreenDrag or
			event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	if event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT:
		return
	var view:=get_viewport()
	var touch:=event is InputEventScreenTouch or event is InputEventScreenDrag
	var button:=event is InputEventScreenTouch or event is InputEventMouseButton
	if button and event.pressed:
		if not _has_point(event.position-global_position):
			return
		if down and touch and down is InputEventScreenTouch:
			view.set_input_as_handled()
			return
		editor=_editor_at(self,event.position)
		if editor is TextEdit and editor.get_v_scroll_bar().visible:
			return # The text itself can scroll and supports selection handles.
		if not touch and event.device==InputEvent.DEVICE_ID_EMULATION:
			mouse_down=event
			mouse_event=null
		else:
			down=event
			origin_scroll=scroll_vertical
			braking=moving
			scroll_vertical=origin_scroll # Stop any previous fling immediately.
			dragging=false
		view.set_input_as_handled()
		return
	if not down:
		return
	if touch!=(down is InputEventScreenTouch) or (touch and event.index!=down.index):
		if not touch and event.device==InputEvent.DEVICE_ID_EMULATION:
			mouse_event=event
		view.set_input_as_handled()
		return
	if button and event.canceled:
		_reset()
		view.set_input_as_handled()
		return
	var delta:Vector2=event.position-down.position
	if not dragging and delta.length()>=scroll_deadzone:
		dragging=true
		if not button and editor and absf(delta.x)>absf(delta.y):
			_forward(event)
		elif touch and not button:
			# Route this finger to the native scroller for inertia. The original
			# press must hit the scroll surface, never the control underneath.
			var content:Control=get_child(0)
			content.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED
			editor=null
			var drag:=event.duplicate() as InputEventScreenDrag
			drag.relative=delta
			_forward(drag)
			content.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_INHERITED
	if down:
		if dragging:
			scroll_vertical=origin_scroll-roundi(delta.y)
		elif button and not braking:
			_forward(event)
	if button:
		_reset()
	view.set_input_as_handled()

func _forward(event:InputEvent):
	var view:=get_viewport()
	var start:=down
	var mouse_start:=mouse_down if editor else null
	var mouse_end:=mouse_event if mouse_start else null
	_reset()
	forwarding=true
	if mouse_start:
		view.push_input(mouse_start,true)
	view.push_input(start,true)
	if mouse_end:
		view.push_input(mouse_end,true)
	view.push_input(event,true)
	forwarding=false
