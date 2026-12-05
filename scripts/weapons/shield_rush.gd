extends Weapon
## 방패 돌진: 움직이는 방향으로 짧게 돌진해 적을 밀어낸다. 멈춰 있으면 쓰지 않는다.

var _hit := {}
var _tmp: Array = []


func base_cooldown() -> float:
	return 3.6 - level * 0.15


func update(delta: float) -> void:
	if player.dash_t > 0.0:
		game.enemies.in_radius(player.position, 14.0 * player.area(), _tmp)
		for e: EnemyManager.Enemy in _tmp.duplicate():
			if not _hit.has(e.id):
				_hit[e.id] = true
				hit(e, 12.0 + level * 5.0, player.position - player.dash_vel.normalized() * 8.0, 170.0)
	_t -= delta
	if _t <= 0.0:
		if player.move_dir.length_squared() < 0.04:
			_t = 0.2
			return
		_t = base_cooldown() * player.cooldown_mult()
		_hit.clear()
		player.dash(player.move_dir, 60.0 + level * 5.0, 0.18)
		game.fx.ring(player.position, 20.0, player.cdef.color, 0.25)


func next_desc() -> String:
	if level == 0:
		return "이동 방향으로 돌진해 적을 밀어내고 길을 엽니다."
	return "피해 +5, 거리 +5, 재사용 대기 감소"
