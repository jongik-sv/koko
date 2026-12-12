class_name BossWebQueen
extends BossBase
## 심연 직조자 아라크네아: 빠른 근접 돌진형.
## 평소에는 대상 쪽으로 걸어온다 (틀의 기본 이동).
## 1페이즈 (100~66%)  돌진(직선 예고 → 그 선을 따라 질주), 거미줄 발사(투사체 + 떨어진 자리에 묶기 → 냉기 장판), 독 비
## 2페이즈 (66~33%)   + 알 주머니(터지면 작은 부하), 거미줄 5발
## 3페이즈 (33~0%)    돌진이 연속 세 번, 간격·예고가 짧아진다
## 돌진 판정은 예고 원 사슬을 add_hit 으로 걸되, 원마다 보스가 그 자리를 지나는 시각에 맞춰 늦춘다.

const DASH_SPEED := 380.0
const DASH_OVER := 35.0 # 대상 뒤로 더 달리는 거리
const FAR_R := 150.0 # 이보다 멀리 FAR_T 초 있으면 공격 순서와 상관없이 돌진해 붙는다
const FAR_T := 1.6
const DASH_MIN := 120.0
const DASH_MAX := 280.0
const DASH_STEP := 28.0 # 예고 원 사이 거리
const DASH_DMG := [30.0, 34.0, 28.0]
const DASH_CHAIN := [1, 1, 3]
const WEB_N := [3, 5, 5]
const WEB_SPREAD := 0.26
const WEB_SPEED := 110.0
const WEB_SHOT_DMG := 12.0
const WEB_R := 30.0
const WEB_DMG := [14.0, 16.0, 18.0]
const WEB_DPS := [5.0, 6.0, 7.0]
const RAIN_N := [4, 5, 6] # 플레이어마다 독 방울 수 (발밑 하나 포함)
const RAIN_R := 26.0
const RAIN_DMG := [14.0, 16.0, 18.0]
const RAIN_POISON := 6.0 # 중독 초당 피해 (스테이지 배율을 곱한다)
const EGG_R := 26.0
const EGG_DMG := 10.0
const VIOLET := Color(0.75, 0.35, 1.0)
const VENOM := Color(0.5, 1.0, 0.35)

var _dash_dir := Vector2.ZERO
var _dash_left := 0.0 # 남은 질주 거리. 0 보다 크면 예고(wind)가 끝나는 대로 달린다
var _dash_more := 0 # 이번 돌진 뒤에 이어서 할 돌진 수
var _trail_t := 0.0
var _far_t := 0.0


func cds() -> Array:
	return [2.8, 2.3, 1.7]


func teles() -> Array:
	return [1.0, 0.85, 0.7]


func speeds() -> Array:
	return [1.15, 1.25, 1.5]


func mods() -> Array:
	return [Color.WHITE, Color(1.15, 0.9, 1.0), Color(1.6, 0.55, 0.6)]


func phase_toast(p: int) -> String:
	return Loc.t("아라크네아가 분노합니다! 알 주머니가 꿈틀댑니다") if p == 2 else Loc.t("아라크네아가 광폭해졌습니다! 연속 돌진을 조심하세요")


# ---------------------------------------------------------------- 이동 (돌진)

func _move(target: Node2D, delta: float, dist: float) -> float:
	if _dash_left <= 0.0:
		_far_t = _far_t + delta if dist > FAR_R else 0.0
		if _far_t >= FAR_T and target != null:
			_far_t = 0.0
			_dash_more = 0
			_dash_tele(target, tele() + 0.1)
			cd = maxf(cd, 1.0)
			return 0.0
		return -1.0
	var g: Node = mgr.game
	var step := minf(DASH_SPEED * delta, _dash_left)
	var before := e.pos
	e.pos = g.clamp_arena(e.pos + _dash_dir * step, e.radius)
	_dash_left -= step
	# 벽에 막히면 멈춘다
	if e.pos.distance_to(before) < step * 0.5:
		_dash_left = 0.0
	_trail_t -= delta
	if _trail_t <= 0.0:
		_trail_t = 0.08
		g.fx.ring(e.pos, 16.0, VIOLET, 0.25)
	if _dash_left <= 0.0:
		_dash_left = 0.0
		if _dash_more > 0:
			_dash_more -= 1
			var tgt: Node2D = g.target_for(e.pos)
			if tgt != null:
				_dash_tele(tgt, 0.55)
		else:
			wind = 0.35 # 돌진 뒤 숨 고르기 (반격 기회)
	return 0.0


## 돌진 예고: 대상을 지나 조금 더 가는 직선에 원 사슬. 원마다 보스가 지나는 시각에 판정한다
func _dash_tele(target: Node2D, t: float) -> void:
	var g: Node = mgr.game
	var to: Vector2 = target.position - e.pos
	var dir := to.normalized() if to.length() > 1.0 else Vector2.RIGHT.rotated(GameRng.rng.randf() * TAU)
	var want := clampf(to.length() + DASH_OVER, DASH_MIN, DASH_MAX)
	var end: Vector2 = g.clamp_arena(e.pos + dir * want, e.radius)
	var span := e.pos.distance_to(end)
	if span < 30.0:
		# 벽 쪽이라 달릴 곳이 없다: 제자리 할퀴기
		wind = t + 0.2
		add_hit(t, e.pos, e.radius + 34.0, DASH_DMG[phase - 1], "claw")
		return
	_dash_dir = (end - e.pos) / span
	_dash_left = span
	wind = t
	var n := int(span / DASH_STEP) + 1
	for k in n:
		var d := minf(k * DASH_STEP, span)
		add_hit(t + d / DASH_SPEED, e.pos + _dash_dir * d, e.radius + 6.0, DASH_DMG[phase - 1], "dash_fx" if k % 3 == 2 else "dash")
	g.fx.ring(e.pos, 34.0, VIOLET, 0.4)


# ---------------------------------------------------------------- 공격

func _attack(target: Node2D) -> void:
	var order: Array
	match phase:
		1:
			order = ["dash", "web", "rain", "dash", "web"]
		2:
			order = ["dash", "eggs", "web", "rain", "dash", "web"]
		_:
			order = ["dash", "web", "rain", "eggs", "dash", "rain"]
	match order[_seq % order.size()]:
		"dash":
			_dash_more = DASH_CHAIN[phase - 1] - 1
			_dash_tele(target, tele() + 0.1)
		"web":
			_web(target)
		"rain":
			_rain()
		"eggs":
			_eggs(target)


## 거미줄 발사: 대상 쪽으로 부채꼴 투사체 + 대상 자리와 양옆에 거미줄 예고 (맞으면 묶임, 냉기 장판이 남는다)
func _web(target: Node2D) -> void:
	wind = 0.4
	var aim := (target.position - e.pos).angle()
	var n: int = WEB_N[phase - 1]
	for k in n:
		var a := aim + (k - (n - 1) * 0.5) * WEB_SPREAD
		shoot(e.pos + Vector2(0, -e.radius * 0.6), Vector2.RIGHT.rotated(a), WEB_SPEED, WEB_SHOT_DMG, "chill", "web")
	for p in alive_players():
		var to: Vector2 = p.position - e.pos
		var side := Vector2(-to.y, to.x).normalized() if to.length() > 1.0 else Vector2.RIGHT
		add_hit(tele() + 0.25, p.position, WEB_R, WEB_DMG[phase - 1], "web")
		if phase >= 2:
			add_hit(tele() + 0.35, p.position + side * 64.0, WEB_R, WEB_DMG[phase - 1], "web")
			add_hit(tele() + 0.35, p.position - side * 64.0, WEB_R, WEB_DMG[phase - 1], "web")


## 독 비: 플레이어 발밑과 둘레 무작위 자리에 독 방울 예고, 조금씩 늦게 떨어진다
func _rain() -> void:
	wind = 0.3
	var cnt: int = RAIN_N[phase - 1]
	for p in alive_players():
		add_hit(tele(), p.position, RAIN_R, RAIN_DMG[phase - 1], "rain")
		for k in cnt - 1:
			var off := Vector2.RIGHT.rotated(GameRng.rng.randf() * TAU) * GameRng.rng.randf_range(34.0, 90.0)
			add_hit(tele() + 0.12 * (k + 1), p.position + off, RAIN_R, RAIN_DMG[phase - 1], "rain")


## 알 주머니: 보스와 대상 사이 두세 곳에 알을 떨군다. 터지면 작은 부하가 나온다
func _eggs(target: Node2D) -> void:
	wind = 0.4
	var n := 2 if phase == 2 else 3
	var to: Vector2 = target.position - e.pos
	var base := to.angle() if to.length() > 1.0 else 0.0
	for k in n:
		var a := base + (k - (n - 1) * 0.5) * 0.9
		add_hit(tele() + 0.5, e.pos + Vector2.RIGHT.rotated(a) * 60.0, EGG_R, EGG_DMG, "egg")


## 알이 터진 자리에 부하 둘
func _hatch(pos: Vector2) -> void:
	var g: Node = mgr.game
	var m: float = g._hp_mult()
	var kinds: Array = ["shadow", "bat"] if phase < 3 else ["bat", "slimelet"]
	for k in kinds.size():
		if mgr.active.size() >= int(g.ALIVE_CAP) + 20:
			break
		var p: Vector2 = g.clamp_arena(pos + Vector2.RIGHT.rotated(TAU * k / kinds.size()) * 10.0, 8.0)
		mgr.spawn(kinds[k], p, m)


# ---------------------------------------------------------------- 판정 연출

func _resolve_hit(kind: String, pos: Vector2, r: float) -> void:
	var g: Node = mgr.game
	match kind:
		"dash_fx":
			g.fx.ring(pos, r * 1.2, VIOLET, 0.3)
		"claw":
			g.fx.ring(pos, r * 1.2, VIOLET, 0.35)
			g.fx.shake(2.0)
		"web":
			g.fx.ring(pos, r * 1.3, Color(0.85, 0.8, 1.0), 0.35)
			add_zone(pos, r, 4.0, WEB_DPS[phase - 1], "chill", Color(0.8, 0.75, 1.0, 0.7))
		"rain":
			g.fx.ring(pos, r * 1.2, VENOM, 0.35)
			# 중독은 hit_players 의 상태이상으론 세기가 0 이라 여기서 직접 건다
			var v: float = RAIN_POISON * (g.boss_dmg_scale() if g.has_method("boss_dmg_scale") else 1.0)
			for p in alive_players():
				if p.position.distance_to(pos) <= r + p.radius:
					p.apply_status("poison", v)
		"egg":
			g.fx.ring(pos, r * 1.5, VIOLET, 0.4)
			_hatch(pos)


func _status_of(kind: String) -> String:
	return "root" if kind == "web" else ""


## 페이즈가 바뀌면 곧바로 알 주머니 (돌진 중이면 건너뛴다: wind 를 덮어쓰면 돌진 시각이 어긋난다)
func _on_phase() -> void:
	if _dash_left > 0.0:
		return
	var tgt: Node2D = mgr.game.target_for(e.pos)
	if tgt != null:
		_eggs(tgt)


func on_death(en: EnemyManager.Enemy) -> void:
	_dash_left = 0.0
	_dash_more = 0
	super(en)

