extends Node
## 같은 네트워크(공유기)의 방 자동 찾기 (autoload: Discovery)
##
## 참가하려는 쪽이 1초마다 "KOKO?" 를 방송(broadcast)하면, 방장이 보낸 사람에게 직접 답한다.
## 방장이 방송하는 방식보다 이쪽이 휴대폰에서 잘 된다 (안드로이드는 방송을 받으려면 따로 권한이 필요한 경우가 있다).
## 브라우저는 UDP 를 쓸 수 없어서 웹 버전에서는 꺼진다.

signal rooms_changed

const PORT := 24682
const ASK := "KOKO?"
const EXPIRE := 3.5

## 찾은 방: ip -> {"name", "count", "max", "playing", "t"}
var rooms := {}

var _host: PacketPeerUDP
var _client: PacketPeerUDP
var _ask_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func supported() -> bool:
	return not OS.has_feature("web")


# ---------------------------------------------------------------- 방장

func start_host() -> void:
	if not supported() or _host != null:
		return
	_host = PacketPeerUDP.new()
	if _host.bind(PORT) != OK:
		push_warning("[discovery] port %d busy, room will not be listed" % PORT)
		_host = null


func stop_host() -> void:
	if _host != null:
		_host.close()
		_host = null


func _answer() -> void:
	while _host.get_available_packet_count() > 0:
		var pkt := _host.get_packet()
		var ip := _host.get_packet_ip()
		var port := _host.get_packet_port()
		if pkt.get_string_from_utf8() != ASK:
			continue
		var host_cls: String = Net.roster.get(1, {}).get("class", "mage")
		var info := {
			"name": Loc.f("%s 방", ClassDefs.DEFS.get(host_cls, ClassDefs.DEFS.mage).name),
			"count": Net.roster.size(), "max": Net.MAX_PLAYERS,
			"playing": not Net.session.is_empty(),
		}
		_host.set_dest_address(ip, port)
		_host.put_packet(("KOKO!" + JSON.stringify(info)).to_utf8_buffer())


# ---------------------------------------------------------------- 참가하려는 쪽

func start_search() -> void:
	if not supported() or _client != null:
		return
	_client = PacketPeerUDP.new()
	_client.set_broadcast_enabled(true)
	_client.bind(0)
	_ask_t = 0.0


func stop_search() -> void:
	if _client != null:
		_client.close()
		_client = null
	rooms.clear()


func _ask() -> void:
	var targets := {"255.255.255.255": true, "127.0.0.1": true}
	for ip in IP.get_local_addresses():
		var parts := ip.split(".")
		if parts.size() == 4 and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			targets["%s.%s.%s.255" % [parts[0], parts[1], parts[2]]] = true
	for t: String in targets:
		_client.set_dest_address(t, PORT)
		_client.put_packet(ASK.to_utf8_buffer())


func _listen() -> void:
	var changed := false
	var now := Time.get_ticks_msec() / 1000.0
	while _client.get_available_packet_count() > 0:
		var txt := _client.get_packet().get_string_from_utf8()
		var ip := _client.get_packet_ip()
		if not txt.begins_with("KOKO!"):
			continue
		var info: Variant = JSON.parse_string(txt.substr(5))
		if not info is Dictionary:
			continue
		# 같은 컴퓨터에서 127.0.0.1 과 실제 주소로 두 번 답이 오면 실제 주소를 쓴다
		if ip == "127.0.0.1" and rooms.size() > 0:
			continue
		if ip != "127.0.0.1":
			rooms.erase("127.0.0.1")
		info.t = now
		changed = changed or not rooms.has(ip) or rooms[ip].count != info.count or rooms[ip].playing != info.playing
		rooms[ip] = info
	for ip in rooms.keys():
		if now - rooms[ip].t > EXPIRE:
			rooms.erase(ip)
			changed = true
	if changed:
		rooms_changed.emit()


func _process(delta: float) -> void:
	if _host != null:
		_answer()
	if _client != null:
		_ask_t -= delta
		if _ask_t <= 0.0:
			_ask_t = 1.0
			_ask()
		_listen()
