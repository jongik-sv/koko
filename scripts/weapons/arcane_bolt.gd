extends Weapon
## 비전 화살: 가까운 적에게 유도되는 시안색 화살. 마법사 시작 스킬.

const TEX := preload("res://assets/sprites/fx/magic_missile_0.png")


## 2026-12-11 화면이 어지러워 발 수 1/3(올림), 피해 3배 (사용자 요청: 절반도 많음)
## 원래 화살 수 raw 를 3 으로 묶던 것(dev12)을 6 으로 더 묶는다 (총 피해 그대로)
## 2026-12-12 (사용자: "아직도 투사체가 많은데. 내캐릭을 찾기 힘들 정도로 많아", "너무 많으니까 시원하고 통쾌하다는 느낌보다 어지럽다는 느낌이 더 들어"):
## 적게, 세게(총 피해 그대로, Weapon.pack_*), 빠르게 날고 일찍 사라지게(사거리 그대로), 센 만큼 조금 크게
const OLD_DIV := 3.0
const DIV := 9.0
const SPEED := 270.0
const LIFE := 1.1


func base_cooldown() -> float:
	return 1.15 - level * 0.05


func raw_count() -> float:
	return float((1 + level / 2 + amount()) * aw(1, 2))


func count() -> int:
	return pack_n(raw_count(), DIV)


func shot_mult() -> float:
	return pack_mult(raw_count(), OLD_DIV, DIV)


func fire() -> void:
	var targets: Array = game.enemies.nearest_n(player.position, 230.0, count())
	if targets.is_empty():
		return
	for k in count():
		var t: EnemyManager.Enemy = targets[k % targets.size()]
		var dir: Vector2 = (t.pos - player.position).normalized().rotated((k - count() * 0.5) * 0.25)
		game.projectiles.fire(TEX, player.position + Vector2(0, -12), dir * SPEED, popts({
			"dmg": dmg(8.0 + level * 3.0) * shot_mult(), "radius": 5.0 * area(), "homing": 7.0,
			"target": t, "pierce": aw(1 if level >= 8 else 0, 3), "life": LIFE * player.duration(),
			"scale": 0.38 * pack_scale(shot_mult()), "color": Color(1.4, 2.2, 2.6), "knock": 50.0,
		}))


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(8.0 + level * 3.0) * shot_mult(), ""],
		[Loc.t("화살"), count(), Loc.t("개")],
		[Loc.t("관통"), aw(1 if level >= 8 else 0, 3), ""],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	match level:
		0: return Loc.t("가장 가까운 적을 쫓아가는 비전 화살을 쏩니다.")
		7: return Loc.t("화살이 적 1명을 관통합니다.")
		_: return Loc.t("피해 증가, 재사용 대기 감소") + (Loc.t(", 화살 +⅑") if (level + 1) % 2 == 0 else "")
