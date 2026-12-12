extends Weapon
## 귀환 칼날: 던지면 되돌아오는 칼날. 가고 오며 두 번 벤다.

const TEX := preload("res://assets/sprites/items/boomerang.png")


func base_cooldown() -> float:
	return 1.5 - level * 0.06


func count() -> int:
	return 1 + level / 3 + amount()


func fire() -> void:
	throw_from(player.position + Vector2(0, -10), 10.0 + level * 4.0, count())


func throw_from(from: Vector2, base: float, n: int) -> void:
	var targets: Array = game.enemies.nearest_n(from, 200.0, n)
	for k in n:
		var dir: Vector2 = player.facing
		if not targets.is_empty():
			var t: EnemyManager.Enemy = targets[k % targets.size()]
			dir = (t.pos - from).normalized()
		dir = dir.rotated((k - (n - 1) * 0.5) * 0.35)
		game.projectiles.fire(TEX, from, dir * 210.0, popts({
			"dmg": dmg(base), "radius": 7.0 * area(), "pierce": 99, "life": 1.4,
			"returning": true, "spin": 16.0, "scale": 0.42, "color": Color(2.0, 0.9, 1.8), "knock": 40.0,
		}))


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(10.0 + level * 4.0), ""],
		[Loc.t("칼날"), count(), Loc.t("개")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("던지면 되돌아오는 칼날. 오고 가며 두 번 벱니다.")
	return Loc.t("피해 +4, 재사용 대기 감소") + (Loc.t(", 칼날 +1") if (level + 1) % 3 == 0 else "")
