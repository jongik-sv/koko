extends Weapon
## 질주의 찬가: 오라 안 아군 이동 속도와 보석 흡수 범위 증가.


func update(_delta: float) -> void:
	var r: float = (38.0 + level * 2.0) * area() # 2026-12-08 범위 반으로 (사용자 요청)
	var mult := 1.25 if solo() else 1.0
	for p: Player in game.players:
		if p.alive and p.position.distance_to(player.position) <= r:
			p.apply_buff("hymn", 0.3, {"speed": (0.1 + level * 0.02) * mult, "magnet": (0.3 + level * 0.05) * mult})
	player.auras.append([r, Color(0.25, 0.89, 1.0), true]) # true: 버프 오라 (동료 화면에도 보인다)


func stats() -> Array:
	var mult := 1.25 if solo() else 1.0
	return [
		[Loc.t("이속"), (0.1 + level * 0.02) * mult, "%"],
		[Loc.t("흡수 범위"), (0.3 + level * 0.05) * mult, "%"],
		[Loc.t("반경"), (38.0 + level * 2.0) * area(), "px"],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("오라 안 아군 이동 속도 +10%, 보석 흡수 범위 +30%.")
	return Loc.t("이동 속도 +2%, 흡수 범위 +5%")
