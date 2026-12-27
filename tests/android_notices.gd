extends RefCounted

func _settle(tree:SceneTree):
	for i in 3:
		await tree.process_frame

func _check_bounds(app):
	var area:Rect2=app.toast.get_global_rect()
	var margins:Vector4i=app.insets
	assert(app.toast.visible and area.has_area() and area.size.x<=344)
	assert(area.position.x>=margins.x and area.end.x<=app.screen.size.x-margins.z)
	assert(area.position.y>=margins.y and area.end.y<=app.screen.size.y-margins.w)

func _touch(window:Window,point:Vector2,dy:=0.):
	var press:=InputEventScreenTouch.new()
	press.position=point
	press.pressed=true
	window.push_input(press,true)
	if dy:
		var move:=InputEventScreenDrag.new()
		move.relative=Vector2(0,dy)
		move.position=point+move.relative
		window.push_input(move,true)
	var release:=InputEventScreenTouch.new()
	release.position=point+Vector2(0,dy)
	window.push_input(release,true)

func run(app):
	var window:Window=app.get_window()
	var tree:=window.get_tree()
	var original:=window.size
	var margins:Vector4i=app.insets
	app.notify("已保存")
	await _settle(tree)
	_check_bounds(app)
	assert(app.toast.size.x<160 and app.toast.size.y<=36)
	if DisplayServer.get_name()!="headless":
		assert(app.page_title.get_global_rect().encloses(app.toast.get_global_rect()))
	assert(app.toast.mouse_filter==Control.MOUSE_FILTER_IGNORE)
	for label in app.toast.find_children("*","Label",true,false):
		assert(label.mouse_filter==Control.MOUSE_FILTER_IGNORE)
	# An identical callback should not restart the timer.
	await tree.create_timer(.7).timeout
	app.notify("已保存")
	await tree.create_timer(.7).timeout
	assert(not app.toast.visible)

	# A previous success must not dismiss a newer warning, even on rotation.
	app.notify("已删除")
	var previous:PanelContainer=app.toast
	await tree.create_timer(.35).timeout
	app.report("无法保存到本机，请检查剩余存储空间后重试。原来的名单仍保留在本机。")
	await _settle(tree)
	assert(not is_instance_valid(previous) or previous==app.toast or not previous.visible)
	_check_bounds(app)
	assert(app.toast.warning and app.toast.size.y<=56)
	assert(not app.toast.get_global_rect().intersects(app.bar.get_global_rect()))
	window.size=Vector2i(916,412)
	await _settle(tree)
	for edges in [Vector4i(42,12,0,268),Vector4i(0,12,42,268)]:
		app._apply_insets(edges)
		await _settle(tree)
		_check_bounds(app)
	await tree.create_timer(1.05).timeout
	assert(app.toast.visible)
	await tree.create_timer(1.55).timeout
	assert(not app.toast.visible)

	app._apply_insets(Vector4i.ZERO)
	await _settle(tree)
	var page:ScrollContainer=app.body.get_parent()
	var scroll:=page.scroll_vertical
	var point:=Vector2(8,page.get_global_rect().get_center().y)
	for dy in [0.,-44.]:
		app.notify("已保存")
		await _settle(tree)
		assert(app.toast.visible)
		_touch(window,point,dy)
		await tree.create_timer(.25).timeout
		assert(not app.toast.visible and not app.sheet)
		assert(page.scroll_vertical>=scroll-dy)
	page.scroll_vertical=scroll
	window.size=original
	await _settle(tree)
	app._apply_insets(margins)
	await _settle(tree)
