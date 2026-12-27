extends RefCounted

const Receiver=preload("res://scripts/touch_receiver.gd")
const Scanner=preload("res://scripts/touch_scanner.gd")
const Share=preload("res://scripts/roster_share.gd")
const Library=preload("res://scripts/roster_library.gd")
const LOCAL:="127.0.0.1"
var replies:=[]

# Stand in only for the hardware boundary. The APK build separately decodes
# a known QR with the same Java code that reads Android preview frames.
class Camera extends RefCounted:
	var result:=""
	var stopped:=false

	func poll() -> String:
		var text:=result
		result=""
		return text

	func stop():
		stopped=true

func _check_camera(app:Node):
	var scanner:=Scanner.new()
	var failures:=[]
	var codes:=[]
	app.add_child(scanner)
	scanner.failed.connect(func(message:String):failures.append(message))
	scanner.scanned.connect(func(qr:String):codes.append(qr))
	var permission:=app.get_tree().on_request_permissions_result
	scanner._waiting=true
	permission.connect(scanner._permission)
	permission.emit("android.permission.CAMERA",false)
	assert(failures.pop_front()==Scanner.DENIED and not permission.is_connected(scanner._permission))
	var camera:=Camera.new()
	for answer in ["cancel","error:相机不可用","ok:http://192.168.0.1:8010/#abcdefghijkl"]:
		scanner._camera=camera
		scanner.set_process(true)
		scanner._process(0.0)
		assert(scanner.is_processing())
		camera.result=answer
		scanner._process(0.0)
		assert(not scanner.is_processing() and not scanner._camera)
	assert(failures==["已取消扫码","相机不可用"] and codes==["http://192.168.0.1:8010/#abcdefghijkl"])
	scanner._camera=camera
	scanner.free()
	assert(camera.stopped)

class Loopback extends Receiver:
	func _allowed_ip(ip:String) -> bool:
		return ip=="127.0.0.1"

class Redirect extends Share:
	var hits:=0

	func _dispatch(_route:String,_headers:Dictionary,_payload_bytes:PackedByteArray) -> PackedByteArray:
		hits+=1
		return _reply("302 Found","{}","application/json","Location: "+url+"roster\r\n")

func _check_targets():
	var parser:=Receiver.new()
	var suffix:="/#AbcdeF01-_89"
	for host in ["10.1.2.3:1","172.16.0.1:80","172.31.255.254:65535","192.168.123.234:8766"]:
		assert(parser._target("http://"+host+suffix).host==host)
	for host in ["127.0.0.1","0.0.0.0","localhost","[::1]","8.8.8.8","10.1","10.256.0.1",
		"172.15.1.2","172.32.1.2","192.169.1.1","10.0.00.1","010.0.0.1","10.0.0.1.test","user@10.1.2.3"]:
		assert(not parser._target("http://"+host+":8123"+suffix))
	for port in ["","0","-1","65536","08766","8766/roster","8766?x","8766@localhost"]:
		assert(not parser._target("http://10.1.2.3:"+port+suffix))
	var url:="http://10.1.2.3:8766"+suffix
	for bad in [url.replace("http:","https:"),url+" ",url+"\n",url.left(-1),url+"a",url.replace("_","/"),url.replace("#","%23")]:
		assert(not parser._target(bad))
	parser.free()

func _received(result:Dictionary):
	replies.append(result)

func _request(receiver:Receiver,qr:String) -> Dictionary:
	assert(not replies and not receiver.receive(qr))
	var deadline:=Time.get_ticks_msec()+5000
	while not replies and Time.get_ticks_msec()<deadline:
		await receiver.get_tree().process_frame
	assert(replies.size()==1)
	return replies.pop_front()

func run(app:Node):
	_check_camera(app)
	_check_targets()
	var share:=Share.new()
	var receiver:=Loopback.new()
	app.add_child(share)
	app.add_child(receiver)
	receiver.completed.connect(_received)
	var people:Array=Library.Files.paste_roster(("虚构人员".repeat(10)+"\n").repeat(1024)).people
	var record:={"title":"扫码测试","people":people}
	var bytes:PackedByteArray=Library.encode_transfer([record]).bytes
	assert(not share.begin(LOCAL,"page",bytes))
	var qr:=share.url+"#"+share.code
	assert(receiver.receive("invalid") and not replies)
	var result:=await _request(receiver,qr.left(-1)+("b" if qr.ends_with("a") else "a"))
	assert(result.issue and not result.has("bytes") and not share.used)
	result=await _request(receiver,qr)
	assert(not result.issue and result.bytes==bytes and share.used)
	result=await _request(receiver,qr)
	assert(result.issue and not result.has("bytes"))
	# Revoke an unclaimed QR. Test listener shutdown and reuse of the old key
	# separately so the check doesn't depend on the OS's closed-port timeout.
	assert(not share.begin(LOCAL,"page",bytes))
	var revoked:=share.code
	share.stop()
	assert(not share._listener.is_listening() and not share.url and not share.code and not share._payload)
	assert(not share.begin(LOCAL,"page",bytes))
	result=await _request(receiver,share.url+"#"+revoked)
	assert(result.issue and not result.has("bytes") and not share.used)
	share.expires_at=Time.get_ticks_msec()
	share._process(0.0)
	assert(not share._listener.is_listening() and not share.code and not share._payload)
	for failure in [HTTPRequest.RESULT_CANT_CONNECT,HTTPRequest.RESULT_TIMEOUT]:
		result=receiver._validate(failure,0,PackedStringArray(),PackedByteArray())
		assert(result.issue==Receiver.UNAVAILABLE and not result.has("bytes"))

	var redirect:=Redirect.new()
	app.add_child(redirect)
	assert(not redirect.begin(LOCAL,"page",bytes))
	result=await _request(receiver,redirect.url+"#"+redirect.code)
	assert(result.issue and redirect.hits==1 and not redirect.used)
	redirect.free()

	var extra:={"title":"另表","people":[people[0]]}
	var large:=PackedByteArray()
	large.resize(Receiver.LIMIT+1)
	var headers:=PackedStringArray(["Content-Type: application/json"])
	for invalid in [large,"{}".to_utf8_buffer(),Library.encode_transfer([record,extra]).bytes]:
		result=receiver._validate(HTTPRequest.RESULT_SUCCESS,200,headers,invalid)
		assert(result.issue and not result.has("bytes"))

	# Hold the server until the receive operation is cancelled or its owner exits.
	for release in [false,true]:
		assert(not share.begin(LOCAL,"page",bytes))
		share.set_process(false)
		assert(not receiver.receive(share.url+"#"+share.code))
		for i in 3:
			await app.get_tree().process_frame
		if release:
			receiver.free()
		else:
			receiver.cancel()
		share.stop()
		for i in 4:
			await app.get_tree().process_frame
		assert(not replies)
	share.free()
	print("PASS Android private QR validation, one-use loopback transfer, revocation, redirect and cancellation")
