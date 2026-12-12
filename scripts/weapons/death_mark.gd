extends Weapon
## 죽음의 표식: 가장 강한 적에게 표식. 표식 대상은 모든 아군에게 피해를 더 받는다.


func base_cooldown() -> float:
	return 6.0 - level * 0.3


func fire() -> void:
	var n := 1 + level / 3
	var marked := {}
	for k in n:
		var best: EnemyManager.Enemy = null
		for e: EnemyManager.Enemy in game.enemies.active:
			if e.alive and not marked.has(e.id) and e.pos.distance_to(player.position) < 260.0:
				if best == null or e.hp > best.hp:
					best = e
		if best == null:
			return
		marked[best.id] = true
		best.mark_t = 6.0 * player.duration()
		best.vuln_t = best.mark_t
		best.vuln_amt = 0.15 + level * 0.03
		game.fx.ring(best.pos + Vector2(0, -best.radius), 18.0, player.cdef.color, 0.4)


func stats() -> Array:
	return [
		[Loc.t("약화"), 0.15 + level * 0.03, "%"],
		[Loc.t("지속"), 6.0 * player.duration(), Loc.t("초")],
		[Loc.t("대상"), 1 + level / 3, Loc.t("명")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("가장 강한 적에게 표식. 표식 대상은 피해를 15% 더 받습니다.")
	return Loc.t("받는 피해 +3%, 재사용 대기 감소") + (Loc.t(", 표식 대상 +1") if (level + 1) % 3 == 0 else "")
