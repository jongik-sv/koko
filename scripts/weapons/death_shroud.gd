extends Weapon
## 죽음의 장막: 주변 적의 생명을 빨아들인다. 장막 안에서 적이 죽으면 체력을 조금 회복.

var _tick := 0.0
var _tmp: Array = []


func setup(p: Node2D, g: Node) -> void:
	super.setup(p, g)
	if g != null: # 메뉴 스킬 트리(게임 밖)에서는 game 이 없다
		g.enemies.enemy_killed.connect(_on_killed)


## 반경 상한 MAX_R: 장막은 늘 켜져 있어 넓으면 화면 전체가 장판이 된다 (2026-12-11 사용자 요청)
const MAX_R := 200.0 # 2026-12-11 사용자: "max 200 까지 하자"


func radius() -> float:
	return minf((58.0 + level * 4.0) * area(), MAX_R)


func _on_killed(pos: Vector2, _kind: String, _xp: int, _elite: bool) -> void:
	if is_instance_valid(player) and pos.distance_squared_to(player.position) <= radius() * radius():
		player.heal(0.3 + level * 0.1, false)


func update(delta: float) -> void:
	var r := radius()
	player.auras.append([r, Color(0.55, 1.0, 0.4)])
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	game.enemies.in_radius(player.position, r, _tmp)
	for e: EnemyManager.Enemy in _tmp.duplicate():
		game.enemies.damage(e, dmg(3.0 + level * 1.5), Vector2.INF, 0.0, false, true, player, Elem.POISON)


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(3.0 + level * 1.5) / 0.5, Loc.t("/초")],
		[Loc.t("처치 치유"), 0.3 + level * 0.1, ""],
		[Loc.t("반경"), radius(), "px"],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("주변 적에게 계속 피해. 장막 안에서 적이 죽으면 체력 회복.")
	return Loc.t("피해 +1.5, 범위 +4, 회복 증가")
