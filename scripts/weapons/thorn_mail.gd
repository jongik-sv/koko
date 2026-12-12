extends Weapon
## 가시 갑주: 근접한 적에게 받은 피해 일부를 되돌린다. 혼자일 때 반사 +50%.

var _pulse := 1.5
var _tmp: Array = []


func update(delta: float) -> void:
	player.thorns = (0.5 + level * 0.15) * (1.5 if solo() else 1.0)
	_pulse -= delta
	if _pulse <= 0.0:
		_pulse = 1.5
		var r: float = 36.0 * area()
		game.enemies.in_radius(player.position, r, _tmp)
		for e: EnemyManager.Enemy in _tmp.duplicate():
			hit(e, 8.0 + level * 4.0, player.position, 50.0)


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(8.0 + level * 4.0), ""],
		[Loc.t("반사"), (0.5 + level * 0.15) * (1.5 if solo() else 1.0), "%"],
		[Loc.t("반경"), 36.0 * area(), "px"],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("부딪힌 적에게 받은 피해를 되돌리고, 주기적으로 가시를 세웁니다.")
	return Loc.t("반사 피해 +15%, 가시 피해 +4")
