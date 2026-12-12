extends Node
## 배경음악. 자동 로드 이름은 Music (class_name 을 두면 자동 로드 이름을 가린다).
## 두 플레이어를 번갈아 써서 곡을 바꿀 때 서로 엇갈려 페이드한다.
## 소리 켜기/끄기는 Sfx.enabled 를 그대로 따른다. 헤드리스(시험) 실행에서는 아무것도 만들지 않는다.

const DIR := "res://assets/audio/bgm/"
const TRACKS := ["stage", "boss"]
const BASE_DB := -6.0       ## 기본 음량 (파일 -18 LUFS·최고점 약 -7~-8 dBTP -> 실제 최고 약 -13~-14 dB, 효과음 밑에 깔린다)
const FADE := 1.5           ## 엇갈림 페이드 시간(초)
const PAUSE_DUCK_DB := -6.0 ## 일시정지 중 낮추는 양

var volume_db := 0.0        ## 사용자 조절용 추가 음량
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _fade: Array[float] = [0.0, 0.0] ## 플레이어별 페이드 비율 0..1 (volume_db 는 _process 만 쓴다)
var _active := 0            ## 지금 곡을 맡은 플레이어 번호
var _current := ""
var _duck := 0.0
var _tween: Tween


func _ready() -> void:
	# 플레이어를 만들기 전에 정해 둔다. 플레이어는 INHERIT 라서 일시정지 중에도 계속 재생된다
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	for k: String in TRACKS:
		var path: String = DIR + k + ".ogg"
		if ResourceLoader.exists(path):
			var st := load(path) as AudioStreamOggVorbis
			if st != null:
				st.loop = true # 파일 길이 = 마디 정수배라 처음부터 끝까지 그대로 반복한다
				_streams[k] = st
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.volume_db = -80.0
		add_child(p)
		_players.append(p)


## track: "stage" / "boss" / "" (멈춤). 같은 곡을 다시 부르면 아무 일도 하지 않는다
func play(track: String) -> void:
	if _players.is_empty() or track == _current:
		return
	if track != "" and not _streams.has(track):
		return
	_current = track
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	if track == "" and not (_players[0].playing or _players[1].playing):
		return # 끌 것이 없다 (빈 트윈은 오류가 난다)
	_tween = create_tween().set_parallel(true)
	# 들어오는 곡은 쉬는 플레이어에, 둘 다 울리면 지금 곡이 아닌 더 조용한 쪽에 맡긴다
	var nxt := -1
	if track != "":
		nxt = 1 - _active
		if _players[nxt].playing and not _players[_active].playing:
			nxt = _active
		var p := _players[nxt]
		p.stream = _streams[track]
		_fade[nxt] = 0.0
		p.volume_db = -80.0 # 다시 쓰는 플레이어가 한 프레임 동안 이전 음량으로 튀지 않게
		p.play()
		_active = nxt
		_tween.tween_method(_set_fade.bind(nxt), 0.0, 1.0, FADE)
	# 나머지 재생 중인 플레이어는 지금 음량에서 0 으로 내린 뒤 정지
	for i in _players.size():
		if i == nxt or not _players[i].playing:
			continue
		var d := maxf(FADE * _fade[i], 0.05)
		_tween.tween_method(_set_fade.bind(i), _fade[i], 0.0, d)
		_tween.tween_callback(_stop_if_silent.bind(i)).set_delay(d)


func stop() -> void:
	play("")


## 일시정지 메뉴가 열려 있는 동안 음악을 조금 낮춘다
func set_paused_duck(on: bool) -> void:
	_duck = PAUSE_DUCK_DB if on else 0.0


func _set_fade(v: float, idx: int) -> void:
	_fade[idx] = v


func _stop_if_silent(idx: int) -> void:
	if _fade[idx] <= 0.001:
		_fade[idx] = 0.0
		_players[idx].stop()


func _process(_delta: float) -> void:
	# 음량은 여기서만 쓴다. 소리 끄기면 완전히 줄인다
	# (Sfx 자동 로드를 이름으로 직접 쓰지 않고 찾아 읽는다 — 스크립트 단독 실행에서도 컴파일되게)
	# 2026-12-12 배경음은 효과음과 따로 끈다 (Save.mute_music)
	var sv := get_node_or_null(^"/root/Save")
	var on: bool = sv == null or bool(sv.call("music_on"))
	for i in _players.size():
		var p := _players[i]
		if not p.playing:
			continue
		if not on or _fade[i] <= 0.0001:
			p.volume_db = -80.0
		else:
			p.volume_db = BASE_DB + volume_db + _duck + linear_to_db(_fade[i])
