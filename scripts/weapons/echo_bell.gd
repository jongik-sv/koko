extends Weapon
## 메아리: 종소리가 동료에게 퍼져 동료 주변에서도 충격파가 울린다.
## 혼자일 때는 내 주변에 약한 메아리만 울린다 (피해 75%).

var _tmp: Array = []


func base_cooldown() -> float:
	return 2.6 - level * 0.08


func fire() -> void:
	var r: float = (60.0 + level * 4.0) * area()
	for p: Player in game.players:
		if not p.alive or (p == player and not solo()):
			continue
		game.fx.ring(p.position, r, Color(1.0, 0.9, 0.5), 0.3)
		game.enemies.in_radius(p.position, r, _tmp)
		for e: EnemyManager.Enemy in _tmp.duplicate():
			hit(e, (8.0 + level * 4.0) * (0.75 if solo() else 1.0), p.position, 30.0)


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg((8.0 + level * 4.0) * (0.75 if solo() else 1.0)), ""],
		[Loc.t("반경"), (60.0 + level * 4.0) * area(), "px"],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("종소리가 동료 주변에도 울립니다. 혼자면 두 번째 충격파.")
	return Loc.t("충격파 피해 +4, 범위 +4")
