extends Node

# One bounded HTTP request per connection. No filesystem paths or event data
# are exposed here. The stage owner checks the revision and phase at execution.
const ACTIONS := preload("res://scripts/music_manager.gd").ACTIONS + [
	"start", "lock", "advance", "prev", "next", "cancel",
	"history", "cover", "fullscreen", "preview", "console", "motion"]
const PUBLIC_FIELDS := ["phase", "revision", "title", "prize", "gift", "grade", "motion",
	"rehearsal", "count", "available", "switchable", "muted", "brand", "logo",
	"audio_available", "music_enabled", "music_paused", "voice_priority", "music_volume", "music_title",
	"sfx_enabled", "sfx_volume",
	"awarded", "quota", "candidates", "total", "projected", "fullscreen", "preview",
	"can_cover", "can_preview", "can_history", "can_exit", "page", "pages", "focus", "can_prev", "can_next"]
const HEADER_LIMIT := 8192
const BODY_LIMIT := 512
const MAX_CLIENTS := 8
const TIMEOUT_MS := 3000

class Client:
	var socket: StreamPeerTCP
	var deadline: int
	var input := PackedByteArray()
	var output := PackedByteArray()
	var offset := 0

	func _init(peer:StreamPeerTCP):
		socket=peer
		deadline=Time.get_ticks_msec()+TIMEOUT_MS

var url := ""
var code := ""
var _listener := TCPServer.new()
var _clients: Array[Client] = []
var _state: Callable
var _command: Callable
var _page := PackedByteArray()
var _last_seen := -1

static func _private(ip:String) -> bool:
	if ":" in ip or not ip.is_valid_ip_address():
		return false
	var parts:=ip.split(".")
	return parts.size()==4 and (parts[0]=="10" or ip.begins_with("192.168.") or
		(parts[0]=="172" and parts[1].to_int() in range(16,32)))

static func addresses() -> Array:
	var options:=[]
	for ip in IP.get_local_addresses():
		if _private(ip) and ip not in options:
			options.append(ip)
	return options

func start(ip:String,html:String,state_cb:Callable,command_cb:Callable) -> String:
	stop()
	if not html or not state_cb.is_valid() or not command_cb.is_valid():
		return "遥控页面或舞台未就绪"
	var key:=Crypto.new().generate_random_bytes(5)
	if key.size()!=5:
		return "无法生成配对码"
	var issue:=_listen(ip,html,key.hex_encode().to_upper())
	if issue:
		return issue
	_state=state_cb
	_command=command_cb
	return ""

func _listen(ip:String,html:String,secret:String) -> String:
	# Loopback is reserved for local tests and never appears in the network picker.
	if ip!="127.0.0.1" and ip not in addresses():
		return "请选择本机当前可用的局域网地址"
	if _listener.listen(0,ip)!=OK:
		return "无法开启局域网服务，请检查网络后重试"
	code=secret
	url="http://%s:%d/"%[ip,_listener.get_local_port()]
	_page=_reply("200 OK",html,"text/html")
	set_process(true)
	return ""

func connected_recently() -> bool:
	return _last_seen>=0 and Time.get_ticks_msec()-_last_seen<6000

func stop():
	set_process(false)
	_listener.stop()
	for client in _clients:
		client.socket.disconnect_from_host()
	_clients.clear()
	_last_seen=-1
	_state=Callable()
	_command=Callable()
	_page=PackedByteArray()
	code=""
	url=""

func _exit_tree():
	stop()

func _process(_dt:float):
	if not url:
		return
	while _clients.size()<MAX_CLIENTS and _listener.is_connection_available():
		var peer:=_listener.take_connection()
		if not peer:
			break
		var remote:=peer.get_connected_host()
		if remote!="127.0.0.1" and not _private(remote):
			peer.disconnect_from_host()
			break
		_clients.append(Client.new(peer))
	for i in range(_clients.size()-1,-1,-1):
		var client:=_clients[i]
		if not _step(client):
			client.socket.disconnect_from_host()
			_clients.remove_at(i)

func _step(client:Client) -> bool:
	var peer:=client.socket
	if Time.get_ticks_msec()>=client.deadline or peer.poll()!=OK or peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
		return false
	if client.output.is_empty():
		var available:=peer.get_available_bytes()
		if available<=0:
			return true
		if available+client.input.size()>HEADER_LIMIT+BODY_LIMIT:
			return false
		var read:=peer.get_partial_data(available)
		if read[0]!=OK:
			return false
		client.input.append_array(read[1])
		client.output=_parse(client.input)
		if client.output.is_empty():
			return true
	var sent:=peer.put_partial_data(client.output.slice(client.offset,client.offset+128*1024))
	if sent[0]!=OK:
		return false
	client.offset+=sent[1]
	return client.offset<client.output.size()

func _parse(raw:PackedByteArray) -> PackedByteArray:
	if raw.has(0):
		return _reply("400 Bad Request")
	# ASCII decoding preserves one character per byte when locating the body.
	var text:=raw.get_string_from_ascii()
	var end:=text.find("\r\n\r\n")
	if end<0:
		return PackedByteArray() if raw.size()<HEADER_LIMIT else _reply("413 Payload Too Large")
	if end+4>HEADER_LIMIT:
		return _reply("413 Payload Too Large")
	var lines:=text.left(end).split("\r\n")
	var req:=lines[0].split(" ")
	if req.size()!=3 or req[2] not in ["HTTP/1.0","HTTP/1.1"]:
		return _reply("400 Bad Request")
	var headers:={}
	for i in range(1,lines.size()):
		var colon:=lines[i].find(":")
		var field:=lines[i].left(colon).to_lower()
		if colon<=0 or field.strip_edges()!=field or headers.has(field) or field=="transfer-encoding":
			return _reply("400 Bad Request")
		headers[field]=lines[i].substr(colon+1).strip_edges()
	var route:=req[0]+" "+req[1]
	if headers.get("host","")!=url.substr(7).trim_suffix("/") or not _allow_origin(route,headers):
		return _reply("403 Forbidden")
	var length:String=headers.get("content-length","0")
	if length.length()>4 or not length.is_valid_int() or length.to_int()<0 or length.to_int()>BODY_LIMIT:
		return _reply("413 Payload Too Large")
	if raw.size()<end+4+length.to_int():
		return PackedByteArray()
	if raw.size()!=end+4+length.to_int() or (req[0]=="GET" and length.to_int()):
		return _reply("400 Bad Request")
	return _dispatch(route,headers,raw.slice(end+4))

func _allow_origin(_route:String,headers:Dictionary) -> bool:
	return headers.get("origin",url.left(-1))==url.left(-1)

func _dispatch(route:String,headers:Dictionary,payload:PackedByteArray) -> PackedByteArray:
	if route=="GET /":
		return _page
	if route not in ["GET /state","POST /command"]:
		return _reply("404 Not Found")
	if headers.get("x-nova-key","")!=code:
		return _reply("401 Unauthorized")
	if not _state.is_valid() or not _command.is_valid():
		return _reply("503 Service Unavailable")
	if route=="POST /command":
		var json:=JSON.new()
		if json.parse(payload.get_string_from_utf8())!=OK:
			return _reply("400 Bad Request")
		var body:Variant=json.data
		if not body is Dictionary or body.size()!=2 or not body.get("action") is String or body.action not in ACTIONS:
			return _reply("400 Bad Request")
		if not body.get("revision") is String or body.revision.is_empty():
			return _reply("400 Bad Request")
		if not _command.call(body.action,body.revision):
			return _reply("409 Conflict")
	_last_seen=Time.get_ticks_msec()
	var status:Dictionary=_state.call()
	var data:={}
	for field in PUBLIC_FIELDS:
		if typeof(status.get(field)) in [TYPE_STRING,TYPE_BOOL,TYPE_INT,TYPE_FLOAT]:
			data[field]=status[field]
	return _reply("200 OK",JSON.stringify(data))

func _reply(status:String,body:String="{}",mime:String="application/json",extra:="") -> PackedByteArray:
	return _response(status,body.to_utf8_buffer(),mime,extra)

func _response(status:String,bytes:PackedByteArray,mime:String,extra:String) -> PackedByteArray:
	var header:="HTTP/1.1 %s\r\n"%status + extra
	if status!="204 No Content":
		header+="Content-Type: %s; charset=utf-8\r\nContent-Length: %d\r\n"%[mime,bytes.size()]
	header+="Connection: close\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\n"
	header+="Content-Security-Policy: default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'\r\n\r\n"
	var response:=header.to_ascii_buffer()
	response.append_array(bytes)
	return response
