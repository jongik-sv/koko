class_name Game
extends Node2D
## 한 판(런)을 관리한다: 출현 감독, 경험치와 레벨업, 드롭, 엘리트, 승패.
## 판정은 authority 에서만 돈다 (1인 플레이는 항상 authority). 플레이어는 "players" 그룹.
##
## 테스트용 실행 인자 (godot ... -- <인자>):
##   --autoplay        자동 조작, 레벨업 카드 자동 선택
##   --start=초        그 시각부터 시작 (예: --start=590 이면 바로 엘리트 직전)
##   --quit-at=초      그 시각에 요약을 출력하고 종료
##   --god             플레이어가 죽지 않음
##   --manual-cards    자동 조작이어도 레벨업 카드는 직접 고름 (화면 확인용)
##   --class=이름      직업 선택 화면을 건너뜀 (knight, mage, hunter, bell, priest)
##   --diff=0|1|2      난이도 (쉬움, 보통, 어려움). 기본 보통
##   --seed=수        판 시드 고정 (밸런스 측정 재현용)
##   --fast=배율      판 시간 압축 배율. 사람이 플레이할 때 기본 2 (20분 판이 10분), 자동 플레이는 기본 1
##   --give=a,b        시작할 때 무기 a, b 를 준다 (시험용)
##   --smoke           모든 직업의 모든 스킬·궁극기·적을 한 번씩 돌려 보고 종료 (오류 점검)

enum State { SELECT, RUNNING, OVER }

const GD_COLOR := Color(1.0, 0.79, 0.29)
const CY_COLOR := Color(0.25, 0.89, 1.0)
const MENU_COLOR := Color(0.75, 0.72, 0.85)

## 다시 시작해도 마지막으로 고른 직업을 기억한다.
static var last_class := "mage"
## 난이도: 고르면 다시 시작해도 유지된다
static var difficulty := 1
## 테스트용 시작 시점 (직업 선택 화면에서 고름). 그 시각까지 레벨을 미리 올려 준다.
static var start_choice := 0
const STARTS := [
	{"name": "처음부터", "t": 0.0},
	{"name": "엘리트 직전", "t": 585.0},
	{"name": "보스 직전", "t": 1185.0},
]
const DIFFS := [
	{"name": "쉬움", "dmg": 0.7, "hp": 0.85, "rate": 0.85, "color": Color(0.49, 1.0, 0.77)},
	{"name": "보통", "dmg": 1.0, "hp": 1.0, "rate": 1.0, "color": Color(1.0, 0.79, 0.29)},
	{"name": "어려움", "dmg": 1.45, "hp": 1.3, "rate": 1.25, "color": Color(1.0, 0.35, 0.5)},
]

const SPAWN_RX := 360.0
const SPAWN_RY := 220.0

var stage_id := "ruins"
var stage: Dictionary
var state := State.SELECT
var time := 0.0
var kills := 0
var gold := 0
var players: Array[Player] = []
var local_player: Player
var enemies: EnemyManager
var projectiles: ProjectileManager
var pickups: PickupManager
var fx: Fx
var hud: Hud
var level_ui: LevelUpUi
var camera: Camera2D

var _floor: Sprite2D
var _world: Node2D
var props: Props
var minions: MinionManager
var _spawn_acc := 0.0
var _next_ring := 0.0
var _event_i := 0 # stage.events 에서 다음에 실행할 순번
var boss_spawned := false
var _autoplay := false
var _manual_cards := false
var _god := false
var _quit_at := -1.0
var _report_t := 0.0
var _choosing: Player = null
var _class_arg := ""
var _smoke := false
## 시험용: --give=무기,무기 로 시작할 때 무기를 준다 (빠른 시작 레벨업 전에)
var _give: PackedStringArray = []
var _seed_arg := -1
## 테스트용 시간 압축: 판 시계(출현, 이벤트, 보스)가 이 배율로 빨리 가고 경험치도 같은 배율로 준다.
## 정식 밸런스로 돌아갈 때 TEST_FAST 를 1.0 으로 바꾼다.
const TEST_FAST := 2.0
var fast := -1.0
var _smoke_i := -1
var _smoke_f := 0
var class_ui: ClassSelectUi
# 온라인 협동
var sync: NetSync = null # 방장: 보내는 쪽, 참가자: 받아서 그리는 쪽. 혼자 할 때는 null
var ready_peers := {} # 방장: 게임 씬 준비를 마친 peer
var boss_hud: Array = [] # 참가자: 방장이 보낸 보스 체력 [이름, 비율]
var _online := false
## 휴대폰 터치 조작 (터치 화면이면 자동, 맥에서 시험할 때는 --touch)
var touch_mode := false
var touch_move := Vector2.ZERO
var _end_at := -1.0 # 테스트: 이 시각에 판을 끝내고 (온라인 방장이면) 2초 뒤 다시 시작
static var _test_restarts := 0
var _down_at := -1.0 # 테스트: 이 시각에 방장 캐릭터를 쓰러뜨린다
## 화면(UI 밖)에서 마우스 왼쪽 버튼을 누르고 있는 중
var mouse_move := false
## 마우스를 한 번이라도 움직였으면 마우스 조준을 켠다 (휴대폰·자동 플레이에서는 꺼짐)
var mouse_seen := false
var _rewarded := false # 판 보상은 한 번만
var _meta_test := 0 # 시험(--meta=max): 첫 레벨업에서 다시 뽑기 → 지우기 → 고르기 순서로 한 번 돌려 본다
var _over_ms := 0 # 끝난 시각. 이동하던 클릭이 곧바로 재시작으로 이어지지 않게 잠깐 막는다


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	stage = StageDefs.STAGES[stage_id]
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "--autoplay":
			_autoplay = true
		elif a == "--manual-cards":
			_manual_cards = true
		elif a == "--touch":
			touch_mode = true
		elif a.begins_with("--end-at="):
			_end_at = float(a.get_slice("=", 1))
		elif a.begins_with("--down-at="):
			_down_at = float(a.get_slice("=", 1))
		elif a == "--god":
			_god = true
		elif a.begins_with("--start="):
			time = float(a.get_slice("=", 1))
		elif a.begins_with("--quit-at="):
			_quit_at = float(a.get_slice("=", 1))
		elif a.begins_with("--class="):
			_class_arg = a.get_slice("=", 1)
		elif a.begins_with("--diff="):
			difficulty = clampi(int(a.get_slice("=", 1)), 0, DIFFS.size() - 1)
		elif a.begins_with("--fast="):
			fast = maxf(float(a.get_slice("=", 1)), 0.1)
		elif a.begins_with("--seed="):
			_seed_arg = int(a.get_slice("=", 1))
		elif a == "--smoke":
			_smoke = true
		elif a.begins_with("--give="):
			_give = a.get_slice("=", 1).split(",", false)
	Net.game = self
	_online = Net.is_online() and not Net.session.is_empty()
	if _online:
		# 방장이 정한 판 설정을 모두 똑같이 쓴다 (시드가 같아야 맵 장식 배치도 같다)
		var ss: Dictionary = Net.session
		GameRng.apply_seed(ss.seed)
		difficulty = ss.difficulty
		start_choice = ss.start_choice
		fast = ss.fast
	if fast < 0.0:
		fast = 1.0 if _autoplay else TEST_FAST
	if Net.is_authority() and not _online:
		GameRng.new_run_seed()
		if _seed_arg >= 0:
			GameRng.apply_seed(_seed_arg)
	_build()
	touch_mode = touch_mode or DisplayServer.is_touchscreen_available()
	hud.set_touch_mode(touch_mode)
	hud.hide() # 직업을 고르기 전에는 게임 HUD 를 숨긴다
	_add_mouse_bindings()
	if _online:
		_start_online()
		return
	if _smoke:
		state = State.RUNNING
		_god = true
		return
	if _class_arg != "":
		start_run(_class_arg)
	elif _autoplay:
		start_run(last_class)
	else:
		class_ui.open(last_class)


## 마우스 오른쪽 버튼 = 궁극기, 점멸 = F / Shift / 패드 B (입력 맵에 한 번만 추가)
func _add_mouse_bindings() -> void:
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_RIGHT
	mb.pressed = true
	if not InputMap.action_has_event("ult", mb):
		InputMap.action_add_event("ult", mb)
	if not InputMap.has_action("blink"):
		InputMap.add_action("blink")
		for key in [KEY_F, KEY_SHIFT]:
			var k := InputEventKey.new()
			k.physical_keycode = key
			InputMap.action_add_event("blink", k)
		var jb := InputEventJoypadButton.new()
		jb.button_index = JOY_BUTTON_B
		InputMap.action_add_event("blink", jb)
	hud.pause_pressed.connect(toggle_pause)
	hud.ult_pressed.connect(func() -> void:
		if local_player != null:
			local_player.ult_request = true)
	hud.blink_pressed.connect(func() -> void:
		if local_player != null:
			local_player.blink_request = true)


## 난이도별 받는 피해 배율
func difficulty_dmg() -> float:
	return DIFFS[difficulty].dmg * party_dmg()


## 협동 보정 (2026-12-06 측정: 같은 배율이면 2~4인은 1인당 받는 피해가 혼자의 절반 이하, 레벨도 더 높았다)
##   적 수   ×(1 + 0.25·(N-1))   전송량 때문에 수는 조금만 늘리고
##   적 체력 ×N·1.1 (2인 이상)  대신 더 단단하게 (엘리트·보스는 ×N 그대로)
##   적 피해 ×1.15, 3번째 사람부터 1명마다 +0.05
##   경험치  ÷1.2,  3번째 사람부터 1명마다 +0.05 (모두가 다 받으므로)
## 인원마다 똑같이 곱하면 4인이 6분에 전멸해서(측정), 3번째 사람부터는 조금씩만 더한다.
func party_crowd() -> float:
	return 1.0 + 0.25 * (party_size() - 1)


func _party_step(first: float, more: float) -> float:
	var n := party_size()
	if n <= 1:
		return 1.0
	return 1.0 + first + more * (n - 2)


func party_dmg() -> float:
	return _party_step(0.15, 0.05)


func party_tough() -> float:
	return party_size() * _party_step(0.1, 0.0)


func party_xp() -> float:
	return _party_step(0.2, 0.05)


## 적과 부딪혀 받는 피해는 시간이 갈수록 커진다 (방어·체력 패시브가 쌓여도 위협이 남게). 10분마다 +100%.
func contact_scale() -> float:
	return 1.0 + time / 600.0


## 온라인: 명단의 모든 플레이어를 만든다. 방장은 판정용, 참가자는 그리기용(꼭두각시).
func _start_online() -> void:
	sync = NetSync.new()
	sync.game = self
	_world.add_child(sync)
	var ids: Array = Net.session.roster.keys()
	ids.sort()
	if time <= 0.0:
		time = STARTS[start_choice].t
	_next_ring = (floorf(time / stage.ring_every) + 1.0) * stage.ring_every
	while _event_i < stage.events.size() and stage.events[_event_i].t < time:
		_event_i += 1
	for i in ids.size():
		var id: int = ids[i]
		var p := _spawn_player(id, Net.session.roster[id].class)
		p.position = Vector2.RIGHT.rotated(TAU * i / ids.size()) * 30.0 if ids.size() > 1 else Vector2.ZERO
		p.display_name = "%s (%s)" % [Net.session.roster[id].name, p.cdef.name]
	camera.position = local_player.position
	camera.reset_smoothing()
	hud.show()
	if Net.is_authority():
		sync.sources = [enemies, projectiles, pickups, minions]
		fx.sync = sync
		ready_peers[1] = true
		if time > 0.0:
			for p in players:
				_fast_start_levels_for(p)
		_check_all_ready()
	else:
		state = State.RUNNING
		Net.scene_ready.rpc_id(1, get_viewport().get_visible_rect().size)
	print("[game] online start peers=%d me=%d class=%s seed=%d" % [ids.size(), Net.my_id(), local_player.class_id, GameRng.run_seed])


func is_client() -> bool:
	return _online and not Net.is_authority()


func player_by_peer(id: int) -> Player:
	for p in players:
		if p.peer_id == id:
			return p
	return null


func _check_all_ready() -> void:
	var connected := multiplayer.get_peers()
	for id in Net.session.roster:
		if (id == 1 or connected.has(id)) and not ready_peers.has(id):
			return
	if state == State.SELECT:
		state = State.RUNNING
		print("[game] all peers ready (%d), running" % ready_peers.size())


func on_peer_ready(id: int, view: Vector2) -> void:
	ready_peers[id] = true
	sync.set_view(id, view)
	_check_all_ready()


func on_peer_left(id: int) -> void:
	# 나간 참가자의 캐릭터는 1분 동안 자동 조작으로 남았다가 사라진다
	var p := player_by_peer(id)
	if p != null:
		p.autoplay = true
		p.set_meta("leave_t", 60.0)
		hud.toast("%s 님이 나갔습니다" % p.display_name)
	ready_peers.erase(id)
	print("[game] peer %d left, bot for 60s" % id)
	_check_all_ready()


func on_remote_input(id: int, move: Vector2, aim: Vector2) -> void:
	var p := player_by_peer(id)
	if p != null and not p.autoplay:
		p.remote_move = move.limit_length(1.0)
		p.remote_aim = aim.normalized() if aim.length() > 0.5 else Vector2.ZERO


func on_remote_ult(id: int) -> void:
	var p := player_by_peer(id)
	if p != null:
		p.ult_request = true


func on_remote_blink(id: int, offset: Vector2) -> void:
	var p := player_by_peer(id)
	if p != null:
		p.blink_request = true
		p.blink_offset = offset


func on_remote_card(id: int, i: int) -> void:
	var p := player_by_peer(id)
	if p != null:
		print("[game] peer %d picked card %d (lv %d)" % [id, i, p.level])
		_pick_card(p, i)


## 참가자: 방장이 보낸 화면 상태
func on_snapshot(s: Dictionary) -> void:
	time = s.t
	fast = s.f
	kills = s.k
	gold = s.g
	boss_hud = s.b
	sync.apply(s)


func on_cards_offered(opts: Array, counts: Array) -> void:
	if local_player != null and local_player.autoplay:
		# 시험: 처음 받은 카드에서 다시 뽑기, 그다음 지우기를 방장에게 요청해 본다
		if Save.test_meta.begins_with("max") and _meta_test < 2 and int(counts[_meta_test]) > 0:
			if _meta_test == 0:
				Net.req_reroll.rpc_id(1)
			else:
				Net.req_banish.rpc_id(1, 0)
			_meta_test += 1
			return
		Net.pick_card.rpc_id(1, 0)
		return
	level_ui.open(opts, "", int(counts[0]), int(counts[1]))


func on_game_over(title: String, body: String, color: Color) -> void:
	state = State.OVER
	_over_ms = Time.get_ticks_msec()
	level_ui.close()
	body = body.replace("{lv}", str(local_player.level))
	Music.play("")
	var rw := _grant_rewards(title == "승리!")
	if rw != "":
		body += "\n" + rw
	hud.show_overlay(title, body + "  (R: 다시 하기 요청)", color, [
		["다시 하기 요청", CY_COLOR, restart], ["메뉴로", MENU_COLOR, _to_menu]])
	print("[game] client sees game over: %s" % title)


## 협동 레벨업: 게임을 멈추지 않는다. 고르는 동안 그 플레이어만 무적, 6초가 지나면 가운데 카드.
func _coop_levelups(delta: float) -> void:
	for p in players:
		if p.choose_t > 0.0:
			p.choose_t -= delta
			if p.choose_t <= 0.0:
				p.choose_t = 0.01
				_pick_card(p, mini(1, p.choosing_opts.size() - 1), true)
			continue
		if p.pending_levels <= 0 or not p.alive:
			continue
		var opts := Upgrades.roll(p, 3, GameRng.rng)
		p.choosing_opts = opts
		p.choose_t = 6.0
		if p.autoplay:
			_pick_card(p, 0)
		elif p == local_player:
			level_ui.open(opts, "", p.rerolls, p.banishes)
		else:
			Net.offer_cards.rpc_id(p.peer_id, opts, [p.rerolls, p.banishes])


func _pick_card(p: Player, i: int, timeout := false) -> void:
	if p.choose_t <= 0.0 or p.choosing_opts.is_empty():
		return
	var opts: Array = p.choosing_opts
	_apply_choice(p, opts[clampi(i, 0, opts.size() - 1)])
	p.choosing_opts = []
	p.choose_t = 0.0
	if timeout:
		if p == local_player:
			level_ui.close()
		elif not p.autoplay:
			Net.close_cards.rpc_id(p.peer_id)


## 직업을 고르면 판을 시작한다.
func start_run(cls: String) -> void:
	last_class = cls
	if time <= 0.0 and not _autoplay:
		time = STARTS[start_choice].t
	_next_ring = (floorf(time / stage.ring_every) + 1.0) * stage.ring_every
	_event_i = 0
	while _event_i < stage.events.size() and stage.events[_event_i].t < time:
		_event_i += 1
	hud.show()
	_spawn_player(1, cls)
	for id in _give:
		if Upgrades.WEAPONS.has(id) and not local_player.weapons.any(func(w: Weapon) -> bool: return w.id == id):
			local_player.add_weapon(id)
	if time > 0.0:
		_fast_start_levels()
	state = State.RUNNING
	print("[game] start stage=%s class=%s seed=%d autoplay=%s start=%.0f fast=%.1f diff=%d" % [stage_id, cls, GameRng.run_seed, _autoplay, time, fast, difficulty])


func _build() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CANVAS
	e.glow_enabled = true
	e.glow_intensity = 1.0
	e.glow_strength = 1.0
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.0
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.environment = e
	add_child(env)

	_floor = Sprite2D.new()
	var ftex: Texture2D = null
	if ResourceLoader.exists(stage.floor_alt):
		ftex = load(stage.floor_alt)
	if ftex == null:
		ftex = load(stage.floor)
	_floor.texture = ftex
	_floor.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_floor.region_enabled = true
	_floor.region_rect = Rect2(0, 0, 1024, 640)
	_floor.self_modulate = stage.floor_tint
	_floor.z_index = -10
	_floor.centered = false
	add_child(_floor)

	pickups = PickupManager.new()
	pickups.game = self
	pickups.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(pickups)

	_world = Node2D.new()
	_world.y_sort_enabled = true
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	props = Props.new()
	props.y_sort_enabled = true
	props.setup(stage, GameRng.run_seed)
	_world.add_child(props)
	minions = MinionManager.new()
	minions.game = self
	minions.y_sort_enabled = true
	_world.add_child(minions)
	enemies = EnemyManager.new()
	enemies.game = self
	enemies.enemy_killed.connect(_on_enemy_killed)
	_world.add_child(enemies)

	projectiles = ProjectileManager.new()
	projectiles.game = self
	projectiles.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(projectiles)

	fx = Fx.new()
	fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(fx)

	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	add_child(camera)
	camera.make_current()
	fx.camera = camera

	hud = Hud.new()
	hud.game = self
	add_child(hud)
	level_ui = LevelUpUi.new()
	level_ui.chosen.connect(_on_card_chosen)
	level_ui.reroll.connect(_on_card_reroll)
	level_ui.banish.connect(_on_card_banish)
	add_child(level_ui)
	class_ui = ClassSelectUi.new()
	class_ui.chosen.connect(start_run)
	class_ui.back.connect(_to_menu)
	add_child(class_ui)


func _spawn_player(peer_id: int, cls: String) -> Player:
	var p := Player.new()
	p.peer_id = peer_id
	p.class_id = cls
	p.game = self
	# 자동 플레이(테스트)는 이 컴퓨터의 캐릭터에만. 협동에서 남의 캐릭터는 그 사람이 조작한다
	p.autoplay = _autoplay and (not _online or peer_id == Net.my_id())
	if _online and not is_client() and Net.session.get("roster", {}).get(peer_id, {}).get("meta", {}).get("bot", false):
		p.autoplay = true
	p.position = Vector2.ZERO
	_world.add_child(p)
	if not is_client(): # 참가자 쪽 무기는 쓰이지 않는다 (판정과 장식은 방장 것을 받아 그린다)
		p.add_weapon(ClassDefs.DEFS[cls].skills[0])
		# 판 밖 성장 (스킬트리·성소)
		var lo := _loadout_for(peer_id, cls)
		p.set_meta_mods(Meta.mods_for(cls, lo))
		if not lo.get("nodes", []).is_empty() or not lo.get("sanct", {}).is_empty():
			print("[meta] peer=%d class=%s nodes=%s sanct=%s" % [peer_id, cls, str(lo.get("nodes", [])), str(lo.get("sanct", {}))])
	p.leveled_up.connect(func(_p: Player) -> void: fx.level_up_burst(_p.position))
	p.died.connect(_on_player_died)
	players.append(p)
	if peer_id == multiplayer.get_unique_id() or (local_player == null and not _online):
		local_player = p
	camera.position = p.position
	camera.reset_smoothing()
	return p


## 이 플레이어가 판에 들고 온 성장. 협동은 명단(참가자가 직업과 함께 보낸 값), 혼자는 저장에서.
func _loadout_for(peer_id: int, cls: String) -> Dictionary:
	if not _online:
		return Save.loadout(cls)
	var r: Dictionary = Net.session.get("roster", {}).get(peer_id, {})
	var lo: Variant = r.get("meta", {})
	if not lo is Dictionary:
		return {}
	var nodes: Variant = lo.get("nodes", [])
	var sanct: Variant = lo.get("sanct", {})
	if not nodes is Array or not sanct is Dictionary or not Meta.valid_nodes(cls, nodes) or not Meta.valid_sanct(sanct):
		print("[meta] peer=%d sent invalid loadout, ignored" % peer_id)
		return {}
	return {"nodes": nodes, "sanct": sanct}


## --start 로 중간부터 시작할 때, 그 시각에 맞춰 대충 성장시킨다 (테스트용).
func _fast_start_levels() -> void:
	_fast_start_levels_for(local_player)


func _fast_start_levels_for(p: Player) -> void:
	var target_level := int(time / 15.0) + 1 # 실제 판 기준 약 15초에 1레벨
	while p.level < target_level:
		p.level += 1
		var opts := Upgrades.roll(p, 1, GameRng.rng)
		p.apply_upgrade(opts[0])
	p.xp_next = Player.xp_for(p.level)


func nearest_player(pos: Vector2) -> Player:
	var best: Player = null
	var bd := INF
	for p in players:
		if p.alive:
			var d := p.position.distance_squared_to(pos)
			if d < bd:
				bd = d
				best = p
	return best


## 적이 노릴 플레이어: 도발 중인 플레이어가 범위 안에 있으면 우선, 아니면 가장 가까운 플레이어.
func target_for(pos: Vector2) -> Player:
	var best: Player = null
	var bd := INF
	for p in players:
		if p.alive and p.taunt_t > 0.0:
			var d := p.position.distance_squared_to(pos)
			if d < p.taunt_r * p.taunt_r and d < bd:
				bd = d
				best = p
	if best != null:
		return best
	return nearest_player(pos)


## 파티 인원 (쓰러진 사람 포함). 적 체력·출현 수 배율에 쓴다.
## 쓰러진 사람을 빼면 부활 직후 약한 적이 몰려 있게 되므로 판에 있는 사람 모두를 센다.
func party_size() -> int:
	return maxi(players.size(), 1)


func alive_count() -> int:
	var n := 0
	for p in players:
		if p.alive:
			n += 1
	return n


# ---------------------------------------------------------------- 한 틱

func _physics_process(delta: float) -> void:
	if get_tree().paused or state != State.RUNNING:
		return
	if _smoke:
		_smoke_step(delta)
		return
	if is_client():
		if local_player != null:
			local_player.client_tick(delta)
		_follow_camera(delta)
		if _quit_at > 0.0:
			_report_t -= delta
			if _report_t <= 0.0:
				_report_t = 30.0
				_print_report()
			if time >= _quit_at:
				_print_report()
				get_tree().quit()
		return
	time += delta * fast
	if _end_at > 0.0 and time >= _end_at and _test_restarts == 0:
		_end(false, "테스트 종료")
		_test_restarts += 1
		if _online:
			get_tree().create_timer(2.0).timeout.connect(func() -> void:
				print("[game] test: host restarting")
				Net.start_game())
		return
	if _down_at > 0.0 and time >= _down_at:
		_down_at = -1.0
		local_player.invuln_t = 0.0
		local_player.shield = 0.0
		local_player.take_damage(99999.0)
		print("[game] test: host downed at t=%.0f downed=%s" % [time, local_player.downed])
	for p in players.duplicate():
		p.tick(delta)
		if p.has_meta("leave_t"):
			var lt: float = p.get_meta("leave_t") - delta
			p.set_meta("leave_t", lt)
			if lt <= 0.0:
				print("[game] removed bot of left peer %d" % p.peer_id)
				players.erase(p)
				for w in p.weapons:
					w.cleanup()
				p.queue_free()
				if alive_count() == 0:
					_end(false)
	if Net.is_authority():
		_director(delta)
	enemies.update(delta)
	minions.update(delta)
	projectiles.update(delta)
	pickups.update(delta)
	_follow_camera(delta)
	if _online:
		_coop_levelups(delta)
		sync.host_step(delta)
	else:
		_check_levelups()
	if time >= stage.fail_at and state == State.RUNNING:
		_end(false, "폐허가 무너졌습니다")
	if _quit_at > 0.0:
		_report_t -= delta
		if _report_t <= 0.0:
			_report_t = 30.0
			_print_report()
		if time >= _quit_at:
			_print_report()
			get_tree().quit()


func _process(delta: float) -> void:
	if is_client():
		sync.client_step()
	if _online and level_ui.is_open() and local_player != null:
		level_ui.set_countdown(local_player.choose_t)
	if local_player != null:
		hud.refresh(delta)
	# 배경음악: 판 중에는 일반 곡, 보스가 나오면 보스 곡 (참가자는 보스 체력바로 안다)
	if state == State.RUNNING and not _smoke:
		Music.play("boss" if boss_spawned or not boss_hud.is_empty() else "stage")


# ---------------------------------------------------------------- 점검 모드 (--smoke)

## 직업마다: 고유 스킬 4개와 공용 무기를 최대 레벨로, 패시브 최대, 궁극기 사용, 모든 적 종류 출현.
## 300프레임씩 돌린 뒤 다음 직업. 스크립트 오류는 로그의 SCRIPT ERROR 로 드러난다.
func _smoke_step(delta: float) -> void:
	if _smoke_f <= 0:
		_smoke_i += 1
		for p in players:
			p.queue_free()
		players.clear()
		projectiles.clear_all()
		minions.clear_all()
		for c in projectiles.get_children():
			c.hide()
		local_player = null
		if _smoke_i >= ClassDefs.ORDER.size():
			print("[smoke] done classes=%d enemies=%d" % [ClassDefs.ORDER.size(), EnemyDefs.DEFS.size()])
			get_tree().quit()
			return
		var cls: String = ClassDefs.ORDER[_smoke_i]
		var p := _spawn_player(1, cls)
		p.autoplay = true
		for id: String in Upgrades.WEAPONS:
			var cl: Array = Upgrades.WEAPONS[id].classes
			if cl.is_empty() or cl.has(cls):
				if not p.weapons.any(func(w: Weapon) -> bool: return w.id == id):
					p.add_weapon(id)
		var commons := Upgrades.WEAPONS.values().filter(func(d: Dictionary) -> bool: return d.classes.is_empty()).size()
		if p.weapons.size() != ClassDefs.DEFS[cls].skills.size() + commons:
			push_error("[smoke] %s weapons=%d" % [cls, p.weapons.size()])
		for w in p.weapons:
			w.level = Weapon.MAX_LEVEL
			w.awakened = Upgrades.AWAKEN.has(w.id)
		for id: String in Upgrades.PASSIVES:
			p.passives[id] = Upgrades.PASSIVES[id].get("max", Upgrades.PASSIVE_MAX)
		p.recalc()
		p.ult_charge = 100.0
		p.cast_ult()
		var kinds: Array = EnemyDefs.DEFS.keys()
		for k in kinds.size():
			for n in 3:
				enemies.spawn(kinds[k], p.position + Vector2.RIGHT.rotated(TAU * (k * 3 + n) / (kinds.size() * 3)) * 90.0, 1.0)
		_smoke_f = 300
		print("[smoke] class=%s weapons=%d" % [cls, p.weapons.size()])
	_smoke_f -= 1
	time += delta
	for p in players:
		p.tick(delta)
		p.pending_levels = 0
	if _smoke_f % 100 == 50:
		players[0].ult_charge = 100.0
		players[0].cast_ult()
	if _smoke_f % 100 == 20:
		players[0].blink_cd = 0.0
		if not players[0].blink(Vector2(60, 0)):
			push_error("[smoke] blink failed")
	enemies.update(delta)
	minions.update(delta)
	projectiles.update(delta)
	pickups.update(delta)
	_follow_camera(delta)
	if enemies.active.size() < 20:
		for k in 10:
			enemies.spawn("skeleton", players[0].position + Vector2.RIGHT.rotated(TAU * k / 10.0) * 120.0, 1.0)


func _follow_camera(_delta: float) -> void:
	if local_player != null:
		camera.position = local_player.position
	var c := camera.get_screen_center_position()
	var ts := _floor.texture.get_size()
	_floor.position = Vector2(floorf(c.x / ts.x) * ts.x, floorf(c.y / ts.y) * ts.y) - Vector2(512, 320)
	props.refresh(c)


# ---------------------------------------------------------------- 출현 감독 (authority)

func _director(delta: float) -> void:
	var n := alive_count()
	if n == 0:
		return
	# 체력이 인원수만큼 오르므로 출현 수는 조금만 늘린다 (적을 적고 강하게: 협동 전송량도 줄어든다)
	var crowd := party_crowd()
	var dr: float = DIFFS[difficulty].rate
	var rate := (0.7 + time / 45.0 + maxf(time - 180.0, 0.0) / 60.0) * crowd * dr
	var max_alive := int(minf(40.0 + time * 0.8, 550.0) * crowd * dr)
	_spawn_acc += rate * delta
	while _spawn_acc >= 1.0:
		_spawn_acc -= 1.0
		if enemies.active.size() >= max_alive:
			_spawn_acc = 0.0
			break
		_spawn_one(_pick_kind(), _ring_pos(GameRng.rng.randf() * TAU))
	if time >= _next_ring:
		var ring_t := _next_ring
		_next_ring += stage.ring_every
		var count := 12 + int(time / 60.0) * 3
		# 엘리트·보스가 나오는 분에는 포위 무리를 건너뛴다 (둘이 겹치면 느린 직업이 갇혀 쓰러짐)
		if _big_event_at(ring_t):
			count = 0
		for k in count:
			_spawn_one(stage.ring_kind, _ring_pos(TAU * k / count, 0.85))
		hud.toast("박쥐 떼가 몰려옵니다!")
	# 시간 이벤트 (엘리트, 미니 엘리트, 보스)
	while _event_i < stage.events.size() and time >= stage.events[_event_i].t:
		var ev: Dictionary = stage.events[_event_i]
		_event_i += 1
		for k in ev.get("count", 1):
			var at := _ring_pos(GameRng.rng.randf() * TAU, ev.get("dist", 0.7))
			_spawn_one(ev.kind, at)
			fx.play("cel_portal", at, 1.3, Color(1.2, 1.1, 1.4), 10.0, false, 0.0, 18.0)
		if ev.has("toast"):
			hud.toast(ev.toast)
		if EnemyDefs.DEFS[ev.kind].get("boss", false):
			boss_spawned = true
			fx.sfx(Vector2.INF, "boss")
		print("[game] event %s t=%.0f" % [ev.kind, time])
		fx.shake(5.0)


## 정화(사제)가 적 투사체를 지울 때 부른다. 적 투사체는 EnemyManager 가 관리한다.
func clear_enemy_shots(pos: Vector2, r: float) -> void:
	if enemies.has_method("clear_shots"):
		enemies.clear_shots(pos, r)


## 적 체력 배율: 시간 × 파티 인원수 × 난이도. 2명이면 2배, 4명이면 4배.
func _big_event_at(t: float) -> bool:
	for ev: Dictionary in stage.events:
		if absf(float(ev.t) - t) < 5.0 and ev.kind in ["knight_elite", "boss_treant"]:
			return true
	return false


func _hp_mult() -> float:
	return (1.0 + time / 150.0) * party_tough() * DIFFS[difficulty].hp


func _spawn_one(kind: String, pos: Vector2) -> void:
	var m := _hp_mult()
	var def: Dictionary = EnemyDefs.DEFS[kind]
	if def.get("elite", false) or def.get("boss", false):
		m = party_size() * DIFFS[difficulty].hp
	enemies.spawn(kind, pos, m)


func _pick_kind() -> String:
	var total := 0.0
	var cand: Array = []
	for s: Array in stage.spawns:
		if time >= s[0] and time < s[1]:
			cand.append(s)
			total += s[3]
	var r := GameRng.rng.randf() * total
	for s: Array in cand:
		r -= s[3]
		if r <= 0.0:
			return s[2]
	return cand[cand.size() - 1][2]


func _ring_pos(angle: float, k := 1.0) -> Vector2:
	var alive: Array[Player] = []
	for p in players:
		if p.alive:
			alive.append(p)
	var center: Vector2 = alive[GameRng.rng.randi() % alive.size()].position
	return center + Vector2(cos(angle) * SPAWN_RX * k, sin(angle) * SPAWN_RY * k)


# ---------------------------------------------------------------- 처치, 드롭

func _on_enemy_killed(pos: Vector2, kind: String, xp: int, elite: bool) -> void:
	kills += 1
	for p in players:
		p.on_kill()
	var def: Dictionary = EnemyDefs.DEFS[kind]
	if def.get("boss", false):
		print("[game] boss killed t=%.0f" % time)
		fx.shake(8.0)
		if not _smoke:
			_end(true)
		return
	if elite or def.get("chest", false):
		pickups.drop("chest", pos)
		var gems := 8 if elite else 3
		for k in gems:
			pickups.drop("xp", pos + Vector2.RIGHT.rotated(TAU * k / gems) * 18.0, 25 if elite else 10)
		hud.toast("%s 처치! 보물 상자를 여세요" % def.name)
		print("[game] %s killed t=%.0f" % [kind, time])
		fx.shake(6.0 if elite else 3.0)
		return
	if xp > 0:
		pickups.drop("xp", pos, xp)
	var r := GameRng.rng.randf()
	if r < 0.006:
		pickups.drop("potion", pos)
	elif r < 0.009:
		pickups.drop("magnet", pos)
	elif r < 0.03:
		pickups.drop("coin", pos, 1)


var _xp_frac := 0.0


func give_party_xp(v: int) -> void:
	# 압축하면 무기 성장(실제 시간)이 판 시계를 못 따라가므로 경험치를 조금 더 준다
	# 소수점은 모아 두었다가 준다 (작은 보석 값이 반올림으로 사라지거나 부풀지 않게)
	_xp_frac += v * (fast * 1.3 if fast > 1.0 else 1.0) / party_xp()
	var amount := int(_xp_frac)
	_xp_frac -= amount
	if amount <= 0:
		return
	for p in players:
		p.add_xp(amount)


func open_chest(p: Player) -> void:
	fx.play("cel_chest", p.position, 1.2, Color(1.4, 1.3, 1.1), 12.0, true, 0.0, 14.0)
	var aw_w := Upgrades.awaken_candidate(p)
	if aw_w != null:
		aw_w.awakened = true
		var a: Dictionary = Upgrades.AWAKEN[aw_w.id]
		gold += 20
		fx.level_up_burst(p.position)
		fx.play("cel_awaken", p.position, 1.4, Color(1.4, 1.3, 1.3), 10.0, true, 0.0, 22.0)
		fx.ring(p.position, 90.0, Color(1.0, 0.8, 0.3), 0.6)
		fx.shake(4.0)
		hud.toast("각성! %s: %s" % [a.name, a.desc])
		hud.awaken_show(aw_w.id)
		print("[game] awaken %s t=%.0f" % [aw_w.id, time])
		return
	var n := 1 + (1 if GameRng.rng.randf() < 0.5 else 0) + (1 if GameRng.rng.randf() < 0.2 else 0)
	var got: Array[String] = []
	for k in n:
		var opts := Upgrades.roll(p, 1, GameRng.rng)
		p.apply_upgrade(opts[0])
		got.append(opts[0].name)
	gold += 20
	fx.level_up_burst(p.position)
	hud.toast("보물 상자: " + ", ".join(got))


# ---------------------------------------------------------------- 레벨업

func _check_levelups() -> void:
	if level_ui.is_open():
		return
	var p := local_player
	if p == null or p.pending_levels <= 0 or not p.alive:
		return
	_choosing = p
	var opts := Upgrades.roll(p, 3, GameRng.rng)
	if _autoplay and not _manual_cards:
		if Save.test_meta.begins_with("max") and _meta_test == 0:
			_meta_test = 1
			level_ui.set_meta("opts", opts)
			_reroll(p)
			_banish(p, 0)
			opts = level_ui.get_meta("opts")
			level_ui.close()
			print("[meta] solo reroll/banish ok rerolls=%d banishes=%d banned=%s" % [p.rerolls, p.banishes, str(p.banned.keys())])
		_apply_choice(p, opts[0])
		return
	get_tree().paused = true
	level_ui.open(opts, "", p.rerolls, p.banishes)
	level_ui.set_meta("opts", opts)


## 레벨업 카드 다시 뽑기 (성소). 협동 참가자는 방장에게 요청한다
func _on_card_reroll() -> void:
	if is_client():
		Net.req_reroll.rpc_id(1)
		return
	_reroll(local_player if _online else _choosing)


## 카드 지우기: 그 카드는 이 판에 다시 나오지 않고, 그 자리만 새로 뽑는다
func _on_card_banish(i: int) -> void:
	if is_client():
		Net.req_banish.rpc_id(1, i)
		return
	_banish(local_player if _online else _choosing, i)


func _cur_opts(p: Player) -> Array:
	return p.choosing_opts if _online else level_ui.get_meta("opts", [])


func _show_opts(p: Player, opts: Array) -> void:
	if _online:
		p.choosing_opts = opts
		p.choose_t = 6.0
	else:
		level_ui.set_meta("opts", opts)
	if p == local_player:
		level_ui.open(opts, "", p.rerolls, p.banishes)
	elif not p.autoplay:
		Net.offer_cards.rpc_id(p.peer_id, opts, [p.rerolls, p.banishes])


func _reroll(p: Player) -> void:
	if p == null or p.rerolls <= 0 or _cur_opts(p).is_empty():
		return
	p.rerolls -= 1
	print("[meta] reroll peer=%d left=%d" % [p.peer_id, p.rerolls])
	_show_opts(p, Upgrades.roll(p, 3, GameRng.rng))


func _banish(p: Player, i: int) -> void:
	if p == null or p.banishes <= 0:
		return
	var opts: Array = _cur_opts(p).duplicate()
	if i < 0 or i >= opts.size():
		return
	var o: Dictionary = opts[i]
	if not o.kind in ["weapon", "passive"]:
		return
	p.banishes -= 1
	p.banned[o.id] = true
	var shown := {}
	for k: Dictionary in opts:
		shown[k.id] = true
	opts[i] = Upgrades.roll(p, 1, GameRng.rng, shown)[0]
	print("[meta] banish peer=%d id=%s left=%d" % [p.peer_id, o.id, p.banishes])
	_show_opts(p, opts)


func on_remote_reroll(id: int) -> void:
	var p := player_by_peer(id)
	if p != null and p.choose_t > 0.0:
		_reroll(p)


func on_remote_banish(id: int, i: int) -> void:
	var p := player_by_peer(id)
	if p != null and p.choose_t > 0.0:
		_banish(p, i)


func _on_card_chosen(i: int) -> void:
	if is_client():
		Net.pick_card.rpc_id(1, i)
		return
	if _online:
		_pick_card(local_player, i)
		return
	var opts: Array = level_ui.get_meta("opts")
	_apply_choice(_choosing, opts[i])
	get_tree().paused = false


func _apply_choice(p: Player, opt: Dictionary) -> void:
	p.apply_upgrade(opt)
	p.pending_levels -= 1


# ---------------------------------------------------------------- 승패

func _on_player_died(_p: Player) -> void:
	if _god:
		_p.alive = true
		_p.hp = _p.max_hp
		return
	if alive_count() == 0:
		_end(false)


func _end(win: bool, reason := "") -> void:
	if state == State.OVER:
		return
	_over_ms = Time.get_ticks_msec()
	mouse_move = false
	state = State.OVER
	var t := "%02d:%02d" % [int(time) / 60, int(time) % 60]
	var body := "생존 시간 %s   레벨 {lv}   처치 %d   금화 %d\n\nEnter 또는 R: 다시 시작   M: 메뉴로" % [t, kills, gold]
	var title := "승리!" if win else (reason if reason != "" else "쓰러졌습니다")
	var col := GD_COLOR if win else Color(1.0, 0.35, 0.5)
	if win:
		body = "타락한 고목 골렘을 쓰러뜨렸습니다\n" + body
	if _online:
		Net.game_over.rpc(title, body.replace("Enter 또는 R: 다시 시작", "방장이 다시 시작하면 함께 시작합니다"), col)
	Music.play("")
	var rw := _grant_rewards(win)
	hud.show_overlay(title, body.replace("{lv}", str(local_player.level)) + ("\n" + rw if rw != "" else ""), col, [
		["다시 하기", CY_COLOR, restart], ["메뉴로", MENU_COLOR, _to_menu]])
	print("[game] end win=%s time=%.0f level=%d kills=%d" % [win, time, local_player.level, kills])
	if _quit_at > 0.0:
		_print_report()
	if _quit_at > 0.0:
		get_tree().quit()


## 판 보상 (해골 금화, 직업 숙련). 방장·참가자 모두 자기 컴퓨터에서 한 번만 받는다.
func _grant_rewards(win: bool) -> String:
	if _rewarded or local_player == null or _smoke:
		return ""
	_rewarded = true
	return Save.grant(local_player.class_id, time, kills, gold, win)


## 마우스 움직임은 UI 위에서도 잡아야 해서 _input 에서 본다. 터치를 흉내 낸 마우스는 빼고.
func _input(ev: InputEvent) -> void:
	if not mouse_seen and ev is InputEventMouseMotion and ev.device != InputEvent.DEVICE_ID_EMULATION and not touch_mode:
		mouse_seen = true


func _unhandled_input(ev: InputEvent) -> void:
	var left_click: bool = ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed
	if state == State.OVER:
		if Time.get_ticks_msec() - _over_ms < 800:
			return
		if ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_M:
			_to_menu()
			return
		# 아무 곳이나 클릭하면 실수로 다시 시작되므로 클릭은 버튼으로만
		if ev.is_action_pressed("confirm") or (ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_R):
			restart()
		return
	if hud.overlay_visible() and ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_M:
		_to_menu()
		return
	# 혼자 할 때 일시정지 중 R: 처음부터 다시
	if not _online and get_tree().paused and not level_ui.is_open() and ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_R:
		restart()
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if _online and hud.overlay_visible() and left_click:
			hud.hide_overlay()
			return
		if get_tree().paused:
			mouse_move = false
			if left_click and not level_ui.is_open():
				toggle_pause()
			return
		# 터치를 흉내 낸 마우스는 이동에 쓰지 않는다 (터치는 조이스틱으로 움직인다)
		mouse_move = ev.pressed and state == State.RUNNING and ev.device != InputEvent.DEVICE_ID_EMULATION
	if ev.is_action_pressed("pause"):
		toggle_pause()


func _notification(what: int) -> void:
	# 안드로이드 뒤로 가기 = 일시정지(협동은 도움말)
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and state == State.RUNNING:
		toggle_pause()


## 다시 하기: 혼자면 바로, 협동이면 방장이 모두 함께 (참가자는 판이 끝난 뒤 요청)
func restart() -> void:
	Music.set_paused_duck(false)
	if not _online:
		get_tree().paused = false
		get_tree().reload_current_scene()
	elif Net.is_authority():
		Net.start_game()
	else:
		Net.req_restart.rpc_id(1)


func _to_menu() -> void:
	Music.stop()
	Music.set_paused_duck(false)
	Net.leave()
	Net.game = null
	get_tree().paused = false
	get_tree().change_scene_to_file(Net.MENU_SCENE)


## 일시정지·도움말 화면의 소리 켜기/끄기. 화면을 다시 열어 버튼 글자를 바꾼다.
func _toggle_sound() -> void:
	Sfx.enabled = not Sfx.enabled
	toggle_pause()
	toggle_pause()


func toggle_pause() -> void:
	if _online:
		# 온라인은 멈추지 않는다. 도움말만 켜고 끈다.
		if hud.overlay_visible():
			hud.hide_overlay()
		else:
			var btns: Array = [["닫기", CY_COLOR, hud.hide_overlay]]
			if Net.is_authority():
				btns.append(["처음부터 다시 (모두)", GD_COLOR, restart])
			btns.append(["소리 끄기" if Sfx.enabled else "소리 켜기", MENU_COLOR, _toggle_sound])
			btns.append(["메뉴로 나가기", MENU_COLOR, _to_menu])
			hud.show_overlay("도움말 (게임은 계속 진행 중)", "Esc: 닫기   M: 메뉴로 나가기\n\n키보드  이동 WASD / 방향키   궁극기 Space   점멸 F·Shift   카드 1·2·3\n마우스  왼쪽 버튼을 누른 채로 이동   궁극기 오른쪽 클릭   카드 클릭\n쓰러진 동료 곁에 3초 서 있으면 일으킵니다 (사제는 1.5초)", GD_COLOR, btns)
		return
	if level_ui.is_open() or state != State.RUNNING:
		return
	var on := not get_tree().paused
	get_tree().paused = on
	Music.set_paused_duck(on)
	mouse_move = false
	if on:
		hud.show_overlay("일시정지", "Esc: 계속하기   R: 처음부터 다시   M: 메뉴로\n\n키보드  이동 WASD / 방향키   궁극기 Space   점멸 F·Shift   카드 1·2·3\n마우스  왼쪽 버튼을 누른 채로 이동   궁극기 오른쪽 클릭   카드 클릭", GD_COLOR, [
			["계속하기", CY_COLOR, toggle_pause], ["처음부터 다시", GD_COLOR, restart],
			["소리 끄기" if Sfx.enabled else "소리 켜기", MENU_COLOR, _toggle_sound], ["메뉴로", MENU_COLOR, _to_menu]])
	else:
		hud.hide_overlay()


func _exit_tree() -> void:
	if Net.game == self:
		Net.game = null


func _print_report() -> void:
	if _online and not is_client():
		for p in players:
			print("[coop] t=%.0f peer=%d class=%s lv=%d hp=%.0f/%.0f alive=%s downed=%s weapons=%d minhp=%d%% taken/min=%.0f downs=%d" % [time, p.peer_id, p.class_id, p.level, p.hp, p.max_hp, p.alive, p.downed, p.weapons.size(), int(p.min_hp_ratio * 100.0), p.dmg_taken / maxf(time / 60.0, 0.1), p.downs])
	var p := local_player
	var ws: Array[String] = []
	for w in p.weapons:
		ws.append("%s%d" % [w.id, w.level])
	print("[report] t=%.0f fps=%d enemies=%d proj=%d pickups=%d lv=%d hp=%.0f/%.0f minhp=%d%% taken/min=%.0f kills=%d weapons=%s passives=%s" % [
		time, Engine.get_frames_per_second(), enemies.active.size(), projectiles.active.size(),
		pickups.active.size(), p.level, p.hp, p.max_hp, int(p.min_hp_ratio * 100.0), p.dmg_taken / maxf(time / 60.0, 0.1),
		kills, ",".join(ws), str(p.passives)])
	if not enemies.rx_count.is_empty():
		print("[elem] t=%.0f %s" % [time, str(enemies.rx_count)])
