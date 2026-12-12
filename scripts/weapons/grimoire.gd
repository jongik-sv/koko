extends Weapon
## 금서 (공용): 룬 페이지가 날아가 가장 체력 높은 적을 쫓는다.

const TEX := preload("res://assets/sprites/items/grimoire.png")


## 2026-12-11 화면이 어지러워 발 수 절반(올림), 피해 2배 (사용자 요청)
const SHOT_DMG := 2.0


func base_cooldown() -> float:
	return 2.2 - level * 0.1


func count() -> int:
	return ceili((1 + level / 3 + amount()) * aw(1, 2) / 2.0)


func fire() -> void:
	var t: EnemyManager.Enemy = game.enemies.toughest_in_range(player.position, 260.0)
	if t == null:
		return
	for k in count():
		var dir: Vector2 = Vector2.UP.rotated((k - (count() - 1) * 0.5) * 0.6)
		game.projectiles.fire(TEX, player.position + Vector2(0, -16), dir * 140.0, popts({
			"dmg": dmg(14.0 + level * 5.0) * SHOT_DMG, "radius": 7.0, "homing": 5.0, "target": t, "pierce": aw(2, 99),
			"life": 2.4, "spin": 6.0, "scale": 0.32, "color": Color(1.8, 0.8, 0.8), "knock": 40.0,
		}))


func stats() -> Array:
	var s := [
		[Loc.t("피해"), dmg(14.0 + level * 5.0) * SHOT_DMG, ""],
		[Loc.t("페이지"), count(), Loc.t("장")],
	]
	if not awakened:
		s.append([Loc.t("관통"), 2, ""])
	s.append([Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")])
	return s


func next_desc() -> String:
	if level == 0:
		return Loc.t("룬 페이지가 날아가 가장 강한 적을 쫓아갑니다.")
	return Loc.t("피해 +10, 재사용 대기 감소") + (Loc.t(", 페이지 +½") if (level + 1) % 3 == 0 else "")
