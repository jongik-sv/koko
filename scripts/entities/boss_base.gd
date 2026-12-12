class_name BossBase
extends RefCounted
## 보스 공통 틀. EnemyManager 가 보스 적마다 하나 만들어(def.ai 로 종류를 고른다) 매 프레임 update 를 부른다.
## 노드를 따로 만들지 않는다: 공격은 예고 원(fx.telegraph) + 지연 판정 목록, 적 투사체(mgr._shoot), 남는 장판(_zones) 으로만.
## 판정 순간에 플레이어를 다시 찾으므로 플레이어 참조를 들고 있지 않는다. 연출(fx.*)은 협동 참가자에게도 간다.
##
## 하위 클래스가 고치는 것:
##   NAME_SHORT, PHASE_AT, CD, TELE, SPEED, MOD, PHASE_TOAST
##   _attack(target)            공격 하나 고르기 (cd 가 끝날 때마다)
##   _resolve_hit(kind, pos, r) 예고가 끝난 판정의 연출 (피해는 틀이 준다)
##   _status_of(kind)           판정에 붙는 상태이상 ("root", "stun", "chill", "vuln", "poison", "")
##   _on_phase()                페이즈가 바뀔 때 (소환 등)
##   _move(target, delta, dist) 특별한 이동 (돌아온 값: 이동 속도 배율, -1 이면 틀의 기본)

const PHASE_AT := [1.0, 0.66, 0.33] # 이 비율 이하로 떨어지면 다음 페이즈

var mgr: EnemyManager
var e: EnemyManager.Enemy # 순환 참조(Enemy.ai <-> e)를 막으려고 update 때만 잠깐 채운다
var phase := 1
var cd := 2.5
var wind := 0.0 # 공격 준비 중에는 멈춘다
var _pending: Array = [] # [남은 시간, 위치, 반지름, 피해, 종류]
var _zones: Array = [] # [위치, 반지름, 남은 시간, 초당 피해, 상태이상, 색, 연출 타이머]
var _seq := 0
var _born := 0.0
var _log_t := 15.0
var _log_hp := 0.0
var hits := 0
var dmg_to_players := 0.0


func _init(m: EnemyManager, en: EnemyManager.Enemy) -> void:
	mgr = m
	_born = m.game.time
	_log_hp = en.hp
	print("[boss] spawn %s hp=%.0f t=%.0f" % [en.kind, en.max_hp, _born])


# ---------------------------------------------------------------- 하위 클래스가 고치는 값

func cds() -> Array:
	return [3.0, 2.4, 1.7] # 공격 간격 (초)


func teles() -> Array:
	return [1.0, 0.9, 0.75] # 예고 시간 (초)


func speeds() -> Array:
	return [1.0, 1.1, 1.4] # 이동 속도 배율


func mods() -> Array:
	return [Color.WHITE, Color(1.15, 0.92, 0.85), Color(1.6, 0.55, 0.45)]


func phase_toast(p: int) -> String:
	return Loc.f("%s이 분노합니다!", e.def.name) if p == 2 else Loc.f("%s이 광폭해졌습니다!", e.def.name)


func _attack(_target: Node2D) -> void:
	pass


func _resolve_hit(_kind: String, pos: Vector2, r: float) -> void:
	mgr.game.fx.ring(pos, r * 1.3, Color(1.0, 0.6, 0.4), 0.35)


func _status_of(_kind: String) -> String:
	return ""


func _on_phase() -> void:
	pass


func _move(_target: Node2D, _delta: float, _dist: float) -> float:
	return -1.0


# ---------------------------------------------------------------- 틀

func winding() -> bool:
	return wind > 0.0


func tele() -> float:
	return teles()[phase - 1]


## 빙결·기절 중: 행동은 쉬고, 이미 띄운 예고 판정과 장판만 시간대로 흐른다
func hold_tick(en: EnemyManager.Enemy, delta: float) -> void:
	e = en
	_tick_pending(delta)
	_tick_zones(delta)
	e = null


func _tick_pending(delta: float) -> void:
	var i := 0
	while i < _pending.size():
		var a: Array = _pending[i]
		a[0] -= delta
		if a[0] <= 0.0:
			_pending.remove_at(i)
			_resolve(a)
		else:
			i += 1


## 매 프레임. 돌려주는 값은 이동 속도 배율 (0 이면 멈춤).
func update(en: EnemyManager.Enemy, delta: float, target: Node2D) -> float:
	e = en
	var mult := _update(delta, target)
	e = null
	return mult


func _update(delta: float, target: Node2D) -> float:
	var ratio := e.hp / e.max_hp
	while phase < 3 and ratio <= PHASE_AT[phase]:
		phase += 1
		_enter_phase()
	_tick_pending(delta)
	_tick_zones(delta)
	_log_t -= delta
	if _log_t <= 0.0:
		_log_t = 15.0
		print("[boss] %s t=%.0f hp=%.0f%% dps=%.0f phase=%d" % [e.kind, mgr.game.time, ratio * 100.0, (_log_hp - e.hp) / 15.0, phase])
		_log_hp = e.hp
	var dist := INF
	if target != null:
		dist = e.pos.distance_to(target.position)
	if wind > 0.0:
		wind -= delta
		return 0.0
	var mv := _move(target, delta, dist)
	if mv >= 0.0:
		return mv
	cd -= delta
	if cd <= 0.0 and target != null:
		cd = cds()[phase - 1]
		_seq += 1
		_attack(target)
	return speeds()[phase - 1]


func _enter_phase() -> void:
	e.sprite.modulate = e.def.get("mod", Color.WHITE) * mods()[phase - 1]
	var g: Node = mgr.game
	print("[boss] phase %d t=%.0f elapsed=%.1fs hp=%.0f%%" % [phase, g.time, g.time - _born, e.hp / e.max_hp * 100.0])
	g.fx.shake(5.0)
	g.fx.ring(e.pos, 120.0, Color(1.0, 0.4, 0.3) if phase == 3 else e.def.tint, 0.6)
	g.hud.toast(phase_toast(phase))
	_on_phase()
	cd = minf(cd, 1.0)


## 예고 원을 띄우고 t 초 뒤 판정. 피해는 스테이지 배율(game.boss_dmg_scale)을 곱한다
func add_hit(t: float, pos: Vector2, r: float, dmg: float, kind: String) -> void:
	t *= Game.tele_mult()
	if mgr.game.has_method("boss_dmg_scale"):
		dmg *= mgr.game.boss_dmg_scale()
	pos = mgr.game.clamp_arena(pos, 4.0)
	mgr.game.fx.telegraph(pos, r, t)
	mgr.add_danger(pos, r, t)
	_pending.append([t, pos, r, dmg, kind])


func _resolve(a: Array) -> void:
	var pos: Vector2 = a[1]
	var r: float = a[2]
	var dmg: float = a[3]
	_resolve_hit(a[4], pos, r)
	var n := mgr.hit_players(pos, r, dmg, "boss " + str(a[4]), _status_of(a[4]))
	hits += n
	dmg_to_players += n * dmg


## 적 투사체 (look: frost, arrow, dark). 피해는 스테이지 배율을 곱한다
func shoot(pos: Vector2, dir: Vector2, speed: float, dmg: float, status := "", look := "dark") -> void:
	if mgr._shots.size() >= mgr.MAX_BOSS_SHOTS:
		return
	if mgr.game.has_method("boss_dmg_scale"):
		dmg *= mgr.game.boss_dmg_scale()
	mgr._shoot(pos, dir.normalized() * speed, dmg, status, look)


## 둥글게 n 발 (gap: 빈자리 수, 그 틈으로 피한다)
func shoot_ring(n: int, speed: float, dmg: float, offset := 0.0, status := "", look := "dark", gap := 0) -> void:
	var skip_at := GameRng.rng.randi() % n
	for k in n:
		if gap > 0 and (k - skip_at + n) % n < gap:
			continue
		shoot(e.pos + Vector2(0, -e.radius * 0.6), Vector2.RIGHT.rotated(offset + TAU * k / n), speed, dmg, status, look)


## 남는 장판: dur 초 동안 안에 서 있으면 초당 dps 피해 + 상태이상
func add_zone(pos: Vector2, r: float, dur: float, dps: float, status: String, color: Color) -> void:
	if mgr.game.has_method("boss_dmg_scale"):
		dps *= mgr.game.boss_dmg_scale()
	pos = mgr.game.clamp_arena(pos, 4.0)
	_zones.append([pos, r, dur, dps, status, color, 0.0])
	mgr.add_danger(pos, r, dur)
	mgr.game.fx.ring(pos, r, color, 0.5)


func _tick_zones(delta: float) -> void:
	var i := 0
	while i < _zones.size():
		var z: Array = _zones[i]
		z[2] -= delta
		if z[2] <= 0.0:
			_zones.remove_at(i)
			continue
		i += 1
		z[6] -= delta
		if z[6] <= 0.0:
			z[6] = 0.5
			mgr.game.fx.ring(z[0], z[1], z[5], 0.55)
			for p in mgr.game.players:
				if is_instance_valid(p) and p.alive and p.position.distance_to(z[0]) < z[1] + p.radius:
					p.take_damage(z[3] * 0.5)
					if z[4] != "":
						p.apply_status(z[4])


## 부하 소환 (보스 둘레)
func summon(kinds: Array, r_min := 40.0, r_max := 70.0) -> void:
	var g: Node = mgr.game
	var m: float = g._hp_mult()
	for k in kinds.size():
		if mgr.active.size() >= int(g.ALIVE_CAP) + 20:
			break
		var pos := e.pos + Vector2.RIGHT.rotated(TAU * k / kinds.size() + GameRng.rng.randf() * 0.3) * GameRng.rng.randf_range(r_min, r_max)
		mgr.spawn(kinds[k], g.clamp_arena(pos, 8.0), m)
	g.fx.ring(e.pos, 80.0, e.def.tint, 0.5)


## 살아 있는 플레이어 목록
func alive_players() -> Array:
	var out: Array = []
	for p in mgr.game.players:
		if is_instance_valid(p) and p.alive:
			out.append(p)
	return out


func on_death(en: EnemyManager.Enemy) -> void:
	e = null
	_zones.clear()
	var g: Node = mgr.game
	print("[boss] killed %s ttk=%.1fs t=%.0f phase=%d hits=%d dmg_to_players=%.0f maxhp=%.0f" % [en.kind, g.time - _born, g.time, phase, hits, dmg_to_players, en.max_hp])
	_pending.clear()
