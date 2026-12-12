extends Weapon
## 방패 돌진: 움직이는 방향으로 짧게 돌진해 적을 밀어낸다. 멈춰 있으면 쓰지 않는다.
## 한 방향으로 RUN_DIST 이상 쭉 달릴 때만 돌진한다 (2026-12-07, 사용자: "천천히 갈 때는 돌격하지 않게, 일정 거리를 쭉 이동할 때부터").
## 쓰러진 동료 가까이에서는 돌진하지 않는다 (일으키러 갔다가 자꾸 지나쳐 버림).
const RUN_DIST := 90.0 # 기사 이동 속도 68 기준 약 1.3초
const RUN_DOT := 0.9 # 이 각도(약 25도) 안에서만 같은 방향으로 본다
const NEAR_DOWNED := 70.0

var _hit := {}
var _tmp: Array = []
var _run := 0.0 # 한 방향으로 쭉 달린 거리
var _run_dir := Vector2.ZERO
var _last_pos := Vector2.INF


func base_cooldown() -> float:
	return 3.6 - level * 0.15


func update(delta: float) -> void:
	if player.dash_t > 0.0:
		game.enemies.in_radius(player.position, 20.0 * area(), _tmp)
		for e: EnemyManager.Enemy in _tmp.duplicate():
			if not _hit.has(e.id):
				_hit[e.id] = true
				hit(e, 22.0 + level * 8.0, player.position - player.dash_vel.normalized() * 8.0, 170.0)
	_track_run()
	_t -= delta
	if _t <= 0.0:
		if _run < RUN_DIST or _near_downed():
			_t = 0.2
			return
		_t = base_cooldown() * cd_mult()
		_hit.clear()
		player.dash(player.move_dir, 60.0 + level * 5.0, 0.18)
		game.fx.ring(player.position, 20.0, player.cdef.color, 0.25)
		_run = 0.0 # 돌진 뒤에는 다시 쭉 달려야 한다


## 같은 방향으로 거의 다 기울여 움직인 거리를 잰다. 멈추거나, 살살 가거나, 방향을 꺾으면 처음부터
func _track_run() -> void:
	var pos: Vector2 = player.position
	var moved := 0.0 if _last_pos == Vector2.INF else pos.distance_to(_last_pos)
	_last_pos = pos
	var md: Vector2 = player.move_dir
	if player.dash_t > 0.0:
		return
	if md.length_squared() < 0.6 or moved <= 0.0:
		_run = 0.0
		return
	var d: Vector2 = md.normalized()
	if _run_dir == Vector2.ZERO or d.dot(_run_dir) < RUN_DOT:
		_run = 0.0
		_run_dir = d
	_run += moved


func _near_downed() -> bool:
	for p: Player in game.players:
		if p != player and p.downed and p.position.distance_to(player.position) < NEAR_DOWNED + 60.0 + level * 5.0:
			return true
	return false


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(22.0 + level * 8.0), ""],
		[Loc.t("거리"), 60.0 + level * 5.0, "px"],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("한 방향으로 쭉 달리면 그쪽으로 돌진해 적을 밀어내고 길을 엽니다.")
	return Loc.t("피해 +8, 거리 +5, 재사용 대기 감소")
