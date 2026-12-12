extends Weapon
## 뼈 창: 가장 많은 적이 몰린 쪽으로 길게 관통하는 뼈 창.

const TEX := preload("res://assets/sprites/fx/ice_shard_1.png")


func base_cooldown() -> float:
	return 1.9 - level * 0.08


func count() -> int:
	return 1 + level / 3 + amount()


func fire() -> void:
	var t: EnemyManager.Enemy = game.enemies.nearest(player.position, 220.0)
	var dir: Vector2 = player.facing if t == null else (t.pos - player.position).normalized()
	for k in count():
		var d := dir.rotated((k - (count() - 1) * 0.5) * 0.14)
		game.projectiles.fire(TEX, player.position + Vector2(0, -10), d * 260.0, popts({
			"dmg": dmg(14.0 + level * 4.0), "radius": 6.0 * area(), "pierce": 99,
			"life": 1.1, "scale": 0.48, "color": Color(1.8, 2.2, 1.4), "knock": 20.0,
		}))


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(14.0 + level * 4.0), ""],
		[Loc.t("창"), count(), Loc.t("개")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("적 무리를 꿰뚫는 뼈 창을 던집니다. 끝없이 관통합니다.")
	return Loc.t("피해 +4, 재사용 대기 감소") + (Loc.t(", 창 +1") if (level + 1) % 3 == 0 else "")
