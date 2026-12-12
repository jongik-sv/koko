class_name Equipment
extends RefCounted
## 장비 (스테이지 사이 '정비' 화면에서 판 안 금화로 산다). 데이터와 계산만 여기 둔다.
## 장비 칸은 5개(무기·갑옷·목걸이·반지 둘). 아이템 종류(slot)는 weapon/armor/amulet/ring 이고 반지는 ring1·ring2 어느 칸에나 낀다. 효과(mods) 키는 meta.gd 맨 위 설명과 같다.
## 아이템은 네트워크로 그대로 보낼 수 있게 String/int/float/Dictionary/Array 만 쓴다 (색은 등급 번호로).
##
## 아이템 Dictionary:
##   {id, base, slot, tier, name, desc, price, mods, icon}
##   id    : 이번 판에서 유일한 문자열 (기반_등급_난수)
##   tier  : 0 일반, 1 희귀, 2 영웅, 3 전설, 4 신화, 5 태고 (TIER_NAME, TIER_COLOR 의 번호)
##   extra : 추가 옵션 [[효과 키, 굴림 0~100], ...] (2026-12-08). 값은 AFFIX·등급·굴림에서 다시 계산한다 (rebuild 가 검사)
##   ilvl  : 아이템 레벨 = 얻을 때 캐릭터 레벨 (2026-12-10). 효과가 ilvl 만큼 세진다 (ilvl_mult). 예전 아이템은 1
##   q     : 기반 효과 품질 굴림 0~100 (기반 효과 ×0.8~1.2). 예전 아이템은 50 (×1.0)
##   price : 살 때 값. 팔 때는 절반 (sell_price)
##   icon  : res://assets/sprites/equip/<기반>.png (아직 없으면 화면에서 도형으로 대신 그린다)
## JSON 을 거치면 int 가 float 로 바뀌므로 읽을 때는 늘 int()/float() 로 감싼다.

## 바지·장갑·신발 칸 (2026-12-09, 사용자: "바지 아이템도 만들어줘", "장갑, 신발도 추가하자")
const SLOTS := ["weapon", "armor", "hands", "legs", "feet", "amulet", "ring1", "ring2"]
## 아이템 종류 (상점 상품을 종류마다 하나씩 보장할 때 쓴다)
const KINDS := ["weapon", "armor", "hands", "legs", "feet", "amulet", "ring"]
const SLOT_NAME := {"weapon": "무기", "armor": "갑옷", "amulet": "목걸이", "ring": "반지", "ring1": "반지 1", "ring2": "반지 2", "legs": "바지", "hands": "장갑", "feet": "신발", "trinket": "장신구"}
## 예전 저장의 장신구 기반 -> 새 종류 (rebuild 가 BASES 의 slot 을 따르므로 기반 id 는 그대로 둔다)

## 등급: 이름, 색, 기본 값, 효과 배수
## 신화 (2026-12-08, 사용자: "아이템 등급 신화 등급 추가하자. 옵션도 더 다양하면 좋겠어"): 7스테이지쯤부터 드물게
## 태고 (2026-12-12, 사용자: "태고 하자", "어려움 10단계에서 10% 정도 주고 상점에서도 아주 드물게 비싼 값에"):
## 신화 위. 효과 ×5.2, 옵션 5~6개, 그리고 늘 '받는 피해 -3%' 가 붙는다 (TAEGO_ARMOR). 매우 어려움을 버티려면 두세 개는 있어야
const TIER_NAME := ["일반", "희귀", "영웅", "전설", "신화", "태고"]
const TIER_COLOR := [
	Color(0.82, 0.82, 0.88),
	Color(0.35, 0.72, 1.0),
	Color(0.82, 0.45, 1.0),
	Color(1.0, 0.72, 0.22),
	Color(1.0, 0.3, 0.32),
	Color(0.32, 1.0, 0.8),
]
const TIER_PRICE := [40, 90, 180, 350, 650, 6000]
## 좋은 효과(+)에 곱한다. 일반 +8% -> 전설 +24% -> 신화 +32%
const TIER_MULT := [1.0, 1.5, 2.2, 3.0, 4.0, 5.2]
const TAEGO := 5
const TAEGO_ARMOR := 0.03

## 추가 옵션 (기반 효과 위에 무작위로 붙는다). 등급별 개수, 효과 키 -> 일반 등급 기준 값.
## 값 = 기준 × 등급 배수 × (0.7 ~ 1.3, 굴림). 기반에 이미 있는 효과와 같은 키는 붙지 않는다.
## 디아블로처럼 (2026-12-10, 사용자: "아이템도 랜덤성이 강하게 해서 디아블로 처럼 아이템 모으는 재미"):
## 옵션 개수도 굴린다 [최소, 최대]. 일반 0~1, 희귀 1~2, 영웅 2~3, 전설 3~4, 신화 4~5
const EXTRA_MIN := [0, 1, 2, 3, 4, 5]
const EXTRA_N := [1, 2, 3, 4, 5, 6]
## 옵션 값 굴림 폭: 기준의 0.5~1.5배 (예전 0.7~1.3)
const AFFIX_LO := 0.5
const AFFIX_SPAN := 1.0
## 스킬 레벨 옵션 (사용자: "아이템에서 스킬 레벨도 올리도록"): "lvl:<무기>" 그 스킬 +n, "lvl_all" 모든 스킬 +1.
## 아이템 하나에 스킬 옵션은 하나까지. 붙을 확률(등급별)과 최대 +n
const SKILL_CHANCE := [0.08, 0.15, 0.25, 0.35, 0.5, 0.65]
const SKILL_MAX := [1, 1, 2, 2, 3, 3]
## 모든 스킬 +1: 전설 이상 목걸이·무기에만, 스킬 옵션이 붙을 때 이 확률로
const SKILL_ALL_CHANCE := 0.3
## 아이템 레벨 배수: 1 + 0.006 × (ilvl-1). Lv 64 ×1.38, Lv 115 ×1.68 (캐릭터 레벨 보너스 +1%/레벨 보다 느리게)
const ILVL_STEP := 0.006
const ILVL_MAX := 150
const AFFIX := {
	"might": 0.03, "haste": 0.03, "crit": 0.01, "area": 0.03, "duration": 0.03, "status": 0.04,
	"hp": 0.03, "armor": 0.008, "speed": 0.02, "magnet": 0.1, "ult_charge": 0.04, "leech": 0.003,
	"regen": 0.0025, "xp": 0.04, "gold": 0.05, "boss": 0.04, "dodge": 0.008,
}

## 정수로만 의미가 있는 키 (player.gd 가 int() 로 읽는다). 등급 배수를 곱하지 않는다
const INT_KEYS := ["amount", "minion", "lvl_all"]
## 값이 비율이 아니라 절대값인 키 (0.05 = 5%p)
const ABS_KEYS := ["crit", "armor", "dodge", "regen"]

## 아이템 기반 24개 (칸마다 8개). 효과는 '일반' 등급 기준 값이다.
## 나쁜 효과(-)는 등급이 올라도 sqrt(배수)만큼만 커진다 (전설 맞바꿈 아이템이 체력 -30% 가 되지 않게).
## 방어(armor)는 갑옷 칸에만 둔다: 전설이어도 +9% 정도라 직업·패시브·성장과 합쳐도 0.8 상한까지 쉽게 가지 않는다.
## min_tier: 그 등급 아래로는 나오지 않는다 (투사체 +1 같은 정수 효과는 비싼 등급에서만)
## pm: 값 배수 (효과가 조금 센 기반은 조금 비싸다)
const BASES := [
	# ---------------- 무기: 공격
	{"id": "w_ember_blade", "slot": "weapon", "name": "잿불 검", "desc": "식지 않는 잿불이 날에 깃든 검", "mods": {"might": 0.08}, "pm": 1.0},
	{"id": "w_gale_bow", "slot": "weapon", "name": "바람결 활", "desc": "시위가 바람처럼 가볍다", "mods": {"haste": 0.08}, "pm": 1.0},
	{"id": "w_moon_sickle", "slot": "weapon", "name": "초승달 낫", "desc": "달빛에 벼린 날이 급소를 찾는다", "mods": {"crit": 0.02, "might": 0.04}, "pm": 1.05},
	{"id": "w_giant_maul", "slot": "weapon", "name": "거인의 철퇴", "desc": "무겁지만 한 방이 크다", "mods": {"might": 0.1, "speed": -0.05}, "pm": 1.0},
	{"id": "w_twin_fang", "slot": "weapon", "name": "쌍송곳니 단검", "desc": "날아가는 공격이 모두 한 발씩 더 나간다. 대신 한 발은 조금 약하다", "mods": {"amount": 1, "might": -0.1, "haste": 0.03}, "pm": 1.1, "min_tier": 2},
	{"id": "w_storm_staff", "slot": "weapon", "name": "폭풍 지팡이", "desc": "끝에 매달린 구슬에서 번개가 튄다", "mods": {"area": 0.06, "duration": 0.05}, "pm": 1.0},
	{"id": "w_venom_whip", "slot": "weapon", "name": "독사 채찍", "desc": "스친 자리마다 독이 스민다", "mods": {"status": 0.1}, "pm": 0.95},
	{"id": "w_blood_axe", "slot": "weapon", "name": "피에 굶주린 도끼", "desc": "주인의 피까지 탐낸다", "mods": {"might": 0.09, "crit": 0.015, "hp": -0.08, "leech": 0.008}, "pm": 1.1},
	# ---------------- 갑옷: 방어·이동
	{"id": "a_leather_vest", "slot": "armor", "name": "질긴 가죽 조끼", "desc": "수없이 기운 자국이 남은 조끼", "mods": {"hp": 0.08}, "pm": 0.95},
	{"id": "a_iron_mail", "slot": "armor", "name": "강철 사슬갑옷", "desc": "촘촘한 고리가 이빨을 막는다", "mods": {"armor": 0.03}, "pm": 1.05},
	{"id": "a_wind_cloak", "slot": "armor", "name": "바람 망토", "desc": "걸음마다 등을 떠미는 바람", "mods": {"speed": 0.05}, "pm": 1.0},
	{"id": "a_bulwark_plate", "slot": "armor", "name": "성벽 판금", "desc": "움직이는 성벽. 대신 느리다", "mods": {"armor": 0.03, "hp": 0.05, "speed": -0.05}, "pm": 1.1},
	{"id": "a_thorn_coat", "slot": "armor", "name": "가시덩굴 외투", "desc": "다가오는 자를 찌르는 덩굴", "mods": {"armor": 0.015, "might": 0.04}, "pm": 1.0},
	{"id": "a_sage_robe", "slot": "armor", "name": "현자의 로브", "desc": "별자리가 수놓인 깊은 남색 로브", "mods": {"duration": 0.06, "area": 0.04}, "pm": 1.0},
	{"id": "a_berserk_harness", "slot": "armor", "name": "광전사의 가죽끈", "desc": "몸을 내주고 분노를 얻는다", "mods": {"might": 0.07, "haste": 0.04, "armor": -0.04}, "pm": 1.0},
	{"id": "a_spirit_shroud", "slot": "armor", "name": "망령의 수의", "desc": "떠도는 혼이 하나 더 따라온다", "mods": {"minion": 1, "hp": 0.04}, "pm": 1.0, "min_tier": 1},
	# ---------------- 목걸이: 보조
	{"id": "t_lodestone", "slot": "amulet", "name": "자석석 목걸이", "desc": "흩어진 보석이 저절로 끌려온다", "mods": {"magnet": 0.25}, "pm": 0.85},
	{"id": "t_hourglass", "slot": "amulet", "name": "모래시계 펜던트", "desc": "모래가 조금 느리게 떨어진다", "mods": {"haste": 0.05, "duration": 0.04}, "pm": 1.0},
	{"id": "t_phoenix_plume", "slot": "amulet", "name": "불사조 깃털 목걸이", "desc": "아직 식지 않은 깃털", "mods": {"hp": 0.04, "ult_charge": 0.08}, "pm": 1.0},
	{"id": "t_witch_charm", "slot": "amulet", "name": "마녀의 부적", "desc": "매듭마다 저주가 한 겹씩", "mods": {"status": 0.07, "duration": 0.04}, "pm": 1.0},
	{"id": "n_blood_pendant", "slot": "amulet", "name": "핏방울 펜던트", "desc": "벤 만큼 피가 돌아온다", "mods": {"leech": 0.02}, "pm": 1.15},
	# ---------------- 반지: 보조 (두 개까지)
	{"id": "t_eagle_ring", "slot": "ring", "name": "독수리 눈 반지", "desc": "약점을 놓치지 않는 호박색 눈", "mods": {"crit": 0.025}, "pm": 1.0},
	{"id": "t_rune_stone", "slot": "ring", "name": "폭주 룬 반지", "desc": "새긴 룬이 쉬지 않고 맥동한다", "mods": {"ult_charge": 0.1, "ult_time": 0.08}, "pm": 1.0},
	{"id": "t_gambler_dice", "slot": "ring", "name": "도박꾼의 반지", "desc": "주사위 눈이 박혀 있다. 크게 걸고 크게 맞는다", "mods": {"crit": 0.035, "armor": -0.03}, "pm": 1.0},
	{"id": "t_prism_lens", "slot": "ring", "name": "프리즘 반지", "desc": "빛을 넓게 흩뿌리는 수정", "mods": {"area": 0.08}, "pm": 1.0},
	{"id": "r_vampire_ring", "slot": "ring", "name": "흡혈귀의 반지", "desc": "차갑고, 피 냄새가 난다", "mods": {"leech": 0.015, "hp": -0.03}, "pm": 1.05},
	# ---------------- 바지: 버티기 (체력·재생·회피 위주, 방어는 갑옷 칸에만)
	{"id": "l_iron_greaves", "slot": "legs", "name": "강철 정강이받이", "desc": "무겁지만 쓰러지지 않는다", "mods": {"hp": 0.07, "speed": -0.02}, "pm": 1.0},
	{"id": "l_shadow_leggings", "slot": "legs", "name": "그림자 각반", "desc": "발소리가 나지 않는다", "mods": {"dodge": 0.02, "speed": 0.02}, "pm": 1.05},
	{"id": "l_ember_trousers", "slot": "legs", "name": "잿불 바지", "desc": "밑단에서 불씨가 떨어진다", "mods": {"might": 0.05}, "pm": 1.0},
	{"id": "l_moss_wraps", "slot": "legs", "name": "이끼 감발", "desc": "젖은 이끼가 상처를 덮는다", "mods": {"regen": 0.004, "hp": 0.03}, "pm": 1.0},
	{"id": "l_bone_tassets", "slot": "legs", "name": "뼈 허리갑", "desc": "거대 해골의 갈비뼈를 엮었다", "mods": {"hp": 0.04, "boss": 0.06}, "pm": 1.0},
	{"id": "l_storm_kilt", "slot": "legs", "name": "폭풍 치마바지", "desc": "자락이 펄럭일 때마다 번개가 튄다", "mods": {"area": 0.05, "haste": 0.03}, "pm": 1.05},
	# ---------------- 장갑: 손놀림 (재사용·치명타·상태이상·흡혈)
	{"id": "g_leather_gloves", "slot": "hands", "name": "손때 묻은 가죽 장갑", "desc": "손에 꼭 맞아 시위가 빨리 당겨진다", "mods": {"haste": 0.05}, "pm": 0.9},
	{"id": "g_iron_gauntlet", "slot": "hands", "name": "무쇠 건틀릿", "desc": "주먹 하나가 망치 하나", "mods": {"might": 0.06, "speed": -0.02}, "pm": 1.0},
	{"id": "g_thief_gloves", "slot": "hands", "name": "소매치기 장갑", "desc": "손끝이 빠르고 주머니가 깊다", "mods": {"crit": 0.02, "gold": 0.1}, "pm": 1.0},
	{"id": "g_venom_grips", "slot": "hands", "name": "독샘 손아귀", "desc": "손바닥에서 독이 배어난다", "mods": {"status": 0.08}, "pm": 1.0},
	{"id": "g_blood_claws", "slot": "hands", "name": "피 발톱 장갑", "desc": "할퀸 만큼 피가 돈다", "mods": {"leech": 0.012, "might": 0.02}, "pm": 1.05},
	{"id": "g_sage_mitts", "slot": "hands", "name": "현자의 손싸개", "desc": "손등에 별자리가 수놓였다", "mods": {"duration": 0.05, "ult_charge": 0.06}, "pm": 1.0},
	# ---------------- 신발: 발걸음 (이동 속도·회피·자석·경험치)
	{"id": "b_traveler_boots", "slot": "feet", "name": "나그네 장화", "desc": "먼 길을 걸어 밑창이 닳았다", "mods": {"speed": 0.06}, "pm": 0.9},
	{"id": "b_winged_sandals", "slot": "feet", "name": "날개 달린 샌들", "desc": "발뒤꿈치의 깃털이 바람을 탄다", "mods": {"speed": 0.04, "dodge": 0.015}, "pm": 1.05},
	{"id": "b_iron_sabatons", "slot": "feet", "name": "강철 쇠신", "desc": "땅을 디딜 때마다 쿵 울린다", "mods": {"hp": 0.04, "regen": 0.0025}, "pm": 1.0},
	{"id": "b_magnet_soles", "slot": "feet", "name": "자석 밑창 장화", "desc": "걸을 때마다 쇠붙이가 달라붙는다", "mods": {"magnet": 0.3}, "pm": 0.85},
	{"id": "b_scholar_shoes", "slot": "feet", "name": "학자의 신", "desc": "책방 사이를 오가던 낡은 신", "mods": {"xp": 0.08}, "pm": 0.95},
	{"id": "b_shadow_steps", "slot": "feet", "name": "그림자 발걸음", "desc": "발자국이 남지 않는다", "mods": {"dodge": 0.025}, "pm": 1.05},
]

const ICON_DIR := "res://assets/sprites/equip/"

## 효과 이름 (describe_mods). 순서도 이 순서
const MOD_NAME := {
	"might": "피해", "haste": "공격 속도", "crit": "치명타", "area": "범위", "amount": "투사체",
	"duration": "지속시간", "status": "상태이상", "hp": "최대 체력", "armor": "받는 피해",
	"speed": "이동 속도", "magnet": "획득 범위", "minion": "하수인", "ult_charge": "궁극기 충전",
	"ult_time": "궁극기 지속", "leech": "생명력 흡수",
	"regen": "초당 체력 회복", "xp": "경험치", "gold": "금화 획득", "boss": "보스·엘리트 피해", "dodge": "회피",
	"lvl_all": "모든 스킬 레벨",
}
const WEAPON_MOD_NAME := {"dmg": "피해", "area": "범위", "amt": "발 수", "cd": "재사용 속도", "lvl": "스킬 레벨"}


# ---------------------------------------------------------------- 경제
## 가정 (판 안 금화):
##  - 주 수입은 스테이지 클리어 보상(아래). 처치 금화(처치의 약 2.1%가 1금화), 보물 상자 +20, 금화 카드 +25 는 덤이다.
##  - 스테이지 1 뒤: 50 -> 일반(40 안팎) 하나.
##  - 스테이지 4-5 뒤: 155~190 -> 영웅(180 안팎) 하나쯤. 팔아서 받는 돈(절반)이 더해져 등급을 갈아 올린다.
##  - 전설(350)은 스테이지 7-8 무렵 한 번에, 또는 모아서 산다.
##  - 판은 스테이지 10 까지 (Game.MAX_STAGE). 10 뒤 공식은 예전 끝없는 판에서 쓰던 것으로 남아 있다.
##  - 협동은 각자 지갑. 동료 장비도 팀 전력이 되므로 사람 수가 많으면 1인당 조금 줄인다 (4인 ×0.85).
const PARTY_GOLD := [1.0, 1.0, 0.95, 0.9, 0.85]


## 스테이지 하나를 깼을 때 한 사람이 받는 금화
static func stage_clear_gold(stage: int, party_size: int) -> int:
	var s := maxi(stage, 1)
	var g := 50.0 + 35.0 * float(mini(s, 10) - 1) + 20.0 * float(maxi(s - 10, 0))
	var pf: float = PARTY_GOLD[clampi(party_size, 1, PARTY_GOLD.size() - 1)]
	return int(snappedf(g * pf, 5.0))


## 다시 뽑기 값: 싸게 시작해서 같은 정비 화면에서 누를수록 5씩 오른다 (스테이지 1: 7, 12, 17 ...)
static func reroll_cost(stage: int, rerolls_done: int) -> int:
	return 5 + 2 * maxi(stage, 1) + 5 * maxi(rerolls_done, 0)


## 체력 물약 값 (stage = 방금 깬 스테이지): 15 + 5×스테이지 → 1: 20, 5: 40, 9: 60, 10: 65.
## 클리어 금화(50·190·330·365)의 1/5 안팎. 1스테이지 뒤에는 일반 장비(40)와 물약 하나를 다 살 수 없어 고르게 된다.
## 한 정비 안에서 여러 개 사도 값은 그대로다 (드는 개수는 Player.POTION_MAX 까지)
static func potion_cost(stage: int) -> int:
	return 15 + 5 * maxi(stage, 1)


## 팔 때 값 = 산 값의 절반 (내림)
static func sell_price(item: Variant) -> int:
	if not item is Dictionary or (item as Dictionary).is_empty():
		return 0
	return int(float(item.get("price", 0)) * 0.5)


## 이 아이템을 사면 실제로 내는 돈. 장비는 판이 끝나도 가방에 남으므로 같은 칸에 있던 것은 팔지 않고 가방으로 간다.
## 살 수 있는지 = 금화 >= net_cost (UI 와 방장 판정이 같은 규칙을 쓰도록)
static func net_cost(_equip: Dictionary, item: Dictionary) -> int:
	return int(item.get("price", 0))


## 스테이지가 오를수록 좋은 등급이 잘 나온다. 등급별 가중치 [일반, 희귀, 영웅, 전설, 신화]
##  스테이지 1: 85/15/0/0/0   3: 67/23/5/0/0   5: 49/31/15/3/0   7: 31/39/25/8/1.5   10+: 10/40/35/15/6 근처
## 2026-12-10 (사용자: "아이템도 레벨에 따라서 상점에서 좋은거 나오도록"): stage 는 사다리 칸(1~30) 이고
## 캐릭터 레벨도 본다 (Lv 6.4 마다 한 칸: Lv 64 = 10칸). 10칸 넘으면 30칸까지 전설·신화 쪽으로 옮겨 간다
##  30칸: 0/15/40/30/15
## 태고 가중치: 10칸 0.15 (상품 하나에 0.14%, 여섯 개 한 판에 0.8%) → 30칸 1.0. 아주 드물고 값은 TIER_PRICE 6000 (해골 금화 9000~)
const TAEGO_SHOP := [0.15, 1.0]


static func tier_weights(stage: int, level := 1) -> Array:
	var st := maxf(float(maxi(stage, 1)), float(level) / 6.4)
	if st > 10.0:
		var f := clampf((st - 10.0) / 20.0, 0.0, 1.0)
		var a := [10.0, 40.0, 35.0, 15.0, 6.0, TAEGO_SHOP[0]]
		var b := [0.0, 15.0, 40.0, 30.0, 15.0, TAEGO_SHOP[1]]
		var out: Array = []
		for i in a.size():
			out.append(lerpf(a[i], b[i], f))
		return out
	var s := st - 1.0
	return [
		maxf(10.0, 85.0 - 9.0 * s),
		minf(40.0, 15.0 + 4.0 * s),
		clampf(5.0 * (s - 1.0), 0.0, 35.0),
		clampf(2.5 * (s - 2.0), 0.0, 15.0),
		clampf(1.5 * (s - 5.0), 0.0, 6.0),
		TAEGO_SHOP[0] if s >= 9.0 else 0.0,
	]


## 보스 전리품 (2026-12-09, 사용자: "보스를 잡으면 영웅이상 아이템도 얻도록"): 영웅 이상. stage = 사다리 칸(1~30).
## 2026-12-10 (사용자: "보통의 클리어 보상은 전설은 1% 정도만 … 영웅등급만 주로", "어려움은 영웅 80%, 전설 18%, 신화 2%,
## 매우 어려움은 영웅 40%, 전설 40%, 신화 20% … 같은 등급에서도 높은 판을 올라갈 수록 자연스럽게"):
## 등급 평균이 위 값이 되게, 칸마다 끊김 없이 직선으로 오른다 (각 등급 1스테이지 → 10스테이지)
##   전설: 보통 0 → 2%,  어려움 2 → 34%,  매우 어려움 34 → 46%
##   신화: 보통 0,       어려움 0 → 4%,   매우 어려움 4 → 36%
## 태고 (2026-12-12): 어려움은 f² 로 올라 10스테이지 10%, 매우 어려움 10 → 20%. 매우 어려움 전설은 46 → 40% 로 줄여 합이 1 을 넘지 않게
const LOOT_LEGEND := [[0.0, 0.02], [0.02, 0.34], [0.34, 0.40]]
const LOOT_MYTHIC := [[0.0, 0.0], [0.0, 0.04], [0.04, 0.36]]
const LOOT_TAEGO := [[0.0, 0.0], [0.0, 0.10], [0.10, 0.20]]


## 칸(1~30)의 [전설, 신화, 태고] 확률
static func loot_odds(stage: int) -> Array:
	var rank := clampi((maxi(stage, 1) - 1) / 10, 0, 2)
	var f := float((maxi(stage, 1) - 1) % 10) / 9.0
	if stage > 30:
		f = 1.0
	var ft := f * f if rank == 1 else f
	return [lerpf(LOOT_LEGEND[rank][0], LOOT_LEGEND[rank][1], f), lerpf(LOOT_MYTHIC[rank][0], LOOT_MYTHIC[rank][1], f),
		lerpf(LOOT_TAEGO[rank][0], LOOT_TAEGO[rank][1], ft)]


static func boss_loot(stage: int, rng: RandomNumberGenerator, level := 1, cls := "") -> Dictionary:
	var r := rng.randf()
	var odds := loot_odds(stage)
	var legend: float = odds[0]
	var mythic: float = odds[1]
	var taego: float = odds[2]
	var tier := TAEGO if r < taego else (4 if r < taego + mythic else (3 if r < taego + mythic + legend else 2))
	var pool := BASES.filter(func(b: Dictionary) -> bool: return int(b.get("min_tier", 0)) <= tier)
	var b: Dictionary = pool[rng.randi() % pool.size()]
	return make_item(str(b.id), tier, rng, null, level, -1, cls, true)


static func roll_tier(stage: int, rng: RandomNumberGenerator, level := 1) -> int:
	var w := tier_weights(stage, level)
	var total := 0.0
	for v: float in w:
		total += v
	var r := rng.randf() * total
	for i in w.size():
		r -= float(w[i])
		if r < 0.0:
			return i
	return 0


# ---------------------------------------------------------------- 아이템 만들기

static func ilvl_mult(ilvl: int) -> float:
	return 1.0 + ILVL_STEP * float(clampi(ilvl, 1, ILVL_MAX) - 1)


## 추가 옵션 값 (굴림 0~100 -> 기준의 0.5~1.5배, × 아이템 레벨 배수). 스킬 레벨 옵션은 정수 +1~SKILL_MAX
static func affix_value(k: String, tier: int, roll: int, ilvl := 1) -> float:
	var t := clampi(tier, 0, TIER_MULT.size() - 1)
	if is_skill_key(k):
		return skill_value(k, t, roll)
	var v: float = float(AFFIX.get(k, 0.0)) * float(TIER_MULT[t]) * (AFFIX_LO + AFFIX_SPAN * clampf(roll / 100.0, 0.0, 1.0)) * ilvl_mult(ilvl)
	return snappedf(v, 0.0005 if k == "regen" else (0.001 if k in ABS_KEYS else 0.005))


static func is_skill_key(k: String) -> bool:
	return k == "lvl_all" or k.begins_with("lvl:")


## 스킬 레벨 옵션 값: 굴림이 높을수록 +n 이 크다 (등급 최대까지). 모든 스킬은 +1
static func skill_value(k: String, t: int, roll: int) -> float:
	if k == "lvl_all":
		return 1.0
	var mx: int = SKILL_MAX[clampi(t, 0, SKILL_MAX.size() - 1)]
	return float(1 + mini(clampi(roll, 0, 100) * mx / 101, mx - 1))


static var _wids: Dictionary = {}


## 무기 id -> 쓰는 직업들 (Upgrades.WEAPONS 를 직접 부르지 않는다)
static func weapon_classes() -> Dictionary:
	if _wids.is_empty():
		var up: Script = load("res://scripts/weapons/upgrades.gd")
		var ws: Variant = up.get_script_constant_map().get("WEAPONS") if up != null else null
		if ws is Dictionary:
			for id: String in ws:
				_wids[id] = Array(ws[id].get("classes", []))
	return _wids


## 스킬 옵션 하나 굴리기: 고르는 직업(cls)의 스킬이 7할, 나머지는 아무 스킬 (다른 직업 아이템도 나와야 모으는 재미)
static func _roll_skill(b: Dictionary, t: int, rng: RandomNumberGenerator, cls: String, lucky := false) -> Array:
	var ch := float(SKILL_CHANCE[t])
	if lucky:
		ch = 1.0 - (1.0 - ch) * (1.0 - ch) # 두 번 굴린 셈
	if rng.randf() >= ch:
		return []
	var roll := _roll100(rng, lucky)
	if t >= 3 and str(b.slot) in ["amulet", "weapon"] and rng.randf() < SKILL_ALL_CHANCE:
		return ["lvl_all", roll]
	var wc := weapon_classes()
	var ids: Array = wc.keys()
	if ids.is_empty():
		return []
	var mine: Array = ids.filter(func(id: String) -> bool: return cls in wc[id])
	var pick: Array = mine if not mine.is_empty() and rng.randf() < (0.9 if lucky else 0.7) else ids
	return ["lvl:" + str(pick[rng.randi() % pick.size()]), roll]


## 0~100 굴림. lucky(보스 전리품)는 두 번 굴려 높은 쪽 (평균 50 → 67)
static func _roll100(rng: RandomNumberGenerator, lucky := false) -> int:
	var r := rng.randi() % 101
	return maxi(r, rng.randi() % 101) if lucky else r


## lucky (2026-12-12 사용자: "보스전 보상 아이템은 옵션이 좋게 나올 확율이 높아야해"):
## 추가 옵션 수는 등급 최대, 굴림은 두 번 중 높은 쪽, 스킬 옵션은 두 번 기회에 내 직업 스킬 90%
static func _roll_extra(b: Dictionary, t: int, rng: RandomNumberGenerator, cls := "", lucky := false) -> Array:
	var keys: Array = AFFIX.keys().filter(func(k: String) -> bool: return not (b.mods as Dictionary).has(k))
	var out: Array = []
	var n: int = EXTRA_N[t] if lucky else EXTRA_MIN[t] + rng.randi() % (EXTRA_N[t] - EXTRA_MIN[t] + 1)
	var sk := _roll_skill(b, t, rng, cls, lucky)
	if not sk.is_empty():
		out.append(sk)
		n = maxi(n, 1)
	while out.size() < n and not keys.is_empty():
		var k: String = keys[rng.randi() % keys.size()]
		keys.erase(k)
		out.append([k, _roll100(rng, lucky)])
	return out


## 저장·네트워크로 온 추가 옵션 검사: 아는 키, 기반과 겹치지 않음, 중복 없음, 개수 상한, 굴림 0~100
static func _valid_extra(b: Dictionary, t: int, extra: Variant) -> Array:
	var out: Array = []
	if not extra is Array:
		return out
	var seen := {}
	for e: Variant in extra:
		if out.size() >= EXTRA_N[t]:
			break
		if not e is Array or (e as Array).size() < 2:
			continue
		var k := str(e[0])
		if is_skill_key(k):
			# 스킬 옵션: 하나까지, 아는 무기만, 모든 스킬은 전설 이상
			if seen.has("_skill") or (k == "lvl_all" and t < 3) or (k != "lvl_all" and not weapon_classes().has(k.get_slice(":", 1))):
				continue
			seen["_skill"] = true
		elif not AFFIX.has(k) or (b.mods as Dictionary).has(k) or seen.has(k):
			continue
		seen[k] = true
		out.append([k, clampi(int(e[1]), 0, 100)])
	return out


static func base_def(base_id: String) -> Dictionary:
	for b: Dictionary in BASES:
		if b.id == base_id:
			return b
	return {}


static func bases_of(slot: String) -> Array:
	return BASES.filter(func(b: Dictionary) -> bool: return b.slot == slot)


## 기반 + 등급 -> 아이템. 같은 rng 로 부르면 같은 id 가 나온다 (방장만 부른다).
## extra: null 이면 추가 옵션을 새로 굴리고, 배열이면 그것을 검사해 쓴다 (rebuild)
## ilvl: 아이템 레벨(캐릭터 레벨), q: 기반 효과 품질 0~100 (-1 이면 새로 굴림), cls: 스킬 옵션을 고를 직업
static func make_item(base_id: String, tier: int, rng: RandomNumberGenerator, extra: Variant = null, ilvl := 1, q := -1, cls := "", lucky := false) -> Dictionary:
	var b := base_def(base_id)
	if b.is_empty():
		return {}
	var t := clampi(maxi(tier, int(b.get("min_tier", 0))), 0, TIER_NAME.size() - 1)
	var il := clampi(ilvl, 1, ILVL_MAX)
	var qq := clampi(q, 0, 100) if q >= 0 else _roll100(rng, lucky)
	var mult: float = TIER_MULT[t] * ilvl_mult(il) * (0.8 + 0.4 * qq / 100.0)
	var mods := {}
	for k: String in b.mods:
		var v: float = float(b.mods[k])
		if k in INT_KEYS:
			mods[k] = int(v)
		elif v >= 0.0:
			mods[k] = snappedf(v * mult, 0.0005 if k == "regen" else (0.005 if k in ABS_KEYS else 0.01))
		else:
			mods[k] = snappedf(v * sqrt(mult), 0.005 if k in ABS_KEYS else 0.01)
	var ex: Array = _valid_extra(b, t, extra) if extra != null else _roll_extra(b, t, rng, cls, lucky)
	for e: Array in ex:
		mods[e[0]] = affix_value(e[0], t, int(e[1]), il)
	if t >= TAEGO:
		mods["armor"] = snappedf(float(mods.get("armor", 0.0)) + TAEGO_ARMOR, 0.001)
	var skill := ex.filter(func(e: Array) -> bool: return is_skill_key(str(e[0]))).size()
	var price := int(snappedf(float(TIER_PRICE[t]) * float(b.get("pm", 1.0)) * (1.0 + 0.08 * ex.size() + 0.25 * skill) * sqrt(ilvl_mult(il)), 5.0))
	return {
		"extra": ex,
		"ilvl": il,
		"q": qq,
		"id": "%s_%d_%d" % [b.id, t, rng.randi() % 1000000],
		"base": b.id,
		"slot": b.slot,
		"tier": t,
		"name": b.name,
		"desc": b.desc,
		"price": price,
		"mods": mods,
		"icon": ICON_DIR + String(b.id) + ".png",
	}


## 정비 화면 상품 n개. 종류 순서를 rng 로 섞고 앞의 n개는 종류마다 하나씩 보장하고 나머지는 아무 칸. 같은 기반은 한 번만.
## 순서는 rng 로 섞는다 (전역 난수를 쓰지 않으므로 같은 시드면 같은 결과)
## level: 사는 캐릭터 레벨 (등급 확률·아이템 레벨), cls: 스킬 옵션을 고를 직업
static func roll_offers(stage: int, rng: RandomNumberGenerator, n := 5, level := 1, cls := "") -> Array:
	var out: Array = []
	var used := {}
	# 종류가 상품 수보다 많으므로(7종) 순서를 섞어 매번 다른 종류가 보장되게 한다
	var kinds: Array = KINDS.duplicate()
	for i in range(kinds.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Variant = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = t
	for i in n:
		var slot: String = kinds[i] if i < kinds.size() else kinds[rng.randi() % kinds.size()]
		var tier := roll_tier(stage, rng, level)
		# 등급을 먼저 정하고, 그 등급에 나올 수 있는 기반만 고른다 (min_tier)
		var ok := func(b: Dictionary) -> bool: return not used.has(b.id) and int(b.get("min_tier", 0)) <= tier
		var pool := bases_of(slot).filter(ok)
		if pool.is_empty():
			pool = BASES.filter(ok)
		if pool.is_empty():
			pool = BASES.filter(func(b: Dictionary) -> bool: return not used.has(b.id))
		if pool.is_empty():
			break
		var b: Dictionary = pool[rng.randi() % pool.size()]
		used[b.id] = true
		out.append(make_item(b.id, tier, rng, null, level, -1, cls))
	# Fisher-Yates (rng 사용)
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp: Variant = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


## 저장·네트워크로 온 아이템을 기반+등급에서 다시 만든다 (효과·값은 늘 이 계산을 따른다: 숫자 흐트러짐·위조 막기).
## id 는 그대로 둔다. 잘못된 아이템이면 {}
static func rebuild(item: Variant) -> Dictionary:
	if not item is Dictionary:
		return {}
	var b := base_def(str(item.get("base", "")))
	if b.is_empty():
		return {}
	var it := make_item(b.id, int(item.get("tier", 0)), RandomNumberGenerator.new(), item.get("extra", []), int(item.get("ilvl", 1)), int(item.get("q", 50)))
	it.id = str(item.get("id", it.id))
	return it


## 칸 -> 아이템 묶음을 rebuild (칸이 맞지 않으면 뺀다). 예전 'trinket' 칸은 새 칸으로 옮긴다
static func rebuild_equip(eq: Variant) -> Dictionary:
	var out := {}
	if not eq is Dictionary:
		return out
	for slot: String in SLOTS + ["trinket"]:
		var it := rebuild((eq as Dictionary).get(slot))
		if it.is_empty():
			continue
		var to := slot if fits(it, slot) else target_slot(out, it)
		if to != "" and not out.has(to):
			out[to] = it
	return out


## 칸 -> 그 칸에 끼는 아이템 종류 (ring1·ring2 -> ring)
static func kind_of(slot: String) -> String:
	return "ring" if slot.begins_with("ring") else slot


## 아이템이 이 칸에 맞는가
static func fits(item: Variant, slot: String) -> bool:
	return item is Dictionary and slot in SLOTS and str(item.get("slot", "")) == kind_of(slot)


## 아이템 종류에 맞는 칸들 (반지는 둘)
static func slots_for(item: Variant) -> Array:
	if not item is Dictionary:
		return []
	return SLOTS.filter(func(s: String) -> bool: return fits(item, s))


## 이 아이템을 끼울 칸. prefer 가 맞으면 그 칸, 아니면 빈 칸, 다 차 있으면 등급이 낮은 쪽 (반지)
static func target_slot(equip: Dictionary, item: Variant, prefer := "") -> String:
	var cands := slots_for(item)
	if cands.is_empty():
		return ""
	if prefer in cands:
		return prefer
	# 이미 낀 같은 아이템이면 그 칸 그대로
	for s: String in cands:
		if equip.get(s) is Dictionary and str(equip[s].get("id", "")) == str(item.get("id", "?")):
			return s
	for s: String in cands:
		if not equip.get(s) is Dictionary:
			return s
	var best: String = cands[0]
	for s: String in cands:
		if tier_of(equip[s]) < tier_of(equip[best]):
			best = s
	return best


## 장비 묶음에 아이템을 끼운다 (같은 id 가 다른 칸에 있으면 그 칸은 비운다). 끼운 칸, 실패면 ""
static func wear(equip: Dictionary, item: Dictionary, prefer := "") -> String:
	var to := target_slot(equip, item, prefer)
	if to == "":
		return ""
	for s: String in SLOTS:
		if s != to and equip.get(s) is Dictionary and str(equip[s].get("id", "")) == str(item.get("id", "")):
			equip.erase(s)
	equip[to] = item
	return to


## 메뉴 상점(해골 금화) 값: 판 안 값의 1.5배. 가방에서 팔면 판 안 값의 30%
const COIN_BUY := 1.5
const COIN_SELL := 0.3
## 가방 칸 수 (장착한 것 포함)
## 2026-12-10 사용자: "가방크기가 너무 적다. 24 * 4 정도는 있어야" → 24칸씩 4쪽 (Inv 가 쪽 단추로 넘긴다)
const BAG_MAX := 96


static func coin_price(item: Variant) -> int:
	if not item is Dictionary:
		return 0
	return int(snappedf(float(item.get("price", 0)) * COIN_BUY, 5.0))


static func coin_sell(item: Variant) -> int:
	if not item is Dictionary:
		return 0
	return int(float(item.get("price", 0)) * COIN_SELL)


# ---------------------------------------------------------------- 효과 합치기

## 장착한 장비(칸 -> 아이템)의 효과 합
static func mods_of(equip: Dictionary) -> Dictionary:
	var m := {}
	for slot: String in SLOTS:
		var it: Variant = equip.get(slot)
		if it is Dictionary and not (it as Dictionary).is_empty():
			m = merge(m, it.get("mods", {}))
	return m


## 효과 두 개를 합친다 (Meta._add 와 같은 규칙): 숫자는 더하고, 문자열(cap 등)은 a 것을 쓴다 (a 에 없을 때만 b 것)
static func merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var m := a.duplicate()
	for k: Variant in b:
		var v: Variant = b[k]
		if v is String or v is StringName:
			if not m.has(k):
				m[k] = v
		elif v is int or v is float or v is bool:
			var cur: Variant = m.get(k, 0.0)
			if cur is String or cur is StringName:
				continue
			m[k] = float(cur) + float(v)
	return m


## 효과 -> "피해 +12%  치명타 +3%". 0인 효과는 뺀다
static func describe_mods(mods: Variant) -> String:
	if not mods is Dictionary:
		return ""
	var md: Dictionary = mods
	var parts: Array[String] = []
	for k: String in MOD_NAME:
		if md.has(k):
			var s := _describe_one(k, md[k])
			if s != "":
				parts.append(s)
	for k: Variant in md:
		var ks := str(k)
		if MOD_NAME.has(ks):
			continue
		var s := _describe_one(ks, md[k])
		if s != "":
			parts.append(s)
	return "  ".join(parts)


static func _describe_one(k: String, v: Variant) -> String:
	if v is String or v is StringName or not (v is int or v is float):
		return ""
	var f := float(v)
	if is_zero_approx(f):
		return ""
	if k in INT_KEYS:
		return "%s %+d" % [Loc.t(MOD_NAME[k]), int(round(f))]
	if k == "regen":
		return "%s +%s%%" % [Loc.t(MOD_NAME[k]), String.num(f * 100.0, 2)]
	var pct := int(round(f * 100.0))
	if pct == 0:
		return ""
	if k == "armor":
		# 방어는 '받는 피해 -5%' 로 보인다
		return "%s %+d%%" % [Loc.t(MOD_NAME[k]), -pct]
	if MOD_NAME.has(k):
		return "%s %+d%%" % [Loc.t(MOD_NAME[k]), pct]
	# 무기별 키 (dmg:<무기> 등)
	if k.contains(":"):
		var kind := k.get_slice(":", 0)
		var wid := k.get_slice(":", 1)
		if WEAPON_MOD_NAME.has(kind):
			var wn := _weapon_name(wid)
			if kind == "amt" or kind == "lvl":
				return "%s %s %+d" % [Loc.t(wn), Loc.t(WEAPON_MOD_NAME[kind]), int(round(f))]
			return "%s %s %+d%%" % [Loc.t(wn), Loc.t(WEAPON_MOD_NAME[kind]), pct]
	return ""


## 무기 이름 (Upgrades 를 직접 부르지 않는다: 장비 계산이 무기 스크립트에 묶이지 않게)
static func _weapon_name(wid: String) -> String:
	var up: Script = load("res://scripts/weapons/upgrades.gd")
	if up != null:
		var ws: Variant = up.get_script_constant_map().get("WEAPONS")
		if ws is Dictionary and (ws as Dictionary).has(wid):
			return str(ws[wid].get("name", wid))
	return wid


# ---------------------------------------------------------------- 화면용 도우미

static func tier_of(item: Variant) -> int:
	if not item is Dictionary:
		return 0
	return clampi(int(item.get("tier", 0)), 0, TIER_NAME.size() - 1)


static func tier_color(t: int) -> Color:
	return TIER_COLOR[clampi(t, 0, TIER_COLOR.size() - 1)]


static func tier_name(t: int) -> String:
	return Loc.t(TIER_NAME[clampi(t, 0, TIER_NAME.size() - 1)])


static func slot_name(slot: String) -> String:
	return Loc.t(SLOT_NAME.get(slot, slot))
