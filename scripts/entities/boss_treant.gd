class_name BossTreant
extends RefCounted
## 최종 보스 "타락한 고목 골렘" 의 행동. EnemyManager 가 보스 적마다 하나 만들어 매 프레임 update 를 부른다.
## 노드를 따로 만들지 않는다: 공격은 예고 원(fx.telegraph) + 지연 판정 목록으로만 처리한다.
## 판정 순간에 플레이어를 다시 찾으므로 플레이어 참조를 들고 있지 않는다.
##
## 1페이즈 (체력 100~66%)  뿌리 가시, 내려찍기
## 2페이즈 (66~33%)        + 땅울림 줄기(내려찍기 뒤 대상 쪽으로 퍼지는 원), 부하 소환, 가시 수 증가
## 공통: 대상과 오래 떨어져 있으면 땅속으로 파고들어 대상 근처에 솟아오른다 (뿌리 이동, 예고 원 있음).
## 3페이즈 (33~0%)         광폭화: 붉게 물들고 더 빠르며 공격 간격과 예고 시간이 짧아진다

const PHASE_AT := [1.0, 0.66, 0.33] # 이 비율 이하로 떨어지면 다음 페이즈
const CD := [3.0, 2.4, 1.7] # 공격 간격 (초)
const TELE := [1.0, 0.9, 0.75] # 예고 시간 (초)
const SPEED := [1.0, 1.1, 1.45] # 이동 속도 배율
const ROOTS := [3, 4, 5] # 플레이어마다 뿌리 가시 수
const ROOT_R := 20.0
const ROOT_DMG := [22.0, 26.0, 30.0]
const SLAM_R := 66.0
const SLAM_DMG := [34.0, 40.0, 48.0]
const WAVE_DMG := 24.0
const FAR_R := 150.0 # 이보다 멀리 FAR_T 초 있으면 뿌리 이동
const FAR_T := 1.8
const BURROW_R := 34.0
const BURROW_DMG := 30.0
const MOD := [Color.WHITE, Color(1.15, 0.92, 0.85), Color(1.6, 0.55, 0.45)]

var mgr: EnemyManager
var e: EnemyManager.Enemy # 순환 참조(Enemy.ai <-> e)를 막으려고 update 때만 잠깐 채운다
var phase := 1
var cd := 2.5
var wind := 0.0 # 내려찍기 준비 중에는 멈춘다
var _pending: Array = [] # [남은 시간, 위치, 반지름, 피해, 종류]
var _seq := 0
var _born := 0.0
var _log_t := 15.0
var _log_hp := 0.0
var _far_t := 0.0
var _dist_sum := 0.0
var _dist_n := 0
var hits := 0
var dmg_to_players := 0.0


func _init(m: EnemyManager, en: EnemyManager.Enemy) -> void:
	mgr = m
	_born = m.game.time
	_log_hp = en.hp
	print("[boss] spawn hp=%.0f t=%.0f" % [en.max_hp, _born])


func winding() -> bool:
	return wind > 0.0


## 빙결·기절 중: 이미 띄운 예고 판정만 시간대로 흐른다
func hold_tick(en: EnemyManager.Enemy, delta: float) -> void:
	e = en
	var i := 0
	while i < _pending.size():
		var a: Array = _pending[i]
		a[0] -= delta
		if a[0] <= 0.0:
			_pending.remove_at(i)
			_resolve(a)
		else:
			i += 1
	e = null


## 매 프레임. 돌려주는 값은 이동 속도 배율 (0 이면 멈춤).
func update(en: EnemyManager.Enemy, delta: float, target: Node2D) -> float:
	e = en
	var mult := _update(delta, target)
	e = null
	return mult


func _update(delta: float, target: Node2D) -> float:
	# 체력 비율로 페이즈를 정한다. 한 번에 여러 단계를 건너뛰어도 전환을 모두 실행한다.
	var ratio := e.hp / e.max_hp
	while phase < 3 and ratio <= PHASE_AT[phase]:
		phase += 1
		_enter_phase()
	# 예고가 끝난 공격 판정
	var i := 0
	while i < _pending.size():
		var a: Array = _pending[i]
		a[0] -= delta
		if a[0] <= 0.0:
			_pending.remove_at(i)
			_resolve(a)
		else:
			i += 1
	_log_t -= delta
	if _log_t <= 0.0:
		_log_t = 15.0
		print("[boss] t=%.0f hp=%.0f/%.0f (%.0f%%) dps=%.0f phase=%d dist=%.0f" % [
			mgr.game.time, e.hp, e.max_hp, ratio * 100.0, (_log_hp - e.hp) / 15.0, phase, _dist_sum / maxi(_dist_n, 1)])
		_log_hp = e.hp
		_dist_sum = 0.0
		_dist_n = 0
	var dist := INF
	if target != null:
		dist = e.pos.distance_to(target.position)
		_dist_sum += dist
		_dist_n += 1
	if wind > 0.0:
		wind -= delta
		return 0.0
	# 너무 멀면 뿌리 이동
	_far_t = _far_t + delta if dist > FAR_R else 0.0
	if _far_t >= FAR_T and target != null:
		_far_t = 0.0
		_burrow(target)
		return 0.0
	cd -= delta
	if cd <= 0.0 and target != null:
		cd = CD[phase - 1]
		_attack(target)
	return SPEED[phase - 1]


func _enter_phase() -> void:
	e.sprite.modulate = MOD[phase - 1]
	var g: Node = mgr.game
	print("[boss] phase %d t=%.0f elapsed=%.1fs hp=%.0f%%" % [phase, g.time, g.time - _born, e.hp / e.max_hp * 100.0])
	g.fx.shake(5.0)
	g.fx.ring(e.pos, 120.0, Color(1.0, 0.4, 0.3) if phase == 3 else Color(0.6, 1.0, 0.4), 0.6)
	if phase == 2:
		g.hud.toast(Loc.t("고목 골렘이 분노합니다! 뿌리가 땅을 가릅니다"))
	else:
		g.hud.toast(Loc.t("고목 골렘이 광폭해졌습니다!"))
	_summon()
	cd = minf(cd, 1.0)


## 공격 순서. 가까우면 내려찍기를 섞고, 2페이즈부터 세 번에 한 번 부하를 부른다.
func _attack(target: Node2D) -> void:
	_seq += 1
	if phase >= 2 and _seq % 3 == 0:
		_summon()
		_roots(1)
		return
	var near := e.pos.distance_to(target.position) < SLAM_R + 50.0
	if near and _seq % 2 == 0:
		_slam(target)
	else:
		_roots(ROOTS[phase - 1])


## 뿌리 가시: 플레이어마다 현재 위치, 진행 방향 앞, 주변 무작위 자리에 예고 원.
func _roots(count: int) -> void:
	var t: float = TELE[phase - 1]
	for p in mgr.game.players:
		if not is_instance_valid(p) or not p.alive:
			continue
		var base: Vector2 = p.position
		_add(t, base, ROOT_R, ROOT_DMG[phase - 1], "root")
		if count <= 1:
			continue
		var lead: Vector2 = p.move_dir * p.speed() * t * 0.65
		_add(t + 0.05, base + lead, ROOT_R, ROOT_DMG[phase - 1], "root")
		for k in count - 2:
			var off := Vector2.RIGHT.rotated(GameRng.rng.randf() * TAU) * GameRng.rng.randf_range(30.0, 65.0)
			_add(t + 0.1 + 0.05 * k, base + off, ROOT_R, ROOT_DMG[phase - 1], "root")


## 내려찍기: 멈춰서 몸 주위 큰 원. 2페이즈부터 대상 쪽으로 땅울림 줄기가 이어진다.
func _slam(target: Node2D) -> void:
	var t: float = TELE[phase - 1] + 0.2
	wind = t + 0.25
	_add(t, e.pos, SLAM_R, SLAM_DMG[phase - 1], "slam")
	if phase >= 2:
		var dir := (target.position - e.pos).normalized()
		var n := 6 if phase == 2 else 8
		for k in n:
			var p := e.pos + dir * (SLAM_R + 14.0 + 26.0 * k)
			_add(t + 0.1 + 0.1 * k, p, 18.0, WAVE_DMG, "wave")


## 부하 소환: 그림자 무리와 해골, 3페이즈엔 가고일도.
func _summon() -> void:
	var g: Node = mgr.game
	var m: float = g._hp_mult()
	var kinds: Array = ["shadow", "shadow", "shadow", "shadow", "shadow", "shadow", "skeleton", "skeleton"]
	if phase >= 3:
		kinds.append_array(["skeleton", "skeleton", "gargoyle"])
	for k in kinds.size():
		var pos := e.pos + Vector2.RIGHT.rotated(TAU * k / kinds.size() + GameRng.rng.randf() * 0.3) * GameRng.rng.randf_range(40.0, 70.0)
		mgr.spawn(kinds[k], pos, m)
	g.fx.ring(e.pos, 80.0, Color(0.5, 0.3, 0.8), 0.5)


## 뿌리 이동: 대상과 보스 사이, 대상에서 70px 떨어진 자리에 예고 원 -> 그 자리로 솟아오르며 범위 피해.
func _burrow(target: Node2D) -> void:
	var t: float = TELE[phase - 1] + 0.2
	var away := e.pos - target.position
	var dest: Vector2 = target.position + (away.normalized() if away.length() > 1.0 else Vector2.RIGHT) * 70.0
	wind = t + 0.3
	_add(t, dest, BURROW_R, BURROW_DMG, "burrow")
	mgr.game.fx.ring(e.pos, 50.0, Color(0.5, 0.8, 0.3), 0.5)


func _add(t: float, pos: Vector2, r: float, dmg: float, kind: String) -> void:
	t *= Game.tele_mult()
	if mgr.game.has_method("boss_dmg_scale"):
		dmg *= mgr.game.boss_dmg_scale()
	mgr.game.fx.telegraph(pos, r, t)
	mgr.add_danger(pos, r, t)
	_pending.append([t, pos, r, dmg, kind])


func _resolve(a: Array) -> void:
	var pos: Vector2 = a[1]
	var r: float = a[2]
	var dmg: float = a[3]
	var g: Node = mgr.game
	match a[4]:
		"slam":
			g.fx.ring(pos, r * 1.15, Color(0.9, 0.7, 0.4), 0.45)
			g.fx.explosion(pos, r * 0.6)
			g.fx.shake(4.0)
		"burrow":
			e.pos = pos
			e.knock = Vector2.ZERO
			g.fx.ring(pos, r * 1.4, Color(0.6, 0.9, 0.3), 0.45)
			g.fx.shake(3.0)
		"wave":
			g.fx.ring(pos, r * 1.3, Color(0.9, 0.7, 0.4), 0.3)
		_:
			g.fx.ring(pos, r * 1.3, Color(0.5, 1.0, 0.3), 0.35)
			g.fx.shake(1.0)
	# 뿌리는 1초 묶음(점멸로 풀림), 내려찍기는 0.3초 경직
	var st: String = {"root": "root", "slam": "stun"}.get(a[4], "")
	var n := mgr.hit_players(pos, r, dmg, "boss " + str(a[4]), st)
	hits += n
	dmg_to_players += n * dmg


func on_death(en: EnemyManager.Enemy) -> void:
	e = null
	var g: Node = mgr.game
	print("[boss] killed ttk=%.1fs t=%.0f phase=%d hits=%d dmg_to_players=%.0f maxhp=%.0f" % [g.time - _born, g.time, phase, hits, dmg_to_players, en.max_hp])
	_pending.clear()
