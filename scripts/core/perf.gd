class_name Perf
extends RefCounted
## 가벼운 모드 (2026-12-12 사용자: "휴대폰에서 많이 느리다" — 원래도, 전투 중).
## 호환 렌더러(휴대폰·웹)면 켠다. 시험: --lite / --no-lite
##  - 빛 번짐(glow) 끔: HDR 이 꺼져 거의 안 보이는데 화면 전체를 여러 번 흐린다 (2400x1080 에서 프레임 8.1 -> 4.4ms)
##  - 늦은 프레임 뒤 몰아 계산 최대 3번 (기본 8): 한 번 늦으면 더 늦어지는 악순환을 막는다
##  - 피해 숫자·번쩍임·입자·애니 효과 수 상한을 낮춘다 (그리기 호출 수가 폰에서 비싸다)
const NUMBERS := 24
const POPS := 4
const PARTICLES := 24
const ANIMS := 24

static var _lite := -1


static func lite() -> bool:
	if _lite < 0:
		var on := RenderingServer.get_current_rendering_method() == "gl_compatibility"
		for a in OS.get_cmdline_user_args():
			if a == "--lite":
				on = true
			elif a == "--no-lite":
				on = false
		_lite = 1 if on else 0
	return _lite == 1


static func apply() -> void:
	if lite():
		Engine.max_physics_steps_per_frame = 3
