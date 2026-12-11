class_name ClassDefs
extends RefCounted
## 직업 6종 정의 (기획서 "직업 5종" 섹션과 같은 내용).
## skills: 레벨업 카드에 나오는 고유 스킬 4개. 첫 번째가 시작 스킬.

const ORDER := ["knight", "mage", "hunter", "bell", "priest", "necro"]

const DEFS := {
	"knight": {
		"name": "보루 기사", "role": "방어계", "color": Color(0.56, 0.7, 1.0),
		"dir": "res://assets/sprites/knight/", "prefix": "knight",
		# power 0.8 (2026-12-10, 사용자: "기사가 너무 쎄다고 방어도 좋은데 피해도 너무 많아"): 모든 피해 ×0.8
		"hp": 150.0, "speed": 68.0, "armor": 0.2, "crit": 0.03, "power": 0.8,
		"skills": ["chain_anchor", "taunt_shout", "thorn_mail", "shield_rush"],
		"ult": "iron_citadel", "ult_name": "철의 성채",
		"passive": "불굴: 받는 피해 20% 감소, 체력 30% 이하에서 방어 2배",
		"desc": "적을 끌어모으고 버텨서 동료를 지킵니다.",
		"stats": [95, 90, 40, 35, 55],
	},
	"mage": {
		"name": "룬 마법사", "role": "마법계", "color": Color(0.25, 0.89, 1.0),
		"dir": "res://assets/sprites/player/", "prefix": "mage",
		"hp": 90.0, "speed": 80.0, "armor": 0.0, "crit": 0.05,
		"skills": ["arcane_bolt", "fireball", "chain_lightning", "frost_lance"],
		"ult": "rune_surge", "ult_name": "룬 폭주",
		"passive": "원소 공명: 스킬을 연달아 맞히면 피해 증가",
		"desc": "넓은 범위의 적 무리를 한 번에 지웁니다.",
		"stats": [40, 30, 90, 60, 25],
	},
	"hunter": {
		"name": "그림자 사냥꾼", "role": "딜러계", "color": Color(1.0, 0.31, 0.72),
		"dir": "res://assets/sprites/hunter/", "prefix": "hunter",
		"hp": 80.0, "speed": 92.0, "armor": 0.0, "crit": 0.15,
		# 2026-12-10 측정: 보스전 3분에 보스 체력을 41% 밖에 못 깎음 (마법사 66%, 강령술사 85%). "강한 적 하나를 가장 빨리" 인데 꼴찌라 보스·엘리트 피해 +40%
		"boss": 0.4,
		"skills": ["spin_scythe", "return_blade", "shadow_clones", "death_mark"],
		"ult": "execution_dance", "ult_name": "처형의 춤",
		"passive": "사냥꾼의 눈: 치명타 +15%, 체력 20% 이하 적에게 피해 2배, 보스·엘리트 피해 +40%",
		"desc": "강한 적 하나를 가장 빨리 쓰러뜨립니다.",
		"stats": [45, 35, 95, 90, 15],
	},
	"bell": {
		"name": "종지기", "role": "버퍼계", "color": Color(1.0, 0.79, 0.29),
		"dir": "res://assets/sprites/bell/", "prefix": "bell",
		"hp": 100.0, "speed": 76.0, "armor": 0.03, "crit": 0.05, "power": 0.9,
		"skills": ["battle_bell", "swift_hymn", "curse_bell", "echo_bell"],
		"ult": "doom_toll", "ult_name": "종말의 종소리",
		"passive": "울림: 오라 안의 아군 1명당 공격력 +10%",
		"desc": "전투의 종이 저절로 울려 곁의 동료를 빠르게 합니다. 궁극기로 종을 여섯 번 울려 주변 적을 쓸어 냅니다.",
		"stats": [55, 45, 50, 55, 95],
	},
	"priest": {
		"name": "등불 사제", "role": "힐러계", "color": Color(0.49, 1.0, 0.77),
		"dir": "res://assets/sprites/priest/", "prefix": "priest",
		"hp": 92.0, "speed": 76.0, "armor": 0.03, "crit": 0.05, "power": 0.9,
		"skills": ["heal_pulse", "life_chain", "light_barrier", "purify"],
		"ult": "radiant_fall", "ult_name": "광휘 강림",
		"passive": "성스러운 빛: 언데드에게 피해 +50%",
		"desc": "치유의 고동이 저절로 나와 동료를 치유합니다. 궁극기로 빛기둥을 내리꽂습니다.",
		"stats": [50, 40, 55, 50, 95],
	},
	"necro": {
		"name": "강령술사", "role": "소환계", "color": Color(0.62, 1.0, 0.35),
		"dir": "res://assets/sprites/necro/", "prefix": "necro",
		"hp": 95.0, "speed": 78.0, "armor": 0.06, "crit": 0.05,
		"skills": ["raise_dead", "bone_spear", "corpse_blast", "death_shroud"],
		"ult": "legion", "ult_name": "망자의 군단",
		"passive": "망자의 군주: 하수인 최대 수 +2, 근처에서 적이 죽으면 가끔 해골이 일어남",
		"desc": "쓰러진 적을 일으켜 해골 군단으로 싸웁니다.",
		"stats": [45, 30, 75, 55, 60],
	},
}

const STAT_LABELS := ["체력", "방어", "공격", "속도", "지원"]
