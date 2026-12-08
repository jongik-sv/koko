extends Weapon
## 서리 창: 이동 방향으로 관통하는 얼음 파편. 맞은 적을 느리게 만든다.

const TEX := preload("res://assets/sprites/fx/ice_shard_1.png")


func base_cooldown() -> float:
	return 1.7 - level * 0.07


func count() -> int:
	return 1 + level / 3 + amount()


func fire() -> void:
	var dir: Vector2 = player.facing
	for k in count():
		var d := dir.rotated((k - (count() - 1) * 0.5) * 0.18)
		game.projectiles.fire(TEX, player.position + Vector2(0, -10), d * 230.0, popts({
			"dmg": dmg(11.0 + level * 3.0), "radius": 6.0 * area(), "pierce": 3 + level / 2,
			"slow": 1.5 * player.duration(), "life": 1.4, "scale": 0.4,
			"color": Color(1.3, 1.8, 2.4), "knock": 30.0,
		}))


func stats() -> Array:
	return [
		["피해", dmg(11.0 + level * 3.0), ""],
		["둔화", 1.5 * player.duration(), "초"],
		["창", count(), "개"],
		["관통", 3 + level / 2, ""],
		["재사용", base_cooldown() * cd_mult(), "초"],
	]


func next_desc() -> String:
	if level == 0:
		return "바라보는 방향으로 관통하는 얼음 창. 맞은 적이 느려집니다."
	return "피해 +3, 관통 증가" + (", 창 +1" if (level + 1) % 3 == 0 else "")
