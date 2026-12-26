extends "res://scripts/event_store_base.gd"

# The session still validates and serializes the same typed records. The mobile
# shell commits a full snapshot in one IndexedDB transaction, then lets the
# stage reveal. Never write a second, unsynchronised IDBFS copy.
var loaded:Dictionary
var staged:Dictionary

func save(event:Dictionary) -> String:
	if not staged.is_empty():
		return "正在保存上一轮，请稍候"
	if event.key.is_empty():
		event.key=_id()
	if not _valid_key(event.key):
		return "无法创建活动编号"
	event.revision+=1
	event.updated=Time.get_datetime_string_from_system(false,true)
	var bytes:=var_to_bytes(event)
	if bytes.is_empty() or bytes.size()>MAX_BYTES:
		return "活动数据超出存档大小限制"
	staged={"key":event.key,"title":event.title,"revision":event.revision,"updated":event.updated,
		"count":event.people.size(),"pending":event.pending,"digest":_digest(bytes),
		"payload":Marshalls.raw_to_base64(bytes)}
	return ""

func load_event(key:String) -> Dictionary:
	if not _valid_key(key) or loaded.get("key")!=key:
		return _failure("活动编号无效")
	var bytes:=Marshalls.base64_to_raw(loaded.get("payload",""))
	if bytes.is_empty() or bytes.size()>MAX_BYTES or _digest(bytes)!=loaded.get("digest"):
		return _failure("活动文件校验失败，请保留原存档")
	var data:Variant=bytes_to_var(bytes)
	if not data is Dictionary or data.get("key")!=key or data.get("revision")!=loaded.get("revision"):
		return _failure("存档版本不匹配")
	return {"issue":"","event":data}
