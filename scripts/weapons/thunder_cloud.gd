extends Weapon
## 뇌운 (공용, 번개): 머리 위 먹구름이 주변의 무작위 적에게 벼락을 내리친다. 맞은 적은 감전.

const FX2 := "res://assets/sprites/fx2/"

var _cloud: Sprite2D
var _cloud_tex: Array[Texture2D] = []
var _anim := 0.0
var _queue: Array = [] # [남은 지연, 적]


func setup(p: Node2D, g: Node) -> void:
	super.setup(p, g)
	for i in 4:
		_cloud_tex.append(load(FX2 + "wp_cloud_%d.png" % i))


func base_cooldown() -> float:
	return 2.4 - level * 0.12


func fire() -> void:
	var n: int = 1 + level / 3 + amount()
	var picked := {}
	for k in n:
		var e: EnemyManager.Enemy = game.enemies.random_in_range(player.position, 190.0 * area())
		if e == null or picked.has(e.id):
			continue
		picked[e.id] = true
		_queue.append([k * 0.09, e])


func update(delta: float) -> void:
	super.update(delta)
	_anim += delta * 5.0
	if _cloud == null:
		_cloud = Sprite2D.new()
		player.fx_parent(game.projectiles).add_child(_cloud)
	_cloud.texture = _cloud_tex[int(_anim) % _cloud_tex.size()]
	_cloud.position = player.position + Vector2(10, -44 + sin(_anim * 0.5) * 2.0)
	var i := 0
	while i < _queue.size():
		_queue[i][0] -= delta
		if _queue[i][0] > 0.0:
			i += 1
			continue
		var e: EnemyManager.Enemy = _queue[i][1]
		_queue.remove_at(i)
		if not e.alive:
			continue
		game.fx.play("wp_bolt", e.pos, 0.8, Color(1.4, 1.4, 1.2), 18.0, true, 0.0, 16.0)
		hit(e, 14.0 + level * 5.0, Vector2.INF, 0.0)
		if player == game.local_player:
			game.fx.shake(0.8, false)


func cleanup() -> void:
	if is_instance_valid(_cloud):
		_cloud.queue_free()
	_queue.clear()


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(14.0 + level * 5.0), ""],
		[Loc.t("벼락"), 1 + level / 3 + amount(), Loc.t("개")],
		[Loc.t("사거리"), 190.0 * area(), "px"],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("머리 위 먹구름이 주변 적에게 벼락을 내리칩니다. 맞은 적은 감전.")
	return Loc.t("벼락 피해 +5, 더 자주") + (Loc.t(", 벼락 +1") if (level + 1) % 3 == 0 else "")
