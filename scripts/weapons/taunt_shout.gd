extends Weapon
## 도발의 함성: 주변 적이 나를 노리게 만들고 잠시 단단해진다.

var _tmp: Array = []


func base_cooldown() -> float:
	return 5.0 - level * 0.2


func fire() -> void:
	var r: float = (150.0 + level * 10.0) * area()
	var t: float = (2.0 + level * 0.2) * player.duration()
	player.taunt_t = t
	player.taunt_r = r
	player.apply_buff("taunt", t, {"armor": 0.1 + level * 0.02})
	game.fx.ring(player.position, r * 0.5, Color(1.0, 0.4, 0.4), 0.35)
	game.enemies.in_radius(player.position, r * 0.4, _tmp)
	for e: EnemyManager.Enemy in _tmp.duplicate():
		hit(e, 12.0 + level * 5.0, player.position, 60.0)


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(12.0 + level * 5.0), ""],
		[Loc.t("방어"), 0.1 + level * 0.02, "%"],
		[Loc.t("도발 범위"), (150.0 + level * 10.0) * area(), "px"],
		[Loc.t("지속"), (2.0 + level * 0.2) * player.duration(), Loc.t("초")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("주변 적의 공격 대상을 나로 바꾸고 방어가 오릅니다.")
	return Loc.t("도발 범위·지속시간 증가, 방어 +2%")
