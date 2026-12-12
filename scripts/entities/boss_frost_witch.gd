class_name BossFrostWitch
extends BossBase
## 서리 마녀 셀린: 거리를 두는 원거리 마법사.
## 이동: 대상과 KEEP_MIN~KEEP_MAX 거리를 지킨다 (가까우면 물러서고, 알맞으면 옆걸음, 멀면 다가간다).
##       너무 오래 멀거나 벽에 몰려 붙잡히면 순간이동한다 (목적지 예고 원 → 그 자리로 이동, 도착 때 작은 서리 폭발).
## 1페이즈 (100~66%)  얼음 창 부채(5발), 서리 고리(3겹, 한쪽에 틈), 눈보라 장판
## 2페이즈 (66~33%)   부채 7발, + 얼음 감옥(플레이어 둘레 원 8개, 틈 1~2칸, 가운데는 늦게 터진다)
## 3페이즈 (33~0%)    + 회전 탄막 나선, 간격·예고가 짧아진다
## 투사체 발사는 잠깐 멈춰 손짓(wind)한 뒤에 나가도록 _casts 목록으로 늦춘다.

## 기획은 120~170 이었으나, 플레이어 무기가 대부분 가까운 적을 노리는 근거리 광역이라
## 그 거리에선 보스가 거의 맞지 않았다 (자동 플레이 ttk 120~150초). 붙으면 물러서는 맛만 남기고 좁혔다.
const KEEP_MIN := 45.0
const KEEP_MAX := 70.0
const FAR_R := 160.0 # 이보다 멀리 FAR_T 초 있으면 순간이동
const FAR_T := 1.8
const BLINK_DIST := 75.0 # 순간이동 목적지: 대상에서 이만큼
const CORNER_T := 1.0 # 벽에 붙어 대상이 가까이 있는 채로 이만큼 지나면 순간이동
const FAN_N := [5, 7, 7]
const FAN_SPREAD := 0.2
const FAN_SPEED := 95.0
const FAN_DMG := [13.0, 14.0, 15.0]
const RING_R := [50.0, 95.0, 140.0] # 서리 고리 세 겹
const RING_CELL := 24.0 # 고리를 이루는 원 하나의 반지름
const RING_DMG := [22.0, 25.0, 28.0]
const BLIZ_R := 48.0
const BLIZ_DMG := [16.0, 18.0, 20.0]
const BLIZ_DPS := [7.0, 8.0, 9.0]
const PRISON_R := 62.0
const PRISON_CELL := 21.0
const PRISON_DMG := [0.0, 22.0, 26.0]
const PRISON_CORE_DMG := [0.0, 26.0, 32.0]
const BLINK_R := 40.0
const BLINK_DMG := 20.0
const SPIRAL_DMG := 12.0
const ICE := Color(0.55, 0.85, 1.0)

var _kite := 0.0 # 이번 프레임 이동 배율 (음수면 물러선다). speeds() 가 돌려준다
var _side := 1.0 # 옆걸음 방향
var _side_t := 2.0
var _far_t := 0.0
var _corner_t := 0.0
var _casts: Array = [] # [남은 시간, 종류, 값] 늦게 나가는 투사체


func cds() -> Array:
	return [2.8, 2.3, 1.75]


func teles() -> Array:
	return [1.05, 0.9, 0.75]


## 이동은 _move 에서 정한 배율(_kite)을 쓴다. 틀이 대상 쪽 방향에 곱하므로 음수면 물러선다
func speeds() -> Array:
	return [_kite, _kite, _kite]


func phase_toast(p: int) -> String:
	return Loc.t("서리 마녀가 분노합니다! 얼음 감옥을 조심하세요") if p == 2 else Loc.t("서리 마녀가 광폭해졌습니다! 눈보라가 휘몰아칩니다")


func _update(delta: float, target: Node2D) -> float:
	var i := 0
	while i < _casts.size():
		var c: Array = _casts[i]
		c[0] -= delta
		if c[0] <= 0.0:
			_casts.remove_at(i)
			_cast(c[1], c[2])
		else:
			i += 1
	return super(delta, target)


# ---------------------------------------------------------------- 이동

func _move(target: Node2D, delta: float, dist: float) -> float:
	_kite = 0.0
	if target == null:
		return -1.0
	var sp: float = [1.0, 1.1, 1.35][phase - 1]
	_side_t -= delta
	if _side_t <= 0.0:
		_side_t = GameRng.rng.randf_range(1.6, 3.0)
		_side = -_side
	var to: Vector2 = target.position - e.pos
	var perp := Vector2(-to.y, to.x).normalized() * _side if to.length() > 1.0 else Vector2.ZERO
	var g: Node = mgr.game
	var pinned := e.pos.distance_to(g.clamp_arena(e.pos, e.radius + 30.0)) > 0.5
	if dist < KEEP_MIN:
		_kite = -sp * 0.6
		# 벽에 붙으면 뒤로 못 가니 옆으로 빠진다
		e.pos += perp * e.speed * sp * (0.9 if pinned else 0.35) * delta
	elif dist <= KEEP_MAX:
		e.pos += perp * e.speed * sp * 0.25 * delta
	else:
		_kite = sp
	_far_t = _far_t + delta if dist > FAR_R else 0.0
	_corner_t = _corner_t + delta if pinned and dist < KEEP_MIN else maxf(_corner_t - delta, 0.0)
	if _far_t >= FAR_T or _corner_t >= CORNER_T:
		_far_t = 0.0
		_corner_t = 0.0
		_kite = 0.0
		_blink(target)
		return 0.0 # 이 프레임은 공격을 고르지 않는다 (순간이동 wind 를 덮어쓰지 않게)
	return -1.0


## 순간이동: 대상에서 BLINK_DIST 떨어진, 경기장 가운데 쪽 자리를 고른다 (다시 벽에 붙지 않게)
func _blink(target: Node2D) -> void:
	var g: Node = mgr.game
	var tp: Vector2 = target.position
	var best := tp + Vector2.RIGHT * BLINK_DIST
	var best_s := -INF
	var base_a := GameRng.rng.randf() * TAU
	for k in 8:
		var cand := tp + Vector2.RIGHT.rotated(base_a + TAU * k / 8.0) * BLINK_DIST
		var inside: Vector2 = g.clamp_arena(cand, 60.0)
		# 경기장 안쪽일수록, 가운데에 가까울수록 좋다
		var s := -cand.distance_to(inside) * 4.0 - cand.length() * 0.3
		if s > best_s:
			best_s = s
			best = cand
	var t := tele() + 0.2
	wind = t + 0.15
	add_hit(t, best, BLINK_R, BLINK_DMG, "blink")
	g.fx.ring(e.pos, 46.0, ICE, 0.5)


# ---------------------------------------------------------------- 공격

## 공격 순서. 페이즈마다 돌림표를 따른다
func _attack(target: Node2D) -> void:
	var order: Array
	match phase:
		1:
			order = ["fan", "rings", "fan", "blizzard"]
		2:
			order = ["fan", "prison", "rings", "fan", "blizzard"]
		_:
			order = ["spiral", "fan", "prison", "rings", "blizzard", "fan"]
	match order[_seq % order.size()]:
		"fan":
			_fan(target)
		"rings":
			_rings(target)
		"blizzard":
			_blizzard()
		"prison":
			_prison()
		"spiral":
			_spiral()


## 얼음 창 부채: 잠깐 손을 모은 뒤 대상 쪽으로 부채꼴 발사 (발사 순간 다시 조준)
func _fan(_target: Node2D) -> void:
	wind = 0.55
	mgr.game.fx.ring(e.pos, 30.0, ICE, 0.45)
	_casts.append([0.45, "fan", FAN_N[phase - 1]])


## 서리 고리: 몸 둘레 세 겹, 0.25초 간격으로 차례로 예고. 세 겹 모두 같은 방향에 틈을 둔다
func _rings(target: Node2D) -> void:
	wind = 0.5
	var gap_a := (target.position - e.pos).angle() + GameRng.rng.randf_range(-1.2, 1.2)
	for k in RING_R.size():
		_casts.append([0.25 * k, "ring", [RING_R[k], gap_a, e.pos]])


## 고리 한 겹. 판정 연출은 원 세 개에 하나만 (연출 이벤트 수를 줄인다)
func _ring_layer(rad: float, gap_a: float, center: Vector2) -> void:
	var n := maxi(int(ceil(TAU * rad / (RING_CELL * 1.7))), 6)
	var gap_w := 0.5 * (RING_CELL * 2.0 + 18.0) / rad # 틈 너비의 절반 (각도)
	for k in n:
		var a := TAU * k / n
		if absf(angle_difference(a, gap_a)) < gap_w + TAU / n * 0.5:
			continue
		add_hit(tele(), center + Vector2.RIGHT.rotated(a) * rad, RING_CELL, RING_DMG[phase - 1], "ring_fx" if k % 3 == 0 else "ring")


## 눈보라: 플레이어마다 그 자리에 예고 → 터지면 냉기 장판이 남는다
func _blizzard() -> void:
	wind = 0.4
	for p in alive_players():
		add_hit(tele() + 0.15, p.position, BLIZ_R, BLIZ_DMG[phase - 1], "blizzard")


## 얼음 감옥: 플레이어 둘레에 원 8개 (1~2칸 틈). 가운데는 조금 늦게 터져 제자리에 있으면 맞는다
func _prison() -> void:
	wind = 0.45
	var t := tele() + 0.15
	var gaps := 2 if phase == 2 else 1
	for p in alive_players():
		var c: Vector2 = p.position
		var skip := GameRng.rng.randi() % 8
		for k in 8:
			if (k - skip + 8) % 8 < gaps:
				continue
			add_hit(t, c + Vector2.RIGHT.rotated(TAU * k / 8.0) * PRISON_R, PRISON_CELL, PRISON_DMG[phase - 1], "prison_fx" if k == (skip + gaps) % 8 else "prison")
		add_hit(t + 0.35, c, 38.0, PRISON_CORE_DMG[phase - 1], "prison_core")


## 회전 탄막 나선: 멈춰서 다섯 번에 걸쳐 둥근 탄막, 쏠 때마다 조금씩 돌린다
func _spiral() -> void:
	wind = 1.5
	mgr.game.fx.ring(e.pos, 60.0, Color(1.0, 0.5, 0.6), 0.6)
	var base := GameRng.rng.randf() * TAU
	var turn := 0.2 if GameRng.rng.randf() < 0.5 else -0.2
	for k in 5:
		_casts.append([0.3 + 0.25 * k, "spiral", base + turn * k])


## 늦게 나가는 시전 처리 (_update 에서 부른다. 이때 e 가 채워져 있다)
func _cast(kind: String, v: Variant) -> void:
	match kind:
		"fan":
			var tgt: Node2D = mgr.game.target_for(e.pos)
			if tgt == null:
				return
			var n: int = v
			var aim := (tgt.position - e.pos).angle()
			for k in n:
				var a := aim + (k - (n - 1) * 0.5) * FAN_SPREAD
				shoot(e.pos + Vector2(0, -e.radius * 0.6), Vector2.RIGHT.rotated(a), FAN_SPEED, FAN_DMG[phase - 1], "chill", "ice")
			mgr.game.fx.ring(e.pos, 22.0, ICE, 0.3)
		"ring":
			var arr: Array = v
			_ring_layer(arr[0], arr[1], arr[2])
		"spiral":
			shoot_ring(9, 78.0, SPIRAL_DMG, v, "chill", "ice")


# ---------------------------------------------------------------- 판정 연출

func _resolve_hit(kind: String, pos: Vector2, r: float) -> void:
	var g: Node = mgr.game
	match kind:
		"blink":
			e.pos = pos
			e.knock = Vector2.ZERO
			g.fx.ring(pos, r * 1.4, ICE, 0.45)
			g.fx.shake(2.0)
		"ring_fx":
			g.fx.ring(pos, r * 1.5, ICE, 0.35)
		"prison_fx":
			g.fx.ring(pos, r * 1.6, ICE, 0.35)
		"prison_core":
			g.fx.ring(pos, r * 1.3, ICE, 0.4)
			g.fx.shake(1.5)
		"blizzard":
			g.fx.ring(pos, r * 1.2, ICE, 0.4)
			add_zone(pos, r, 4.5, BLIZ_DPS[phase - 1], "chill", Color(0.6, 0.85, 1.0, 0.8))


func _status_of(kind: String) -> String:
	return "" if kind == "blink" else "chill"


func _on_phase() -> void:
	# 페이즈가 바뀌면 둘레로 틈 있는 서리 파동
	shoot_ring(14, 70.0, SPIRAL_DMG, GameRng.rng.randf() * TAU, "chill", "ice", 3)


func on_death(en: EnemyManager.Enemy) -> void:
	_casts.clear()
	super(en)

