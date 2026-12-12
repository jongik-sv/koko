extends Weapon
## 시체 폭발: 최근 쓰러진 적의 자리를 골라 터뜨린다.

const MAX_CORPSES := 24

var _corpses: Array[Vector2] = []
var _tmp: Array = []


func setup(p: Node2D, g: Node) -> void:
	super.setup(p, g)
	if g != null: # 메뉴 스킬 트리(게임 밖)에서는 game 이 없다
		g.enemies.enemy_killed.connect(_on_killed)


func _on_killed(pos: Vector2, _kind: String, _xp: int, _elite: bool) -> void:
	if not is_instance_valid(player) or pos.distance_squared_to(player.position) > 260.0 * 260.0:
		return
	_corpses.append(pos)
	if _corpses.size() > MAX_CORPSES:
		_corpses.remove_at(0)


func base_cooldown() -> float:
	return 2.4 - level * 0.1


func fire() -> void:
	var n := mini(1 + level / 2 + amount(), _corpses.size())
	var r: float = (12.0 + level * 1.0) * area() # 2026-12-08 화염구와 같은 폭발 범위로 (사용자 요청, 예전 30+3×레벨)
	for k in n:
		var pos: Vector2 = _corpses.pop_back()
		game.fx.explosion(pos, r)
		game.fx.ring(pos, r, Color(0.5, 1.0, 0.4), 0.3)
		game.enemies.in_radius(pos, r, _tmp)
		for e: EnemyManager.Enemy in _tmp.duplicate():
			hit(e, 18.0 + level * 6.0, pos, 120.0)


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(18.0 + level * 6.0), ""],
		[Loc.t("폭발 반경"), (12.0 + level * 1.0) * area(), "px"],
		[Loc.t("시체"), 1 + level / 2 + amount(), Loc.t("개")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("근처에서 쓰러진 적의 시체를 터뜨려 주변을 날려 버립니다.")
	return Loc.t("피해 +6, 범위 +1") + (Loc.t(", 동시에 터뜨리는 시체 +1") if (level + 1) % 2 == 0 else "")
