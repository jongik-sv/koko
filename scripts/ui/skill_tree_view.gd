extends RefCounted
## '성장' 화면(MetaUi) 그림 조각들. class_name 없이 preload 로 쓴다:  const ST := preload("res://scripts/ui/skill_tree_view.gd")
##   ST.K      : 노드 상태 판정, 아이콘 고르기·그리기, 글 그리기 도우미 (static)
##   ST.Tab    : 위 줄 탭 하나 (직업 얼굴 / 성소 제단)
##   ST.Header : 직업 머리 (얼굴, 이름, 레벨 배지, 숙련 막대, 남은 포인트 보석) / 성소 머리
##   ST.SkillTree : 갈래 3개 × 노드 5개 (선, 노드, 이름, 비용 점, 배울 때 터지는 빛). 가리키기·누르기를 신호로 알린다
##   ST.Altars : 성소 제단 카드 7개
##   ST.Info   : 고른 노드·제단 자세히 (고정 칸, 툴팁 아님) + 버튼 두 개
## 조각은 그리기와 신호만 맡는다. 배우기·사기는 MetaUi 가 Save 로 한다.

const IG := preload("res://scripts/ui/item_grid.gd")
const CY := Color(0.25, 0.89, 1.0)
const GD := Color(1.0, 0.79, 0.29)
const MG := Color(1.0, 0.31, 0.72)
const MUTE := Color(0.7, 0.68, 0.8)
const BAD := Color(1.0, 0.45, 0.45)
const OK := Color(0.45, 1.0, 0.55)
const DIM := Color(0.42, 0.4, 0.48)
const INK := Color(0.02, 0.015, 0.04)
const SP := "res://assets/sprites/"

## 궁극 노드의 속성 -> 상태이상 아이콘 (갈래 문장으로도 쓴다)
const ELEM_ICON := {
	"fire": "icons/status_fire.png", "light": "icons/status_shock.png", "cold": "icons/status_freeze.png",
	"holy": "icons/status_judgment.png", "phys": "icons/status_stagger.png", "blade": "icons/status_bleed.png",
	"dark": "icons/status_root.png", "poison": "icons/status_poison.png",
}
const ELEM_NAME := {
	"fire": "화염", "light": "번개", "cold": "서리", "holy": "신성", "phys": "물리", "blade": "칼날", "dark": "암흑", "poison": "독",
}
## 능력치 노드 -> 그림 (둥근 판까지 그려진 48×48). 그림이 없으면 STAT_GLYPH 기호로 그린다
const STAT_TEX := {
	"hp": "icons/stat_hp.png", "armor": "icons/stat_armor.png", "might": "icons/stat_might.png",
	"crit": "icons/stat_crit.png", "ult_charge": "icons/stat_crit.png", "speed": "icons/stat_speed.png",
	"magnet": "icons/stat_magnet.png", "duration": "icons/stat_duration.png", "ult_time": "icons/stat_duration.png",
	"status": "icons/stat_status.png", "minion": "icons/stat_minion.png",
}
## 능력치 노드 -> 그린 기호 (그림이 없을 때)
const STAT_GLYPH := {
	"hp": "heart", "armor": "shield", "might": "sword", "crit": "star", "speed": "boots", "magnet": "magnet",
	"duration": "hourglass", "status": "swirl", "minion": "skull", "ult_charge": "star", "ult_time": "hourglass",
}
## 성소 제단 카드의 짧은 효과 (등급마다)
const ALTAR_SHORT := {
	"s_hp": "등급마다 체력 +5%", "s_might": "등급마다 피해 +5%", "s_gold": "등급마다 금화 +10%",
	"s_reroll": "다시 뽑기 +1번", "s_banish": "카드 지우기 +1번", "s_pick": "시작 카드 +1장", "s_revive": "쓰러지면 한 번 일어남",
}
## 성소 제단 -> [아이콘, 색]. 그림(받침돌까지 그려진 64×64)이 없으면 glyph 로 그린다
const ALTAR := {
	"s_hp": [{"tex": "icons/sanct_s_hp.png", "glyph": "heart"}, Color(1.0, 0.4, 0.45)],
	"s_might": [{"tex": "icons/sanct_s_might.png", "glyph": "sword"}, Color(1.0, 0.62, 0.3)],
	"s_gold": [{"tex": "icons/sanct_s_gold.png", "glyph": "star"}, Color(1.0, 0.82, 0.3)],
	"s_reroll": [{"tex": "icons/sanct_s_reroll.png", "glyph": "dice"}, Color(0.4, 0.85, 1.0)],
	"s_banish": [{"tex": "icons/sanct_s_banish.png", "glyph": "candle"}, Color(0.75, 0.55, 1.0)],
	"s_pick": [{"tex": "icons/sanct_s_pick.png", "glyph": "card"}, Color(0.45, 1.0, 0.8)],
	"s_revive": [{"tex": "icons/sanct_s_revive.png", "glyph": "ankh"}, Color(0.6, 1.0, 0.55)],
}
const ALTAR_TEX := "icons/sanct_altar.png"


# ================================================================ 도우미

class K:
	static var _tex := {}

	static func tex(path: String) -> Texture2D:
		var p := path if path.begins_with("res://") else SP + path
		if not _tex.has(p):
			_tex[p] = load(p) if ResourceLoader.exists(p) else null
		return _tex[p]

	## 노드 상태: {st, why}. st = have / can / swap / poor / order. Save.learn 과 같은 규칙
	static func node_state(cls: String, b: int, i: int) -> Dictionary:
		var c := Save.cls(cls)
		var bd: Dictionary = Meta.TREES[cls][b]
		var nid := Meta.node_id(bd.id, i)
		if c.nodes.has(nid):
			return {"st": "have", "why": ""}
		if i > 0 and not c.nodes.has(Meta.node_id(bd.id, i - 1)):
			return {"st": "order", "why": "앞 노드 「%s」부터 배우세요" % bd.nodes[i - 1][0]}
		var old := ""
		if Meta.is_cap(bd, i):
			old = held_cap(cls)
		var left := Save.points_left(cls) + (int(Meta.COST[4]) if old != "" else 0)
		var cost: int = Meta.COST[i]
		if left < cost:
			return {"st": "poor", "why": "포인트가 모자랍니다 (필요 %d, 남음 %d)" % [cost, Save.points_left(cls)]}
		if old != "":
			var f := Meta.find_node(cls, old)
			return {"st": "swap", "why": "궁극은 하나만: 「%s」와 바꿉니다" % f[0].nodes[f[1]][0]}
		return {"st": "can", "why": ""}

	## 지금 배운 궁극 노드 id (없으면 "")
	static func held_cap(cls: String) -> String:
		for n: String in Save.cls(cls).nodes:
			var f := Meta.find_node(cls, n)
			if not f.is_empty() and Meta.is_cap(f[0], f[1]):
				return n
		return ""

	## 내려놓을 수 있나 (갈래의 마지막으로 배운 노드만)
	static func can_unlearn(cls: String, b: int, i: int) -> bool:
		var c := Save.cls(cls)
		var bd: Dictionary = Meta.TREES[cls][b]
		return c.nodes.has(Meta.node_id(bd.id, i)) and (i == 4 or not c.nodes.has(Meta.node_id(bd.id, i + 1)))

	## 배울 수 있는 노드가 하나라도 있나 (탭의 알림 점)
	static func any_learnable(cls: String) -> bool:
		for b in Meta.TREES[cls].size():
			for i in 5:
				if node_state(cls, b, i).st == "can":
					return true
		return false

	## 노드 아이콘: {tex | glyph, badge, ult}
	static func node_icon(nd: Array) -> Dictionary:
		var mods: Dictionary = nd[2]
		if mods.has("cap"):
			var elem := str(mods.cap).get_slice(":", 1)
			return {"tex": ELEM_ICON.get(elem, "icons/status_physical.png"), "ult": true}
		for k: String in mods:
			if k.begins_with("start:"):
				return {"tex": weapon_icon(k.get_slice(":", 1)), "badge": "start"}
		for k: String in mods:
			if k.contains(":"):
				return {"tex": weapon_icon(k.get_slice(":", 1)), "badge": k.get_slice(":", 0)}
		for k: String in mods:
			if STAT_GLYPH.has(k):
				return {"tex": STAT_TEX[k], "glyph": STAT_GLYPH[k], "disc": true}
		return {"glyph": "star"}

	static func weapon_icon(wid: String) -> String:
		var w: Dictionary = Upgrades.WEAPONS.get(wid, {})
		return str(w.get("icon", ""))

	## 갈래 문장 = 그 갈래 궁극의 속성 아이콘
	static func branch_emblem(bd: Dictionary) -> String:
		var cap := str(bd.nodes[4][2].get("cap", ""))
		return ELEM_ICON.get(cap.get_slice(":", 1), "icons/status_physical.png")

	## 노드 효과 -> [[글, 색], ...]
	static func effect_rows(mods: Dictionary, ult_name: String) -> Array:
		var out: Array = []
		for k: String in mods:
			if k.begins_with("start:"):
				var w: Dictionary = Upgrades.WEAPONS.get(k.get_slice(":", 1), {})
				out.append(["판을 「%s」 들고 시작" % str(w.get("name", "?")), OK])
		if mods.has("cap"):
			var cap := str(mods.cap)
			var en: String = ELEM_NAME.get(cap.get_slice(":", 1), "")
			match cap.get_slice(":", 0):
				"blast": out.append(["%s: %s 폭발" % [ult_name, en], GD])
				"storm": out.append(["%s 동안: %s 낙하 공격" % [ult_name, en], GD])
				"freeze": out.append(["%s: 주변 적 2초 묶기 (%s)" % [ult_name, en], GD])
		for r: Array in IG.U.mod_rows(mods):
			out.append([r[0], IG.GOOD_MOD if r[1] else IG.BAD_MOD])
		return out

	# ------------------------------------------------------------ 그리기

	## 아이콘 하나를 rect 안에 (그림은 비율 유지, 캐릭터 그림(64×48)은 몸만 잘라서)
	static func draw_icon(ci: CanvasItem, spec: Dictionary, r: Rect2, mod := Color.WHITE) -> void:
		if spec.has("tex"):
			var t := tex(str(spec.tex))
			if t != null:
				var ts := t.get_size()
				var src := Rect2(Vector2.ZERO, ts)
				if is_equal_approx(ts.x, 64.0) and is_equal_approx(ts.y, 48.0):
					src = Rect2(10, 4, 44, 42) # 캐릭터 그림: 빈 둘레를 뺀다
				var k := minf(r.size.x / src.size.x, r.size.y / src.size.y)
				var sz := src.size * k
				ci.draw_texture_rect_region(t, Rect2(r.get_center() - sz * 0.5, sz), src, mod)
			else:
				glyph(ci, str(spec.get("glyph", "star")), r.get_center(), minf(r.size.x, r.size.y), mod)
		else:
			glyph(ci, str(spec.get("glyph", "star")), r.get_center(), minf(r.size.x, r.size.y), mod)
		var bdg := str(spec.get("badge", ""))
		if bdg != "":
			badge(ci, bdg, r.position + r.size * Vector2(0.82, 0.82), r.size.x * 0.34, mod)

	## 성소 제단 머리 그림 (그림이 없으면 그린 기호). c 가운데, s 칸 크기
	static func altar_icon(ci: CanvasItem, c: Vector2, s: float, mod := Color.WHITE) -> void:
		var t := tex(ALTAR_TEX)
		if t == null:
			glyph(ci, "altar", c, s, mod)
			return
		var k := maxf(floorf(s / t.get_height() * 2.0) * 0.5, 0.5) # 반 배수로 맞춰 점이 고르게
		var sz := t.get_size() * k
		ci.draw_texture_rect(t, Rect2((c - sz * 0.5).round(), sz), false, mod)

	## 무기 강화 표시 (아이콘 오른쪽 아래 작은 동그라미)
	static func badge(ci: CanvasItem, kind: String, c: Vector2, s: float, mod: Color) -> void:
		var bg := Color(0.05, 0.04, 0.07) * mod
		bg.a = mod.a
		ci.draw_circle(c, s * 0.62, bg)
		var col := (OK if kind == "start" else Color(1.0, 0.85, 0.45)) * mod
		ci.draw_arc(c, s * 0.62, 0.0, TAU, 14, col, 1.0)
		var h := s * 0.32
		match kind:
			"start": # 더하기
				ci.draw_line(c - Vector2(h, 0), c + Vector2(h, 0), col, 1.5)
				ci.draw_line(c - Vector2(0, h), c + Vector2(0, h), col, 1.5)
			"dmg": # 위 화살표
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, h * 0.4), c + Vector2(-h, h * 0.4)]), col)
			"area": # 넓어지는 고리
				ci.draw_arc(c, h, 0.0, TAU, 12, col, 1.0)
			"amt": # 점 두 개
				ci.draw_circle(c + Vector2(-h * 0.5, 0), h * 0.4, col)
				ci.draw_circle(c + Vector2(h * 0.5, 0), h * 0.4, col)
			"cd": # 시계
				ci.draw_arc(c, h, 0.0, TAU, 12, col, 1.0)
				ci.draw_line(c, c + Vector2(0, -h * 0.8), col, 1.0)
				ci.draw_line(c, c + Vector2(h * 0.6, 0), col, 1.0)

	## 그린 기호 (s = 칸 크기)
	static func glyph(ci: CanvasItem, kind: String, c: Vector2, s: float, mod := Color.WHITE) -> void:
		var u := s * 0.5
		match kind:
			"heart":
				var col := Color(1.0, 0.35, 0.42) * mod
				ci.draw_circle(c + Vector2(-u * 0.32, -u * 0.18), u * 0.36, col)
				ci.draw_circle(c + Vector2(u * 0.32, -u * 0.18), u * 0.36, col)
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.66, -u * 0.06), c + Vector2(u * 0.66, -u * 0.06), c + Vector2(0, u * 0.7)]), col)
				ci.draw_circle(c + Vector2(-u * 0.4, -u * 0.3), u * 0.1, Color(1, 0.85, 0.88, 0.9) * mod)
			"shield":
				var col := Color(0.6, 0.75, 1.0) * mod
				var pts := PackedVector2Array([c + Vector2(-u * 0.62, -u * 0.62), c + Vector2(u * 0.62, -u * 0.62), c + Vector2(u * 0.58, u * 0.05), c + Vector2(0, u * 0.72), c + Vector2(-u * 0.58, u * 0.05)])
				ci.draw_colored_polygon(pts, col.darkened(0.5))
				pts.append(pts[0])
				ci.draw_polyline(pts, col, 1.5)
				ci.draw_line(c + Vector2(0, -u * 0.5), c + Vector2(0, u * 0.5), col, 1.5)
			"sword":
				var bl := Color(0.88, 0.9, 0.98) * mod
				var gold := Color(1.0, 0.75, 0.3) * mod
				ci.draw_set_transform(c, -PI * 0.25)
				ci.draw_rect(Rect2(-u * 0.1, -u * 0.72, u * 0.2, u * 0.86), bl)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(-u * 0.1, -u * 0.72), Vector2(u * 0.1, -u * 0.72), Vector2(0, -u * 0.9)]), bl)
				ci.draw_rect(Rect2(-u * 0.34, u * 0.14, u * 0.68, u * 0.12), gold)
				ci.draw_rect(Rect2(-u * 0.07, u * 0.26, u * 0.14, u * 0.34), Color(0.55, 0.35, 0.22) * mod)
				ci.draw_circle(Vector2(0, u * 0.66), u * 0.09, gold)
				ci.draw_set_transform(Vector2.ZERO)
			"star":
				var col := Color(1.0, 0.9, 0.4) * mod
				var pts := PackedVector2Array()
				for k in 8:
					var a := -PI * 0.5 + PI * 0.25 * k
					var rr := u * (0.82 if k % 2 == 0 else 0.26)
					pts.append(c + Vector2(cos(a), sin(a)) * rr)
				ci.draw_colored_polygon(pts, col)
				ci.draw_circle(c, u * 0.14, Color(1, 1, 0.9) * mod)
			"boots": # 겹 화살 (빠르기)
				var col := Color(0.5, 1.0, 0.65) * mod
				for k in 2:
					var o := c + Vector2(-u * 0.3 + u * 0.45 * k, 0)
					ci.draw_polyline(PackedVector2Array([o + Vector2(-u * 0.3, -u * 0.55), o + Vector2(u * 0.25, 0), o + Vector2(-u * 0.3, u * 0.55)]), col, maxf(2.0, u * 0.22))
			"magnet":
				var col := Color(1.0, 0.35, 0.35) * mod
				ci.draw_arc(c + Vector2(0, -u * 0.05), u * 0.48, 0.0, PI, 12, col, u * 0.3)
				ci.draw_rect(Rect2(c + Vector2(-u * 0.63, -u * 0.6), Vector2(u * 0.3, u * 0.55)), col)
				ci.draw_rect(Rect2(c + Vector2(u * 0.33, -u * 0.6), Vector2(u * 0.3, u * 0.55)), col)
				ci.draw_rect(Rect2(c + Vector2(-u * 0.63, -u * 0.75), Vector2(u * 0.3, u * 0.18)), Color(0.85, 0.85, 0.9) * mod)
				ci.draw_rect(Rect2(c + Vector2(u * 0.33, -u * 0.75), Vector2(u * 0.3, u * 0.18)), Color(0.85, 0.85, 0.9) * mod)
			"hourglass":
				var fr := Color(0.85, 0.7, 0.45) * mod
				var sand := Color(1.0, 0.85, 0.45) * mod
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.45, -u * 0.6), c + Vector2(u * 0.45, -u * 0.6), c]), sand.darkened(0.35))
				ci.draw_colored_polygon(PackedVector2Array([c, c + Vector2(u * 0.45, u * 0.6), c + Vector2(-u * 0.45, u * 0.6)]), sand)
				ci.draw_line(c + Vector2(-u * 0.6, -u * 0.68), c + Vector2(u * 0.6, -u * 0.68), fr, 2.0)
				ci.draw_line(c + Vector2(-u * 0.6, u * 0.68), c + Vector2(u * 0.6, u * 0.68), fr, 2.0)
			"swirl": # 상태이상 (소용돌이)
				var col := Color(0.8, 0.5, 1.0) * mod
				var pts := PackedVector2Array()
				for k in 22:
					var a := float(k) * 0.55
					pts.append(c + Vector2(cos(a), sin(a)) * (u * 0.08 + u * 0.03 * k))
				ci.draw_polyline(pts, col, maxf(1.5, u * 0.16))
			"skull":
				var bone := Color(0.92, 0.9, 0.8) * mod
				var hole := Color(0.08, 0.05, 0.1) * mod
				hole.a = mod.a
				ci.draw_circle(c + Vector2(0, -u * 0.12), u * 0.55, bone)
				ci.draw_rect(Rect2(c + Vector2(-u * 0.32, u * 0.2), Vector2(u * 0.64, u * 0.42)), bone)
				ci.draw_circle(c + Vector2(-u * 0.22, -u * 0.08), u * 0.15, hole)
				ci.draw_circle(c + Vector2(u * 0.22, -u * 0.08), u * 0.15, hole)
				for k in 3:
					ci.draw_line(c + Vector2(-u * 0.16 + u * 0.16 * k, u * 0.35), c + Vector2(-u * 0.16 + u * 0.16 * k, u * 0.6), hole, 1.0)
			"dice":
				var face := Color(0.92, 0.95, 1.0) * mod
				var dot := Color(0.15, 0.3, 0.55) * mod
				dot.a = mod.a
				ci.draw_set_transform(c, 0.2)
				ci.draw_rect(Rect2(-u * 0.55, -u * 0.55, u * 1.1, u * 1.1), face)
				ci.draw_rect(Rect2(-u * 0.55, -u * 0.55, u * 1.1, u * 1.1), Color(0.4, 0.85, 1.0) * mod, false, 1.5)
				for p: Vector2 in [Vector2(-0.28, -0.28), Vector2(0.28, 0.28), Vector2(0, 0), Vector2(0.28, -0.28), Vector2(-0.28, 0.28)]:
					ci.draw_circle(p * u, u * 0.1, dot)
				ci.draw_set_transform(Vector2.ZERO)
			"candle":
				var wax := Color(0.85, 0.8, 0.95) * mod
				ci.draw_rect(Rect2(c + Vector2(-u * 0.22, -u * 0.15), Vector2(u * 0.44, u * 0.8)), wax)
				ci.draw_line(c + Vector2(0, -u * 0.15), c + Vector2(0, -u * 0.3), Color(0.2, 0.15, 0.2) * mod, 1.0)
				var fl := Color(0.75, 0.55, 1.0) * mod
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -u * 0.85), c + Vector2(u * 0.2, -u * 0.42), c + Vector2(0, -u * 0.28), c + Vector2(-u * 0.2, -u * 0.42)]), fl)
				ci.draw_circle(c + Vector2(0, -u * 0.42), u * 0.08, Color(1, 1, 1, 0.9) * mod)
			"card": # 준비된 출발 (카드 한 장 더)
				var cc := Color(0.45, 1.0, 0.8) * mod
				var back := Color(0.1, 0.2, 0.2) * mod
				back.a = mod.a
				ci.draw_set_transform(c + Vector2(u * 0.15, 0), 0.25)
				ci.draw_rect(Rect2(-u * 0.42, -u * 0.6, u * 0.84, u * 1.2), back)
				ci.draw_rect(Rect2(-u * 0.42, -u * 0.6, u * 0.84, u * 1.2), cc.darkened(0.4), false, 1.0)
				ci.draw_set_transform(c - Vector2(u * 0.12, 0), -0.12)
				ci.draw_rect(Rect2(-u * 0.42, -u * 0.6, u * 0.84, u * 1.2), back)
				ci.draw_rect(Rect2(-u * 0.42, -u * 0.6, u * 0.84, u * 1.2), cc, false, 1.5)
				var pts := PackedVector2Array()
				for k in 8:
					var a := -PI * 0.5 + PI * 0.25 * k
					pts.append(Vector2(cos(a), sin(a)) * u * (0.32 if k % 2 == 0 else 0.11))
				ci.draw_colored_polygon(pts, cc)
				ci.draw_set_transform(Vector2.ZERO)
			"ankh": # 두 번째 숨 (날개 달린 고리)
				var col := Color(0.6, 1.0, 0.55) * mod
				ci.draw_arc(c + Vector2(0, -u * 0.35), u * 0.25, 0.0, TAU, 12, col, maxf(1.5, u * 0.14))
				ci.draw_line(c + Vector2(0, -u * 0.1), c + Vector2(0, u * 0.75), col, maxf(1.5, u * 0.18))
				ci.draw_line(c + Vector2(-u * 0.5, u * 0.1), c + Vector2(u * 0.5, u * 0.1), col, maxf(1.5, u * 0.18))
			"altar": # 성소 탭: 제단과 불꽃
				var stone := Color(0.55, 0.5, 0.48) * mod
				ci.draw_rect(Rect2(c + Vector2(-u * 0.7, u * 0.45), Vector2(u * 1.4, u * 0.25)), stone.darkened(0.2))
				ci.draw_rect(Rect2(c + Vector2(-u * 0.45, u * 0.05), Vector2(u * 0.9, u * 0.42)), stone)
				ci.draw_rect(Rect2(c + Vector2(-u * 0.62, -u * 0.08), Vector2(u * 1.24, u * 0.16)), stone.lightened(0.15))
				var fl := GD * mod
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -u * 0.9), c + Vector2(u * 0.3, -u * 0.3), c + Vector2(0, -u * 0.1), c + Vector2(-u * 0.3, -u * 0.3)]), fl)
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -u * 0.55), c + Vector2(u * 0.13, -u * 0.28), c + Vector2(0, -u * 0.15), c + Vector2(-u * 0.13, -u * 0.28)]), Color(1, 0.95, 0.8) * mod)

	## 왕관 (궁극 노드 위)
	static func crown(ci: CanvasItem, c: Vector2, w: float, col: Color) -> void:
		var h := w * 0.55
		var pts := PackedVector2Array([c + Vector2(-w * 0.5, h * 0.5), c + Vector2(-w * 0.5, -h * 0.2), c + Vector2(-w * 0.25, h * 0.1),
			c + Vector2(0, -h * 0.5), c + Vector2(w * 0.25, h * 0.1), c + Vector2(w * 0.5, -h * 0.2), c + Vector2(w * 0.5, h * 0.5)])
		ci.draw_colored_polygon(pts, col)
		pts.append(pts[0])
		ci.draw_polyline(pts, INK, 1.0)
		ci.draw_circle(c + Vector2(0, -h * 0.5), 1.5, Color(1, 1, 0.9))

	## 마름모 점 (비용·등급)
	static func pip(ci: CanvasItem, c: Vector2, r: float, fill: Color, edge: Color) -> void:
		var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		if fill.a > 0.0:
			ci.draw_colored_polygon(pts, fill)
		pts.append(pts[0])
		ci.draw_polyline(pts, edge, 1.0)

	## 육각형 (뾰족한 쪽이 위)
	static func hex(c: Vector2, r: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for k in 6:
			var a := -PI * 0.5 + PI / 3.0 * k
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		return pts

	## 외곽선 있는 글 (pos = 왼쪽 위). align 0 왼쪽, 1 가운데, 2 오른쪽 (w 안에서)
	static func text(ci: CanvasItem, pos: Vector2, t: String, sz: int, col: Color, w := -1.0, align := 0, outline := 3) -> void:
		var f := IG.U.font()
		var ha: HorizontalAlignment = [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT][align]
		var base := pos + Vector2(0, f.get_ascent(sz))
		if outline > 0:
			ci.draw_string_outline(f, base, t, ha, w, sz, outline, INK)
		ci.draw_string(f, base, t, ha, w, sz, col)

	## 빛 퍼짐 (배울 때·살 때): 고리 + 사방으로 튀는 불티
	static func burst_draw(ci: CanvasItem, bursts: Array) -> void:
		for bu: Dictionary in bursts:
			var k: float = clampf(bu.t / 0.7, 0.0, 1.0)
			var col: Color = bu.col
			var e := 1.0 - pow(1.0 - k, 3.0)
			ci.draw_arc(bu.p, 8.0 + 30.0 * e, 0.0, TAU, 32, Color(col.r, col.g, col.b, (1.0 - k) * 0.9), 2.0 + 2.0 * (1.0 - k))
			ci.draw_arc(bu.p, 4.0 + 18.0 * e, 0.0, TAU, 24, Color(1, 1, 1, (1.0 - k) * 0.6), 1.0)
			for s: Array in bu.sparks:
				var d: Vector2 = s[0]
				var p: Vector2 = bu.p + d * (s[1] * e)
				var c2 := col.lightened(0.4)
				c2.a = 1.0 - k
				ci.draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), c2)

	static func burst_new(p: Vector2, col: Color) -> Dictionary:
		var sparks: Array = []
		for k in 16:
			var a := TAU * float(k) / 16.0 + randf_range(-0.15, 0.15)
			sparks.append([Vector2(cos(a), sin(a)), randf_range(18.0, 40.0)])
		return {"p": p, "t": 0.0, "col": col, "sparks": sparks}

	static func burst_tick(bursts: Array, dt: float) -> void:
		for bu: Dictionary in bursts:
			bu.t += dt
		for k in range(bursts.size() - 1, -1, -1):
			if bursts[k].t > 0.7:
				bursts.remove_at(k)


# ================================================================ 탭 하나 (직업 얼굴 / 성소 제단)

class Tab extends Control:
	signal pressed
	var cls := "" # "" = 성소
	var col := GD
	var selected := false
	var notify := false # 배울 수 있는 것이 있다 (작은 빛 점)
	var _hover := false
	var _por: ClassPortrait
	var _edge: Control
	var _t := 0.0

	func setup(c: String) -> void:
		cls = c
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true
		if c != "":
			col = ClassDefs.DEFS[c].color
			_por = ClassPortrait.new()
			_por.setup(c, 1)
			_por.dim = Color(0.62, 0.6, 0.7)
			add_child(_por)
		_edge = TabEdge.new(self) # 테두리·알림 점은 얼굴 그림 위에
		add_child(_edge)
		resized.connect(_lay)
		mouse_entered.connect(func() -> void:
			_hover = true
			queue_redraw()
			_edge.queue_redraw())
		mouse_exited.connect(func() -> void:
			_hover = false
			queue_redraw()
			_edge.queue_redraw())

	func _ready() -> void:
		_lay()

	func _lay() -> void:
		if _por != null:
			# 얼굴과 윗몸만 (발은 칸 아래로 잘린다)
			_por.position = Vector2(0, 0)
			_por.size = Vector2(size.x, 46)

	func set_selected(on: bool) -> void:
		selected = on
		if _por != null:
			_por.active = on
		queue_redraw()
		_edge.queue_redraw()

	func _process(dt: float) -> void:
		if is_visible_in_tree() and (selected or notify):
			_t += dt
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var bg := Color(0.07, 0.055, 0.08, 0.97)
		if selected:
			bg = Color(col.r * 0.16, col.g * 0.14, col.b * 0.18, 0.98)
		elif _hover:
			bg = bg.lightened(0.06)
		draw_rect(r, bg)
		# 밑에서 올라오는 직업 색 빛
		if selected:
			for k in 6:
				draw_rect(Rect2(0, size.y - 3 - k * 3, size.x, 3), Color(col.r, col.g, col.b, 0.05 * (6 - k)))
		if cls == "":
			var fl := 0.85 + 0.15 * sin(_t * 9.0) if selected else 0.6
			K.altar_icon(self, size * 0.5 + Vector2(0, 1), minf(size.x, size.y) * 0.8, Color(fl, fl, fl, 1.0))

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				pressed.emit()
				accept_event()


## 탭 테두리 덮개 (얼굴 그림 위에 테두리와 알림 점을 그린다)
class TabEdge extends Control:
	var tab: Tab

	func _init(t: Tab) -> void:
		tab = t
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _process(_dt: float) -> void:
		if is_visible_in_tree() and (tab.selected or tab.notify):
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var c := tab.col
		if tab.selected:
			draw_rect(r.grow(-1.0), c, false, 2.0)
			draw_rect(Rect2(2, size.y - 3, size.x - 4, 2), c.lightened(0.3))
		else:
			draw_rect(r.grow(-0.5), c.darkened(0.6) if not tab._hover else c.darkened(0.2), false, 1.0)
		if tab.notify:
			var k := 0.5 + 0.5 * sin(tab._t * 5.0)
			var p := Vector2(size.x - 5, 5)
			draw_circle(p, 4.0, Color(GD.r, GD.g, GD.b, 0.25 + 0.25 * k))
			draw_circle(p, 2.2, GD)


# ================================================================ 직업 머리 / 성소 머리

class Header extends Control:
	var cls := "" # "" = 성소
	var _por: ClassPortrait
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	## 갈래 수(직업 갈래 3 + 단련 1)에 맞춰 칸 너비를 나눈다
	func _nb() -> int:
		return Meta.TREES[cls].size() if Meta.TREES.has(cls) else 3

	func _colw() -> float:
		return (size.x - 8.0) / float(maxi(_nb(), 1))

	func set_cls(c: String) -> void:
		cls = c
		if _por != null:
			_por.queue_free()
			_por = null
		if c != "":
			_por = ClassPortrait.new()
			_por.setup(c, 1)
			_por.active = true
			_por.position = Vector2(2, -2)
			_por.size = Vector2(48, size.y + 2)
			add_child(_por)
		queue_redraw()

	func _process(dt: float) -> void:
		if is_visible_in_tree():
			_t += dt
			queue_redraw()

	func _draw() -> void:
		var h := size.y
		draw_style_box(IG.U.panel_box(), Rect2(Vector2.ZERO, size))
		if cls == "":
			_draw_sanct()
			return
		var d: Dictionary = ClassDefs.DEFS[cls]
		var col: Color = d.color
		var c := Save.cls(cls)
		var lv: int = c.level
		var maxed := lv >= Meta.MAX_CLASS_LEVEL
		# 얼굴 뒤 원 (직업 색)
		draw_circle(Vector2(26, h * 0.5), 19.0, Color(col.r, col.g, col.b, 0.1))
		draw_arc(Vector2(26, h * 0.5), 19.0, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.35), 1.0)
		K.text(self, Vector2(54, 5), str(d.name), 14, col)
		K.text(self, Vector2(54, 25), "%s · 궁극 %s" % [d.role, d.ult_name], 9, MUTE, -1, 0, 2)
		# 레벨 배지 (육각형)
		var bc := Vector2(206, h * 0.5)
		var hx := K.hex(bc, 17.0)
		draw_colored_polygon(hx, Color(0.12, 0.09, 0.06))
		var hx2 := hx.duplicate()
		hx2.append(hx[0])
		draw_polyline(hx2, GD, 2.0)
		draw_polyline(K.hex(bc, 13.5) + PackedVector2Array([K.hex(bc, 13.5)[0]]), GD.darkened(0.5), 1.0)
		K.text(self, bc + Vector2(-17, -10), str(lv), 14, Color(1, 0.95, 0.8), 34, 1)
		K.text(self, bc + Vector2(-17, 9), "레벨", 7, GD, 34, 1, 2)
		# 숙련 막대
		var bx := 232.0
		var bw := 150.0
		var need := Meta.class_xp_need(lv)
		var frac := 1.0 if maxed else clampf(float(c.xp) / float(maxi(need, 1)), 0.0, 1.0)
		K.text(self, Vector2(bx, 6), "직업 숙련", 9, MUTE, -1, 0, 2)
		K.text(self, Vector2(bx, 6), "최대 레벨" if maxed else "%d / %d" % [c.xp, need], 9, CY, bw, 2, 2)
		var br := Rect2(bx, 22, bw, 9)
		draw_rect(br, Color(0.03, 0.03, 0.05))
		if frac > 0.0:
			var fr := Rect2(br.position, Vector2(br.size.x * frac, br.size.y))
			draw_rect(fr, CY.darkened(0.35))
			draw_rect(Rect2(fr.position, Vector2(fr.size.x, 3)), CY.lightened(0.2))
			# 막대 끝 반짝임
			var gx := fr.end.x
			draw_rect(Rect2(gx - 2, br.position.y - 1, 2, br.size.y + 2), Color(1, 1, 1, 0.5 + 0.3 * sin(_t * 4.0)))
		draw_rect(br, Color(0.3, 0.28, 0.33), false, 1.0)
		for k in range(1, 4):
			var x := br.position.x + br.size.x * k / 4.0
			draw_line(Vector2(x, br.position.y + 1), Vector2(x, br.end.y - 1), Color(0, 0, 0, 0.45), 1.0)
		# 남은 포인트 보석
		var left := Save.points_left(cls)
		var tot := Meta.class_points(lv)
		var gx0 := 396.0
		K.text(self, Vector2(gx0, 6), "포인트", 9, MUTE, -1, 0, 2)
		K.text(self, Vector2(gx0, 6), "%d / %d" % [left, tot], 9, GD if left > 0 else MUTE, 128, 2, 2)
		var two := tot > 12 # 많으면 두 줄 (최대 레벨 30 = 30개 -> 15개씩, 간격을 좁힌다)
		var per := maxi(10, ceili(tot / 2.0))
		var gap := minf(9.0, 128.0 / float(per))
		for k in tot:
			var p := Vector2(gx0 + 4 + (k % per) * gap, (22.0 + (k / per) * 9.0) if two else 27.0)
			if k < left:
				var pulse := 0.5 + 0.5 * sin(_t * 3.0 + k * 0.6)
				draw_circle(p, 4.5, Color(GD.r, GD.g, GD.b, 0.15 + 0.15 * pulse))
				K.pip(self, p, 3.5, GD, Color(1, 0.95, 0.75))
			else:
				K.pip(self, p, 3.0, Color(0.16, 0.14, 0.18), Color(0.35, 0.32, 0.38))

	func _draw_sanct() -> void:
		var h := size.y
		draw_circle(Vector2(26, h * 0.5), 19.0, Color(GD.r, GD.g, GD.b, 0.1))
		var fl := 0.88 + 0.12 * sin(_t * 8.0)
		K.altar_icon(self, Vector2(26, h * 0.5), 32.0, Color(fl, fl, fl))
		K.text(self, Vector2(54, 5), "성소", 14, GD)
		K.text(self, Vector2(54, 25), "모든 직업이 함께 쓰는 제단 · 해골 금화로 올립니다", 9, MUTE, -1, 0, 2)
		var note := ["해골 금화: 판이 끝날 때 생존 시간·주운 금화만큼 (이기면 1.5배)", "체력·피해 제단은 협동 균형 때문에 각 +25% 까지"]
		for k in 2:
			K.text(self, Vector2(size.x - 300, 7 + k * 14), note[k], 8, MUTE.darkened(0.1), 292, 2, 2)


# ================================================================ 스킬 나무

class SkillTree extends Control:
	signal hovered(b: int, i: int) ## 진짜 마우스로 가리킴 (커서 옮기기)
	signal tapped(b: int, i: int, touch: bool) ## 왼쪽 누르기 (touch = 손가락)
	signal alt(b: int, i: int) ## 오른쪽 누르기

	const R := 13.0
	const RU := 17.0
	var cls := ""
	var cur := Vector2i(-1, -1) # 고른 노드 (갈래, 번호)
	var _t := 0.0
	var _bursts: Array = []
	var _lit := {} # 노드 id -> 배운 시각 (선이 차오르는 연출)
	var _hover := Vector2i(-1, -1)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	## 갈래 수(직업 갈래 3 + 단련 1)에 맞춰 칸 너비를 나눈다
	func _nb() -> int:
		return Meta.TREES[cls].size() if Meta.TREES.has(cls) else 3

	func _colw() -> float:
		return (size.x - 8.0) / float(maxi(_nb(), 1))

	func set_cls(c: String) -> void:
		cls = c
		_bursts.clear()
		_lit.clear()
		queue_redraw()

	func node_pos(b: int, i: int) -> Vector2:
		var y := 50.0 + i * 43.0 + (4.0 if i == 4 else 0.0)
		return Vector2(4.0 + b * _colw() + 26.0, y)

	func radius(i: int) -> float:
		return RU if i == 4 else R

	func burst(b: int, i: int) -> void:
		var bd: Dictionary = Meta.TREES[cls][b]
		_bursts.append(K.burst_new(node_pos(b, i), bd.color))
		_lit[Meta.node_id(bd.id, i)] = _t

	func _process(dt: float) -> void:
		if is_visible_in_tree():
			_t += dt
			K.burst_tick(_bursts, dt)
			queue_redraw()

	func _hit(p: Vector2) -> Vector2i:
		if cls == "":
			return Vector2i(-1, -1)
		for b in _nb():
			for i in 5:
				var np := node_pos(b, i)
				# 노드 동그라미 + 오른쪽 이름 칸까지 누를 수 있다
				var r := Rect2(np - Vector2(radius(i) + 3, radius(i) + 3), Vector2(_colw() - 10, radius(i) * 2 + 6))
				if r.has_point(p):
					return Vector2i(b, i)
		return Vector2i(-1, -1)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseMotion:
			var mm := ev as InputEventMouseMotion
			var h := _hit(mm.position)
			if h != _hover:
				_hover = h
				if h.x >= 0 and mm.device != InputEvent.DEVICE_ID_EMULATION:
					hovered.emit(h.x, h.y)
		elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			var mb := ev as InputEventMouseButton
			var h := _hit(mb.position)
			if h.x < 0:
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				tapped.emit(h.x, h.y, mb.device == InputEvent.DEVICE_ID_EMULATION)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				alt.emit(h.x, h.y)
				accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT:
			_hover = Vector2i(-1, -1)

	func _draw() -> void:
		draw_style_box(IG.U.panel_box(), Rect2(Vector2.ZERO, size))
		if cls == "":
			return
		var br: Array = Meta.TREES[cls]
		var states := []
		for b in _nb():
			var row := []
			for i in 5:
				row.append(K.node_state(cls, b, i))
			states.append(row)
		for b in _nb():
			_draw_branch(b, br[b], states[b])
		K.burst_draw(self, _bursts)

	func _draw_branch(b: int, bd: Dictionary, st: Array) -> void:
		var bc: Color = bd.color
		var x0 := 4.0 + b * _colw()
		var col_r := Rect2(x0 + 2, 4, _colw() - 4, size.y - 8)
		# 갈래 바탕 (아주 옅은 갈래 색) + 머리
		draw_rect(col_r, Color(bc.r, bc.g, bc.b, 0.035))
		var have_n := 0
		for i in 5:
			if st[i].st == "have":
				have_n += 1
		var hr := Rect2(x0 + 2, 4, _colw() - 4, 22)
		draw_rect(hr, Color(bc.r * 0.18, bc.g * 0.16, bc.b * 0.2, 0.9))
		draw_rect(Rect2(hr.position.x, hr.end.y - 1, hr.size.x, 1), Color(bc.r, bc.g, bc.b, 0.55))
		# 문장 (속성 아이콘 동그라미)
		var ec := Vector2(x0 + 15, 15)
		draw_circle(ec, 8.5, Color(0.04, 0.03, 0.05))
		draw_arc(ec, 8.5, 0.0, TAU, 20, bc, 1.0)
		K.draw_icon(self, {"tex": K.branch_emblem(bd)}, Rect2(ec - Vector2(6.5, 6.5), Vector2(13, 13)))
		K.text(self, Vector2(x0 + 28, 7), "%s 갈래" % bd.name, 11, bc)
		K.text(self, Vector2(x0 + 2, 8), "%d/5" % have_n, 9, bc if have_n > 0 else DIM, _colw() - 10, 2, 2)
		# 선 (머리 -> 노드 0 -> ... -> 노드 4)
		var top := Vector2(node_pos(b, 0).x, hr.end.y)
		_seg(top, node_pos(b, 0) - Vector2(0, R + 2), "have" if st[0].st == "have" else ("can" if st[0].st in ["can", "swap"] else "off"), bc, Meta.node_id(bd.id, 0))
		for i in 4:
			var a := node_pos(b, i) + Vector2(0, radius(i) + 2)
			var z := node_pos(b, i + 1) - Vector2(0, radius(i + 1) + 2 + (6.0 if i + 1 == 4 else 0.0))
			var mode := "off"
			if st[i + 1].st == "have":
				mode = "have"
			elif st[i].st == "have" and st[i + 1].st in ["can", "swap"]:
				mode = "can"
			elif st[i].st == "have":
				mode = "half"
			_seg(a, z, mode, bc, Meta.node_id(bd.id, i + 1))
		for i in 5:
			_draw_node(b, i, bd, st[i])

	## 갈래 선 한 토막. have = 갈래 색으로 빛남 (막 배웠으면 위에서부터 차오른다), can = 금빛 점선이 흐른다
	func _seg(a: Vector2, z: Vector2, mode: String, bc: Color, nid: String) -> void:
		draw_line(a, z, Color(0.13, 0.11, 0.15), 4.0)
		match mode:
			"have":
				var k := 1.0
				if _lit.has(nid):
					k = clampf((_t - float(_lit[nid])) / 0.3, 0.0, 1.0)
				var e := a.lerp(z, k)
				draw_line(a, e, Color(bc.r, bc.g, bc.b, 0.22), 7.0)
				draw_line(a, e, bc, 2.5)
				draw_line(a, e, bc.lightened(0.55), 1.0)
			"can":
				var n := int(a.distance_to(z) / 5.0)
				var off := fmod(_t * 14.0, 5.0)
				for k in n + 1:
					var y := a.y + off + k * 5.0
					if y + 2.0 > z.y:
						break
					draw_line(Vector2(a.x, y), Vector2(a.x, y + 2.0), GD, 2.0)
			"half":
				draw_line(a, z, Color(bc.r, bc.g, bc.b, 0.25), 2.0)
			_:
				draw_line(a, z, Color(0.24, 0.22, 0.27), 1.5)

	func _draw_node(b: int, i: int, bd: Dictionary, st: Dictionary) -> void:
		var bc: Color = bd.color
		var p := node_pos(b, i)
		var r := radius(i)
		var nd: Array = bd.nodes[i]
		var s: String = st.st
		var ult := Meta.is_cap(bd, i)
		var ico := K.node_icon(nd)
		var shaped := ico.has("badge") and not ult # 무기에 붙는 노드 = 육각형, 능력치 = 동그라미
		var pulse := 0.5 + 0.5 * sin(_t * 4.0 + b * 1.3 + i * 0.7)
		var sel := cur == Vector2i(b, i)
		# 겉 빛
		if s == "have":
			draw_circle(p, r + 7.0, Color(bc.r, bc.g, bc.b, 0.08))
			draw_circle(p, r + 4.0, Color(bc.r, bc.g, bc.b, 0.16))
		elif s == "can" or s == "swap":
			var gc := GD if s == "can" else MG
			draw_circle(p, r + 4.0 + 3.0 * pulse, Color(gc.r, gc.g, gc.b, 0.1 + 0.12 * pulse))
		# 몸
		var bg := Color(0.05, 0.045, 0.06)
		if s == "have":
			bg = Color(bc.r * 0.3, bc.g * 0.26, bc.b * 0.3).lerp(Color(0.05, 0.04, 0.06), 0.25)
		elif s in ["can", "swap"]:
			bg = Color(0.11, 0.09, 0.12)
		var edge := Color(0.27, 0.25, 0.3)
		var ew := 1.5
		match s:
			"have":
				edge = bc.lightened(0.15)
				ew = 2.5
			"can":
				edge = GD.lerp(Color(1, 1, 0.9), pulse * 0.5)
				ew = 2.0
			"swap":
				edge = MG.lerp(Color(1, 0.9, 1), pulse * 0.4)
				ew = 2.0
			"poor":
				edge = Color(0.46, 0.43, 0.5)
		if ult:
			var hx := K.hex(p, r)
			draw_colored_polygon(hx, bg)
			var o := hx.duplicate()
			o.append(hx[0])
			draw_polyline(o, edge, ew)
			var hi := K.hex(p, r - 4.0)
			hi.append(hi[0])
			draw_polyline(hi, Color(edge.r, edge.g, edge.b, 0.35), 1.0)
		elif shaped:
			var hx := K.hex(p, r)
			draw_colored_polygon(hx, bg)
			var o := hx.duplicate()
			o.append(hx[0])
			draw_polyline(o, edge, ew)
		else:
			draw_circle(p, r, bg)
			draw_arc(p, r, 0.0, TAU, 32, edge, ew)
			draw_arc(p, r - 3.0, 0.0, TAU, 28, Color(edge.r, edge.g, edge.b, 0.25), 1.0)
		# 아이콘
		var mod := Color.WHITE
		match s:
			"poor":
				mod = Color(0.62, 0.6, 0.66)
			"order":
				mod = Color(0.32, 0.31, 0.36, 0.85)
		var isz := r * (1.25 if ult else 1.3)
		if ico.get("disc", false) and K.tex(str(ico.tex)) != null:
			isz = 24.0 # 그림에 둥근 판이 있다: 안쪽 고리를 덮게 (48 의 딱 절반)
		K.draw_icon(self, ico, Rect2((p - Vector2(isz, isz) * 0.5).round(), Vector2(isz, isz)), mod)
		if ult:
			K.crown(self, p + Vector2(0, -r - 3.0), 13.0, GD if s == "have" else (GD.darkened(0.2) if s in ["can", "swap"] else Color(0.4, 0.36, 0.3)))
		if s == "order":
			# 자물쇠
			var lp := p + Vector2(r * 0.62, r * 0.62)
			draw_arc(lp + Vector2(0, -2), 2.5, PI, TAU, 8, Color(0.6, 0.58, 0.62), 1.2)
			draw_rect(Rect2(lp + Vector2(-3.5, -2), Vector2(7, 5.5)), Color(0.5, 0.48, 0.52))
		# 고른 노드: 도는 금빛 꺾쇠
		if sel:
			var rr := r + 6.0
			var a0 := _t * 1.6
			for k in 4:
				var a := a0 + PI * 0.5 * k
				draw_arc(p, rr, a - 0.42, a + 0.42, 8, Color(1, 0.95, 0.75), 2.0)
		elif _hover == Vector2i(b, i):
			draw_arc(p, r + 5.0, 0.0, TAU, 32, Color(1, 1, 1, 0.3), 1.0)
		# 이름 + 비용 점
		var tx := p.x + r + 7.0
		var tw := 4.0 + b * _colw() + _colw() - tx - 2.0
		var nm: String = nd[0]
		if ult:
			nm = nm.trim_prefix("궁극 · ")
		var tc := Color(0.5, 0.48, 0.55)
		match s:
			"have":
				tc = bc.lightened(0.35)
			"can", "swap":
				tc = Color(0.97, 0.95, 1.0)
			"poor":
				tc = MUTE.darkened(0.1)
		# 칸이 좁으면(갈래 4개) 이름 글자를 줄여 옆 칸을 넘지 않게
		var fs := 10
		while fs > 7 and IG.U.font().get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > tw:
			fs -= 1
		K.text(self, Vector2(tx, p.y - 12), nm, fs, tc, tw)
		var px := tx + 3.0
		if ult:
			K.text(self, Vector2(tx, p.y + 2), "궁극", 8, GD if s != "order" else DIM, -1, 0, 2)
			px += 22.0
		var cost: int = Meta.COST[i]
		for k in cost:
			var pc := Vector2(px + k * 8.0, p.y + 7.0)
			if s == "have":
				K.pip(self, pc, 3.0, bc, bc.lightened(0.4))
			elif s in ["can", "swap"]:
				K.pip(self, pc, 3.0, Color(0.25, 0.2, 0.08), GD)
			else:
				K.pip(self, pc, 3.0, Color(0.1, 0.09, 0.12), Color(0.36, 0.33, 0.4))


# ================================================================ 성소 제단 카드

class Altars extends Control:
	signal hovered(i: int)
	signal tapped(i: int, touch: bool)

	const COLS := 4
	var cur := -1
	var _t := 0.0
	var _bursts: Array = []
	var _hover := -1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func card_rect(i: int) -> Rect2:
		var gap := 6.0
		var w := (size.x - 12.0 - gap * (COLS - 1)) / COLS
		var h := (size.y - 12.0 - gap) / 2.0
		return Rect2(6.0 + (i % COLS) * (w + gap), 6.0 + (i / COLS) * (h + gap), w, h)

	func burst(i: int) -> void:
		var d: Dictionary = Meta.SANCT[i]
		_bursts.append(K.burst_new(card_rect(i).position + Vector2(card_rect(i).size.x * 0.5, 30), ALTAR[d.id][1]))

	func _process(dt: float) -> void:
		if is_visible_in_tree():
			_t += dt
			K.burst_tick(_bursts, dt)
			queue_redraw()

	func _hit(p: Vector2) -> int:
		for i in Meta.SANCT.size():
			if card_rect(i).has_point(p):
				return i
		return -1

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseMotion:
			var mm := ev as InputEventMouseMotion
			var h := _hit(mm.position)
			if h != _hover:
				_hover = h
				if h >= 0 and mm.device != InputEvent.DEVICE_ID_EMULATION:
					hovered.emit(h)
		elif ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var h := _hit(mb.position)
				if h >= 0:
					tapped.emit(h, mb.device == InputEvent.DEVICE_ID_EMULATION)
					accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT:
			_hover = -1

	func _draw() -> void:
		draw_style_box(IG.U.panel_box(), Rect2(Vector2.ZERO, size))
		for i in Meta.SANCT.size():
			_card(i)
		# 여덟째 칸: 금화 안내
		var r := card_rect(7)
		draw_rect(r, Color(0.04, 0.035, 0.05, 0.9))
		draw_rect(r.grow(-0.5), Color(0.2, 0.18, 0.16), false, 1.0)
		K.draw_icon(self, {"tex": "items/coin.png"}, Rect2(r.get_center() + Vector2(-12, -38), Vector2(24, 24)))
		K.text(self, r.position + Vector2(4, r.size.y * 0.5 - 8), "가진 해골 금화", 9, MUTE, r.size.x - 8, 1, 2)
		K.text(self, r.position + Vector2(4, r.size.y * 0.5 + 6), str(int(Save.data.coins)), 14, GD, r.size.x - 8, 1)
		K.burst_draw(self, _bursts)

	func _card(i: int) -> void:
		var d: Dictionary = Meta.SANCT[i]
		var r := card_rect(i)
		var rank := Save.sanct_rank(d.id)
		var mx: int = d.max
		var full := rank >= mx
		var cost := Meta.sanct_cost(d.id, rank)
		var afford := not full and int(Save.data.coins) >= cost
		var ac: Color = ALTAR[d.id][1]
		var sel := cur == i
		var hov := _hover == i
		var bg := Color(0.06, 0.05, 0.07, 0.96)
		if rank > 0:
			bg = Color(ac.r * 0.1, ac.g * 0.08, ac.b * 0.1, 0.96).lerp(bg, 0.4)
		if hov or sel:
			bg = bg.lightened(0.05)
		draw_rect(r, bg)
		# 받침대 (돌 제단) + 떠 있는 아이콘. 제단 그림이 있으면 받침돌까지 그림 하나로
		var cx := r.position.x + r.size.x * 0.5
		var base_y := r.position.y + 46.0
		var spec: Dictionary = ALTAR[d.id][0]
		var whole := K.tex(str(spec.get("tex", ""))) != null
		var lit := rank > 0
		var pulse := 0.5 + 0.5 * sin(_t * 2.5 + i)
		var ic := Vector2(cx, base_y - 26 + sin(_t * 2.0 + i * 0.8) * 1.5)
		if whole:
			ic = Vector2(cx, base_y - 24) # 그림 속 문장 높이
		else:
			var stone := Color(0.34, 0.31, 0.3) if rank > 0 else Color(0.22, 0.2, 0.21)
			draw_rect(Rect2(cx - 22, base_y, 44, 5), stone.darkened(0.25))
			draw_rect(Rect2(cx - 15, base_y - 9, 30, 9), stone)
			draw_rect(Rect2(cx - 19, base_y - 12, 38, 4), stone.lightened(0.15))
		if lit:
			draw_circle(ic, 15.0 + 2.0 * pulse, Color(ac.r, ac.g, ac.b, 0.1 + 0.06 * pulse))
			draw_circle(ic, 10.0, Color(ac.r, ac.g, ac.b, 0.14))
		else:
			draw_circle(ic, 12.0, Color(ac.r, ac.g, ac.b, 0.06))
		var imod := Color.WHITE if (lit or afford) else Color(0.55, 0.53, 0.6)
		if whole:
			K.draw_icon(self, spec, Rect2(Vector2(roundf(cx - 24.0), base_y - 43.0), Vector2(48, 48)), imod)
		else:
			K.draw_icon(self, spec, Rect2(ic - Vector2(13, 13), Vector2(26, 26)), imod)
		# 이름, 등급 점, 값
		K.text(self, r.position + Vector2(2, 53), str(d.name), 10, ac.lightened(0.2) if lit else Color(0.85, 0.82, 0.92), r.size.x - 4, 1)
		var pw := 9.0
		var px0 := cx - (mx - 1) * pw * 0.5
		for k in mx:
			var pc := Vector2(px0 + k * pw, r.position.y + 73)
			if k < rank:
				K.pip(self, pc, 3.5, ac, ac.lightened(0.5))
			else:
				K.pip(self, pc, 3.5, Color(0.1, 0.09, 0.12), Color(0.38, 0.35, 0.42))
		K.text(self, Vector2(r.position.x + 2, r.position.y + 81), str(ALTAR_SHORT.get(d.id, "")), 8, MUTE.darkened(0.05) if lit else DIM.lightened(0.1), r.size.x - 4, 1, 2)
		var py := r.end.y - 20.0
		if full:
			K.text(self, Vector2(r.position.x + 2, py), "최대 등급", 10, CY, r.size.x - 4, 1)
		else:
			var t := str(cost)
			var tw := IG.U.text_w(t, 11) + 14.0
			var x := cx - tw * 0.5
			K.draw_icon(self, {"tex": "items/coin.png"}, Rect2(x, py + 1, 11, 11), Color.WHITE if afford else Color(0.6, 0.55, 0.55))
			K.text(self, Vector2(x + 14, py), t, 11, GD if afford else BAD)
		# 테두리
		var ec := ac.darkened(0.45) if lit else Color(0.27, 0.24, 0.22)
		if afford:
			ec = GD.darkened(0.3).lerp(GD, pulse * 0.6)
		draw_rect(r.grow(-0.5), ec, false, 1.0 if not afford else 1.5)
		if sel:
			var k := minf(r.size.x, r.size.y) * 0.2
			for cx2: float in [r.position.x, r.end.x]:
				for cy2: float in [r.position.y, r.end.y]:
					var sx := 1.0 if cx2 == r.position.x else -1.0
					var sy := 1.0 if cy2 == r.position.y else -1.0
					draw_line(Vector2(cx2, cy2), Vector2(cx2 + sx * k, cy2), GD, 2.0)
					draw_line(Vector2(cx2, cy2), Vector2(cx2, cy2 + sy * k), GD, 2.0)
			draw_rect(r.grow(-1.5), Color(1, 0.95, 0.75, 0.5), false, 1.0)
		elif hov:
			draw_rect(r.grow(-1.5), Color(1, 1, 1, 0.25), false, 1.0)


# ================================================================ 자세히 보기 (고정 칸)

class Info extends Control:
	signal act ## 큰 버튼 (배우기·올리기)
	signal act2 ## 작은 버튼 (내려놓기)

	var _icon: Control
	var _spec := {}
	var _frame_col := GD
	var _lines: Control
	var _btn: Button
	var _btn2: Button
	var _t := 0.0
	var _name_lines: Array = []
	var _sub := ""
	var _pips: Array = [] # [개수, 채운 개수, 색]
	var used_h := 0.0 ## 글 칸에 쓴 높이 (넘치는지 시험용)

	func build(sz: Vector2) -> void:
		size = sz
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_lines = Control.new()
		_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lines.position = Vector2(8, 52)
		_lines.size = Vector2(sz.x - 16, sz.y - 52 - 62)
		_lines.clip_contents = true
		add_child(_lines)
		_btn = IG.U.button(self, "", GD, func() -> void: act.emit(), 11)
		IG.U.place(_btn, Vector2(8, sz.y - 58), Vector2(sz.x - 16, 26))
		_btn2 = IG.U.button(self, "", MUTE, func() -> void: act2.emit(), 9)
		IG.U.place(_btn2, Vector2(8, sz.y - 28), Vector2(sz.x - 16, 20))

	func _process(dt: float) -> void:
		if is_visible_in_tree():
			_t += dt
			queue_redraw()

	## d: icon(spec), col, name, sub, state, state_col, desc, effects[[글, 색]], btn, btn_on, btn_col, btn2, btn2_on
	func show_data(d: Dictionary) -> void:
		_spec = d.get("icon", {})
		_frame_col = d.get("col", GD)
		for c in _lines.get_children():
			c.queue_free()
		var w := _lines.size.x
		var y := 0.0
		y = _add(y, [str(d.get("state", ""))], 10, d.get("state_col", MUTE), w)
		for ln: String in IG.U.fit_lines(str(d.get("why", "")), 9, w):
			y = _add(y, [ln], 9, d.get("state_col", MUTE), w)
		y += 4.0
		var sep := ColorRect.new()
		sep.color = IG.FRAME.darkened(0.2)
		sep.position = Vector2(0, y)
		sep.size = Vector2(w, 1)
		_lines.add_child(sep)
		y += 5.0
		y = _add(y, IG.U.fit_lines(str(d.get("desc", "")), 9, w, true), 9, IG.DESC_COL, w)
		var eff: Array = d.get("effects", [])
		if not eff.is_empty():
			y += 5.0
			y = _add(y, ["효과"], 9, MUTE, w)
			for e: Array in eff:
				y = _add(y, IG.U.fit_lines("· " + str(e[0]), 9, w), 9, e[1], w)
		var extra: Array = d.get("extra", [])
		for e: Array in extra:
			y += 3.0
			y = _add(y, IG.U.fit_lines(str(e[0]), 9, w), 9, e[1], w)
		used_h = y
		# 이름 (두 줄까지)
		var nl := IG.U.fit_lines(str(d.get("name", "")), 12, size.x - 58)
		_name_lines = nl.slice(0, 2)
		_sub = str(d.get("sub", ""))
		_pips = d.get("pips", [])
		_btn.text = str(d.get("btn", ""))
		_btn.visible = _btn.text != ""
		_btn.disabled = not bool(d.get("btn_on", false))
		IG.U.set_btn_color(_btn, d.get("btn_col", GD))
		_btn2.text = str(d.get("btn2", ""))
		_btn2.visible = _btn2.text != ""
		_btn2.disabled = not bool(d.get("btn2_on", false))
		queue_redraw()

	func _add(y: float, lines: Array, sz: int, col: Color, w: float) -> float:
		for ln: Variant in lines:
			var l := IG.U.label(_lines, sz, col, 2, sz <= 9)
			l.text = str(ln)
			l.clip_text = true
			l.position = Vector2(0, y)
			l.size = Vector2(w, sz + 4)
			y += sz + 4.0
		return y

	func _draw() -> void:
		draw_style_box(IG.U.panel_box(), Rect2(Vector2.ZERO, size))
		if _spec.is_empty():
			return
		# 아이콘 칸
		var ir := Rect2(8, 8, 38, 38)
		var fc := _frame_col
		draw_rect(ir, Color(fc.r * 0.14, fc.g * 0.12, fc.b * 0.16, 1.0))
		var k := 0.5 + 0.5 * sin(_t * 3.0)
		draw_rect(ir.grow(2.0), Color(fc.r, fc.g, fc.b, 0.12 + 0.1 * k), false, 2.0)
		draw_rect(ir, fc, false, 1.5)
		K.draw_icon(self, _spec, ir.grow(-6.0))
		var y := 7.0
		for ln: String in _name_lines:
			K.text(self, Vector2(52, y), ln, 12, Color(1, 0.97, 0.9), size.x - 58)
			y += 15.0
		K.text(self, Vector2(52, maxf(y + 1.0, 24.0)), _sub, 9, fc.lightened(0.2), size.x - 58, 0, 2)
		if _pips.size() >= 3:
			var n: int = _pips[0]
			var f: int = _pips[1]
			var pc: Color = _pips[2]
			var py := maxf(y + 1.0, 24.0) + 15.0
			if py < 50.0:
				for i in n:
					var p := Vector2(56 + i * 9.0, py)
					if i < f:
						K.pip(self, p, 3.5, pc, pc.lightened(0.4))
					else:
						K.pip(self, p, 3.5, Color(0.12, 0.1, 0.13), Color(0.4, 0.37, 0.44))
