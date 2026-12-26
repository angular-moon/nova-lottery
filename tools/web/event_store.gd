extends "res://scripts/event_store_base.gd"

const BLOCKED:="当前浏览器无法独占并保存活动。请关闭重复的 NOVA 标签页，允许网站存储后刷新。"

func can_write() -> bool:
	return OS.is_userfs_persistent() and JavaScriptBridge.get_interface("NOVAWeb").writable

func save(event:Dictionary) -> String:
	if not can_write():
		return BLOCKED
	var issue:=super(event)
	if not issue:
		JavaScriptBridge.force_fs_sync()
	return issue

func delete_event(key:String,revision:int) -> String:
	if not can_write():
		return BLOCKED
	var issue:=super(key,revision)
	JavaScriptBridge.force_fs_sync()
	return issue
