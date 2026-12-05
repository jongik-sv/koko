extends Weapon
## 전투의 종 (종지기 시작 스킬): 오라 안 아군 공격 속도 증가, 종이 울릴 때마다 충격파.
## 지원 직업이라 혼자서는 조금 약하다 (혼자 보정은 오라 +25% 정도만). 패시브 울림도 여기서 처리한다.

var _ring := 1.0
var _tmp: Array = []


func radius() -> float:
	return (70.0 + level * 4.0) * player.area()


func update(delta: float) -> void:
	var r := radius()
	var mult := 1.25 if solo() else 1.0
	var inside := 0
	for p: Player in game.players:
		if p.alive and p.position.distance_to(player.position) <= r:
			inside += 1
			p.apply_buff("battle_bell", 0.3, {"haste": (0.2 + level * 0.03) * mult})
	player.apply_buff("resonance", 0.3, {"might": 0.1 * inside})
	player.auras.append([r, Color(1.0, 0.79, 0.29)])
	_ring -= delta
	if _ring <= 0.0:
		_ring = 2.2 * player.cooldown_mult() * aw(1.0, 0.5)
		game.fx.ring(player.position, r, Color(1.0, 0.79, 0.29), 0.35)
		game.enemies.in_radius(player.position, r, _tmp)
		for e: EnemyManager.Enemy in _tmp.duplicate():
			hit(e, (9.0 + level * 3.5), player.position, 40.0)


func next_desc() -> String:
	if level == 0:
		return "오라 안 아군 공격 속도 +20%. 종이 울리면 충격파."
	return "공격 속도 +3%, 충격파 피해 +4, 범위 증가"
