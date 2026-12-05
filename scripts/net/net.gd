extends Node
## 네트워크 세션 관리 (autoload: Net)
##
## 구조: 방장(호스트)이 서버를 겸하는 listen server. 게임 판정(스폰, 피해, 드롭)은
## 항상 multiplayer authority(호스트, peer id 1)에서만 실행한다.
## 나중에 전용 서버를 붙일 때는 같은 코드를 `--server` 플래그로 headless 실행해
## 로컬 플레이어 없이 authority 역할만 하게 만든다.
##
## 플레이어는 전역 싱글톤으로 두지 않는다. 각 플레이어 노드는 그룹 "players" 에
## 들어가고, 적은 가장 가까운 플레이어를 찾아 추적한다.

signal hosted
signal joined
signal join_failed
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal session_ended

const DEFAULT_PORT := 24680
const MAX_PLAYERS := 4

## true 면 전용 서버 모드 (로컬 플레이어 없음, 화면 없음). 아직 스텁.
var is_dedicated_server := false

var _peer: ENetMultiplayerPeer


func _ready() -> void:
	var args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	is_dedicated_server = args.has("--server")
	multiplayer.peer_connected.connect(func(id: int) -> void: peer_joined.emit(id))
	multiplayer.peer_disconnected.connect(func(id: int) -> void: peer_left.emit(id))
	multiplayer.connected_to_server.connect(func() -> void: joined.emit())
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	if is_dedicated_server:
		# TODO(전용 서버): 로비/매치 흐름이 생기면 여기서 바로 host() 하고 대기한다.
		print("[Net] dedicated server mode requested (stub)")


func host(port: int = DEFAULT_PORT) -> Error:
	leave()
	_peer = ENetMultiplayerPeer.new()
	# 전용 서버면 서버 자신은 플레이어가 아니므로 접속 가능 인원을 그대로 MAX_PLAYERS 로 둔다.
	# listen server 면 방장 1명을 뺀 나머지가 접속한다.
	var max_clients := MAX_PLAYERS if is_dedicated_server else MAX_PLAYERS - 1
	var err := _peer.create_server(port, max_clients)
	if err != OK:
		_peer = null
		return err
	multiplayer.multiplayer_peer = _peer
	hosted.emit()
	return OK


func join(address: String, port: int = DEFAULT_PORT) -> Error:
	leave()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(address, port)
	if err != OK:
		_peer = null
		return err
	multiplayer.multiplayer_peer = _peer
	return OK


func leave() -> void:
	if _peer == null:
		return
	_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	session_ended.emit()


## 판정 코드는 이 값이 true 일 때만 실행한다. 오프라인(1인)일 때도 true.
func is_authority() -> bool:
	return multiplayer.is_server()


func _on_connection_failed() -> void:
	leave()
	join_failed.emit()


func _on_server_disconnected() -> void:
	leave()
