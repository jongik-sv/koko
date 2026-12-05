extends Node
## 게임 전체 난수 (autoload: GameRng)
##
## 시드는 authority(호스트 또는 전용 서버)가 정하고 런 시작 때 모든 피어에 보낸다.
## 스폰 위치, 웨이브 구성, 드롭 판정처럼 결과가 같아야 하는 난수는 반드시 이 RNG 를 쓴다.
## 이펙트 흔들림처럼 화면에만 보이는 연출은 각자 randf() 를 써도 된다.

var rng := RandomNumberGenerator.new()
var run_seed: int = 0


func _ready() -> void:
	new_run_seed()


## authority 에서만 호출. 새 시드를 정하고 모든 피어에 전달한다.
func new_run_seed() -> void:
	var s := int(Time.get_unix_time_from_system() * 1000.0) ^ randi()
	apply_seed(s)
	var online := not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)
	if online and multiplayer.is_server():
		apply_seed.rpc(s)


@rpc("authority", "call_remote", "reliable")
func apply_seed(s: int) -> void:
	run_seed = s
	rng.seed = s
