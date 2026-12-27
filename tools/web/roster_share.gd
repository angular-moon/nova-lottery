extends Node

# The PC browser cannot listen on the LAN. Its local NOVA launcher opens a
# short-lived second listener only after the host selects an address.
var url:=""
var code:=""
var used:=false
var expires_at:=0
var _poll_at:=0
var _checking:=false

func _request(action:String,body:Dictionary) -> Dictionary:
	var pending=JavaScriptBridge.get_interface("NOVAWeb").share(action,JSON.stringify(body))
	while not pending.result:
		await get_tree().process_frame
	return JSON.parse_string(pending.result)

func networks() -> Array:
	var result:=await _request("addresses",{})
	return result.get("addresses",[])

func begin(ip:String,_html:String,payload:PackedByteArray) -> String:
	var nonce:=Crypto.new().generate_random_bytes(9)
	if nonce.size()!=9:
		return "无法生成分享码"
	code=Marshalls.raw_to_base64(nonce).replace("+","-").replace("/","_")
	var result:=await _request("start",{"ip":ip,"code":code,"payload":payload.get_string_from_utf8()})
	if result.get("issue"):
		stop()
		return result.issue
	url=result.url
	expires_at=Time.get_ticks_msec()+120000
	return ""

func _process(_dt:float):
	if not url or used or _checking or Time.get_ticks_msec()<_poll_at:
		return
	_checking=true
	var result:=await _request("status",{"code":code})
	_checking=false
	if result.has("active") and not result.active:
		used=Time.get_ticks_msec()<expires_at
		code=""
		url=""
	_poll_at=Time.get_ticks_msec()+1000

func stop():
	if code:
		JavaScriptBridge.get_interface("NOVAWeb").share("stop",JSON.stringify({"code":code}))
	code=""
	url=""
	expires_at=0

func _exit_tree():
	stop()
