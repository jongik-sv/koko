class_name Weapon
extends RefCounted
## 자동 발동 스킬의 기본 클래스. 레벨 1~8.
## 하위 클래스는 base_cooldown() 과 fire() 를 채운다. 항상 켜져 있는 스킬은 update() 를 덮어쓴다.

const MAX_LEVEL := 8

var id := ""
var level := 1
var player: Node2D
var game: Node
var _t := 0.3
## 각성: 최대 레벨 + 짝 패시브 상태에서 보물 상자를 열면 켜진다. 피해 1.5배, 무기마다 고유 변화.
var awakened := false


func setup(p: Node2D, g: Node) -> void:
	player = p
	game = g


func base_cooldown() -> float:
	return 1.0


func update(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = base_cooldown() * player.cooldown_mult()
		fire()
		player.on_cast(id)


func fire() -> void:
	pass


## 다음 레벨에서 무엇이 좋아지는지 (레벨업 카드 설명)
func next_desc() -> String:
	return ""


func dmg(base: float) -> float:
	return base * player.might() * (1.5 if awakened else 1.0)


## 각성 전이면 a, 후면 b
func aw(a: Variant, b: Variant) -> Variant:
	return b if awakened else a


## 직접 타격: 치명타 판정과 직업 패시브를 함께 처리한다.
func hit(e: EnemyManager.Enemy, base: float, from_pos := Vector2.INF, knock := 0.0) -> void:
	var crit: bool = GameRng.rng.randf() < player.crit_chance()
	game.enemies.damage(e, dmg(base) * (2.0 if crit else 1.0), from_pos, knock, crit, false, player)


## 투사체 공통 옵션 (주인, 치명타 확률)을 덧붙인다.
func popts(opts: Dictionary) -> Dictionary:
	opts["owner"] = player
	opts["crit"] = player.crit_chance()
	return opts


func solo() -> bool:
	return game.players.size() <= 1
