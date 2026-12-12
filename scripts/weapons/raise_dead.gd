extends Weapon
## 망자 일으키기 (강령술사 시작 스킬): 해골 하수인을 불러낸다. 하수인은 가까운 적을 쫓아 벤다.


func base_cooldown() -> float:
	return (3.2 - level * 0.15) * aw(1.0, 0.6)


func max_count() -> int:
	return 2 + level / 2 + amount() + aw(0, 3) + player.minion_bonus()


func fire() -> void:
	if game.minions.count_for(player) >= max_count():
		return
	var pos: Vector2 = player.position + Vector2.RIGHT.rotated(GameRng.rng.randf() * TAU) * 24.0
	game.minions.summon(player, pos, (9.0 + level) * player.duration(), dmg(8.0 + level * 3.0), awakened)


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(8.0 + level * 3.0), ""],
		[Loc.t("수명"), (9.0 + level) * player.duration(), Loc.t("초")],
		[Loc.t("최대"), max_count(), Loc.t("마리")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("해골 하수인을 불러냅니다. 하수인은 가까운 적을 쫓아 벱니다.")
	return Loc.t("하수인 피해 +3, 수명 +1초") + (Loc.t(", 최대 수 +1") if (level + 1) % 2 == 0 else "")
