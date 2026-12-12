extends Weapon
## 정화: 주변 적을 빛으로 밀어내고 피해를 준다. (적 투사체가 생기면 함께 지운다)

var _tmp: Array = []


func base_cooldown() -> float:
	return 3.5 - level * 0.12


func fire() -> void:
	var r: float = (50.0 + level * 3.0) * area()
	game.fx.ring(player.position, r, Color(1.0, 1.0, 0.9), 0.3)
	game.enemies.in_radius(player.position, r, _tmp)
	for e: EnemyManager.Enemy in _tmp.duplicate():
		hit(e, 6.0 + level * 3.0, player.position, 200.0)
	if game.has_method("clear_enemy_shots"):
		game.clear_enemy_shots(player.position, r)
	# 범위 안 아군의 상태이상을 지운다
	for p in game.players:
		if p.alive and p.position.distance_to(player.position) <= r:
			p.cleanse()


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(6.0 + level * 3.0), ""],
		[Loc.t("반경"), (50.0 + level * 3.0) * area(), "px"],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("주변 적을 빛으로 밀어내고 피해를 줍니다.")
	return Loc.t("피해 +3, 범위 +3, 재사용 대기 감소")
