extends Weapon
## 치유의 고동 (등불 사제 시작 스킬): 빛의 파동이 아군을 치유하고 적에게 피해를 준다.

var _tmp: Array = []


func base_cooldown() -> float:
	return (4.0 - level * 0.15) * aw(1.0, 0.5)


func fire() -> void:
	var r: float = (80.0 + level * 4.0) * player.area()
	var c := Color(0.49, 1.0, 0.77)
	game.fx.ring(player.position, r, c, 0.45)
	for p: Player in game.players:
		if p.alive and p.position.distance_to(player.position) <= r:
			# 힐러는 자기 자신을 잘 치유하지 못한다 (자기 치유 60%)
			var got: float = p.heal((5.0 + level * 2.0) * (0.6 if p == player else 1.0))
			player.add_ult_charge(got * 0.2)
	game.enemies.in_radius(player.position, r, _tmp)
	for e: EnemyManager.Enemy in _tmp.duplicate():
		hit(e, 10.0 + level * 4.0, player.position, 40.0)


func next_desc() -> String:
	if level == 0:
		return "빛의 파동: 아군 회복, 적에게 피해. 언데드는 더 아파합니다."
	return "회복 +2, 피해 +5, 범위 증가"
