extends Weapon
## 연쇄 번개: 적 사이를 튀는 번개. 투사체 없이 즉시 맞힌다.


func base_cooldown() -> float:
	return 2.2 - level * 0.08


func bounces() -> int:
	return 2 + level + player.amount()


func fire() -> void:
	var first: EnemyManager.Enemy = game.enemies.nearest(player.position, 170.0 * player.area())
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
		var nxt: EnemyManager.Enemy = game.enemies.nearest(cur.pos, 95.0 * player.area(), seen)
		if nxt == null:
			break
		cur = nxt
	game.fx.lightning(pts)


func next_desc() -> String:
	if level == 0:
		return "가까운 적에게 떨어져 주변 적으로 튀는 번개."
	return "튕김 +1, 피해 +4"
