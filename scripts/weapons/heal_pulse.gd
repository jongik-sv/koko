extends Weapon
## 치유의 고동 (등불 사제 시작 스킬): 저절로 빛의 파동을 내보내 넓은 범위의 아군(나 포함)을 치유하고,
## 가까운 적에게는 피해를 준다. 누군가 체력 70% 아래면 고동이 두 배 빨리 뛴다.
## 회복량 = 고정량 + 대상 최대 체력의 일정 비율. 혼자일 때는 자기 치유 100%, 동료가 있으면 80%.

const HURT_RATIO := 0.7 # 이 비율 아래인 아군이 있으면 서두른다

var _tmp: Array = []


func base_cooldown() -> float:
	return (4.0 - level * 0.15) * aw(1.0, 0.5)


## 치유가 닿는 거리 (피해 고리보다 훨씬 넓다)
func heal_reach() -> float:
	return (190.0 + level * 8.0) * area()


## 피해 고리 반지름
func hit_radius() -> float:
	return (80.0 + level * 4.0) * area()


func _need_heal() -> bool:
	var reach := heal_reach()
	for p: Player in game.players:
		if p.alive and p.hp < p.max_hp * HURT_RATIO and p.position.distance_to(player.position) <= reach:
			return true
	return false


func update(delta: float) -> void:
	# 다친 아군이 있으면 시간이 두 배로 흐른다 (이미 돌고 있는 대기도 바로 빨라짐)
	_t -= delta * (2.0 if _need_heal() else 1.0)
	if _t <= 0.0:
		_t = base_cooldown() * cd_mult()
		fire()
		player.on_cast(id)


func fire() -> void:
	var reach := heal_reach()
	var r := hit_radius()
	var c := Color(0.49, 1.0, 0.77)
	game.fx.ring(player.position, r, c, 0.45)
	# 새 화풍 치유 고리 (그림 고리 지름 약 42px, 땅이 칸 아래쪽 69%)
	var hs := clampf(r * 2.0 / 42.0, 1.0, 2.4)
	game.fx.play("heal_pulse", player.position, hs, Color(1.1, 1.2, 1.1), 11.0, true, 0.0, 14.0 * hs)
	var healed := 0
	for p: Player in game.players:
		if not p.alive or p.position.distance_to(player.position) > reach:
			continue
		var amt := (3.0 + level * 1.5) + p.max_hp * (0.03 + level * 0.005)
		if p == player:
			amt *= 1.0 if solo() else 0.8
		if player.follow != null:
			amt *= Game.AI_HEAL # AI 파티원 치유는 약하게
		var got: float = p.heal(amt)
		if got < 1.0:
			continue
		healed += 1
		player.add_ult_charge(got * 0.2)
		# 치유받은 자리에 초록 빛 고리, 동료에게는 빛줄기
		game.fx.ring(p.position + Vector2(0, -10), 20.0, Color(0.6, 1.0, 0.75), 0.4)
		game.fx.play("heal_get", p.position, 0.75, Color(1.1, 1.2, 1.1), 12.0, true, 0.0, 14.0)
		if p != player:
			var pts: Array[Vector2] = [player.position + Vector2(0, -14), p.position + Vector2(0, -14)]
			game.fx.lightning(pts, Color(1.0, 2.4, 1.6))
	if healed > 0 and r < reach * 0.9:
		# 치유가 닿는 범위도 옅게 보여 준다
		game.fx.ring_buff(player.position, reach, Color(0.4, 0.9, 0.6), 0.35)
	game.enemies.in_radius(player.position, r, _tmp)
	for e: EnemyManager.Enemy in _tmp.duplicate():
		hit(e, 10.0 + level * 4.0, player.position, 40.0)


func stats() -> Array:
	var k: float = Game.AI_HEAL if player.follow != null else 1.0
	return [
		[Loc.t("피해"), dmg(10.0 + level * 4.0), ""],
		[Loc.t("치유"), (3.0 + level * 1.5) * k, ""],
		[Loc.t("체력비례"), (0.03 + level * 0.005) * k, "%"],
		[Loc.t("치유 범위"), heal_reach(), "px"],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("저절로 넓은 범위의 아군과 나를 치유합니다. 다친 아군이 있으면 두 배 빨리. 가까운 적은 빛으로 태웁니다.")
	return Loc.t("회복 +1.5 (+최대 체력 0.5%), 치유 범위 증가, 피해 +4")
