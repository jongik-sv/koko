class_name BossBoneMonarch
extends BossBase
## 뼈의 군주 모르그. 해골을 부르는 소환술사이자 뼈 창 탄막을 쏜다.
##
## 1페이즈 (100~66%)  뼈 창 일제 사격(틈 2칸), 뼈 감옥(둘레 원, 가운데 안전, 묶음), 무덤 솟기(체커보드 두 번)
##                    해골 군단은 여섯 번에 한 번
## 2페이즈 (66~33%)    일제 사격이 엇갈린 두 겹, 해골 군단 네 번에 한 번(3페이즈는 세 번), 전환 때 소환 + 잠깐 멈춤
## 3페이즈 (33~0%)     광폭: + 망령 걸음(대상 근처로 순간이동 -> 곧바로 일제 사격)
## 탄은 눈에 보이는 화살(짧은 준비 뒤 발사), 나머지는 모두 예고 원.

const VOLLEY_N := [14, 16, 16]
const SPEAR_SPEED := [100.0, 110.0, 120.0]
const SPEAR_DMG := [13.0, 14.0, 16.0]
const PRISON_DMG := [20.0, 26.0, 30.0]
const PRISON_RING := 64.0 # 감옥 고리 반지름 (가운데 안전 구역은 대략 64-22)
const PRISON_R := 22.0
const GRAVE_DMG := [16.0, 23.0, 28.0]
const GRAVE_CELL := 46.0
const BLINK_DMG := 30.0
const BLINK_R := 34.0
const MINION_CAP := 12 # 살아 있는 해골이 이만큼이면 소환 대신 사격
const BONE := Color(1.0, 0.9, 0.6)
const MAX_TELE := 30 # 공격 하나의 예고 원 상한 (협동 이벤트 폭주 방지)

var _later: Array = [] # [남은 시간, Callable]
var _rot := 0 # 사격 -> 감옥 -> 사격 -> 무덤 순환


func cds() -> Array:
	return [2.9, 2.4, 1.8]


func teles() -> Array:
	return [1.05, 0.9, 0.75]


func speeds() -> Array:
	return [1.0, 1.1, 1.35]


func mods() -> Array:
	return [Color.WHITE, Color(1.1, 0.95, 0.8), Color(1.5, 0.6, 0.6)]


func phase_toast(p: int) -> String:
	return Loc.t("모르그가 분노합니다! 뼈 창이 두 겹으로 날아옵니다") if p == 2 else Loc.t("모르그가 광폭해졌습니다! 망령처럼 다가옵니다")


func _update(delta: float, target: Node2D) -> float:
	var i := 0
	while i < _later.size():
		var a: Array = _later[i]
		a[0] -= delta
		if a[0] <= 0.0:
			_later.remove_at(i)
			(a[1] as Callable).call()
		else:
			i += 1
	return super(delta, target)


func _on_phase() -> void:
	_later.clear()
	_legion(4 if phase == 2 else 6)
	wind = 1.2 # 소환 직후 숨 돌릴 틈 (멈춤 동안은 공격 간격도 흐르지 않는다)


## 공격 고르기: 해골 군단(6/4/3번에 1번) / 3페이즈 망령 걸음 / 사격 -> 감옥 -> 무덤 순환
func _attack(target: Node2D) -> void:
	var every: int = [6, 4, 3][phase - 1]
	if _seq % every == 0 and _minions() < MINION_CAP:
		_legion(4 if phase == 1 else 5)
		return
	if phase >= 3 and _seq % 3 == 1:
		_blink(target)
		return
	_rot += 1
	match _rot % 4:
		0, 2:
			_volley()
		1:
			_prison()
		_:
			_graves(target)


func _status_of(kind: String) -> String:
	return "root" if kind == "prison" else ""


func _resolve_hit(kind: String, pos: Vector2, r: float) -> void:
	var g: Node = mgr.game
	match kind:
		"blink":
			e.pos = pos
			e.knock = Vector2.ZERO
			g.fx.ring(pos, r * 1.6, Color(0.7, 0.6, 1.0), 0.45)
			g.fx.shake(2.5)
			_fire_volley(GameRng.rng.randf() * TAU)
		"grave":
			g.fx.ring(pos, r * 1.2, Color(0.8, 0.75, 0.6), 0.3)
		"prison":
			g.fx.ring(pos, r * 1.2, BONE, 0.35)
		_:
			g.fx.ring(pos, r * 1.3, BONE, 0.35)


## 뼈 창 일제 사격: 잠깐 멈춰 기를 모은 뒤 둥글게 쏜다 (틈 2칸). 2페이즈부터 0.4초 뒤 엇갈린 두 번째 겹.
func _volley() -> void:
	wind = 0.9 if phase >= 2 else 0.6
	mgr.game.fx.ring(e.pos, 50.0, BONE, 0.45)
	var off := GameRng.rng.randf() * TAU
	_later.append([0.45, _fire_volley.bind(off)])


func _fire_volley(off: float) -> void:
	if e == null:
		return
	var n: int = VOLLEY_N[phase - 1]
	shoot_ring(n, SPEAR_SPEED[phase - 1], SPEAR_DMG[phase - 1], off, "", "bone", 2)
	if phase >= 2:
		_later.append([0.4, _fire_layer.bind(off + PI / n)])


func _fire_layer(off: float) -> void:
	if e == null:
		return
	shoot_ring(VOLLEY_N[phase - 1], SPEAR_SPEED[phase - 1], SPEAR_DMG[phase - 1], off, "", "bone", 2)


## 뼈 감옥: 플레이어마다 둘레에 뼈 기둥 원 (연달아 1~2칸 빠짐). 가운데에 서 있거나 틈으로 빠져나가면 안전. 맞으면 묶임.
func _prison() -> void:
	var ps := alive_players()
	if ps.is_empty():
		return
	var t := tele() + 0.2
	var gap := 2 if phase < 3 else 1 # 빠지는 칸 수 (3페이즈는 좁게)
	var n := clampi(MAX_TELE / ps.size() + gap, 6, 10) # 둘레 칸 수 (빠지는 칸 포함)
	for p in ps:
		var c: Vector2 = p.position
		var skip := GameRng.rng.randi() % n
		var rot := GameRng.rng.randf() * TAU
		for k in n:
			if (k - skip + n) % n < gap:
				continue
			add_hit(t + 0.03 * k, c + Vector2.RIGHT.rotated(rot + TAU * k / n) * PRISON_RING, PRISON_R, PRISON_DMG[phase - 1], "prison")
	mgr.game.fx.ring(e.pos, 50.0, BONE, 0.4)


## 무덤 솟기: 플레이어 주변 격자. 먼저 한 색 칸이 솟고, 이어 반대 칸이 솟는다 (체커보드).
func _graves(target: Node2D) -> void:
	var ps := alive_players()
	if ps.is_empty():
		return
	var half := 2 if ps.size() == 1 and phase >= 2 else 1 # 혼자면 2페이즈부터 5x5, 아니면 3x3 (예고 원 상한)
	var centers: Array = []
	for p in ps:
		if centers.size() >= 3:
			break
		centers.append(p.position)
	if not centers.has(target.position) and centers.size() < 3:
		centers.append(target.position)
	var t := tele()
	_grave_wave(centers, half, 0, t)
	_later.append([t * 0.85, _grave_wave.bind(centers, half, 1, t)])


func _grave_wave(centers: Array, half: int, parity: int, t: float) -> void:
	if e == null:
		return
	var cnt := 0
	for c: Vector2 in centers:
		for i in range(-half, half + 1):
			for j in range(-half, half + 1):
				if (i + j + 4) % 2 != parity or cnt >= MAX_TELE:
					continue
				cnt += 1
				add_hit(t, c + Vector2(i, j) * GRAVE_CELL, GRAVE_CELL * 0.5, GRAVE_DMG[phase - 1], "grave")


## 해골 군단 소환 (보스 둘레)
func _legion(n: int) -> void:
	var kinds: Array = []
	for k in n:
		kinds.append("skel_archer" if k % (3 if phase == 1 else 2) == 1 else "skeleton") # 1페이즈는 궁수를 적게
	summon(kinds, 40.0, 80.0)
	mgr.game.fx.ring(e.pos, 100.0, Color(0.6, 0.5, 0.9), 0.5)


func _minions() -> int:
	var n := 0
	for en in mgr.active:
		if en.alive and (en.kind == "skeleton" or en.kind == "skel_archer"):
			n += 1
	return n


## 망령 걸음 (3페이즈): 대상 근처(보스 쪽으로 90px) 목적지 예고 -> 도착 판정 -> 곧바로 일제 사격
func _blink(target: Node2D) -> void:
	var t := tele() + 0.2
	var away := e.pos - target.position
	var dest: Vector2 = target.position + (away.normalized() if away.length() > 1.0 else Vector2.RIGHT) * 90.0
	wind = t + 0.5
	add_hit(t, dest, BLINK_R, BLINK_DMG, "blink")
	mgr.game.fx.ring(e.pos, 50.0, Color(0.7, 0.6, 1.0), 0.5)


func on_death(en: EnemyManager.Enemy) -> void:
	_later.clear()
	super(en)
