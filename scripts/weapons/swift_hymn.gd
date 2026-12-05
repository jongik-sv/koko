extends Weapon
## 질주의 찬가: 오라 안 아군 이동 속도와 보석 흡수 범위 증가.


func update(_delta: float) -> void:
	var r: float = (76.0 + level * 4.0) * player.area()
	var mult := 1.25 if solo() else 1.0
	for p: Player in game.players:
		if p.alive and p.position.distance_to(player.position) <= r:
			p.apply_buff("hymn", 0.3, {"speed": (0.1 + level * 0.02) * mult, "magnet": (0.3 + level * 0.05) * mult})
	player.auras.append([r, Color(0.25, 0.89, 1.0)])


func next_desc() -> String:
	if level == 0:
		return "오라 안 아군 이동 속도 +10%, 보석 흡수 범위 +30%."
	return "이동 속도 +2%, 흡수 범위 +5%"
