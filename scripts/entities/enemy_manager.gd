class_name EnemyManager
extends Node2D
## 모든 적을 한 곳에서 갱신한다. 적마다 _process 를 돌리지 않고 배열을 한 번에 돈다.
## 판정(이동, 피해, 처치)은 authority 에서만 실행한다. 1인 플레이는 항상 authority.

signal enemy_killed(pos: Vector2, kind: String, xp: int, elite: bool)


class Enemy:
	var id := 0
	var kind := ""
	var def: Dictionary
	var hp := 1.0
	var max_hp := 1.0
	var pos := Vector2.ZERO
	var knock := Vector2.ZERO
	var radius := 8.0
	var speed := 40.0
	var dmg := 5.0
	var elite := false
	var alive := false
	var flash := 0.0
	var slow_t := 0.0
	var burn_t := 0.0
	var burn_dps := 0.0
	var burn_tick := 0.0
	var phase := 0.0
	var charge_cd := 3.0
	var charge_state := 0 # 0 걷기, 1 예고, 2 돌진
	var charge_t := 0.0
	var charge_dir := Vector2.ZERO
	var vuln_t := 0.0 # 약화: 받는 피해 증가
	var vuln_amt := 0.0
	var mark_t := 0.0 # 죽음의 표식
	var thorn_acc := 0.0
	var contact_cd := 0.0 # 접촉 피해 재사용 대기 (닿으면 한 대 치고 잠깐 쉰다)
	var tgt := Vector2.ZERO # 가고일: 내리꽂을 위치
	var lift := 0.0 # 가고일: 떠오른 높이 (표시만)
	var ghost_t := 0.0 # 유령: 반투명 주기
	var phased := false # 유령: 반투명 중 (받는 피해 절반)
	var walk := true # 땅을 걷는다: 맵 장애물에 막힌다 (유령·박쥐·가고일·보스는 넘어 다닌다)
	var ai: Variant = null # 보스 전용 행동 (BossTreant 또는 BossBase 하위: update, winding, on_death)
	var sprite: Sprite2D
	var bite_t := 0.0 # 늑대: 덮친 뒤 이 시간 안에 닿으면 물어 출혈 (한 번)
	var dot_src: Node2D = null # 마지막으로 상태이상(화상·중독·출혈)을 건 사람: 지속 피해 숫자를 그 사람 것으로
	var anim_walk: Array = [] # 걷기 프레임 (없으면 그림 한 장)
	var anim_run: Array = [] # 달리기·덮치기 프레임
	# 속성 상태이상 (Elem). spawn() 에서 모두 초기화한다 (풀에서 재사용하므로).
	var chill_n := 0 # 냉각 중첩 0~3
	var chill_t := 0.0
	var freeze_t := 0.0 # 빙결: 멈춤, 접촉 피해 없음
	var freeze_imm := 0.0 # 풀린 뒤 다시 얼지 않는 시간
	var shock_t := 0.0 # 감전: 받는 피해 증가
	var shock_hit := 0.0 # 감전 중 죽으면 튀는 번개 피해
	var poison_n := 0 # 중독 중첩 0~10
	var poison_t := 0.0
	var poison_unit := 0.0 # 중첩당 초당 피해
	var poison_tick := 0.0
	var stun_t := 0.0 # 눈부심·경직: 멈춤
	var stun_imm := 0.0
	var bleed_t := 0.0
	var st_spr: Sprite2D = null # 상태이상 겹침 그림 (없으면 null)
	var bleed_dps := 0.0
	var bleed_tick := 0.0
	var react_cd := 0.0 # 반응은 한 적에게 0.5초에 한 번
	var stag := 0.0 # 보스·엘리트 무력화 게이지
	var stag_need := 100.0
	var stag_t := 0.0 # 무력화: 멈추고 받는 피해 +30%
	# 강화 (EnemyDefs.AFFIXES). spawn() 에서 모두 초기화한다.
	var affixes: Array = [] # 붙은 강화 키
	var champ := false # 엘리트 쪽 수치를 쓰는지 (보물 상자 미니 엘리트, 암흑 기사 대장)
	var base_scale := 1.0 # 스프라이트 기본 크기 (피격 찌그러짐 뒤 돌아갈 크기)
	var shield_n := 0
	var shield_t := 0.0 # 엘리트 보호막이 다시 차오를 때까지
	var aura_cd := 0.0 # 냉기 오라: 다음 냉각까지
	var regen_fx := 0.0
	var enraged := false
	var aura: Sprite2D = null # 바닥 원 (엘리트·냉기) 또는 보호막 방울. 관리자 직속이라 참가자에게도 보인다


## 접촉 피해 간격 (초). 한 번에 초당 피해 × 이 값만큼 준다
const CONTACT_CD := 0.5

var game: Node
var active: Array = []
var _pool: Array = []
var _grid := SpatialGrid.new()
var _tmp: Array = []
var _tmp2: Array = []
var _next_id := 1
var _tex := {}
var _diving := 0 # 지금 예고 중이거나 내리꽂는 중인 가고일 수 (동시에 MAX_DIVERS 까지)
var _hit_until := {} # 플레이어 instance id -> 예고 공격 피해를 다시 받을 수 있는 시각

const MAX_DIVERS := 2
const HIT_GRACE := 0.5 # 예고 공격에 맞은 뒤 이 시간 동안은 예고 공격 피해를 더 받지 않는다 (겹친 원 연타 방지)

# 강화 (EnemyDefs.AFFIXES)
const AFFIX_CHANCE := 0.02 # 일반 적 1스테이지 확률. 스테이지마다 +1%p (9스테이지부터 10%)
const AFFIX_CHANCE_MAX := 0.10
const AFFIX_NORMAL_CAP := 8 # 동시에 살아 있는 강화 일반 적 최대 수 (협동 전송량, 난이도). 7스테이지부터 1마리씩 늘어 10스테이지 12
const AFFIX_HP := 1.6 # 강화된 일반 적 체력 배율
var _affix_mode := 0 # 0 보통, 1 시험(--affix-test: 일반 적 35%, 12마리), -1 끄기(--no-affix)
var _affix_normals := 0 # 살아 있는 강화 일반 적 수 (update 에서 센다)
var _no_roll := 0 # 보스 행동 중 소환하는 적에는 강화를 붙이지 않는다
var _elite_q: Array[String] = [] # 이번 프레임 나온 강화 엘리트 이름 (게임 쪽 알림 뒤에 덮어 알린다)
var _blasts: Array = [] # 폭발 강화·바닥 공격: [위치, 반지름, 남은 시간, 피해, 이름, 바닥 공격?]
const MAX_BLASTS := 24
var _corpse_pool: Array[Sprite2D] = [] # 부푼 시체: 터지기 전까지 남아 부풀어 오르는 몸
var _ground_logged := false # 시험 로그: 바닥 공격 원거리 적이 처음 쏜 때
var _aura_pool: Array[Sprite2D] = []
var _aura_add := CanvasItemMaterial.new()


func _ready() -> void:
	y_sort_enabled = true
	_aura_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for a in OS.get_cmdline_user_args():
		if a == "--affix-test":
			_affix_mode = 1
		elif a == "--no-affix":
			_affix_mode = -1


## roll: 강화를 굴릴지. 분대원·분열 조각은 false (보스 소환은 _no_roll 로 막는다)
func spawn(kind: String, pos: Vector2, hp_mult := 1.0, roll := true) -> Enemy:
	var def: Dictionary = EnemyDefs.DEFS[kind]
	var e: Enemy = _pool.pop_back() if not _pool.is_empty() else null
	if e == null:
		e = Enemy.new()
		e.sprite = Sprite2D.new()
		add_child(e.sprite)
	e.id = _next_id
	_next_id += 1
	e.kind = kind
	e.def = def
	e.max_hp = def.hp * hp_mult
	e.hp = e.max_hp
	e.pos = pos
	e.knock = Vector2.ZERO
	e.radius = def.radius
	e.speed = def.speed * (1.0 if def.get("boss", false) or game == null or not game.has_method("stage_speed") else game.stage_speed())
	e.dmg = def.dmg
	e.elite = def.get("elite", false)
	e.alive = true
	e.flash = 0.0
	e.slow_t = 0.0
	e.burn_t = 0.0
	e.dot_src = null
	e.bite_t = 0.0
	e.vuln_t = 0.0
	e.vuln_amt = 0.0
	e.mark_t = 0.0
	e.burn_dps = 0.0
	e.chill_n = 0
	e.chill_t = 0.0
	e.freeze_t = 0.0
	e.freeze_imm = 0.0
	e.shock_t = 0.0
	e.shock_hit = 0.0
	e.poison_n = 0
	e.poison_t = 0.0
	e.poison_unit = 0.0
	e.poison_tick = 0.5
	e.stun_t = 0.0
	e.stun_imm = 0.0
	e.bleed_t = 0.0
	e.bleed_dps = 0.0
	e.bleed_tick = 0.5
	e.react_cd = 0.0
	e.stag = 0.0
	e.stag_need = 100.0 if def.get("boss", false) else 60.0
	e.stag_t = 0.0
	e.thorn_acc = 0.0
	e.contact_cd = 0.0
	e.phase = GameRng.rng.randf() * TAU
	e.charge_cd = 3.0
	e.charge_state = 0
	e.charge_t = 0.0
	e.tgt = Vector2.ZERO
	e.lift = 0.0
	e.ghost_t = GameRng.rng.randf() * 4.0
	e.phased = false
	e.walk = not (def.get("ghost", false) or def.has("dive") or def.get("weave", false) or def.get("boss", false))
	e.ai = null
	if def.has("dive"):
		e.charge_cd = 1.5 + GameRng.rng.randf() * 2.0
	elif def.get("ghost", false):
		e.charge_cd = 2.0 + GameRng.rng.randf() * 3.0 # 냉기 구슬 첫 발
	elif def.has("ranged"):
		e.charge_cd = 1.0 + GameRng.rng.randf() * def.ranged.cd
	var tex_path: String = def.tex
	if def.has("art") and ResourceLoader.exists(def.art):
		tex_path = def.art
	if def.has("texs"):
		tex_path = def.texs[GameRng.rng.randi() % def.texs.size()]
	var tex: Texture2D = _tex.get(tex_path)
	if tex == null:
		tex = load(tex_path)
		_tex[tex_path] = tex
	e.sprite.texture = tex
	e.sprite.scale = Vector2.ONE * def.scale
	# 움직임 프레임 (2026-12-09, 사용자: "새로 추가된 몬스터들은 모션을 넣고 크기도 키워줘")
	# "walk" 가 없으면 그림 이름_walk_%d.png 를 찾는다 (같은 그림을 쓰는 변형·엘리트도 함께 움직인다)
	e.anim_walk = _frames(str(def.get("walk", tex_path.get_basename() + "_walk_%d.png")), int(def.get("frames", 4)))
	e.anim_run = _frames(str(def.get("run", "")), int(def.get("frames", 4)))
	if not e.anim_walk.is_empty():
		tex = e.anim_walk[0]
		e.sprite.texture = tex
		# 협동: 방장은 첫 프레임만 보내고 참가자 화면이 스스로 넘긴다 (프레임마다 모양 기록이 가지 않게)
		e.sprite.set_meta("walk0", tex)
	elif e.sprite.has_meta("walk0"):
		e.sprite.remove_meta("walk0")
	# 움직임 프레임은 발이 그림 아래에 붙어 있다
	e.sprite.offset = Vector2(0, -tex.get_height() * (0.45 if not e.anim_walk.is_empty() else 0.38))
	e.sprite.position = pos
	e.sprite.rotation = 0.0 # 늑대 기울기 (그림을 다시 쓰므로 되돌린다)
	e.sprite.set_meta("tilt", 0.0)
	e.sprite.self_modulate = Color.WHITE
	e.sprite.modulate = def.get("mod", Color.WHITE)
	e.sprite.show()
	e.affixes = []
	e.champ = false
	e.base_scale = def.scale
	e.shield_n = 0
	e.shield_t = 0.0
	e.aura_cd = 0.0
	e.regen_fx = 0.0
	e.enraged = false
	_free_aura(e)
	active.append(e)
	if def.get("boss", false):
		e.ai = _make_boss_ai(def.get("ai", "treant"), e)
	elif roll and _no_roll == 0:
		_roll_affixes(e)
	# 분대: 같은 체력 배율로 부하를 주변에 함께 내보낸다
	if def.has("squad"):
		var sq: Array = def.squad
		for k in int(sq[1]):
			var off := Vector2.RIGHT.rotated(TAU * k / float(sq[1])) * (e.radius * 2.6)
			spawn(sq[0], pos + off, hp_mult, false)
	return e


# ---------------------------------------------------------------- 강화 (무작위 버프)

## 엘리트(보물 상자 미니 엘리트, 암흑 기사 대장)는 늘, 일반 적은 가끔 강화를 붙인다
func _roll_affixes(e: Enemy) -> void:
	if _affix_mode < 0:
		return
	var def := e.def
	var champ: bool = def.get("chest", false) or def.get("elite", false)
	var sn: int = mini(game.rung(), 14) if game != null and game.has_method("rung") else 1 # 사다리 칸 (14칸에서 멈춤)
	var n := 0
	if champ:
		n = 3 if sn >= 7 else (2 if sn >= 3 else 1)
	else:
		var chance := minf(AFFIX_CHANCE + 0.01 * (sn - 1), AFFIX_CHANCE_MAX)
		var cap := AFFIX_NORMAL_CAP + maxi(sn - 6, 0)
		if _affix_mode == 1:
			chance = 0.35
			cap = 12
		if _affix_normals < cap and GameRng.rng.randf() < chance:
			n = 1
			_affix_normals += 1 # 같은 프레임에 여럿 나와도 상한을 넘지 않게 (update 에서 다시 센다)
	if n == 0:
		return
	var cand: Array = []
	for k: String in EnemyDefs.AFFIXES:
		if k == "split" and (champ or def.has("split") or def.has("squad")):
			continue
		if k == "frost" and def.has("ranged"):
			continue
		# 1스테이지 엘리트는 싸움을 늘이는 방어 강화를 받지 않는다 (화력이 약한 초반 빌드가 보스와 겹쳐 무너지지 않게)
		if champ and sn == 1 and k in ["iron", "regen", "shield", "rage"]:
			continue
		cand.append(k)
	for i in n:
		var a: String = cand[GameRng.rng.randi() % cand.size()]
		cand.erase(a)
		e.affixes.append(a)
	_apply_affixes(e, champ)


func _apply_affixes(e: Enemy, champ: bool) -> void:
	var AF := EnemyDefs.AFFIXES
	e.champ = champ
	var names: Array[String] = []
	var col := Color(0, 0, 0, 0)
	for a: String in e.affixes:
		var ad: Dictionary = AF[a]
		names.append(Loc.t(ad.name))
		col += ad.col
		match a:
			"swift":
				e.speed *= ad.spd_e if champ else ad.spd
			"rage":
				e.dmg *= ad.dmg
			"shield":
				e.shield_n = ad.hits_e if champ else ad.hits
			"iron":
				e.base_scale *= 1.06
	col /= float(e.affixes.size())
	col.a = 1.0
	# 이름은 정의를 복사해 바꾼다: HUD 체력바·협동 참가자 체력바가 def.name 을 그대로 쓴다
	var d: Dictionary = e.def.duplicate()
	d["name"] = "%s %s" % [" · ".join(names), Loc.t(e.def.name)]
	if not champ:
		e.max_hp *= AFFIX_HP
		e.hp = e.max_hp
		d["hp"] = float(e.def.hp) * AFFIX_HP # 투사체 피해 배율(_shot_scale)·분열 체력은 원래 배율대로
		e.base_scale *= 1.15
		e.radius *= 1.1
	e.def = d
	e.sprite.modulate = e.def.get("mod", Color.WHITE) * col
	e.sprite.scale = Vector2.ONE * e.base_scale
	_make_aura(e, col)
	if champ:
		_elite_q.append(Loc.t(d.name))
		game.fx.react_text(e.pos + Vector2(0, -e.radius * 3.4), " · ".join(names), Color(1.0, 0.85, 0.4))
	print("[affix] spawn kind=%s affixes=%s elite=%s stage=%d t=%.0f" % [e.kind, ",".join(e.affixes), champ, game.stage_no, game.time])


## 바닥 원·보호막 방울: 강화 적 하나에 스프라이트 하나 (전송량). 모양은 바뀌지 않게 두어 위치만 보낸다
func _make_aura(e: Enemy, col: Color) -> void:
	var path := ""
	var size := 0.0
	var tint := Color.WHITE
	var top := false
	if "frost" in e.affixes:
		var ad: Dictionary = EnemyDefs.AFFIXES.frost
		path = FX2 + "fd_ice_0.png"
		size = (ad.r_e if e.champ else ad.r) * 2.0
		tint = Color(0.7, 0.95, 1.25, 0.2)
	elif e.champ:
		path = FX2 + "fd_holy_0.png"
		size = e.radius * 3.6
		tint = Color(col.r * 0.9, col.g * 0.9, col.b * 0.9, 0.9)
	elif "shield" in e.affixes:
		path = FX2 + "wp_frost_ring_0.png"
		size = e.radius * 3.0
		tint = Color(1.5, 1.4, 1.0, 0.75)
		top = true
	if path == "" or not ResourceLoader.exists(path):
		return
	var tex: Texture2D = _tex.get(path)
	if tex == null:
		tex = load(path)
		_tex[path] = tex
	var s: Sprite2D = _aura_pool.pop_back() if not _aura_pool.is_empty() else null
	if s == null:
		s = Sprite2D.new()
		s.material = _aura_add
		add_child(s)
	s.texture = tex
	s.scale = Vector2.ONE * (size / float(tex.get_width()))
	s.self_modulate = tint
	s.z_index = 1 if top else -1
	# 방울은 몸 가운데에 (y 정렬은 발 위치로 하고 그림만 올린다)
	s.offset = Vector2(0, -e.radius * 1.1 / s.scale.y) if top else Vector2.ZERO
	s.position = e.pos + (Vector2(0, 1) if top else Vector2.ZERO)
	s.show()
	e.aura = s


func _free_aura(e: Enemy) -> void:
	_free_status(e)
	if e.aura != null:
		e.aura.hide()
		_aura_pool.append(e.aura)
		e.aura = null


## 강화 효과 (매 프레임, 살아 있는 강화 적만)
func _affix_tick(e: Enemy, delta: float) -> void:
	var AF := EnemyDefs.AFFIXES
	for a: String in e.affixes:
		match a:
			"regen":
				if e.hp < e.max_hp:
					var rate: float = AF.regen.heal_e if e.champ else AF.regen.heal
					if e.burn_t > 0.0 or e.poison_t > 0.0:
						rate *= 0.5
					e.hp = minf(e.max_hp, e.hp + e.max_hp * rate * delta)
					e.regen_fx -= delta
					if e.regen_fx <= 0.0:
						e.regen_fx = 1.6
						game.fx.ring(e.pos, e.radius * 1.6, Color(0.5, 1.6, 0.6), 0.35)
			"rage":
				if not e.enraged and e.hp < e.max_hp * float(AF.rage.rage_at):
					e.enraged = true
					e.speed *= AF.rage.rage_spd_e if e.champ else AF.rage.rage_spd
					e.base_scale *= 1.1
					e.sprite.scale = Vector2.ONE * e.base_scale
					game.fx.react_text(e.pos + Vector2(0, -e.radius * 3.0), Loc.t("분노!"), Color(1.0, 0.35, 0.3))
			"shield":
				if e.champ and e.shield_n <= 0:
					e.shield_t -= delta
					if e.shield_t <= 0.0:
						e.shield_n = AF.shield.hits_e
						game.fx.ring(e.pos + Vector2(0, -e.radius), e.radius * 2.0, Color(1.5, 1.4, 1.0), 0.4)
			"frost":
				e.aura_cd -= delta
				if e.aura_cd <= 0.0:
					e.aura_cd = 0.5
					var r: float = AF.frost.r_e if e.champ else AF.frost.r
					for p in game.players:
						if is_instance_valid(p) and p.alive and p.position.distance_to(e.pos) < r + p.radius:
							p.apply_status("chill")


## 보호막: 지속 피해가 아닌 타격 한 번을 막는다. 막았으면 true
func _shield_block(e: Enemy) -> bool:
	if e.shield_n <= 0:
		return false
	e.shield_n -= 1
	e.flash = 0.06
	game.fx.ring(e.pos + Vector2(0, -e.radius), e.radius * 1.5, Color(1.5, 1.4, 1.0), 0.18)
	if e.shield_n == 0:
		game.fx.react_text(e.pos + Vector2(0, -e.radius * 3.0), Loc.t("보호막 깨짐"), Color(1.0, 0.9, 0.5))
		e.shield_t = EnemyDefs.AFFIXES.shield.refill
		if not e.champ:
			_free_aura(e) # 일반 적은 방울이 사라진다 (다시 차지 않음)
	return true


## 강화 적이 죽을 때: 폭발 예고, 분열, 추가 보상
func _affix_death(e: Enemy) -> void:
	var AF := EnemyDefs.AFFIXES
	var n := e.affixes.size()
	if "volatile" in e.affixes:
		var ad: Dictionary = AF.volatile
		var r: float = ad.r_e if e.champ else ad.r
		var t: float = ad.delay * Game.tele_mult()
		var dmg: float = e.dmg * float(ad.mult) * _shot_scale(e)
		game.fx.telegraph(e.pos, r, t)
		add_danger(e.pos, r, t + 0.15)
		_blasts.append([e.pos, r, t, dmg, e.kind])
	if "split" in e.affixes:
		var m: float = e.max_hp / float(e.def.hp) * float(AF.split.hp)
		for s in 2:
			var off := Vector2.RIGHT.rotated(GameRng.rng.randf() * TAU) * 6.0
			var c := spawn(e.kind, e.pos + off, m, false)
			c.base_scale *= 0.72
			c.radius *= 0.75
			c.sprite.scale = Vector2.ONE * c.base_scale
			c.sprite.modulate = c.def.get("mod", Color.WHITE) * Color(1.2, 0.85, 1.3)
			c.knock = off * 20.0
	# 보상: 엘리트는 보석·금화 더, 일반 적은 금화 하나 + 물약 조금 (경험치는 _kill 에서 ×2 씩)
	if e.champ:
		for k in 4 * n:
			game.pickups.drop("xp", e.pos + Vector2.RIGHT.rotated(TAU * (k + 0.5) / (4 * n)) * 30.0, 10)
		game.pickups.drop("coin", e.pos + Vector2(0, 12), 4 * n)
	else:
		game.pickups.drop("coin", e.pos + Vector2(6, 4), n)
		if GameRng.rng.randf() < 0.05:
			game.pickups.drop("potion", e.pos + Vector2(-6, 4))


## 제자리 응징 (2026-12-08, 사용자: "가만히 있으면 적의 바닥 공격을 밟아서 체력이 많이 닳게 하자").
## STILL_R 안에서 STILL_T 초 넘게 머물면 발밑에 예고 원이 뜨고 STILL_WARN 초 뒤 땅이 터진다.
## 계속 서 있으면 STILL_CD 초마다 다시 터지고, 연속으로 맞을 때마다 피해가 커진다 (최대 STILL_MAX 배).
## 피해는 최대 체력 비율이라 어느 스테이지든 아프다. 움직이면 원 밖으로 나가서 피할 수 있다.
const STILL_R := 22.0 # 이만큼 안에서만 움직이면 '가만히 있다'로 본다
## 2026-12-08 (사용자: "캐릭터 있는 바닥에 폭발이 일어나는 것은 너무 빨리 따라온다"): 1.6/0.85/1.3 → 2.4/1.2/1.8
const STILL_T := 2.4
const STILL_WARN := 1.2
const STILL_CD := 1.8
const STILL_HIT_R := 26.0
const STILL_DMG := 0.15 # 최대 체력 대비 (2026-12-08 AI 사제 치유를 넘게 0.12 → 0.15, 연속 1.25 → 1.35배, 최대 2 → 3배)
const STILL_MAX := 3.0
var _still: Dictionary = {} # 플레이어 instance id -> [기준 위치, 머문 시간, 다음까지, 연속 횟수]


func _update_still(delta: float) -> void:
	if active.is_empty():
		_still.clear()
		return
	for p in game.players:
		if not is_instance_valid(p):
			continue
		var pid: int = p.get_instance_id()
		var st: Array = _still.get(pid, [p.position, 0.0, 0.0, 0])
		_still[pid] = st
		# 가만히 있어야 하는 때는 봐준다: 카드 고르기(협동), 무적, 쓰러진 동료 살리기
		if not p.alive or p.position.distance_to(st[0]) > STILL_R or p.choose_t > 0.0 or p.invuln_t > 0.0 or _reviving(p):
			st[0] = p.position
			st[1] = 0.0
			st[3] = 0
			continue
		st[1] += delta
		st[2] -= delta
		if st[1] < STILL_T or st[2] > 0.0:
			continue
		st[2] = STILL_CD
		var mult: float = minf(pow(1.35, float(st[3])), STILL_MAX)
		st[3] += 1
		# hit_players 가 스테이지 배율을 곱하므로 여기서 나눠 둔다 (최대 체력 비율 그대로)
		var dmg: float = p.max_hp * STILL_DMG * mult / maxf(_stage_dmg(), 0.01)
		var sw := STILL_WARN * Game.tele_mult()
		game.fx.telegraph(p.position, STILL_HIT_R, sw)
		add_danger(p.position, STILL_HIT_R, sw + 0.15)
		_blasts.append([p.position, STILL_HIT_R, sw, dmg, "still", true])


func _reviving(p: Player) -> bool:
	for q in game.players:
		if is_instance_valid(q) and q != p and q.downed and q.position.distance_to(p.position) <= Player.REVIVE_RANGE + 6.0:
			return true
	return false


func _update_blasts(delta: float) -> void:
	var i := 0
	while i < _blasts.size():
		var b: Array = _blasts[i]
		b[2] -= delta
		var corpse: Sprite2D = b[7] if b.size() > 7 else null
		if b[2] > 0.0:
			if corpse != null:
				_swell(corpse, b)
			i += 1
			continue
		_blasts.remove_at(i)
		if corpse != null:
			corpse.hide()
			_corpse_pool.append(corpse)
			game.fx.gore_burst(b[0], b[1])
		else:
			game.fx.ring(b[0], b[1], Color(1.8, 0.9, 0.35), 0.35)
			game.fx.play("rx_overload", b[0], b[1] / 22.0, Color(1.5, 1.0, 0.7), 14.0, true, 0.0, 6.0)
		var ground: bool = b.size() > 5 and b[5]
		game.fx.shake(0.8 if ground else 2.0)
		var bst: String = b[6] if b.size() > 6 else ""
		hit_players(b[0], b[1], b[3], b[4] + (" ground" if ground else " affix blast"), bst, float(b[3]) * 0.3)


## 부푼 시체가 터지기 직전: 점점 빨리 꿀렁이며 부풀고, 독빛으로 밝아지고, 부르르 떤다
func _swell(cs: Sprite2D, b: Array) -> void:
	var k := clampf(1.0 - float(b[2]) / float(b[8]), 0.0, 1.0)
	var t: float = game.time
	var throb := sin(t * (10.0 + 26.0 * k)) * (0.03 + 0.07 * k)
	var base: float = b[9]
	var sx := base * (1.0 + 0.32 * k * k + throb)
	var sy := base * (1.0 + 0.24 * k * k - throb * 0.6)
	cs.scale = Vector2(sx, sy)
	var glow := 1.0 + 0.45 * k * (0.6 + 0.4 * sin(t * 30.0))
	cs.self_modulate = Color(glow * 0.95, glow * 1.15, glow * 0.6)
	var j := 1.6 * k * k
	cs.position = (b[0] as Vector2) + Vector2(sin(t * 71.0) * j, cos(t * 53.0) * j * 0.5)


## 보스 행동 고르기 (EnemyDefs 의 "ai")
func _make_boss_ai(ai: String, e: Enemy) -> RefCounted:
	match ai:
		"frost_witch":
			return BossFrostWitch.new(self, e)
		"web_queen":
			return BossWebQueen.new(self, e)
		"cinder_colossus":
			return BossCinderColossus.new(self, e)
		"bone_monarch":
			return BossBoneMonarch.new(self, e)
	return BossTreant.new(self, e)


func update(delta: float) -> void:
	_update_shots(delta)
	_update_still(delta)
	_update_blasts(delta)
	# 강화 엘리트 알림: 게임 쪽 "엘리트 등장" 알림 뒤에 강화 이름을 넣은 알림으로 덮는다
	if not _elite_q.is_empty():
		game.hud.toast(Loc.f("엘리트 등장: %s", " / ".join(_elite_q)))
		_elite_q.clear()
	var di := 0
	while di < dangers.size():
		dangers[di][2] -= delta
		if dangers[di][2] <= 0.0:
			dangers.remove_at(di)
		else:
			di += 1
	_update_pools(delta)
	# 죽은 적 정리
	var i := 0
	while i < active.size():
		var e: Enemy = active[i]
		if not e.alive:
			active[i] = active[active.size() - 1]
			active.pop_back()
			e.sprite.hide()
			_free_aura(e)
			_pool.append(e)
		else:
			i += 1
	_grid.clear()
	_diving = 0
	_affix_normals = 0
	for e: Enemy in active:
		_grid.insert(e.pos, e)
		if not e.affixes.is_empty() and not e.champ:
			_affix_normals += 1
		if e.charge_state != 0 and e.def.has("dive"):
			_diving += 1

	var n := active.size()
	for k in n:
		var e: Enemy = active[k]
		if not e.alive:
			continue
		var target: Node2D = game.target_for(e.pos)
		var dir := Vector2.ZERO
		var dist := 0.0
		if target != null:
			var to: Vector2 = target.position - e.pos
			dist = to.length()
			if dist > 0.01:
				dir = to / dist
		var spd := e.speed
		if e.slow_t > 0.0:
			e.slow_t -= delta
			spd *= e.def.get("slow_mult", 0.55)
		_tick_status(e, delta)
		if not e.alive:
			continue
		if e.chill_t > 0.0:
			spd *= 1.0 - e.chill_n * (0.067 if _big(e) else 0.15)
		if not e.affixes.is_empty():
			_affix_tick(e, delta)
		# 빙결·기절·무력화: 제자리에 멈추고 행동·접촉 피해를 쉰다
		var held := e.freeze_t > 0.0 or e.stun_t > 0.0 or e.stag_t > 0.0
		if held:
			spd = 0.0
		if e.def.get("weave", false):
			e.phase += delta * 5.0
			dir = dir.rotated(sin(e.phase) * 0.6)
		var is_ghost: bool = e.def.get("ghost", false)
		if is_ghost:
			# 천천히 흔들리며 떠다니고, 4초마다 1.2초 동안 반투명해진다
			e.phase += delta * 1.6
			dir = dir.rotated(sin(e.phase) * 0.8)
			e.ghost_t += delta
			if e.ghost_t >= 4.0:
				e.ghost_t -= 4.0
			e.phased = e.ghost_t >= 2.8
			# 냉기 구슬: 가까운 플레이어에게 천천히 날아가 맞으면 냉각
			if not held and target != null:
				e.charge_cd -= delta
				if e.charge_cd <= 0.0:
					e.charge_cd = 7.0 + GameRng.rng.randf() * 3.0
					if dist < 140.0 and _shots.size() < MAX_GHOST_SHOTS:
						_shoot(e.pos + Vector2(0, -e.radius), (target.position - e.pos).normalized() * 62.0, e.dmg * 0.25, "chill")
		if e.def.has("ranged") and target != null:
			dir = _ranged_ai(e, target, dir, dist, delta, held)
		if held:
			dir = Vector2.ZERO
		elif e.def.get("charge", false):
			spd = _charge_ai(e, dir, spd, delta)
			if e.charge_state == 2:
				dir = e.charge_dir
		elif e.def.has("pounce"):
			spd = _pounce_ai(e, dir, dist, spd, delta)
			if e.charge_state == 2:
				dir = e.charge_dir
		if e.def.get("dive", false) and not held:
			spd = _dive_ai(e, target, dist, spd, delta)
			if e.charge_state == 2:
				dir = Vector2.ZERO
		if e.ai != null and held:
			_no_roll += 1
			e.ai.hold_tick(e, delta) # 빙결·기절 중에도 이미 띄운 예고는 제시간에 터진다 (예고 원과 어긋나지 않게)
			_no_roll -= 1
		elif e.ai != null:
			_no_roll += 1
			spd *= e.ai.update(e, delta, target)
			_no_roll -= 1
			if not e.alive:
				continue
		if e.def.get("heavy", false) or "iron" in e.affixes:
			e.knock = Vector2.ZERO
		# 서로 밀어내기 (유령, 내리꽂는 가고일은 무리를 통과한다)
		var sep := Vector2.ZERO
		if is_ghost or (e.charge_state == 2 and e.def.has("dive")):
			_tmp.clear()
		else:
			_grid.query(e.pos, e.radius * 2.0, _tmp)
		var cnt := 0
		for o: Enemy in _tmp:
			if o == e or not o.alive or o.phased or o.def.get("ghost", false):
				continue
			var d := e.pos - o.pos
			var md := e.radius + o.radius
			var d2 := d.length_squared()
			if d2 < md * md and d2 > 0.0001:
				var dl := sqrt(d2)
				var w := 0.2 if e.elite else 1.0
				sep += d / dl * (md - dl) * w
				cnt += 1
				if cnt >= 6:
					break
		if e.walk and spd > 0.0:
			dir = game.props.steer(e.pos, dir, e.radius, 1.0 if (e.id & 1) == 1 else -1.0) # 장애물 둘레로 돌아간다
		e.pos += dir * spd * delta + sep * 0.5 + e.knock * delta
		e.pos = game.clamp_arena(e.pos, e.radius)
		if e.walk:
			e.pos = game.props.resolve(e.pos, e.radius)
		e.knock = e.knock.move_toward(Vector2.ZERO, 700.0 * delta)
		# 접촉 피해: 닿아 있는 동안 매 프레임 깎지 않고, 0.5초마다 한 대(초당 피해 × 0.5)씩 친다 (초당 피해는 예전과 같다).
		# (같은 방향으로 함께 움직이면 계속 붙어 있어 체력이 한꺼번에 녹던 문제)
		e.contact_cd = maxf(e.contact_cd - delta, 0.0)
		if e.bite_t > 0.0:
			e.bite_t -= delta
			if target != null and not held and dist < e.radius + target.radius + 6.0 and e.def.has("charge_status"):
				e.bite_t = 0.0
				target.apply_status(e.def.charge_status, e.dmg * 0.35)
		if target != null and not held and dist < e.radius + target.radius and e.contact_cd <= 0.0:
			e.contact_cd = CONTACT_CD
			# 튕겨 내기는 하지 않는다 (해 보니 붙어 있는 시간이 줄어 받는 피해가 절반 아래로 떨어져 너무 쉬워짐)
			taken_src = e.kind
			var th: float = target.apply_contact(e.dmg * CONTACT_CD)
			taken_src = "other"
			if e.charge_state == 2 and e.def.has("charge_status"):
				target.apply_status(e.def.charge_status, e.dmg * 0.35) # 출혈 등 지속 피해는 접촉 피해의 35%/초
			if not target.alive:
				print("[enemy] player down by %s contact t=%.0f" % [e.kind, game.time])
			if th > 0.0:
				e.thorn_acc += e.dmg * CONTACT_CD * th * target.might()
				if e.thorn_acc >= 4.0:
					var amt := e.thorn_acc
					e.thorn_acc = 0.0
					_tagged_damage(Loc.t("가시"), e, amt, target.position, 30.0, true, target, "")
		if e.vuln_t > 0.0:
			e.vuln_t -= delta
		if e.mark_t > 0.0:
			e.mark_t -= delta
		# 화상
		if e.burn_t > 0.0:
			e.burn_t -= delta
			e.burn_tick -= delta
			if e.burn_tick <= 0.0:
				e.burn_tick = 0.5
				_tagged_damage(Loc.t("dot:화상"), e, e.burn_dps * 0.5, Vector2.INF, 0.0, true, null, Elem.FIRE)
		# 표시
		var sp := e.sprite
		sp.position = e.pos + Vector2(0, -e.lift)
		if e.aura != null:
			e.aura.position = e.pos + (Vector2(0, 1) if e.aura.z_index > 0 else Vector2.ZERO)
		if is_ghost:
			sp.modulate.a = 0.35 if e.phased else 0.85
		if e.def.get("tilt", false):
			_face_tilt(e, dir, spd, held, delta)
		elif absf(dir.x) > 0.1:
			sp.flip_h = dir.x < 0.0
		if not e.anim_walk.is_empty():
			_animate(e, spd, held)
		if e.flash > 0.0:
			# 피격: 하얗게 번쩍 + 납작하게 찌그러짐 (번쩍이는 동안만 같은 모양이라 참가자 전송량이 늘지 않는다)
			e.flash -= delta
			var sc: float = e.base_scale
			if e.flash > 0.0:
				# 2026-12-12 사용자: "적이 피격시 너무 밝게 번쩍이는데 조금 어둡게" (3.6·3.0 → 2.2·1.9)
				sp.self_modulate = Color(2.2, 2.05, 2.05) if _big(e) or e.ai != null else Color(1.9, 1.9, 1.9)
				sp.scale = Vector2(sc * 1.12, sc * 0.9) if _big(e) or e.ai != null else Vector2(sc * 1.22, sc * 0.82)
			else:
				sp.scale = Vector2(sc, sc)
				sp.self_modulate = _status_tint(e)
		elif e.mark_t > 0.0:
			sp.self_modulate = Color(2.0, 0.5, 1.4)
		elif e.charge_state == 1:
			sp.self_modulate = Color(2.2, 0.6, 0.9)
		elif e.ai != null and e.ai.winding():
			sp.self_modulate = Color(1.8, 1.2, 0.7)
		else:
			sp.self_modulate = _status_tint(e)
		_status_overlay(e)


## 원거리 적: 사거리 안쪽 가장자리를 맴돌며 쏜다. 너무 가까우면 물러서고, 멀면 다가간다.
## charge_state 1 = 조준 중 (붉게 번쩍, 멈춤). 조준이 끝나면 쏜다.
func _ranged_ai(e: Enemy, target: Node2D, dir: Vector2, dist: float, delta: float, held: bool) -> Vector2:
	var rd: Dictionary = e.def.ranged
	var rng_: float = rd.range
	if held:
		e.charge_state = 0
		return dir
	if e.charge_state == 1:
		e.charge_t -= delta
		if e.charge_t <= 0.0:
			e.charge_state = 0
			if rd.get("mode", "") == "ground":
				# 바닥 공격: 대상 발밑에 예고 원 -> 잠시 뒤 터진다. 움직이면 피한다
				if _blasts.size() < MAX_BLASTS:
					var gr: float = rd.get("ground_r", 30.0)
					var gt: float = float(rd.get("ground_t", 1.0)) * Game.tele_mult()
					var at: Vector2 = target.position
					# 같은 사람 발밑에 이미 바닥 공격 예고가 있으면 이번엔 쉰다 (여럿이 겹쳐 쫓아오지 않게)
					for b: Array in _blasts:
						if b.size() > 5 and b[5] and (b[0] as Vector2).distance_to(at) < gr * 2.0:
							return Vector2.ZERO
					game.fx.telegraph(at, gr, gt)
					add_danger(at, gr, gt + 0.15)
					_blasts.append([at, gr, gt, float(rd.shot_dmg) * _shot_scale(e), e.kind, true, str(rd.get("status", ""))])
					if not _ground_logged:
						_ground_logged = true
						print("[enemy] first ground attack by %s t=%.0f" % [e.kind, game.time])
				return Vector2.ZERO
			var n := int(rd.get("count", 1))
			var spread: float = rd.get("spread", 0.0)
			var aim := (target.position - e.pos).angle()
			for k in n:
				if _shots.size() >= MAX_SHOTS:
					break
				var a := aim + (k - (n - 1) * 0.5) * spread
				_shoot(e.pos + Vector2(0, -e.radius), Vector2.RIGHT.rotated(a) * float(rd.shot_speed), float(rd.shot_dmg) * _shot_scale(e), rd.get("status", ""), rd.get("look", "orb"))
		return Vector2.ZERO
	e.charge_cd -= delta
	if e.charge_cd <= 0.0 and dist < rng_ * 1.15:
		e.charge_cd = float(rd.cd) * (0.85 + GameRng.rng.randf() * 0.3)
		e.charge_state = 1
		e.charge_t = 0.45
		return Vector2.ZERO
	if dist < rng_ * 0.6:
		return -dir # 물러선다
	if dist < rng_:
		# 옆걸음 (적마다 방향이 다르다)
		return dir.rotated(PI * 0.5 if sin(e.phase) > 0.0 else -PI * 0.5) * 0.6
	return dir


## 투사체 피해도 접촉 피해처럼 체력 배율을 조금 따라간다 (후반에 간지러우면 안 되므로)
func _shot_scale(e: Enemy) -> float:
	return clampf(sqrt(e.max_hp / float(e.def.hp)), 1.0, 3.0)


func _charge_ai(e: Enemy, dir: Vector2, spd: float, delta: float) -> float:
	match e.charge_state:
		0:
			e.charge_cd -= delta
			if e.charge_cd <= 0.0:
				e.charge_state = 1
				e.charge_t = 0.7
				e.charge_dir = dir
		1:
			e.charge_t -= delta
			if e.charge_t <= 0.0:
				e.charge_state = 2
				e.charge_t = 0.65
				game.fx.shake(2.0)
			return 0.0
		2:
			e.charge_t -= delta
			if e.charge_t <= 0.0:
				e.charge_state = 0
				e.charge_cd = 3.5
			return spd * 5.0
	return spd


## 늑대 덮치기: 0 달리기 -> (range 안) 1 웅크림(멈춤, 방향 고정) -> 2 덮치기(속도 × mult) -> 쉬었다 다시
func _pounce_ai(e: Enemy, dir: Vector2, dist: float, spd: float, delta: float) -> float:
	var pd: Dictionary = e.def.pounce
	match e.charge_state:
		0:
			e.charge_cd -= delta
			if e.charge_cd <= 0.0 and dist < float(pd.range) and dir != Vector2.ZERO:
				e.charge_state = 1
				e.charge_t = float(pd.wind)
				e.charge_dir = dir
		1:
			e.charge_t -= delta
			if e.charge_t <= 0.0:
				e.charge_state = 2
				e.charge_t = float(pd.leap)
				e.bite_t = float(pd.leap) + 0.25
			return 0.0
		2:
			e.charge_t -= delta
			if e.charge_t <= 0.0:
				e.charge_state = 0
				e.charge_cd = float(pd.cd) * (0.8 + 0.4 * GameRng.rng.randf())
			return spd * float(pd.mult)
	return spd


## 가고일: 걷다가 가까워지면 대상 위치에 예고 원 -> 잠시 뒤 그 자리로 내리꽂혀 범위 피해.
## charge_state 0 걷기, 1 떠올라 예고, 2 내리꽂기. 돌려주는 값은 이번 프레임 걷는 속도.
func _dive_ai(e: Enemy, target: Node2D, dist: float, spd: float, delta: float) -> float:
	var r: float = e.def.get("dive_r", 24.0)
	match e.charge_state:
		0:
			e.charge_cd -= delta
			e.lift = move_toward(e.lift, 0.0, 60.0 * delta)
			if e.charge_cd <= 0.0 and target != null and dist < 150.0:
				if _diving >= MAX_DIVERS:
					# 동시에 여러 마리가 덮치지 않게 순서를 기다린다
					e.charge_cd = 0.4 + GameRng.rng.randf() * 0.6
					return spd
				_diving += 1
				e.charge_state = 1
				e.charge_t = 0.8 * Game.tele_mult()
				e.tgt = target.position
				game.fx.telegraph(e.tgt, r, e.charge_t + 0.18)
		1:
			e.charge_t -= delta
			e.lift = move_toward(e.lift, 18.0, 40.0 * delta)
			if e.charge_t <= 0.0:
				e.charge_state = 2
				e.charge_t = 0.18
			return 0.0
		2:
			e.charge_t -= delta
			var step := e.tgt - e.pos
			var k := clampf(delta / maxf(e.charge_t + delta, 0.001), 0.0, 1.0)
			e.pos += step * k
			e.lift = move_toward(e.lift, 0.0, 120.0 * delta)
			if e.charge_t <= 0.0:
				e.pos = e.tgt
				e.lift = 0.0
				e.charge_state = 0
				e.charge_cd = 4.0 + GameRng.rng.randf() * 1.5
				game.fx.ring(e.tgt, r * 1.2, Color(0.9, 0.8, 1.0), 0.35)
				game.fx.shake(1.5)
				hit_players(e.tgt, r, e.def.get("dive_dmg", 20.0), e.kind + " dive", "shock")
				game.fx.play("en_lightning", e.tgt, 1.2, Color(1.4, 1.4, 1.2), 14.0, true, 0.0, 4.0)
			return 0.0
	return spd


## pos 에서 r 안에 있는 살아 있는 플레이어에게 amount 피해. 맞힌 수를 돌려준다.
## 보스·가고일의 예고 공격 판정. 플레이어 참조를 들고 있지 않고 쏘는 순간 찾는다.
## tag: 로그용 공격 이름. 이 공격으로 쓰러지면 로그를 남긴다 (밸런스 확인용).
## 스테이지 피해 배율 (Game.stage_dmg). 투사체·예고 공격·바닥 웅덩이에 곱한다 (닿는 피해는 Game.contact_scale 에서)
func _stage_dmg() -> float:
	return game.stage_dmg() if game != null and game.has_method("stage_dmg") else 1.0


func hit_players(pos: Vector2, r: float, amount: float, tag := "", status := "", status_v := 0.0) -> int:
	var n := 0
	for p in game.players:
		if is_instance_valid(p) and p.alive and p.position.distance_to(pos) <= r + p.radius:
			var pid: int = p.get_instance_id()
			if game.time < _hit_until.get(pid, -1.0):
				continue
			_hit_until[pid] = game.time + HIT_GRACE
			taken_src = "atk:" + (tag if tag != "" else "?")
			p.take_damage(amount * _stage_dmg())
			taken_src = "other"
			if status != "":
				p.apply_status(status, status_v * _stage_dmg())
			n += 1
			if not p.alive and tag != "":
				print("[enemy] player down by %s t=%.0f" % [tag, game.time])
	return n


## src: 피해를 준 플레이어 (직업 패시브 적용용). 없으면 null.
## elem: 속성 (Elem). proc 가 true 면 상태이상을 걸고 반응을 일으킨다.
## 지속 피해(화상·중독·출혈 틱)와 반응 피해는 proc=false 로 불러 연쇄를 막는다.
## 피해 주기. src(때린 사람)가 내가 아니면 그 사이 이펙트(반응·숫자·처치 터짐)를 내 화면에서 옅게 한다 (Fx.other)
const KNOCK_MAX := 260.0


func damage(e: Enemy, amount: float, from_pos := Vector2.INF, knock := 0.0, crit := false, dot := false, src: Node2D = null, elem := "", proc := true) -> void:
	var keep: bool = game.fx.other
	var keep_peer: int = game.fx.src_peer
	var who: Node2D = src if src != null else (e.dot_src if dot else null)
	if who != null and is_instance_valid(who) and who is Player:
		game.fx.other = who != game.local_player
		game.fx.src_peer = (who as Player).peer_id
	if src != null and is_instance_valid(src) and src is Player:
		# 혼자 하기의 AI 파티원은 공격력이 약하다 (사람보다 잘 피하고 셋이 함께 싸우면 너무 쉬워서)
		if (src as Player).follow != null:
			amount *= Game.AI_POWER
		# 장비 추가 옵션 '보스·엘리트 피해'
		# 사냥꾼은 직업 자체에 보스·엘리트 피해가 있다 (class_defs "boss")
		var bm: float = (src as Player).m("boss") + float((src as Player).cdef.get("boss", 0.0))
		if bm > 0.0 and (e.champ or e.def.get("boss", false)):
			amount *= 1.0 + bm
	_damage(e, amount, from_pos, knock, crit, dot, src, elem, proc)
	game.fx.other = keep
	game.fx.src_peer = keep_peer


func _damage(e: Enemy, amount: float, from_pos := Vector2.INF, knock := 0.0, crit := false, dot := false, src: Node2D = null, elem := "", proc := true) -> void:
	if not e.alive:
		return
	if e.shield_n > 0 and not dot and _shield_block(e):
		return
	var be := Elem.base(elem)
	if proc and be != "":
		if be in e.def.get("weak", []):
			amount *= 1.25
		elif be in e.def.get("resist", []):
			amount *= 0.75
		if be == Elem.HOLY and e.def.get("undead", false):
			amount *= 1.3
		amount = _react(e, be, amount, knock)
		if not e.alive:
			return
	if e.vuln_t > 0.0:
		amount *= 1.0 + e.vuln_amt
	if e.shock_t > 0.0:
		amount *= 1.08 if _big(e) else 1.15
	if e.stag_t > 0.0:
		amount *= 1.3
	if e.phased:
		amount *= 0.5
	if src != null:
		if src.class_id == "hunter" and e.hp < e.max_hp * 0.2:
			amount *= 2.0
		elif src.class_id == "priest" and e.def.get("undead", false):
			amount *= 1.5
	if not dot and "iron" in e.affixes:
		amount *= EnemyDefs.AFFIXES.iron.taken_e if e.champ else EnemyDefs.AFFIXES.iron.taken
	var hp_before := maxf(e.hp, 0.0)
	e.hp -= amount
	var tg := dmg_tag if dmg_tag != "" else Loc.t("기타")
	dmg_by[tg] = dmg_by.get(tg, 0.0) + minf(amount, hp_before)
	# 흡혈 장비 등: 실제로 깎인 체력만 (넘친 피해·보호막에 막힌 피해 제외). 방장에서만 돈다
	if src != null and is_instance_valid(src) and src.has_method("on_damage_dealt"):
		src.on_damage_dealt(minf(amount, hp_before))
	if not dot:
		# 엘리트·보스는 더 오래 번쩍여 묵직하게
		e.flash = 0.12 if _big(e) or e.ai != null else 0.08
	if knock > 0.0 and from_pos != Vector2.INF and not e.elite and "iron" not in e.affixes:
		e.knock += (e.pos - from_pos).normalized() * knock
		# 2026-12-12 (사용자: "갑자기 적들이 엄청 뒤로 튕겨져 나가는 이유는 뭘까?", "화염탄 중복 효과 아닐까?"):
		# 화염구 폭발 + 감전된 적마다 터지는 과부하(160)가 한 적에 여러 번 겹쳐 밀림이 끝없이 쌓였다 (측정 최대 4063 = 수천 px).
		# 쌓여도 KNOCK_MAX 까지만 (약 50px 밀림)
		e.knock = e.knock.limit_length(KNOCK_MAX)
	game.fx.damage_number(e.pos + Vector2(0, -e.radius * 2.0), amount, crit, dot, elem)
	if proc and elem != "" and e.hp > 0.0:
		_apply_status(e, elem, amount, knock, src)
	if e.hp <= 0.0:
		_kill(e)


func _kill(e: Enemy) -> void:
	e.alive = false
	e.sprite.hide()
	_free_aura(e)
	if e.ai != null:
		e.ai.on_death(e) # 승리 처리(enemy_killed) 전에 로그를 남긴다
		e.ai = null
	if not e.def.has("death_blast"):
		game.fx.death_burst(e.pos, e.def.tint, e.elite) # 부푼 시체는 몸이 남아 부풀다 터진다 (아래)
	_on_status_death(e)
	if e.def.has("death_pool") and _pools.size() < MAX_POOLS:
		_add_pool(e.pos, e.def.death_pool)
	if e.def.has("split"):
		for s in 2:
			var off := Vector2.RIGHT.rotated(GameRng.rng.randf() * TAU) * 6.0
			var c := spawn(e.def.split, e.pos + off, e.max_hp / e.def.hp, false)
			c.knock = off * 20.0
	# 죽으면 터지는 종류 (부푼 시체): 예고 원 뒤 폭발이 플레이어를 다치게 한다 (2026-12-08)
	if e.def.has("death_blast") and _blasts.size() < MAX_BLASTS:
		var db: Dictionary = e.def.death_blast
		var br: float = db.r
		var bt: float = float(db.delay) * Game.tele_mult()
		game.fx.telegraph_soft(e.pos, br, bt)
		add_danger(e.pos, br, bt + 0.15)
		# 몸을 남겨 부풀게 한다 (2026-12-09, 사용자: "부푼 시체는 터지는 모습을 리얼하게"). 협동은 적 그림처럼 동기화된다
		var cs: Sprite2D = _corpse_pool.pop_back() if not _corpse_pool.is_empty() else null
		if cs == null:
			cs = Sprite2D.new()
			add_child(cs)
		cs.texture = e.sprite.texture
		cs.offset = e.sprite.offset
		cs.flip_h = e.sprite.flip_h
		cs.rotation = 0.0
		cs.position = e.pos
		cs.scale = Vector2.ONE * e.base_scale
		cs.modulate = Color.WHITE
		cs.self_modulate = Color.WHITE
		cs.z_index = e.sprite.z_index
		cs.show()
		_blasts.append([e.pos, br, bt, e.dmg * float(db.mult) * _shot_scale(e), e.kind, false, "", cs, bt, e.base_scale])
	var xp: int = e.def.xp
	if not e.affixes.is_empty():
		xp *= 1 << e.affixes.size() # 강화 하나당 ×2
		_affix_death(e)
	enemy_killed.emit(e.pos, e.kind, xp, e.elite)


## p 에서 r 안에 닿는 살아 있는 적을 out 에 담는다.
func in_radius(p: Vector2, r: float, out: Array) -> void:
	out.clear()
	_grid.query(p, r + 20.0, _tmp2)
	for e: Enemy in _tmp2:
		if e.alive and e.pos.distance_squared_to(p) <= (r + e.radius) * (r + e.radius):
			out.append(e)


func nearest(p: Vector2, max_r: float, exclude := {}) -> Enemy:
	var best: Enemy = null
	var bd := max_r * max_r
	for e: Enemy in active:
		if not e.alive or exclude.has(e.id):
			continue
		var d := e.pos.distance_squared_to(p)
		if d < bd:
			bd = d
			best = e
	return best


## 가까운 적부터 count 마리. 투사체 여러 발을 서로 다른 적에게 보낼 때 쓴다.
func nearest_n(p: Vector2, max_r: float, count: int) -> Array:
	var cand: Array = []
	var r2 := max_r * max_r
	for e: Enemy in active:
		if e.alive:
			var d := e.pos.distance_squared_to(p)
			if d < r2:
				cand.append([d, e])
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array = []
	for k in mini(count, cand.size()):
		out.append(cand[k][1])
	return out


func random_in_range(p: Vector2, max_r: float) -> Enemy:
	var cand: Array = []
	var r2 := max_r * max_r
	for e: Enemy in active:
		if e.alive and e.pos.distance_squared_to(p) < r2:
			cand.append(e)
	if cand.is_empty():
		return null
	return cand[GameRng.rng.randi() % cand.size()]


## 범위 안에서 체력 비율이 가장 낮은 적 (처형의 춤).
func weakest_in_range(p: Vector2, max_r: float) -> Enemy:
	var best: Enemy = null
	var br := INF
	var r2 := max_r * max_r
	for e: Enemy in active:
		if e.alive and e.pos.distance_squared_to(p) < r2:
			var r := e.hp / e.max_hp + (0.0 if e.elite else 0.01) + e.pos.distance_squared_to(p) * 0.000001
			if r < br:
				br = r
				best = e
	return best


## 범위 안에서 최대 체력이 가장 큰 적 (표식, 금서).
func toughest_in_range(p: Vector2, max_r: float) -> Enemy:
	var best: Enemy = null
	var bh := -1.0
	var r2 := max_r * max_r
	for e: Enemy in active:
		if e.alive and e.pos.distance_squared_to(p) < r2 and e.hp > bh:
			bh = e.hp
			best = e
	return best


## HUD 체력바에 보일 적: 보스가 있으면 보스, 아니면 엘리트, 아니면 강화된 미니 엘리트.
## 체력바 이름은 def.name 이라 강화 이름("신속 · 강철 거대 해골")이 참가자 화면에도 그대로 나온다.
func elite_alive() -> Enemy:
	var found: Enemy = null
	var champ: Enemy = null
	for e: Enemy in active:
		if e.alive and e.def.get("boss", false):
			return e
		if found == null and e.alive and e.elite:
			found = e
		elif champ == null and e.alive and e.champ:
			champ = e
	return found if found != null else champ


# ---------------------------------------------------------------- 속성 상태이상과 반응

## 반응 횟수 (시험 로그용)
var rx_count := {}
## 측정: 지금 피해를 주는 출처 (무기 id, "ult", "rx:반응", "dot:화상" ...)와 출처별로 실제로 깎은 체력 (방장에서만 센다)
var dmg_tag := ""
var dmg_by := {}
## 측정: 플레이어가 받은 피해를 출처(적 종류·공격 이름)별로 (--quit-at 보고서용)
var taken_src := "other"
var taken_by := {}
var _chain_depth := 0
var _tmp3: Array = []


## 보스·엘리트·미니 엘리트(heavy): 빙결·기절·경직 대신 무력화 게이지
func _big(e: Enemy) -> bool:
	return e.elite or e.def.get("heavy", false)


func _tick_status(e: Enemy, delta: float) -> void:
	if e.react_cd > 0.0:
		e.react_cd -= delta
	if e.chill_t > 0.0:
		e.chill_t -= delta
		if e.chill_t <= 0.0:
			e.chill_n = 0
	if e.freeze_t > 0.0:
		e.freeze_t -= delta
	if e.freeze_imm > 0.0:
		e.freeze_imm -= delta
	if e.shock_t > 0.0:
		e.shock_t -= delta
	if e.stun_t > 0.0:
		e.stun_t -= delta
	if e.stun_imm > 0.0:
		e.stun_imm -= delta
	if e.stag_t > 0.0:
		e.stag_t -= delta
	if e.poison_t > 0.0:
		e.poison_t -= delta
		e.poison_tick -= delta
		if e.poison_tick <= 0.0:
			e.poison_tick = 0.5
			_tagged_damage(Loc.t("dot:중독"), e, e.poison_n * e.poison_unit * 0.5, Vector2.INF, 0.0, true, null, Elem.POISON)
		if e.poison_t <= 0.0:
			e.poison_n = 0
	if e.bleed_t > 0.0 and e.alive:
		e.bleed_t -= delta
		e.bleed_tick -= delta
		if e.bleed_tick <= 0.0:
			e.bleed_tick = 0.5
			# 움직이는 동안 2배 (멈춰 있으면 절반만)
			var moving := e.freeze_t <= 0.0 and e.stun_t <= 0.0 and e.stag_t <= 0.0
			_tagged_damage(Loc.t("dot:출혈"), e, e.bleed_dps * 0.5 * (2.0 if moving else 1.0), Vector2.INF, 0.0, true, null, Elem.BLADE)


func _apply_status(e: Enemy, elem: String, amount: float, knock: float, src: Node2D) -> void:
	if elem in e.def.get("immune", []):
		return
	# 주술 패시브: 상태이상 위력·지속 증가
	var pw: float = src.status_power() if src != null and is_instance_valid(src) else 1.0
	if src != null and is_instance_valid(src):
		e.dot_src = src
	var big := _big(e)
	match elem:
		Elem.FIRE:
			# 화상: 3초 동안 맞힌 피해의 60%. 다시 맞으면 시간 갱신, 강한 쪽 유지
			if "fire" in e.def.get("resist", []):
				return # 불에 강한 적(잿불 주술사)은 불붙지 않는다
			var dps := amount * 0.6 / 3.0 * pw
			e.burn_dps = maxf(e.burn_dps if e.burn_t > 0.0 else 0.0, dps)
			e.burn_t = maxf(e.burn_t, 3.0 * pw)
		Elem.COLD:
			e.chill_t = 2.0 * pw
			if e.freeze_t > 0.0:
				return
			if e.chill_n >= 3:
				if big:
					_stagger(e, 20.0)
				elif e.freeze_imm <= 0.0:
					e.freeze_t = 1.5 * pw
					e.freeze_imm = e.freeze_t + 3.0
					e.chill_n = 0
			else:
				e.chill_n += 1
		Elem.LIGHT:
			e.shock_t = 3.0 * pw
			e.shock_hit = maxf(e.shock_hit, amount * 0.6)
		Elem.POISON:
			var add := 2 if e.vuln_t > 0.0 else 1 # 부식: 취약하면 2배로 쌓인다
			e.poison_n = mini(e.poison_n + add, 10)
			e.poison_t = 4.0 * pw
			e.poison_unit = maxf(e.poison_unit, amount * 0.12 * pw)
		Elem.DARK:
			if e.vuln_t <= 0.0:
				e.vuln_amt = 0.0
			e.vuln_amt = maxf(e.vuln_amt, (0.1 if big else 0.2))
			e.vuln_t = maxf(e.vuln_t, 4.0 * pw)
		Elem.HOLY:
			if big:
				_stagger(e, 6.0)
			elif e.stun_imm <= 0.0:
				e.stun_t = 0.6 * pw
				e.stun_imm = 2.0
		Elem.PHYS, Elem.BLADE:
			if knock >= 60.0:
				if big:
					_stagger(e, 3.0)
				elif e.stun_imm <= 0.0:
					e.stun_t = 0.3
					e.stun_imm = 1.0
			if elem == Elem.BLADE:
				e.bleed_dps = maxf(e.bleed_dps if e.bleed_t > 0.0 else 0.0, amount * 0.15 * pw)
				e.bleed_t = 3.0 * pw


## 궁극기 끌어당기기 (기사 철의 성채, 처형인 처형의 춤, 2026-12-09): 반경 r 안의 적을 center 쪽으로 초당 spd 만큼 끈다.
## 가운데 near 안까지는 끌지 않는다. 끌리는 동안은 밀려남(knock)을 지운다 (기사 기술이 계속 밀어내도 모여 있게).
## 큰 적(엘리트·무거운 적)은 0.35배, 보스는 끌지 않는다. 끌린 적 수를 돌려준다
func pull_to(center: Vector2, r: float, spd: float, delta: float, near := 24.0) -> int:
	var n := 0
	var r2 := r * r
	for e: Enemy in active:
		if not e.alive or e.ai != null:
			continue
		var d := center - e.pos
		var l2 := d.length_squared()
		if l2 > r2 or l2 < near * near:
			continue
		var l := sqrt(l2)
		var k := 0.35 if _big(e) else 1.0
		e.pos += d / l * minf(spd * k * delta, l - near)
		e.knock = Vector2.ZERO
		if e.walk:
			e.pos = game.props.resolve(e.pos, e.radius)
		n += 1
	return n


## 보스·엘리트: 빙결·기절·경직 대신 게이지가 찬다. 가득 차면 2초 무력화, 다음엔 1.5배 필요.
## 궁극 노드 '묶기': 작은 적은 빙결, 큰 적(엘리트·보스)은 무력화 게이지를 크게 채운다
func hold(e: Enemy, t: float) -> void:
	if _big(e):
		_stagger(e, e.stag_need * 0.5)
	else:
		e.freeze_t = maxf(e.freeze_t, t)


func _stagger(e: Enemy, v: float) -> void:
	if e.stag_t > 0.0:
		return
	e.stag += v
	if e.stag >= e.stag_need:
		e.stag = 0.0
		e.stag_need *= 1.5
		e.stag_t = 2.0
		e.charge_state = 0
		game.fx.play("en_stagger", e.pos, 1.4, Color(1.6, 1.4, 1.0), 12.0, true, 0.0, e.radius * 2.6)
		game.fx.react_text(e.pos + Vector2(0, -e.radius * 3.0), Loc.t("무력화!"), Color(1.0, 0.85, 0.3))
		game.fx.shake(3.0)
		_count("stagger")


func _count(k: String) -> void:
	rx_count[k] = rx_count.get(k, 0) + 1


## 반응: 이번 타격의 속성(be)과 이미 걸린 상태이상이 만나면 터진다. 바뀐 피해량을 돌려준다.
func _react(e: Enemy, be: String, amount: float, knock: float) -> float:
	if e.react_cd > 0.0:
		return amount
	var name := ""
	var col := Color.WHITE
	match be:
		Elem.FIRE:
			if e.freeze_t > 0.0:
				# 증기 폭발: 얼음이 터지며 주변에 화염 피해, 빙결은 풀린다
				e.freeze_t = 0.0
				_splash(e, 44.0, amount * 1.0, 60.0, Loc.t("rx:증기 폭발"))
				game.fx.play("rx_steam", e.pos, 1.0, Color(1.3, 1.3, 1.3), 14.0, true, 0.0, 10.0)
				name = Loc.t("증기 폭발")
				col = Color(1.0, 0.75, 0.5)
			elif e.shock_t > 0.0:
				name = Loc.t("과부하")
		Elem.LIGHT:
			if e.burn_t > 0.0:
				name = Loc.t("과부하")
			elif e.chill_t > 0.0 or e.freeze_t > 0.0:
				# 전도: 냉각된 적 사이로 번개가 한 번 더 튄다
				var o := nearest(e.pos, 80.0, {e.id: true})
				if o != null:
					var pts: Array[Vector2] = [e.pos + Vector2(0, -e.radius), o.pos + Vector2(0, -o.radius)]
					game.fx.lightning(pts, Color(1.4, 2.4, 3.2))
					_tagged_damage(Loc.t("rx:전도"), o, amount * 0.5, e.pos, 0.0, false, null, Elem.LIGHT)
				game.fx.play("rx_conduction", e.pos, 1.0, Color(1.3, 1.5, 1.8), 16.0, true, 0.0, e.radius)
				name = Loc.t("전도")
				col = Color(0.6, 0.9, 1.0)
		Elem.PHYS:
			if e.freeze_t > 0.0 and not _big(e) and e.hp - amount <= e.max_hp * 0.15:
				# 파쇄: 얼어 있고 체력 15% 이하면 부서지고, 얼음 조각이 주변을 냉각
				game.fx.play("rx_shatter", e.pos, 1.0, Color(1.3, 1.4, 1.6), 14.0, true, 0.0, 10.0)
				in_radius(e.pos, 44.0, _tmp3)
				for o: Enemy in _tmp3:
					if o != e:
						o.chill_n = mini(o.chill_n + 1, 3)
						o.chill_t = 2.0
				e.react_cd = 0.5
				_count("shatter")
				game.fx.react_text(e.pos + Vector2(0, -e.radius * 3.0), Loc.t("파쇄"), Color(0.7, 0.95, 1.0))
				return e.hp + 1.0
		Elem.DARK:
			if e.poison_t > 0.0 and e.vuln_t <= 0.0:
				# 부식: 중독된 적이 취약해지면 독이 2배로 쌓인다 (쌓기는 _apply_status)
				e.poison_n = mini(e.poison_n * 2, 10)
				game.fx.play("rx_corrosion", e.pos, 0.8, Color(1.2, 1.3, 1.2), 12.0, true, 0.0, 8.0)
				name = Loc.t("부식")
				col = Color(0.7, 1.0, 0.4)
		Elem.POISON:
			if e.vuln_t > 0.0 and e.poison_n == 0:
				game.fx.play("rx_corrosion", e.pos, 0.8, Color(1.2, 1.3, 1.2), 12.0, true, 0.0, 8.0)
				name = Loc.t("부식")
				col = Color(0.7, 1.0, 0.4)
		Elem.HOLY:
			if e.vuln_t > 0.0:
				# 심판: 취약을 소모해 신성 피해 2배 (죽음의 표식은 남긴다)
				if e.mark_t <= 0.0:
					e.vuln_t = 0.0
				amount *= 2.0
				game.fx.play("rx_judgment", e.pos, 1.0, Color(1.4, 1.3, 1.1), 14.0, true, 0.0, 22.0)
				name = Loc.t("심판")
				col = Color(1.0, 0.85, 0.4)
	if name == Loc.t("과부하"): # 반응 이름은 보이는 글이라 언어에 따라 바뀐다
		# 과부하: 감전과 화염이 만나 작은 폭발과 넉백
		# 2026-12-07 0.6 → 0.4: 화염구 폭발과 겹쳐 마법사 피해의 12~15% 를 차지했다
		_splash(e, 38.0, amount * 0.4, 160.0, Loc.t("rx:과부하"))
		game.fx.play("rx_overload", e.pos, 0.9, Color(1.3, 1.3, 1.2), 14.0, true, 0.0, 10.0)
		col = Color(1.0, 0.9, 0.4)
	if name != "":
		e.react_cd = 0.5
		_count(name)
		game.fx.react_text(e.pos + Vector2(0, -e.radius * 3.0), name, col)
	return amount


## 반응 피해: 주변 적에게 (상태이상·반응 없이)
func _splash(e: Enemy, r: float, amount: float, knock: float, tag := "rx") -> void:
	in_radius(e.pos, r, _tmp3)
	for o: Enemy in _tmp3.duplicate():
		if o != e and o.alive:
			_tagged_damage(tag, o, amount, e.pos, knock, false, null, Elem.FIRE)


## 출처를 잠깐 바꿔 피해를 준다 (반응·지속 피해 측정용). 반응·상태이상은 다시 걸지 않는다
func _tagged_damage(tag: String, e: Enemy, amount: float, from_pos: Vector2, knock: float, dot: bool, src: Node2D, elem: String) -> void:
	var tg := dmg_tag
	dmg_tag = tag
	damage(e, amount, from_pos, knock, false, dot, src, elem, false)
	dmg_tag = tg


## 상태이상 중 죽은 적: 화상은 불똥, 감전은 번개, 중독은 독을 옮긴다
func _on_status_death(e: Enemy) -> void:
	if _chain_depth > 2:
		return
	_chain_depth += 1
	if e.burn_t > 0.0:
		var o := nearest(e.pos, 40.0, {e.id: true})
		if o != null and not (Elem.FIRE in o.def.get("immune", [])):
			o.burn_dps = maxf(o.burn_dps if o.burn_t > 0.0 else 0.0, e.burn_dps * 0.5)
			o.burn_t = maxf(o.burn_t, 2.0)
	if e.shock_t > 0.0 and e.shock_hit > 0.0:
		var o := nearest(e.pos, 90.0, {e.id: true})
		if o != null:
			var pts: Array[Vector2] = [e.pos + Vector2(0, -e.radius), o.pos + Vector2(0, -o.radius)]
			game.fx.lightning(pts, Color(2.6, 2.6, 1.2))
			_tagged_damage(Loc.t("rx:감전 전이"), o, e.shock_hit, e.pos, 0.0, false, null, Elem.LIGHT)
	if e.poison_n >= 2:
		var half := e.poison_n / 2
		in_radius(e.pos, 50.0, _tmp3)
		var k := 0
		for o: Enemy in _tmp3:
			if o == e or not o.alive or Elem.POISON in o.def.get("immune", []):
				continue
			o.poison_n = mini(o.poison_n + half, 10)
			o.poison_t = maxf(o.poison_t, 4.0)
			o.poison_unit = maxf(o.poison_unit, e.poison_unit)
			k += 1
			if k >= 3:
				break
	_chain_depth -= 1


## 상태이상 색조 (우선순위: 빙결 > 기절/무력화 > 감전 > 화상 > 냉각 > 중독 > 취약 > 둔화)
## 상태이상 겹침 그림 (assets/sprites/fx2/st2_<이름>_<번호>.png).
## 관리자 직속 Sprite2D 라 참가자에게도 보인다. 전송량 때문에 한 번에 ST_MAX 마리까지만, 6 프레임/초로만 바꾼다.
const ST_MAX := 18
const ST_FPS := 6.0
var _st_frames := {} # 이름 -> Array[Texture2D] (빈 배열이면 그림 없음)
var _st_pool: Array[Sprite2D] = []
var _st_live := 0


func _status_key(e: Enemy) -> String:
	if e.freeze_t > 0.0: return "freeze"
	if e.stag_t > 0.0 or e.stun_t > 0.0: return "stagger"
	if e.shock_t > 0.0: return "shock"
	if e.burn_t > 0.0: return "burn"
	if e.poison_t > 0.0: return "poison"
	if e.bleed_t > 0.0: return "bleed"
	if e.chill_t > 0.0 or e.slow_t > 0.0: return "chill"
	if e.vuln_t > 0.0 or e.mark_t > 0.0: return "vuln"
	return ""


func _st_tex(key: String) -> Array:
	if not _st_frames.has(key):
		var arr: Array[Texture2D] = []
		for i in 12:
			var path := "%sst2_%s_%d.png" % [FX2, key, i]
			if not ResourceLoader.exists(path):
				break
			arr.append(load(path))
		_st_frames[key] = arr
	return _st_frames[key]


func _status_overlay(e: Enemy) -> void:
	var key := _status_key(e) if e.alive and e.sprite.visible else ""
	var frames: Array = _st_tex(key) if key != "" else []
	if frames.is_empty():
		_free_status(e)
		return
	if e.st_spr == null:
		if _st_live >= ST_MAX:
			return
		e.st_spr = _st_pool.pop_back() if not _st_pool.is_empty() else null
		if e.st_spr == null:
			e.st_spr = Sprite2D.new()
			e.st_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			add_child(e.st_spr)
		_st_live += 1
		e.st_spr.show()
	var big := _big(e) or e.ai != null
	var k := clampf(e.radius / 9.0, 0.8, 2.2) * (1.15 if big else 1.0)
	var spr := e.st_spr
	spr.texture = frames[(int(game.time * ST_FPS) + e.id) % frames.size()]
	spr.scale = Vector2(k, k)
	# 그림 아래쪽이 발 근처에 오게 (적 몸 위에 겹친다)
	spr.position = e.pos + Vector2(0, -e.lift - 12.0 * k)
	spr.z_index = e.sprite.z_index + 1
	spr.self_modulate = Color(1, 1, 1, 0.78)


func _free_status(e: Enemy) -> void:
	if e.st_spr != null:
		e.st_spr.hide()
		_st_pool.append(e.st_spr)
		e.st_spr = null
		_st_live -= 1


## 경로 틀("..._%d.png")로 프레임을 읽는다. 하나라도 없으면 빈 배열 (그림 한 장으로)
func _frames(pat: String, n: int) -> Array:
	if pat == "":
		return []
	if _tex.has(pat):
		return _tex[pat]
	var out: Array = []
	for i in n:
		var p := pat % i
		if not ResourceLoader.exists(p):
			out = []
			break
		out.append(load(p))
	_tex[pat] = out
	return out


## 옆모습 네발짐승(늑대): 좌우는 확실히 옆으로 갈 때만 바꾸고(위아래로 달릴 때 떨지 않게),
## 위아래로 달리면 몸을 그쪽으로 기울인다(최대 약 30도). 기울기는 0.1 단위라 협동 전송량이 거의 늘지 않는다.
func _face_tilt(e: Enemy, dir: Vector2, spd: float, held: bool, delta: float) -> void:
	var sp := e.sprite
	if absf(dir.x) > 0.35:
		sp.flip_h = dir.x < 0.0
	var want := 0.0
	if not held and spd > 0.0 and dir != Vector2.ZERO:
		var a := atan2(dir.y, absf(dir.x)) # 아래로 가면 +, 위로 가면 -
		want = clampf(a, -0.55, 0.55) * (-1.0 if sp.flip_h else 1.0)
	var r := move_toward(float(sp.get_meta("tilt", 0.0)), want, delta * 3.0)
	sp.set_meta("tilt", r)
	sp.rotation = snappedf(r, 0.1)


## 걷기·달리기 프레임 넘기기: 빠르게 움직이거나 덮치는 중이면 달리기, 멈추면 첫 프레임
func _animate(e: Enemy, spd: float, held: bool) -> void:
	var fps: float = float(e.def.get("fps", 8.0))
	var set: Array = e.anim_walk
	if not e.anim_run.is_empty() and (e.charge_state >= 1 or spd > float(e.def.speed) * 1.3):
		set = e.anim_run
		fps *= 1.6
	var f := 0
	if e.charge_state == 2 and set == e.anim_run:
		f = set.size() - 1 # 덮치는 중: 달리기 마지막(도약) 자세로 고정
	elif held or spd <= 0.0:
		f = 0 # 멈춤·웅크림: 첫 프레임
	else:
		f = (int(game.time * fps) + e.id) % set.size()
	var t: Texture2D = set[f]
	if e.sprite.texture != t:
		e.sprite.texture = t


func _status_tint(e: Enemy) -> Color:
	if e.freeze_t > 0.0:
		return Color(1.5, 1.9, 2.6)
	if e.stun_t > 0.0 or e.stag_t > 0.0:
		return Color(2.0, 1.8, 0.7)
	var blink := int(game.time * 8.0) % 2 == 0
	if e.shock_t > 0.0 and blink:
		return Color(1.9, 1.9, 0.7)
	if e.burn_t > 0.0:
		return Color(1.7, 0.8, 0.45) if blink else Color(1.4, 0.95, 0.7)
	if e.chill_t > 0.0 or e.slow_t > 0.0:
		return Color(0.6, 0.95, 1.5)
	if e.poison_t > 0.0:
		return Color(0.75, 1.45, 0.6)
	if e.vuln_t > 0.0:
		return Color(1.35, 0.75, 1.55)
	return Color.WHITE


# ---------------------------------------------------------------- 적의 속성 공격 (냉기 구슬, 독 웅덩이)

const FX2 := "res://assets/sprites/fx2/"
const MAX_SHOTS := 30 # 동시에 날아다니는 적 투사체 최대 수
const MAX_BOSS_SHOTS := 70 # 보스 탄막은 더 많이 (일반 적 상한과 따로)
const MAX_GHOST_SHOTS := 6 # 그중 냉기 구슬 (많으면 피하기 어려움)
const MAX_POOLS := 6
var _shots: Array = [] # [sprite, pos, vel, 남은 시간, 피해, 상태]
var _shot_pool: Array[Sprite2D] = []
var _pools: Array = [] # [sprite, pos, 남은 시간, 반지름, 초당 피해]
var _pool_sprites: Array[Sprite2D] = []
var _orb_tex: Array[Texture2D] = []
## 보스 투사체 그림: 모양 -> [fx2 이름, 크기, 색, 수명, 그림 기본 방향(라디안)]
const SHOT_LOOKS := {
	"ice": ["bfx_ice_lance", 0.5, Color(1.2, 1.3, 1.5), 3.0, 0.0],
	"web": ["bfx_web_blob", 0.5, Color(1.2, 1.0, 1.3), 3.2, 0.0],
	"fire": ["bfx_meteor", 0.42, Color(1.3, 1.1, 1.0), 3.2, PI * 0.25],
	"bone": ["bfx_bone_spear", 0.5, Color(1.1, 1.1, 1.0), 2.6, 0.0],
}
var _look_tex := {} # 모양 -> Array[Texture2D]
var _pool_tex: Array[Texture2D] = []
var _anim_clock := 0.0


func _fx2_tex(arr: Array[Texture2D], name: String, n: int) -> Array[Texture2D]:
	if arr.is_empty():
		for i in n:
			var p := "%s%s_%d.png" % [FX2, name, i]
			if ResourceLoader.exists(p):
				arr.append(load(p))
	return arr


func _shoot(pos: Vector2, vel: Vector2, dmg: float, status: String, look := "frost") -> void:
	if dmg > 0.0:
		dmg *= _stage_dmg()
	var s: Sprite2D = _shot_pool.pop_back() if not _shot_pool.is_empty() else null
	if s == null:
		s = Sprite2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
		s.z_index = 4
		add_child(s)
	var tex := _fx2_tex(_orb_tex, "en_frost_orb", 4)
	if not tex.is_empty():
		s.texture = tex[0]
	s.scale = Vector2.ONE * 1.4
	s.self_modulate = Color(1.3, 1.6, 2.0)
	var life := 3.0
	match look:
		"arrow":
			s.scale = Vector2(2.4, 0.55) # 길쭉한 빛살
			s.self_modulate = Color(2.0, 1.7, 1.0)
			life = 1.8
		"dark":
			s.scale = Vector2.ONE * 1.6
			s.self_modulate = Color(1.6, 0.5, 2.0)
			life = 2.0 # 구슬 130px/s 로 사거리(190) 조금 넘게 (예전 55px/s · 4.6초)
	if SHOT_LOOKS.has(look):
		var lk: Array = SHOT_LOOKS[look]
		var arr: Array[Texture2D] = _look_tex.get(look, [] as Array[Texture2D])
		_look_tex[look] = _fx2_tex(arr, lk[0], 4)
		if not _look_tex[look].is_empty():
			s.texture = _look_tex[look][0]
			s.scale = Vector2.ONE * float(lk[1])
			s.self_modulate = lk[2]
		life = lk[3]
	s.position = pos
	s.rotation = vel.angle() - (float(SHOT_LOOKS[look][4]) if SHOT_LOOKS.has(look) else 0.0)
	s.show()
	_shots.append([s, pos, vel, life, dmg, status, look])


## 보여 주기만 하는 투사체 (판정 없음): 하늘에서 떨어지는 유성 등. t 초 뒤 to 에 닿는다
func show_falling(look: String, to: Vector2, t: float, from_off := Vector2(-70, -120)) -> void:
	if _shots.size() >= MAX_BOSS_SHOTS:
		return
	var from := to + from_off
	_shoot(from, (to - from) / maxf(t, 0.05), -1.0, "", look)
	_shots[_shots.size() - 1][3] = t


func _update_shots(delta: float) -> void:
	_anim_clock += delta
	var i := 0
	while i < _shots.size():
		var sh: Array = _shots[i]
		sh[1] += sh[2] * delta
		sh[3] -= delta
		var s: Sprite2D = sh[0]
		s.position = sh[1]
		if _look_tex.has(sh[6]):
			var la: Array = _look_tex[sh[6]]
			if not la.is_empty():
				s.texture = la[int(_anim_clock * 10.0 + i) % la.size()]
		elif not _orb_tex.is_empty() and sh[6] != "arrow":
			s.texture = _orb_tex[int(_anim_clock * 10.0 + i) % _orb_tex.size()]
		var gone: bool = sh[3] <= 0.0
		# 맵 장애물에 막힌다 (바닥 쪽 점으로. 장애물 안에서 쏜 것은 빠져나갈 때까지 둔다)
		if not gone and sh[4] >= 0.0 and game.props.blocks(sh[1] + Vector2(0, 10)) and not game.props.blocks(sh[1] - sh[2] * delta + Vector2(0, 10)):
			game.fx.play("dust", sh[1] + Vector2(0, 6), 0.7, Color(0.8, 0.75, 0.9), 16.0, false)
			gone = true
		if not gone and sh[4] >= 0.0: # 피해가 음수면 보여 주기만 (판정 없음)
			for p in game.players:
				if is_instance_valid(p) and p.alive and p.position.distance_to(sh[1] + Vector2(0, 10)) < p.radius + 5.0:
					taken_src = "shot:" + str(sh[6])
					p.take_damage(sh[4])
					taken_src = "other"
					if sh[5] != "":
						p.apply_status(sh[5])
					var hc := Color(1.3, 1.5, 1.8) if sh[6] == "frost" else (Color(2.0, 1.6, 1.0) if sh[6] == "arrow" else Color(1.6, 0.6, 2.0))
					game.fx.play("en_frost_hit", sh[1], 1.2, hc, 16.0, true)
					gone = true
					break
		if gone:
			s.hide()
			_shot_pool.append(s)
			_shots.remove_at(i)
		else:
			i += 1


## 정화(사제): 범위 안 적 투사체를 지운다
## 스테이지가 끝나면: 남은 적을 보상 없이 터뜨려 없앤다 (보물·분열·장판 없음)
func clear_all() -> void:
	var n := 0
	for e: Enemy in active:
		if e.alive:
			e.alive = false
			e.sprite.hide()
			_free_aura(e)
			if e.ai != null:
				e.ai = null
			# 연출은 24개까지만 (협동 묶음 하나에 이벤트가 80개까지라 넘치면 빠진다)
			if n < 24:
				game.fx.death_burst(e.pos, e.def.tint, false)
			n += 1
	clear_shots(Vector2.ZERO, INF)
	_blasts.clear()
	for pl: Array in _pools:
		pl[2] = 0.0


func clear_shots(pos: Vector2, r: float) -> void:
	var i := 0
	while i < _shots.size():
		if _shots[i][1].distance_to(pos) <= r:
			_shots[i][0].hide()
			_shot_pool.append(_shots[i][0])
			_shots.remove_at(i)
		else:
			i += 1


func _add_pool(pos: Vector2, dps: float) -> void:
	dps *= _stage_dmg()
	var s: Sprite2D = _pool_sprites.pop_back() if not _pool_sprites.is_empty() else null
	if s == null:
		s = Sprite2D.new()
		s.z_index = -1
		add_child(s)
	var tex := _fx2_tex(_pool_tex, "en_poison_pool", 4)
	if not tex.is_empty():
		s.texture = tex[0]
	s.scale = Vector2.ONE * 0.7
	s.self_modulate = Color(1, 1, 1, 0.85)
	s.position = pos
	s.show()
	_pools.append([s, pos, 2.5, 13.0, dps])


func _update_pools(delta: float) -> void:
	var i := 0
	while i < _pools.size():
		var pl: Array = _pools[i]
		pl[2] -= delta
		var s: Sprite2D = pl[0]
		if not _pool_tex.is_empty():
			s.texture = _pool_tex[int(_anim_clock * 6.0 + i) % _pool_tex.size()]
		s.modulate.a = clampf(pl[2] / 0.5, 0.0, 1.0)
		if pl[2] <= 0.0:
			s.hide()
			_pool_sprites.append(s)
			_pools.remove_at(i)
			continue
		i += 1
		for p in game.players:
			if is_instance_valid(p) and p.alive and p.position.distance_to(pl[1]) < pl[3] + p.radius:
				p.apply_status("poison", pl[4])


## 판 정리: 적 투사체와 웅덩이를 모두 지운다
func clear_hazards() -> void:
	dangers.clear()
	_blasts.clear()
	clear_shots(Vector2.ZERO, INF)
	for pl: Array in _pools:
		pl[0].hide()
		_pool_sprites.append(pl[0])
	_pools.clear()


## 자동 플레이용: pos 로 다가오는 적 투사체가 있거나 독 웅덩이 안이면 비켜설 방향
## 보스 예고 원·장판 (자동 조작이 피하는 데만 쓴다): [위치, 반지름, 남은 시간]
var dangers: Array = []


func add_danger(pos: Vector2, r: float, t: float) -> void:
	if dangers.size() < 80:
		dangers.append([pos, r, t])


func shot_dodge(pos: Vector2, r: float) -> Vector2:
	for d: Array in dangers:
		var away: Vector2 = pos + Vector2(0, 10) - d[0]
		if away.length() < d[1] + 12.0:
			return away.normalized() if away.length() > 0.5 else Vector2.RIGHT
	for pl: Array in _pools:
		var away: Vector2 = pos + Vector2(0, 10) - pl[1]
		if away.length() < pl[3] + 8.0:
			return away.normalized() if away.length() > 0.5 else Vector2.RIGHT
	for sh: Array in _shots:
		if sh[4] < 0.0:
			continue
		var to: Vector2 = pos - sh[1]
		var v: Vector2 = sh[2]
		if to.length() < r and to.dot(v) > 0.0:
			var side := v.orthogonal().normalized()
			return side if side.dot(to) > 0.0 else -side
	return Vector2.ZERO
