extends Node

signal completed(result:Dictionary)

const Library=preload("res://scripts/roster_library.gd")
const LIMIT:=2*1024*1024
const INVALID:="请扫描电脑上 NOVA 名单库生成的二维码"
const UNAVAILABLE:="无法领取名单，请确认电脑和手机在同一局域网，且分享页未关闭"
const INVALID_DATA:="未收到一份有效的 NOVA 名单，请重新分享"
var _request:HTTPRequest

func _allowed_ip(ip:String) -> bool:
	var parts:=ip.split(".")
	return parts[0]=="10" or ip.begins_with("192.168.") or (parts[0]=="172" and parts[1].to_int() in range(16,32))

# Parse the complete QR locally. Only the canonical numeric address is used to
# construct a request. The fragment travels in a header, never in the URL.
func _target(qr:String) -> Dictionary:
	if qr.length()>42:
		return {}
	var pattern:=RegEx.create_from_string(r"\Ahttp://([0-9]{1,3}(?:\.[0-9]{1,3}){3}):([1-9][0-9]{0,4})/#([A-Za-z0-9_-]{12})\z")
	var parsed:=pattern.search(qr)
	if not parsed:
		return {}
	var ip:=parsed.get_string(1)
	for octet in ip.split("."):
		if octet.to_int()>255 or str(octet.to_int())!=octet:
			return {}
	var port:=parsed.get_string(2)
	if port.to_int()>65535 or not _allowed_ip(ip):
		return {}
	return {"host":ip+":"+port, "key":parsed.get_string(3)}

func receive(qr:String) -> String:
	cancel()
	var target:=_target(qr)
	if not target:
		return INVALID
	if not is_inside_tree() or is_queued_for_deletion():
		return UNAVAILABLE
	var origin:String="http://"+target.host
	var headers:=PackedStringArray(["Host: "+target.host, "Origin: "+origin, "X-Nova-Key: "+target.key])
	_request=HTTPRequest.new()
	_request.timeout=12.0
	_request.max_redirects=0
	_request.accept_gzip=false
	_request.body_size_limit=LIMIT
	add_child(_request)
	_request.request_completed.connect(_done.bind(_request),CONNECT_ONE_SHOT)
	if _request.request(origin+"/roster",headers,HTTPClient.METHOD_POST)!=OK:
		cancel()
		return UNAVAILABLE
	return ""

func cancel():
	if _request:
		var previous:=_request
		_request=null
		previous.cancel_request()
		previous.queue_free()

func _exit_tree():
	cancel()

func _done(result:int,status:int,headers:PackedStringArray,body:PackedByteArray,source:HTTPRequest):
	# A completion already queued before cancel must not affect the next scan.
	if source!=_request or not is_inside_tree() or is_queued_for_deletion():
		return
	_request=null
	source.queue_free()
	completed.emit(_validate(result,status,headers,body))

func _validate(result:int,status:int,headers:PackedStringArray,body:PackedByteArray) -> Dictionary:
	if result==HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED or body.size()>LIMIT:
		return {"issue":"扫码名单不能超过 2 MB"}
	if status in [401,403,410]:
		return {"issue":"二维码无效、已过期或已领取，请在电脑上重新分享"}
	if result!=HTTPRequest.RESULT_SUCCESS or status!=200:
		return {"issue":UNAVAILABLE}
	var json:=false
	for header in headers:
		if header.to_lower().begins_with("content-type:"):
			if json or header.get_slice(":",1).get_slice(";",0).strip_edges().to_lower()!="application/json":
				return {"issue":INVALID_DATA}
			json=true
	# Reject binary workbooks here, before the library's file-format detection.
	if not json or not body or body[0]!="{".unicode_at(0):
		return {"issue":INVALID_DATA}
	var decoded:=Library.decode_transfer(body)
	if decoded.issue or decoded.rosters.size()!=1:
		return {"issue":INVALID_DATA}
	return {"issue":"", "bytes":body}
