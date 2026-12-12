extends Weapon
## 서리 창: 이동 방향으로 관통하는 얼음 파편. 맞은 적을 느리게 만든다.

const TEX := preload("res://assets/sprites/fx/ice_shard_1.png")


## 2026-12-11 화면이 어지러워 발 수 절반(올림), 피해 2배 (사용자 요청)
## 2026-12-12 (사용자: "아직도 투사체가 많은데. 내캐릭을 찾기 힘들 정도로 많아", "너무 많으니까 시원하고 통쾌하다는 느낌보다 어지럽다는 느낌이 더 들어"):
## 적게, 세게(총 피해 그대로, Weapon.pack_*), 빠르게 날고 일찍 사라지게(사거리 그대로), 센 만큼 조금 크게
const OLD_DIV := 2.0
const DIV := 4.0
const SPEED := 320.0
const LIFE := 1.0


func base_cooldown() -> float:
	return 1.7 - level * 0.07


func raw_count() -> float:
	return float(1 + level / 3 + amount())


func count() -> int:
	return pack_n(raw_count(), DIV)


func shot_mult() -> float:
	return pack_mult(raw_count(), OLD_DIV, DIV)


func fire() -> void:
	var dir: Vector2 = player.facing
	for k in count():
		var d := dir.rotated((k - (count() - 1) * 0.5) * 0.18)
		game.projectiles.fire(TEX, player.position + Vector2(0, -10), d * SPEED, popts({
			"dmg": dmg(11.0 + level * 3.0) * shot_mult(), "radius": 6.0 * area(), "pierce": 3 + level / 2,
			"slow": 1.5 * player.duration(), "life": LIFE, "scale": 0.4 * pack_scale(shot_mult()),
			"color": Color(1.3, 1.8, 2.4), "knock": 30.0,
		}))


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(11.0 + level * 3.0) * shot_mult(), ""],
		[Loc.t("둔화"), 1.5 * player.duration(), Loc.t("초")],
		[Loc.t("창"), count(), Loc.t("개")],
		[Loc.t("관통"), 3 + level / 2, ""],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("바라보는 방향으로 관통하는 얼음 창. 맞은 적이 느려집니다.")
	return Loc.t("피해 증가, 관통 증가") + (Loc.t(", 창 +¼") if (level + 1) % 3 == 0 else "")
