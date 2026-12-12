extends Weapon
## 빛의 방벽: 파티 전원에게 피해를 흡수하는 보호막.


func base_cooldown() -> float:
	return 10.0 - level * 0.4


func fire() -> void:
	for p: Player in game.players:
		if p.alive and p.position.distance_to(player.position) < 220.0:
			p.add_shield(12.0 + level * 5.0, 6.0 * player.duration())
			game.fx.ring(p.position, 22.0, Color(0.8, 0.9, 1.0), 0.4)


func stats() -> Array:
	return [
		[Loc.t("보호막"), 12.0 + level * 5.0, ""],
		[Loc.t("지속"), 6.0 * player.duration(), Loc.t("초")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("파티 전원에게 6초 동안 피해를 막는 보호막.")
	return Loc.t("보호막 +5, 재사용 대기 감소")
