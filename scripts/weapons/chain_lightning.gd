extends Weapon
## 연쇄 번개: 적 사이를 튀는 번개. 투사체 없이 즉시 맞힌다.


func base_cooldown() -> float:
	return 2.2 - level * 0.08


func bounces() -> int:
	return 2 + level + amount()


func fire() -> void:
	var first: EnemyManager.Enemy = game.enemies.nearest(player.position, 170.0 * area())
	if first == null:
		return
	var pts: Array[Vector2] = [player.position + Vector2(0, -14)]
	var seen := {}
	var cur := first
	for k in bounces():
		seen[cur.id] = true
		pts.append(cur.pos + Vector2(0, -cur.radius))
		hit(cur, 12.0 + level * 4.0)
		game.fx.hit_spark(cur.pos + Vector2(0, -cur.radius))
		var nxt: EnemyManager.Enemy = game.enemies.nearest(cur.pos, 95.0 * area(), seen)
		if nxt == null:
			break
		cur = nxt
	game.fx.lightning(pts)


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(12.0 + level * 4.0), ""],
		[Loc.t("튕김"), bounces(), Loc.t("회")],
		[Loc.t("사거리"), 170.0 * area(), "px"],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("가까운 적에게 떨어져 주변 적으로 튀는 번개.")
	return Loc.t("튕김 +1, 피해 +4")
