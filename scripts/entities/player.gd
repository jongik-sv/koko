class_name Player
extends Node2D
## 플레이어 캐릭터. 그룹 "players" 에 들어간다 (전역 싱글톤 아님).
## 입력은 자기 peer 의 로컬 플레이어만 읽는다. 판정(피해, 스킬 발사)은 authority 에서 돈다.
##
## 능력치 = 직업 기본값 × 패시브 × 시간제 버프. 버프는 오라가 매 틱 갱신한다.
## 버프 키: might, haste(공격 속도), area, speed, armor, crit, magnet, duration, all(전 능력치), amount

signal died(player: Player)
signal leveled_up(player: Player)

const ULT_TIME := 8.0
## 점멸: 짧은 순간이동 회피기
const BLINK_CD := 7.0
const BLINK_DIST := 84.0
## 체력 물약: 판을 시작할 때 3개를 갖고 시작, 정비 상점에서 더 사서 판 내내 들고 다니다 전투 중에 마신다 (H 키, HUD·터치 버튼)
const POTION_MAX := 3
## 뼈의 폭풍(강령술사 궁극 노드): 떨어지는 뼈 창 그림·떨어지는 높이
const BONE_TEX := preload("res://assets/sprites/fx/ice_shard_1.png")
const BONE_DROP := 110.0
const POTION_HEAL := 0.4 # 최대 체력의 40%
const POTION_CD := 1.0

var peer_id := 1
var class_id := "mage"
var cdef: Dictionary
var display_name := ""
var radius := 7.0
var base_max_hp := 100.0
var max_hp := 100.0
var hp := 100.0
var base_speed := 80.0
var facing := Vector2.RIGHT
var move_dir := Vector2.ZERO
## HUD 궁극기 버튼을 눌렀을 때 다음 틱에 쓴다
var ult_request := false
var blink_request := false
var blink_cd := 0.0
## 들고 있는 체력 물약 수 (판 동안 유지, 새 판은 0). 판정은 방장, 참가자는 NetSync 로 받는다
var potions := POTION_MAX # 판을 시작할 때 물약을 가득 채워 준다 (2026-12-08, 사용자: "게임 시작할 때 그냥 넣어줘")
var potion_cd := 0.0
var potion_request := false
## 테스트 보고용: 받은 피해 합계, 가장 낮았던 체력 비율
var dmg_taken := 0.0
var dmg_taken_contact := 0.0 # 측정: 그중 몸통 박치기 몫
var min_hp_ratio := 1.0
var downs := 0 # 이번 판 쓰러진 횟수 (협동 난이도 측정용)
## 최근 3초 받은 피해 (부딪힘 / 그 밖의 공격). 쓰러질 때 원인을 로그로 남긴다
var _recent := {"contact": 0.0, "hit": 0.0}
var _contact_flag := false
# 협동 (온라인)
## 쓰러짐: 체력 0 이면 bleed_t 동안 쓰러져 있다. 동료가 곁에 REVIVE_TIME 초 서 있으면 부활.
const BLEED_TIME := 30.0
const REVIVE_TIME := 3.0
const REVIVE_RANGE := 30.0
## 두 번째 숨 (2026-12-07, 사용자: "죽은 뒤 10초 카운트 하고 살아나는 것으로"): 쓰러진 채 이만큼 센 뒤 50%로 일어난다.
## 그동안은 보통 쓰러짐과 같아서 동료가 곁에 서면 더 빨리 일으킬 수 있고, 적은 쓰러진 사람을 노리지 않는다.
const SECOND_WIND_TIME := 10.0
var second_wind := false # 지금 쓰러짐이 두 번째 숨 대기인가 (bleed_t 가 남은 초)
var downed := false
var bleed_t := 0.0
var revive_progress := 0.0
## 예전 레벨업 카드 고르는 시간 (카드는 2026-12-10 스킬 트리로 바뀌어 늘 0). 동기화 자리(st[21])만 지킨다
var choose_t := 0.0
## 참가자가 보낸 입력 (방장 쪽에서 원격 플레이어를 움직일 때)
var remote_move := Vector2.ZERO
## 마우스 조준 방향 (참가자가 보낸 값). ZERO 면 이동 방향을 바라본다.
var remote_aim := Vector2.ZERO
## 적에게 받은 상태이상 (방장이 계산, 참가자는 status_bits 만 받는다)
var st_chill_n := 0
var st_chill_t := 0.0
var st_poison_t := 0.0
var st_poison_dps := 0.0
var st_poison_tick := 0.5
var st_shock_t := 0.0
var st_vuln_t := 0.0
var st_root_t := 0.0
var st_stun_t := 0.0
## 화상(잿불 주술사 바닥 불): 3초 동안 초당 피해. 출혈(늑대 덮치기): 4초 동안 초당 피해 + 이동 -15%
## (2026-12-09, 사용자: "주술사, 늑대는 캐릭터에 디버프를 넣으면 좋겠다")
var st_burn_t := 0.0
var st_burn_dps := 0.0
var st_bleed_t := 0.0
var st_bleed_dps := 0.0
var _dot_tick := 0.5
var _bleed_logged := false # 시험 로그
## 상태 표시용 비트: 1 냉각, 2 중독, 4 감전, 8 취약, 16 묶임, 32 경직, 64 화상, 128 출혈
var status_bits := 0
var _root_hint := false
var blink_offset := Vector2.ZERO
## 참가자: 입력 전송 간격
var _send_t := 0.0
var _last_anim := ""
var weapons: Array[Weapon] = []
var passives := {}
var train := {} # 단련 카드 몫 (Upgrades.TRAIN id -> 장 수). 캐릭터와 함께 저장된다
var level := 1
var xp := 0
var xp_next := 5
var pending_levels := 0
## 배운 성장 트리 노드 (스킬 포인트로 산다, 2026-12-10 트리 합치기)와 성소 등급 (판 안에서 노드를 찍으면 효과를 다시 합친다)
var talents: Array = []
var sanct_lo: Dictionary = {}
var ult_charge := 0.0
var ult_t := 0.0 # 궁극기 남은 시간 (HUD 표시용)
var ult_total := 1.0
var alive := true
var autoplay := false
## 무기 장식 그림(돌아가는 철퇴·낫·원반 등)을 붙일 곳: 사람마다 층 하나 (meta "op" = 주인 peer).
## 다른 사람 것은 옅게 (2026-12-09, 사용자: "다른 캐릭터의 회전체, 투사체 등은 좀 연하게").
## 협동: 방장 화면은 층 modulate 로, 참가자 화면은 NetSync 가 묶음을 만들 때 받는 사람 기준으로 옅게 한다.
var _dim_layers := {}
const OTHER_SPRITE_A := 0.3
## 동료·AI 의 회전체·투사체·공격 이펙트는 어둡고 옅게 (2026-12-09, 사용자: "너무 많이 나와서 어지럽다 … 어둡게")
const OTHER_TINT := Color(0.42, 0.42, 0.48, 0.16)


func fx_parent(base: Node) -> Node:
	var online := bool(game.get("_online"))
	if self == game.local_player and not online:
		return base
	var n: Node2D = _dim_layers.get(base)
	if n == null or not is_instance_valid(n):
		n = Node2D.new()
		n.set_meta("op", peer_id)
		n.modulate = Color.WHITE if self == game.local_player else OTHER_TINT
		base.add_child(n)
		_dim_layers[base] = n
	return n


## AI 파티원: 이 사람을 따라다닌다 (null 이면 자동 플레이처럼 혼자 돌아다닌다)
var follow: Player = null
const FOLLOW_NEAR := 70.0 # 이 안에서는 자유롭게 싸운다
const FOLLOW_FAR := 190.0 # 이보다 멀면 하던 일을 멈추고 돌아간다
const FOLLOW_BLINK := 330.0 # 이보다 멀면 순간이동으로 따라잡는다
## AI 파티원은 사람처럼 덜 피한다 (2026-12-08, 사용자: "좀 못 피하게 해. 사람처럼 어느 정도는 맞아야지").
## 2초마다 주사위: AI_CARELESS 확률로 1.4초 동안 한눈판다 (투사체·적을 피하지 않고 하던 대로 움직인다).
## 평소에도 적을 늦게 알아챈다 (피하는 거리 55 → AI_AVOID_R). 시험용 자동 플레이(follow 없음)는 그대로.
const AI_CARELESS := 0.5
const AI_AVOID_R := 32.0
var _ai_roll_t := 0.0
var _ai_lazy_t := 0.0
var game: Node

# 전투 상태
var buffs := {} # id -> {t, 키: 값...}
var shield := 0.0
var shield_t := 0.0
var invuln_t := 0.0
var taunt_t := 0.0
var taunt_r := 0.0
var thorns := 0.0
var dash_t := 0.0
var dash_vel := Vector2.ZERO
var auras: Array = [] # [반지름, 색] 발밑에 그릴 오라
## 판 밖 성장 (Meta.mods_for) + 장비 (Equipment.mods_of). 키는 meta.gd 맨 위 설명
var mods := {}
var meta_mods := {} # 스킬트리·성소 몫 (정비 때 스킬트리를 바꾸면 다시 받는다)
var equip := {} # 장비 칸 -> 아이템 (Equipment)
var gold := 0 # 이 플레이어의 금화 (협동은 각자 지갑)
var gold_earned := 0 # 이번 판에 번 금화 합 (판 보상 계산용, 쓴 만큼 줄지 않는다)
var revives_left := 0
var _storm_t := 0.0

var _sprite: AnimatedSprite2D
## 자연스러운 움직임 (2026-12-08, 사용자: "캐릭터 움직임이 부자연스럽다").
## 판정과 무관한 보이는 것만: 화면에 보이는 위치 변화로 속도를 재서 걸음마다 몸이 살짝 튀고(bob),
## 가는 쪽으로 기울고(lean), 멈춰 있으면 숨 쉬듯 조금 부푼다. 참가자 화면도 보간된 위치로 똑같이 계산한다.
const SPRITE_SCALE := 0.8
const ACCEL_K := 22.0 # 움직임 시작·멈춤 부드럽게 (1/초, 0.1초에 약 90%)
var _mv := Vector2.ZERO # 부드럽게 따라가는 실제 이동 입력
var _vis_pos := Vector2.INF
var _vis_vel := Vector2.ZERO
var _step := 0.0
## 걷기/서기 판정 (2026-12-08, 사용자: "천천히 움직일 때 캐릭터가 엄청 빨리 떤다").
## 입력이 아주 작거나 멈춤·출발이 프레임마다 바뀌면 걷기·서기 그림과 방향이 매 프레임 뒤바뀌었다.
## 보이는 속도로 판정하고, 걷기 시작(WALK_ON)과 멈춤(WALK_OFF) 기준을 다르게 둔다.
const WALK_ON := 16.0
const WALK_OFF := 8.0
const FACE_MIN := 0.3 # 이보다 작은 이동 입력은 바라보는 방향을 바꾸지 않는다
var _walking := false
var _hurt := 0.0
var _hurt_sfx_cd := 0.0
var _bot_t := 0.0
var _bot_dir := Vector2.RIGHT
var _bot_last := Vector2.ZERO # 자동 조작: 바위에 걸렸는지 보는 기준 위치
var _bot_stuck_t := 0.0
var _bot_kick := 0.0
var _tmp: Array = []
var _ult_seq := 0.0
var _ult_hits := 0


func _ready() -> void:
	add_to_group("players")
	cdef = ClassDefs.DEFS[class_id]
	display_name = cdef.name
	base_max_hp = cdef.hp
	max_hp = base_max_hp
	hp = max_hp
	base_speed = cdef.speed
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = build_frames(class_id)
	_sprite.scale = Vector2.ONE * SPRITE_SCALE
	_sprite.offset = Vector2(0, -24)
	# 직업 색 입히기 (그림이 아직 없는 직업은 다른 직업 그림에 색만 바꿔 쓴다). 피격 깜빡임은 self_modulate 라 겹치지 않는다.
	_sprite.modulate = cdef.get("tint", Color.WHITE)
	add_child(_sprite)
	game.enemies.enemy_killed.connect(_on_enemy_killed)
	_sprite.play("idle")
	xp_next = xp_for(level)


## 직업 폴더에서 있는 프레임만 모은다 (직업마다 프레임 수가 다름).
static func build_frames(cls: String) -> SpriteFrames:
	var d: Dictionary = ClassDefs.DEFS[cls]
	var base: String = d.dir + d.prefix + "_"
	var f := SpriteFrames.new()
	f.remove_animation("default")
	for anim in ["idle", "walk_down", "walk_up", "walk_left", "walk_right", "hit", "death"]:
		f.add_animation(anim)
		f.set_animation_speed(anim, 5.0 if anim == "idle" or anim == "death" else 9.0)
		f.set_animation_loop(anim, anim != "death" and anim != "hit")
		for i in 8:
			var path := "%s%s_%d.png" % [base, anim, i]
			if not ResourceLoader.exists(path):
				break
			f.add_frame(anim, load(path))
		if f.get_frame_count(anim) == 0 and f.get_frame_count("idle") > 0:
			f.add_frame(anim, f.get_frame_texture("idle", 0))
	# 서서 마우스 쪽을 바라보는 자세: 걷기 첫 프레임 한 장 (따로 그린 그림이 없어서)
	for dir: String in ["down", "up", "left", "right"]:
		var st: String = "stand_" + dir
		f.add_animation(st)
		f.set_animation_loop(st, false)
		f.add_frame(st, f.get_frame_texture("walk_" + dir, 0))
	return f


static func xp_for(lv: int) -> int:
	# 5분 스테이지 (2026-12-06): Lv 4 까지는 예전처럼 빠르게(첫 1분에 무기가 갖춰지게), 그 뒤로 크게 느려진다.
	# 목표 1스테이지 끝 Lv 10 안팎, 4스테이지 끝 Lv 25 안팎
	# 2026-12-10 (사용자: "지금 레벨은 너무 안오르는데 레벨이 좀 더 빠르게", "보통 10 끝나면 어려움 1 을 시작할 수 있을 정도"):
	# 캐릭터가 판이 끝나도 남으므로 뒤 레벨을 덜 가파르게. 20·(lv-3)^2 → 12·(lv-3)^1.85 (Lv 10 까지 누적 ×0.54, Lv 40 까지 ×0.39)
	return int(3.0 + lv * 3.5 + pow(lv, 1.7) + 12.0 * pow(maxf(lv - 3, 0.0), 1.85))


# ---------------------------------------------------------------- 능력치

func _p(id: String) -> int:
	return passives.get(id, 0)


func buff(key: String) -> float:
	var s := 0.0
	for b: Dictionary in buffs.values():
		s += b.get(key, 0.0)
	return s


func apply_buff(id: String, t: float, values: Dictionary) -> void:
	var b: Dictionary = values.duplicate()
	b.t = t
	b.t0 = t # 처음 길이 (HUD 남은 시간 고리)
	buffs[id] = b


## HUD 에 보여 줄 버프·디버프: id -> [이름, 설명, 아이콘, 디버프인가]. 몇 분의 1초마다 다시 걸리는 오라(찬송·종·낫)는 빼고
## 시간이 정해진 것만. 줄에는 아이콘과 남은 초만, 이름·설명은 마우스를 올리거나 누르면 (2026-12-09, 사용자 요청)
const BUFF_SHOW := {
	"shrine_life": ["생명의 사당", "초당 체력 2% 회복", "res://assets/sprites/icons/stat_hp.png", false],
	"shrine_gale": ["질풍의 사당", "공격 속도 +30%", "res://assets/sprites/icons/status_shock_s.png", false],
	"shrine_might": ["용맹의 사당", "피해 +25%", "res://assets/sprites/icons/status_physical_s.png", false],
	"shrine_swift": ["질주의 사당", "이동 속도 +25%", "res://assets/sprites/icons/status_stagger_s.png", false],
	"ult": ["궁극기", "재사용 대기 절반, 투사체 +2", "res://assets/sprites/icons/stat_crit.png", false],
	"citadel": ["성채의 가호", "받는 피해 -50%, 보호막 (기사 궁극기 곁)", "res://assets/sprites/icons/stat_armor.png", false],
	"doom_toll": ["종말의 종", "공격 속도 +20% (종지기 궁극기)", "res://assets/sprites/icons/status_shock_s.png", false],
	"taunt": ["도발 외침", "받는 피해 감소", "res://assets/sprites/icons/stat_armor.png", false],
	"element": ["원소 공명", "다른 스킬을 3초 안에 이어 쓸 때마다 한 단씩 쌓임. 단마다 피해 +4% (최대 5단)", "res://assets/sprites/icons/stat_might.png", false],
	"st_chill": ["냉각", "이동 속도 -10% (두 번까지 쌓임)", "res://assets/sprites/icons/status_chill_s.png", true],
	"st_poison": ["중독", "0.5초마다 피해", "res://assets/sprites/icons/status_poison_s.png", true],
	"st_shock": ["감전", "받는 피해 +10%", "res://assets/sprites/icons/status_shock_s.png", true],
	"st_vuln": ["취약", "받는 피해 +15%", "res://assets/sprites/icons/status_vulnerable_s.png", true],
	"st_root": ["묶임", "움직일 수 없음 (순간이동으로 끊음)", "res://assets/sprites/icons/status_root_s.png", true],
	"st_stun": ["경직", "잠깐 움직일 수 없음", "res://assets/sprites/icons/status_stun_s.png", true],
	"st_burn": ["화상", "0.5초마다 불 피해 (잿불 주술사)", "res://assets/sprites/icons/status_fire_s.png", true],
	"st_bleed": ["출혈", "0.5초마다 피해, 이동 속도 -15% (늑대)", "res://assets/sprites/icons/status_bleed_s.png", true],
}
var buff_view: Array = [] # 참가자: 방장이 보내 준 [id, 남은 초(올림), 처음 초]


## [id, 남은 초, 처음 초] 목록 (버프 다음 디버프). 방장·혼자는 직접 계산, 참가자는 받은 것
func buff_list() -> Array:
	if game.is_client():
		return buff_view
	var out: Array = []
	for id: String in buffs:
		if BUFF_SHOW.has(id):
			var b: Dictionary = buffs[id]
			if id == "element":
				# 원소 공명은 스킬마다 3초로 다시 걸려 시간이 늘 3초다: 시간 대신 쌓인 수(2단부터)
				if _resonance >= 2:
					out.append([id, _resonance, 5, "×%d" % _resonance])
				continue
			out.append([id, ceili(b.t), ceili(b.get("t0", b.t))])
	for d: Array in [["st_chill", st_chill_t, 2.0], ["st_poison", st_poison_t, 2.0], ["st_shock", st_shock_t, 3.0],
			["st_vuln", st_vuln_t, 3.0], ["st_root", st_root_t, 0.8], ["st_stun", st_stun_t, 0.3],
			["st_burn", st_burn_t, 3.0], ["st_bleed", st_bleed_t, 4.0]]:
		if float(d[1]) > 0.0:
			out.append([d[0], ceili(d[1]), ceili(d[2])])
	return out


## 직업 공격 배율(power): 지원 직업은 혼자 싸우는 힘이 약하다
func might() -> float:
	return (1.0 + 0.08 * _p("might") + level_bonus() + buff("might") + buff("all") + m("might")) * cdef.get("power", 1.0)


## 성장 효과 값 (없으면 0)
func m(key: String) -> float:
	var v: Variant = mods.get(key, 0.0)
	return float(v) if not v is String else 0.0


## 판 시작 때 한 번: 성장 효과를 적용한다 (방장 쪽 판정용 캐릭터에)
func set_meta_mods(md: Dictionary) -> void:
	meta_mods = md
	mods = Equipment.merge(Equipment.merge(md, Upgrades.train_mods(train)), Equipment.mods_of(equip))
	revives_left = int(m("revive"))
	recalc()
	hp = max_hp
	give_start_weapons(mods)


## 특성의 '…을 들고 시작'(start:<무기>) 무기를 없으면 준다. 메뉴 성장 화면에서 찍을 때도 바로 (2026-12-12 사용자:
## "특성 성장트리에서 정전기장을 배웠는데 뇌운을 들고 시작 이라고 되어 있는데 뇌운이 없는데" -> 판을 시작해야 들어와서 메뉴 스킬 탭에 안 보였다)
func give_start_weapons(md: Dictionary) -> void:
	for k: String in md:
		if k.begins_with("start:"):
			var wid := k.get_slice(":", 1)
			if Upgrades.WEAPONS.has(wid) and not weapons.any(func(w: Weapon) -> bool: return w.id == wid) and weapons.size() < Upgrades.MAX_WEAPONS:
				add_weapon(wid)


## 정비 때: 스킬트리나 장비가 바뀌면 효과만 다시 계산한다.
## set_meta_mods 와 달리 부활·다시 뽑기 횟수를 채우거나 체력을 채우지 않는다. 새 시작 무기는 없을 때만 준다.
func refresh_mods(md: Variant = null) -> void:
	if md is Dictionary:
		meta_mods = md
	mods = Equipment.merge(Equipment.merge(meta_mods, Upgrades.train_mods(train)), Equipment.mods_of(equip))
	recalc()
	give_start_weapons(mods)


## 장비 추가 옵션 '금화 획득'·'경험치' 의 소수 부분을 모아 둔다 (2026-12-08)
var _gold_frac := 0.0
var _xp_frac := 0.0


func add_gold(v: int) -> void:
	if m("gold") > 0.0 and v > 0:
		_gold_frac += v * m("gold")
		var extra := int(_gold_frac)
		_gold_frac -= extra
		v += extra
	gold += v
	gold_earned += v


func cooldown_mult() -> float:
	return pow(0.94, _p("wisdom")) / (1.0 + buff("haste") + buff("all") * 0.5 + m("haste"))


## 범위는 +50% 넘는 몫을 절반만 친다 (2026-12-11, 사용자: "강령술사의 범위가 너무 넓은것 같은데 화면의 거의 다 차지한다").
## Lv 74 강령술사: 패시브 +50%, 단련 +30%, 장비 +60% = +140% → 죽음의 장막 반경 282px (화면 640×360 을 거의 덮음)
const AREA_SOFT := 0.5


func area() -> float:
	var b := 0.1 * _p("area") + buff("area") + buff("all") * 0.5 + m("area")
	if b > AREA_SOFT:
		b = AREA_SOFT + (b - AREA_SOFT) * 0.5
	return 1.0 + b


func amount() -> int:
	return _p("multi") + int(buff("amount")) + int(m("amount"))


func duration() -> float:
	return 1.0 + 0.1 * _p("duration") + buff("duration") + m("duration")


func speed() -> float:
	return base_speed * (1.0 + 0.07 * _p("swift") + buff("speed") + buff("all") * 0.5 + m("speed"))


func magnet_radius() -> float:
	return 44.0 * (1.0 + 0.25 * _p("attract") + buff("magnet") + m("magnet"))


## 받는 피해 감소 상한: 직업·갑주 패시브·장비·단련(굳건함)·버프를 다 합쳐도 80% 까지 (100% 무적이 되지 않게)
const ARMOR_CAP := 0.8


## 받는 피해 감소를 어디서 얼마나 받는지 (스킬 트리 굳건함 설명용): 직업(기사 위기 2배 포함)·갑주 패시브·장비와 특성·단련·버프, 합(상한 전)
func armor_parts() -> Dictionary:
	var c: float = cdef.armor * (2.0 if class_id == "knight" and hp < max_hp * 0.3 else 1.0)
	var tr: float = float(Upgrades.train_mods(train).get("armor", 0.0))
	var out := {"class": c, "passive": 0.04 * _p("armor"), "gear": m("armor") - tr, "train": tr, "buff": buff("armor")}
	out["raw"] = c + float(out.passive) + float(out.gear) + tr + float(out.buff)
	return out


func armor() -> float:
	var a: float = cdef.armor
	if class_id == "knight" and hp < max_hp * 0.3:
		a *= 2.0
	return minf(a + 0.04 * _p("armor") + buff("armor") + m("armor"), ARMOR_CAP)


func crit_chance() -> float:
	return cdef.crit + buff("crit") + m("crit")


func party_size() -> int:
	return game.players.size()


func recalc() -> void:
	var ratio := hp / max_hp
	max_hp = base_max_hp * (1.0 + 0.1 * _p("vigor") + level_bonus() + m("hp"))
	hp = max_hp * ratio


## 레벨 보너스 (2026-12-10, 사용자: "레벨마다 체력·피해 1%씩 오르게"): 레벨마다 최대 체력·피해 +1% (Lv 1 은 0, Lv 60 은 +59%).
## 캐릭터가 판이 끝나도 남으므로 레벨 숫자 자체가 힘이 되게. 힘·강인함 패시브처럼 더해진다
const LEVEL_BONUS := 0.01


func level_bonus() -> float:
	return LEVEL_BONUS * maxi(level - 1, 0)


# ---------------------------------------------------------------- 성장

func add_weapon(id: String) -> void:
	var w := Upgrades.make_weapon(id)
	w.setup(self, game)
	weapons.append(w)


func apply_upgrade(opt: Dictionary) -> void:
	match opt.kind:
		"weapon":
			for w in weapons:
				if w.id == opt.id:
					w.lv += 1
					return
			add_weapon(opt.id)
		"passive":
			passives[opt.id] = _p(opt.id) + 1
			recalc()
		"train":
			train[opt.id] = int(train.get(opt.id, 0)) + 1
			refresh_mods()
		"heal":
			heal(max_hp * 0.3)
		"gold":
			add_gold(25)


# ---------------------------------------------------------------- 캐릭터 (판이 끝나도 남는 레벨·무기·패시브)
## 2026-12-10 사용자: "레벨 보정 없이 자기가 성장시킨 캐릭터로만", "캐릭터 레벨로 도전해야 육성을 할 맛이 나지".
## 직업마다 하나. 정비와 판이 끝날 때 저장하고(Save.put_hero), 판을 시작할 때 되살린다(load_hero)

func to_hero() -> Dictionary:
	var ws: Array = []
	for w in weapons:
		ws.append([w.id, w.lv, w.awakened])
	return {"level": level, "xp": xp, "pending": pending_levels, "weapons": ws, "talents": talents.duplicate(),
		"passives": passives.duplicate(), "train": train.duplicate()}


## 무기를 들기 전(_spawn_player 에서 시작 무기 대신) 부른다. 빈 캐릭터면 false
## 메뉴용 (게임 밖): 저장된 캐릭터로 장면에 넣지 않은 캐릭터를 만든다. 스킬 트리 목록·찍기 계산에만 쓴다
## (2026-12-10, 사용자: "메뉴에서도 스킬 탭 찍을 수 있게 해줘"). 다 쓰면 free() 할 것
static func offline(cls: String, h: Dictionary) -> Player:
	var p := Player.new()
	p.class_id = cls
	p.cdef = ClassDefs.DEFS[cls]
	if not p.load_hero(h):
		var sk: Array = p.cdef.get("skills", [])
		p.level = maxi(int(h.get("level", 1)), 1)
		p.xp = int(h.get("xp", 0))
		p.pending_levels = maxi(int(h.get("pending", 0)), 0)
		if not sk.is_empty():
			p.add_weapon(str(sk[0]))
	p.talents = Array(Save.cls(cls).nodes).duplicate()
	# 판 안과 같게 장비·특성·성소·단련 효과를 합쳐 둔다 (2026-12-12 사용자: "받은 피해 감소 합계가 제대로 계산이 안된다":
	# 예전엔 mods 가 비어 메뉴 스킬 트리의 굳건함·피해 감소 합계에 장비·단련이 빠지고 장비 칸이 음수로 나왔다)
	p.equip = Equipment.rebuild_equip(Save.equipped_items(cls))
	p.sanct_lo = Dictionary(Save.loadout(cls).get("sanct", {})).duplicate()
	p.refresh_mods(Meta.mods_for(cls, {"nodes": p.talents, "sanct": p.sanct_lo}))
	p.hp = p.max_hp
	return p


func load_hero(h: Dictionary) -> bool:
	if h.is_empty() or Array(h.get("weapons", [])).is_empty():
		return false
	level = maxi(int(h.get("level", 1)), 1)
	xp = maxi(int(h.get("xp", 0)), 0)
	xp_next = xp_for(level)
	pending_levels = maxi(int(h.get("pending", 0)), 0)
	for e: Variant in Array(h.weapons):
		var a: Array = e
		var wid := str(a[0])
		if not Upgrades.WEAPONS.has(wid) or weapons.size() >= Upgrades.MAX_WEAPONS:
			continue
		add_weapon(wid)
		weapons[-1].level = clampi(int(a[1]), 1, Weapon.MAX_LEVEL)
		weapons[-1].awakened = bool(a[2]) if a.size() > 2 else false
	passives = {}
	var pv: Dictionary = h.get("passives", {})
	for id: String in pv:
		if Upgrades.PASSIVES.has(id):
			passives[id] = int(pv[id])
	train = {}
	var tv: Dictionary = h.get("train", {})
	for id: String in tv:
		if Upgrades.TRAIN.has(id):
			train[id] = int(tv[id])
	return true


var _zone_told := -1


func add_xp(v: int) -> void:
	if not alive:
		return
	# 장비 경험치 보너스 + 난이도별 보석 경험치 배율 (2026-12-08, 사용자: "보석 경험치도 난이도마다 다르게")
	var bonus: float = m("xp") + float(Game.DIFFS[Game.difficulty].gem) - 1.0
	# 낮은 사냥터 감쇠 (Game.zone_xp_mult): 판마다 처음 깎일 때 한 번 알린다
	var zm: float = game.zone_xp_mult(level) if game != null and v > 0 else 1.0
	if zm < 1.0 and follow == null and _zone_told != game.stage_no:
		_zone_told = game.stage_no
		_tell(Loc.f("사냥터보다 레벨이 높아 경험치 %d%%만 받습니다 (적정 Lv %d)", [roundi(zm * 100.0), game.zone_level()]))
	if (bonus != 0.0 or zm < 1.0) and v > 0:
		_xp_frac += v * (1.0 + bonus) * zm
		v = maxi(floori(_xp_frac), 0)
		_xp_frac -= v
	xp += v
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		xp_next = xp_for(level)
		var hp0 := max_hp
		recalc()
		hp = minf(hp + maxf(max_hp - hp0, 0.0), max_hp) # 늘어난 최대 체력만큼 채움
		pending_levels += 1
		leveled_up.emit(self)


## 궁극기 충전 기본 배율 (2026-12-07, 사용자: "궁극기 차는 것을 1.5배"). 처치·치유 등 모든 충전에 곱한다
const ULT_GAIN := 1.5


func add_ult_charge(v: float) -> void:
	if ult_t <= 0.0:
		ult_charge = minf(ult_charge + v * ULT_GAIN * (1.0 + m("ult_charge")), 100.0)


func on_kill() -> void:
	add_ult_charge(1.0)


# ---------------------------------------------------------------- 피해와 회복

## 적 접촉 피해. 반사 피해 비율을 돌려준다 (가시 갑주).
## 원소 공명 (룬 마법사 패시브): 서로 다른 스킬을 3초 안에 이어 쓰면 공명 +1 (최대 5).
## 공명 1당 피해 +4%, 3초 동안 이어 쓰지 않으면 사라진다.
var _last_cast := ""
var _resonance := 0


func on_cast(weapon_id: String) -> void:
	if game != null and self != game.local_player:
		_push_cast_pop(weapon_id)
	if class_id != "mage":
		return
	if buffs.has("element") and weapon_id != _last_cast:
		_resonance = mini(_resonance + 1, 5)
	elif not buffs.has("element"):
		_resonance = 1
	_last_cast = weapon_id
	apply_buff("element", 3.0, {"might": 0.04 * _resonance})


## 몸통 박치기 피해 상한: 여러 마리가 한꺼번에 닿아도 1초에 최대 체력의 30% 까지만 (예산이 초당 30%씩 찬다).
## 둘러싸이면 여전히 위험하지만 '눈 깜짝할 새 전부' 빠지지는 않게
const CONTACT_CAP := 0.3 # 1스테이지. 스테이지마다 +1.1%p 로 10스테이지 40% (contact_cap)
var _contact_budget := 0.0
var _contact_t := 0.0


## 닿는 피해 상한 (초당 최대 체력 비율): 한꺼번에 둘러싸여도 순식간에 다 녹지 않게. 뒤 스테이지는 조금 더 아프게
func contact_cap() -> float:
	return CONTACT_CAP + 0.011 * (clampi(game.rung(), 1, 20) - 1) # 사다리: 20칸까지 오른다 (51%)


func apply_contact(amount: float) -> float:
	var now: float = game.time
	var cap := contact_cap()
	_contact_budget = minf(_contact_budget + (now - _contact_t) * max_hp * cap, max_hp * cap)
	_contact_t = now
	var raw: float = amount * game.contact_scale()
	# 예산은 실제로 깎인 체력(보호막 포함)으로 센다. 넘친 몫은 버린다
	var cap_raw := _contact_budget / maxf(game.difficulty_dmg() * (1.0 - armor()), 0.05)
	raw = minf(raw, cap_raw)
	if raw <= 0.0:
		return thorns
	var hp0 := hp + shield
	_contact_flag = true
	take_damage(raw)
	_contact_flag = false
	_contact_budget = maxf(_contact_budget - maxf(hp0 - hp - shield, 0.0), 0.0)
	return thorns


func take_damage(amount: float) -> void:
	if not alive or invuln_t > 0.0 or choose_t > 0.0:
		return
	# 장비 추가 옵션 '회피': 그 확률로 피해를 통째로 피한다 (상한 30%)
	if m("dodge") > 0.0 and randf() < minf(m("dodge"), 0.3):
		if self == game.local_player:
			game.fx.react_text(position + Vector2(0, -34), Loc.t("회피"), Color(0.7, 1.0, 1.0))
		return
	var a: float = amount * game.difficulty_dmg() * (1.0 - armor())
	# AI 동료는 장비·단련이 없어 등급 피해 배율(RANK_DMG)을 빼고, 등급마다 3배 더 덜 받는다 (사다리 시각 몫으로 피해가 더 오르므로)
	# (2026-12-11, 사용자: "AI 파티원도 금방 죽어". 어려움 8 AI 기사: 등급 배율만 빼면 5분에 8번, ×1.5 더 빼도 5번 쓰러짐. 보통 8 은 0번)
	if follow != null and game.has_method("rank_dmg"):
		a /= game.rank_dmg() * (1.0 + Game.AI_RANK_TAKE * mini(game.ladder_rank(), 1))
	a *= 1.0 + (0.1 if st_shock_t > 0.0 else 0.0) + (0.15 if st_vuln_t > 0.0 else 0.0)
	if shield > 0.0:
		var absorbed := minf(shield, a)
		shield -= absorbed
		a -= absorbed
	if a <= 0.0:
		return
	hp -= a
	dmg_taken += a
	if game._quit_at > 0.0 and self == game.local_player:
		game.enemies.taken_by[game.enemies.taken_src] = game.enemies.taken_by.get(game.enemies.taken_src, 0.0) + a
	if _contact_flag:
		dmg_taken_contact += a
	_recent["contact" if _contact_flag else "hit"] += a
	min_hp_ratio = minf(min_hp_ratio, maxf(hp, 0.0) / max_hp)
	_hurt = 0.12
	if _hurt_sfx_cd <= 0.0:
		_hurt_sfx_cd = 0.35
		if self == game.local_player:
			game.fx.shake(1.2, false)
			Sfx.play("hurt")
		elif game.sync != null:
			game.sync.push_event("shake", [1.2, false], peer_id)
			game.fx.sfx(position, "hurt", peer_id)
	if hp <= 0.0 and revives_left > 0:
		# 성소 '두 번째 숨': 판마다 한 번. 쓰러져서 SECOND_WIND_TIME 초를 센 뒤 일어난다 (_downed_tick)
		revives_left -= 1
		hp = 0.0
		alive = false
		downed = true
		second_wind = true
		bleed_t = SECOND_WIND_TIME
		revive_progress = 0.0
		dash_t = 0.0
		_sprite.play("death")
		_tell(Loc.f("두 번째 숨: %d초 뒤 일어납니다", int(SECOND_WIND_TIME)))
		print("[player] second wind wait t=%.0f class=%s" % [game.time, class_id])
		died.emit(self)
		return
	if hp <= 0.0:
		hp = 0.0
		alive = false
		_sprite.play("death")
		downs += 1
		if game.players.size() > 1:
			downed = true
			bleed_t = BLEED_TIME
			revive_progress = 0.0
			game.hud.toast(Loc.f("%s 쓰러짐! 곁에 서서 일으켜 주세요", display_name))
		print("[player] died t=%.0f class=%s last3s contact=%.0f hit=%.0f near=%d" % [game.time, class_id, _recent.contact, _recent.hit, game.enemies.active.size()])
		died.emit(self)


func heal(amount: float, show := true) -> float:
	if not alive:
		return 0.0
	var before := hp
	hp = minf(hp + amount, max_hp)
	var got := hp - before
	if show and got >= 1.0:
		game.fx.heal_text(position + Vector2(0, -30), got)
	return got


## 생명력 흡수 (장비 'leech'): 준 피해의 일부만큼 회복. 범위 공격이 많아 그대로 두면 너무 세므로
## 초당 최대 체력의 5% 까지만 (예산이 초당 5%씩 차오른다). 숫자는 띄우지 않는다 (협동 전송량, 체력 구슬로 보인다)
var _leech_budget := 0.0
var _leech_t := 0.0
const LEECH_CAP := 0.05


func on_damage_dealt(amount: float) -> void:
	var l := m("leech")
	if l <= 0.0 or amount <= 0.0 or not alive or downed:
		return
	var now: float = game.time
	_leech_budget = minf(_leech_budget + (now - _leech_t) * max_hp * LEECH_CAP, max_hp * LEECH_CAP)
	_leech_t = now
	var h := minf(amount * l, _leech_budget)
	if h > 0.0:
		_leech_budget -= heal(h, false)


func add_shield(amount: float, t: float) -> void:
	shield = maxf(shield, amount)
	shield_t = t


func revive(ratio: float) -> void:
	downed = false
	second_wind = false
	revive_progress = 0.0
	alive = true
	hp = max_hp * ratio
	invuln_t = 2.0
	_sprite.play("idle")
	game.fx.play("cel_revive", position, 1.0, Color(1.3, 1.5, 1.3), 10.0, true, 0.0, 20.0)


func dash(dir: Vector2, dist: float, t: float) -> void:
	dash_t = t
	dash_vel = dir.normalized() * dist / t
	invuln_t = maxf(invuln_t, t + 0.1)


# ---------------------------------------------------------------- 갱신 (Game 이 호출)

func tick(delta: float) -> void:
	# 쓰러진 동안 누른 물약은 버린다 (일어나자마자 저절로 마시지 않게)
	var want_potion := potion_request
	potion_request = false
	if downed:
		_downed_tick(delta)
		return
	if not alive:
		return
	# 장비 추가 옵션: 초당 최대 체력의 regen 만큼 회복 (숫자는 띄우지 않는다)
	if m("regen") + buff("regen") > 0.0 and hp < max_hp:
		heal(max_hp * (m("regen") + buff("regen")) * delta, false)
	_hurt_sfx_cd -= delta
	invuln_t = maxf(invuln_t - delta, 0.0)
	taunt_t = maxf(taunt_t - delta, 0.0)
	if shield_t > 0.0:
		shield_t -= delta
		if shield_t <= 0.0:
			shield = 0.0
	for id: String in buffs.keys():
		buffs[id].t -= delta
		if buffs[id].t <= 0.0:
			buffs.erase(id)
	auras.clear()
	var dk := pow(0.5, delta / 1.5) # 반감기 1.5초
	_recent.contact *= dk
	_recent.hit *= dk
	if autoplay:
		move_dir = _bot_move(delta)
	elif _is_remote():
		move_dir = remote_move
	else:
		move_dir = _player_input()
	var aim := remote_aim if _is_remote() else aim_dir()
	if aim != Vector2.ZERO:
		facing = aim
	elif move_dir.length() > FACE_MIN:
		facing = move_dir.normalized()
	if dash_t > 0.0:
		dash_t -= delta
		position += dash_vel * delta
	elif st_root_t <= 0.0 and st_stun_t <= 0.0:
		_mv = _mv.lerp(move_dir, 1.0 - exp(-ACCEL_K * delta))
		if move_dir == Vector2.ZERO and _mv.length_squared() < 0.0025:
			_mv = Vector2.ZERO
		position += _mv * speed() * (1.0 - 0.1 * st_chill_n) * (0.85 if st_bleed_t > 0.0 else 1.0) * delta
	position = game.props.resolve(game.clamp_arena(position, radius), radius) # 벽과 맵 장애물
	game.enemies.dmg_tag = Loc.t("궁극기")
	game.fx.other = self != game.local_player # 동료·AI 의 기술 이펙트는 내 화면에서 옅게
	game.fx.src_peer = peer_id
	if ult_t > 0.0:
		ult_t -= delta
		_ult_tick(delta)
	elif ult_charge >= 100.0 and (ult_request or (_local_input() and Input.is_action_just_pressed("ult")) or (autoplay and _bot_t < 0.1)):
		cast_ult()
	game.enemies.dmg_tag = ""
	ult_request = false
	blink_cd = maxf(blink_cd - delta, 0.0)
	if blink_request or (_local_input() and Input.is_action_just_pressed("blink")):
		blink(blink_offset if blink_offset != Vector2.ZERO else _blink_dir())
	blink_request = false
	blink_offset = Vector2.ZERO
	potion_cd = maxf(potion_cd - delta, 0.0)
	want_potion = want_potion or (_local_input() and Input.is_action_just_pressed("potion"))
	if want_potion and (self != game.local_player or _potion_press_ok()):
		drink_potion()
	for w in weapons:
		game.enemies.dmg_tag = w.id + ("*" if w.awakened else "")
		w.update(delta)
	_tick_cast_pops(delta)
	game.enemies.dmg_tag = ""
	game.fx.other = false
	game.fx.src_peer = -1
	_tick_status(delta)
	_animate(delta)


# ---------------------------------------------------------------- 궁극기

func _local_input() -> bool:
	return not autoplay and self == game.local_player


## 점멸 방향: 키보드로 움직이는 중이면 그 방향, 아니면 마우스 커서 쪽, 그것도 아니면 바라보는 쪽.
## 반환 벡터의 길이가 거리다 (커서가 가까우면 그만큼만).
func _blink_dir() -> Vector2:
	if game.touch_mode:
		# 터치: 조이스틱 방향, 서 있으면 바라보는 방향
		return (game.touch_move.normalized() if game.touch_move.length() > 0.2 else facing) * BLINK_DIST
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if v != Vector2.ZERO:
		return v.normalized() * BLINK_DIST
	var to := get_global_mouse_position() - (position + Vector2(0, -12))
	if to.length() > 8.0:
		return to.limit_length(BLINK_DIST)
	return facing * BLINK_DIST


## 점멸: 순간이동하고 아주 잠깐 무적. 성공하면 true.
func blink(offset: Vector2) -> bool:
	if not alive or blink_cd > 0.0 or offset == Vector2.ZERO:
		return false
	blink_cd = BLINK_CD
	# 점멸은 냉각·묶임을 푼다
	st_chill_n = 0
	st_chill_t = 0.0
	st_root_t = 0.0
	var from := position
	position = game.props.resolve(game.clamp_arena(position + offset, radius), radius) # 장애물 안에 내리지 않게
	dash_t = 0.0
	invuln_t = maxf(invuln_t, 0.3)
	var c: Color = cdef.color
	game.fx.ring(from, 22.0, c, 0.3)
	game.fx.ring(position, 26.0, c, 0.35)
	game.fx.play("dust", from, 1.2, Color.WHITE, 14.0, false)
	game.fx.play("dust", position, 1.2, Color.WHITE, 14.0, false)
	var pts: Array[Vector2] = [from + Vector2(0, -12), position + Vector2(0, -12)]
	game.fx.lightning(pts, Color(c.r * 2.4, c.g * 2.4, c.b * 2.4))
	return true


# ---------------------------------------------------------------- 체력 물약

## 지금 마실 수 있나: 물약이 있고, 살아 있고(쓰러짐 아님), 체력이 덜 찼고, 재사용 대기가 끝났을 때
func can_drink() -> bool:
	return potions > 0 and alive and not downed and hp < max_hp and potion_cd <= 0.0


## 물약 마시기 (방장 판정): 최대 체력의 POTION_HEAL 만큼 회복. 회복 숫자와 고리는 참가자에게도 간다
func drink_potion() -> bool:
	if not can_drink():
		return false
	potions -= 1
	potion_cd = POTION_CD
	var got := heal(max_hp * POTION_HEAL)
	game.fx.ring(position + Vector2(0, -10), 20.0, Color(0.4, 1.0, 0.55), 0.35)
	game.fx.play("heal_potion", position, 0.8, Color(1.15, 1.15, 1.15), 12.0, true, 0.0, 16.0)
	print("[player] potion peer=%d +%.0f left=%d t=%.0f" % [peer_id, got, potions, game.time])
	return true


## 내가 누른 물약: 못 마시면 까닭을 알린다 (참가자 화면에서도 같은 판단, 실제 판정은 방장)
func _potion_press_ok() -> bool:
	if potions <= 0:
		game.hud.toast(Loc.t("체력 물약이 없습니다 (정비 상점에서 삽니다)"))
		return false
	if hp >= max_hp:
		game.hud.toast(Loc.t("체력이 가득 찼습니다"))
		return false
	return potion_cd <= 0.0


## 적 공격이 거는 상태이상. kind: chill, poison, shock, vuln, root, stun. v: 중독 초당 피해
func apply_status(kind: String, v := 0.0) -> void:
	if not alive or invuln_t > 0.0 or choose_t > 0.0:
		return
	match kind:
		"chill":
			st_chill_n = mini(st_chill_n + 1, 2) # 최대 -20% (조작감을 너무 뺏지 않게)
			st_chill_t = 2.0
		"poison":
			st_poison_t = maxf(st_poison_t, 2.0)
			st_poison_dps = maxf(st_poison_dps if st_poison_t > 0.0 else 0.0, v)
		"shock":
			st_shock_t = 3.0
		"vuln":
			st_vuln_t = 3.0
		"root":
			st_root_t = 0.8
			if not _root_hint and not autoplay:
				_root_hint = true
				if self == game.local_player:
					game.hud.toast(Loc.t("뿌리에 묶였습니다! 순간이동(Space)으로 끊을 수 있어요"))
		"stun":
			st_stun_t = maxf(st_stun_t, 0.3)
		"burn":
			if not _bleed_logged:
				_bleed_logged = true
				print("[status] burn on %s v=%.1f t=%.1f" % [display_name, v, game.time])
			st_burn_dps = maxf(st_burn_dps if st_burn_t > 0.0 else 0.0, v)
			st_burn_t = 3.0
		"bleed":
			if not _bleed_logged:
				_bleed_logged = true
				print("[status] bleed on %s v=%.1f t=%.1f" % [display_name, v, game.time])
			st_bleed_dps = maxf(st_bleed_dps if st_bleed_t > 0.0 else 0.0, v)
			st_bleed_t = 4.0


## 정화 (사제): 상태이상을 모두 지운다
func cleanse() -> void:
	st_chill_n = 0
	st_chill_t = 0.0
	st_poison_t = 0.0
	st_shock_t = 0.0
	st_vuln_t = 0.0
	st_root_t = 0.0
	st_stun_t = 0.0
	st_burn_t = 0.0
	st_bleed_t = 0.0


func _tick_status(delta: float) -> void:
	if st_chill_t > 0.0:
		st_chill_t -= delta
		if st_chill_t <= 0.0:
			st_chill_n = 0
	st_shock_t = maxf(st_shock_t - delta, 0.0)
	st_vuln_t = maxf(st_vuln_t - delta, 0.0)
	st_root_t = maxf(st_root_t - delta, 0.0)
	st_stun_t = maxf(st_stun_t - delta, 0.0)
	if st_poison_t > 0.0:
		st_poison_t -= delta
		st_poison_tick -= delta
		if st_poison_tick <= 0.0:
			st_poison_tick = 0.5
			take_damage(st_poison_dps * 0.5)
	if st_burn_t > 0.0 or st_bleed_t > 0.0:
		st_burn_t = maxf(st_burn_t - delta, 0.0)
		st_bleed_t = maxf(st_bleed_t - delta, 0.0)
		_dot_tick -= delta
		if _dot_tick <= 0.0:
			_dot_tick = 0.5
			var d := (st_burn_dps if st_burn_t > 0.0 else 0.0) + (st_bleed_dps if st_bleed_t > 0.0 else 0.0)
			if d > 0.0:
				take_damage(d * 0.5)
	status_bits = (1 if st_chill_n > 0 else 0) | (2 if st_poison_t > 0.0 else 0) | (4 if st_shock_t > 0.0 else 0) \
		| (8 if st_vuln_t > 0.0 else 0) | (16 if st_root_t > 0.0 else 0) | (32 if st_stun_t > 0.0 else 0) \
		| (64 if st_burn_t > 0.0 else 0) | (128 if st_bleed_t > 0.0 else 0)


## 주술 패시브: 상태이상 위력·지속 +12%/레벨
func status_power() -> float:
	return 1.0 + 0.12 * _p("hex") + m("status")


## 강령술사: 하수인 최대 수 보너스 (패시브 +2)
func minion_bonus() -> int:
	return (2 if class_id == "necro" else 0) + int(m("minion"))


func _on_enemy_killed(pos: Vector2, _kind: String, _xp: int, _elite: bool) -> void:
	# 망자의 군주 (강령술사 패시브): 근처에서 적이 죽으면 4% 확률로 해골 하수인이 일어난다
	if class_id != "necro" or not alive:
		return
	if pos.distance_squared_to(position) < 160.0 * 160.0 and GameRng.rng.randf() < 0.04:
		if game.minions.count_for(self) < 6 + minion_bonus() + _p("multi") * 2:
			game.minions.summon(self, pos, 6.0 * duration(), 10.0 * might() * (1.0 + ult_lv() * 0.05))


## 궁극기·하수인 피해에 쓰는 레벨 (2026-12-11). 캐릭터가 판이 끝나도 남아 Lv 100 까지 오르는데, 궁극기 공식은
## 레벨에 비례하고 might() 에도 레벨 보너스가 있어 두 번 곱해졌다 (Lv 74 강령술사: 해골 기사 ×4, 뼈의 폭풍 ×2 → 어려움이 너무 쉬움).
## 무기가 8레벨에서 멈추듯 공식 몫은 ULT_LV_CAP 에서 멈춘다. 그 뒤는 might() 의 레벨 보너스(+1%/Lv)만 오른다
const ULT_LV_CAP := 40
const LEGION_TIME := 6.0


func ult_lv() -> int:
	return mini(level, ULT_LV_CAP)


func cast_ult() -> void:
	ult_charge = 0.0
	# 연출(번쩍·충격파·카메라)은 아래 game.fx.ult_cast 이벤트 하나로 한다
	var line := ""
	match cdef.ult:
		"rune_surge":
			ult_total = ULT_TIME
			apply_buff("ult", ULT_TIME, {"haste": 1.0, "amount": 2})
			line = Loc.t("재사용 대기 절반, 투사체 증가")
		"iron_citadel":
			# 2026-12-09 사용자: "기사 궁극기가 길다 반으로 줄이자. 적을 댕겨와서 잡는 효과가 너무 좋아" → 6초 → 3초
			ult_total = CITADEL_TIME
			invuln_t = CITADEL_TIME
			taunt_t = CITADEL_TIME
			taunt_r = 400.0
			_guard_allies(true)
			_ult_seq = CITADEL_GAP * 0.5
			_ult_hits = 0
			line = Loc.f("%d초 무적 · 적을 끌어모아 내려찍음 · 곁의 동료 받는 피해 -50%%·보호막", int(CITADEL_TIME))
		"execution_dance":
			# 2026-12-09 사용자: "궁극기 쓸때 막 돌아다니니까 힘드네. 회피 100%되면서 몬스터를 당기면서 움직이자"
			# 예전: 1.8초 동안 적에게 순간이동하며 20번. 이제: 직접 움직이고, 주변 적을 끌어당기며 약한 적부터 20번 (무적 = 회피 100%)
			ult_total = EXEC_TIME
			invuln_t = EXEC_TIME + 0.2
			_ult_seq = 0.0
			_ult_hits = 0
			line = Loc.f("%d초 동안 회피 100%% · 적을 끌어당기며 20번 벱니다 (보스·엘리트는 두 번에 한 번)", int(EXEC_TIME))
		"doom_toll":
			# 종말의 종소리: 종이 DOOM_GAP 마다 울려 반경 DOOM_R 안의 적을 모두 때린다 (마지막이 가장 크다).
			# 곁의 동료는 덤으로 5초 공격 속도 +20%
			ult_total = DOOM_TIME
			invuln_t = maxf(invuln_t, 0.5)
			_ult_hits = 0
			for p: Player in game.players:
				if p.alive and p.position.distance_to(position) < DOOM_R:
					p.apply_buff("doom_toll", 5.0, {"haste": 0.2})
			line = Loc.f("종이 %d번 울려 주변 적을 모두 때리고 기절시킴", doom_tolls(DOOM_TIME))
		"radiant_fall":
			# 광휘 강림: 2초 동안 주변의 강한 적과 무리에 빛기둥을 내리꽂는다 (언데드 추가 피해는 패시브·신성으로)
			ult_total = RADIANT_TIME
			invuln_t = maxf(invuln_t, 1.0)
			_ult_seq = 0.0
			_ult_hits = 0
			for p: Player in game.players:
				if p.alive and p.position.distance_to(position) < 220.0:
					p.heal(p.max_hp * 0.15 * (Game.AI_HEAL if follow != null else 1.0))
			line = Loc.f("2초 동안 빛기둥 %d개가 강한 적부터 내리꽂힘", int(RADIANT_TIME / RADIANT_GAP))
		"legion":
			# 2026-12-11 사용자: "74 강령술사 어려움 하는데 너무 쉽게 … 궁극기도 너무 길어" → 10초 → 6초, 대신 피해 34 → 45.
			# 해골 기사 수명도 궁극기 지속(성장 ult_time)을 따른다
			ult_total = LEGION_TIME
			for k in 10:
				var at := position + Vector2.RIGHT.rotated(TAU * k / 10.0) * 40.0
				game.minions.summon(self, at, LEGION_TIME * (1.0 + m("ult_time")), 45.0 * might() * (1.0 + ult_lv() * 0.04), true)
			line = Loc.f("강력한 해골 기사 10기가 %d초 동안 싸웁니다", int(LEGION_TIME))
	# 성장: 궁극기 지속 증가 (버프·무적 시간도 같이 늘린다)
	var ext := m("ult_time")
	if ext > 0.0:
		ult_total *= 1.0 + ext
		for b: Dictionary in buffs.values():
			if b.t > 0.0 and b.t <= ult_total / (1.0 + ext) + 0.01:
				b.t *= 1.0 + ext
		if invuln_t > 0.0:
			invuln_t *= 1.0 + ext
		if taunt_t > 0.0:
			taunt_t *= 1.0 + ext
	if cdef.ult == "doom_toll":
		line = Loc.f("종이 %d번 울려 주변 적을 모두 때리고 기절시킴", doom_tolls(ult_total)) # 성장으로 늘어난 종 수
	# 궁극기 연출 (Fx/FxUlt: 직업별 예고 → 폭발 → 여운). 참가자에게도 이벤트 하나로 간다.
	game.fx.ult_cast(position, cdef.ult, cdef.color, peer_id, ult_total)
	_cap_on_ult()
	ult_t = ult_total
	if self == game.local_player:
		game.hud.ult_banner(cdef.ult_name, line, cdef.color)
	elif game.sync != null:
		game.sync.push_event("ult_banner", [cdef.ult_name, line, cdef.color], peer_id)
	print("[player] ult cast %s t=%.0f" % [cdef.ult, game.time])


## 궁극 노드: blast (주변 폭발) / freeze (주변 묶기). storm 은 _ult_tick 에서 계속 떨어진다
func _cap_on_ult() -> void:
	var cap: String = mods.get("cap", "")
	if cap == "":
		return
	var kind := cap.get_slice(":", 0)
	var el := cap.get_slice(":", 1)
	var col: Color = Elem.COLOR.get(el, Color.WHITE)
	var near: Array = []
	match kind:
		"blast":
			game.enemies.dmg_tag = Loc.t("궁극:폭발")
			game.enemies.in_radius(position, 170.0, near)
			for e: EnemyManager.Enemy in near:
				game.enemies.damage(e, (40.0 + 9.0 * ult_lv()) * might(), position, 60.0, true, false, self, el, false)
			game.fx.explosion(position, 170.0)
			game.fx.ring(position, 170.0, col, 0.6)
			game.fx.shake(5.0)
		"freeze":
			game.enemies.in_radius(position, 200.0, near)
			for e: EnemyManager.Enemy in near:
				game.enemies.hold(e, 2.0)
			game.fx.ring(position, 200.0, col, 0.8)
		"storm":
			_storm_t = 0.0


func _ult_tick(delta: float) -> void:
	var cap: String = mods.get("cap", "")
	if cap.begins_with("storm:"):
		_storm_t -= delta
		if _storm_t <= 0.0:
			_storm_t = 0.22
			var el := cap.get_slice(":", 1)
			var t: EnemyManager.Enemy = game.enemies.random_in_range(position, 230.0)
			if t != null and el == Elem.PHYS:
				# 뼈의 폭풍 (강령술사): 번개 대신 뼈 창이 하늘에서 떨어져 꽂히고 둘레를 친다
				# (2026-12-10, 사용자: "뼈 폭풍을 배웠는데 … 제대로 동작도 안하고")
				game.enemies.dmg_tag = Loc.t("궁극:폭풍")
				for k in 2:
					var at := t.pos + Vector2(GameRng.rng.randf_range(-14.0, 14.0), 0.0)
					game.projectiles.fire(BONE_TEX, at + Vector2(0, -BONE_DROP), Vector2(0, BONE_DROP / 0.2), {
						"dmg": (12.0 + 3.0 * ult_lv()) * might(), "radius": 7.0, "pierce": 0, "explode_r": 26.0 * (1.0 + m("area")),
						"life": 0.21, "scale": 0.5, "color": Color(2.0, 2.0, 1.7), "knock": 30.0,
						"owner": self, "crit": crit_chance(), "elem": Elem.PHYS})
				game.enemies.dmg_tag = Loc.t("궁극기")
			elif t != null:
				var pts: Array[Vector2] = [t.pos + Vector2(0, -70), t.pos]
				game.fx.lightning(pts, Elem.COLOR.get(el, Color.WHITE) * 2.0)
				game.enemies.dmg_tag = Loc.t("궁극:폭풍")
				game.enemies.damage(t, (12.0 + 3.0 * ult_lv()) * might(), t.pos, 0.0, false, false, self, el)
				game.enemies.dmg_tag = Loc.t("궁극기")
	if cdef.ult == "radiant_fall":
		_radiant_tick(delta)
		return
	if cdef.ult == "doom_toll":
		_doom_tick()
		return
	if cdef.ult == "iron_citadel":
		_citadel_tick(delta)
		return
	if cdef.ult != "execution_dance":
		return
	# 주변 적을 끌어당긴다 (내가 움직이면 따라 끌려온다)
	game.enemies.pull_to(position, EXEC_PULL_R, EXEC_PULL_SPD, delta, 26.0)
	_ult_seq -= delta
	if _ult_seq > 0.0 or _ult_hits >= 20:
		return
	_ult_seq = (ult_total - 0.25) / 20.0
	# 보스·엘리트가 곁에 있으면 두 번에 한 번은 그 적을 1.5배로 벤다 (예전엔 약한 적만 골라 보스전에선 쓸모가 없었다)
	var big: EnemyManager.Enemy = game.enemies.toughest_in_range(position, EXEC_PULL_R) if _ult_hits % 2 == 1 else null
	if big != null and (big.champ or big.def.get("boss", false)):
		_ult_hits += 1
		game.fx.ult_dash(position, big.pos, cdef.color, peer_id)
		game.enemies.damage(big, 90.0 * might(), position, 0.0, true, false, self, Elem.BLADE)
		return
	var target: EnemyManager.Enemy = game.enemies.weakest_in_range(position, 110.0)
	if target == null:
		target = game.enemies.weakest_in_range(position, EXEC_PULL_R)
	if target == null:
		return
	_ult_hits += 1
	# 베기 연출 (번개·잔상·베기 자국): 제자리에서 끌려온 적에게 칼날이 날아간다
	game.fx.ult_dash(position, target.pos, cdef.color, peer_id)
	game.enemies.damage(target, 60.0 * might(), position, 0.0, true, false, self, Elem.BLADE)


## 처형의 춤 (사냥꾼 궁극기)
const EXEC_TIME := 3.0
const EXEC_PULL_R := 230.0
const EXEC_PULL_SPD := 170.0
## 철의 성채 (기사 궁극기, 2026-12-09 사용자: "궁극기를 쓰면 주변 몹을 모아서 때리게 하자. 어차피 계속 밀려날테니까"):
## 반경 CITADEL_PULL_R 안의 적을 계속 끌어모으고, CITADEL_GAP 마다 둘레 CITADEL_SLAM_R 을 내려찍는다 (밀어내지 않음)
const CITADEL_TIME := 3.0
const CITADEL_PULL_R := 260.0
const CITADEL_PULL_SPD := 150.0
const CITADEL_GAP := 0.5
const CITADEL_SLAM_R := 64.0


## 성채의 가호 (2026-12-10, 사용자: "기사는 궁극기 쓸때 근처에 있는 팀원들의 생존성을 높여줘야해"):
## 반경 CITADEL_GUARD_R 안의 동료는 받는 피해 -50% 와 최대 체력 CITADEL_SHIELD 만큼 보호막.
## 궁극기가 끝난 뒤에도 CITADEL_AFTER 초 남는다. 내려찍을 때마다 곁에 들어온 동료에게도 다시 건다 (보호막은 시전 때 한 번)
const CITADEL_GUARD_R := 200.0
const CITADEL_SHIELD := 0.3
const CITADEL_AFTER := 3.0


func _guard_allies(first: bool) -> void:
	var left := maxf(ult_t, ult_total) + CITADEL_AFTER if first else ult_t + CITADEL_AFTER
	for p: Player in game.players:
		if p == self or not p.alive or p.downed or p.position.distance_to(position) > CITADEL_GUARD_R:
			continue
		var b: Variant = p.buffs.get("citadel")
		if b is Dictionary and float(b.t) >= left - 0.05:
			continue
		var got := not b is Dictionary
		p.apply_buff("citadel", left, {"armor": 0.5})
		if first or got:
			p.add_shield(p.max_hp * CITADEL_SHIELD, left)
			game.fx.ring(p.position, 22.0, cdef.color, 0.4)


func _citadel_tick(delta: float) -> void:
	game.enemies.pull_to(position, CITADEL_PULL_R, CITADEL_PULL_SPD, delta, 20.0)
	_ult_seq -= delta
	if _ult_seq > 0.0:
		return
	_ult_seq = CITADEL_GAP
	_ult_hits += 1
	_guard_allies(false)
	game.enemies.in_radius(position, CITADEL_SLAM_R, _tmp)
	# 2026-12-10 사용자: "궁극기 자체가 너무 쎄더라. 궁극기 데미지를 좀 낮춰야" → (16 + 3×레벨) 에서 약 1/3 낮춤
	var base := (10.0 + 2.0 * ult_lv()) * might()
	for e: EnemyManager.Enemy in _tmp.duplicate():
		var crit: bool = GameRng.rng.randf() < crit_chance()
		game.enemies.damage(e, base * (2.0 if crit else 1.0), position, 0.0, crit, false, self, Elem.PHYS)
	game.fx.ring(position, CITADEL_SLAM_R, cdef.color, 0.3)
	if _ult_hits % 2 == 0:
		game.fx.shake(1.5)


## 광휘 강림 (등불 사제 궁극기): RADIANT_GAP 마다 빛기둥 하나. 짝수 번째는 가장 강한 적(보스·정예·체력 높은 적),
## 홀수 번째는 아무 적에게 떨어져 무리도 함께 태운다 (보스는 빼고). 기둥 둘레 RADIANT_R 안의 적이 모두 맞는다.
## 궁극기 지속이 늘면(성장) 기둥도 그만큼 더 떨어진다.
const RADIANT_TIME := 2.0
const RADIANT_GAP := 0.125
const RADIANT_RANGE := 280.0
const RADIANT_R := 46.0


func _radiant_tick(delta: float) -> void:
	_ult_seq -= delta
	if _ult_seq > 0.0:
		return
	_ult_seq = RADIANT_GAP
	var aimed := _ult_hits % 2 == 0
	var target: EnemyManager.Enemy = _strongest_in_range(RADIANT_RANGE) if aimed else game.enemies.random_in_range(position, RADIANT_RANGE)
	_ult_hits += 1
	if target == null:
		return
	var at: Vector2 = target.pos
	var gold := Color(1.6, 1.45, 0.8)
	game.fx.play("rx_judgment", at, 1.7, gold, 16.0, true, 0.0, 34.0)
	game.fx.play("ult2_sanctuary_pillar", at, 0.55, Color(2.1, 1.1, 0.4), 18.0, true, 0.0, 26.0)
	game.fx.ring(at, RADIANT_R, Elem.COLOR[Elem.HOLY], 0.3)
	var base := (42.0 + 2.5 * ult_lv()) * might()
	game.enemies.in_radius(at, RADIANT_R, _tmp)
	if not _tmp.has(target):
		_tmp.append(target)
	for e: EnemyManager.Enemy in _tmp.duplicate():
		# 보스는 겨냥한 기둥에만 맞는다 (무리 기둥까지 맞으면 언데드 보스가 한 번에 녹는다)
		# 보스에게는 3/4 (언데드 보스는 신성 약점·패시브가 겹쳐 이미 아주 아프다)
		if not aimed and e.ai != null:
			continue
		var crit: bool = GameRng.rng.randf() < crit_chance()
		var amt := base * (2.0 if crit else 1.0) * (0.75 if e.ai != null else 1.0)
		game.enemies.damage(e, amt, at, 30.0, crit, false, self, Elem.HOLY)


## 가장 강한 적: 보스 > 정예 > 체력 높은 순
func _strongest_in_range(r: float) -> EnemyManager.Enemy:
	var best: EnemyManager.Enemy = null
	var bs := -1.0
	var r2 := r * r
	for e: EnemyManager.Enemy in game.enemies.active:
		if not e.alive or e.pos.distance_squared_to(position) > r2:
			continue
		var s: float = e.hp + (1e6 if e.ai != null else 0.0) + (1e5 if e.elite else 0.0)
		if s > bs:
			bs = s
			best = e
	return best


## 종말의 종소리 (종지기 궁극기): 시전 DOOM_LEAD 뒤부터 DOOM_GAP 마다 종이 울린다. 울릴 때마다 반경 DOOM_R 안의
## 적 모두에게 물리 피해·밀어내기, 작은 적은 잠깐 기절. 큰 적(엘리트·보스)은 밀리지 않고 무력화 게이지가 찬다.
## 마지막 종이 가장 크다 (피해 2.5배, 더 멀리 밀고 더 오래 기절). 궁극기 지속이 늘면(성장) 종도 그만큼 더 울린다.
## 연출(음파 고리·화면 충격파)은 FxUlt 가 같은 공식(doom_tolls)으로 각 화면에서 따로 그린다.
const DOOM_LEAD := 0.15
const DOOM_GAP := 0.45
const DOOM_TIME := 2.6 # 종 6번
const DOOM_R := 260.0


## 지속 total 동안 울리는 종 수 (마지막 종이 total 안에 들어가게)
static func doom_tolls(total: float) -> int:
	return int((total - DOOM_LEAD) / DOOM_GAP) + 1


func _doom_tick() -> void:
	var n := doom_tolls(ult_total)
	var elapsed := ult_total - ult_t
	while _ult_hits < n and elapsed >= DOOM_LEAD + _ult_hits * DOOM_GAP:
		var last := _ult_hits == n - 1
		_ult_hits += 1
		_doom_toll(last)


func _doom_toll(last: bool) -> void:
	var base := (34.0 + 2.0 * ult_lv()) * might() * (2.5 if last else 1.0)
	game.enemies.in_radius(position, DOOM_R, _tmp)
	for e: EnemyManager.Enemy in _tmp.duplicate():
		var crit: bool = GameRng.rng.randf() < crit_chance()
		# 밀어내기 60 이상: 물리 상태이상이 작은 적 기절·큰 적 무력화 게이지를 함께 건다 (EnemyManager._apply_status)
		game.enemies.damage(e, base * (2.0 if crit else 1.0), position, 220.0 if last else 120.0, crit, false, self, Elem.PHYS)
		if not e.alive:
			continue
		if e.ai == null and not e.elite and not e.def.get("heavy", false):
			e.stun_t = maxf(e.stun_t, 1.0 if last else 0.4)
		elif last:
			game.enemies._stagger(e, 12.0)
	if last:
		game.fx.shake(4.0)


# ---------------------------------------------------------------- 표시

func _animate(delta: float) -> void:
	var anim := "idle"
	# 서 있을 때도 마우스로 조준 중이면 그쪽을 바라본다 (아래쪽은 숨 쉬는 idle 그대로)
	var aiming := (remote_aim if _is_remote() else aim_dir()) != Vector2.ZERO
	if aiming and not _walking:
		if absf(facing.x) > absf(facing.y):
			anim = "stand_right" if facing.x > 0.0 else "stand_left"
		elif facing.y < 0.0:
			anim = "stand_up"
	if _walking:
		# 걷는 모습은 바라보는 쪽(마우스 조준 중이면 커서 쪽)으로.
		# 대각선에서 좌우·위아래 그림이 번갈아 깜빡이지 않게, 지금 축을 조금 더 오래 유지한다
		var look := facing
		var horiz := absf(look.x) > absf(look.y)
		var cur := String(_sprite.animation)
		if cur == "walk_left" or cur == "walk_right":
			horiz = absf(look.x) >= absf(look.y) * 0.75
		elif cur == "walk_up" or cur == "walk_down":
			horiz = absf(look.x) * 0.75 > absf(look.y)
		if horiz:
			anim = "walk_right" if look.x > 0.0 else "walk_left"
		else:
			anim = "walk_down" if look.y > 0.0 else "walk_up"
	if _sprite.animation != anim:
		_sprite.play(anim)
	if _hurt > 0.0:
		_hurt -= delta
		_sprite.self_modulate = Color(2.5, 0.6, 0.6)
	elif invuln_t > 0.0 and dash_t <= 0.0:
		var p := 1.3 + 0.4 * sin(Time.get_ticks_msec() * 0.03)
		_sprite.self_modulate = Color(p, p, p * 1.2)
	elif ult_t > 0.0:
		var p := 1.2 + 0.4 * sin(Time.get_ticks_msec() * 0.02)
		var c: Color = cdef.color
		_sprite.self_modulate = Color(c.r * p, c.g * p, c.b * p)
	else:
		_sprite.self_modulate = Color.WHITE
	queue_redraw()


func _draw() -> void:
	if downed:
		# 빛기둥 (2026-12-09, 사용자: "쓰러진 동료가 잘 보이게 기둥 같은것을"): 멀리서도 보이게 위로 솟는 빛,
		# 위로 갈수록 옅어지고 천천히 숨쉰다. 빨강 = 일으켜야 함, 초록 = 두 번째 숨으로 곧 일어남
		var tt := Time.get_ticks_msec() * 0.001
		var pc := Color(0.5, 2.0, 0.9) if second_wind else Color(2.2, 0.45, 0.45)
		var pulse := 0.75 + 0.25 * sin(tt * 4.0)
		var ph := 170.0
		var n := 14
		for k in n:
			var y0 := -ph * k / n
			var f := 1.0 - float(k) / n
			draw_rect(Rect2(-9.0, y0 - ph / n, 18.0, ph / n + 0.5), Color(pc.r, pc.g, pc.b, 0.10 * f * pulse))
			draw_rect(Rect2(-2.5, y0 - ph / n, 5.0, ph / n + 0.5), Color(pc.r, pc.g, pc.b, 0.45 * f * pulse))
		# 기둥을 타고 오르는 빛 알갱이
		for k in 5:
			var u := fposmod(tt * 0.5 + k * 0.2, 1.0)
			draw_circle(Vector2(sin(tt * 3.0 + k) * 5.0, -u * ph), 1.6, Color(pc.r, pc.g, pc.b, 0.8 * (1.0 - u)))
		# 바닥 빛 (납작한 타원)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, 16.0, Color(pc.r, pc.g, pc.b, 0.18 * pulse))
		draw_set_transform(Vector2.ZERO)
		# 쓰러짐: 남은 시간 고리(빨강) + 부활 진행 고리(초록)
		draw_arc(Vector2(0, -12), 14.0, -PI * 0.5, -PI * 0.5 + TAU * bleed_t / bleed_max(), 32, Color(0.6, 2.2, 1.0, 0.9) if second_wind else Color(2.0, 0.4, 0.4, 0.8), 1.5)
		if revive_progress > 0.0:
			draw_arc(Vector2(0, -12), 18.0, -PI * 0.5, -PI * 0.5 + TAU * revive_progress, 32, Color(0.6, 2.4, 1.0), 2.5)
		draw_arc(Vector2.ZERO, REVIVE_RANGE, 0.0, TAU, 40, Color(0.6, 1.6, 0.9, 0.35), 1.0)
		return
	if not alive:
		return
	# 오라: 가장자리 선 + 아주 옅은 안쪽 (여러 개가 겹쳐도 바닥이 회색으로 덮이지 않게 안쪽은 가장 작은 것만)
	# 동료·AI 는 버프 오라(세 번째 값 true: 질주의 찬가·전투의 종)만 그린다. 공격 범위 원까지 그리면 화면이 원으로 덮인다
	var mine: bool = self == game.local_player
	var inner := -1
	for i in auras.size():
		# 아군 오라 원은 그리지 않는다 (2026-12-08, 사용자: "아군의 스킬원은 안보이게")
		if not mine:
			continue
		if inner < 0 or auras[i][0] < auras[inner][0]:
			inner = i
	for i in auras.size():
		# 아군 오라 원은 그리지 않는다 (2026-12-08, 사용자: "아군의 스킬원은 안보이게")
		if not mine:
			continue
		var c: Color = auras[i][1]
		var r: float = auras[i][0]
		# 오라 = 천천히 도는 룬 고리
		Rune.circle(self, Vector2.ZERO, r, Color(c.r * 1.2, c.g * 1.2, c.b * 1.2, 0.35), 1.0, Time.get_ticks_msec() * 0.0004 * (1.0 if i % 2 == 0 else -1.0))
		if i == inner:
			draw_circle(Vector2.ZERO, r, Color(c.r, c.g, c.b, 0.03))
	if taunt_t > 0.0:
		draw_arc(Vector2(0, -34), 4.0, 0.0, TAU, 12, Color(2.5, 0.5, 0.5), 1.5)
	# 발밑 체력 막대: 동료만. 내 체력은 HUD 의 체력 구슬이 보여 준다
	if game != null and self == game.local_player:
		return
	_draw_cast_pops()
	var w := 20.0
	draw_rect(Rect2(-w * 0.5, 3, w, 2.5), Color(0.1, 0.05, 0.1, 0.9))
	draw_rect(Rect2(-w * 0.5, 3, w * hp / max_hp, 2.5), Color(1.8, 0.3, 0.35))
	if shield > 0.0:
		draw_rect(Rect2(-w * 0.5, 6, w * minf(shield / max_hp, 1.0), 1.5), Color(1.6, 1.8, 2.4))


## 동료·AI 가 기술을 쓰면 머리 위에 그 기술 아이콘이 잠깐 떠오른다 (2026-12-08, 사용자 요청).
## 기술이 저절로 자주 나가므로 너무 어지럽지 않게: 같은 기술은 CAST_SAME 초에 한 번, 새 아이콘은 CAST_GAP 초 간격,
## 머리 위에는 최대 CAST_MAX 개. 방장·혼자 하기 화면에서만 보인다 (참가자 화면에는 아직 없음).
const CAST_LIFE := 0.9
const CAST_GAP := 0.3
const CAST_SAME := 2.5
const CAST_MAX := 2
const CAST_PX := 20.0
static var _cast_icons := {} # 무기 id -> Texture2D (없으면 null)
var _cast_pops: Array = [] # [Texture2D, 지난 시간]
var _cast_last := {} # 무기 id -> 마지막으로 띄운 game.time
var _cast_wait := 0.0


## 아이콘을 띄우지 않는 기술 (사용자: 안 보여도 된다)
##   바닥에 까는 것: 불씨 등잔 불길, 역병 안개 독구름
##   몸 주위를 도는 것: 철퇴 사슬, 서리 고리, 성광 원반, 회전 낫
const CAST_SKIP := ["ember_lantern", "plague_cloud", "flail", "frost_ring", "holy_disc", "spin_scythe"]


func _push_cast_pop(wid: String) -> void:
	if wid in CAST_SKIP:
		return
	if _cast_wait > 0.0 or game.time - float(_cast_last.get(wid, -99.0)) < CAST_SAME:
		return
	if not _cast_icons.has(wid):
		var path := str(Upgrades.WEAPONS.get(wid, {}).get("icon", ""))
		_cast_icons[wid] = load(path) if path != "" and ResourceLoader.exists(path) else null
	var tex: Texture2D = _cast_icons[wid]
	if tex == null:
		return
	_cast_last[wid] = game.time
	_cast_wait = CAST_GAP
	_cast_pops.append([tex, 0.0])
	if _cast_pops.size() > CAST_MAX:
		_cast_pops.remove_at(0)


func _tick_cast_pops(delta: float) -> void:
	_cast_wait = maxf(_cast_wait - delta, 0.0)
	if _cast_pops.is_empty():
		return
	for c: Array in _cast_pops:
		c[1] = float(c[1]) + delta
	while not _cast_pops.is_empty() and float(_cast_pops[0][1]) >= CAST_LIFE:
		_cast_pops.remove_at(0)


func _draw_cast_pops() -> void:
	var col: Color = ClassDefs.DEFS.get(class_id, {}).get("color", Color.WHITE)
	for i in _cast_pops.size():
		var tex: Texture2D = _cast_pops[i][0]
		var t: float = _cast_pops[i][1]
		var u := t / CAST_LIFE
		# 튀어 오르며 커졌다가 위로 떠오르며 사라진다. 두 개면 옆으로 나란히
		var pop := minf(t / 0.12, 1.0)
		var sc := 0.6 + 0.4 * pop + (0.25 * (1.0 - (t - 0.12) / 0.15) if t > 0.12 and t < 0.27 else 0.0)
		var a := 1.0 if u < 0.65 else 1.0 - (u - 0.65) / 0.35
		var off := (float(i) - float(_cast_pops.size() - 1) * 0.5) * (CAST_PX + 4.0)
		var c := Vector2(off, -50.0 - u * 8.0)
		var r := CAST_PX * 0.5 * sc + 2.5
		draw_circle(c, r, Color(0.04, 0.03, 0.07, 0.55 * a))
		draw_arc(c, r, 0.0, TAU, 20, Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, 0.9 * a), 1.2)
		var ts := tex.get_size()
		var k := CAST_PX * sc / maxf(ts.x, ts.y)
		draw_texture_rect(tex, Rect2(c - ts * k * 0.5, ts * k), false, Color(1.8, 1.8, 1.8, a)) # 밝게 (이펙트 그림이라 원래 어둡다)


## 걸음 출렁임·기울기·숨쉬기 (보이는 것만). 방장·참가자 모두 매 프레임
const OUTLINE := preload("res://shaders/outline.gdshader")
var _outlined := false


func _process(delta: float) -> void:
	if _sprite == null or delta <= 0.0:
		return
	# 내 캐릭터만 밝은 테두리 + 이펙트 위에 그린다 (사용자: "내 캐릭이 잘 안보여")
	if not _outlined and game != null and self == game.local_player:
		_outlined = true
		var m := ShaderMaterial.new()
		m.shader = OUTLINE
		_sprite.material = m
		_sprite.z_index = 6
	if _vis_pos == Vector2.INF:
		_vis_pos = position
	var v := (position - _vis_pos) / delta
	_vis_pos = position
	if v.length() > 600.0 or not alive or downed:
		v = Vector2.ZERO # 순간이동·쓰러짐은 걸음으로 치지 않는다
	_vis_vel = _vis_vel.lerp(v, 1.0 - exp(-14.0 * delta))
	var sp := _vis_vel.length()
	if _walking and sp < WALK_OFF:
		_walking = false
	elif not _walking and sp > WALK_ON:
		_walking = true
	var walk := clampf((sp - WALK_OFF) / 40.0, 0.0, 1.0) if _walking else 0.0
	# 한 걸음(그림 두 장)마다 한 번 튄다: 걷기 그림 속도도 실제 빠르기에 맞춘다
	var ref: float = maxf(base_speed, 40.0)
	_sprite.speed_scale = clampf(sp / ref, 0.6, 1.6) if walk > 0.3 else 1.0
	_step += delta * TAU * 2.2 * clampf(sp / ref, 0.0, 1.6)
	var bob := absf(sin(_step)) * 1.5 * walk
	var land := (1.0 - absf(sin(_step))) * walk # 발이 땅에 닿는 순간 살짝 눌림
	var breathe := sin(Time.get_ticks_msec() * 0.0032 + float(peer_id)) * (1.0 - walk)
	if not alive or downed:
		bob = 0.0
		land = 0.0
		breathe = 0.0
	_sprite.position = Vector2(0.0, -bob)
	_sprite.rotation = lerpf(_sprite.rotation, clampf(_vis_vel.x / 1600.0, -0.05, 0.05), 1.0 - exp(-12.0 * delta))
	_sprite.scale = Vector2(SPRITE_SCALE * (1.0 + 0.035 * land - 0.008 * breathe), SPRITE_SCALE * (1.0 - 0.035 * land + 0.012 * breathe))


## 방장 쪽에서 본 원격(참가자) 플레이어인가
func _is_remote() -> bool:
	return Net.is_online() and peer_id != Net.my_id()


## 쓰러진 동안: 동료가 곁에 서 있으면 부활 진행 (사제가 일으키면 2배 빠름), 시간이 다 되면 완전히 쓰러짐
func _downed_tick(delta: float) -> void:
	bleed_t -= delta
	var helper: Player = null
	for p: Player in game.players:
		if p != self and p.alive and p.position.distance_to(position) <= REVIVE_RANGE:
			helper = p
			if p.class_id == "priest":
				break
	if helper != null:
		revive_progress += delta / REVIVE_TIME * (2.0 if helper.class_id == "priest" else 1.0)
		if revive_progress >= 1.0:
			revive(0.3)
			print("[player] revived peer=%d by %s t=%.0f" % [peer_id, helper.class_id, game.time])
			game.hud.toast(Loc.f("%s 부활!", display_name))
			game.fx.ring(position, 30.0, Color(0.6, 1.0, 0.7), 0.5)
			return
	else:
		revive_progress = maxf(revive_progress - delta * 0.2, 0.0)
	if bleed_t <= 0.0:
		if second_wind:
			_second_wind_up()
			return
		downed = false
		game.hud.toast(Loc.f("%s 완전히 쓰러졌습니다", display_name))
	queue_redraw()


## 두 번째 숨: 셈이 끝나 체력 50%로 일어난다
func _second_wind_up() -> void:
	revive(0.5)
	game.fx.ring(position, 90.0, Color(0.5, 1.0, 0.7), 0.5)
	# 불사조 부활 (그림 바닥 고리가 칸 아래쪽 85%: 발밑에 맞춘다)
	game.fx.play("rebirth_phoenix", position, 1.0, Color(1.2, 1.15, 1.1), 9.0, true, 0.0, 44.0)
	game.enemies.clear_hazards()
	_tell(Loc.t("두 번째 숨! 체력 50%로 일어났습니다"))
	print("[player] second wind t=%.0f class=%s" % [game.time, class_id])


## 이 플레이어 화면에 짧은 알림 (방장 자신은 바로, 참가자는 이벤트로)
func _tell(msg: String) -> void:
	if self == game.local_player:
		game.hud.toast(msg)
	elif game.sync != null:
		game.sync.push_event("toast", [msg], peer_id)


## 쓰러짐 고리·막대의 꽉 찬 길이 (두 번째 숨은 10초, 보통 쓰러짐은 30초)
func bleed_max() -> float:
	return SECOND_WIND_TIME if second_wind else BLEED_TIME


## 참가자: 내 입력을 방장에게 보낸다 (판정은 방장이 한다)
func client_tick(delta: float) -> void:
	if not alive:
		return
	var mv := _bot_move(delta) if autoplay else _player_input()
	_send_t -= delta
	if _send_t <= 0.0:
		_send_t = 1.0 / 30.0
		Net.send_input.rpc_id(1, mv, Vector2.ZERO if autoplay else aim_dir())
	if ult_charge >= 100.0 and (ult_request or (not autoplay and Input.is_action_just_pressed("ult")) or (autoplay and _bot_t < 0.1)):
		Net.req_ult.rpc_id(1)
	ult_request = false
	if blink_cd <= 0.0 and (blink_request or (not autoplay and Input.is_action_just_pressed("blink"))):
		Net.req_blink.rpc_id(1, _blink_dir())
	blink_request = false
	var want_potion := potion_request or (not autoplay and Input.is_action_just_pressed("potion"))
	potion_request = false
	if want_potion and _potion_press_ok():
		Net.req_potion.rpc_id(1)
		potion_cd = POTION_CD # 방장 상태가 올 때까지 두 번 보내지 않게 (판정은 방장)


## 참가자: 방장이 보낸 상태를 그대로 적용 (위치는 NetSync 가 보간)
func apply_state(st: Array) -> void:
	# 순서는 NetSync._player_state 와 같다
	var anim: String = st[2]
	_sprite.flip_h = st[3]
	_sprite.self_modulate = st[4]
	hp = st[5]
	max_hp = st[6]
	shield = st[7]
	alive = st[8]
	downed = st[9]
	revive_progress = st[10]
	bleed_t = st[11]
	auras = st[12]
	taunt_t = 1.0 if st[13] else 0.0
	level = st[14]
	xp = st[15]
	xp_next = st[16]
	ult_charge = st[17]
	ult_t = st[18]
	ult_total = st[19]
	blink_cd = st[20]
	choose_t = st[21]
	status_bits = st[22] if st.size() > 22 else 0
	if st.size() > 24:
		gold = st[23]
		gold_earned = st[24]
	if st.size() > 26:
		potions = st[25]
		potion_cd = st[26]
	if st.size() > 27:
		second_wind = st[27]
	buff_view = st[28] if st.size() > 28 else []
	if st.size() > 29:
		pending_levels = st[29]
	if anim != _last_anim:
		_last_anim = anim
		_sprite.play(anim)
	queue_redraw()


## 마우스 조준: 마우스를 쓰는 동안 캐릭터는 커서 쪽을 바라본다(키보드로 움직여도).
## 터치·자동 플레이·마우스를 아직 안 움직였을 때는 ZERO (이동 방향을 바라봄).
func aim_dir() -> Vector2:
	if autoplay or game.touch_mode or not game.mouse_seen:
		return Vector2.ZERO
	var to := get_global_mouse_position() - (position + Vector2(0, -12))
	return to.normalized() if to.length() > 6.0 else Vector2.ZERO


## 키보드·패드가 우선, 입력이 없으면 마우스 왼쪽 버튼을 누르고 있는 동안 커서 쪽으로 걷는다.
func _player_input() -> Vector2:
	if game.touch_move != Vector2.ZERO:
		return game.touch_move
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if v != Vector2.ZERO or not game.mouse_move or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return v
	var to := get_global_mouse_position() - (position + Vector2(0, -12))
	var d := to.length()
	if d < 4.0:
		return Vector2.ZERO
	return to / d * clampf(d / 24.0, 0.3, 1.0)


## 자동 플레이(테스트용): 주변 적을 피하고, 보석 쪽으로 움직이며 크게 원을 그린다.
func _bot_input(delta: float) -> Vector2:
	_bot_t -= delta
	if _bot_t <= 0.0:
		_bot_t = 1.5
		_bot_dir = _bot_dir.rotated(1.1)
	# 쓰러진 동료가 있으면 곁으로 가서 일으킨다
	for p: Player in game.players:
		if p != self and p.downed and p.position.distance_to(position) < 500.0:
			var to := p.position - position
			return to.normalized() if to.length() > 10.0 else Vector2.ZERO
	# 묶이면 점멸로 푼다 (사람도 그렇게 하도록 안내)
	if st_root_t > 0.0 and blink_cd <= 0.0:
		blink(_bot_dir.normalized() * BLINK_DIST)
	var ai := follow != null
	if ai:
		_ai_roll_t -= delta
		_ai_lazy_t -= delta
		if _ai_roll_t <= 0.0:
			_ai_roll_t = 2.0
			if GameRng.rng.randf() < AI_CARELESS:
				_ai_lazy_t = 1.4
	var lazy := ai and _ai_lazy_t > 0.0
	# 날아오는 냉기 구슬은 옆으로 비켜 피한다 (사람도 보고 피할 수 있는 속도)
	var dodge: Vector2 = Vector2.ZERO if lazy else game.enemies.shot_dodge(position + Vector2(0, -10), 46.0)
	if dodge != Vector2.ZERO:
		return dodge
	# AI 파티원: 멀어지면 돌아가고, 아주 멀면 순간이동
	var lead := Vector2.ZERO
	if follow != null and is_instance_valid(follow) and (follow.alive or follow.downed):
		var to_l := follow.position - position
		var dl := to_l.length()
		if dl > FOLLOW_BLINK and blink_cd <= 0.0:
			blink(to_l / dl * BLINK_DIST)
		if dl > FOLLOW_FAR:
			return (to_l / dl + game.props.push(position) * 0.5).limit_length(1.0)
		if dl > FOLLOW_NEAR:
			lead = to_l / dl * clampf((dl - FOLLOW_NEAR) / (FOLLOW_FAR - FOLLOW_NEAR), 0.0, 1.0)
	# 닫힌 경기장: 벽에 몰리지 않게 벽 가까이에서는 안쪽으로 민다 (사람도 구석을 피한다)
	var wall: Vector2 = _wall_push() + game.props.push(position) # 맵 장애물도 벽처럼 피한다
	if wall != Vector2.ZERO and _bot_dir.dot(wall) < 0.0:
		_bot_dir = _bot_dir.bounce(wall.normalized())
	_tmp.clear()
	if not lazy:
		game.enemies.in_radius(position, AI_AVOID_R if ai else 55.0, _tmp)
	if not _tmp.is_empty():
		var away := Vector2.ZERO
		for e: EnemyManager.Enemy in _tmp:
			var d := position - e.pos
			away += d / maxf(d.length_squared(), 1.0)
		away = away.normalized() + wall * 1.5
		# 둘러싸이면 점멸로 빠져나간다
		if _tmp.size() >= (7 if ai else 5) and blink_cd <= 0.0:
			blink(away.normalized() * BLINK_DIST)
		return (away.normalized() + away.normalized().orthogonal() * 0.6 + _bot_dir * 0.2 + lead * 1.2).limit_length(1.0)
	# AI 동료는 다쳤을 때 물약만 찾아간다 (보석·자석·금화·상자는 사람 몫, 2026-12-12 "AI 팀원들은 포션만 먹게")
	var gem: Variant = null
	if follow == null:
		gem = game.pickups.nearest_gem(position, 300.0)
	elif hp < max_hp * 0.8:
		gem = game.pickups.nearest_gem(position, 300.0, true)
	if follow != null and is_instance_valid(follow):
		# AI 파티원: 보석은 따라다니는 사람 근처 것만 줍고, 할 일이 없으면 그 사람 곁(자리 하나씩)으로
		if gem != null and (gem as Vector2).distance_to(follow.position) > FOLLOW_FAR * 0.8:
			gem = null
		if gem == null:
			var slot: Vector2 = follow.position + Vector2.RIGHT.rotated(TAU * float(peer_id % 3) / 3.0 + game.time * 0.25) * 36.0 # 버프 오라 반경을 반으로 줄여서 가깝게 붙는다
			var ts := slot - position
			# 자리 근처에서 멈췄다 섰다를 반복하지 않게: 18 안이면 멈추고, 멈춘 뒤엔 30 넘게 벌어져야 다시 간다
			var near := 30.0 if _mv == Vector2.ZERO else 18.0
			return (ts / maxf(ts.length(), 24.0) + wall).limit_length(1.0) if ts.length() > near else Vector2.ZERO
	if gem != null:
		return ((gem - position).normalized() + wall + lead).limit_length(1.0)
	return (_bot_dir + wall + lead).limit_length(1.0)


## 자동 조작 + 맵 장애물: 앞의 바위는 돌아가고, 바위에 걸려 0.5초 동안 거의 못 움직이면 방향을 바꾼다
func _bot_move(delta: float) -> Vector2:
	# 시험 --idle: 내 캐릭터는 자동으로 고르기·궁극기만 하고 제자리에 서 있다 (가만히 있을 때 난이도 재기)
	if follow == null and "--idle" in OS.get_cmdline_user_args():
		return Vector2.ZERO
	var mv := _bot_input(delta)
	if mv == Vector2.ZERO:
		_bot_stuck_t = 0.0
		_bot_last = position
		return mv
	mv = game.props.steer(position, mv, radius, 1.0)
	_bot_stuck_t += delta
	if _bot_stuck_t >= 0.5:
		if position.distance_to(_bot_last) < speed() * _bot_stuck_t * 0.25 and game.props.clearance(position) < radius + 10.0:
			_bot_dir = _bot_dir.rotated(PI * 0.5)
			_bot_t = 1.5
			_bot_kick = 0.4
		_bot_last = position
		_bot_stuck_t = 0.0
	if _bot_kick > 0.0:
		_bot_kick -= delta
		return game.props.steer(position, _bot_dir.normalized(), radius, 1.0)
	return mv


## 벽까지 140 안쪽이면 가까울수록 크게 안쪽으로 (0~1)
func _wall_push() -> Vector2:
	var a: Rect2 = Game.ARENA
	var m := 140.0
	var v := Vector2.ZERO
	v.x += maxf(0.0, m - (position.x - a.position.x)) / m - maxf(0.0, m - (a.end.x - position.x)) / m
	v.y += maxf(0.0, m - (position.y - a.position.y)) / m - maxf(0.0, m - (a.end.y - position.y)) / m
	return v
