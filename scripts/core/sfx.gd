extends Node
## 효과음. 소리는 화면 연출(Fx)에서 부르므로 협동 참가자도 같은 이벤트로 듣는다.
## 같은 소리가 한꺼번에 몰리면 일정 간격으로 건너뛴다 (적 수백 마리가 동시에 맞을 때).
## 원본은 CC0 녹음 효과음 (assets/audio/sfx/CREDITS.txt). 파일마다 음량을 같게 맞춰 두었으므로
## 소리 사이 균형은 아래 SPEC 의 dB 한 곳에서만 잡는다.

const DIR := "res://assets/audio/sfx/"
## 자주 나는 소리용 목소리 수. 나머지(레벨업·궁극기·보스 등)는 따로 둔 목소리를 써서
## 타격음이 쏟아져도 중요한 소리가 중간에 끊기지 않는다.
const SPAM_VOICES := 8
const MAIN_VOICES := 6
## 이름 -> [최소 간격 초, 음량 dB, 음높이 흔들림(±비율)]
const SPEC := {
	# 매우 잦음: 작고 둔탁하게, 간격을 넓게
	"hit": [0.07, -21.0, 0.07], "kill": [0.07, -21.0, 0.07], "gem": [0.06, -23.0, 0.06],
	"zap": [0.12, -21.0, 0.06], "burn": [0.15, -25.0, 0.06], "crit": [0.1, -17.0, 0.06],
	"coin": [0.08, -20.0, 0.05], "freeze_hit": [0.12, -19.0, 0.06], "react": [0.12, -17.0, 0.06],
	"boom": [0.12, -11.0, 0.06], "blink": [0.12, -15.0, 0.05],
	# 가끔: 분명히 들리게
	"kill_big": [0.2, -6.0, 0.04], "hurt": [0.25, -5.0, 0.04], "select": [0.05, -10.0, 0.0],
	"levelup": [0.3, -4.0, 0.0], "ult": [0.3, -4.0, 0.0], "chest": [0.3, -4.0, 0.0],
	"awaken": [0.5, -2.0, 0.0], "revive": [0.3, -5.0, 0.0], "portal": [0.3, -6.0, 0.0],
	"stagger": [0.3, -5.0, 0.0], "boss": [1.0, -2.0, 0.0],
}
## 자주 나는 소리와 동시에 겹쳐 날 수 있는 최대 개수 (여기 없는 소리는 MAIN 목소리를 쓴다)
const SPAM := {
	"hit": 3, "kill": 3, "gem": 2, "zap": 2, "burn": 2, "crit": 2, "coin": 2,
	"freeze_hit": 2, "react": 2, "boom": 2, "blink": 1,
}
## 같은 소리의 변형 파일 (이름_2.wav, 이름_3.wav ...) 을 최대 몇 개까지 찾을지
const MAX_VARIANTS := 4

var enabled := true
var volume_db := 0.0
var _streams := {}  # 이름 -> Array[AudioStream] (변형 포함)
var _spam: Array[AudioStreamPlayer] = []
var _main: Array[AudioStreamPlayer] = []
var _playing := {}  # 목소리 -> 지금 내는 소리 이름
var _started := {}  # 목소리 -> 시작 시각 (가장 오래된 것을 빼앗을 때 씀)
var _last := {}
var _last_variant := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 시험 실행은 소리 끔 (2026-12-10, 사용자: "테스트 할때 소리 안나게 해줘"): 사용자 인자(-- 뒤)가 하나라도 있으면
	# 시험으로 보고 전체 소리(Master)를 끈다. 사람이 평소처럼 켜면 인자가 없다. 시험에서 소리를 듣고 싶으면 --sound
	var ua := OS.get_cmdline_user_args()
	if not ua.is_empty() and not ua.has("--sound"):
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)
		print("[sfx] test run: muted")
	for i in SPAM_VOICES:
		_spam.append(_new_player())
	for i in MAIN_VOICES:
		_main.append(_new_player())
	for k: String in SPEC:
		var list: Array[AudioStream] = []
		var path := DIR + k + ".wav"
		if ResourceLoader.exists(path):
			list.append(load(path))
		for v in range(2, MAX_VARIANTS + 1):
			var vp := DIR + "%s_%d.wav" % [k, v]
			if ResourceLoader.exists(vp):
				list.append(load(vp))
		if not list.is_empty():
			_streams[k] = list


func _new_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	add_child(p)
	return p


## 헤드리스(시험) 실행에서는 소리를 내지 않는다. vol 은 dB 로 더한다.
func play(name: String, vol := 0.0) -> void:
	if not enabled or DisplayServer.get_name() == "headless":
		return
	var list: Array = _streams.get(name, [])
	if list.is_empty():
		return
	var sp: Array = SPEC[name]
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(name, -10.0)) < sp[0]:
		return
	var p := _pick_voice(name)
	if p == null:
		return
	_last[name] = now
	# 변형이 여러 개면 직전과 다른 것을 고른다 (같은 소리 반복감 줄이기)
	var idx := 0
	if list.size() > 1:
		idx = randi() % list.size()
		if idx == int(_last_variant.get(name, -1)):
			idx = (idx + 1) % list.size()
		_last_variant[name] = idx
	p.stream = list[idx]
	p.volume_db = sp[1] + vol + volume_db
	p.pitch_scale = 1.0 + randf_range(-sp[2], sp[2])
	p.play()
	_playing[p] = name
	_started[p] = now


## 쓸 목소리 고르기: 빈 목소리 우선, 없으면 가장 오래된 것을 빼앗는다.
## 자주 나는 소리는 같은 이름이 이미 상한만큼 울리고 있으면 건너뛴다(null).
func _pick_voice(name: String) -> AudioStreamPlayer:
	var pool := _spam if SPAM.has(name) else _main
	var cap: int = SPAM.get(name, 999)
	var same := 0
	var free: AudioStreamPlayer = null
	var oldest: AudioStreamPlayer = null
	for p in pool:
		if p.playing:
			if _playing.get(p, "") == name:
				same += 1
			if oldest == null or float(_started.get(p, 0.0)) < float(_started.get(oldest, 0.0)):
				oldest = p
		elif free == null:
			free = p
	if same >= cap:
		return null
	return free if free != null else oldest
