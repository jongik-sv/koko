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

enum State { RUNNING, OVER }

const SPAWN_RX := 360.0
const SPAWN_RY := 220.0

var stage_id := "ruins"
var stage: Dictionary
var state := State.RUNNING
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
var _spawn_acc := 0.0
var _next_ring := 0.0
var _elite_spawned := false
var _autoplay := false
var _manual_cards := false
var _god := false
var _quit_at := -1.0
var _report_t := 0.0
var _choosing: Player = null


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
	_next_ring = (floorf(time / stage.ring_every) + 1.0) * stage.ring_every
	_elite_spawned = time > stage.elite_at
	if Net.is_authority():
		GameRng.new_run_seed()
	_build()
	_spawn_player(1)
	if time > 0.0:
		_fast_start_levels()
	print("[game] start stage=%s seed=%d autoplay=%s start=%.0f" % [stage_id, GameRng.run_seed, _autoplay, time])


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


func _spawn_player(peer_id: int) -> void:
	var p := Player.new()
	p.peer_id = peer_id
	p.game = self
	p.autoplay = _autoplay
	p.position = Vector2.ZERO
	_world.add_child(p)
	p.add_weapon("arcane_bolt")
	p.leveled_up.connect(func(_p: Player) -> void: fx.level_up_burst(_p.position))
	p.died.connect(_on_player_died)
	players.append(p)
	if peer_id == multiplayer.get_unique_id() or local_player == null:
		local_player = p
	camera.position = p.position
	camera.reset_smoothing()


## --start 로 중간부터 시작할 때, 그 시각에 맞춰 대충 성장시킨다 (테스트용).
func _fast_start_levels() -> void:
	var p := local_player
	var target_level := int(time / 22.0) + 1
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
	time += delta
	for p in players:
		p.tick(delta)
	if Net.is_authority():
		_director(delta)
	enemies.update(delta)
	projectiles.update(delta)
	pickups.update(delta)
	_follow_camera(delta)
	_check_levelups()
	if time >= stage.length and state == State.RUNNING:
		_end(true)
	if _quit_at > 0.0:
		_report_t -= delta
		if _report_t <= 0.0:
			_report_t = 30.0
			_print_report()
		if time >= _quit_at:
			_print_report()
			get_tree().quit()


func _process(delta: float) -> void:
	hud.refresh(delta)


func _follow_camera(_delta: float) -> void:
	if local_player != null:
		camera.position = local_player.position
	var c := camera.get_screen_center_position()
	var ts := _floor.texture.get_size()
	_floor.position = Vector2(floorf(c.x / ts.x) * ts.x, floorf(c.y / ts.y) * ts.y) - Vector2(512, 320)


# ---------------------------------------------------------------- 출현 감독 (authority)

func _director(delta: float) -> void:
	var n := alive_count()
	if n == 0:
		return
	var crowd := 1.0 + 0.4 * (n - 1)
	var rate := (0.7 + time / 45.0 + maxf(time - 180.0, 0.0) / 60.0) * crowd
	var max_alive := int(minf(40.0 + time * 0.8, 550.0) * crowd)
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
	if not _elite_spawned and time >= stage.elite_at:
		_elite_spawned = true
		_spawn_one(stage.elite, _ring_pos(GameRng.rng.randf() * TAU, 0.7))
		hud.toast("암흑 기사 대장이 나타났습니다!")
		print("[game] elite spawned t=%.0f" % time)
		fx.shake(5.0)


func _hp_mult() -> float:
	var n := alive_count()
	return (1.0 + time / 150.0) * (1.0 + 0.6 * maxi(n - 1, 0))


func _spawn_one(kind: String, pos: Vector2) -> void:
	var m := _hp_mult()
	if EnemyDefs.DEFS[kind].get("elite", false):
		m = 1.0 + 0.6 * maxi(alive_count() - 1, 0)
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

func _on_enemy_killed(pos: Vector2, _kind: String, xp: int, elite: bool) -> void:
	kills += 1
	for p in players:
		p.on_kill()
	if elite:
		pickups.drop("chest", pos)
		for k in 8:
			pickups.drop("xp", pos + Vector2.RIGHT.rotated(TAU * k / 8.0) * 18.0, 25)
		hud.toast("암흑 기사 대장 처치! 보물 상자를 여세요")
		print("[game] elite killed t=%.0f" % time)
		fx.shake(6.0)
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
	for p in players:
		p.add_xp(v)


func open_chest(p: Player) -> void:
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


func _end(win: bool) -> void:
	state = State.OVER
	var t := "%02d:%02d" % [int(time) / 60, int(time) % 60]
	var body := "생존 시간 %s   레벨 %d   처치 %d   금화 %d\n\n확인(Enter) 또는 R: 다시 시작" % [t, local_player.level, kills, gold]
	if win:
		hud.show_overlay("살아남았습니다!", "M1 임시 승리 조건 (최종 보스는 M2)\n" + body)
	else:
		hud.show_overlay("쓰러졌습니다", body, Color(1.0, 0.35, 0.5))
	print("[game] end win=%s time=%.0f level=%d kills=%d" % [win, time, local_player.level, kills])
	if _quit_at > 0.0:
		get_tree().quit()


func _unhandled_input(ev: InputEvent) -> void:
	if state == State.OVER:
		if ev.is_action_pressed("confirm") or (ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_R):
			get_tree().paused = false
			get_tree().reload_current_scene()
		return
	if ev.is_action_pressed("pause") and not level_ui.is_open():
		var on := not get_tree().paused
		get_tree().paused = on
		if on:
			hud.show_overlay("일시정지", "Esc: 계속하기\n\n이동 WASD / 방향키   궁극기 Space   카드 선택 1·2·3")
		else:
			hud.hide_overlay()


func _print_report() -> void:
	var p := local_player
	var ws: Array[String] = []
	for w in p.weapons:
		ws.append("%s%d" % [w.id, w.level])
	print("[report] t=%.0f fps=%d enemies=%d proj=%d pickups=%d lv=%d hp=%.0f/%.0f kills=%d weapons=%s passives=%s" % [
		time, Engine.get_frames_per_second(), enemies.active.size(), projectiles.active.size(),
		pickups.active.size(), p.level, p.hp, p.max_hp, kills, ",".join(ws), str(p.passives)])
