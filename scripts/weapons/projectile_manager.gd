class_name ProjectileManager
extends Node2D
## 투사체를 한 곳에서 갱신한다. 모두 가산 블렌딩이라 겹칠수록 밝아진다.


class Proj:
	var alive := false
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var dmg := 1.0
	var radius := 5.0
	var pierce := 0
	var life := 1.0
	var homing := 0.0
	var target: Variant = null
	var explode_r := 0.0
	var slow := 0.0
	var burn_dps := 0.0
	var knock := 0.0
	var crit := 0.0
	var hit := {}
	var owner: Node2D
	var elem := ""
	var tag := "" # 측정: 쏜 출처 (EnemyManager.dmg_tag)
	var returning := false # 부메랑: 수명 절반이 지나면 주인에게 돌아옴
	var total_life := 1.0
	var spin := 0.0
	var sprite: Sprite2D


var game: Node
var active: Array = []
var _pool: Array = []
var _tmp: Array = []
var _mat := CanvasItemMaterial.new()


func _ready() -> void:
	_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	z_index = 5


func fire(tex: Texture2D, pos: Vector2, vel: Vector2, opts: Dictionary) -> Proj:
	var p: Proj = _pool.pop_back() if not _pool.is_empty() else null
	if p == null:
		p = Proj.new()
		p.sprite = Sprite2D.new()
		p.sprite.material = _mat
		add_child(p.sprite)
	p.alive = true
	p.pos = pos
	p.vel = vel
	p.dmg = opts.get("dmg", 5.0)
	p.radius = opts.get("radius", 5.0)
	p.pierce = opts.get("pierce", 0)
	p.life = opts.get("life", 1.5)
	p.homing = opts.get("homing", 0.0)
	p.target = opts.get("target", null)
	p.explode_r = opts.get("explode_r", 0.0)
	p.slow = opts.get("slow", 0.0)
	p.burn_dps = opts.get("burn_dps", 0.0)
	p.knock = opts.get("knock", 40.0)
	p.crit = opts.get("crit", 0.05)
	p.hit = {}
	p.owner = opts.get("owner", null)
	p.elem = opts.get("elem", "")
	p.tag = game.enemies.dmg_tag if game != null and game.enemies != null else ""
	p.returning = opts.get("returning", false)
	p.total_life = p.life
	p.spin = opts.get("spin", 0.0)
	p.sprite.texture = tex
	p.sprite.scale = Vector2.ONE * opts.get("scale", 0.4)
	p.sprite.self_modulate = opts.get("color", Color(1.6, 1.6, 1.6))
	# 다른 사람 투사체는 옅게 (2026-12-09 사용자: "다른 캐릭터의 회전체, 투사체 등은 좀 연하게").
	# 협동: 색(self_modulate)은 그대로 두고 방장 화면만 modulate 로 옅게, 참가자 화면은 NetSync 가 주인(meta "op")을 보고 옅게
	p.sprite.modulate = Color.WHITE
	if p.sprite.has_meta("op"):
		p.sprite.remove_meta("op")
	var other: bool = is_instance_valid(p.owner) and p.owner != game.local_player
	if bool(game.get("_online")):
		if is_instance_valid(p.owner):
			p.sprite.set_meta("op", p.owner.peer_id)
		if other:
			p.sprite.modulate = Player.OTHER_TINT
	elif other or game.fx.other:
		p.sprite.self_modulate *= Player.OTHER_TINT
	p.sprite.position = pos
	p.sprite.rotation = vel.angle()
	p.sprite.show()
	active.append(p)
	return p


func update(delta: float) -> void:
	var em: EnemyManager = game.enemies
	var i := 0
	while i < active.size():
		var p: Proj = active[i]
		if not p.alive:
			active[i] = active[active.size() - 1]
			active.pop_back()
			p.sprite.hide()
			_pool.append(p)
			continue
		i += 1
		# 유도
		if p.homing > 0.0:
			var t: EnemyManager.Enemy = p.target
			if t == null or not t.alive:
				t = em.nearest(p.pos, 220.0, p.hit)
				p.target = t
			if t != null:
				var want := (t.pos - p.pos).normalized() * p.vel.length()
				p.vel = p.vel.lerp(want, clampf(p.homing * delta, 0.0, 1.0))
		if p.returning and p.life < p.total_life * 0.5 and is_instance_valid(p.owner):
			if not p.hit.has(-1):
				p.hit = {-1: true} # 돌아오는 길에 다시 맞힌다
			var back: Vector2 = p.owner.position + Vector2(0, -10) - p.pos
			p.vel = p.vel.lerp(back.normalized() * p.vel.length(), clampf(8.0 * delta, 0.0, 1.0))
			if back.length() < 8.0:
				p.alive = false
				continue
		p.pos += p.vel * delta
		p.life -= delta
		p.sprite.position = p.pos
		if p.spin != 0.0:
			p.sprite.rotation += p.spin * delta
		else:
			p.sprite.rotation = p.vel.angle()
		if p.life <= 0.0:
			if p.explode_r > 0.0:
				_explode(p)
			p.alive = false
			continue
		em.in_radius(p.pos, p.radius, _tmp)
		for e: EnemyManager.Enemy in _tmp:
			if p.hit.has(e.id):
				continue
			p.hit[e.id] = true
			if p.explode_r > 0.0:
				_explode(p)
				p.alive = false
				break
			_hit(p, e)
			p.pierce -= 1
			if p.pierce < 0:
				p.alive = false
				break


func _hit(p: Proj, e: EnemyManager.Enemy) -> void:
	var keep: bool = game.fx.other
	var keep_peer: int = game.fx.src_peer
	if is_instance_valid(p.owner):
		game.fx.other = p.owner != game.local_player
		game.fx.src_peer = p.owner.peer_id
	_hit_impl(p, e)
	game.fx.other = keep
	game.fx.src_peer = keep_peer


func _hit_impl(p: Proj, e: EnemyManager.Enemy) -> void:
	var crit := GameRng.rng.randf() < p.crit
	var d := p.dmg * (2.0 if crit else 1.0)
	if p.slow > 0.0:
		e.slow_t = maxf(e.slow_t, p.slow)
	if p.burn_dps > 0.0:
		e.burn_t = 2.0
		e.burn_dps = maxf(e.burn_dps, p.burn_dps)
	game.fx.hit_spark(e.pos + Vector2(0, -e.radius))
	var src: Node2D = p.owner if is_instance_valid(p.owner) else null
	var tg: String = game.enemies.dmg_tag
	game.enemies.dmg_tag = p.tag
	game.enemies.damage(e, d, p.pos - p.vel.normalized() * 4.0, p.knock, crit, false, src, p.elem)
	game.enemies.dmg_tag = tg


## 모든 투사체를 지운다 (판 정리, 점검 모드에서 직업 교체).
func clear_all() -> void:
	for p: Proj in active:
		p.alive = false


func _explode(p: Proj) -> void:
	game.fx.explosion(p.pos, p.explode_r)
	game.fx.shake(1.5)
	game.enemies.in_radius(p.pos, p.explode_r, _tmp)
	for e: EnemyManager.Enemy in _tmp.duplicate():
		_hit(p, e)
