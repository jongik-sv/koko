extends Node
## 네트워크 세션 관리 (autoload: Net)
##
## 통신: WebSocket (TCP). 브라우저(웹 버전)도 참가할 수 있게 하려고 ENet(UDP) 대신 쓴다.
## 브라우저는 방을 만들 수 없고 참가만 한다.
##
## 구조: 방장(호스트)이 서버를 겸하는 listen server. 게임 판정(스폰, 피해, 드롭, 레벨업)은
## 항상 multiplayer authority(호스트, peer id 1)에서만 실행한다. 참가자는 입력만 보내고
## 방장이 보내 주는 화면 상태(스냅숏)를 그린다.
##
## RPC 는 모두 이 autoload 에 둔다. 게임 씬은 다시 시작할 때 새로 만들어지므로
## 노드 경로가 바뀌지 않는 곳에 두어야 RPC 가 길을 잃지 않는다. 받은 내용은 Net.game 으로 넘긴다.
##
## 흐름: 메뉴에서 방 만들기/참가 → 로비(각자 직업 선택) → 방장이 시작(start_game) →
## 모두 게임 씬으로 이동 → 참가자가 scene_ready 를 보내면 방장이 판을 굴리기 시작한다.

signal hosted
signal joined
signal join_failed
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal session_ended
signal roster_changed
signal disconnected(reason: String)

const DEFAULT_PORT := 24680
const MAX_PLAYERS := 4
const GAME_SCENE := "res://scenes/game/game.tscn"
const MENU_SCENE := "res://scenes/menu/menu.tscn"

## true 면 전용 서버 모드 (로컬 플레이어 없음, 화면 없음). 아직 스텁.
var is_dedicated_server := false
## 로비 명단: peer id -> {"class": 직업 id, "name": 표시 이름}
var roster := {}
## 로비 설정 (방장이 정함): difficulty, start_stage (시작 스테이지), max_stage (방장 저장으로 고를 수 있는 끝), best (방장이 깬 스테이지)
var lobby := {"difficulty": 1, "start_stage": 1, "max_stage": 1}
## 판 설정 (start_game 으로 모두에게 전달): seed, roster, difficulty, fast, start_stage
var session := {}
## 지금 게임 씬 (Game 이 _ready 에서 등록한다)
var game: Node = null
## 메뉴로 돌아갔을 때 보여 줄 말 (방장이 나감 등)
var last_message := ""
## 명령줄 --host/--join 은 처음 한 번만 쓴다 (메뉴로 돌아왔을 때 다시 접속하지 않게)
var cli_consumed := false
## 테스트: 받은 화면 묶음을 이 비율로 버린다 (--drop=0.05). 유실 복구 시험용
var drop_rate := 0.0

var _peer: WebSocketMultiplayerPeer
const BUFFER := 4 * 1024 * 1024


func _ready() -> void:
	# 한글 글꼴을 게임에 넣어 둔다 (웹·휴대폰에는 시스템 한글 글꼴이 없을 수 있다). 나눔고딕, OFL
	ThemeDB.fallback_font = load("res://assets/fonts/NanumGothic-Bold.ttf")
	var args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	is_dedicated_server = args.has("--server")
	for a in args:
		if a.begins_with("--drop="):
			drop_rate = float(a.get_slice("=", 1))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	if is_dedicated_server:
		print("[Net] dedicated server mode requested (stub)")


func host(port: int = DEFAULT_PORT) -> Error:
	leave()
	_peer = _new_peer()
	var err := _peer.create_server(port)
	if err != OK:
		_peer = null
		return err
	multiplayer.multiplayer_peer = _peer
	Discovery.start_host()
	roster = {1: {"class": "mage", "name": "P1"}}
	lobby = {"difficulty": Game.difficulty, "start_stage": Save.start_stage(), "max_stage": Save.max_start_stage(), "best": Save.best_stage()}
	hosted.emit()
	roster_changed.emit()
	print("[Net] hosting port=%d" % port)
	return OK


func join(address: String, port: int = DEFAULT_PORT) -> Error:
	leave()
	_peer = _new_peer()
	var err := _peer.create_client("ws://%s:%d" % [address, port])
	if err != OK:
		_peer = null
		return err
	multiplayer.multiplayer_peer = _peer
	print("[Net] joining %s:%d" % [address, port])
	return OK


func _new_peer() -> WebSocketMultiplayerPeer:
	var p := WebSocketMultiplayerPeer.new()
	# 화면 묶음(수 KB, 초당 20번)이 잠깐 밀려도 넘치지 않게 넉넉히
	p.outbound_buffer_size = BUFFER
	p.inbound_buffer_size = BUFFER
	p.max_queued_packets = 8192
	return p


## 방을 만들 수 있는가 (브라우저는 서버를 열 수 없다)
func can_host() -> bool:
	return not OS.has_feature("web")


func leave() -> void:
	Discovery.stop_host()
	roster = {}
	session = {}
	if _peer == null:
		return
	_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	session_ended.emit()


## 판정 코드는 이 값이 true 일 때만 실행한다. 오프라인(1인)일 때도 true.
func is_authority() -> bool:
	return multiplayer.is_server()


## 온라인 판인가 (방장이든 참가자든)
func is_online() -> bool:
	return _peer != null


func my_id() -> int:
	return multiplayer.get_unique_id()


# ---------------------------------------------------------------- 연결

func _on_peer_connected(id: int) -> void:
	peer_joined.emit(id)
	if not is_authority():
		return
	var why := ""
	if not session.is_empty():
		why = "이미 게임이 진행 중입니다. 판이 끝난 뒤 다시 참가하세요"
	elif roster.size() >= MAX_PLAYERS:
		why = "방이 가득 찼습니다 (최대 %d명)" % MAX_PLAYERS
	if why != "":
		print("[Net] reject peer %d: %s" % [id, why])
		rejected.rpc_id(id, why)
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			if _peer != null:
				_peer.disconnect_peer(id))
		return
	roster[id] = {"class": _pending_class.get(id, "mage"), "name": "P%d" % (_next_name())}
	if _pending_meta.has(id):
		roster[id].meta = _pending_meta[id]
	_pending_class.erase(id)
	_pending_meta.erase(id)
	_push_roster()


func _next_name() -> int:
	var n := 1
	var used := {}
	for r: Dictionary in roster.values():
		used[r.name] = true
	while used.has("P%d" % n):
		n += 1
	return n


@rpc("authority", "call_remote", "reliable")
func rejected(why: String) -> void:
	print("[Net] rejected: %s" % why)
	leave()
	_back_to_menu(why)


func _on_peer_disconnected(id: int) -> void:
	peer_left.emit(id)
	if is_authority() and roster.has(id):
		roster.erase(id)
		_push_roster()
		if game != null:
			game.on_peer_left(id)


func _on_connected() -> void:
	joined.emit()


func _on_connection_failed() -> void:
	leave()
	join_failed.emit()


func _on_server_disconnected() -> void:
	print("[Net] server disconnected")
	if _peer == null:
		return # 이미 거절 처리로 나감
	leave()
	_back_to_menu("방장과 연결이 끊겼습니다")


func _back_to_menu(msg: String) -> void:
	last_message = msg
	if game != null and is_instance_valid(game):
		var line: String = game.bank_progress()
		if line != "":
			last_message += "\n지금까지의 보상을 저장했습니다: " + line
	disconnected.emit(msg)
	game = null
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)


# ---------------------------------------------------------------- 로비

## 내 직업 고르기 (방장은 바로, 참가자는 방장에게 요청). 이 직업의 성장(스킬트리·성소)도 함께 보낸다.
func choose_class(cls: String) -> void:
	var lo: Dictionary = Save.loadout(cls)
	# 시험: 자동 플레이 참가자는 방장이 대신 움직인다 (참가자 쪽에는 적 정보가 없어 피할 수 없다)
	if "--autoplay" in OS.get_cmdline_user_args():
		lo["bot"] = true
	if is_authority():
		_set_class(1, cls, lo)
	else:
		req_class.rpc_id(1, cls, lo)


@rpc("any_peer", "call_remote", "reliable")
func req_class(cls: String, lo: Dictionary) -> void:
	if is_authority() and ClassDefs.DEFS.has(cls):
		_set_class(multiplayer.get_remote_sender_id(), cls, lo)


## 참가자의 직업 요청이 방장의 접속 처리보다 먼저 도착하면 여기 두었다가 명단에 넣을 때 쓴다
var _pending_class := {}
var _pending_meta := {}


func _set_class(id: int, cls: String, lo: Dictionary) -> void:
	if not roster.has(id):
		_pending_class[id] = cls
		_pending_meta[id] = lo
		return
	roster[id].class = cls
	roster[id].meta = lo
	_push_roster()


## 모든 사람이 직업(과 성장)을 보냈는지. 방장은 이때만 시작할 수 있다
func everyone_ready() -> bool:
	for r: Dictionary in roster.values():
		if not r.has("meta"):
			return false
	return not roster.is_empty()


func _push_roster() -> void:
	roster_changed.emit()
	if is_online():
		roster_update.rpc(roster, lobby)


## 방장: 난이도 바꾸기
func set_difficulty(i: int) -> void:
	if is_authority():
		lobby.difficulty = clampi(i, 0, Game.DIFFS.size() - 1)
		_push_roster()


## 방장: 시작 스테이지 바꾸기 (방장 저장에서 깬 스테이지 + 그다음 하나까지)
func set_start_stage(n: int) -> void:
	if not is_authority():
		return
	n = clampi(n, 1, Save.max_start_stage())
	if int(lobby.get("start_stage", 1)) == n:
		return
	lobby.start_stage = n
	lobby.max_stage = Save.max_start_stage()
	Save.set_start_stage(n)
	_push_roster()


@rpc("authority", "call_remote", "reliable")
func roster_update(r: Dictionary, l: Dictionary) -> void:
	roster = r
	lobby = l
	roster_changed.emit()


## 방장: 판 시작 (다시 하기도 이걸로)
func start_game() -> void:
	if not is_authority():
		return
	if not everyone_ready():
		print("[Net] start refused: waiting for class/meta from peers")
		return
	# 시험: 방장의 --fast=, --seed= 를 모두에게 같이 쓴다 (없으면 각자 기본: 사람 2배속, 자동 플레이 1배속)
	var fast := -1.0
	var seed := int(Time.get_unix_time_from_system() * 1000.0) ^ randi()
	var st := clampi(int(lobby.get("start_stage", 1)), 1, Save.max_start_stage())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fast="):
			fast = maxf(float(a.get_slice("=", 1)), 0.1)
		elif a.begins_with("--seed="):
			seed = int(a.get_slice("=", 1))
		elif a.begins_with("--stage="):
			st = clampi(int(a.get_slice("=", 1)), 1, Game.MAX_STAGE) # 시험: 잠금 무시
	var s := {
		"seed": seed,
		"roster": roster.duplicate(true),
		"difficulty": lobby.difficulty,
		"fast": fast,
		"start_stage": st, # 방장이 로비에서 고른 시작 스테이지 (다시 하기도 같은 스테이지)
	}
	_begin.rpc(s)


@rpc("authority", "call_local", "reliable")
func _begin(s: Dictionary) -> void:
	session = s
	game = null
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)


# ---------------------------------------------------------------- 게임 중 (참가자 → 방장)

@rpc("any_peer", "call_remote", "reliable")
func scene_ready(view: Vector2) -> void:
	if game != null:
		game.on_peer_ready(multiplayer.get_remote_sender_id(), view)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func send_input(move: Vector2, aim: Vector2) -> void:
	if game != null:
		game.on_remote_input(multiplayer.get_remote_sender_id(), move, aim)


@rpc("any_peer", "call_remote", "reliable")
func req_ult() -> void:
	if game != null:
		game.on_remote_ult(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_blink(offset: Vector2) -> void:
	if game != null:
		game.on_remote_blink(multiplayer.get_remote_sender_id(), offset.limit_length(Player.BLINK_DIST))


@rpc("any_peer", "call_remote", "reliable")
func pick_card(i: int) -> void:
	if game != null:
		game.on_remote_card(multiplayer.get_remote_sender_id(), i)


@rpc("any_peer", "call_remote", "reliable")
func req_reroll() -> void:
	if game != null:
		game.on_remote_reroll(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_banish(i: int) -> void:
	if game != null:
		game.on_remote_banish(multiplayer.get_remote_sender_id(), i)


@rpc("any_peer", "call_remote", "reliable")
func req_restart() -> void:
	if is_authority() and game != null and game.state == Game.State.OVER:
		start_game()


# ---------------------------------------------------------------- 게임 중 (방장 → 참가자)

## 화면 묶음: var_to_bytes 를 deflate 로 압축해 보낸다 (size = 압축 전 크기)
@rpc("authority", "call_remote", "unreliable_ordered")
func snapshot(data: PackedByteArray, size: int) -> void:
	if drop_rate > 0.0 and randf() < drop_rate:
		return
	if game != null:
		var s: Variant = bytes_to_var(data.decompress(size, FileAccess.COMPRESSION_DEFLATE))
		if s is Dictionary:
			game.on_snapshot(s)


## 참가자: 묶음을 놓쳤거나 모르는 스프라이트가 나오면 다음 묶음을 전부 보내 달라고 한다
@rpc("any_peer", "call_remote", "reliable")
func req_full() -> void:
	if game != null and game.sync != null:
		game.sync.request_full(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func tex_def(id: int, path: String) -> void:
	if game != null:
		game.sync.on_tex_def(id, path)


@rpc("authority", "call_remote", "reliable")
func offer_cards(opts: Array, counts: Array) -> void:
	if game != null:
		game.on_cards_offered(opts, counts)


@rpc("authority", "call_remote", "reliable")
func close_cards() -> void:
	if game != null:
		game.level_ui.close()


@rpc("authority", "call_remote", "reliable")
func game_over(title: String, body: String, color: Color) -> void:
	if game != null:
		game.on_game_over(title, body, color)


# ---------------------------------------------------------------- 정비 (스테이지 사이)

@rpc("authority", "call_remote", "reliable")
func shop_state(st: Dictionary) -> void:
	if game != null:
		game.on_shop_state(st)


@rpc("authority", "call_remote", "reliable")
func shop_close() -> void:
	if game != null:
		game.on_shop_close()


## 참가자 → 방장: 정비 버튼 (buy 번호, sell 칸, reroll, ready, loadout 스킬트리)
@rpc("any_peer", "call_remote", "reliable")
func shop_act(kind: String, arg: Variant) -> void:
	if is_authority() and game != null and kind in ["buy", "sell", "reroll", "ready", "loadout"]:
		game.on_remote_shop(multiplayer.get_remote_sender_id(), kind, arg)
