class_name SoundToggles
extends HBoxContainer
## 화면 맨 위 작은 단추 둘: 배경음 · 효과음 켜기/끄기 (2026-12-12, 사용자: "화면 가장 위에 배경끄기 효과음 끄기 이런 것이 있으면 좋겠다").
## 그림은 직접 그린다 (음표 · 스피커). 꺼지면 흐려지고 빨간 사선. 누르면 바로 저장된다.

const SZ := Vector2(18, 16)


func _ready() -> void:
	add_theme_constant_override("separation", 3)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for kind: String in ["music", "sfx"]:
		var b := _Btn.new()
		b.kind = kind
		b.custom_minimum_size = SZ
		b.tooltip_text = Loc.t("배경음 켜기/끄기") if kind == "music" else Loc.t("효과음 켜기/끄기")
		add_child(b)


class _Btn:
	extends Control
	var kind := "music"
	var _hover := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func() -> void: _hover = true; queue_redraw())
		mouse_exited.connect(func() -> void: _hover = false; queue_redraw())

	func _on() -> bool:
		return Save.music_on() if kind == "music" else Sfx.enabled

	func _gui_input(ev: InputEvent) -> void:
		var tap: bool = (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed)
		if tap:
			Save.set_sound(kind, not _on())
			if kind == "sfx" and _on():
				Sfx.play("select")
			queue_redraw()
			accept_event()

	func _draw() -> void:
		var on := _on()
		var bg := Color(0.1, 0.08, 0.16, 0.7)
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		if _hover:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.6, 0.5, 0.8, 0.6), false, 1.0)
		var c := Color(0.85, 0.82, 0.95) if on else Color(0.5, 0.48, 0.58)
		var m := size * 0.5
		if kind == "music":
			# 음표 두 개를 잇는 모양
			draw_circle(m + Vector2(-3.5, 3.5), 2.2, c)
			draw_circle(m + Vector2(3.5, 2.5), 2.2, c)
			draw_line(m + Vector2(-1.5, 3.5), m + Vector2(-1.5, -5), c, 1.2)
			draw_line(m + Vector2(5.5, 2.5), m + Vector2(5.5, -6), c, 1.2)
			draw_line(m + Vector2(-1.5, -5), m + Vector2(5.5, -6), c, 2.0)
		else:
			# 스피커 + 소리 줄
			draw_colored_polygon(PackedVector2Array([m + Vector2(-6, -2), m + Vector2(-3, -2), m + Vector2(1, -5.5),
				m + Vector2(1, 5.5), m + Vector2(-3, 2), m + Vector2(-6, 2)]), c)
			if on:
				draw_arc(m + Vector2(1, 0), 3.5, -0.9, 0.9, 8, c, 1.1)
				draw_arc(m + Vector2(1, 0), 6.0, -0.9, 0.9, 10, c, 1.1)
		if not on:
			draw_line(Vector2(3, size.y - 3), Vector2(size.x - 3, 3), Color(1.0, 0.35, 0.35), 1.6)
