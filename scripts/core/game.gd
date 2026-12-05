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
##   --smoke           모든 직업의 모든 스킬·궁극기·적을 한 번씩 돌려 보고 종료 (오류 점검)

enum State { SELECT, RUNNING, OVER }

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
var _seed_arg := -1
## 테스트용 시간 압축: 판 시계(출현, 이벤트, 보스)가 이 배율로 빨리 가고 경험치도 같은 배율로 준다.
## 정식 밸런스로 돌아갈 때 TEST_FAST 를 1.0 으로 바꾼다.
const TEST_FAST := 2.0
var fast := -1.0
var _smoke_i := -1
var _smoke_f := 0
var class_ui: ClassSelectUi
## 화면(UI 밖)에서 마우스 왼쪽 버튼을 누르고 있는 중
var mouse_move := false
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
	if fast < 0.0:
		fast = 1.0 if _autoplay else TEST_FAST
	if Net.is_authority():
		GameRng.new_run_seed()
		if _seed_arg >= 0:
			GameRng.apply_seed(_seed_arg)
	_build()
	hud.hide() # 직업을 고르기 전에는 게임 HUD 를 숨긴다
	_add_mouse_bindings()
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
	return DIFFS[difficulty].dmg


## 적과 부딪혀 받는 피해는 시간이 갈수록 커진다 (방어·체력 패시브가 쌓여도 위협이 남게). 10분마다 +100%.
func contact_scale() -> float:
	return 1.0 + time / 600.0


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
	add_child(level_ui)
	class_ui = ClassSelectUi.new()
	class_ui.chosen.connect(start_run)
	add_child(class_ui)


func _spawn_player(peer_id: int, cls: String) -> Player:
	var p := Player.new()
	p.peer_id = peer_id
	p.class_id = cls
	p.game = self
	p.autoplay = _autoplay
	p.position = Vector2.ZERO
	_world.add_child(p)
	p.add_weapon(ClassDefs.DEFS[cls].skills[0])
	p.leveled_up.connect(func(_p: Player) -> void: fx.level_up_burst(_p.position))
	p.died.connect(_on_player_died)
	players.append(p)
	if peer_id == multiplayer.get_unique_id() or local_player == null:
		local_player = p
	camera.position = p.position
	camera.reset_smoothing()
	return p


## --start 로 중간부터 시작할 때, 그 시각에 맞춰 대충 성장시킨다 (테스트용).
func _fast_start_levels() -> void:
	var p := local_player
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
	time += delta * fast
	for p in players:
		p.tick(delta)
	if Net.is_authority():
		_director(delta)
	enemies.update(delta)
	minions.update(delta)
	projectiles.update(delta)
	pickups.update(delta)
	_follow_camera(delta)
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
	if local_player != null:
		hud.refresh(delta)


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
		if p.weapons.size() != ClassDefs.DEFS[cls].skills.size() + 4:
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
	var crowd := 1.0 + 0.4 * (n - 1)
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
		_next_ring += stage.ring_every
		var count := 12 + int(time / 60.0) * 3
		for k in count:
			_spawn_one(stage.ring_kind, _ring_pos(TAU * k / count, 0.85))
		hud.toast("박쥐 떼가 몰려옵니다!")
	# 시간 이벤트 (엘리트, 미니 엘리트, 보스)
	while _event_i < stage.events.size() and time >= stage.events[_event_i].t:
		var ev: Dictionary = stage.events[_event_i]
		_event_i += 1
		for k in ev.get("count", 1):
			_spawn_one(ev.kind, _ring_pos(GameRng.rng.randf() * TAU, ev.get("dist", 0.7)))
		if ev.has("toast"):
			hud.toast(ev.toast)
		if EnemyDefs.DEFS[ev.kind].get("boss", false):
			boss_spawned = true
		print("[game] event %s t=%.0f" % [ev.kind, time])
		fx.shake(5.0)


## 정화(사제)가 적 투사체를 지울 때 부른다. 적 투사체는 EnemyManager 가 관리한다.
func clear_enemy_shots(pos: Vector2, r: float) -> void:
	if enemies.has_method("clear_shots"):
		enemies.clear_shots(pos, r)


func _hp_mult() -> float:
	var n := alive_count()
	return (1.0 + time / 150.0) * (1.0 + 0.6 * maxi(n - 1, 0)) * DIFFS[difficulty].hp


func _spawn_one(kind: String, pos: Vector2) -> void:
	var m := _hp_mult()
	var def: Dictionary = EnemyDefs.DEFS[kind]
	if def.get("elite", false) or def.get("boss", false):
		m = (1.0 + 0.6 * maxi(alive_count() - 1, 0)) * DIFFS[difficulty].hp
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


func give_party_xp(v: int) -> void:
	# 압축하면 무기 성장(실제 시간)이 판 시계를 못 따라가므로 경험치를 조금 더 준다
	var amount := int(round(v * (fast * 1.3 if fast > 1.0 else 1.0)))
	for p in players:
		p.add_xp(amount)


func open_chest(p: Player) -> void:
	var aw_w := Upgrades.awaken_candidate(p)
	if aw_w != null:
		aw_w.awakened = true
		var a: Dictionary = Upgrades.AWAKEN[aw_w.id]
		gold += 20
		fx.level_up_burst(p.position)
		fx.ring(p.position, 90.0, Color(1.0, 0.8, 0.3), 0.6)
		fx.shake(4.0)
		hud.toast("각성! %s: %s" % [a.name, a.desc])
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
		_apply_choice(p, opts[0])
		return
	get_tree().paused = true
	level_ui.open(opts, "")
	level_ui.set_meta("opts", opts)


func _on_card_chosen(i: int) -> void:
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
	var body := "생존 시간 %s   레벨 %d   처치 %d   금화 %d\n\n클릭, 확인(Enter) 또는 R: 다시 시작" % [t, local_player.level, kills, gold]
	if win:
		hud.show_overlay("승리!", "타락한 고목 골렘을 쓰러뜨렸습니다\n" + body)
	else:
		hud.show_overlay(reason if reason != "" else "쓰러졌습니다", body, Color(1.0, 0.35, 0.5))
	print("[game] end win=%s time=%.0f level=%d kills=%d" % [win, time, local_player.level, kills])
	if _quit_at > 0.0:
		get_tree().quit()


func _unhandled_input(ev: InputEvent) -> void:
	var left_click: bool = ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed
	if state == State.OVER:
		if Time.get_ticks_msec() - _over_ms < 800:
			return
		if left_click or ev.is_action_pressed("confirm") or (ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_R):
			get_tree().paused = false
			get_tree().reload_current_scene()
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if get_tree().paused:
			mouse_move = false
			if left_click and not level_ui.is_open():
				toggle_pause()
			return
		mouse_move = ev.pressed and state == State.RUNNING
	if ev.is_action_pressed("pause"):
		toggle_pause()


func toggle_pause() -> void:
	if level_ui.is_open() or state != State.RUNNING:
		return
	var on := not get_tree().paused
	get_tree().paused = on
	mouse_move = false
	if on:
		hud.show_overlay("일시정지", "Esc 또는 클릭: 계속하기\n\n키보드  이동 WASD / 방향키   궁극기 Space   카드 1·2·3\n마우스  왼쪽 버튼을 누른 채로 이동   궁극기 오른쪽 클릭 또는 게이지 클릭   카드 클릭")
	else:
		hud.hide_overlay()


func _print_report() -> void:
	var p := local_player
	var ws: Array[String] = []
	for w in p.weapons:
		ws.append("%s%d" % [w.id, w.level])
	print("[report] t=%.0f fps=%d enemies=%d proj=%d pickups=%d lv=%d hp=%.0f/%.0f minhp=%d%% taken/min=%.0f kills=%d weapons=%s passives=%s" % [
		time, Engine.get_frames_per_second(), enemies.active.size(), projectiles.active.size(),
		pickups.active.size(), p.level, p.hp, p.max_hp, int(p.min_hp_ratio * 100.0), p.dmg_taken / maxf(time / 60.0, 0.1),
		kills, ",".join(ws), str(p.passives)])
