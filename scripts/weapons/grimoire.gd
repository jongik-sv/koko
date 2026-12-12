extends Weapon
## 금서 (공용): 룬 페이지가 날아가 가장 체력 높은 적을 쫓는다.

const TEX := preload("res://assets/sprites/items/grimoire.png")


## 2026-12-11 화면이 어지러워 발 수 절반(올림), 피해 2배 (사용자 요청)
## 원래 페이지 수 raw 를 2 로 묶던 것(dev12)을 4 로 더 묶는다 (총 피해 그대로)
## 2026-12-12 (사용자: "아직도 투사체가 많은데. 내캐릭을 찾기 힘들 정도로 많아", "너무 많으니까 시원하고 통쾌하다는 느낌보다 어지럽다는 느낌이 더 들어"):
## 적게, 세게(총 피해 그대로, Weapon.pack_*), 빠르게 날고 일찍 사라지게(사거리 그대로), 센 만큼 조금 크게
const OLD_DIV := 2.0
const DIV := 6.0
## 2026-12-12 (사용자: "금서의 속도를 느리게 한 이유가 있나?" — 처음부터 140 이었다): 빠르게, 사거리는 그대로
## (140 x 2.4초 = 336 -> 210 x 1.6초 = 336). 빨리 닿고 빨리 사라져 화면에 떠 있는 페이지도 줄어든다. 빨라진 만큼 유도도 세게
const SPEED := 210.0
const LIFE := 1.6


func base_cooldown() -> float:
	return 2.2 - level * 0.1


func raw_count() -> float:
	return float((1 + level / 3 + amount()) * aw(1, 2))


func count() -> int:
	return pack_n(raw_count(), DIV)


func shot_mult() -> float:
	return pack_mult(raw_count(), OLD_DIV, DIV)


func fire() -> void:
	var t: EnemyManager.Enemy = game.enemies.toughest_in_range(player.position, 260.0)
	if t == null:
		return
	for k in count():
		var dir: Vector2 = Vector2.UP.rotated((k - (count() - 1) * 0.5) * 0.6)
		game.projectiles.fire(TEX, player.position + Vector2(0, -16), dir * SPEED, popts({
			"dmg": dmg(14.0 + level * 5.0) * shot_mult(), "radius": 7.0, "homing": 8.0, "target": t, "pierce": aw(2, 99),
			"life": LIFE, "spin": 6.0, "scale": 0.32 * pack_scale(shot_mult()), "color": Color(1.8, 0.8, 0.8), "knock": 40.0,
		}))


func stats() -> Array:
	var s := [
		[Loc.t("피해"), dmg(14.0 + level * 5.0) * shot_mult(), ""],
		[Loc.t("페이지"), count(), Loc.t("장")],
	]
	if not awakened:
		s.append([Loc.t("관통"), 2, ""])
	s.append([Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")])
	return s


func next_desc() -> String:
	if level == 0:
		return Loc.t("룬 페이지가 날아가 가장 강한 적을 쫓아갑니다.")
	return Loc.t("피해 증가, 재사용 대기 감소") + (Loc.t(", 페이지 +⅙") if (level + 1) % 3 == 0 else "")
