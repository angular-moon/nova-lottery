extends SceneTree

const Server=preload("res://scripts/phone_server.gd")
const Share=preload("res://scripts/roster_share.gd")
const LOOPBACK="127.0.0.1"
const MOBILE="http://127.0.0.1:8766"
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
	var share:=Share.new()
	server=share
	ok=ok and test_share(share) and not request_pending
	share.stop()
	share.free()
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

func request(route:String,expected:int,headers:String="",body:String="",alternate_host:String="",cors:=false) -> String:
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
	var result:=read_reply(peer)
	assert(result.begins_with("HTTP/1.1 %d "%expected),"Unexpected status for "+route)
	if cors:
		assert(result.contains("Access-Control-Allow-Origin: "+MOBILE+"\r\n") and not result.contains("Access-Control-Allow-Credentials"))
	else:
		assert(not result.contains("Access-Control-Allow-Origin"))
	assert(result.contains("Cache-Control: no-store"))
	var end:=result.find("\r\n\r\n")
	assert(end>0)
	var content:=result.substr(end+4)
	if expected==204:
		assert(not content and result.contains("Access-Control-Allow-Methods: POST\r\n"))
		assert(result.contains("Access-Control-Allow-Headers: X-Nova-Key\r\n"))
	else:
		assert(result.contains("Content-Length: %d\r\n"%content.to_utf8_buffer().size()))
	request_pending=false
	return content

func read_reply(peer:StreamPeerTCP) -> String:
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
	return response.get_string_from_utf8()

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
	request("GET /state",403,auth+"Origin: "+MOBILE+"\r\n")
	request("POST /roster",404,auth)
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
	request("POST /command",403,auth+"Origin: null\r\n",begin)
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

func test_share(share:Share) -> bool:
	var html:="<title>领取名单</title>"
	var roster:={"title":"仅分享此表","people":Share.Library.Files.paste_roster("林夏\n何晴").people}
	var data:PackedByteArray=Share.Library.encode_transfer([roster]).bytes
	var too_big:=PackedByteArray()
	too_big.resize(Share.MAX_BYTES+1)
	assert(share.start(LOOPBACK,page,state,command))
	assert(share.begin("0.0.0.0",html,data) and share.begin(LOOPBACK,html,too_big))
	assert(share.begin(LOOPBACK,html,"{}".to_utf8_buffer()))
	assert(share.begin(LOOPBACK,html,Share.Library.encode_transfer([roster,{"title":"另表","people":roster.people}]).bytes))
	assert(not share.url and not share.code and not share._listener.is_listening())
	assert(not share.begin(LOOPBACK,html,data))
	host=share.url.trim_prefix("http://").trim_suffix("/")
	auth="X-Nova-Key: "+share.code+"\r\n"
	assert(share.url.ends_with("/") and share.code.length()==12 and not share.used)
	for ch in share.code:
		assert(ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
	var origin:="Origin: http://"+host+"\r\n"
	var mobile:="Origin: "+MOBILE+"\r\n"
	var preflight:="Access-Control-Request-Method: POST\r\nAccess-Control-Request-Headers: x-nova-key\r\n"
	assert(request("GET /",200)==html)
	for route in ["GET /state","POST /command","GET /roster","GET /?key="+share.code]:
		request(route,404,auth+origin)
	request("GET /",403,mobile)
	request("POST /roster",403,auth+origin,"","127.0.0.1")
	request("POST /roster",403,auth)
	request("POST /roster",403,auth+"Origin: http://127.0.0.1:8765\r\n")
	request("POST /roster",403,auth+"Origin: http://192.168.1.1:8766\r\n")
	request("POST /roster",401,origin)
	request("POST /roster",401,origin+"X-Nova-Key: wrong\r\n")
	request("POST /roster",400,auth+origin,"{}")
	request("POST /roster",400,auth+auth+origin)
	request("OPTIONS /roster",403,origin+preflight)
	request("OPTIONS /roster",403,mobile+preflight.replace("POST","GET"))
	request("OPTIONS /roster",403,mobile+preflight.replace("x-nova-key","x-nova-key, authorization"))
	request("OPTIONS /roster",204,mobile+preflight,"","",true)
	assert(not share.used and share.code and request("POST /roster",200,mobile+auth,"","",true)==data.get_string_from_utf8())
	assert(share.used and not share.code and not share._payload)
	request("POST /roster",410,auth+origin)
	assert(not share.begin(LOOPBACK,html,data) and not share.used)
	assert(share.expires_at-Time.get_ticks_msec() in range(119000,120001))
	share.expires_at=0
	share._process(0.)
	assert(not share.url and not share.code and not share._payload and not share._listener.is_listening())
	print("PASS one-time roster, explicit origins, restricted preflight, remote isolation and expiry")

	# Complete a response that started before expiry, even across partial writes.
	roster.people=Share.Library.Files.paste_roster(("嘉宾".repeat(30)+"\n").repeat(1024)).people
	data=Share.Library.encode_transfer([roster]).bytes
	assert(data.size()>128*1024 and not share.begin(LOOPBACK,html,data))
	host=share.url.trim_prefix("http://").trim_suffix("/")
	var peer:=open_client()
	var post:="POST /roster HTTP/1.1\r\nHost: %s\r\nOrigin: http://%s\r\nX-Nova-Key: %s\r\n\r\n"%[host,host,share.code]
	assert(peer.put_data(post.to_ascii_buffer())==OK)
	for i in 500:
		share._process(0.)
		if not share.code:
			break
		OS.delay_msec(1)
	assert(not share.code and not share.used and not share._payload)
	share.expires_at=0
	var reply:=read_reply(peer)
	assert(not reply.contains("Access-Control-Allow-Origin") and reply.ends_with(data.get_string_from_utf8()))
	assert(share.used and not share.url and not share._clients)
	assert(not share.begin(LOOPBACK,html,data))
	host=share.url.trim_prefix("http://").trim_suffix("/")
	peer=open_client()
	share.stop()
	assert(not share.code and not share.url and not share._payload and not share._clients and not share._listener.is_listening())
	peer.disconnect_from_host()
	print("PASS same-origin roster, uninterrupted partial writes and explicit revocation")
	return true
