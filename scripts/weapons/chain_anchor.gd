extends Weapon
## 사슬 닻 (보루 기사 시작 스킬): 바라보는 쪽 반원을 휩쓸어 적을 끌어당긴 뒤 내려찍는다.

var _tmp: Array = []


func base_cooldown() -> float:
	return 1.35 - level * 0.05


func fire() -> void:
	var r: float = (54.0 + level * 3.0) * area() * aw(1.0, 1.3)
	var c: Vector2 = player.position + Vector2(0, -8)
	# 가장 가까운 적 쪽으로 휘두른다 (도망치며 싸워도 헛치지 않게)
	var near: EnemyManager.Enemy = game.enemies.nearest(c, r * 2.5)
	var dir: Vector2 = player.facing if near == null else (near.pos - c).normalized()
	game.fx.arc_slash(c, dir, r, player.cdef.color)
	if awakened:
		game.fx.arc_slash(c, -dir, r, player.cdef.color)
	game.enemies.in_radius(c, r, _tmp)
	for e: EnemyManager.Enemy in _tmp.duplicate():
		var to: Vector2 = e.pos - c
		if not awakened and to.length() > 6.0 and absf(dir.angle_to(to)) > 1.45:
			continue
		if not e.elite:
			e.knock += -to.normalized() * 90.0
		hit(e, 26.0 + level * 9.0)


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(26.0 + level * 9.0), ""],
		[Loc.t("범위"), (54.0 + level * 3.0) * area() * aw(1.0, 1.3), "px"],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("앞쪽 반원을 사슬 닻으로 휩쓸어 적을 끌어당깁니다.")
	return Loc.t("피해 +9, 범위 +3, 재사용 대기 감소")
