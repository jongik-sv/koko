extends Weapon
## 전투의 종 (종지기 시작 스킬): 저절로 울린다. 오라 안 아군 공격 속도 증가, 종이 울릴 때마다 충격파.
## 오라는 늘 발밑에 금빛 고리로 보이고(참가자 화면에도), 버프를 받는 동료 발밑엔 작은 금빛 고리가 1초마다 반짝인다.
## 혼자일 때 보정: 공격 속도 버프 1.5배, 충격파 피해 1.5배. 패시브 울림(아군 1명당 공격력 +10%)도 여기서 처리한다.

const GOLD := Color(1.0, 0.79, 0.29)

var _ring := 1.0
var _mark := 0.0
var _tmp: Array = []


func radius() -> float:
	return (55.0 + level * 2.5) * area() # 2026-12-08 범위 반으로 (사용자 요청)


func update(delta: float) -> void:
	var r := radius()
	var alone := solo()
	var mult := 1.5 if alone else 1.0
	var inside := 0
	_mark -= delta
	var mark := _mark <= 0.0
	if mark:
		_mark = 1.0
	for p: Player in game.players:
		if p.alive and p.position.distance_to(player.position) <= r:
			inside += 1
			p.apply_buff("battle_bell", 0.3, {"haste": (0.2 + level * 0.03) * mult})
	player.apply_buff("resonance", 0.3, {"might": 0.1 * inside})
	player.auras.append([r, GOLD, true]) # true: 버프 오라 (동료 화면에도 보인다)
	_ring -= delta
	if _ring <= 0.0:
		_ring = 2.2 * cd_mult() * aw(1.0, 0.5)
		game.fx.ring(player.position, r, GOLD, 0.35)
		game.enemies.in_radius(player.position, r, _tmp)
		for e: EnemyManager.Enemy in _tmp.duplicate():
			hit(e, (9.0 + level * 3.5) * (1.5 if alone else 1.0), player.position, 40.0)


func stats() -> Array:
	var alone := solo()
	return [
		[Loc.t("피해"), dmg((9.0 + level * 3.5) * (1.5 if alone else 1.0)), ""],
		[Loc.t("공속"), (0.2 + level * 0.03) * (1.5 if alone else 1.0), "%"],
		[Loc.t("반경"), radius(), "px"],
		[Loc.t("간격"), 2.2 * cd_mult() * aw(1.0, 0.5), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("저절로 울리는 오라. 안의 아군 공격 속도 +20%, 종이 울리면 충격파.")
	return Loc.t("공격 속도 +3%, 충격파 피해 +3.5, 범위 +2.5")
