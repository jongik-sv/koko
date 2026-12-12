class_name BossCinderColossus
extends BossBase
## 잿불 거상 이그니스. 느리고 무거운 화염 거인: 불 장판으로 경기장을 좁혀 간다.
##
## 공통: 대상이 오래 멀리 있으면 대상 근처로 도약한다 (착지 예고 원 -> 착지 판정 + 작은 불 장판).
## 1페이즈 (100~66%)  유성 비(6개), 화염 숨결, 지면 균열(+ 또는 X), 가까우면 내려찍기
## 2페이즈 (66~33%)    유성 8개, 균열이 +/X 번갈아, 숨결이 길어진다
## 3페이즈 (33~0%)     광폭: 유성 10개, 균열 + 뒤 X, 느린 화염탄 나선이 섞인다
## 모든 공격은 예고 원(또는 눈에 보이는 느린 탄)이 먼저 나온다. 불 장판은 피해만 준다(플레이어엔 화상 없음).

const SLAM_R := 76.0
const SLAM_DMG := [36.0, 42.0, 48.0]
const METEOR_N := [6, 8, 10]
const METEOR_R := 36.0
const METEOR_DMG := [24.0, 28.0, 32.0]
const ZONE_DPS := [9.0, 11.0, 13.0] # 불 장판 초당 피해
const ZONE_T := [3.0, 3.5, 4.0]
const BREATH_ROWS := [5, 6, 7]
const BREATH_DMG := [22.0, 26.0, 30.0]
const CRACK_N := [5, 6, 3] # 균열 팔 하나의 원 수 (3페이즈는 +와 X 둘 다라 짧게, 공격당 예고 원 30개 이하)
const CRACK_GAP := [36.0, 36.0, 46.0]
const CRACK_DMG := [24.0, 28.0, 32.0]
const FIRE := Color(1.0, 0.45, 0.15)
const FAR_R := 145.0 # 이보다 멀리 FAR_T 초 있으면 대상 근처로 도약
const FAR_T := 1.4
const LEAP_R := 46.0
const LEAP_DMG := 30.0

var _later: Array = [] # [남은 시간, Callable] 시차를 둔 후속 공격
var _far_t := 0.0
var _cross := true # 다음 균열이 + 인지 (2페이즈부터 번갈아)


func cds() -> Array:
	return [3.4, 2.8, 2.0]


func teles() -> Array:
	return [1.2, 1.0, 0.8]


func speeds() -> Array:
	return [1.3, 1.35, 1.5] # 정의 속도 34 기준 44~51 (고목 골렘 46 보다 조금 느림)


func mods() -> Array:
	return [Color.WHITE, Color(1.2, 0.9, 0.75), Color(1.7, 0.5, 0.35)]


func phase_toast(p: int) -> String:
	return Loc.t("이그니스가 분노합니다! 땅이 갈라집니다") if p == 2 else Loc.t("이그니스가 광폭해졌습니다! 불길이 소용돌이칩니다")


func _update(delta: float, target: Node2D) -> float:
	var i := 0
	while i < _later.size():
		var a: Array = _later[i]
		a[0] -= delta
		if a[0] <= 0.0:
			_later.remove_at(i)
			(a[1] as Callable).call()
		else:
			i += 1
	return super(delta, target)


## 너무 멀면 도약 (느린 거인이 끝없이 쫓기만 하지 않게)
func _move(target: Node2D, delta: float, dist: float) -> float:
	_far_t = _far_t + delta if dist > FAR_R and dist < INF else 0.0
	if _far_t < FAR_T or target == null:
		return -1.0
	_far_t = 0.0
	var t := tele() + 0.3
	var away := e.pos - target.position
	var dest: Vector2 = target.position + (away.normalized() if away.length() > 1.0 else Vector2.RIGHT) * 58.0
	wind = t + 0.45
	add_hit(t, dest, LEAP_R, LEAP_DMG, "leap")
	mgr.game.fx.ring(e.pos, 60.0, FIRE, 0.5)
	return 0.0


func _on_phase() -> void:
	_later.clear()
	if phase == 3:
		_spiral()


## 공격 고르기: 가까우면 두 번에 한 번 내려찍기, 아니면 유성 -> 숨결 -> 균열 순환. 3페이즈는 네 번에 한 번 나선.
func _attack(target: Node2D) -> void:
	var near := e.pos.distance_to(target.position) < SLAM_R + 40.0
	if near and _seq % 2 == 0:
		_slam()
		return
	if phase >= 3 and _seq % 4 == 0:
		_spiral()
		return
	match _seq % 3:
		0:
			_meteors(target)
		1:
			_breath(target)
		_:
			_fissure()


func _status_of(kind: String) -> String:
	return "stun" if kind == "slam" else ""


func _resolve_hit(kind: String, pos: Vector2, r: float) -> void:
	var g: Node = mgr.game
	match kind:
		"meteor":
			g.fx.explosion(pos, r * 0.7)
			g.fx.shake(1.5)
			add_zone(pos, r * 0.85, ZONE_T[phase - 1], ZONE_DPS[phase - 1], "", FIRE)
		"leap":
			e.pos = pos
			e.knock = Vector2.ZERO
			g.fx.explosion(pos, r * 0.6)
			g.fx.shake(3.5)
			add_zone(pos, r * 0.7, 2.5, ZONE_DPS[phase - 1], "", FIRE)
		"slam":
			g.fx.ring(pos, r * 1.15, Color(1.0, 0.6, 0.3), 0.45)
			g.fx.explosion(pos, r * 0.6)
			g.fx.shake(4.0)
		"breath":
			g.fx.ring(pos, r * 1.2, Color(1.0, 0.55, 0.2), 0.3)
		_:
			g.fx.ring(pos, r * 1.3, Color(1.0, 0.4, 0.2), 0.35)


## 유성 비: 플레이어 자리·진행 방향 앞·주변에 큰 원이 시차를 두고 떨어진다. 떨어진 자리는 불 장판.
func _meteors(_target: Node2D) -> void:
	var ps := alive_players()
	if ps.is_empty():
		return
	var t := tele() + 0.3
	var n: int = METEOR_N[phase - 1]
	var dmg: float = METEOR_DMG[phase - 1]
	for k in n:
		var p: Node2D = ps[k % ps.size()]
		var pos: Vector2 = p.position
		var round_i := k / ps.size()
		if round_i == 1:
			pos += p.move_dir * p.speed() * t * 0.6 # 가는 쪽 앞
		elif round_i >= 2:
			pos += Vector2.RIGHT.rotated(GameRng.rng.randf() * TAU) * GameRng.rng.randf_range(50.0, 140.0)
		add_hit(t + 0.22 * k, pos, METEOR_R, dmg, "meteor")
		mgr.show_falling("fire", mgr.game.clamp_arena(pos, 4.0), t + 0.22 * k)
	mgr.game.fx.ring(e.pos, 60.0, FIRE, 0.5)


## 화염 숨결: 멈춰서 대상 쪽 부채꼴. 앞줄부터 뒷줄로 차례로 터진다 (줄마다 원이 하나씩 늘어 원뿔 모양).
func _breath(target: Node2D) -> void:
	var t := tele() + 0.15
	var rows: int = BREATH_ROWS[phase - 1]
	var dir := (target.position - e.pos).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var spread := 0.42 # 반각 (라디안)
	for i in rows:
		var d := 44.0 + 34.0 * i
		var cnt := mini(1 + i, 4)
		var r := 20.0 + 2.0 * i
		for j in cnt:
			var a := 0.0 if cnt == 1 else lerpf(-spread, spread, float(j) / (cnt - 1))
			add_hit(t + 0.13 * i, e.pos + dir.rotated(a) * d, r, BREATH_DMG[phase - 1], "breath")
	wind = t + 0.13 * rows + 0.3
	mgr.game.fx.ring(e.pos + dir * 30.0, 28.0, FIRE, 0.4)


## 지면 균열: 자기 자리에서 + 또는 X 로 뻗는 원 사슬. 1페이즈 무작위, 2페이즈 번갈아, 3페이즈 + 다음 X.
func _fissure() -> void:
	var t := tele()
	wind = t + 0.3
	add_hit(t, e.pos, 30.0, CRACK_DMG[phase - 1], "crack")
	match phase:
		1:
			_crack_arms(GameRng.rng.randf() < 0.5, t)
		2:
			_crack_arms(_cross, t)
			_cross = not _cross
		_:
			_crack_arms(true, t)
			_later.append([0.45, _crack_arms.bind(false, t)])
			wind = t + 0.75


func _crack_arms(plus: bool, t: float) -> void:
	if e == null:
		return
	var n: int = CRACK_N[phase - 1]
	var base := 0.0 if plus else PI / 4.0
	for arm in 4:
		var dir := Vector2.RIGHT.rotated(base + arm * PI / 2.0)
		for k in n:
			add_hit(t + 0.08 * k, e.pos + dir * (48.0 + CRACK_GAP[phase - 1] * k), 20.0 if phase < 3 else 23.0, CRACK_DMG[phase - 1], "crack")


## 내려찍기: 멈춰서 몸 둘레 큰 원 + 경직
func _slam() -> void:
	var t := tele() + 0.25
	wind = t + 0.3
	add_hit(t, e.pos, SLAM_R, SLAM_DMG[phase - 1], "slam")


## 화염탄 나선 (3페이즈): 멈춰서 느린 탄 고리를 조금씩 돌려 네 번 쏜다
func _spiral() -> void:
	wind = 1.9
	mgr.game.fx.ring(e.pos, 70.0, Color(1.0, 0.3, 0.2), 0.5)
	var off := GameRng.rng.randf() * TAU
	for k in 4:
		_later.append([0.4 + 0.35 * k, _spiral_ring.bind(off + 0.16 * k)])


func _spiral_ring(off: float) -> void:
	if e == null:
		return
	shoot_ring(10, 72.0, 14.0, off, "", "fire")


func on_death(en: EnemyManager.Enemy) -> void:
	_later.clear()
	super(en)
