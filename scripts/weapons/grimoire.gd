extends Weapon
## 금서 (공용): 룬 페이지가 날아가 가장 체력 높은 적을 쫓는다.

const TEX := preload("res://assets/sprites/items/grimoire.png")


func base_cooldown() -> float:
	return 2.2 - level * 0.1


func count() -> int:
	return (1 + level / 3 + amount()) * aw(1, 2)


func fire() -> void:
	var t: EnemyManager.Enemy = game.enemies.toughest_in_range(player.position, 260.0)
	if t == null:
		return
	for k in count():
		var dir: Vector2 = Vector2.UP.rotated((k - (count() - 1) * 0.5) * 0.6)
		game.projectiles.fire(TEX, player.position + Vector2(0, -16), dir * 140.0, popts({
			"dmg": dmg(14.0 + level * 5.0), "radius": 7.0, "homing": 5.0, "target": t, "pierce": aw(2, 99),
			"life": 2.4, "spin": 6.0, "scale": 0.32, "color": Color(1.8, 0.8, 0.8), "knock": 40.0,
		}))


func stats() -> Array:
	var s := [
		["피해", dmg(14.0 + level * 5.0), ""],
		["페이지", count(), "장"],
	]
	if not awakened:
		s.append(["관통", 2, ""])
	s.append(["재사용", base_cooldown() * cd_mult(), "초"])
	return s


func next_desc() -> String:
	if level == 0:
		return "룬 페이지가 날아가 가장 강한 적을 쫓아갑니다."
	return "피해 +5, 재사용 대기 감소" + (", 페이지 +1" if (level + 1) % 3 == 0 else "")
