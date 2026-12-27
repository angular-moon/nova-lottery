extends "res://scripts/phone_server.gd"

# A separate, one-use listener. It shares HTTP framing with the remote, never
# its credentials, callbacks or routes.
const Library = preload("res://scripts/roster_library.gd")
const MAX_BYTES := 2 * 1024 * 1024
const LIFETIME_MS := 120000
var expires_at := 0
var used := false
var _mobile := ""
var _payload := PackedByteArray()
var _recipient:Client

func networks() -> Array:
	return addresses()

func start(_ip:String,_html:String,_state_cb:Callable,_command_cb:Callable) -> String:
	return "名单分享不支持舞台遥控"

func begin(ip:String,html:String,payload:PackedByteArray) -> String:
	stop()
	if payload.size()>MAX_BYTES:
		return "扫码分享的名单不能超过 2 MB"
	if not html or not payload or payload[0]!=123:
		return "请选择一份名单分享"
	var decoded:=Library.decode_transfer(payload)
	if decoded.issue or decoded.rosters.size()!=1:
		return "请选择一份有效的名单分享"
	var key:=Crypto.new().generate_random_bytes(9)
	if key.size()!=9:
		return "无法生成分享码"
	var secret:=Marshalls.raw_to_base64(key).replace("+","-").replace("/","_")
	var issue:=_listen(ip,html,secret)
	if issue:
		return issue
	_payload=Library.encode_transfer(decoded.rosters).bytes
	_mobile="http://%s:8766"%ip
	expires_at=Time.get_ticks_msec()+LIFETIME_MS
	return ""

func stop():
	super()
	_recipient=null
	_payload=PackedByteArray()
	_mobile=""
	expires_at=0
	used=false

func _process(dt:float):
	if url and Time.get_ticks_msec()>=expires_at:
		_listener.stop()
		# A valid claim can cross the expiry boundary during a partial write.
		if _recipient and _step(_recipient):
			return
		var claimed:=used
		stop()
		used=claimed
		return
	super(dt)

func _step(client:Client) -> bool:
	var ready:=not _payload.is_empty()
	var previous:=client.offset
	var more:=super(client)
	if ready and _payload.is_empty():
		_recipient=client
	if client==_recipient:
		if not more:
			_recipient=null
			used=true
		elif client.offset>previous:
			client.deadline=Time.get_ticks_msec()+TIMEOUT_MS
	return more

func _allow_origin(route:String,headers:Dictionary) -> bool:
	var origin:String=headers.get("origin","")
	if route=="OPTIONS /roster":
		return origin==_mobile
	if route=="POST /roster":
		return origin==_mobile or origin==url.left(-1)
	return super(route,headers)

func _dispatch(route:String,headers:Dictionary,payload:PackedByteArray) -> PackedByteArray:
	if route=="GET /":
		return _page
	if route not in ["OPTIONS /roster","POST /roster"]:
		return _reply("404 Not Found")
	if payload:
		return _reply("400 Bad Request")
	var cors:="Access-Control-Allow-Origin: %s\r\nVary: Origin\r\n"%_mobile if headers.origin==_mobile else ""
	if route=="OPTIONS /roster":
		if headers.get("access-control-request-method","")!="POST" or headers.get("access-control-request-headers","").to_lower()!="x-nova-key":
			return _reply("403 Forbidden")
		cors+="Access-Control-Allow-Methods: POST\r\nAccess-Control-Allow-Headers: X-Nova-Key\r\n"
		return _reply("204 No Content","","",cors)
	if not _payload or Time.get_ticks_msec()>=expires_at:
		return _reply("410 Gone","{}","application/json",cors)
	if headers.get("x-nova-key","")!=code:
		return _reply("401 Unauthorized","{}","application/json",cors)
	# Reserve before any socket write. A second connection in the same frame
	# cannot take this payload, even if the first connection subsequently fails.
	var packet:=_response("200 OK",_payload,"application/json",cors)
	_payload=PackedByteArray()
	code=""
	return packet
