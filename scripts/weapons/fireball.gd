extends Weapon
## 화염구: 적에 닿으면 폭발해 범위 피해와 화상.

const TEX := preload("res://assets/sprites/fx/fireball.png")


func base_cooldown() -> float:
	return 2.6 - level * 0.12


func count() -> int:
	return 1 + (1 if level >= 4 else 0) + (1 if level >= 7 else 0) + amount()


func fire() -> void:
	for k in count():
		var t: EnemyManager.Enemy = game.enemies.random_in_range(player.position, 240.0)
		var dir: Vector2 = player.facing if t == null else (t.pos - player.position).normalized()
		dir = dir.rotated((k - (count() - 1) * 0.5) * 0.3)
		game.projectiles.fire(TEX, player.position + Vector2(0, -12), dir * 150.0, popts({
			"dmg": dmg(16.0 + level * 5.0), "radius": 7.0, "explode_r": (12.0 + level * 1.0) * area(), # 2026-12-08 폭발 범위 반으로 (사용자 요청)
			"burn_dps": dmg(3.0 + level * 1.5), "life": 1.8, "scale": 0.42,
			"color": Color(2.0, 1.4, 1.0), "knock": 90.0,
		}))


func stats() -> Array:
	return [
		["피해", dmg(16.0 + level * 5.0), ""],
		["화상", dmg(3.0 + level * 1.5), "/초"],
		["폭발 반경", (12.0 + level * 1.0) * area(), "px"],
		["화염구", count(), "개"],
		["재사용", base_cooldown() * cd_mult(), "초"],
	]


func next_desc() -> String:
	match level:
		0: return "닿으면 폭발하는 화염구. 맞은 적은 불에 탑니다."
		3, 6: return "화염구 +1, 피해와 폭발 범위 증가"
		_: return "피해 +5, 폭발 범위 +1, 화상 강화"
