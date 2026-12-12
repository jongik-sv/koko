extends Weapon
## 화염구: 적에 닿으면 폭발해 범위 피해와 화상.

const TEX := preload("res://assets/sprites/fx/fireball.png")


## 2026-12-11 화면이 어지러워 발 수 절반(올림), 피해 2배 (사용자 요청)
const SHOT_DMG := 2.0


func base_cooldown() -> float:
	return 2.6 - level * 0.12


func count() -> int:
	return ceili((1 + (1 if level >= 4 else 0) + (1 if level >= 7 else 0) + amount()) / 2.0)


func fire() -> void:
	for k in count():
		var t: EnemyManager.Enemy = game.enemies.random_in_range(player.position, 240.0)
		var dir: Vector2 = player.facing if t == null else (t.pos - player.position).normalized()
		dir = dir.rotated((k - (count() - 1) * 0.5) * 0.3)
		game.projectiles.fire(TEX, player.position + Vector2(0, -12), dir * 150.0, popts({
			"dmg": dmg(16.0 + level * 5.0) * SHOT_DMG, "radius": 7.0, "explode_r": (12.0 + level * 1.0) * area(), # 2026-12-08 폭발 범위 반으로 (사용자 요청)
			"burn_dps": dmg(3.0 + level * 1.5) * SHOT_DMG, "life": 1.8, "scale": 0.42,
			"color": Color(2.0, 1.4, 1.0), "knock": 90.0,
		}))


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(16.0 + level * 5.0) * SHOT_DMG, ""],
		[Loc.t("화상"), dmg(3.0 + level * 1.5) * SHOT_DMG, Loc.t("/초")],
		[Loc.t("폭발 반경"), (12.0 + level * 1.0) * area(), "px"],
		[Loc.t("화염구"), count(), Loc.t("개")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	match level:
		0: return Loc.t("닿으면 폭발하는 화염구. 맞은 적은 불에 탑니다.")
		3, 6: return Loc.t("화염구 +½, 피해와 폭발 범위 증가")
		_: return Loc.t("피해 +10, 폭발 범위 +1, 화상 강화")
