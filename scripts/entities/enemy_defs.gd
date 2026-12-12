class_name EnemyDefs
extends RefCounted
## 적 기본 수치. 체력은 출현 시각에 따라 Game 이 배율을 곱한다.
## M2 에서 data/enemies/*.tres Resource 로 옮긴다.
##
## 행동 키 (EnemyManager 가 읽는다):
##   weave   좌우로 흔들리며 다가온다 (박쥐)
##   split   죽으면 그 종류 2마리로 갈라진다
##   ghost   무리를 통과하고(밀어내기 없음), 주기적으로 반투명해져 받는 피해가 줄어든다
##   dive    걷다가 대상 위치에 예고 원을 띄운 뒤 그 자리로 내리꽂혀 범위 피해 (가고일)
##   charge  예고 뒤 직선 돌진 (암흑 기사 대장)
##   heavy   밀려나지 않는다 (미니 엘리트)
##   squad   [종류, 수] 나올 때 그 종류를 주변에 함께 데려온다 (분대)
##   chest   처치하면 보물 상자 + 보석 3개 (미니 엘리트)
##   boss    5분에 나오는 스테이지 보스. 쓰러뜨리면 스테이지 클리어. 행동은 "ai" (EnemyManager._make_boss_ai)
##   art     전용 그림 경로 (있으면 tex 대신 쓴다: 그림이 오기 전에는 다른 적 그림을 색만 바꿔 쓴다)
##   death_pool  죽을 때 독 웅덩이 (초당 피해)  charge_status  돌진에 닿으면 거는 상태이상
##   weak / resist / immune  속성(Elem) 약점 +25% 피해, 저항 -25%, 면역은 상태이상만 안 걸림
##   mod     스프라이트 기본 색 (임시 그림 구분, 광폭화 등)
##   ranged  {range, cd, shot_speed, shot_dmg, count, spread, look, status, mode, ground_r, ground_t}
##           거리를 두고 맴돌다가, 0.45초 조준(붉게 번쩍) 뒤 투사체를 쏜다. 너무 가까우면 물러선다
##           원거리 세 갈래 (2026-12-08, 사용자: "빠른 공격도 있고 느린 공격도 있고 바닥 공격도 있고"):
##             해골 궁수 = 빠른 화살 한 발, 그림자 술사 = 느린 구슬 세 발, 잿불 주술사 = 바닥 공격
##           mode "ground": 투사체 대신 대상 발밑에 예고 원(ground_r) -> ground_t 초 뒤 터진다

const DIR := "res://assets/sprites/enemies/"

## 강화 (무작위 버프). EnemyManager._roll_affixes 가 붙이고 효과도 EnemyManager 가 처리한다.
## 엘리트(보물 상자 미니 엘리트 + 암흑 기사 대장, 보스 제외)는 늘 1개, 3스테이지부터 2개.
## 1스테이지 엘리트에는 강철·재생·보호막이 붙지 않는다.
## 일반 적은 2% (스테이지마다 +1%p, 최대 6%) 확률로 1개, 동시에 8마리까지. 강화된 일반 적은 체력 ×1.6, 크기 ×1.15.
## 강화 하나당 경험치 ×2, 금화 1개 더 (엘리트는 보석 4개 + 금화 더).
##   name 이름, col 몸 색 (스프라이트 modulate 에 곱한다: 참가자에게도 그대로 보인다)
##   값 키는 일반 / 엘리트(_e) 순서. 엘리트는 오래 싸우므로 대체로 약하게.
const AFFIXES := {
	# 이동 속도 배율
	"swift": {"name": "신속", "col": Color(1.4, 1.3, 0.5), "spd": 1.45, "spd_e": 1.25},
	# 받는 피해 배율 (지속 피해는 그대로 들어간다), 밀려나지 않음
	"iron": {"name": "강철", "col": Color(0.7, 0.88, 1.35), "taken": 0.6, "taken_e": 0.72},
	# 초당 최대 체력 회복 비율 (화상·중독 중에는 절반)
	"regen": {"name": "재생", "col": Color(0.55, 1.5, 0.6), "heal": 0.04, "heal_e": 0.01},
	# 접촉 피해 배율. 체력이 rage_at 아래로 내려가면 속도 배율 rage_spd 로 날뛴다
	"rage": {"name": "분노", "col": Color(1.65, 0.5, 0.42), "dmg": 1.25, "rage_at": 0.5, "rage_spd": 1.5, "rage_spd_e": 1.3},
	# 앞의 몇 대(지속 피해 제외)를 막는다. 엘리트는 다 깨지면 refill 초 뒤 다시 찬다
	"shield": {"name": "보호막", "col": Color(1.25, 1.25, 1.55), "hits": 3, "hits_e": 4, "refill": 10.0},
	# 죽으면 예고 원 뒤에 터진다 (피할 수 있게). 피해 = 접촉 피해 × mult
	"volatile": {"name": "폭발", "col": Color(1.75, 0.85, 0.3), "r": 40.0, "r_e": 60.0, "delay": 1.0, "mult": 1.5},
	# 죽으면 작은 것 둘 (체력 hp 배, 크기 0.72배). 보물 상자 엘리트·분열/분대 종류에는 붙지 않는다
	"split": {"name": "분열", "col": Color(1.35, 0.68, 1.55), "hp": 0.45},
	# 가까운 플레이어를 냉각 (바닥에 얼음 원). 원거리 적에는 붙지 않는다
	"frost": {"name": "냉기", "col": Color(0.6, 1.15, 1.75), "r": 46.0, "r_e": 66.0},
}

const DEFS := {
	# 0~5분: 그림자 + 박쥐
	"shadow": {
		# 검정·보라·진홍 세 가지 색 중 하나로 나온다 (texs)
		"name": "그림자", "tex": DIR + "shadow.png", "scale": 0.4,
		"texs": [DIR + "shadow.png", DIR + "shadow_purple.png", DIR + "shadow_red.png"],
		"hp": 5.0, "speed": 52.0, "dmg": 6.0, "radius": 6.0, "xp": 2,
		"tint": Color(0.5, 0.25, 0.8),
	},
	"bat": {
		"name": "박쥐 떼", "tex": DIR + "bat_swarm.png", "scale": 0.42,
		"hp": 6.0, "speed": 64.0, "dmg": 8.0, "radius": 7.0, "xp": 1,
		"tint": Color(0.8, 0.4, 1.0), "weave": true,
	},
	# 5~10분: 슬라임 + 해골
	# 부푼 시체 (2026-12-08, 사용자: "적 중에 하나는 죽으면 폭발해서 아군에게 데미지를 주도록"):
	# 느리게 다가오고 약하다. 죽으면 0.8초 예고 원 뒤 터져 둘레 44 안의 플레이어에게 접촉 피해 ×2.5.
	# 멀리서 잡거나, 죽이고 바로 물러나야 한다
	# 굶주린 늑대 (2026-12-09, 사용자: "빠른 늑대형 몬스터도 있으면 좋겠어. 지금 몬스터가 거의 같은 속도"):
	# 대부분의 직업보다 빠르게 달려와(95) 가까워지면 0.45초 웅크렸다가 앞으로 덮친다(속도 ×2.6, 0.32초).
	# 덮치는 방향은 웅크릴 때 정해지므로 웅크리는 걸 보고 옆으로 비키면 피한다.
	# "늑대는 더 큰 몬스터로" (2026-12-09): 몸집 크게(84px 그림, 반지름 14), 단단하고 아프게, 대신 드물게
	"wolf": {
		"name": "굶주린 늑대", "tex": DIR + "shadow_red.png", "art": DIR + "wolf.png", "scale": 0.62,
		"walk": DIR + "wolf_walk_%d.png", "run": DIR + "wolf_run_%d.png", "frames": 4, "fps": 8.0, "tilt": true,
		"charge_status": "bleed", # 덮치기에 물리면 출혈: 4초 동안 초당 (접촉 피해의 35%), 이동 -15%
		"hp": 55.0, "speed": 95.0, "dmg": 15.0, "radius": 14.0, "xp": 10,
		"tint": Color(0.75, 0.7, 0.65),
		"pounce": {"range": 120.0, "wind": 0.45, "leap": 0.32, "mult": 2.6, "cd": 2.4},
	},
	"bloater": {
		"name": "부푼 시체", "tex": DIR + "slime.png", "art": DIR + "bloater.png", "scale": 0.62,
		"walk": DIR + "bloater_walk_%d.png", "frames": 4, "fps": 5.0,
		"hp": 40.0, "speed": 30.0, "dmg": 8.0, "radius": 15.0, "xp": 6,
		"tint": Color(0.75, 0.9, 0.35),
		"death_blast": {"r": 56.0, "delay": 0.8, "mult": 2.5},
	},
	"slime": {
		"name": "슬라임", "tex": DIR + "slime.png", "scale": 0.42,
		"hp": 16.0, "speed": 36.0, "dmg": 10.0, "radius": 8.0, "xp": 2,
		"tint": Color(0.4, 1.0, 0.5), "split": "slimelet", "death_pool": 2.5,
		"weak": ["cold"], "immune": ["poison"],
	},
	"slimelet": {
		"name": "작은 슬라임", "tex": DIR + "slime.png", "scale": 0.26,
		"hp": 5.0, "speed": 52.0, "dmg": 6.0, "radius": 5.0, "xp": 1,
		"tint": Color(0.4, 1.0, 0.5),
	},
	"skeleton": {
		"name": "해골 전사", "tex": DIR + "skeleton.png", "scale": 0.55,
		"hp": 30.0, "speed": 44.0, "dmg": 14.0, "radius": 9.0, "xp": 3,
		"tint": Color(1.0, 0.9, 0.7), "undead": true,
		"weak": ["holy"], "immune": ["poison"],
	},
	# 원거리: 해골 궁수 (1스테이지 1분부터), 그림자 술사 (2스테이지부터)
	"skel_archer": {
		"name": "해골 궁수", "tex": DIR + "skeleton.png", "scale": 0.5,
		"hp": 16.0, "speed": 40.0, "dmg": 8.0, "radius": 8.0, "xp": 3,
		"tint": Color(0.9, 1.0, 0.7), "mod": Color(0.85, 1.05, 0.8), "undead": true,
		"weak": ["holy"], "immune": ["poison"],
		"ranged": {"range": 175.0, "cd": 3.2, "shot_speed": 230.0, "shot_dmg": 7.0, "count": 1, "spread": 0.0, "look": "arrow"},
	},
	"shade_caster": {
		"name": "그림자 술사", "tex": DIR + "shadow_purple.png", "scale": 0.55,
		"hp": 26.0, "speed": 36.0, "dmg": 8.0, "radius": 9.0, "xp": 4,
		"tint": Color(0.8, 0.4, 1.0), "mod": Color(1.2, 0.9, 1.3),
		"ranged": {"range": 190.0, "cd": 3.6, "shot_speed": 130.0, "shot_dmg": 6.0, "count": 3, "spread": 0.35, "look": "dark", "status": "vuln"}, # 2026-12-12 사용자: "적의 3개 나오는 투사체도 빠르게" 55 -> 130
	},
	"ember_shaman": {
		"name": "잿불 주술사", "tex": DIR + "shadow_red.png", "art": DIR + "ember_shaman.png", "scale": 0.7,
		"walk": DIR + "ember_shaman_walk_%d.png", "frames": 4, "fps": 6.0,
		"hp": 30.0, "speed": 34.0, "dmg": 8.0, "radius": 12.0, "xp": 5,
		"resist": ["fire"], # 잿불: 불에 강하다 (불붙어 빨갛게 덮여 보이지 않게)
		"tint": Color(1.0, 0.45, 0.2),
		"weak": ["cold"],
		"ranged": {"range": 200.0, "cd": 6.5, "shot_dmg": 8.0, "mode": "ground", "ground_r": 30.0, "ground_t": 1.5,
			"status": "burn"}, # 맞으면 화상: 3초 동안 초당 (피해의 30%)
	},
	# 10~15분: 유령 + 가고일
	"ghost": {
		"name": "유령", "tex": DIR + "ghost.png", "scale": 0.5,
		"hp": 20.0, "speed": 28.0, "dmg": 12.0, "radius": 9.0, "xp": 3,
		"tint": Color(0.7, 0.9, 1.2), "undead": true, "ghost": true,
		"weak": ["holy"], "resist": ["phys"],
	},
	"gargoyle": {
		"name": "가고일", "tex": DIR + "gargoyle.png", "scale": 0.55,
		"hp": 34.0, "speed": 40.0, "dmg": 12.0, "radius": 10.0, "xp": 4,
		"tint": Color(0.7, 0.7, 0.8), "dive": true, "dive_dmg": 14.0, "dive_r": 24.0,
		"weak": ["light"], "immune": ["poison"],
	},
	# 15~20분: 암흑 기사 분대
	"dark_knight": {
		"name": "암흑 기사", "tex": DIR + "dark_knight.png", "scale": 0.62,
		"hp": 42.0, "speed": 36.0, "dmg": 15.0, "radius": 11.0, "xp": 4,
		"tint": Color(0.8, 0.3, 0.9),
	},
	"knight_squad": {
		# 분대장. 나올 때 암흑 기사 3명을 데리고 온다.
		"name": "암흑 기사 분대장", "tex": DIR + "dark_knight.png", "scale": 0.7,
		"hp": 55.0, "speed": 36.0, "dmg": 16.0, "radius": 12.0, "xp": 5,
		"tint": Color(0.8, 0.3, 0.9), "mod": Color(1.1, 0.85, 1.2), "squad": ["dark_knight", 3],
	},
	# 미니 엘리트: 처치하면 보물 상자
	"skeleton_brute": {
		"name": "거대 해골", "tex": DIR + "skeleton.png", "scale": 0.95,
		"hp": 260.0, "speed": 38.0, "dmg": 22.0, "radius": 14.0, "xp": 0,
		"tint": Color(1.0, 0.85, 0.5), "mod": Color(1.25, 1.1, 0.8),
		"undead": true, "heavy": true, "chest": true,
		"weak": ["holy"], "immune": ["poison"],
	},
	"gargoyle_alpha": {
		"name": "가고일 우두머리", "tex": DIR + "gargoyle.png", "scale": 0.9,
		"hp": 220.0, "speed": 42.0, "dmg": 20.0, "radius": 14.0, "xp": 0,
		"tint": Color(1.0, 0.6, 0.4), "mod": Color(1.3, 0.9, 0.8),
		"heavy": true, "chest": true, "dive": true, "dive_dmg": 22.0, "dive_r": 34.0,
		"weak": ["light"], "immune": ["poison"],
	},
	# 10:00 엘리트
	"knight_elite": {
		"name": "암흑 기사 대장", "tex": DIR + "dark_knight.png", "scale": 1.0,
		"hp": 6000.0, "speed": 32.0, "dmg": 30.0, "radius": 16.0, "xp": 0,
		"tint": Color(1.0, 0.3, 0.8), "elite": true, "charge": true, "charge_status": "vuln",
		"resist": ["dark"],
	},
	# 스테이지 보스 (Game.BOSS_ORDER 순서로 돌아가며). 체력은 Game.boss_hp_scale 로 스테이지마다 곱한다
	"boss_frost_witch": {
		"name": "서리 마녀 셀린", "tex": DIR + "ghost.png", "art": DIR + "boss_frost_witch.png", "scale": 1.1,
		"hp": 46000.0, "speed": 40.0, "dmg": 8.0, "radius": 18.0, "xp": 0,
		"tint": Color(0.5, 0.85, 1.0), "elite": true, "boss": true, "heavy": true,
		"ai": "frost_witch", "slow_mult": 0.8, "weak": ["fire"], "resist": ["cold"],
	},
	"boss_web_queen": {
		"name": "심연 직조자 아라크네아", "tex": DIR + "shadow_purple.png", "art": DIR + "boss_web_queen.png", "scale": 1.15,
		"hp": 50000.0, "speed": 52.0, "dmg": 10.0, "radius": 20.0, "xp": 0,
		"tint": Color(0.7, 0.3, 1.0), "elite": true, "boss": true, "heavy": true,
		"ai": "web_queen", "slow_mult": 0.8, "weak": ["fire", "light"], "immune": ["poison"],
	},
	"boss_cinder_colossus": {
		"name": "잿불 거상 이그니스", "tex": DIR + "boss_treant.png", "art": DIR + "boss_cinder_colossus.png", "scale": 1.3,
		"hp": 52000.0, "speed": 34.0, "dmg": 10.0, "radius": 26.0, "xp": 0,
		"tint": Color(1.0, 0.5, 0.2), "elite": true, "boss": true, "heavy": true,
		"ai": "cinder_colossus", "slow_mult": 0.7, "weak": ["cold"], "resist": ["fire"], "immune": ["burn"],
	},
	"boss_bone_monarch": {
		"name": "뼈의 군주 모르그", "tex": DIR + "skeleton.png", "art": DIR + "boss_bone_monarch.png", "scale": 1.15,
		"hp": 52000.0, "speed": 42.0, "dmg": 9.0, "radius": 20.0, "xp": 0,
		"tint": Color(1.0, 0.9, 0.6), "elite": true, "boss": true, "heavy": true,
		"ai": "bone_monarch", "slow_mult": 0.8, "undead": true, "weak": ["holy"], "immune": ["poison"],
	},
	# 20:00 최종 보스. 체력은 자동 플레이 측정 DPS 로 맞춘다 (BossTreant 참고).
	"boss_treant": {
		"name": "타락한 고목 골렘", "tex": DIR + "boss_treant.png", "scale": 1.25,
		"hp": 52000.0, "speed": 46.0, "dmg": 8.0, "radius": 24.0, "xp": 0,
		"tint": Color(0.6, 1.0, 0.4), "elite": true, "boss": true, "heavy": true,
		"slow_mult": 0.8, # 둔화가 절반만 듣는다 (일반 0.55)
		"weak": ["fire"], # 받는 화염 피해 +25% (마른 나무)
	},
}
