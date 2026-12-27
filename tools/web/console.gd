extends "res://scripts/console_base.gd"

var _upload:=preload("res://scripts/web_file.gd").new()

func transfer_picker(output:Dictionary):
	if not output:
		_upload.pick(self,".xlsx,.csv,.json",Library.TRANSFER_LIMIT,_import_transfer)
		return
	var mime:="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" if output.filename.ends_with(".xlsx") else "application/json"
	JavaScriptBridge.download_buffer(output.bytes,output.filename,mime)
	notify("已请求下载 "+output.filename+"，请在浏览器中确认。",true)

func _import_transfer(path_:String):
	preview_import(path_)
	_upload.clear()

func choose_file(task:String):
	if busy or (modal and task not in ["logo","template"]):
		return
	if task=="logo":
		_upload.pick(self,".png,.jpg,.jpeg,.webp",Files.MAX_BYTES,_import_web.bind(task))
		return
	var name_:String="NOVA-名单模板.csv" if task=="template" else "NOVA-中奖明细-"+current.data.key.left(8)+".csv"
	var path_:="/tmp/"+name_
	var issue:=""
	if task=="template":
		issue=Files.write_template(path_,role_theme)
	else:
		issue=refresh_current()
		if not issue:
			issue=Files.write_results(path_,current.data)
	if issue:
		notify(issue)
		return
	var data:=FileAccess.get_file_as_bytes(path_)
	DirAccess.remove_absolute(path_)
	if data.is_empty():
		notify("未能生成文件，请重试")
		return
	JavaScriptBridge.download_buffer(data,name_,"text/csv;charset=utf-8")
	notify("已请求下载 "+name_+"，请在浏览器中确认。",true)

func _import_web(path_:String,task:String):
	selected_file(path_,task)
	_upload.clear()

func request_start(practice:bool):
	if not practice and not store.can_write():
		notify(store.BLOCKED)
		return
	super(practice)

func _show_history(index:int):
	base("events")
	caption("历史活动",98,156,313,79,39,WHITE,true)
	caption("仅保存在当前浏览器和网址，清除网站数据会删除存档。请及时导出中奖明细。",354,175,1420,55,22,GOLD)
	slab(94,267,1735,661)
	make_table(133,298,1657,595)
	table.show_archives(history,index)
	caption("重新载入已锁定的轮次会展示原结果，不会再次抽取。",104,950,1440,56,22,SUB)
