extends Weapon
## 생명의 사슬: 체력이 가장 낮은 동료와 빛으로 이어 계속 치유한다.
## 혼자일 때는 나에게 약하게(60%) 이어지고, 가까운 적을 약한 빛으로 태운다.

var _beam := 0.0


func update(delta: float) -> void:
	var target: Player = null
	var best := 2.0
	for p: Player in game.players:
		if p.alive and p.position.distance_to(player.position) < 160.0:
			var r: float = p.hp / p.max_hp
			if r < best:
				best = r
				target = p
	if target == null:
		return
	var rate := (1.5 + level * 0.5) * (Game.AI_HEAL if player.follow != null else 1.0)
	var got: float = target.heal(rate * delta * (0.6 if target == player else 1.0), false)
	player.add_ult_charge(got * 0.2)
	_beam -= delta
	if _beam > 0.0:
		return
	_beam = 0.5
	if target != player:
		var pts: Array[Vector2] = [player.position + Vector2(0, -14), target.position + Vector2(0, -14)]
		game.fx.lightning(pts, Color(1.0, 2.4, 1.6))
	if solo():
		var e: EnemyManager.Enemy = game.enemies.nearest(player.position, 130.0 * area())
		if e != null:
			var pts: Array[Vector2] = [player.position + Vector2(0, -14), e.pos + Vector2(0, -e.radius)]
			game.fx.lightning(pts, Color(2.6, 2.2, 1.0))
			hit(e, 5.0 + level * 2.5)


func stats() -> Array:
	var rate := (1.5 + level * 0.5) * (Game.AI_HEAL if player.follow != null else 1.0)
	if solo():
		return [[Loc.t("피해"), dmg(5.0 + level * 2.5), ""], [Loc.t("치유"), rate * 0.6, Loc.t("/초")], [Loc.t("사거리"), 130.0 * area(), "px"]]
	return [[Loc.t("치유"), rate, Loc.t("/초")], [Loc.t("사거리"), 160.0, "px"]]


func next_desc() -> String:
	if level == 0:
		return Loc.t("가장 다친 동료를 계속 치유. 혼자면 가까운 적을 빛으로 태웁니다.")
	return Loc.t("초당 회복 +0.5, 빛 피해 +3")
