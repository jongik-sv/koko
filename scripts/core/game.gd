class_name Game
extends Node2D
## 한 판(런)을 관리한다: 출현 감독, 경험치와 레벨업, 드롭, 엘리트, 승패.
## 판 = 5분짜리 스테이지 10개 (MAX_STAGE). 1·2·3·4분에 엘리트, 5분에 보스.
## 보스를 쓰러뜨리면 스테이지 클리어 → 정비(장비 상점·스킬트리) → 다음 스테이지. 10스테이지 보스를 잡으면 완주(승리).
## 시작 스테이지는 깬 스테이지와 그다음 하나 중에서 고른다 (start_stage). 2스테이지 이상에서 시작하면
## 그 스테이지 시작 무렵의 레벨(레벨업 카드로 직접 고름)과 건너뛴 스테이지의 클리어 금화를 받고, 정비부터 시작한다.
## 맵은 화면 2×2 크기의 닫힌 경기장(ARENA), 동시에 살아 있는 적은 ALIVE_CAP 마리까지.
## 판정은 authority 에서만 돈다 (1인 플레이는 항상 authority). 플레이어는 "players" 그룹.
##
## 테스트용 실행 인자 (godot ... -- <인자>):
##   --autoplay        자동 조작, 레벨업 카드 자동 선택
##   --start=초        그 시각부터 시작 (300초 = 1스테이지. 예: --start=900 이면 4스테이지부터)
##   --stage=N         N스테이지부터 시작 (잠금 무시, 시험용). 이때 --quit-at 은 시작 시각부터 센다
##   --quit-at=초      그 시각에 요약을 출력하고 종료
##   --god             플레이어가 죽지 않음
##   --manual-cards    자동 조작이어도 레벨업 카드는 직접 고름 (화면 확인용)
##   --class=이름      직업 선택 화면을 건너뜀 (knight, mage, hunter, bell, priest)
##   --diff=0|1|2|3    난이도 (쉬움, 보통, 어려움, 매우 어려움). 기본 보통. 시험용이라 별 잠금을 무시한다
##   --seed=수        판 시드 고정 (밸런스 측정 재현용)
##   --fast=배율      판 시간 압축 배율. 기본 1 (스테이지 5분)
##   --give=a,b        시작할 때 무기 a, b 를 준다 (시험용)
##   --smoke           모든 직업의 모든 스킬·궁극기·적을 한 번씩 돌려 보고 종료 (오류 점검)
##   --potion-test=초  스테이지 시작부터 그 시각에 체력 50%·물약 1개로 맞추고 물약을 마셔 본다 (협동이면 각자)

enum State { SELECT, RUNNING, SHOP, OVER }

const GD_COLOR := Color(1.0, 0.79, 0.29)
const CY_COLOR := Color(0.25, 0.89, 1.0)
const MENU_COLOR := Color(0.75, 0.72, 0.85)

## 다시 시작해도 마지막으로 고른 직업을 기억한다.
static var last_class := "mage"
## 난이도: 고르면 다시 시작해도 유지된다
static var difficulty := 1
## 시작 스테이지 (혼자: 직업을 고른 뒤 스테이지 지도에서, 협동: 방장이 로비에서). 다시 하기도 같은 스테이지에서
static var start_stage := 1
## 혼자 하기의 AI 파티원 수 (0~3). 실제 사람 없이 나를 따라다니며 싸운다
static var ai_party := 0
const AI_BASE := 100 # AI 파티원의 peer id 시작 (사람 peer id 와 겹치지 않게)
## AI 파티원 공격력 배율 (2026-12-08, 사용자: "AI 3명 데리고 보통을 하면 너무 쉬워지네").
## 측정: AI 는 자동 플레이라 거의 맞지 않아(5스테이지 20분까지 받은 피해 0) 사람 4인보다 훨씬 강했다.
## 2차 (같은 날, 사용자: "보루 기사로 가만히 있어도 체력이 안 떨어져"). 10스테이지 제자리 측정:
## 혼자는 49초에 쓰러지는데 AI 3명이면 AI 사제 치유·부활로 3분을 버텼다. 공격력 0.6 → 0.45, AI 가 주는 치유 ×0.5.
const AI_POWER := 0.45
## 3차 (2026-12-08, 사용자: "강령술사(나)·사제·기사·종지기, 5스테이지 보통, 가만히 있어도 안 죽네"). 60초 제자리 측정에서
## 내 회복의 대부분(143 / 173)이 AI 사제의 치유의 고동 → ×0.5 → ×0.3.
const AI_HEAL := 0.3
## AI 파티원 직업 고르는 순서 (내 직업은 빼고 앞에서부터): 회복·방어가 있으면 같이 하기 편하다
const AI_ORDER := ["priest", "knight", "bell", "necro", "mage", "hunter"]
## 판은 10스테이지까지. 10스테이지 보스를 쓰러뜨리면 완주
const MAX_STAGE := 10
## 중간 시작 보정: N스테이지 시작 때 레벨 [1스테이지, 2, 3, ...]. 자동 플레이(무적, 시드 3, 마법사·기사·사제) 측정에서
## 앞 스테이지 끝 레벨 2스테이지 11~12, 3: 18, 4: 21~22, 5: 25~26, 6: 30 (2026-12-06). 보스전 시간만큼 조금 낮게 잡는다.
## 7 이후는 곡선이 느려지는 대로 스테이지마다 +3 이었는데, 그러면 7스테이지 시작이 이미 빌드가 다 찬 상태(카드 31 + 상자 42 = 강화 73)라
## 뒤 스테이지가 1스테이지보다 쉬웠다 (2026-12-07). 6스테이지부터 덜 주어 7스테이지 시작은 강화 65개쯤, 10스테이지에서야 다 찬다.
const CATCHUP_LEVEL := [1, 11, 17, 21, 25, 28, 30, 32, 34, 36]
## 같은 측정에서 레벨업 말고 보물 상자(엘리트·보스)로 얻은 강화 수: 1~4스테이지는 스테이지마다 7~10개,
## 5스테이지 끝 무렵 무기·패시브가 거의 다 차서(강화 합 75 안팎) 그 뒤로는 조금씩만 는다. 상자처럼 무작위로(각성 먼저) 준다
const CATCHUP_CHEST := [0, 7, 14, 22, 32, 36, 38, 40, 42, 44]
## 상자 몫으로 각성할 수 있는 무기 수 [1스테이지, ...]: 예전엔 상자마다 각성 먼저라 10스테이지 시작에 2~3개가 각성돼 있었다
const CATCHUP_AWAKEN := [0, 0, 0, 0, 0, 0, 1, 1, 2, 2]
## 사다리 칸 11~30(어려움·매우 어려움) 시작 레벨: 시험 실행(봇)과 AI 파티원이 쓴다 (실제 플레이는 키운 캐릭터 그대로).
## 무적 봇(마법사)이 한 캐릭터로 보통 1~10 → 어려움 1~10 → 매우 어려움 1~10 을 이어 깬 레벨 (2026-12-10 새 경험치 곡선):
## 보통 10 끝 64, 어려움 끝 68·72·75·78·81·83·86·89·91·94, 매우 어려움 끝 97·99·102·104·106·108·110·112·114·115.
## 각 칸 시작 레벨 = 앞 칸 끝 레벨
const LADDER_LEVEL := [64, 68, 72, 75, 78, 81, 83, 86, 89, 91, 94, 97, 99, 102, 104, 106, 108, 110, 112, 114]
## 스테이지 길이 (2026-12-12 사용자: "게임 시간을 3분으로 조정하자. 5분은 지루하다" -> 300 → 180초).
## 판은 예전 5분 판을 그대로 줄인 것: 난이도·적 구성·엘리트 시각은 '예전 초'(PACE 배) 로 흐르고,
## 처치 수가 줄어드는 몫만큼 보석·드롭·숙련 보상을 PACE 배로 준다. 시험: --stagelen=300 (예전 판)
static var STAGE_LEN := 180.0
static var PACE := 300.0 / 180.0
## 경기장: 화면(640×360) 2×2. 가장자리는 벽
const ARENA := Rect2(-640.0, -360.0, 1280.0, 720.0)
## 스테이지 안 엘리트: [예전 초, 종류] (실제 시각은 / PACE). 스테이지 끝(STAGE_LEN)이 되면 매 스테이지 보스가 나오고, 쓰러뜨려야 스테이지가 끝난다
const ELITES := [[60.0, "skeleton_brute"], [120.0, "gargoyle_alpha"], [180.0, "skeleton_brute"], [240.0, "knight_elite"]]
## 스테이지 보스 순서 (6스테이지부터 다시 처음부터, 체력은 계속 오른다)
const BOSS_ORDER := ["boss_treant", "boss_frost_witch", "boss_web_queen", "boss_cinder_colossus", "boss_bone_monarch"]
## 보스전 동안 일반 적 상한 비율 (보스에 집중하게)
const BOSS_FIGHT_CAP := 0.35
## xp: 판이 끝날 때(스테이지 클리어 몫 포함) 받는 직업 숙련 배율 (2026-12-08, 사용자: "각 난이도 마다 경험치 배분이 달라야")
## gem: 판 안 레벨업 경험치(보석) 배율. "차이를 더 줘야 도전의식" → 숙련 0.5/1/2/3, 보석 0.75/1/1.35/1.7
const DIFFS := [
	{"name": "쉬움", "dmg": 0.7, "hp": 0.85, "rate": 0.85, "xp": 0.5, "gem": 0.75, "color": Color(0.49, 1.0, 0.77)},
	{"name": "보통", "dmg": 1.2, "hp": 1.1, "rate": 1.0, "xp": 1.0, "gem": 1.0, "color": Color(1.0, 0.79, 0.29)}, # 2026-12-08 사용자 확정: 공격력 1.2, 피통 1.1
	# 2026-12-10 사다리: 어려움·매우 어려움의 세기는 칸(rung·vtime)이 정하므로 공격력·체력·출현은 보통과 같게 둔다
	# (예전 사용자 확정 값: 어려움 공격력 1.6·체력 1.8·출현 1.25, 매우 어려움 2·2·1.3). 보상 배율(숙련·보석)은 그대로
	{"name": "어려움", "dmg": 1.2, "hp": 1.1, "rate": 1.0, "xp": 2.0, "gem": 1.35, "color": Color(1.0, 0.35, 0.5)},
	{"name": "매우 어려움", "dmg": 1.2, "hp": 1.1, "rate": 1.0, "xp": 3.0, "gem": 1.7, "color": Color(0.85, 0.3, 1.0)},
]

const SPAWN_RX := 360.0
## 동시에 살아 있는 적의 상한 (사용자 결정 2026-12-06: 100마리, 적게 강하게).
## 측정(맥 M5, 계산만): 450마리 5.5ms, 820마리 9.5ms, 955마리 12ms/프레임. 4인 방장은 1000마리 근처에서 60fps 를 못 지켰다.
## 예전 공식이 원하던 수(want)를 넘는 몫(_overflow)만큼 출현을 줄이고, 체력은 _overflow^OVERFLOW_HP 만큼 올린다.
## 그만큼 처치 수가 줄므로 보석 경험치와 금화 확률은 _overflow 만큼 올린다.
const ALIVE_CAP := 100.0
const OVERFLOW_HP := 0.5
## 경험치 배율 (사용자: 레벨업이 너무 빠르다, 2026-12-06). 속도는 주로 Player.xp_for 곡선으로 맞춘다
const XP_RATE := 1.0
const SPAWN_RY := 220.0

var stage_id := "ruins"
var stage_no := 1 # 지금 스테이지 (1 ~ MAX_STAGE)
var _run_t0 := 0.0 # 판을 시작한 판 시각 (중간 시작이면 0 이 아니다). 기록의 생존 시간은 여기서부터 잰다
var _stage_arg := 0 # 시험: --stage=N
## 중간 시작 준비: 적이 나오기 전에 쌓인 레벨업 카드를 모두 고르고(상자 보정까지 받고) 정비를 연다.
## 판이 도는 중에 카드를 고르면 협동에서는 고르는 동안 무적이라 안 된다
var _pre_start := false
var stage_start := 0.0 # 이 스테이지가 시작된 판 시각
var _stage_ending := false # 5분이 지나 적을 치우고, 남은 레벨업을 마저 고르는 중
var _stage_kills0 := 0
## 스테이지 결과 화면용 기록
var _stage_t0 := 0.0
var _boss_t0 := -1.0
var _boss_name := ""
var _clear_t := 0.0
var _stage_base := {} # 사람(peer) -> {gold, level, dmg, downs} 스테이지 시작 때 값
var _stage_grant := [0, 0, 0] # 이 컴퓨터가 이번 스테이지에 받은 [해골 금화, 숙련, 받기 전 직업 레벨]
var _stage_best_new := false
var _result_shown := 0
var _clear_hold_ms := 0 # 클리어 축하 띠가 끝날 때까지 정비를 열지 않는다 (실제 시계) # 결과 화면을 이미 보여 준 스테이지
var result_ui: CanvasLayer # 스테이지 결과 (scripts/ui/stage_result.gd)
var arena: Arena
var shop_ui: ShopUi
var tree_ui: MetaUi
var _shop := {} # 방장: peer -> {offers, rerolls, ready, msg}
var _shop_state := {} # 참가자: 방장이 보낸 내 정비 상태
var stage: Dictionary
var state := State.SELECT
var time := 0.0
var kills := 0
var players: Array[Player] = []
var local_player: Player
var enemies: EnemyManager
var projectiles: ProjectileManager
var pickups: PickupManager
var fx: Fx
var hud: Hud
var camera: Camera2D

var _floor: Sprite2D
var _world: Node2D
var props: Props
## 시험용 화면 저장 (--shot-at=초,초 --shot-dir=폴더). 궁극기 띠도 shot_dir 이 있으면 찍는다
var shot_dir := ""
var _shot_at: Array[float] = []
var shrines: Shrines # 맵 사당 (scripts/entities/shrines.gd)
var minions: MinionManager
var _spawn_acc := 0.0
var _next_ring := 0.0
var _event_i := 0 # ELITES 에서 다음에 나올 순번 (스테이지마다 0부터)
var boss_spawned := false
var _autoplay := false
var _manual_cards := false
var _manual_shop := false
var _boss_arg := "" # 시험: --boss=boss_frost_witch # 시험: 자동 조작이어도 정비는 직접 (화면·키 입력 시험용)
var _god := false
var _overflow := 1.0  # 상한을 넘은 적 수 배율 (그만큼 체력을 올리고 출현을 줄인다)
var _crowd_arg := -1.0  # 시험용: --crowd=배율 (적 수 배율을 강제로, 성능 측정용)
var _quit_at := -1.0
var _report_t := 0.0
var skill_ui: SkillTreeUi
var _tree_from_shop := false
var _tree_paused := false
var _auto_req_t := 0.0
var _class_arg := ""
var _smoke := false
## 시험용: --give=무기,무기 로 시작할 때 무기를 준다 (빠른 시작 레벨업 전에)
var _give: PackedStringArray = []
var _preset_arg: PackedStringArray = [] # 시험: --preset=무기,무기 (시작 스킬 지정을 저장 없이)
var _seed_arg := -1
## 테스트용 시간 압축: 판 시계(출현, 이벤트, 보스)가 이 배율로 빨리 가고 경험치도 같은 배율로 준다.
## 사람이 할 때 판 속도. 5분 스테이지로 바꾸며 1.0 (2026-12-06)
const TEST_FAST := 1.0
var fast := -1.0
var _smoke_i := -1
var _smoke_f := 0
var class_ui: ClassSelectUi
# 온라인 협동
var sync: NetSync = null # 방장: 보내는 쪽, 참가자: 받아서 그리는 쪽. 혼자 할 때는 null
var ready_peers := {} # 방장: 게임 씬 준비를 마친 peer
var boss_hud: Array = [] # 참가자: 방장이 보낸 보스 체력 [이름, 비율]
var _online := false
## 휴대폰 터치 조작 (터치 화면이면 자동, 맥에서 시험할 때는 --touch)
var touch_mode := false
var touch_move := Vector2.ZERO
var _end_at := -1.0 # 테스트: 이 시각에 판을 끝내고 (온라인 방장이면) 2초 뒤 다시 시작
static var _test_restarts := 0
static var _quick_restart := false # 혼자 다시 하기: 직업·스테이지 고르기를 건너뛴다
var _down_at := -1.0 # 테스트: 이 시각에 방장 캐릭터를 쓰러뜨린다
var _loot_at := -1.0 # 테스트: 이 시각에 보스 전리품 하나 (--loot-at=초)
var _shop_at := -1.0 # 테스트: 방장이 이 시각에 정비 화면을 연다. 남은 --shot-at 하나를 정비 화면에서 찍는다 (참가자도)
var _ult_at := -1.0 # 테스트: 이 시각에 내 궁극기 게이지를 가득 채운다 (--ult-at=초)
var _pause_at := -1.0 # 테스트: 이 시각에 일시정지 (--pause-at=초), 다음 --shot-at 을 찍는다
var _skills_at := -1.0 # 테스트: 이 시각에 내 스킬 화면을 연다 (--skills-at=초)
var _tree_at := -1.0 # 테스트: 이 시각에 스킬 트리를 연다 (--tree-at=초), 다음 --shot-at 을 찍는다
var _buff_at := -1.0 # 테스트: 이 시각에 사당 버프 셋을 건다 (--buff-at=초)
var _spawn_test: Array = [] # 테스트: --spawn=초:종류:수 (예 3:wolf:4) 그 시각 둘레에 그 적을 부른다
var _potion_test := -1.0 # 테스트(--potion-test=초): 체력 물약 마시기 (_potion_test_step)
var _potion_test_set := false
## 화면(UI 밖)에서 마우스 왼쪽 버튼을 누르고 있는 중
var mouse_move := false
## 마우스를 한 번이라도 움직였으면 마우스 조준을 켠다 (휴대폰·자동 플레이에서는 꺼짐)
var mouse_seen := false
var _rewarded := false # 판 보상은 한 번만
var armory: ArmoryUi # 정비 중 가방
## 이번 판 꼬리표: 판 안 상점에서 산 장비 id 에 붙인다 (같은 시드로 다시 해도 가방 id 가 겹치지 않게)
var _run_tag := "%x" % (randi() ^ Time.get_ticks_usec())
var _over_ms := 0 # 끝난 시각. 이동하던 클릭이 곧바로 재시작으로 이어지지 않게 잠깐 막는다


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	stage = StageDefs.STAGES[stage_id]
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "--autoplay":
			_autoplay = true
		elif a == "--manual-cards":
			_manual_cards = true
		elif a == "--touch":
			touch_mode = true
		elif a.begins_with("--end-at="):
			_end_at = float(a.get_slice("=", 1))
		elif a.begins_with("--down-at="):
			_down_at = float(a.get_slice("=", 1))
		elif a.begins_with("--potion-test="):
			_potion_test = float(a.get_slice("=", 1))
		elif a == "--god":
			_god = true
		elif a.begins_with("--boss="):
			_boss_arg = a.get_slice("=", 1)
		elif a == "--manual-shop":
			_manual_shop = true
		elif a == "--chests":
			_test_chests = true
		elif a.begins_with("--aitake="):
			AI_RANK_TAKE = float(a.get_slice("=", 1))
		elif a.begins_with("--stagelen="):
			STAGE_LEN = float(a.get_slice("=", 1))
			PACE = 300.0 / STAGE_LEN
		elif a.begins_with("--hpgrow="):
			hp_grow = float(a.get_slice("=", 1))
		elif a.begins_with("--crowd="):
			_crowd_arg = float(a.get_slice("=", 1))
		elif a.begins_with("--start="):
			time = float(a.get_slice("=", 1))
		elif a.begins_with("--stage="):
			_stage_arg = clampi(int(a.get_slice("=", 1)), 1, MAX_STAGE)
		elif a.begins_with("--quit-at="):
			_quit_at = float(a.get_slice("=", 1))
		elif a.begins_with("--class="):
			_class_arg = a.get_slice("=", 1)
		elif a.begins_with("--diff="):
			difficulty = clampi(int(a.get_slice("=", 1)), 0, DIFFS.size() - 1)
		elif a.begins_with("--fast="):
			fast = maxf(float(a.get_slice("=", 1)), 0.1)
		elif a.begins_with("--seed="):
			_seed_arg = int(a.get_slice("=", 1))
		elif a == "--smoke":
			_smoke = true
		elif a.begins_with("--preset="):
			_preset_arg = a.get_slice("=", 1).split(",", false)
		elif a.begins_with("--give="):
			_give = a.get_slice("=", 1).split(",", false)
		elif a.begins_with("--ai="):
			ai_party = clampi(int(a.get_slice("=", 1)), 0, 3)
		elif a.begins_with("--shot-at="):
			for v in a.get_slice("=", 1).split(",", false):
				_shot_at.append(float(v))
		elif a.begins_with("--spawn="):
			var sp := a.get_slice("=", 1).split(":")
			_spawn_test = [float(sp[0]), sp[1], int(sp[2]) if sp.size() > 2 else 3, float(sp[3]) if sp.size() > 3 else 1.0]
		elif a.begins_with("--shop-at="):
			_shop_at = float(a.get_slice("=", 1))
		elif a.begins_with("--loot-at="):
			_loot_at = float(a.get_slice("=", 1))
		elif a.begins_with("--pause-at="):
			_pause_at = float(a.get_slice("=", 1))
		elif a.begins_with("--ult-at="):
			_ult_at = float(a.get_slice("=", 1))
		elif a.begins_with("--skills-at="):
			_skills_at = float(a.get_slice("=", 1))
		elif a.begins_with("--tree-at="):
			_tree_at = float(a.get_slice("=", 1))
		elif a.begins_with("--buff-at="):
			_buff_at = float(a.get_slice("=", 1))
		elif a.begins_with("--shot-dir="):
			shot_dir = a.get_slice("=", 1)
	Net.game = self
	_online = Net.is_online() and not Net.session.is_empty()
	if _online:
		# 방장이 정한 판 설정을 모두 똑같이 쓴다 (시드가 같아야 맵 장식 배치도 같다)
		var ss: Dictionary = Net.session
		GameRng.apply_seed(ss.seed)
		difficulty = ss.difficulty
		start_stage = clampi(int(ss.get("start_stage", 1)), 1, MAX_STAGE)
		fast = ss.fast
	elif _stage_arg > 0:
		start_stage = _stage_arg
	elif not Save.disabled:
		start_stage = Save.start_stage()
	if fast < 0.0:
		fast = 1.0 if _autoplay else TEST_FAST
	if Net.is_authority() and not _online:
		GameRng.new_run_seed()
		if _seed_arg >= 0:
			GameRng.apply_seed(_seed_arg)
	_build()
	touch_mode = touch_mode or DisplayServer.is_touchscreen_available()
	hud.set_touch_mode(touch_mode)
	hud.hide() # 직업을 고르기 전에는 게임 HUD 를 숨긴다
	_add_mouse_bindings()
	if _online:
		_start_online()
		return
	if _smoke:
		state = State.RUNNING
		_god = true
		return
	if _class_arg != "":
		start_run(_class_arg)
	elif _autoplay:
		start_run(last_class)
	elif _quick_restart:
		# 다시 하기: 같은 직업, 같은 시작 스테이지로 바로
		_quick_restart = false
		start_run(last_class)
	else:
		# 메뉴 가방에서 고른 직업이 먼저 골라져 있게 (직업별 가방 2026-12-12)
		class_ui.open(Save.cur() if not Save.disabled else last_class)


## 마우스 오른쪽 버튼 = 궁극기(키보드 Q), 순간이동 = Space / F / 패드 B (입력 맵에 한 번만 추가)
func _add_mouse_bindings() -> void:
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_RIGHT
	mb.pressed = true
	if not InputMap.action_has_event("ult", mb):
		InputMap.action_add_event("ult", mb)
	if not InputMap.has_action("blink"):
		InputMap.add_action("blink")
		for key in [KEY_SPACE, KEY_F]:
			var k := InputEventKey.new()
			k.physical_keycode = key
			InputMap.action_add_event("blink", k)
		var jb := InputEventJoypadButton.new()
		jb.button_index = JOY_BUTTON_B
		InputMap.action_add_event("blink", jb)
	hud.pause_pressed.connect(toggle_pause)
	hud.ult_pressed.connect(func() -> void:
		if local_player != null:
			local_player.ult_request = true)
	hud.blink_pressed.connect(func() -> void:
		if local_player != null:
			local_player.blink_request = true)
	hud.potion_pressed.connect(func() -> void:
		if local_player != null:
			local_player.potion_request = true)


## 난이도별 받는 피해 배율
func difficulty_dmg() -> float:
	return DIFFS[difficulty].dmg * party_dmg()


## 협동 보정 (2026-12-06 측정: 같은 배율이면 2~4인은 1인당 받는 피해가 혼자의 절반 이하, 레벨도 더 높았다)
##   적 수   ×(1 + 0.25·(N-1))   전송량 때문에 수는 조금만 늘리고
##   적 체력 ×N·1.1 (2인 이상)  대신 더 단단하게 (엘리트·보스는 ×N 그대로)
##   적 피해 ×1.15, 3번째 사람부터 1명마다 +0.05
##   경험치  ÷1.2,  3번째 사람부터 1명마다 +0.05 (모두가 다 받으므로)
## 인원마다 똑같이 곱하면 4인이 6분에 전멸해서(측정), 3번째 사람부터는 조금씩만 더한다.
func party_crowd() -> float:
	if _crowd_arg > 0.0:
		return _crowd_arg
	return 1.0 + 0.25 * (party_size() - 1)


func _party_step(first: float, more: float) -> float:
	var n := party_size()
	if n <= 1:
		return 1.0
	return 1.0 + first + more * (n - 2)


func party_dmg() -> float:
	return _party_step(0.15, 0.05) * (1.0 + VH_AI_DMG * ai_allies() if ladder_rank() >= 2 else 1.0)


## 매우 어려움: AI 동료 1명마다 적 피해 +VH_AI_DMG (2026-12-12 사용자: "지금 매우 어려움이 쉽다. 적의 데미지 조정을 해야겠어").
## 측정(Lv 73 마법사, 매우 어려움 6, 분당 받은 피해 / 최대 체력): 혼자 6.0, AI 3명과 0.2~1.7. 동료가 맞아 주고 치유해서
## 혼자일 때만 셌다 -> 혼자는 그대로 두고 AI 동료가 있을 때만 올린다
const VH_AI_DMG := 0.4
## AI 동료가 받는 피해: 피해 / (등급 배율 × (1 + 이 값 × min(단계, 1))). 시험: --aitake=
## 2026-12-12 사용자: "동료가 무적 모드인것 같아". 예전엔 매우 어려움에서 단계 2 를 곱해 1/16 (Lv 83 마법사 실제 저장, 매우 어려움 3,
## 2분: AI 받은 피해 기사 0·종지기 0·사제 29). 어려움(1/5.25)은 그대로 두고 매우 어려움을 1/9.6 으로: 같은 시험 AI 최저 체력 27~92%, 쓰러짐 0
static var AI_RANK_TAKE := 2.0
## 시험: 깬 판에서도 보물 상자를 떨군다 (--chests)
var _test_chests := false


func ai_allies() -> int:
	var n := 0
	for p in players:
		if p.follow != null:
			n += 1
	return n


func party_tough() -> float:
	return party_hp_n() * _party_step(0.1, 0.0)


## 적 체력에 세는 인원. 어려움부터는 AI 동료를 AI_POWER 명으로 센다 (2026-12-11 측정: 적 체력 ×4 에 AI 3명을 한 사람씩 세면
## 강령술사 혼자 거의 다 잡는데 적은 4배 더 단단해서, 어려움 8 보스가 2분에 12% 밖에 안 깎였다). 쉬움·보통은 예전 그대로
## 보스는 AI 동료를 아예 안 센다 (AI 0.45명으로 세도 어려움 8 보스가 2분에 25% 만 깎여 6분 넘게 걸림)
func party_hp_n(boss := false) -> float:
	if ladder_rank() <= 0:
		return float(party_size())
	var n := 0.0
	for p in players:
		n += (0.0 if boss else AI_POWER) if p.follow != null else 1.0
	return maxf(n, 1.0)


## 사냥터 적정 레벨: 칸(rung 1~30)을 끝낼 때 레벨. 보통 1~4 는 3분 판 무적 봇(마법사) 측정 14·24·31·37 (2026-12-12),
## 5~10 은 보통 10 끝 64 까지 이은 값, 어려움·매우 어려움은 LADDER_LEVEL 의 끝 레벨 (위 측정)
const ZONE_LEVEL := [14, 24, 31, 37, 42, 47, 52, 56, 60, 64,
	68, 72, 75, 78, 81, 83, 86, 89, 91, 94,
	97, 99, 102, 104, 106, 108, 110, 112, 114, 115]
## 고레벨이 낮은 사냥터에서 잡으면 보석 경험치를 덜 받는다 (2026-12-12 사용자: "고레벨이 저레벨 사냥터에서 잡으면 경험치가 적게 들어오게 하자").
## 적정 레벨 +5 까지는 그대로, 그 위로 1레벨마다 -10%, 가장 적게 10%. 마지막 칸(매우 어려움 10)은 더 갈 곳이 없으니 깎지 않는다
const ZONE_GRACE := 5
const ZONE_STEP := 0.1
const ZONE_MIN := 0.1


func zone_level() -> int:
	return int(ZONE_LEVEL[clampi(rung(), 1, ZONE_LEVEL.size()) - 1])


func zone_xp_mult(lv: int) -> float:
	if rung() >= ZONE_LEVEL.size():
		return 1.0
	var over := lv - zone_level() - ZONE_GRACE
	return 1.0 if over <= 0 else maxf(1.0 - over * ZONE_STEP, ZONE_MIN)


func party_xp() -> float:
	return _party_step(0.2, 0.05)


## 적과 부딪혀 받는 피해는 시간이 갈수록 커진다 (방어·체력 패시브가 쌓여도 위협이 남게). 10분마다 +100%, 여기에 스테이지 배율.
func contact_scale() -> float:
	return (1.0 + vtime() / 600.0) * stage_dmg()


## 스테이지 위협 배율 (2026-12-07, 사용자: "7·8스테이지가 1스테이지보다 쉽다, 폭발 스킬이 너무 세다").
## 측정: 무기 6개·패시브가 5~6스테이지쯤 다 차서(강화 합 75 안팎) 그 뒤로는 플레이어 힘이 거의 늘지 않는데,
## 적 체력은 시간에 1차로만 늘고 상한 보정(_overflow)·투사체 배율·보스 공격 배율은 3스테이지쯤 멈춘다.
## 그래서 같은 봇이 7스테이지에서 적 체력 대비 피해가 3스테이지의 3배쯤이었다. 1~3스테이지는 1 그대로, 6스테이지부터 가파르게.
##   체력: 일반 적·엘리트에 곱한다. 보스는 그대로 (boss_hp_scale 이 이미 가파르다. 제곱근을 곱해 보니 무적 봇 10스테이지 보스가 7분을 넘김)
##   피해: 닿는 피해(contact_scale), 투사체·예고 공격·웅덩이 (EnemyManager._stage_dmg)
##   속도: 6스테이지부터 스테이지마다 +2.5% (보스 제외)
const STAGE_HP := [1.0, 1.0, 1.0, 1.05, 1.12, 1.28, 1.5, 1.75, 1.9, 2.15]
const STAGE_DMG := [1.0, 1.0, 1.0, 1.02, 1.05, 1.12, 1.25, 1.32, 1.38, 1.45]
## 잡몹 체력 (2026-12-07, 사용자: "보통인데 잡몹이 안 죽는다. 보스는 그대로, 일반몹은 약하게").
## 일반 적·보스가 부르는 부하에 MOB_HP, 엘리트에 ELITE_HP 를 곱한다. 보스 체력(boss_hp_scale)은 그대로.
const MOB_HP := 0.7
const ELITE_HP := 0.85


## ---------------------------------------------------------------- 사다리 (2026-12-10)
## 사용자: "보통 10단계보다 어려움 1 단계가 더 어렵게 … 어려움 10단계 보다 매우 어려움 1단계가 더 어렵게", "쉬움·보통은 나란히".
## 칸(rung) = 등급 × 10 + 스테이지. 등급: 쉬움·보통 0 (1~10), 어려움 1 (11~20), 매우 어려움 2 (21~30).
## 적 세기는 칸과 '사다리 시각'(vtime = 판 시각 + 등급 × 50분) 하나로 정해서 칸이 오를수록 끊김 없이 세진다.
## 적 구성(어떤 적이 나오는지)과 엘리트·보스 차례는 실제 스테이지를 따른다 (어려움 1 도 1스테이지 적이지만 보통 10 보다 세다).
## 보상(정비 금화·상점 등급·보스 전리품·보스 금화)도 칸을 따른다. 쉬움은 보통과 같은 칸에서 적·보상 배율만 낮다.
func ladder_rank() -> int:
	return maxi(difficulty - 1, 0)


func rung() -> int:
	return ladder_rank() * MAX_STAGE + clampi(stage_no, 1, MAX_STAGE)


## 난이도 시계: 예전 5분 판의 초로 (PACE 배)
func vtime() -> float:
	return (time + ladder_rank() * MAX_STAGE * STAGE_LEN) * PACE


## 10칸 뒤로는 칸마다 체력 ×1.03, 피해 ×1.02 (시각 몫 1 + vtime/300 이 따로 오른다)
## 등급 계단 RANK_STEP (2026-12-10 측정): 칸만 이어 붙이면 보통 10 ↔ 어려움 1, 어려움 10 ↔ 매우 어려움 1 이 거의 같았다
## (무적 자동 1분에 깎이는 체력 / 최대 체력: 기사 5.3 → 6.4, 마법사 5.8 → 5.4 · 기사 11.7 → 12.2, 마법사 10.1 → 9.9).
## 2026-12-11 다시 (사용자: "지금 74 강령술사 어려움 하는데 너무 쉽게"): 위 1.1 은 장비·단련·성장이 없는 봇으로 잰 값이라 틀렸다.
## 실제 캐릭터(Lv 55, 장비·단련 카드)는 어려움 1 보스를 15초에 잡고 체력이 전혀 안 깎였다 → 등급마다 적 체력(보스 포함)·피해를 따로 크게 곱한다.
## [쉬움·보통, 어려움, 매우 어려움]
## 2026-12-11 사용자 (×4·×2.2 를 해 보고): "우와 지금은 너무 어려운데" → 어려움 체력 ×2.5·피해 ×1.6, 매우 어려움 ×6·×2.4
## 바닥 예고 원(장판)이 터지기까지 시간 배율 [쉬움, 보통, 어려움, 매우 어려움]
## (2026-12-12 사용자: "쉬움, 보통, 어려움, 매우 어려움 올라갈때마다 바닥에 장판이 빨리 터지도록 하자")
const TELE_MULT := [1.15, 1.0, 0.85, 0.7]


static func tele_mult() -> float:
	return float(TELE_MULT[clampi(difficulty, 0, TELE_MULT.size() - 1)])


const RANK_HP := [1.0, 2.5, 6.0]
## 2026-12-12 사용자 ("매우 어려움 크게, 어려움도 조금"): 지금 장비로는 버거워서 태고 두세 개는 있어야 하게. 어려움 1.6 → 1.75, 매우 어려움 2.4 → 3.2
## 측정 (마법사 Lv 79 실제 장비, AI 3, 매우 어려움 6, 분당 받은 피해 / 최대 체력): 3.5·0.8 → 4.1·1.7 (최저 체력 0%), 태고 3개(갑옷·바지·신발) 1.25·0.73
const RANK_DMG := [1.0, 1.75, 3.2]


## 2026-12-12 사용자 (마법사 Lv 70, 어려움 10): "어려움이 거의 없었어". 어려움은 Lv 55~85 를 받는데 등급 안에서는 칸마다 ×1.03 뿐이라
## 1칸과 10칸 차이가 ×1.3 → 어려움 10 보스 90초, 받은 피해 0. 매우 어려움 1 로 넘어갈 때는 ×2.4 로 튄다.
## 등급 안에서 칸이 오를수록 더 세게: 1칸 ×1 → 10칸 체력 ×1.4, 피해 ×1.25 (쉬움·보통은 그대로)
const RANK_RAMP_HP := 0.4
const RANK_RAMP_DMG := 0.25


## 등급 안에서 몇 번째 칸인가 0..1 (1칸 = 0, 10칸 = 1)
func rank_pos() -> float:
	return float(clampi(stage_no, 1, MAX_STAGE) - 1) / float(MAX_STAGE - 1)


func rank_hp() -> float:
	var r := ladder_rank()
	return RANK_HP[mini(r, RANK_HP.size() - 1)] * (1.0 + (RANK_RAMP_HP * rank_pos() if r > 0 else 0.0))


func rank_dmg() -> float:
	var r := ladder_rank()
	return RANK_DMG[mini(r, RANK_DMG.size() - 1)] * (1.0 + (RANK_RAMP_DMG * rank_pos() if r > 0 else 0.0))


func stage_hp() -> float:
	var r := rung()
	return STAGE_HP[mini(r, MAX_STAGE) - 1] * pow(1.03, maxi(r - MAX_STAGE, 0)) * rank_hp()


func stage_dmg() -> float:
	var r := rung()
	return STAGE_DMG[mini(r, MAX_STAGE) - 1] * pow(1.02, maxi(r - MAX_STAGE, 0)) * rank_dmg()


func stage_speed() -> float:
	return 1.0 + 0.025 * maxi(mini(rung(), 14) - 5, 0)


## 온라인: 명단의 모든 플레이어를 만든다. 방장은 판정용, 참가자는 그리기용(꼭두각시).
func _start_online() -> void:
	sync = NetSync.new()
	sync.game = self
	_world.add_child(sync)
	var ids: Array = Net.session.roster.keys()
	ids.sort()
	if time <= 0.0:
		time = (start_stage - 1) * STAGE_LEN
	_begin_stage_at(time)
	for i in ids.size():
		var id: int = ids[i]
		var p := _spawn_player(id, Net.session.roster[id].class)
		p.position = Vector2.RIGHT.rotated(TAU * i / ids.size()) * 30.0 if ids.size() > 1 else Vector2.ZERO
		p.display_name = Save.shown_name(str(Net.session.roster[id].name), p.class_id)
	camera.position = local_player.position
	camera.reset_smoothing()
	hud.show()
	_mark_stage_base()
	_show_growth()
	if Net.is_authority():
		sync.sources = [enemies, projectiles, pickups, minions]
		fx.sync = sync
		ready_peers[1] = true
		if (time > 0.0 or ladder_rank() > 0) and catch_up_on():
			for p in players:
				_catch_up(p)
		_mark_stage_base()
		_begin_run_clock()
		_check_all_ready()
	else:
		_begin_run_clock()
		state = State.RUNNING
		Net.scene_ready.rpc_id(1, get_viewport().get_visible_rect().size)
	print("[game] online start peers=%d me=%d class=%s seed=%d" % [ids.size(), Net.my_id(), local_player.class_id, GameRng.run_seed])


func is_client() -> bool:
	return _online and not Net.is_authority()


func player_by_peer(id: int) -> Player:
	for p in players:
		if p.peer_id == id:
			return p
	return null


func _check_all_ready() -> void:
	var connected := multiplayer.get_peers()
	for id in Net.session.roster:
		if (id == 1 or connected.has(id)) and not ready_peers.has(id):
			return
	if state == State.SELECT:
		state = State.RUNNING
		print("[game] all peers ready (%d), running" % ready_peers.size())
		if stage_no > 1:
			_begin_pre_start()


func on_peer_ready(id: int, view: Vector2) -> void:
	ready_peers[id] = true
	sync.set_view(id, view)
	_check_all_ready()


func on_peer_left(id: int) -> void:
	# 나간 참가자의 캐릭터는 1분 동안 자동 조작으로 남았다가 사라진다
	var p := player_by_peer(id)
	if p != null:
		p.autoplay = true
		p.set_meta("leave_t", 60.0)
		hud.toast(Loc.f("%s 님이 나갔습니다", p.display_name))
	ready_peers.erase(id)
	print("[game] peer %d left, bot for 60s" % id)
	_check_all_ready()
	_check_shop_ready()


func on_remote_input(id: int, move: Vector2, aim: Vector2) -> void:
	var p := player_by_peer(id)
	if p != null and not p.autoplay:
		p.remote_move = move.limit_length(1.0)
		p.remote_aim = aim.normalized() if aim.length() > 0.5 else Vector2.ZERO


func on_remote_ult(id: int) -> void:
	var p := player_by_peer(id)
	if p != null:
		p.ult_request = true


func on_remote_blink(id: int, offset: Vector2) -> void:
	var p := player_by_peer(id)
	if p != null:
		p.blink_request = true
		p.blink_offset = offset


func on_remote_potion(id: int) -> void:
	var p := player_by_peer(id)
	if p != null:
		p.potion_request = true


## 참가자: 방장이 보낸 화면 상태
func on_snapshot(s: Dictionary) -> void:
	time = s.t
	fast = s.f
	kills = s.k
	stage_no = s.get("sn", stage_no)
	stage_start = s.get("ss", stage_start)
	boss_hud = s.b
	sync.apply(s)
	if s.has("sh"):
		shrines.apply_state(s.sh)


func on_game_over(title: String, body: String, color: Color) -> void:
	state = State.OVER
	_over_ms = Time.get_ticks_msec()
	body = body.replace("{lv}", str(local_player.level))
	Music.play("")
	_grant_rewards(title == Loc.t("완주!"))
	var rw := _reward_summary()
	body = body.replace("{rw}", ("\n\n" + rw) if rw != "" else "")
	hud.show_overlay(title, body, color, [
		[Loc.t("다시 하기 요청 [R]"), CY_COLOR, restart], [Loc.t("방으로 [M]"), GD_COLOR, _to_room], [Loc.t("방 나가기"), MENU_COLOR, _to_menu]])
	print("[game] client sees game over: %s" % title)


## 협동 레벨업 (2026-12-10 스킬 트리): 게임을 멈추지 않는다. 포인트는 쌓이고 각자 K 로 트리를 열어 찍는다.
## 봇·AI 동료는 바로 자동 배분. 출발 전에는 지정한 스킬 순서대로 (_auto_preset)
func _coop_levelups(_delta: float) -> void:
	for p in players:
		if p.pending_levels <= 0 or not p.alive:
			continue
		if _auto_preset(p):
			continue
		if p.autoplay:
			_auto_spend(p)


## 직업을 고르면 판을 시작한다.
func start_run(cls: String) -> void:
	last_class = cls
	Save.set_class(cls) # 판 안 가방·전리품은 이 직업 가방
	if time <= 0.0:
		time = (start_stage - 1) * STAGE_LEN
	_begin_stage_at(time)
	hud.show()
	_spawn_player(1, cls)
	for id in _give:
		if Upgrades.WEAPONS.has(id) and not local_player.weapons.any(func(w: Weapon) -> bool: return w.id == id):
			local_player.add_weapon(id)
	# 중간 시작 레벨 보정은 시험(--stage·--start, 저장 없는 실행)에서만. 실제로는 키워 온 캐릭터 그대로 (2026-12-10)
	if (time > 0.0 or ladder_rank() > 0) and catch_up_on():
		_catch_up(local_player)
	_spawn_ai_party(cls)
	state = State.RUNNING
	_mark_stage_base()
	_begin_run_clock()
	_show_growth()
	var km := Save.take_kit_msg()
	if km != "":
		hud.toast(km)
	if stage_no > 1 and not _smoke:
		_begin_pre_start()
	elif local_player.level <= 1 and local_player.pending_levels > 0 and not _autoplay and not _smoke:
		# 새 캐릭터: 시작 포인트(Save.START_POINTS)를 바로 찍게 스킬 트리를 연다 (2026-12-12, "처음에 5포인트는 줘야")
		hud.toast(Loc.f("시작 스킬 포인트 %d · 스킬 트리에서 찍으세요 (K)", local_player.pending_levels))
		open_tree.call_deferred()
	print("[game] start stage=%s class=%s seed=%d autoplay=%s start=%.0f start_stage=%d fast=%.1f diff=%d" % [stage_id, cls, GameRng.run_seed, _autoplay, time, start_stage, fast, difficulty])


func _build() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CANVAS
	# 2026-12-12 (사용자: "휴대폰에서 많이 느리다", 전투 중): 호환 렌더러(휴대폰·웹)는 HDR 이 꺼져 빛 번짐이
	# 거의 안 보이는데, 화면 전체를 여러 번 흐리는 비용은 그대로 든다. 2400x1080 시험에서 프레임 8.1ms -> 4.4ms
	e.glow_enabled = not Perf.lite()
	Perf.apply()
	e.glow_intensity = 1.0
	e.glow_strength = 1.0
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.0
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.environment = e
	add_child(env)

	_floor = Sprite2D.new()
	var ftex: Texture2D = null
	if ResourceLoader.exists(stage.floor_alt):
		ftex = load(stage.floor_alt)
	if ftex == null:
		ftex = load(stage.floor)
	_floor.texture = ftex
	_floor.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_floor.region_enabled = true
	_floor.region_rect = Rect2(Vector2.ZERO, ARENA.size)
	_floor.self_modulate = stage.floor_tint
	# 데스크톱에서 호환 렌더러로 돌리면 같은 색이 훨씬 밝게 나온다 (2026-12-06 녹화 비교). 그때만 바닥을 어둡게.
	# 웹은 같은 렌더러라도 밝아지지 않아(오히려 거의 검게 됨) 건드리지 않는다
	if RenderingServer.get_current_rendering_method() == "gl_compatibility" and OS.has_feature("pc"):
		_floor.self_modulate = stage.floor_tint * Color(0.42, 0.42, 0.42, 1.0)
	_floor.z_index = -10
	_floor.centered = false
	_floor.position = ARENA.position
	add_child(_floor)
	arena = Arena.new()
	arena.setup(ARENA)
	add_child(arena)

	pickups = PickupManager.new()
	pickups.game = self
	pickups.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(pickups)

	_world = Node2D.new()
	_world.y_sort_enabled = true
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	props = Props.new()
	props.y_sort_enabled = true
	props.setup(stage, GameRng.run_seed)
	props.bounds = ARENA
	_world.add_child(props)
	shrines = Shrines.new()
	shrines.game = self
	_world.add_child(shrines)
	# 화면 밖 동료를 가리키는 화살표 (협동일 때만 그린다)
	var ally_layer := CanvasLayer.new()
	ally_layer.layer = 1
	add_child(ally_layer)
	var arrows := preload("res://scripts/ui/ally_arrows.gd").new()
	arrows.game = self
	ally_layer.add_child(arrows)
	minions = MinionManager.new()
	minions.game = self
	minions.y_sort_enabled = true
	_world.add_child(minions)
	enemies = EnemyManager.new()
	enemies.game = self
	enemies.enemy_killed.connect(_on_enemy_killed)
	_world.add_child(enemies)

	projectiles = ProjectileManager.new()
	projectiles.game = self
	projectiles.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(projectiles)

	fx = Fx.new()
	fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(fx)

	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	# 경기장 밖은 보이지 않게 (화면이 경기장보다 넓으면 Godot 가 가운데에 둔다)
	var lim := ARENA.grow(Arena.WALL)
	camera.limit_left = int(lim.position.x)
	camera.limit_top = int(lim.position.y)
	camera.limit_right = int(lim.end.x)
	camera.limit_bottom = int(lim.end.y)
	add_child(camera)
	camera.make_current()
	fx.camera = camera

	hud = Hud.new()
	hud.game = self
	add_child(hud)
	skill_ui = SkillTreeUi.new()
	skill_ui.spend.connect(_on_tree_spend)
	skill_ui.unspend.connect(_on_tree_unspend)
	skill_ui.closed.connect(_on_skill_tree_closed)
	add_child(skill_ui)
	class_ui = ClassSelectUi.new()
	class_ui.chosen.connect(start_run)
	class_ui.back.connect(_to_menu)
	add_child(class_ui)
	shop_ui = ShopUi.new()
	shop_ui.leave_pressed.connect(_to_menu)
	shop_ui.ready_pressed.connect(func() -> void: _shop_action("ready", 0))
	shop_ui.open_tree.connect(_open_tree)
	shop_ui.bag_pressed.connect(_open_bag)
	shop_ui.wear.connect(func(it: Dictionary) -> void: _shop_action("wear", it))
	shop_ui.unwear.connect(func(slot: String) -> void: _shop_action("unwear", slot))
	add_child(shop_ui)
	# 정비 중 가방 (정비 화면보다 뒤에 붙여 키를 먼저 받는다)
	armory = ArmoryUi.new()
	armory.wear.connect(func(it: Dictionary) -> void: _shop_action("wear", it))
	armory.unwear.connect(func(slot: String) -> void: _shop_action("unwear", slot))
	armory.closed.connect(func() -> void: shop_ui.input_enabled = true)
	add_child(armory)


func _spawn_player(peer_id: int, cls: String) -> Player:
	var p := Player.new()
	p.peer_id = peer_id
	p.class_id = cls
	p.game = self
	# 자동 플레이(테스트)는 이 컴퓨터의 캐릭터에만. 협동에서 남의 캐릭터는 그 사람이 조작한다
	p.autoplay = _autoplay and (not _online or peer_id == Net.my_id())
	if _online and not is_client() and Net.session.get("roster", {}).get(peer_id, {}).get("meta", {}).get("bot", false):
		p.autoplay = true
	p.position = Vector2.ZERO
	_world.add_child(p)
	if not is_client(): # 참가자 쪽 무기는 쓰이지 않는다 (판정과 장식은 방장 것을 받아 그린다)
		var lo := _loadout_for(peer_id, cls)
		# 키워 온 캐릭터(레벨·무기·패시브·단련)가 있으면 그대로, 없으면 레벨 1·시작 무기
		if p.load_hero(lo.get("hero", {})):
			print("[hero] peer=%d class=%s lv=%d weapons=%s passives=%s train=%s pending=%d" % [peer_id, cls, p.level,
				str(p.weapons.map(func(w: Weapon) -> String: return "%s%d" % [w.id, w.level])), str(p.passives), str(p.train), p.pending_levels])
		else:
			p.add_weapon(ClassDefs.DEFS[cls].skills[0])
		# 판 밖 성장 (스킬트리·성소)
		p.equip = Equipment.rebuild_equip(lo.get("equip", {})) # 가방에서 장착해 온 장비 (효과는 set_meta_mods 가 합친다)
		p.talents = Array(lo.get("nodes", [])).duplicate() if Meta.valid_nodes(cls, Array(lo.get("nodes", [])), 999) else []
		p.sanct_lo = Dictionary(lo.get("sanct", {})).duplicate()
		p.set_meta_mods(Meta.mods_for(cls, {"nodes": p.talents, "sanct": p.sanct_lo}))
		if not p.equip.is_empty():
			print("[equip] peer=%d start equip=%s" % [peer_id, str(p.equip.values().map(func(it: Dictionary) -> String: return it.name))])
		if not lo.get("nodes", []).is_empty() or not lo.get("sanct", {}).is_empty():
			print("[meta] peer=%d class=%s nodes=%s sanct=%s" % [peer_id, cls, str(lo.get("nodes", [])), str(lo.get("sanct", {}))])
	p.leveled_up.connect(func(_p: Player) -> void: fx.level_up_burst(_p.position))
	p.leveled_up.connect(_on_level_class_xp)
	p.died.connect(_on_player_died)
	players.append(p)
	if peer_id == multiplayer.get_unique_id() or (local_player == null and not _online):
		local_player = p
		if not _online:
			p.display_name = Save.shown_name(Save.char_name(cls), cls) # 캐릭터 이름 (2026-12-12)
	camera.position = p.position
	camera.reset_smoothing()
	return p


## 이 플레이어가 판에 들고 온 성장. 협동은 명단(참가자가 직업과 함께 보낸 값), 혼자는 저장에서.
## 혼자 하기: AI 파티원을 내 곁에 세운다 (협동·시험 연기에서는 만들지 않는다)
func _spawn_ai_party(my_cls: String) -> void:
	if _online or _smoke or ai_party <= 0 or local_player == null:
		return
	var picks: Array = AI_ORDER.filter(func(c: String) -> bool: return c != my_cls)
	# 파티 소환권: 판마다 1장으로 고른 인원(최대 3명)을 모두 부른다 (2026-12-12 사용자: "1장에 3명 다 소환하게 해줘")
	if Save.use_tickets(1) < 1:
		hud.toast(Loc.t("파티 소환권이 없어 AI 파티원을 부르지 못했습니다"))
		return
	for i in mini(ai_party, 3):
		var cls: String = picks[i % picks.size()]
		var b := _spawn_player(AI_BASE + i, cls)
		b.autoplay = true
		b.follow = local_player
		b.display_name = "AI " + Loc.t(String(ClassDefs.DEFS[cls].name))
		b.position = local_player.position + Vector2.RIGHT.rotated(TAU * (i + 0.5) / 3.0) * 40.0
		if time > 0.0 or ladder_rank() > 0:
			_catch_up(b)
	camera.position = local_player.position
	camera.reset_smoothing()
	print("[game] ai party %s" % str(players.slice(1).map(func(q: Player) -> String: return q.class_id)))


func _loadout_for(peer_id: int, cls: String) -> Dictionary:
	if not _online and peer_id >= AI_BASE:
		# AI 파티원: 그 직업의 스킬트리만 빌린다 (장비·성소는 내 것이라 나눠 쓰지 않는다)
		return {"nodes": Save.loadout(cls).get("nodes", [])}
	if not _online:
		var l := Save.loadout(cls)
		l.hero = Save.hero(cls)
		return l
	var r: Dictionary = Net.session.get("roster", {}).get(peer_id, {})
	var lo: Variant = r.get("meta", {})
	if not lo is Dictionary:
		return {}
	var nodes: Variant = lo.get("nodes", [])
	var sanct: Variant = lo.get("sanct", {})
	var hero: Dictionary = lo.get("hero", {}) if lo.get("hero", {}) is Dictionary else {}
	if not nodes is Array or not sanct is Dictionary or not Meta.valid_nodes(cls, nodes) or not Meta.valid_sanct(sanct):
		print("[meta] peer=%d sent invalid loadout, ignored" % peer_id)
		return {"equip": Equipment.rebuild_equip(lo.get("equip", {})), "hero": hero}
	return {"nodes": nodes, "sanct": sanct, "equip": Equipment.rebuild_equip(lo.get("equip", {})), "hero": hero}


## 중간 시작 레벨 보정을 쓰는가: 실제 플레이는 키운 캐릭터로만 하므로 쓰지 않는다. 저장 없는 시험(봇 밸런스 측정)만
func catch_up_on() -> bool:
	return Save.disabled


## 중간 시작: 적 없이 쌓인 레벨업 카드부터 고르게 한다. 다 고르면 _stage_flow 가 정비를 연다
func _begin_pre_start() -> void:
	_pre_start = true
	_stage_ending = true
	if local_player != null and local_player.pending_levels > 0:
		hud.toast(Loc.f("%d스테이지부터 시작!  남은 스킬 포인트 %d · K 로 스킬 트리", [stage_no, local_player.pending_levels]))
	else:
		hud.toast(Loc.f("%d스테이지부터 시작!  정비부터 열립니다", stage_no))


## 판 시계를 여기서부터 잰다: 건너뛴 스테이지 몫은 판 보상(해골 금화·숙련)과 생존 시간 기록에 넣지 않는다
func _begin_run_clock() -> void:
	_run_t0 = time
	_granted_t = time
	_granted_kills = kills
	_granted_gold = local_player.gold_earned if local_player != null else 0
	if _stage_arg > 0 and _quit_at > 0.0:
		_quit_at += time


## 중간 스테이지부터 시작하면, 건너뛴 스테이지의 클리어 보상 금화를 미리 준다 (첫 정비에서 장비를 사도록)
func _skipped_gold() -> int:
	var g := 0
	for k in range(1, stage_no):
		g += Equipment.stage_clear_gold(k, party_size())
	return g


## 시각 t 에 보통 판이 가졌을 [레벨, 상자 강화 수]. 스테이지 사이는 그 스테이지 안 흐른 비율로 잇는다 (--start 시험)
static func catch_up_at(t: float) -> Array:
	var sn := clampi(int(t / STAGE_LEN) + 1, 1, MAX_STAGE)
	var f := clampf((t - (sn - 1) * STAGE_LEN) / STAGE_LEN, 0.0, 1.0)
	var nx := mini(sn, MAX_STAGE - 1)
	var lv := lerpf(CATCHUP_LEVEL[sn - 1], CATCHUP_LEVEL[nx] if sn < MAX_STAGE else CATCHUP_LEVEL[sn - 1] + 3, f)
	var ch := lerpf(CATCHUP_CHEST[sn - 1], CATCHUP_CHEST[nx] if sn < MAX_STAGE else CATCHUP_CHEST[sn - 1] + 8, f)
	return [int(lv), int(ch)]


## 지금 칸의 [레벨, 상자 강화 수]: 보통 이하는 판 시각으로, 어려움 이상은 LADDER_LEVEL (빌드는 다 찬 상태)
func catch_up_now() -> Array:
	if ladder_rank() == 0:
		return catch_up_at(time)
	return [LADDER_LEVEL[clampi(rung() - MAX_STAGE - 1, 0, LADDER_LEVEL.size() - 1)], int(CATCHUP_CHEST[MAX_STAGE - 1]) + 8]


## 중간 시작 보정 (방장·혼자): 그 시각의 레벨까지 올리고 오른 만큼 레벨업 카드를 쌓아 둔다 (스테이지가 시작되면 바로 고른다).
## 보물 상자 몫은 카드를 다 고른 뒤 상자처럼 무작위 강화로 준다 (먼저 주면 무기 칸이 아무 무기로 찬다).
## 금화는 건너뛴 스테이지 클리어 금화 (판 보상 계산에 넣지 않게 gold 만)
func _catch_up(p: Player) -> void:
	var cu := catch_up_now()
	var lv0 := p.level
	if int(cu[1]) > 0:
		p.set_meta("catchup_chest", int(cu[1]))
	if p.level < int(cu[0]):
		p.pending_levels += int(cu[0]) - p.level
		p.level = int(cu[0])
	p.xp = 0
	p.xp_next = Player.xp_for(p.level)
	p.recalc() # 레벨 보너스 (체력·피해 +1%/레벨)
	p.hp = p.max_hp
	var g := _skipped_gold()
	p.gold += g
	print("[game] catch-up peer=%d stage=%d t=%.0f lv %d->%d cards=%d chest=%d gold=+%d" % [p.peer_id, stage_no, time, lv0, p.level, p.pending_levels, int(cu[1]), g])
	if p.pending_levels <= 0:
		_catch_up_chests(p)


## 중간 시작 보정의 보물 상자 몫 (쌓인 레벨업 카드를 다 고른 뒤 한 번)
func _catch_up_chests(p: Player) -> void:
	if not p.has_meta("catchup_chest"):
		return
	var n := int(p.get_meta("catchup_chest"))
	p.remove_meta("catchup_chest")
	var aw := 0
	var aw_max: int = 3 if ladder_rank() > 0 else CATCHUP_AWAKEN[clampi(int(time / STAGE_LEN) + 1, 1, MAX_STAGE) - 1] # stage_no 는 정비 앞이라 하나 작을 수 있다
	for k in n:
		# 상자와 같게: 각성할 무기가 있으면 각성(CATCHUP_AWAKEN 까지), 아니면 무작위 강화 1개 (다 찼으면 금화. 판 보상 계산에는 넣지 않는다)
		var w := Upgrades.awaken_candidate(p) if aw < aw_max else null
		if w != null:
			w.awakened = true
			aw += 1
			continue
		var order := _preset_order(p)
		# 시작 스킬을 지정했으면 상자도 지정 밖 새 무기를 들이지 않는다
		var o: Dictionary = Upgrades.pick_preset(p, order, GameRng.rng) if not order.is_empty() else Upgrades.roll(p, 1, GameRng.rng, {}, false)[0]
		if o.kind == "gold":
			p.gold += 25
		elif o.kind != "heal":
			p.apply_upgrade(o)
	print("[game] catch-up chests peer=%d upgrades=%d awakened=%d lv=%d weapons=%d" % [p.peer_id, n, aw, p.level, p.weapons.size()])
	if p == local_player and n > 0:
		hud.toast(Loc.f("건너뛴 스테이지의 보물 상자: 강화 %d개", n))


## no_ai: AI 동료는 빼고 (상자는 사람만 연다, 2026-12-10 사용자: "AI 동료들은 상자를 안먹게").
## potion: AI 동료는 다쳤을 때만 (2026-12-12 사용자: "AI 팀원들은 포션만 먹게 해야해": 보석·자석·금화·상자는 사람만)
func nearest_player(pos: Vector2, no_ai := false, potion := false) -> Player:
	var best: Player = null
	var bd := INF
	for p in players:
		if p.alive and not (p.follow != null and (no_ai or (potion and p.hp >= p.max_hp))):
			var d := p.position.distance_squared_to(pos)
			if d < bd:
				bd = d
				best = p
	return best


## 적이 노릴 플레이어: 도발 중인 플레이어가 범위 안에 있으면 우선, 아니면 가장 가까운 플레이어.
func target_for(pos: Vector2) -> Player:
	var best: Player = null
	var bd := INF
	for p in players:
		if p.alive and p.taunt_t > 0.0:
			var d := p.position.distance_squared_to(pos)
			if d < p.taunt_r * p.taunt_r and d < bd:
				bd = d
				best = p
	if best != null:
		return best
	return nearest_player(pos)


## 파티 인원 (쓰러진 사람 포함). 적 체력·출현 수 배율에 쓴다.
## 쓰러진 사람을 빼면 부활 직후 약한 적이 몰려 있게 되므로 판에 있는 사람 모두를 센다.
func party_size() -> int:
	return maxi(players.size(), 1)


func alive_count() -> int:
	var n := 0
	for p in players:
		if p.alive:
			n += 1
	return n


# ---------------------------------------------------------------- 한 틱

## 진단 (hud._perf_line): 게임 계산에 쓴 시간과 횟수
var perf_logic_us := 0
var perf_ticks := 0


func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_physics_body(delta)
	perf_logic_us += Time.get_ticks_usec() - t0
	perf_ticks += 1


func _physics_body(delta: float) -> void:
	if get_tree().paused or state != State.RUNNING:
		return
	if _smoke:
		_smoke_step(delta)
		return
	_potion_test_step()
	if is_client():
		if local_player != null:
			local_player.client_tick(delta)
		_follow_camera(delta)
		if not _shot_at.is_empty() and time >= _shot_at[0]:
			test_shot(_shot_name(_shot_at.pop_front()))
		if _quit_at > 0.0:
			_report_t -= delta
			if _report_t <= 0.0:
				_report_t = 30.0
				_print_report()
			if time >= _quit_at:
				_print_report()
				get_tree().quit()
		return
	time += delta * fast
	if _end_at > 0.0 and time >= _end_at and _test_restarts == 0:
		_end(false, Loc.t("테스트 종료"))
		_test_restarts += 1
		if _online and "--end-to-room" in OS.get_cmdline_user_args():
			# 시험: 끝난 뒤 모두 방(로비)으로 → 메뉴가 로비에서 다시 시작한다 (menu.gd)
			get_tree().create_timer(2.0).timeout.connect(func() -> void:
				print("[game] test: host back to room")
				_to_room())
		elif _online:
			get_tree().create_timer(2.0).timeout.connect(func() -> void:
				print("[game] test: host restarting")
				Net.start_game())
		return
	if _shop_at > 0.0 and time >= _shop_at and not is_client():
		_shop_at = -1.0
		_open_shop()
		_shop_shot()
	if _loot_at > 0.0 and time >= _loot_at:
		_loot_at = -1.0
		var lr := RandomNumberGenerator.new()
		lr.seed = 7
		on_boss_loot(Equipment.boss_loot(8, lr, local_player.level if local_player != null else 1, local_player.class_id if local_player != null else ""))
	if _ult_at > 0.0 and time >= _ult_at and local_player != null:
		_ult_at = -1.0
		local_player.ult_charge = 100.0
	if _pause_at > 0.0 and time >= _pause_at:
		_pause_at = -1.0
		toggle_pause()
		if not _shot_at.is_empty():
			var t := float(_shot_at.pop_front())
			get_tree().create_timer(0.3, true).timeout.connect(func() -> void: test_shot(_shot_name(t)))
	if _tree_at > 0.0 and time >= _tree_at:
		_tree_at = -1.0
		open_tree()
		if not _shot_at.is_empty():
			var t := float(_shot_at.pop_front())
			get_tree().create_timer(0.3, true).timeout.connect(func() -> void: test_shot("tree%d" % int(t)))
			if not _shot_at.is_empty():
				var t2 := float(_shot_at.pop_front())
				get_tree().create_timer(0.6, true).timeout.connect(func() -> void: skill_ui._set_tab(1))
				get_tree().create_timer(0.9, true).timeout.connect(func() -> void: test_shot("tree%d" % int(t2)))
	if _skills_at > 0.0 and time >= _skills_at:
		_skills_at = -1.0
		show_skills()
		if not _shot_at.is_empty():
			var t := float(_shot_at.pop_front())
			get_tree().create_timer(0.3, true).timeout.connect(func() -> void: test_shot("t%d" % int(t)))
	if not _spawn_test.is_empty() and time >= _spawn_test[0]:
		for i in int(_spawn_test[2]):
			var ang := TAU * i / float(_spawn_test[2])
			enemies.spawn(_spawn_test[1], local_player.position + Vector2.from_angle(ang) * 170.0, _spawn_test[3])
		_spawn_test = []
	if _buff_at > 0.0 and time >= _buff_at:
		_buff_at = -1.0
		if not is_client():
			for q: Player in players:
				for k: String in ["gale", "might", "swift"]:
					q.apply_buff("shrine_" + k, Shrines.BUFF_T, Shrines.KINDS[k].buff)
	if _down_at > 0.0 and time >= _down_at:
		_down_at = -1.0
		# --down-all: 참가자 캐릭터도 함께 (협동에서 두 번째 숨 시험)
		for q in (players if "--down-all" in OS.get_cmdline_user_args() else [local_player]):
			q.invuln_t = 0.0
			q.shield = 0.0
			q.take_damage(99999.0)
			print("[game] test: peer=%d downed at t=%.0f downed=%s revives_left=%d" % [q.peer_id, time, q.downed, q.revives_left])
	for p in players.duplicate():
		p.tick(delta)
		if p.has_meta("leave_t"):
			var lt: float = p.get_meta("leave_t") - delta
			p.set_meta("leave_t", lt)
			if lt <= 0.0:
				print("[game] removed bot of left peer %d" % p.peer_id)
				players.erase(p)
				for w in p.weapons:
					w.cleanup()
				p.queue_free()
				if alive_count() == 0:
					_end(false)
	if Net.is_authority():
		_director(delta)
	enemies.update(delta)
	minions.update(delta)
	projectiles.update(delta)
	pickups.update(delta)
	shrines.update(delta)
	_follow_camera(delta)
	if _online:
		_coop_levelups(delta)
		sync.host_step(delta)
	else:
		_check_levelups()
	_stage_flow()
	if not _shot_at.is_empty() and time >= _shot_at[0]:
		test_shot(_shot_name(_shot_at.pop_front()))
	if _quit_at > 0.0:
		_report_t -= delta
		if _report_t <= 0.0:
			_report_t = 30.0
			_print_report()
		if time >= _quit_at:
			_print_report()
			get_tree().quit()


func _process(delta: float) -> void:
	if is_client():
		sync.client_step()
		# 자동 플레이 참가자: 쌓인 스킬 포인트를 방장에게 자동 배분해 달라고 한다
		if local_player != null and local_player.autoplay and local_player.pending_levels > 0:
			_auto_req_t -= delta
			if _auto_req_t <= 0.0:
				_auto_req_t = 1.0
				Net.req_spend.rpc_id(1, "")
	if local_player != null:
		hud.refresh(delta)
	# 배경음악: 판 중에는 일반 곡, 보스가 나오면 보스 곡 (참가자는 보스 체력바로 안다)
	if state == State.RUNNING and not _smoke:
		Music.play("boss" if boss_spawned or not boss_hud.is_empty() else "stage")


# ---------------------------------------------------------------- 점검 모드 (--smoke)

## 직업마다: 고유 스킬 4개와 공용 무기를 최대 레벨로, 패시브 최대, 궁극기 사용, 모든 적 종류 출현.
## 300프레임씩 돌린 뒤 다음 직업. 스크립트 오류는 로그의 SCRIPT ERROR 로 드러난다.
func _smoke_step(delta: float) -> void:
	if _smoke_f <= 0:
		_smoke_i += 1
		for p in players:
			p.queue_free()
		players.clear()
		projectiles.clear_all()
		minions.clear_all()
		for c in projectiles.get_children():
			c.hide()
		local_player = null
		if _smoke_i >= ClassDefs.ORDER.size():
			print("[smoke] done classes=%d enemies=%d" % [ClassDefs.ORDER.size(), EnemyDefs.DEFS.size()])
			get_tree().quit()
			return
		var cls: String = ClassDefs.ORDER[_smoke_i]
		var p := _spawn_player(1, cls)
		p.autoplay = true
		for id: String in Upgrades.WEAPONS:
			var cl: Array = Upgrades.WEAPONS[id].classes
			if cl.is_empty() or cl.has(cls):
				if not p.weapons.any(func(w: Weapon) -> bool: return w.id == id):
					p.add_weapon(id)
		var commons := Upgrades.WEAPONS.values().filter(func(d: Dictionary) -> bool: return d.classes.is_empty()).size()
		if p.weapons.size() != ClassDefs.DEFS[cls].skills.size() + commons:
			push_error("[smoke] %s weapons=%d" % [cls, p.weapons.size()])
		for w in p.weapons:
			w.level = Weapon.MAX_LEVEL
			w.awakened = Upgrades.AWAKEN.has(w.id)
		for id: String in Upgrades.PASSIVES:
			p.passives[id] = Upgrades.PASSIVES[id].get("max", Upgrades.PASSIVE_MAX)
		p.recalc()
		p.ult_charge = 100.0
		p.cast_ult()
		var kinds: Array = EnemyDefs.DEFS.keys()
		for k in kinds.size():
			for n in 3:
				enemies.spawn(kinds[k], p.position + Vector2.RIGHT.rotated(TAU * (k * 3 + n) / (kinds.size() * 3)) * 90.0, 1.0)
		_smoke_f = 300
		print("[smoke] class=%s weapons=%d" % [cls, p.weapons.size()])
	_smoke_f -= 1
	time += delta
	for p in players:
		p.tick(delta)
		p.pending_levels = 0
	if _smoke_f % 100 == 50:
		players[0].ult_charge = 100.0
		players[0].cast_ult()
	if _smoke_f % 100 == 20:
		players[0].blink_cd = 0.0
		if not players[0].blink(Vector2(60, 0)):
			push_error("[smoke] blink failed")
	enemies.update(delta)
	minions.update(delta)
	projectiles.update(delta)
	pickups.update(delta)
	shrines.update(delta)
	if _smoke_f == 150:
		shrines.smoke_test(players[0])
	_follow_camera(delta)
	if enemies.active.size() < 20:
		for k in 10:
			enemies.spawn("skeleton", players[0].position + Vector2.RIGHT.rotated(TAU * k / 10.0) * 120.0, 1.0)


func _follow_camera(_delta: float) -> void:
	if local_player != null:
		camera.position = local_player.position
	props.refresh(camera.get_screen_center_position())


# ---------------------------------------------------------------- 출현 감독 (authority)

func stage_t() -> float:
	return time - stage_start


## 시험 (--potion-test=초, 스테이지 시작부터): 그 시각에 방장이 모두를 체력 50%·물약 1개 이상으로 맞추고,
## 0.5초 뒤 이 컴퓨터의 캐릭터가 물약 버튼을 누른 것처럼 한다 (참가자는 RPC 로 방장에게 간다). 한 번만
func _potion_test_step() -> void:
	if _potion_test < 0.0 or local_player == null:
		return
	if not is_client() and not _potion_test_set and stage_t() >= _potion_test:
		_potion_test_set = true
		for p in players:
			p.hp = p.max_hp * 0.5
			p.potions = maxi(p.potions, 1)
		print("[game] test: potion setup t=%.1f" % stage_t())
	if stage_t() >= _potion_test + 0.5:
		_potion_test = -1.0
		var p := local_player
		print("[game] test: potion press peer=%d potions=%d hp=%.0f/%.0f" % [p.peer_id, p.potions, p.hp, p.max_hp])
		p.potion_request = true
		get_tree().create_timer(1.5).timeout.connect(func() -> void:
			if is_instance_valid(p):
				print("[game] test: potion after peer=%d potions=%d hp=%.0f/%.0f" % [p.peer_id, p.potions, p.hp, p.max_hp]))


## 이번 스테이지 보스가 나왔는지 (나왔고 죽었으면 스테이지 클리어)
var _boss_up := false


## 보스 체력 배율: 4스테이지(예전 20분 판의 보스 시각)를 1로, 앞은 낮게 뒤는 높게
func boss_hp_scale(sn: int) -> float:
	# sn = 칸(rung). 마지막(10) 스테이지 최종 보스는 25% 더 단단하게. 사다리: 어려움 이상은 등급마다 ×1.25 더
	# (보통 10 최종 보스 6.5 < 어려움 1 보스 7.7, 어려움 10 28 < 매우 어려움 1 31)
	var sb := (maxi(sn, 1) - 1) % MAX_STAGE + 1 # 그 칸의 실제 스테이지
	return pow(sn / 4.0, 1.8) * (1.25 if sb >= MAX_STAGE else 1.0) * pow(1.25, (sn - 1) / MAX_STAGE) # 1스테이지 0.08, 2: 0.29, 3: 0.6, 4: 1, 5: 1.5, 10: 6.5


## 이번 스테이지 보스 (시험: --boss=종류)
func boss_kind() -> String:
	if _boss_arg != "":
		return _boss_arg
	return BOSS_ORDER[(stage_no - 1) % BOSS_ORDER.size()]


## 보스 공격 피해 배율: 1스테이지 0.5, 2스테이지 0.75, 그 뒤 1 에 BOSS_HIT 를 곱한다
## (2026-12-08, 사용자: "보스의 공격력이 너무 약하다. 맞아도 체력이 많이 안닳아" → ×1.6)
const BOSS_HIT := 1.6
func boss_dmg_scale() -> float:
	return minf(0.25 + 0.25 * rung(), 1.0) * BOSS_HIT


## 판 시각 t 가 속한 스테이지로 맞춘다 (판 시작, --start 시험)
func _begin_stage_at(t: float) -> void:
	stage_no = int(t / STAGE_LEN) + 1
	stage_start = (stage_no - 1) * STAGE_LEN
	_event_i = 0
	while _event_i < ELITES.size() and float(ELITES[_event_i][0]) <= (t - stage_start) * PACE:
		_event_i += 1
	# 포위 무리는 예전 반 분마다 (30초, 1분 30초 ... 를 PACE 로 줄여서): 엘리트와 겹치지 않게
	var ring := 60.0 / PACE
	_next_ring = stage_start + ring * 0.5 + maxf(ceilf((t - stage_start - ring * 0.5) / ring), 0.0) * ring
	_stage_kills0 = kills
	_boss_up = t - stage_start >= STAGE_LEN
	_mark_stage_base()


## 경기장 안으로 (r: 몸 반지름)
func clamp_arena(pos: Vector2, r := 0.0) -> Vector2:
	return Vector2(clampf(pos.x, ARENA.position.x + r, ARENA.end.x - r), clampf(pos.y, ARENA.position.y + r, ARENA.end.y - r))


const EARLY_RATE := 4.0
const EARLY_ALIVE := 40.0


func _director(delta: float) -> void:
	if _stage_ending or alive_count() == 0:
		return
	var crowd := party_crowd()
	var dr: float = DIFFS[difficulty].rate
	# 1스테이지 덧붙임 (2026-12-10, 사용자: "1 단계는 몹이 너무 안나오는데"): 측정 살아 있는 적 20~35마리,
	# 상한보다 나오는 속도(초당 0.7~3)가 모자랐다. 판 처음에 초당 +2.0, 상한 +40 을 주고 1스테이지 끝까지 0 으로 줄인다
	var early := clampf(1.0 - time / STAGE_LEN, 0.0, 1.0)
	if ladder_rank() > 0:
		early = 0.0
	var vt := vtime()
	var rate := (0.7 + EARLY_RATE * early + vt / 45.0 + maxf(vt - 180.0, 0.0) / 60.0) * crowd * dr
	# 살아 있는 적은 ALIVE_CAP 까지만. 넘는 몫은 체력·보상으로 옮긴다 (맨 위 설명)
	var want := minf(40.0 + EARLY_ALIVE * early + vt * 0.8, 550.0) * crowd * dr
	_overflow = maxf(want / ALIVE_CAP, 1.0)
	rate /= _overflow
	# 스테이지 처음 90초는 상한이 40% → 100% 로 오른다 (정비 뒤 숨 돌릴 틈)
	var ramp := clampf((0.75 if stage_no == 1 else 0.4) + stage_t() * PACE / 150.0, 0.4, 1.0) # 1스테이지는 정비 뒤가 아니라 처음부터 붐빈다
	var max_alive := int(minf(want, ALIVE_CAP) * ramp * (BOSS_FIGHT_CAP if _boss_up else 1.0))
	_spawn_acc += rate * delta
	while _spawn_acc >= 1.0:
		_spawn_acc -= 1.0
		if enemies.active.size() >= max_alive:
			_spawn_acc = 0.0
			break
		_spawn_one(_pick_kind(), _spawn_pos())
	var st := stage_t()
	if time >= _next_ring:
		_next_ring += 60.0 / PACE
		var count := mini(8 + 2 * mini(rung(), 15), int(ALIVE_CAP) + 10 - enemies.active.size())
		if count >= 4:
			for k in count:
				_spawn_one(stage.ring_kind, _ring_pos(TAU * k / count, 0.85))
			hud.toast(Loc.t("박쥐 떼가 몰려옵니다!"))
	# 엘리트: 1·2·3·4분. 보스 스테이지는 4분에 보스
	while _event_i < ELITES.size() and st * PACE >= float(ELITES[_event_i][0]):
		var kind: String = ELITES[_event_i][1]
		if stage_no == 1 and kind == "knight_elite":
			kind = "gargoyle_alpha" # 암흑 기사 대장은 2스테이지부터 (예전 판에서도 10분에 처음)
		var count := 1 + mini((rung() - 1) / 3, 2)
		_event_i += 1
		for k in count:
			var at := _ring_pos(GameRng.rng.randf() * TAU, 0.7)
			_spawn_one(kind, at)
			fx.play("cel_portal", at, 1.3, Color(1.2, 1.1, 1.4), 10.0, false, 0.0, 18.0)
		hud.toast(Loc.f("엘리트 등장: %s%s", [EnemyDefs.DEFS[kind].name, " ×%d" % count if count > 1 else ""]))
		print("[game] event %s x%d stage=%d t=%.0f" % [kind, count, stage_no, time])
		fx.shake(5.0)
	# 5분: 보스
	if not _boss_up and st >= STAGE_LEN:
		_boss_up = true
		var bk := boss_kind()
		var at := _ring_pos(GameRng.rng.randf() * TAU, 0.6)
		_spawn_one(bk, at)
		fx.play("cel_portal", at, 1.3, Color(1.2, 1.1, 1.4), 10.0, false, 0.0, 18.0)
		hud.toast(Loc.f("보스 %s 등장! 쓰러뜨려야 다음 스테이지로", EnemyDefs.DEFS[bk].name))
		_boss_t0 = time
		_boss_name = String(EnemyDefs.DEFS[bk].name)
		boss_spawned = true
		fx.sfx(Vector2.INF, "boss")
		print("[game] boss spawn stage=%d t=%.0f" % [stage_no, time])
		fx.shake(5.0)


## 정화(사제)가 적 투사체를 지울 때 부른다. 적 투사체는 EnemyManager 가 관리한다.
func clear_enemy_shots(pos: Vector2, r: float) -> void:
	if enemies.has_method("clear_shots"):
		enemies.clear_shots(pos, r)


## 적 체력 배율: 시간 × 협동 보정 × 난이도 × 상한 보정
var hp_grow := 300.0 # 적 체력이 1배씩 더 느는 데 걸리는 초 (시험: --hpgrow=). 레벨이 느려져 150 → 300


func _hp_mult() -> float:
	return (1.0 + vtime() / hp_grow) * party_tough() * DIFFS[difficulty].hp * pow(_overflow, OVERFLOW_HP) * stage_hp() * MOB_HP


func _spawn_one(kind: String, pos: Vector2) -> void:
	var m := _hp_mult()
	var def: Dictionary = EnemyDefs.DEFS[kind]
	if def.get("boss", false):
		m = party_hp_n(true) * DIFFS[difficulty].hp * boss_hp_scale(rung()) * rank_hp()
	elif def.get("elite", false):
		m = party_hp_n() * DIFFS[difficulty].hp * (0.6 + vtime() / 600.0) * stage_hp() * ELITE_HP
	enemies.spawn(kind, clamp_arena(pos, 8.0), m)


## 적 구성: 1~4스테이지는 예전 20분 표를 5분씩 따라가고, 5스테이지부터는 마지막 구간(15~20분) 구성
func _pick_kind() -> String:
	# 사다리: 어려움 이상은 늘 마지막 구성(암흑 기사 분대 등). 측정(기사 Lv 39, 짝 시드): 실제 스테이지 구성을 따르면
	# 어려움 1 이 박쥐·그림자라 받는 피해가 보통 10 의 절반(1150 vs 2000/분)이었다
	var mt := minf(rung() - 1, 3) * 300.0 + minf(stage_t() * PACE, 299.0) # stage.spawns 는 예전 5분 스테이지 초
	var total := 0.0
	var cand: Array = []
	# 6스테이지부터 원거리 적 몫을 늘린다 (스테이지마다 +25%: 10스테이지 2.25배)
	var rk := 1.0 + 0.25 * maxi(mini(rung(), MAX_STAGE) - 5, 0)
	for s: Array in stage.spawns:
		if mt >= s[0] and mt < s[1]:
			var w: float = s[3] * (rk if EnemyDefs.DEFS[s[2]].has("ranged") else 1.0)
			cand.append([s[0], s[1], s[2], w])
			total += w
	var r := GameRng.rng.randf() * total
	for s: Array in cand:
		r -= s[3]
		if r <= 0.0:
			return s[2]
	return cand[cand.size() - 1][2]


## 플레이어 둘레 (포위 무리, 엘리트). 경기장 밖이면 안으로 당긴다
func _ring_pos(angle: float, k := 1.0) -> Vector2:
	var alive: Array[Player] = []
	for p in players:
		if p.alive:
			alive.append(p)
	var center: Vector2 = alive[GameRng.rng.randi() % alive.size()].position
	return clamp_arena(center + Vector2(cos(angle) * SPAWN_RX * k, sin(angle) * SPAWN_RY * k), 12.0)


## 일반 출현 위치: 경기장 안에서 모든 플레이어 화면 밖인 곳. 못 찾으면 가장 덜 보이는 곳
func _spawn_pos() -> Vector2:
	var r := ARENA.grow(-16.0)
	var best := Vector2.ZERO
	var best_s := -INF
	for k in 12:
		var c := Vector2(r.position.x + GameRng.rng.randf() * r.size.x, r.position.y + GameRng.rng.randf() * r.size.y)
		var sc := INF
		for p in players:
			if not p.alive:
				continue
			var o := (c - p.position).abs() - _view_half(p)
			sc = minf(sc, maxf(o.x, o.y))
		if sc > 0.0:
			return c
		if sc > best_s:
			best_s = sc
			best = c
	return best


## 그 플레이어 화면의 반너비·반높이 (+여유)
func _view_half(p: Player) -> Vector2:
	var v := Vector2(320.0, 180.0)
	if p == local_player and get_viewport() != null:
		v = get_viewport().get_visible_rect().size * 0.5
	elif sync != null:
		v = sync._views.get(p.peer_id, v)
	return v + Vector2(16.0, 16.0)


# ---------------------------------------------------------------- 스테이지 클리어와 정비 (authority)

func _boss_alive() -> bool:
	for e: EnemyManager.Enemy in enemies.active:
		if e.alive and e.def.get("boss", false):
			return true
	return false


## 5분에 나온 보스를 쓰러뜨리면 적을 치우고, 남은 레벨업을 다 고르면 정비를 연다
func _stage_flow() -> void:
	if state != State.RUNNING or is_client() or _smoke:
		return
	if _pre_start:
		for p in players:
			if p.autoplay and p.pending_levels > 0 and p.alive: # 사람은 포인트를 남겨도 된다 (스킬 트리는 언제든 K)
				return
		# 정비를 거쳐 이 스테이지로 들어간다 (_next_stage 가 stage_no 를 하나 올린다)
		_pre_start = false
		stage_no -= 1
		_open_shop(true)
		return
	if not _stage_ending:
		if not _boss_up or _boss_alive():
			return
		_stage_ending = true
		enemies.clear_all()
		pickups.collect_all()
		for p in players:
			if p.downed or not p.alive:
				p.revive(0.5)
		_clear_t = time
		_clear_hold_ms = Time.get_ticks_msec() + (0 if _autoplay and not _manual_shop else 2300)
		var sub := (Loc.f("%s 처치 · %s", [_boss_name, _mmss(time - _boss_t0)])) if _boss_t0 >= 0.0 else ""
		# 새 별 (이 스테이지를 처음 이 난이도로 깸)
		if not Save.disabled and difficulty + 1 > Save.stage_stars(stage_no):
			sub += ("  ·  " if sub != "" else "") + Loc.f("%s %s 깸", ["★".repeat(difficulty + 1), DIFFS[difficulty].name])
			# 사다리: 보통 10 → 어려움 1, 어려움 n → 어려움 n+1 (마지막이면 매우 어려움 1), 매우 어려움 n → n+1
			if difficulty >= 1 and stage_no >= MAX_STAGE and difficulty + 1 < DIFFS.size():
				sub += Loc.f(" · %s 1스테이지 열림", DIFFS[difficulty + 1].name)
			elif difficulty >= 2 and stage_no < MAX_STAGE:
				sub += Loc.f(" · %s %d스테이지 열림", [DIFFS[difficulty].name, stage_no + 1])
		var head := (Loc.f("%d스테이지 완주!", stage_no)) if stage_no >= MAX_STAGE else (Loc.f("스테이지 %d 클리어!", stage_no))
		if hud.has_method("stage_banner"):
			hud.stage_banner(head, sub)
		else:
			hud.toast(head)
		Save.record_stage_time(stage_no, _clear_t - _stage_t0)
		Save.record_stage_clear(stage_no, difficulty)
		fx.sfx(Vector2.INF, "levelup")
		fx.shake(4.0)
		print("[game] stage %d clear t=%.0f kills=%d lv=%s hp=%s" % [stage_no, time, kills - _stage_kills0,
			str(players.map(func(q: Player) -> int: return q.level)), str(players.map(func(q: Player) -> int: return int(q.min_hp_ratio * 100.0)))])
		return
	if Time.get_ticks_msec() < _clear_hold_ms:
		return
	if stage_no >= MAX_STAGE:
		# 마지막 스테이지: 정비 대신 완주 (남은 레벨업은 고를 필요 없다)
		_end(true)
		return
	for p in players:
		if p.autoplay and p.pending_levels > 0 and p.alive:
			return
	if skill_ui.is_open():
		skill_ui.close()
	_open_shop()


## pre: 혼자 중간 스테이지부터 시작할 때 첫 정비 (보상 없이, 건너뛴 스테이지 금화로 장비만 산다)
func _open_shop(pre := false) -> void:
	state = State.SHOP
	_stage_ending = false
	var bonus := 0 if pre else Equipment.stage_clear_gold(rung(), party_size())
	for p in players:
		p.add_gold(bonus)
		# 판 안 상점 없음 (2026-12-10, 사용자: "판 안의 상점은 필요 없다"). 체력 물약은 스테이지를 깨면 +1
		var pot := ""
		if not pre and p.potions < Player.POTION_MAX:
			p.potions += 1
			pot = Loc.f("체력 물약 +1 (%d/%d)", [p.potions, Player.POTION_MAX])
		_shop[p.peer_id] = {"offers": [], "rerolls": 0, "ready": false,
			"msg": pot, "result": {} if pre else _stage_result_for(p, bonus)}
	var line := "" if pre else _grant_stage_rewards()
	if pre:
		for p in players:
			_shop[p.peer_id].msg = Loc.f("%d스테이지부터 시작: 장비와 스킬을 정비하세요", (stage_no + 1))
			_shop[p.peer_id].pre = true
	if line != "" and _shop.has(local_player.peer_id):
		_shop[local_player.peer_id].msg += "   " + line
	if not _last_loot.is_empty() and _shop.has(local_player.peer_id):
		_shop[local_player.peer_id].msg += Loc.f("   보스 전리품 [%s] %s %s", [Equipment.tier_name(Equipment.tier_of(_last_loot)), str(_last_loot.get("name", "?")),
			Loc.t("우편함에 있음 (가방 가득)") if bool(_last_loot.get("_mailed", false)) else Loc.t("가방에 있음")])
		_last_loot = {}
	for p in players:
		if (p.autoplay and not (_manual_shop and p == local_player)) or p.has_meta("leave_t"):
			_bot_shop(p)
	print("[game] shop open stage=%d bonus=%d gold=%s" % [stage_no, bonus, str(players.map(func(q: Player) -> int: return q.gold))])
	_push_shop()
	_check_shop_ready()


## 정비 상태를 각 플레이어 화면에 (방장은 자기 화면, 참가자는 RPC)
func _push_shop() -> void:
	if state != State.SHOP:
		return
	for p in players:
		var st := _shop_state_for(p)
		if p == local_player:
			_sync_bag(st)
			if armory.is_open():
				armory.update_run(st.equip)
			_maybe_show_result(st)
			if tree_ui == null or not tree_ui.is_open():
				if shop_ui.is_open():
					shop_ui.update_state(st)
				else:
					shop_ui.open(st)
		elif _online and not p.has_meta("leave_t") and p.peer_id != 1:
			Net.shop_state.rpc_id(p.peer_id, st) # 시험 봇(방장이 대신 고름)에게도 보내 화면·보상 경로를 시험한다


func _shop_state_for(p: Player) -> Dictionary:
	var sh: Dictionary = _shop.get(p.peer_id, {})
	var party: Array = []
	if _online:
		for q in players:
			var nm: String = Net.session.get("roster", {}).get(q.peer_id, {}).get("name", "P?")
			if q == p:
				nm += Loc.t(" (나)")
			party.append({"name": nm, "class_name": q.cdef.name, "ready": _shop.get(q.peer_id, {}).get("ready", false)})
	return {
		"stage": stage_no, "next_stage": stage_no + 1, "gold": p.gold, "earned": p.gold_earned,
		"offers": sh.get("offers", []), "equip": p.equip.duplicate(),
		"bought": sh.get("bought", []), "sold": sh.get("sold", []), "result": sh.get("result", {}),
		"potions": p.potions, "potion_max": Player.POTION_MAX,
		"stats_text": _stats_text(p), "party": party, "my_ready": sh.get("ready", false), "msg": sh.get("msg", ""),
		"pre": sh.get("pre", false), "hero": p.to_hero(),
	}


func _stats_text(p: Player) -> String:
	var eq := Equipment.describe_mods(Equipment.mods_of(p.equip))
	var pw := Power.of_player(p)
	return Loc.f("Lv %d  전투력 %s  공격력 %s  방어력 %s  체력 %d  치명타 %d%%%s", [p.level, Power.fmt(int(pw.power)),
		Power.fmt(int(pw.atk)), Power.fmt(int(pw.def)), int(p.max_hp), int(p.crit_chance() * 100.0),
		(Loc.t("\n장비: ") + eq) if eq != "" else ""])


## 정비 화면의 버튼 (참가자는 방장에게 보낸다)
func _shop_action(kind: String, arg: Variant) -> void:
	if is_client():
		Net.shop_act.rpc_id(1, kind, arg)
		return
	_do_shop(local_player, kind, arg)


func on_remote_shop(id: int, kind: String, arg: Variant) -> void:
	var p := player_by_peer(id)
	if p != null:
		_do_shop(p, kind, arg)


func _do_shop(p: Player, kind: String, arg: Variant) -> void:
	if state != State.SHOP or not _shop.has(p.peer_id):
		return
	var sh: Dictionary = _shop[p.peer_id]
	match kind:
		"wear":
			# 가방에 있던 장비로 갈아입기 (참가자 가방은 그 사람 컴퓨터에 있으므로 아이템을 받아 기반+등급으로 다시 만든다)
			# arg 에 "_to" (칸 이름)가 있으면 그 칸에 (반지 1·2 고르기)
			var it := Equipment.rebuild(arg)
			var to := str(arg.get("_to", "")) if arg is Dictionary else ""
			if not it.is_empty() and Equipment.wear(p.equip, it, to) != "":
				p.refresh_mods()
				sh.msg = Loc.f("%s 장착", it.name)
		"unwear":
			var slot := String(arg)
			if p.equip.has(slot):
				sh.msg = Loc.f("%s 벗음 (가방에 있음)", p.equip[slot].name)
				p.equip.erase(slot)
				p.refresh_mods()
		"loadout":
			if arg is Dictionary:
				var nodes: Variant = arg.get("nodes", [])
				var sanct: Variant = arg.get("sanct", {})
				# 성장 트리는 스킬 포인트로 산다: 남은 포인트 + 노드 값이 그대로여야 받는다 (포인트를 부풀리지 못하게)
				var np := int(arg.get("pending", p.pending_levels))
				var keep := np >= 0 and nodes is Array and np + Meta.spent(p.class_id, nodes) == p.pending_levels + Meta.spent(p.class_id, p.talents)
				if keep and sanct is Dictionary and Meta.valid_nodes(p.class_id, nodes, 999) and Meta.valid_sanct(sanct):
					p.talents = Array(nodes).duplicate()
					p.sanct_lo = Dictionary(sanct).duplicate()
					p.pending_levels = np
					p.refresh_mods(Meta.mods_for(p.class_id, {"nodes": nodes, "sanct": sanct}))
					sh.msg = Loc.t("스킬트리를 적용했습니다")
					print("[meta] peer=%d loadout updated nodes=%s" % [p.peer_id, str(nodes)])
				else:
					print("[meta] peer=%d sent invalid loadout, ignored" % p.peer_id)
		"ready":
			sh.ready = not sh.ready
	_push_shop()
	_check_shop_ready()


## 자동 조작(시험·나간 사람): 바로 준비 (판 안 상점은 없다)
func _bot_shop(p: Player) -> void:
	_shop[p.peer_id].ready = true


## 정비 상태를 내 가방(저장)에 맞춘다: 산 것은 넣고, 판 것은 빼고, 장착은 지금 판 그대로
func _sync_bag(st: Dictionary) -> void:
	if _smoke:
		return
	Save.sync_run(Array(st.get("bought", [])), Array(st.get("sold", [])), st.get("equip", {}) if st.get("equip", {}) is Dictionary else {}, local_player.class_id if local_player != null else "")


func _check_shop_ready() -> void:
	if state != State.SHOP:
		return
	for p in players:
		if not p.has_meta("leave_t") and not _shop.get(p.peer_id, {}).get("ready", false):
			return
	_next_stage()


func _next_stage() -> void:
	stage_no += 1
	stage_start = time
	_event_i = 0
	_next_ring = stage_start + 30.0 / PACE
	_stage_kills0 = kills
	_mark_stage_base()
	_stage_ending = false
	boss_spawned = false
	_boss_up = false
	_shop.clear()
	for p in players:
		if p.has_meta("leave_t"):
			continue
		if not p.alive or p.downed:
			p.revive(1.0)
		p.hp = p.max_hp
	_close_bag()
	shop_ui.close()
	if tree_ui != null and tree_ui.is_open():
		tree_ui.close_ui()
	if _online:
		Net.shop_close.rpc()
	state = State.RUNNING
	hud.toast((Loc.t("마지막 스테이지 %d!  3분에 최종 보스") if stage_no >= MAX_STAGE else Loc.t("스테이지 %d 시작!  3분에 보스")) % stage_no)
	print("[game] stage %d start t=%.0f" % [stage_no, time])


## 시험: 정비 화면이 열리면 남은 --shot-at 하나를 1.5초 뒤 찍는다 (결과 화면은 엔터 두 번으로 넘긴다)
func _shop_shot() -> void:
	if _shot_at.is_empty():
		return
	var t := float(_shot_at.pop_front())
	get_tree().create_timer(0.8, true).timeout.connect(func() -> void:
		if result_ui != null and result_ui.is_open():
			for k in [KEY_ENTER, KEY_ENTER]:
				for pr in [true, false]:
					var e := InputEventKey.new()
					e.keycode = k
					e.physical_keycode = k
					e.pressed = pr
					Input.parse_input_event(e)
		get_tree().create_timer(1.2, true).timeout.connect(func() -> void: test_shot(_shot_name(t))))


## 참가자: 방장이 보낸 정비 상태
func on_shop_state(st: Dictionary) -> void:
	if state == State.OVER:
		return
	if state != State.SHOP:
		_shop_shot()
		print("[game] client shop open stage=%d gold=%d offers=%d" % [int(st.get("stage", 0)), int(st.get("gold", 0)), Array(st.get("offers", [])).size()])
	state = State.SHOP
	if local_player != null:
		local_player.gold = int(st.get("gold", local_player.gold))
		local_player.gold_earned = int(st.get("earned", local_player.gold_earned))
		local_player.potions = int(st.get("potions", local_player.potions))
	if st.get("hero", {}) is Dictionary:
		on_hero_sync(st.get("hero", {}))
	if st.get("pre", false):
		# 중간 시작 첫 정비: 건너뛴 스테이지는 보상이 없다 (보정으로 받은 금화도 판 보상 계산에서 뺀다)
		_granted_gold = int(st.get("earned", _granted_gold))
	elif int(st.get("stage", 0)) != _granted_stage:
		var line := _grant_stage_rewards(int(st.get("stage", 0)))
		if line != "":
			st.msg = String(st.get("msg", "")) + "   " + line
		var r: Variant = st.get("result", {})
		if r is Dictionary and int(r.get("stage", 0)) > 0:
			Save.record_stage_time(int(r.stage), float(r.get("stage_time", 0.0)))
			Save.record_stage_clear(int(r.stage), difficulty)
	_shop_state = st
	_sync_bag(st)
	if armory.is_open():
		armory.update_run(st.get("equip", {}))
	if tree_ui != null and tree_ui.is_open():
		return
	if shop_ui.is_open():
		shop_ui.update_state(st)
	else:
		shop_ui.open(st)
	_maybe_show_result(st)


## 보스 전리품을 내 가방에 넣고 알린다
var _last_loot := {} # 이번 스테이지 보스 전리품 (정비 화면 안내 줄에도 적는다)


func on_boss_loot(item: Dictionary) -> void:
	var it := Save.add_loot(item, local_player.class_id if local_player != null else "")
	if it.is_empty():
		return
	var t := Equipment.tier_of(it)
	# 토스트는 방장 것이 참가자에게도 가고 클리어 띠에 묻혀 안 보여서, 내 화면에만 큰 전리품 카드를 띄운다
	# (2026-12-09, 사용자: "보스몹을 잡았는데 아이템은 안 나왔어?")
	hud.loot_show(it, Save.last_loot_mailed)
	_last_loot = it.duplicate()
	_last_loot["_mailed"] = Save.last_loot_mailed
	print("[loot] boss item tier=%d base=%s" % [t, str(it.get("base", ""))])


func on_shop_close() -> void:
	print("[game] client shop close")
	_close_bag()
	shop_ui.close()
	if tree_ui != null and tree_ui.is_open():
		tree_ui.close_ui()
	if state == State.SHOP:
		state = State.RUNNING


## 정비 중 가방: 저장된 장비로 갈아입기 (방장이 판정, 결과는 정비 상태로 돌아와 가방에도 맞춰진다)
func _open_bag() -> void:
	if state != State.SHOP or armory.is_open():
		return
	var eq: Variant = _shop_state.get("equip", {}) if is_client() else (local_player.equip if local_player != null else {})
	shop_ui.input_enabled = false
	armory.open_run(eq if eq is Dictionary else {})


func _close_bag() -> void:
	if armory != null and armory.is_open():
		armory.close_ui()


## 정비 중 스킬트리: 판 안 K 스킬 트리와 같은 화면 (스킬·특성 탭)
func _open_tree() -> void:
	open_tree()


## (예전) 정비 중 메뉴 '성장' 화면. 지금은 쓰지 않는다
func _open_meta_tree() -> void:
	if tree_ui == null:
		tree_ui = MetaUi.new()
		add_child(tree_ui)
		tree_ui.closed.connect(_on_tree_closed)
	_close_bag()
	shop_ui.close()
	# 성장 트리는 캐릭터 스킬 포인트를 쓰므로 지금 캐릭터를 저장에 먼저 적어 둔다 (참가자는 방장이 보낸 것)
	if is_client():
		if _shop_state.get("hero") is Dictionary:
			Save.put_hero(local_player.class_id, _shop_state.hero)
	else:
		_save_hero()
	tree_ui.open_ui(1 + maxi(ClassDefs.ORDER.find(local_player.class_id), 0))


func _on_tree_closed() -> void:
	if state != State.SHOP or local_player == null:
		return
	var lo := Save.loadout(local_player.class_id)
	_shop_action("loadout", lo)
	if is_client():
		if not _shop_state.is_empty():
			shop_ui.open(_shop_state)
	else:
		_push_shop()


## 판 시작 몇 초 뒤: 들고 온 성장(성소·스킬트리·장비)을 한 줄로 알린다 (산 것이 들어갔는지 보이게)
func _show_growth() -> void:
	if Save.disabled or _smoke or local_player == null:
		return
	var cls := local_player.class_id
	var lo := Save.loadout(cls)
	var md := Meta.mods_for(cls, {"nodes": [], "sanct": lo.get("sanct", {})})
	var sp: Array[String] = []
	var d := Equipment.describe_mods(md)
	if d != "":
		sp.append(d)
	if int(md.get("revive", 0)) > 0:
		sp.append(Loc.f("부활 %d번", int(md.revive)))
	var parts: Array[String] = []
	if not sp.is_empty():
		parts.append(Loc.t("성소: ") + "  ".join(sp))
	var more: Array[String] = []
	if not Array(lo.get("nodes", [])).is_empty():
		more.append(Loc.f("스킬트리 %d칸", Array(lo.get("nodes", [])).size()))
	if not Dictionary(lo.get("equip", {})).is_empty():
		more.append(Loc.f("장비 %d개", Dictionary(lo.get("equip", {})).size()))
	if not more.is_empty():
		parts.append(" · ".join(more) + Loc.t(" 적용"))
	if parts.is_empty():
		return
	await get_tree().create_timer(2.6).timeout
	if is_instance_valid(hud) and state == State.RUNNING:
		# 내 것만: 방장 토스트는 참가자에게도 보내지므로 잠깐 끊고 띄운다
		var keep := sync
		sync = null
		hud.toast("\n".join(parts))
		sync = keep


## 스테이지 시작 때 사람마다 값을 적어 둔다 (결과 화면의 '이번 스테이지' 몫)
func _mark_stage_base() -> void:
	_stage_t0 = time
	_boss_t0 = -1.0
	_stage_base.clear()
	for p in players:
		_stage_base[p.peer_id] = {"gold": p.gold_earned, "level": p.level, "dmg": p.dmg_taken, "downs": p.downs, "xp": p.xp}


static func _mmss(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


## 방장이 사람마다 만드는 전투 결과 (보상 몫은 각자 컴퓨터에서 채운다)
func _stage_result_for(p: Player, bonus: int) -> Dictionary:
	var b: Dictionary = _stage_base.get(p.peer_id, {"gold": 0, "level": 1, "dmg": 0.0, "downs": 0})
	var party: Array = []
	if _online:
		for q in players:
			var qb: Dictionary = _stage_base.get(q.peer_id, {"downs": 0})
			party.append({"name": String(Net.session.get("roster", {}).get(q.peer_id, {}).get("name", "P?")),
				"class_name": q.cdef.name, "level": q.level, "downs": q.downs - int(qb.get("downs", 0)), "me": q == p})
	return {
		"stage": stage_no, "stage_time": _clear_t - _stage_t0, "boss_name": _boss_name,
		"boss_ttk": (_clear_t - _boss_t0) if _boss_t0 >= 0.0 else 0.0,
		"kills": kills - _stage_kills0, "gold": p.gold_earned - int(b.gold), "bonus_gold": bonus,
		"level": p.level, "levels_gained": p.level - int(b.level), "dmg_taken": int(p.dmg_taken - float(b.dmg)),
		"downs": p.downs - int(b.downs), "class_name": p.cdef.name, "party": party,
		# 캐릭터 경험치 막대 (2026-12-10: 예전 직업 숙련 막대 대신)
		"hxp0": int(b.get("xp", 0)), "hxp": p.xp, "hxp_need": p.xp_next,
	}


## 정비가 열릴 때 한 번: 결과 화면을 먼저 띄운다 (닫으면 정비 화면을 쓸 수 있다)
func _maybe_show_result(st: Dictionary) -> void:
	var r: Variant = st.get("result", {})
	if not r is Dictionary or (r as Dictionary).is_empty():
		return
	var sn := int(st.get("stage", 0))
	if sn == _result_shown or local_player == null:
		return
	_result_shown = sn
	if local_player.autoplay and not _manual_shop:
		return
	if result_ui == null:
		var scr: Script = load("res://scripts/ui/stage_result.gd")
		if scr == null:
			return
		result_ui = scr.new()
		add_child(result_ui)
		result_ui.done.connect(func() -> void: shop_ui.input_enabled = true)
	var res: Dictionary = (r as Dictionary).duplicate(true)
	if not Save.disabled:
		res.coins = _stage_grant[0]
		res.coins_total = int(Save.data.coins)
		res.best_stage_new = _stage_best_new
	# 아래 막대 = 캐릭터 레벨·경험치 (예전 직업 숙련 대신, 2026-12-10)
	res.class_lv = int(res.get("level", local_player.level))
	res.class_lv_from = res.class_lv - int(res.get("levels_gained", 0))
	res.class_xp = int(res.get("hxp", local_player.xp))
	res.class_need = int(res.get("hxp_need", local_player.xp_next))
	res.xp = maxi(res.class_xp - int(res.get("hxp0", 0)), 0) if res.class_lv_from == res.class_lv else 0
	shop_ui.input_enabled = false
	result_ui.open(res)


## 직업 숙련·해골 금화를 스테이지마다 나눠 받는다 (새 포인트로 정비 때 스킬트리를 찍을 수 있게)
var _granted_stage := 0
var _granted_t := 0.0
var _granted_kills := 0
var _granted_gold := 0
## 이번 판에 받은 보상 합계 (스테이지마다 나눠 받은 것까지) 와 시작 때 직업 레벨
var _run_coins := 0
var _run_xp := 0
var _run_lv0 := -1


## 받은 보상을 판 합계에 더한다 (Save.grant 를 부른 직후)
func _add_run_reward(line: String) -> String:
	if line != "":
		_run_coins += int(Save.last_grant[0])
		_run_xp += int(Save.last_grant[1])
	return line


## 결과 화면용: 이번 판에 받은 것 (죽어도 모두 저장됨)
func _reward_summary() -> String:
	if Save.disabled or local_player == null:
		return ""
	var id := local_player.class_id
	var s := Loc.f("── 이번 판 보상 (저장됨) ──\n해골 금화 +%d   (보유 %d)\n%s  Lv %d  (%d / %d)", [
		_run_coins, int(Save.data.coins), ClassDefs.DEFS[id].name, local_player.level, local_player.xp, local_player.xp_next])
	if local_player.pending_levels > 0:
		s += Loc.f("\n남은 스킬 포인트 %d · 메뉴 '성장'이나 게임 중 K 스킬 트리에서 찍으세요", local_player.pending_levels)
	return s


func _grant_stage_rewards(st_no := -1) -> String:
	if local_player == null or _smoke:
		return ""
	if st_no < 0:
		st_no = stage_no
	_granted_stage = st_no
	var dt := time - _granted_t
	var dk := kills - _granted_kills
	var dg := local_player.gold_earned - _granted_gold
	_granted_t = time
	_granted_kills = kills
	_granted_gold = local_player.gold_earned
	if _run_lv0 < 0:
		_run_lv0 = int(Save.cls(local_player.class_id).level)
	var lv_from := int(Save.cls(local_player.class_id).level)
	_stage_best_new = not Save.disabled and st_no > int(Save.data.stats.get("best_stage", 0))
	_save_hero()
	var line := _add_run_reward(Save.grant(local_player.class_id, dt * PACE, roundi(dk * PACE), dg, false, false, time - _run_t0, st_no, DIFFS[difficulty].xp))
	_stage_grant = [int(Save.last_grant[0]), int(Save.last_grant[1]), lv_from] if line != "" else [0, 0, lv_from]
	return line


# ---------------------------------------------------------------- 처치, 드롭

## 이미 깬 판인지: 이 스테이지를 지금 난이도 이상으로 깬 별이 있으면 (협동은 방장 별, 모든 기기가 같은 답을 내게).
## 깬 판에서는 보물 상자(스킬 포인트 +1 · 금화 +20 · 각성)를 떨구지 않는다
## (2026-12-12 사용자: "깬판에서는 더이상 스킬 상자를 안줘야 겠다": 같은 판을 되풀이해 스킬 포인트를 모으지 못하게).
## 판 안에서 처음 깬 스테이지는 다음에 다시 할 때부터 깬 판이 된다 (보스 상자는 클리어 기록 전에 떨어진다)
func stage_was_cleared() -> bool:
	# 매우 어려움 10 도 깬 뒤에는 상자 없음 (2026-12-12 사용자: "매우 어려움 10에서는 계속 드롭되게 하자" 였다가
	# "매우어려움 10단계도 상자 중복으로 안나오게 해줘")
	if _test_chests:
		return false
	var stars: Array = Net.lobby.get("stars", []) if _online else Save.all_stars()
	return stage_no >= 1 and stage_no <= stars.size() and int(stars[stage_no - 1]) >= difficulty + 1


func _on_enemy_killed(pos: Vector2, kind: String, xp: int, elite: bool) -> void:
	kills += 1
	for p in players:
		p.on_kill()
	var def: Dictionary = EnemyDefs.DEFS[kind]
	if def.get("boss", false):
		print("[game] boss killed stage=%d t=%.0f" % [stage_no, time])
		fx.shake(8.0)
		boss_spawned = false
		hud.toast(Loc.f("%s 처치!", def.name))
		for p in players:
			p.add_gold(50 + 10 * rung())
			# 보스 전리품: 사람마다 영웅 이상 장비 하나 (AI 동료는 받지 않음)
			# 판 난수(GameRng)를 건드리지 않게 따로 굴린다 (협동 동기화·시드 재현 유지)
			var remote := _online and not p.has_meta("leave_t") and p.peer_id in multiplayer.get_peers()
			if p != local_player and not remote:
				continue
			var lr := RandomNumberGenerator.new()
			lr.seed = hash([GameRng.run_seed, stage_no, p.peer_id, kills])
			var loot := Equipment.boss_loot(rung(), lr, p.level, p.class_id)
			if loot.is_empty():
				continue
			if p == local_player:
				on_boss_loot(loot)
			else:
				Net.boss_loot.rpc_id(p.peer_id, loot)
		if not stage_was_cleared():
			pickups.drop("chest", pos)
		for k in 12:
			pickups.drop("xp", pos + Vector2.RIGHT.rotated(TAU * k / 12.0) * 24.0, 40)
		return
	if elite or def.get("chest", false):
		var chest := not stage_was_cleared()
		if chest:
			pickups.drop("chest", pos)
		var gems := 8 if elite else 3
		for k in gems:
			pickups.drop("xp", pos + Vector2.RIGHT.rotated(TAU * k / gems) * 18.0, 25 if elite else 10)
		hud.toast(Loc.f("%s 처치! 보물 상자를 여세요", def.name) if chest else Loc.f("%s 처치!", def.name))
		print("[game] %s killed t=%.0f" % [kind, time])
		fx.shake(6.0 if elite else 3.0)
		return
	# 적이 적은 몫(_overflow, 짧아진 스테이지 PACE)만큼 보석과 드롭을 키운다
	if xp > 0:
		pickups.drop("xp", pos, maxi(1, roundi(xp * _overflow * PACE)))
	var r := GameRng.rng.randf() / (_overflow * PACE)
	if r < 0.006:
		pickups.drop("potion", pos)
	elif r < 0.009:
		pickups.drop("magnet", pos)
	elif r < 0.03:
		pickups.drop("coin", pos, 1)


var _xp_frac := 0.0


## 협동 경험치 (2026-12-12 사용자: "협동 모드일때 경험치 1.5배 적용하자"): 사람이 둘 이상인 온라인 판의 보석 경험치 ×1.5.
## AI 파티원만 데리고 하는 혼자 판은 해당 없음. 사냥터 감쇠(zone_xp_mult)·난이도 배율과는 곱해진다
const COOP_XP := 1.5


func is_coop() -> bool:
	if not _online:
		return false
	var n := 0
	for p in players:
		if p.follow == null and not p.has_meta("leave_t"):
			n += 1
	return n >= 2


func give_party_xp(v: int) -> void:
	# 압축하면 무기 성장(실제 시간)이 판 시계를 못 따라가므로 경험치를 조금 더 준다
	# 소수점은 모아 두었다가 준다 (작은 보석 값이 반올림으로 사라지거나 부풀지 않게)
	_xp_frac += v * XP_RATE * (fast * 1.3 if fast > 1.0 else 1.0) / party_xp() * (COOP_XP if is_coop() else 1.0)
	var amount := int(_xp_frac)
	_xp_frac -= amount
	if amount <= 0:
		return
	for p in players:
		p.add_xp(amount)


func open_chest(p: Player) -> void:
	fx.play("cel_chest", p.position, 1.2, Color(1.4, 1.3, 1.1), 12.0, true, 0.0, 14.0)
	var aw_w := Upgrades.awaken_candidate(p)
	if aw_w != null:
		aw_w.awakened = true
		var a: Dictionary = Upgrades.AWAKEN[aw_w.id]
		p.add_gold(20)
		fx.level_up_burst(p.position)
		fx.play("cel_awaken", p.position, 1.4, Color(1.4, 1.3, 1.3), 10.0, true, 0.0, 22.0)
		fx.ring(p.position, 90.0, Color(1.0, 0.8, 0.3), 0.6)
		fx.shake(4.0)
		hud.toast(Loc.f("각성! %s: %s", [a.name, a.desc]))
		hud.awaken_show(aw_w.id)
		print("[game] awaken %s t=%.0f" % [aw_w.id, time])
		return
	# 스킬 트리 (2026-12-10): 무작위 강화 대신 스킬 포인트 +1 (각성은 그대로)
	p.pending_levels += 1
	p.add_gold(20)
	fx.level_up_burst(p.position)
	p._tell(Loc.t("보물 상자: 스킬 포인트 +1 · 금화 +20  [K 스킬 트리]"))


# ---------------------------------------------------------------- 레벨업

## 시작 스킬 지정 (2026-12-08, 사용자: "처음에 들어갈때 자신이 지정한 스킬로 게임하도록 하자. 스킬 고르는게 너무 시간이 많이 걸린다").
## 중간 스테이지부터 시작할 때 쌓인 레벨업 카드를 고르지 않고, 출발 화면에서 지정해 둔 무기 순서대로 바로 채운다.
## 지정이 비어 있으면 예전처럼 카드를 고른다. 방장·혼자의 내 캐릭터만 (협동 참가자는 아직 카드를 고른다).
func _preset_for(p: Player) -> Array:
	if p != local_player:
		return []
	# 시작 스킬 지정은 없앴다 (2026-12-10, 사용자: "이제 게임 시작할때 시작 스킬 지정도 필요 없는거 아냐?"):
	# 캐릭터가 판이 끝나도 남고 포인트는 스킬 트리에서 직접 찍으므로, 저장된 지정으로 포인트를 대신 쓰지 않는다.
	# 시험용 --preset= 만 남긴다
	return Array(_preset_arg)


## [시작 무기, 지정한 무기...]. 지정이 없으면 빈 배열
func _preset_order(p: Player) -> Array:
	var pre := _preset_for(p)
	if pre.is_empty():
		return []
	var order: Array = [ClassDefs.DEFS[p.class_id].skills[0]]
	for id: Variant in pre:
		if not order.has(id):
			order.append(id)
	return order


## 지정한 스킬로 쌓인 레벨업을 한꺼번에 쓴다. 썼으면 true
func _auto_preset(p: Player) -> bool:
	if not _pre_start or p == null or p.pending_levels <= 0 or not p.alive:
		return false
	var order := _preset_order(p)
	if order.is_empty():
		return false
	var n := p.pending_levels
	while p.pending_levels > 0:
		_apply_choice(p, Upgrades.pick_preset(p, order, GameRng.rng))
	var names: Array = []
	for w: Weapon in p.weapons:
		names.append("%s %d" % [Loc.t(Upgrades.WEAPONS[w.id].name), w.level])
	print("[preset] peer=%d cards=%d weapons=%s passives=%s" % [p.peer_id, n, str(p.weapons.map(func(w: Weapon) -> String: return "%s%d" % [w.id, w.level])), str(p.passives)])
	hud.toast(Loc.t("지정한 스킬로 시작: ") + ", ".join(names))
	fx.level_up_burst(p.position)
	return true


func _check_levelups() -> void:
	# 스킬 트리 (2026-12-10): 레벨업으로 멈추지 않는다. 포인트가 쌓이고 K(또는 화면 버튼)로 트리를 열어 찍는다.
	# AI 파티원·자동 플레이는 바로 자동 배분
	for q in players:
		if q.pending_levels <= 0 or not q.alive:
			continue
		if q == local_player:
			if _auto_preset(q):
				continue
			if _autoplay and not _manual_cards:
				_auto_spend(q)
		elif q.autoplay:
			_auto_spend(q)


## 자동 배분 (봇·AI 동료·자동 플레이): 트리 규칙 안에서 가중치로 하나씩. 찍을 데가 없으면 포인트를 남긴다
func _auto_spend(p: Player) -> void:
	var guard := 0
	while p.pending_levels > 0 and guard < 200:
		guard += 1
		var o: Dictionary = Upgrades.roll(p, 1, GameRng.rng)[0]
		if not o.kind in ["weapon", "passive", "train"]:
			break
		if o.kind == "train" and Upgrades.lock_reason(p, "train", o.id) != "":
			break
		_apply_choice(p, o)


## 스킬 트리 열기 (K · 화면의 스킬 포인트 버튼). 혼자면 멈추고, 협동은 멈추지 않는다
func open_tree() -> void:
	if local_player == null or skill_ui.is_open():
		return
	if state == State.SHOP:
		# 정비 중에도 같은 스킬 트리 (예전 성장 트리 화면 대신, 2026-12-10 트리 합치기). 닫으면 정비 화면으로 돌아간다
		_close_bag()
		shop_ui.close()
		_tree_from_shop = true
	elif state != State.RUNNING or hud.overlay_visible():
		return
	if is_client():
		Net.req_tree.rpc_id(1)
		return
	if not _online and not get_tree().paused:
		get_tree().paused = true
		_tree_paused = true
	skill_ui.hero_lv = local_player.level
	skill_ui.open(Upgrades.tree_nodes(local_player), local_player.pending_levels)


func _on_skill_tree_closed() -> void:
	if _tree_paused:
		_tree_paused = false
		get_tree().paused = false
	if _tree_from_shop:
		_tree_from_shop = false
		if state == State.SHOP:
			if is_client():
				if not _shop_state.is_empty():
					shop_ui.open(_shop_state)
			else:
				_push_shop()


func _on_tree_spend(id: String) -> void:
	if is_client():
		Net.req_spend.rpc_id(1, id)
		return
	_spend_point(local_player, id)
	skill_ui.refresh(Upgrades.tree_nodes(local_player), local_player.pending_levels)


## 포인트 하나를 이 칸에 (방장이 검사: 포인트·잠금·칸 상한). 찍었으면 true
func _spend_point(p: Player, id: String) -> bool:
	if p == null or p.pending_levels <= 0 or not p.alive:
		return false
	# 특성 (성장 트리 노드): 비용만큼 포인트를 쓰고 효과를 다시 합친다
	if not Meta.find_node(p.class_id, id).is_empty():
		if Upgrades.talent_lock(p, id) != "":
			return false
		var f := Meta.find_node(p.class_id, id)
		p.pending_levels -= int(Meta.COST[f[1]])
		p.talents.append(id)
		p.refresh_mods(Meta.mods_for(p.class_id, {"nodes": p.talents, "sanct": p.sanct_lo}))
		fx.level_up_burst(p.position)
		print("[tree] peer=%d talent %s -> sp=%d" % [p.peer_id, id, p.pending_levels])
		return true
	var o := Upgrades.spend_option(p, id)
	if o.is_empty():
		return false
	_apply_choice(p, o)
	fx.level_up_burst(p.position)
	print("[tree] peer=%d spend %s -> sp=%d" % [p.peer_id, id, p.pending_levels])
	return true


func on_remote_tree(peer: int) -> void:
	var p := player_by_peer(peer)
	if p != null:
		Net.tree_state.rpc_id(peer, Upgrades.tree_nodes(p), p.pending_levels)


## 오른쪽 클릭으로 1 내리기 (2026-12-10, 사용자: 스킬 칸 6개가 차서 금서를 못 배움 → "6개 유지 + 게임 중 빼기")
func _on_tree_unspend(id: String) -> void:
	if is_client():
		Net.req_unspend.rpc_id(1, id)
		return
	var err := _unspend_point(local_player, id)
	if err != "":
		skill_ui.show_msg(err)
		return
	Sfx.play("select")
	skill_ui.refresh(Upgrades.tree_nodes(local_player), local_player.pending_levels)


## 한 칸 1 내리고 포인트를 돌려준다 (방장이 검사: 선행 칸·트리 포인트 조건·시작 스킬·각성). 못 내리면 까닭
func _unspend_point(p: Player, id: String) -> String:
	if p == null or not p.alive:
		return Loc.t("쓰러져 있을 때는 못 내림")
	var before: Array = p.weapons.duplicate()
	var err := Upgrades.unspend(p, id)
	if err != "":
		return err
	for w: Weapon in before:
		if not p.weapons.has(w):
			w.cleanup() # 칸에서 빠진 스킬이 만든 구슬·원반 등을 치운다
	p.refresh_mods(Meta.mods_for(p.class_id, {"nodes": p.talents, "sanct": p.sanct_lo}))
	print("[tree] peer=%d unspend %s -> sp=%d" % [p.peer_id, id, p.pending_levels])
	return ""


func on_remote_unspend(peer: int, id: String) -> void:
	var p := player_by_peer(peer)
	if p == null:
		return
	var err := _unspend_point(p, id)
	Net.tree_state.rpc_id(peer, Upgrades.tree_nodes(p), p.pending_levels)
	if err != "":
		Net.tree_msg.rpc_id(peer, err) # 트리를 다시 그린 뒤에 까닭을 띄운다


## 참가자: 방장이 못 내린다고 알려 온 까닭
func on_tree_msg(msg: String) -> void:
	if skill_ui != null and skill_ui.is_open():
		skill_ui.show_msg(msg)


func on_remote_spend(peer: int, id: String) -> void:
	var p := player_by_peer(peer)
	if p == null:
		return
	if id == "":
		_auto_spend(p)
		return
	_spend_point(p, id)
	Net.tree_state.rpc_id(peer, Upgrades.tree_nodes(p), p.pending_levels)


## 참가자: 방장이 보낸 트리
func on_tree_state(nodes: Array, sp: int) -> void:
	if state != State.RUNNING and state != State.SHOP:
		return
	if skill_ui.is_open():
		skill_ui.refresh(nodes, sp)
	else:
		skill_ui.open(nodes, sp)


func _apply_choice(p: Player, opt: Dictionary) -> void:
	p.apply_upgrade(opt)
	p.pending_levels -= 1
	if p.pending_levels <= 0 and p.has_meta("catchup_chest"):
		_catch_up_chests(p)


# ---------------------------------------------------------------- 승패

func _on_player_died(_p: Player) -> void:
	if _god:
		_p.revive(1.0)
		return
	# 두 번째 숨을 기다리는 사람이 있으면 아직 끝이 아니다 (10초 뒤 일어난다)
	if alive_count() == 0 and not players.any(func(q: Player) -> bool: return q.second_wind):
		_end(false)


func _end(win: bool, reason := "") -> void:
	if state == State.OVER:
		return
	_over_ms = Time.get_ticks_msec()
	mouse_move = false
	state = State.OVER
	var played := time - _run_t0
	var t := "%02d:%02d" % [int(played) / 60, int(played) % 60]
	var from := (Loc.f("  (%d스테이지부터)", start_stage)) if start_stage > 1 else ""
	var body := (Loc.f("%d스테이지 완주%s   ", [MAX_STAGE, from]) if win else Loc.f("스테이지 %d 도달%s   ", [stage_no, from])) + Loc.f("생존 시간 %s   레벨 {lv}   처치 %d{rw}", [t, kills])
	var title := Loc.t("완주!") if win else (reason if reason != "" else Loc.t("쓰러졌습니다"))
	var col := GD_COLOR if win else Color(1.0, 0.35, 0.5)
	if _online and not is_client():
		# 참가자 캐릭터를 각자 저장하게 보낸다 (쩔: 강한 방장 판에 따라가 얻은 레벨도 남는다)
		for q in players:
			if q != local_player and q.peer_id in multiplayer.get_peers():
				Net.hero_sync.rpc_id(q.peer_id, q.to_hero())
	if _online:
		Net.game_over.rpc(title, body + Loc.t("\n방장이 다시 시작하면 함께 시작합니다 · 방으로를 누르면 방에서 기다립니다"), col)
	Music.play("")
	_grant_rewards(win)
	var rw := _reward_summary()
	var btns: Array = [[Loc.t("다시 하기 [R]"), CY_COLOR, restart], [Loc.t("메뉴로 [M]"), MENU_COLOR, _to_menu]]
	if _online:
		# 협동: 방은 그대로 두고 모두 로비로 (방 닫기는 따로)
		btns = [[Loc.t("다시 하기 [R]"), CY_COLOR, restart], [Loc.t("모두 방으로 [M]"), GD_COLOR, _to_room], [Loc.t("방 닫고 나가기"), MENU_COLOR, _to_menu]]
	hud.show_overlay(title, body.replace("{lv}", str(local_player.level)).replace("{rw}", ("\n\n" + rw) if rw != "" else ""), col, btns)
	print("[game] end win=%s time=%.0f level=%d kills=%d" % [win, time, local_player.level, kills])
	if _quit_at > 0.0:
		_print_report()
	if _quit_at > 0.0:
		get_tree().quit()


## 판 도중에 나가거나(메뉴로, 방장 끊김) 창을 닫을 때: 지금까지 몫을 판 보상으로 저장한다
func bank_progress() -> String:
	if state == State.RUNNING or state == State.SHOP:
		return _grant_rewards(false)
	return ""


## 내 캐릭터를 저장 (정비·판 끝). 참가자 쪽 캐릭터는 무기가 없는 꼭두각시라 방장이 보내 준 것으로 따로 (협동 단계에서)
func _save_hero() -> void:
	# 참가자는 방장이 끊기면 is_client() 가 거짓이 되므로 peer_id 로도 본다 (방장은 늘 1)
	if local_player == null or is_client() or _smoke or (_online and local_player.peer_id != 1):
		return
	Save.put_hero(local_player.class_id, local_player.to_hero())


## 참가자: 방장이 보내 준 내 캐릭터를 저장하고, 오른 레벨만큼 직업 숙련을 받는다 (방장 쪽은 레벨업 때 바로 받는다)
func on_hero_sync(h: Dictionary) -> void:
	if local_player == null or h.is_empty() or (not is_client() and local_player.peer_id == 1):
		return
	var cls := local_player.class_id
	var lv0 := Save.hero_level(cls) if not Save.hero(cls).is_empty() else 1
	var lv1 := int(h.get("level", lv0))
	var up := 0
	for lv in range(lv0 + 1, lv1 + 1):
		up += Save.add_class_xp(cls, level_class_xp(lv))
	Save.put_hero(cls, h)
	print("[hero] client sync class=%s lv %d->%d weapons=%d class_up=%d" % [cls, lv0, lv1, Array(h.get("weapons", [])).size(), up])



## 판 중 레벨업마다 직업 숙련 (2026-12-10, 사용자: "게임 중에 레벨이 오르면 찍은 스킬이 성장 트리에 반영" → 판 중에 트리 포인트).
## 오른 레벨이 높을수록 조금 더. 난이도 숙련 배율을 곱한다. 직업 레벨이 오르면 정비에서 바로 찍을 수 있다
func level_class_xp(lv: int) -> int:
	return int(round((8.0 + 1.5 * lv) * float(DIFFS[difficulty].xp)))


func _on_level_class_xp(p: Player) -> void:
	if p != local_player or _smoke:
		return
	var up := Save.add_class_xp(p.class_id, level_class_xp(p.level))
	if up > 0:
		pass # 직업 숙련은 이제 포인트를 주지 않는다 (2026-12-10 트리 합치기: 포인트는 캐릭터 레벨업)


## 판 보상 (해골 금화, 직업 숙련). 방장·참가자 모두 자기 컴퓨터에서 한 번만 받는다.
func _grant_rewards(win: bool) -> String:
	if _rewarded or local_player == null or _smoke:
		return ""
	_rewarded = true
	if _run_lv0 < 0:
		_run_lv0 = int(Save.cls(local_player.class_id).level)
	_save_hero()
	return _add_run_reward(Save.grant(local_player.class_id, (time - _granted_t) * PACE, roundi((kills - _granted_kills) * PACE),
		local_player.gold_earned - _granted_gold, win, true, time - _run_t0, stage_no, DIFFS[difficulty].xp))


## 마우스 움직임은 UI 위에서도 잡아야 해서 _input 에서 본다. 터치를 흉내 낸 마우스는 빼고.
func _input(ev: InputEvent) -> void:
	if not mouse_seen and ev is InputEventMouseMotion and ev.device != InputEvent.DEVICE_ID_EMULATION and not touch_mode:
		mouse_seen = true


func _unhandled_input(ev: InputEvent) -> void:
	var left_click: bool = ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed
	if state == State.OVER:
		if Time.get_ticks_msec() - _over_ms < 800:
			return
		if ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_M:
			_to_room()
			return
		# 아무 곳이나 클릭하면 실수로 다시 시작되므로 클릭은 버튼으로만
		if ev.is_action_pressed("confirm") or (ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_R):
			restart()
		return
	if state == State.SHOP:
		return # 정비 화면이 입력을 받는다
	if hud.overlay_visible() and ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_M:
		_to_menu()
		return
	# 혼자 할 때 일시정지 중 R: 처음부터 다시
	if not _online and get_tree().paused and ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_R:
		restart()
		return
	if hud.skills_visible():
		# 내 스킬 화면: Esc·K 로 돌아가고, 다른 입력(클릭으로 계속하기 등)은 막는다
		if ev.is_action_pressed("pause") or (ev is InputEventKey and ev.pressed and ev.keycode == KEY_J):
			hud.skills_back()
			get_viewport().set_input_as_handled()
		return
	if skill_ui.is_open():
		return # 스킬 트리가 입력을 받는다
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_K and state == State.RUNNING:
		open_tree()
		return
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_J and state == State.RUNNING:
		show_skills()
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if _online and hud.overlay_visible() and left_click:
			_close_help()
			return
		if get_tree().paused:
			mouse_move = false
			if left_click:
				toggle_pause()
			return
		# 터치를 흉내 낸 마우스는 이동에 쓰지 않는다 (터치는 조이스틱으로 움직인다)
		mouse_move = ev.pressed and state == State.RUNNING and ev.device != InputEvent.DEVICE_ID_EMULATION
	if ev.is_action_pressed("pause"):
		toggle_pause()


func _notification(what: int) -> void:
	# 창 닫기 · 휴대폰에서 앱이 뒤로 갈 때: 보상부터 저장 (휴대폰은 백그라운드에서 꺼질 수 있다)
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		bank_progress()
		return
	# 창이 포커스를 잃으면 눌린 키를 모두 뗀다 (2026-12-12 사용자: "갑자기 밑으로 계속 내려가네 … 위로 가는 키가 안먹혀":
	# 키를 누른 채 다른 창이 앞으로 오면 손을 뗀 것이 게임에 안 와서 아래 키가 눌린 채 남는다). 터치 조이스틱도 놓는다
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		for a in ["move_left", "move_right", "move_up", "move_down", "blink", "ult", "potion"]:
			if InputMap.has_action(a):
				Input.action_release(a)
		touch_move = Vector2.ZERO
		return
	if what == NOTIFICATION_APPLICATION_PAUSED and state == State.RUNNING:
		var keep := _granted_stage # 스테이지 클리어 몫은 그대로 받게
		_grant_stage_rewards()
		_granted_stage = keep
		return
	# 안드로이드 뒤로 가기 = 일시정지(협동은 도움말)
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if result_ui != null and result_ui.is_open():
		pass # 결과 화면이 스스로 닫는다
	elif armory != null and armory.is_open():
		armory.close_ui()
	elif tree_ui != null and tree_ui.is_open():
		tree_ui.close_ui()
	elif state == State.SELECT and class_ui != null:
		class_ui._go_back()
	elif state == State.SHOP:
		shop_ui._on_leave()
	elif state == State.OVER:
		_to_menu()
	elif state == State.RUNNING:
		toggle_pause()


## 다시 하기: 혼자면 바로, 협동이면 방장이 모두 함께 (참가자는 판이 끝난 뒤 요청)
func restart() -> void:
	Music.set_paused_duck(false)
	if not _online:
		get_tree().paused = false
		_quick_restart = local_player != null
		get_tree().reload_current_scene()
	elif Net.is_authority():
		Net.start_game()
	else:
		Net.req_restart.rpc_id(1)


## 판이 끝난 뒤 협동 방(로비)으로. 연결은 끊지 않는다. 혼자 하기면 메뉴로.
func _to_room() -> void:
	if not _online or not Net.is_online():
		_to_menu()
		return
	var line := bank_progress()
	if line != "":
		Net.last_message = Loc.t("지금까지의 보상을 저장했습니다: ") + line
	Music.stop()
	Music.set_paused_duck(false)
	Net.back_to_lobby()


func _to_menu() -> void:
	var line := bank_progress()
	if line != "":
		Net.last_message = Loc.t("지금까지의 보상을 저장했습니다: ") + line
	Music.stop()
	Music.set_paused_duck(false)
	Net.leave()
	Net.game = null
	get_tree().paused = false
	get_tree().change_scene_to_file(Net.MENU_SCENE)


## 일시정지·도움말 화면의 소리 켜기/끄기. 화면을 다시 열어 버튼 글자를 바꾼다.
func _toggle_sound() -> void:
	var on := not (Sfx.enabled or Save.music_on())
	Save.set_sound("sfx", on)
	Save.set_sound("music", on)
	toggle_pause()
	toggle_pause()


## 내 스킬 화면 (2026-12-09, 사용자: "스킬설명과 효과를 보여줄 수 있어야"): 이름·레벨·설명·지금 수치.
## 혼자는 멈추고, 협동은 게임이 계속된다(참가자는 방장에게 물어 받는다). 돌아가면 일시정지·도움말로
func show_skills() -> void:
	if local_player == null or state != State.RUNNING:
		return
	if not _online and not get_tree().paused:
		toggle_pause() # 멈추고 (일시정지 화면은 아래에서 내 스킬로 바뀐다)
	var back := func() -> void:
		if _online:
			toggle_pause() # 도움말 다시
		elif get_tree().paused:
			hud.show_overlay_again()
	if is_client():
		hud.show_skills([], back)
		Net.req_skills.rpc_id(1)
	else:
		hud.show_skills(Upgrades.skill_sheet(local_player), back)


## 협동 도움말 닫기
func _close_help() -> void:
	hud.hide_overlay()


func toggle_pause() -> void:
	if _online:
		# 온라인은 멈추지 않는다. 도움말만 켜고 끈다
		if hud.overlay_visible():
			hud.hide_overlay()
		else:
			var btns: Array = [[Loc.t("닫기"), CY_COLOR, _close_help], [Loc.t("내 스킬"), GD_COLOR, show_skills]]
			if Net.is_authority():
				btns.append([Loc.t("처음부터 다시 (모두)"), GD_COLOR, restart])
			btns.append([Loc.t("소리 끄기") if Sfx.enabled else Loc.t("소리 켜기"), MENU_COLOR, _toggle_sound])
			btns.append([Loc.t("메뉴로 나가기"), MENU_COLOR, _to_menu])
			hud.show_overlay(Loc.t("도움말 (게임은 계속 진행 중)"), Loc.t("Esc: 닫기   M: 메뉴로 나가기\n\n키보드  이동 WASD / 방향키   궁극기 Q   순간이동 Space   물약 H   스킬 트리 K   내 스킬 J\n마우스  왼쪽 버튼을 누른 채로 이동   궁극기 오른쪽 클릭\n쓰러진 동료 곁에 3초 서 있으면 일으킵니다 (사제는 1.5초)"), GD_COLOR, btns)
		return
	if state != State.RUNNING:
		return
	var on := not get_tree().paused
	get_tree().paused = on
	Music.set_paused_duck(on)
	mouse_move = false
	if on:
		hud.show_overlay(Loc.t("일시정지"), Loc.t("Esc: 계속하기   R: 처음부터 다시   M: 메뉴로\n\n키보드  이동 WASD / 방향키   궁극기 Q   순간이동 Space   물약 H   스킬 트리 K   내 스킬 J\n마우스  왼쪽 버튼을 누른 채로 이동   궁극기 오른쪽 클릭"), GD_COLOR, [
			[Loc.t("계속하기"), CY_COLOR, toggle_pause], [Loc.t("내 스킬"), GD_COLOR, show_skills], [Loc.t("처음부터 다시"), GD_COLOR, restart],
			[Loc.t("소리 끄기") if Sfx.enabled else Loc.t("소리 켜기"), MENU_COLOR, _toggle_sound], [Loc.t("메뉴로"), MENU_COLOR, _to_menu]])
	else:
		hud.hide_overlay()


## 장면이 바뀌는 모든 길(다시 하기, 방장이 판을 새로 시작, 메뉴로)에서 판 도중 보상을 놓치지 않게
func _exit_tree() -> void:
	bank_progress()
	if Net.game == self:
		Net.game = null


func _print_report() -> void:
	if (_online and not is_client()) or players.size() > 1:
		for p in players:
			print("[coop] t=%.0f peer=%d class=%s lv=%d hp=%.0f/%.0f alive=%s downed=%s weapons=%d minhp=%d%% taken/min=%.0f downs=%d" % [time, p.peer_id, p.class_id, p.level, p.hp, p.max_hp, p.alive, p.downed, p.weapons.size(), int(p.min_hp_ratio * 100.0), p.dmg_taken / maxf(time / 60.0, 0.1), p.downs])
	var p := local_player
	var ws: Array[String] = []
	for w in p.weapons:
		ws.append("%s%d" % [w.id, w.level])
	print("[report] stage=%d t=%.0f hpm=%.1f fps=%d enemies=%d proj=%d pickups=%d lv=%d hp=%.0f/%.0f minhp=%d%% taken/min=%.0f contact=%d%% kills=%d weapons=%s passives=%s" % [
		stage_no, time, _hp_mult(), Engine.get_frames_per_second(), enemies.active.size(), projectiles.active.size(),
		pickups.active.size(), p.level, p.hp, p.max_hp, int(p.min_hp_ratio * 100.0), p.dmg_taken / maxf((time - _run_t0) / 60.0, 0.1),
		roundi(p.dmg_taken_contact * 100.0 / maxf(p.dmg_taken, 1.0)), kills, ",".join(ws), str(p.passives)])
	if not enemies.taken_by.is_empty():
		var tk: Array = enemies.taken_by.keys()
		tk.sort_custom(func(a: String, b: String) -> bool: return enemies.taken_by[a] > enemies.taken_by[b])
		var tp: Array[String] = []
		for k: String in tk:
			tp.append("%s %d%%" % [k, roundi(enemies.taken_by[k] * 100.0 / maxf(p.dmg_taken, 1.0))])
		print("[taken] t=%.0f %s" % [time, ", ".join(tp)])
	if not enemies.rx_count.is_empty():
		print("[elem] t=%.0f %s" % [time, str(enemies.rx_count)])
	# 출처별 피해 몫 (실제로 깎은 체력, 큰 순)
	var tot := 0.0
	for k: String in enemies.dmg_by:
		tot += enemies.dmg_by[k]
	if tot > 0.0:
		var keys: Array = enemies.dmg_by.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return enemies.dmg_by[a] > enemies.dmg_by[b])
		var parts: Array[String] = []
		for k: String in keys:
			parts.append("%s %d%%" % [k, roundi(enemies.dmg_by[k] * 100.0 / tot)])
		print("[dps] t=%.0f total=%.0f per_min=%.0f %s" % [time, tot, tot / maxf((time - _run_t0) / 60.0, 0.1), ", ".join(parts)])


## 시험용: 지금 화면을 shot_dir/<이름>.png 로 저장 (창 모드에서만 의미 있음)
## t25.png, 소수면 t2_5.png
func _shot_name(t: float) -> String:
	return "t%d" % int(t) if is_equal_approx(t, roundf(t)) else "t" + str(snappedf(t, 0.01)).replace(".", "_")


func test_shot(name: String) -> void:
	if shot_dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := shot_dir.path_join(name + ".png")
	img.save_png(path)
	print("[shot] ", path)
