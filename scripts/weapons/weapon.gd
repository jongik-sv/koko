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


func fire() -> void:
	pass


## 다음 레벨에서 무엇이 좋아지는지 (레벨업 카드 설명)
func next_desc() -> String:
	return ""


func dmg(base: float) -> float:
	return base * player.might()
