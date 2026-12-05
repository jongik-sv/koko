class_name EnemyDefs
extends RefCounted
## 적 기본 수치. 체력은 출현 시각에 따라 Game 이 배율을 곱한다.
## M2 에서 data/enemies/*.tres Resource 로 옮긴다.

const DIR := "res://assets/sprites/enemies/"

const DEFS := {
	"bat": {
		"name": "박쥐 떼", "tex": DIR + "bat_swarm.png", "scale": 0.42,
		"hp": 6.0, "speed": 64.0, "dmg": 8.0, "radius": 7.0, "xp": 1,
		"tint": Color(0.8, 0.4, 1.0), "weave": true,
	},
	"slime": {
		"name": "슬라임", "tex": DIR + "slime.png", "scale": 0.42,
		"hp": 16.0, "speed": 36.0, "dmg": 10.0, "radius": 8.0, "xp": 2,
		"tint": Color(0.4, 1.0, 0.5), "split": "slimelet",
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
	},
	"knight_elite": {
		"name": "암흑 기사 대장", "tex": DIR + "dark_knight.png", "scale": 1.0,
		"hp": 6000.0, "speed": 32.0, "dmg": 30.0, "radius": 16.0, "xp": 0,
		"tint": Color(1.0, 0.3, 0.8), "elite": true, "charge": true,
	},
}
