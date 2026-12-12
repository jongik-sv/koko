extends Node2D
## 파티원 방향 표시: 화면 밖에 있는 동료를 화면 가장자리의 화살표로 가리킨다.
## 직업 색 원 안에 직업 그림, 바깥쪽으로 화살촉, 옆에 이름과 거리(m).
## 쓰러진 동료는 빨갛게 깜빡이며 "!" 와 남은 초를 보여 준다 (일으키러 가야 하므로).
## 방장·참가자 모두 각자 화면에서 그린다 (플레이어 위치는 이미 동기화되어 있다). 전송량 없음.

const FONT := "res://assets/fonts/NanumGothic-Bold.ttf"
const MARGIN := 22.0
const PX_PER_M := 16.0 # 거리 표시: 16px = 1m

var game: Node
var _font: Font
var _icons := {} # 직업 -> 텍스처
var _clock := 0.0


func _ready() -> void:
	_font = load(FONT)


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func _icon(cls: String) -> Texture2D:
	if not _icons.has(cls):
		var d: Dictionary = ClassDefs.DEFS.get(cls, {})
		var path := "%s%s_idle_0.png" % [d.get("dir", ""), d.get("prefix", cls)]
		_icons[cls] = load(path) if ResourceLoader.exists(path) else null
	return _icons[cls]


func _draw() -> void:
	if game == null or game.local_player == null or game.players.size() < 2:
		return
	if game.state != Game.State.RUNNING:
		return
	var me: Player = game.local_player
	var xf := get_viewport().get_canvas_transform()
	var view := get_viewport().get_visible_rect().size
	var inner := Rect2(Vector2.ZERO, view).grow(-MARGIN)
	var mid := view * 0.5
	for p: Player in game.players:
		if p == me or not is_instance_valid(p):
			continue
		if not p.alive and not p.downed:
			continue
		var at: Vector2 = xf * (p.position + Vector2(0, -14))
		if Rect2(Vector2.ZERO, view).grow(-6.0).has_point(at):
			continue
		var dir := (at - mid).normalized()
		var t := INF
		if absf(dir.x) > 0.001:
			t = minf(t, (inner.size.x * 0.5) / absf(dir.x))
		if absf(dir.y) > 0.001:
			t = minf(t, (inner.size.y * 0.5) / absf(dir.y))
		var c := mid + dir * t
		var col: Color = ClassDefs.DEFS.get(p.class_id, {}).get("color", Color.WHITE)
		var down := p.downed
		var pulse := 0.5 + 0.5 * sin(_clock * (9.0 if down else 3.0))
		var ring := Color(1.0, 0.25, 0.25) if down and not p.second_wind else col
		if down and p.second_wind:
			ring = Color(0.5, 1.0, 0.6)
		var a := 0.85 + 0.15 * pulse
		# 원 + 직업 그림
		draw_circle(c, 11.0, Color(0.04, 0.03, 0.07, 0.82))
		draw_arc(c, 11.0, 0.0, TAU, 24, Color(ring.r, ring.g, ring.b, a), 2.0 if down else 1.5)
		if down:
			draw_arc(c, 13.5 + pulse * 3.0, 0.0, TAU, 24, Color(ring.r, ring.g, ring.b, 0.5 * (1.0 - pulse)), 1.5)
		var tex := _icon(p.class_id)
		if tex != null:
			var ts := tex.get_size()
			var k := 18.0 / maxf(ts.x, ts.y) * 1.6
			draw_texture_rect(tex, Rect2(c - ts * k * 0.5 + Vector2(0, 1), ts * k), false, Color(1, 1, 1, 0.5 if down else 1.0))
		# 화살촉
		var tip := c + dir * 17.0
		var side := dir.orthogonal() * 5.0
		draw_colored_polygon(PackedVector2Array([tip, c + dir * 12.0 + side, c + dir * 12.0 - side]), Color(ring.r, ring.g, ring.b, a))
		# 이름 · 거리 (화살표 안쪽, 화면 가운데 쪽으로)
		var m := int(round(me.position.distance_to(p.position) / PX_PER_M))
		var label := "%s %dm" % [_name(p), m]
		if down:
			label = (Loc.t("숨 %d초") if p.second_wind else Loc.t("! 쓰러짐 %d초")) % ceili(p.bleed_t)
		var fs := 9
		var w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if _font != null else 30.0
		var lp := c - dir * 22.0 - Vector2(w * 0.5, -3.0)
		lp.x = clampf(lp.x, 4.0, view.x - w - 4.0)
		lp.y = clampf(lp.y, 12.0, view.y - 4.0)
		if _font != null:
			var tc := Color(1.0, 0.55, 0.55) if down and not p.second_wind else Color(0.95, 0.93, 1.0)
			draw_string_outline(_font, lp, Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0.02, 0.01, 0.04, 0.9))
			draw_string(_font, lp, Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)
		if down and tex == null and _font != null:
			draw_string(_font, c + Vector2(-3, 4), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.4, 0.4))


func _name(p: Player) -> String:
	if Net.roster.has(p.peer_id):
		var n := String(Net.roster[p.peer_id].get("name", ""))
		if n != "":
			return n
	return String(p.display_name)
