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
##
## 버전 확인: 참가자는 접속하자마자 자기 게임 버전(AppVersion)을 보내고, 방장은 같을 때만 명단에 넣는다.
## 다르면 두 버전을 알려 주고 돌려보낸다. RPC 번호(메서드 이름순)는 버전마다 달라질 수 있으므로
## 이 확인만은 RPC 가 아니라 날 바이트(SceneMultiplayer.send_bytes)로 주고받는다.
## 버전을 안 보내는 예전 판(0.5.0-dev1 이하)은 VER_WAIT 초 뒤 rejected 로 돌려보낸다.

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
const VER_HELLO := "KOKO-VER:" # 참가자 → 방장: 내 버전
const VER_NO := "KOKO-VER-NO:" # 방장 → 참가자: 버전이 달라 못 들어옴 (방장 버전)
const VER_WAIT := 5.0 # 이 안에 버전을 안 보내면 예전 판으로 본다
var _verified := {} # 방장: 버전이 맞은 참가자 id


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
	(multiplayer as SceneMultiplayer).peer_packet.connect(_on_packet)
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
	lobby = {"difficulty": Game.difficulty, "start_stage": Save.start_stage(), "max_stage": Save.max_start_stage(), "best": Save.best_stage(), "stars": Save.all_stars()}
	_clamp_diff()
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
	to_lobby = false
	Discovery.stop_host()
	roster = {}
	session = {}
	_verified = {}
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
	if _reject_if_closed(id):
		return
	if _verified.has(id):
		_admit(id)
		return
	# 버전을 기다린다. 안 오면 버전 확인이 없던 예전 판
	get_tree().create_timer(VER_WAIT).timeout.connect(func() -> void:
		if _peer != null and is_authority() and not _verified.has(id) and id in multiplayer.get_peers():
			_reject(id, Loc.f("방장 버전 %s 과 다른 예전 버전입니다. 같은 버전이어야 해요. 릴리스 페이지에서 새 버전을 받아 주세요", AppVersion.current())))


## 판이 진행 중이거나 방이 가득 차면 돌려보낸다
func _reject_if_closed(id: int) -> bool:
	var why := ""
	if not session.is_empty():
		why = Loc.t("이미 게임이 진행 중입니다. 판이 끝난 뒤 다시 참가하세요")
	elif roster.size() >= MAX_PLAYERS:
		why = Loc.f("방이 가득 찼습니다 (최대 %d명)", MAX_PLAYERS)
	if why == "":
		return false
	_reject(id, why)
	return true


func _reject(id: int, why: String) -> void:
	print("[Net] reject peer %d: %s" % [id, why])
	rejected.rpc_id(id, why)
	_kick_later(id)


func _kick_later(id: int) -> void:
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		if _peer != null:
			_peer.disconnect_peer(id))


## 버전이 맞은 참가자를 명단에 넣는다
func _admit(id: int) -> void:
	if roster.has(id) or _reject_if_closed(id):
		return
	roster[id] = {"class": _pending_class.get(id, "mage"), "name": "P%d" % (_next_name())}
	if _pending_meta.has(id):
		roster[id].meta = _pending_meta[id]
		var nm := Save.clean_name(str(Dictionary(_pending_meta[id]).get("name", "")))
		if nm != "":
			roster[id].name = nm # 캐릭터 이름 (2026-12-12)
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
	_verified.erase(id)
	if is_authority() and roster.has(id):
		roster.erase(id)
		_push_roster()
		if game != null:
			game.on_peer_left(id)


func _on_connected() -> void:
	# 내 버전을 방장에게 (시험: --test-no-hello 면 안 보내서 예전 판인 척)
	if not "--test-no-hello" in OS.get_cmdline_user_args():
		_send_raw(1, VER_HELLO + AppVersion.current())
	joined.emit()


func _send_raw(id: int, text: String) -> void:
	(multiplayer as SceneMultiplayer).send_bytes(text.to_utf8_buffer(), id, MultiplayerPeer.TRANSFER_MODE_RELIABLE)


## 날 바이트: 버전 확인만 쓴다
func _on_packet(id: int, packet: PackedByteArray) -> void:
	var s := packet.get_string_from_utf8()
	if s.begins_with(VER_HELLO) and is_authority() and _peer != null:
		var theirs := s.substr(VER_HELLO.length())
		var mine := AppVersion.current()
		if theirs != mine:
			print("[Net] reject peer %d: version %s (host %s)" % [id, theirs, mine])
			_send_raw(id, VER_NO + mine)
			_kick_later(id)
			return
		_verified[id] = true
		if id in multiplayer.get_peers():
			_admit(id)
	elif s.begins_with(VER_NO) and not is_authority() and _peer != null:
		var host_v := s.substr(VER_NO.length())
		var mine := AppVersion.current()
		var msg := Loc.f("방장 버전 %s / 내 버전 %s — 같은 버전이어야 해요. ", [host_v, mine])
		if AppVersion.compare(mine, host_v) < 0:
			msg += Loc.t("첫 화면에서 업데이트하세요")
		else:
			msg += Loc.t("방장이 첫 화면에서 업데이트해야 해요")
		print("[Net] rejected: %s" % msg)
		leave()
		_back_to_menu(msg)


func _on_connection_failed() -> void:
	leave()
	join_failed.emit()


func _on_server_disconnected() -> void:
	print("[Net] server disconnected")
	if _peer == null:
		return # 이미 거절 처리로 나감
	leave()
	_back_to_menu(Loc.t("방장과 연결이 끊겼습니다"))


func _back_to_menu(msg: String) -> void:
	last_message = msg
	if game != null and is_instance_valid(game):
		var line: String = game.bank_progress()
		if line != "":
			last_message += Loc.t("\n지금까지의 보상을 저장했습니다: ") + line
	disconnected.emit(msg)
	game = null
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)


# ---------------------------------------------------------------- 로비

## 내 직업 고르기 (방장은 바로, 참가자는 방장에게 요청). 이 직업의 성장(스킬트리·성소)도 함께 보낸다.
func choose_class(cls: String) -> void:
	Save.set_class(cls) # 직업별 가방 (2026-12-12): 메뉴 가방·상점은 고른 직업 것을 보인다
	var lo: Dictionary = Save.loadout(cls)
	lo["hero"] = Save.hero(cls) # 키운 캐릭터 (2026-12-10). 방장이 이걸로 내 캐릭터를 만든다
	lo["name"] = Save.char_name(cls) # 캐릭터 이름 (2026-12-12): 명단·파티창에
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
	var nm := Save.clean_name(str(lo.get("name", "")))
	if nm != "":
		roster[id].name = nm
	if id == 1 and is_authority():
		_clamp_diff() # 방장 직업이 바뀌면 레벨 제한도 그 캐릭터 기준으로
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
		# 버전 확인을 마친(명단에 든) 참가자에게만 보낸다
		for id: int in roster.keys():
			if id != 1:
				roster_update.rpc_id(id, roster, lobby)


## 방장: 난이도 바꾸기 (방장 저장의 시작 스테이지 별로 잠금: 쉬움·보통으로 깨면 어려움, 어려움으로 깨면 매우 어려움)
func set_difficulty(i: int) -> void:
	if is_authority():
		lobby.difficulty = clampi(i, 0, _host_max_diff(int(lobby.get("start_stage", 1))))
		_push_roster()


## 방장: 시작 스테이지가 바뀌면 그 스테이지에서 열린 난이도까지 낮춘다
## 방장 캐릭터 레벨 (등급별 레벨 제한은 방장 기준. 참가자는 낮아도 따라갈 수 있다)
func _host_lv() -> int:
	return Save.hero_level(String(roster.get(1, {}).get("class", Save.data.get("last_class", "mage"))))


func _host_max_diff(st: int) -> int:
	return Save.max_diff_lv(Save.all_stars(), st, _host_lv())


func _clamp_diff() -> void:
	lobby.stars = Save.all_stars()
	lobby.host_lv = _host_lv()
	lobby.difficulty = clampi(int(lobby.get("difficulty", 1)), 0, _host_max_diff(int(lobby.get("start_stage", 1))))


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
	_clamp_diff()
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
	var diff := clampi(int(lobby.get("difficulty", 1)), 0, _host_max_diff(st))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fast="):
			fast = maxf(float(a.get_slice("=", 1)), 0.1)
		elif a.begins_with("--seed="):
			seed = int(a.get_slice("=", 1))
		elif a.begins_with("--stage="):
			st = clampi(int(a.get_slice("=", 1)), 1, Game.MAX_STAGE) # 시험: 잠금 무시
		elif a.begins_with("--diff="):
			diff = clampi(int(a.get_slice("=", 1)), 0, Game.DIFFS.size() - 1) # 시험: 별 잠금 무시
	var s := {
		"seed": seed,
		"roster": roster.duplicate(true),
		"difficulty": diff,
		"fast": fast,
		"start_stage": st, # 방장이 로비에서 고른 시작 스테이지 (다시 하기도 같은 스테이지)
	}
	for id: int in roster.keys():
		if id != 1:
			_begin.rpc_id(id, s)
	_begin(s)


## 판이 끝난 뒤 방(로비)으로 (2026-12-07, 사용자: "끝나고 나면 친구방에 계속 들어가 있어야지").
## 연결은 그대로 두고 첫 화면의 로비를 다시 연다. 방장이 부르면 모두 함께 로비로, 참가자는 혼자 먼저 가서 기다릴 수 있다.
var to_lobby := false # 메뉴 화면이 켜질 때 로비를 바로 열라는 표시


func back_to_lobby() -> void:
	if not is_online():
		return
	if is_authority():
		session = {} # 판이 끝났으니 새 친구도 들어올 수 있다
		lobby.max_stage = Save.max_start_stage()
		lobby.best = Save.best_stage()
		lobby.start_stage = clampi(int(lobby.get("start_stage", 1)), 1, int(lobby.max_stage))
		_clamp_diff()
		for id: int in roster.keys():
			if id != 1:
				_go_lobby.rpc_id(id)
		_push_roster()
	_enter_lobby()


@rpc("authority", "call_remote", "reliable")
func _go_lobby() -> void:
	if game != null and is_instance_valid(game):
		var line: String = game.bank_progress()
		if line != "":
			last_message = Loc.t("지금까지의 보상을 저장했습니다: ") + line
	_enter_lobby()


func _enter_lobby() -> void:
	to_lobby = true
	game = null
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)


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
func req_potion() -> void:
	if game != null:
		game.on_remote_potion(multiplayer.get_remote_sender_id())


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


## 스킬 트리 (2026-12-10): 참가자가 열기·찍기를 요청하면 방장이 검사해 적용하고 새 트리를 보낸다. id "" = 자동 배분 (봇)
@rpc("any_peer", "call_remote", "reliable")
func req_tree() -> void:
	if game != null:
		game.on_remote_tree(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_spend(id: String) -> void:
	if game != null:
		game.on_remote_spend(multiplayer.get_remote_sender_id(), id)


@rpc("authority", "call_remote", "reliable")
func tree_state(nodes: Array, sp: int) -> void:
	if game != null:
		game.on_tree_state(nodes, sp)


@rpc("any_peer", "call_remote", "reliable")
func req_unspend(id: String) -> void:
	if game != null:
		game.on_remote_unspend(multiplayer.get_remote_sender_id(), id)


@rpc("authority", "call_remote", "reliable")
func tree_msg(msg: String) -> void:
	if game != null:
		game.on_tree_msg(msg)




@rpc("authority", "call_remote", "reliable")
func game_over(title: String, body: String, color: Color) -> void:
	if game != null:
		game.on_game_over(title, body, color)


# ---------------------------------------------------------------- 정비 (스테이지 사이)

## 방장 → 참가자: 판이 끝날 때 참가자의 캐릭터 (정비 때는 shop_state 에 실어 보낸다)
@rpc("authority", "call_remote", "reliable")
func hero_sync(h: Dictionary) -> void:
	if game != null:
		game.on_hero_sync(h)


@rpc("authority", "call_remote", "reliable")
func shop_state(st: Dictionary) -> void:
	if game != null:
		game.on_shop_state(st)


## 내 스킬 화면: 참가자가 묻고 방장이 계산해 답한다 (무기 수치는 방장만 정확히 안다)
@rpc("any_peer", "call_remote", "reliable")
func req_skills() -> void:
	if game != null and is_authority():
		var p: Player = game.player_by_peer(multiplayer.get_remote_sender_id())
		if p != null:
			skills_sheet.rpc_id(multiplayer.get_remote_sender_id(), Upgrades.skill_sheet(p))


@rpc("authority", "call_remote", "reliable")
func skills_sheet(rows: Array) -> void:
	if game != null:
		game.hud.show_skills_rows(rows)


## 보스 전리품 (방장이 정해 각자에게)
@rpc("authority", "call_remote", "reliable")
func boss_loot(item: Dictionary) -> void:
	if game != null:
		game.on_boss_loot(item)


@rpc("authority", "call_remote", "reliable")
func shop_close() -> void:
	if game != null:
		game.on_shop_close()


## 참가자 → 방장: 정비 버튼 (buy 번호, sell 칸, reroll, ready, loadout 스킬트리, potion, wear·unwear 가방 장비)
@rpc("any_peer", "call_remote", "reliable")
func shop_act(kind: String, arg: Variant) -> void:
	if is_authority() and game != null and kind in ["buy", "sell", "reroll", "ready", "loadout", "potion", "wear", "unwear"]:
		game.on_remote_shop(multiplayer.get_remote_sender_id(), kind, arg)
