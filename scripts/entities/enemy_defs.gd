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
##   boss    처치하면 승리. 행동은 BossTreant 가 맡는다
##   death_pool  죽을 때 독 웅덩이 (초당 피해)  charge_status  돌진에 닿으면 거는 상태이상
##   weak / resist / immune  속성(Elem) 약점 +25% 피해, 저항 -25%, 면역은 상태이상만 안 걸림
##   mod     스프라이트 기본 색 (임시 그림 구분, 광폭화 등)

const DIR := "res://assets/sprites/enemies/"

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
	# 20:00 최종 보스. 체력은 자동 플레이 측정 DPS 로 맞춘다 (BossTreant 참고).
	"boss_treant": {
		"name": "타락한 고목 골렘", "tex": DIR + "boss_treant.png", "scale": 1.25,
		"hp": 52000.0, "speed": 46.0, "dmg": 8.0, "radius": 24.0, "xp": 0,
		"tint": Color(0.6, 1.0, 0.4), "elite": true, "boss": true, "heavy": true,
		"slow_mult": 0.8, # 둔화가 절반만 듣는다 (일반 0.55)
		"weak": ["fire"], # 받는 화염 피해 +25% (마른 나무)
	},
}
