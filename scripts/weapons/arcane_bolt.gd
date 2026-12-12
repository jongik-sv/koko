extends Weapon
## 비전 화살: 가까운 적에게 유도되는 시안색 화살. 마법사 시작 스킬.

const TEX := preload("res://assets/sprites/fx/magic_missile_0.png")


## 2026-12-11 화면이 어지러워 발 수 1/3(올림), 피해 3배 (사용자 요청: 절반도 많음)
const SHOT_DMG := 3.0


func base_cooldown() -> float:
	return 1.15 - level * 0.05


func count() -> int:
	return ceili((1 + level / 2 + amount()) * aw(1, 2) / 3.0)


func fire() -> void:
	var targets: Array = game.enemies.nearest_n(player.position, 230.0, count())
	if targets.is_empty():
		return
	for k in count():
		var t: EnemyManager.Enemy = targets[k % targets.size()]
		var dir: Vector2 = (t.pos - player.position).normalized().rotated((k - count() * 0.5) * 0.25)
		game.projectiles.fire(TEX, player.position + Vector2(0, -12), dir * 190.0, popts({
			"dmg": dmg(8.0 + level * 3.0) * SHOT_DMG, "radius": 5.0 * area(), "homing": 7.0,
			"target": t, "pierce": aw(1 if level >= 8 else 0, 3), "life": 1.6 * player.duration(),
			"scale": 0.38, "color": Color(1.4, 2.2, 2.6), "knock": 50.0,
		}))


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(8.0 + level * 3.0) * SHOT_DMG, ""],
		[Loc.t("화살"), count(), Loc.t("개")],
		[Loc.t("관통"), aw(1 if level >= 8 else 0, 3), ""],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	match level:
		0: return Loc.t("가장 가까운 적을 쫓아가는 비전 화살을 쏩니다.")
		7: return Loc.t("화살이 적 1명을 관통합니다.")
		_: return Loc.t("피해 +9, 재사용 대기 감소") + (Loc.t(", 화살 +⅓") if (level + 1) % 2 == 0 else "")
