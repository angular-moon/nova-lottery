extends RefCounted

var window:Window

# Feed the real input queue so Godot also generates the mouse partner of each
# touch. Directly emitting Button.pressed cannot catch taps leaking out of drags.
func _send(event:InputEvent):
	var transform:=window.get_final_transform()
	event.position=transform*event.position
	if event is InputEventScreenDrag:
		event.relative=transform.basis_xform(event.relative)
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _touch(start:Vector2,offsets:Array,cancel:=false):
	var press:=InputEventScreenTouch.new()
	press.pressed=true
	press.position=start
	_send(press)
	var previous:=start
	for offset in offsets:
		var move:=InputEventScreenDrag.new()
		move.position=start+offset
		move.relative=move.position-previous
		previous=move.position
		_send(move)
	var release:=InputEventScreenTouch.new()
	release.position=previous
	release.canceled=cancel
	_send(release)

func _mouse_drag(start:Vector2):
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.button_mask=MOUSE_BUTTON_MASK_LEFT
	press.position=start
	press.pressed=true
	window.push_input(press,true)
	var move:=InputEventMouseMotion.new()
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	move.relative=Vector2(0,-15)
	move.position=start+move.relative
	window.push_input(move,true)
	var release:=InputEventMouseButton.new()
	release.button_index=MOUSE_BUTTON_LEFT
	release.position=move.position
	window.push_input(release,true)

func _settle():
	for i in 5:
		await window.get_tree().process_frame

func _fling(scroller:ScrollContainer,point:Vector2):
	var press:=InputEventScreenTouch.new()
	press.position=point
	press.pressed=true
	_send(press)
	var drag:=InputEventScreenDrag.new()
	drag.relative=Vector2(0,-20)
	drag.position=point+drag.relative
	_send(drag)
	# Give the native scroller time to measure speed before lifting.
	await window.get_tree().process_frame
	await window.get_tree().process_frame
	var release:=InputEventScreenTouch.new()
	release.position=point+Vector2(0,-20)
	_send(release)
	var lifted:=scroller.scroll_vertical
	await window.get_tree().process_frame
	assert(scroller.scroll_vertical>lifted)

func run(app):
	window=app.get_window()
	var original:=window.size
	var emulation:=Input.emulate_mouse_from_touch
	Input.emulate_mouse_from_touch=true
	window.size=Vector2i(872,412)
	await _settle()
	var page:ScrollContainer=app.body.get_parent()
	var area:=page.get_global_rect()
	assert(area.position.x>50 and area.end.x<app.screen.size.x-50)
	var left:=Vector2(8,area.get_center().y)
	var right:=Vector2(app.screen.size.x-8,left.y)
	_touch(left,[Vector2(0,-48)])
	assert(page.scroll_vertical>=47)
	_touch(right,[Vector2(0,56)])
	assert(page.scroll_vertical==0)
	await _settle()
	var line:LineEdit=app.body.find_children("*","LineEdit",true,false)[0]
	var point:=line.get_global_rect().get_center()
	_touch(point,[Vector2(1,-16)])
	assert(page.scroll_vertical>0 and not line.has_focus())
	page.scroll_vertical=0
	await _settle()
	_touch(point,[])
	assert(line.has_focus())
	var normal:Vector4i=app.insets
	var keyboard:=Vector4i(0,7,0,268)
	app._apply_insets(keyboard)
	await _settle()
	assert(page.get_global_rect().encloses(line.get_global_rect()))
	assert(page.get_global_rect().end.y<=412-keyboard.w)
	app._apply_insets(normal)
	await _settle()
	assert(app.head.visible and app.bar.visible and page.get_global_rect()==area)
	line.release_focus()
	var paste:Button
	for item in app.body.find_children("*","Button",true,false):
		if item.text=="粘贴名单":
			paste=item
	point=paste.get_global_rect().get_center()
	assert(area.has_point(point))
	_touch(point,[Vector2(0,-17),Vector2.ZERO])
	_touch(point,[],true)
	_mouse_drag(point)
	assert(not app.sheet and page.scroll_vertical>0)
	page.scroll_vertical=0
	await _settle()
	_touch(point,[Vector2(2,-3)])
	assert(app.sheet)
	await _settle()
	var input:TextEdit=app.fields.find_children("*","TextEdit",true,false)[0]
	var outer:ScrollContainer=app.fields.get_parent()
	point=input.get_global_rect().get_center()
	_touch(point,[Vector2(0,-16)])
	assert(outer.scroll_vertical>0 and not input.has_focus())
	outer.scroll_vertical=0
	await _settle()
	_touch(point,[])
	assert(input.has_focus())
	input.text="测试姓名\n".repeat(75)
	app._apply_insets(keyboard)
	await _settle()
	assert(input.size.y>=48 and outer.get_global_rect().encloses(input.get_global_rect()))
	assert(outer.get_global_rect().end.y<=412-keyboard.w)
	point=input.get_global_rect().get_center()
	var before:=outer.scroll_vertical
	input.scroll_vertical=0
	_touch(point,[Vector2(0,-52),Vector2(0,-85)])
	assert(input.scroll_vertical>0 and outer.scroll_vertical==before)
	app._apply_insets(normal)
	await _settle()
	assert(input.size.y==235 and app.submit.visible)
	app.close_sheet()
	app.open_sheet("滚动测试")
	var toggle:CheckBox=app.toggle(app.fields,"勾选",false)
	var selector:OptionButton=app.select(app.fields,["甲","乙"],0)
	var slider:=HSlider.new()
	slider.custom_minimum_size.y=48
	app.fields.add_child(slider)
	app.label(app.fields,"尾部").custom_minimum_size.y=512
	var sheet:ScrollContainer=app.fields.get_parent()
	await _settle()
	_touch(right,[Vector2(0,-50)])
	assert(sheet.scroll_vertical>0 and page.scroll_vertical==0)
	sheet.scroll_vertical=0
	await _settle()
	for control in [toggle,selector,slider]:
		_touch(control.get_global_rect().get_center(),[Vector2(1,-18)])
		assert(sheet.scroll_vertical>0 and not toggle.button_pressed and not selector.get_popup().visible and slider.value==0)
		sheet.scroll_vertical=0
		await _settle()
	_touch(slider.get_global_rect().get_center(),[Vector2(80,1)])
	assert(slider.value>50 and sheet.scroll_vertical==0)
	_touch(toggle.get_global_rect().get_center(),[])
	assert(toggle.button_pressed)
	await _fling(sheet,left)
	var stop:=sheet.scroll_vertical
	point=selector.get_global_rect().get_center()
	assert(sheet.get_global_rect().has_point(point))
	_touch(point,[])
	await _settle()
	assert(sheet.scroll_vertical==stop and not selector.get_popup().visible)
	_touch(selector.get_global_rect().get_center(),[])
	assert(selector.get_popup().visible)
	selector.get_popup().hide()
	app.close_sheet()
	Input.emulate_mouse_from_touch=emulation
	window.size=original
	await _settle()
