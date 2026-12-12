extends Weapon
## 약화의 종: 범위 안 적이 느려지고 받는 피해가 늘어난다. 엘리트에게도 적용.

var _tick := 0.0
var _tmp: Array = []


func update(delta: float) -> void:
	var r: float = (80.0 + level * 5.0) * area()
	player.auras.append([r, Color(1.0, 0.31, 0.72)])
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.4
	game.enemies.in_radius(player.position, r, _tmp)
	for e: EnemyManager.Enemy in _tmp:
		e.slow_t = maxf(e.slow_t, 0.5)
		if e.mark_t <= 0.0:
			if e.vuln_t <= 0.0:
				e.vuln_amt = 0.0
			e.vuln_t = maxf(e.vuln_t, 0.5)
			e.vuln_amt = maxf(e.vuln_amt, 0.15 + level * 0.03)


func stats() -> Array:
	return [
		[Loc.t("약화"), 0.15 + level * 0.03, "%"],
		[Loc.t("반경"), (80.0 + level * 5.0) * area(), "px"],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("범위 안 적이 느려지고 받는 피해가 15% 늘어납니다.")
	return Loc.t("약화 +3%, 범위 +5")
