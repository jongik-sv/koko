class_name Power
## 전투력 · 공격력 · 방어력 (2026-12-12, 사용자: "전투력 계산해주면 좋겠는데 그리고 상태창에 공격력, 방어력의 수치도 보여주면 좋겠어.
## 사람들이 이런거 비교하기 좋아하잖아"). 보여 주기용 숫자로, 전투 계산에는 쓰지 않는다.
##   공격력 = 100 × 피해 배율(직업 power 포함) × (1 + 치명타 확률) × (1 + 공격 속도)   (치명타는 2배 피해)
##   방어력 = 100 × (1 / ((1 - 받는 피해 감소) × (1 - 회피)) - 1)                    (방어 100 = 받는 피해 절반)
##   전투력 = 공격력 × 체력 × (1 + 방어력/100) / 10                                    (때리는 힘 × 버티는 힘)
## 2026-12-12 자동 장착(사용자: "아이템 자동 장착하면 알아서 가장 좋은 아이템을 입도록")이 이 점수로 고르므로
## 피해에 닿는 옵션(범위·지속·투사체·보스 피해·상태이상·궁극기 충전·이 직업 스킬 레벨)은 공격력에,
## 흡수·회복·이동 속도는 버티는 힘에 조금씩 넣는다 (안 넣으면 그런 옵션 장비를 자동 장착이 벗겨 버린다)

const LEVEL_BONUS := 0.01 # Player.LEVEL_BONUS 와 같게


static func calc(cls: String, mods: Dictionary, level := 1) -> Dictionary:
	var d: Dictionary = ClassDefs.DEFS.get(cls, ClassDefs.DEFS["mage"])
	var lb := LEVEL_BONUS * maxi(level - 1, 0)
	var might := (1.0 + _f(mods, "might") + lb) * float(d.get("power", 1.0))
	var crit := clampf(float(d.crit) + _f(mods, "crit"), 0.0, 1.0)
	var haste := maxf(_f(mods, "haste"), -0.5)
	var hp := float(d.hp) * (1.0 + _f(mods, "hp") + lb)
	var armor := minf(float(d.armor) + _f(mods, "armor"), Player.ARMOR_CAP)
	var dodge := clampf(_f(mods, "dodge"), 0.0, 0.3)
	return make(might, crit, haste, hp, armor, dodge, util(cls, mods))


## 피해·버팀에 닿는 나머지 옵션 -> [공격 배수, 버팀 배수]
static func util(cls: String, mods: Dictionary) -> Vector2:
	var d: Dictionary = ClassDefs.DEFS.get(cls, ClassDefs.DEFS["mage"])
	var skills: Array = d.get("skills", [])
	var lv := 0.0
	for k: String in mods:
		if k.begins_with("lvl:") and skills.has(k.get_slice(":", 1)):
			lv += _f(mods, k)
	lv += _f(mods, "lvl_all") * skills.size()
	var a := (1.0 + 0.4 * _f(mods, "area")) * (1.0 + 0.25 * _f(mods, "duration")) * (1.0 + 0.15 * _f(mods, "amount")) \
		* (1.0 + 0.25 * _f(mods, "boss")) * (1.0 + 0.2 * _f(mods, "status")) * (1.0 + 0.1 * _f(mods, "ult_charge")) \
		* (1.0 + 0.05 * lv) * (1.0 + 0.1 * _f(mods, "minion"))
	var s := (1.0 + 4.0 * _f(mods, "leech") + 6.0 * _f(mods, "regen")) * (1.0 + 0.3 * maxf(_f(mods, "speed"), -0.5))
	return Vector2(maxf(a, 0.1), maxf(s, 0.1))


## 판 안: 캐릭터의 지금 값으로 (레벨·스킬·장비·버프 포함)
static func of_player(p: Node) -> Dictionary:
	var haste: float = p.m("haste") + p.buff("haste") + p.buff("all") * 0.5
	return make(p.might(), p.crit_chance(), haste, p.max_hp, p.armor(), clampf(p.m("dodge"), 0.0, 0.3), util(str(p.class_id), p.mods))


static func make(might: float, crit: float, haste: float, hp: float, armor: float, dodge: float, u := Vector2.ONE) -> Dictionary:
	var atk := 100.0 * might * (1.0 + clampf(crit, 0.0, 1.0)) * (1.0 + haste) * u.x
	var def := 100.0 * (1.0 / maxf((1.0 - armor) * (1.0 - dodge), 0.05) - 1.0)
	var score := atk * hp * (1.0 + def / 100.0) * u.y / 10.0
	return {"power": roundi(score), "score": score, "atk": roundi(atk), "def": roundi(def),
		"hp": roundi(hp), "crit": crit, "armor": armor}


## 자동 장착: 칸마다 가방(+입은 것)에서 전투력이 가장 오르는 것을 고르고, 바뀌는 게 없을 때까지 몇 번 돈다.
## 같으면 지금 입은 것을 둔다. 반지는 칸만 바뀐 경우 그대로 둔다. 돌려주는 것: 칸 -> 아이템
static func best(cls: String, worn: Dictionary, items: Array) -> Dictionary:
	var cur := worn.duplicate()
	var base := Meta.mods_for(cls, Save.loadout(cls))
	var sc := func(w: Dictionary) -> float:
		return float(calc(cls, Equipment.merge(base, Equipment.mods_of(w))).score)
	var now: float = sc.call(cur)
	for _pass in 4:
		var moved := false
		for slot: String in Equipment.SLOTS:
			var used := {}
			for s2: String in cur:
				if s2 != slot:
					used[str(cur[s2].get("id", ""))] = true
			for it: Variant in items:
				if not it is Dictionary or not Equipment.fits(it, slot) or used.has(str(it.get("id", ""))):
					continue
				if cur.has(slot) and str(cur[slot].get("id", "")) == str(it.get("id", "")):
					continue
				var t := cur.duplicate()
				t[slot] = it
				var v: float = sc.call(t)
				if v > now * 1.0005 + 0.01:
					now = v
					cur = t
					moved = true
		if not moved:
			break
	# 반지가 서로 자리만 바뀌었으면 원래 자리로
	if cur.has("ring1") and cur.has("ring2") and worn.has("ring1") and worn.has("ring2"):
		if str(cur.ring1.get("id", "")) == str(worn.ring2.get("id", "")) or str(cur.ring2.get("id", "")) == str(worn.ring1.get("id", "")):
			var r: Variant = cur.ring1
			cur.ring1 = cur.ring2
			cur.ring2 = r
	return cur


## 메뉴: 이 직업의 스킬 트리·성소 + 입은 장비
static func of_class(cls: String, worn: Dictionary) -> Dictionary:
	var md := Equipment.merge(Meta.mods_for(cls, Save.loadout(cls)), Equipment.mods_of(worn))
	return calc(cls, md)


static func _f(m: Dictionary, k: String) -> float:
	var v: Variant = m.get(k, 0.0)
	return float(v) if (v is float or v is int) else 0.0


## 큰 수에 쉼표 (12,345)
static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
