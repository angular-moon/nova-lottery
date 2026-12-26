extends SceneTree

const Server=preload("res://scripts/phone_server.gd")
const LOOPBACK="127.0.0.1"
var server:=Server.new()
var page:=preload("res://scripts/phone_page.gd").html()
var phase:="idle"
var actions:=[]
var host:=""
var auth:=""
var request_pending:=false

func state() -> Dictionary:
	return {"title":"星耀盛典","phase":phase,"revision":"r%d"%actions.size(),
		"count":4,"available":true,"people":["PRIVATE"],"winner":"PRIVATE"}

func command(action:String,revision:String) -> bool:
	if revision!=state().revision:
		return false
	actions.append(action)
	phase="spin" if action=="start" else "reveal"
	return true

func _initialize():
	var ok:=test() and not request_pending
	server.stop()
	server.free()
	if ok:
		print("PASS phone server on loopback only")
		print("NOVA_TEST_DONE phone_server")
	quit(0 if ok else 1)

func start() -> bool:
	var problem:=server.start(LOOPBACK,page,state,command)
	if problem:
		push_error(problem)
		return false
	host=server.url.trim_prefix("http://").trim_suffix("/")
	auth="X-Nova-Key: "+server.code+"\r\n"
	return server.url.begins_with("http://127.0.0.1:") and server.code.length()==10

func open_client() -> StreamPeerTCP:
	var socket:=StreamPeerTCP.new()
	assert(socket.connect_to_host(LOOPBACK,host.get_slice(":",1).to_int())==OK)
	for i in 500:
		socket.poll()
		server._process(0.)
		if socket.get_status()==StreamPeerTCP.STATUS_CONNECTED:
			return socket
		OS.delay_msec(1)
	assert(false,"Loopback connection did not complete")
	return socket

func request(route:String,expected:int,headers:String="",body:String="",alternate_host:String="") -> String:
	assert(not request_pending)
	request_pending=true
	var peer:=open_client()
	var text:=route+" HTTP/1.1\r\nHost: "+(host if not alternate_host else alternate_host)+"\r\n"+headers
	if body:
		text+="Content-Type: application/json\r\nContent-Length: %d\r\n"%body.to_utf8_buffer().size()
	var payload:=(text+"\r\n"+body).to_utf8_buffer()
	# Feed a partial header or request body before sending the last bytes.
	var split:=payload.size()-2 if expected in [200,409] else 5
	assert(peer.put_data(payload.slice(0,split))==OK)
	server._process(0.)
	assert(peer.get_available_bytes()==0)
	assert(peer.put_data(payload.slice(split))==OK)
	var response:=PackedByteArray()
	for i in 1000:
		server._process(0.)
		peer.poll()
		if peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
			break
		var n:=peer.get_available_bytes()
		if n>0:
			response.append_array(peer.get_data(n)[1])
		OS.delay_msec(1)
	peer.disconnect_from_host()
	var result:=response.get_string_from_utf8()
	assert(result.begins_with("HTTP/1.1 %d "%expected),"Unexpected status for "+route)
	assert(not result.contains("Access-Control-Allow-Origin"))
	assert(result.contains("Cache-Control: no-store"))
	var end:=result.find("\r\n\r\n")
	assert(end>0)
	var content:=result.substr(end+4)
	assert(result.contains("Content-Length: %d\r\n"%content.to_utf8_buffer().size()))
	request_pending=false
	return content

func test() -> bool:
	for invalid in ["","*","0.0.0.0","::","127.0.0.2","192.0.2.1"]:
		assert(server.start(invalid,page,state,command)!="")
		assert(not server.url and not server.code)
	assert(start())
	assert(not server.connected_recently())
	assert(page.contains("X-Nova-Key") and page.contains("/command") and page.contains("/state"))
	assert(request("GET /",200)==page)
	request("GET /state",401)
	request("GET /state",401,"X-Nova-Key: wrong\r\n")
	request("GET /state",403,auth+"Origin: http://example.invalid\r\n")
	request("GET /state",403,auth,"","example.invalid")
	request("OPTIONS /command",404)
	request("GET /people",404,auth)
	assert(not server.connected_recently())
	var response:=request("GET /state",200,auth)
	assert(not response.contains("PRIVATE") and not response.contains(server.code))
	assert(JSON.parse_string(response).title=="星耀盛典" and server.connected_recently())
	print("PASS public HTML, private state, host and origin checks")
	var begin:='{"action":"start","revision":"r0"}'
	request("POST /command",401,"",begin)
	request("POST /command",400,auth,"bad data")
	request("POST /command",400,auth,'{"action":"void","revision":"r0"}')
	request("POST /command",400,auth,'{"action":"start","revision":"r0","id":2}')
	request("POST /command",400,auth+"Transfer-Encoding: chunked\r\n",begin)
	request("POST /command",400,auth+auth,begin)
	request("POST /command",413,auth,"x".repeat(Server.BODY_LIMIT+1))
	assert(actions.is_empty())
	var origin:="Origin: http://"+host+"\r\n"
	response=request("POST /command",200,auth+origin,begin)
	assert(JSON.parse_string(response).phase=="spin")
	request("POST /command",409,auth,begin)
	request("POST /command",200,auth,'{"action":"lock","revision":"r1"}')
	assert(actions==["start","lock"])
	print("PASS fragmented bodies, authorized commands, malformed and stale requests")
	var waiting:=open_client()
	assert(waiting.put_data("GET /state HTTP/1.1\r\n".to_ascii_buffer())==OK)
	assert(request("GET /",200)==page)
	assert(server._clients.size()==1)
	server._clients[0].deadline=0
	server._process(0.)
	assert(server._clients.is_empty())
	waiting.disconnect_from_host()
	var previous:=auth
	server.stop()
	assert(not server.url and not server.code and not server.connected_recently() and not server._listener.is_listening())
	assert(start() and auth!=previous)
	request("GET /state",401,previous)
	request("GET /state",200,auth)
	print("PASS concurrent connection, idle timeout, stop and fresh pairing")
	return true
