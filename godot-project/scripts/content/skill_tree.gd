class_name SkillTree
extends RefCounted
## 技能樹規則（specs/BATTLE_FORMULAS.md F-12）。技能的位置寫在各 SkillDef.tree，這裡只管解鎖、升級、重置與舊存檔。

## 每位隊員三條路線：[名稱, 攻擊／防禦／輔助, 一句話說明]
const ROUTES := {
	"ludo": [["劍術", "攻擊", "越打越猛的單點爆發"], ["守護", "防禦", "站到前面，替隊友擋"], ["風之祈願", "輔助", "治療與加速"]],
	"marin": [["疾刃", "攻擊", "連擊、會心與流血"], ["照應", "防禦", "靠閃避和急救"], ["破綻", "輔助", "看穿弱點，癱瘓敵人"]],
}
const GATE := [0, 2, 5, 9, 14, 20]   ## 同一路線要投滿幾點才開放第 1～6 層
const PASSIVE_MAX := 3


static func has_tree(m: Dictionary) -> bool:
	return ROUTES.has(m.get("id", ""))


## 該隊員的全部技能，照層、路線排。
static func skills(m: Dictionary) -> Array:
	var id: String = m.get("id", "")
	var out := ContentDB.get_all_skills().filter(func(s): return s.tree.has(id))
	out.sort_custom(func(a, b): return a.tree[id][1] * 10 + a.tree[id][0] < b.tree[id][1] * 10 + b.tree[id][0])
	return out


static func is_starter(m: Dictionary, s: SkillDef) -> bool:
	var at: Array = s.tree.get(m.get("id", ""), [])
	return at.size() == 2 and at[0] == 0 and at[1] == 0


## 這條路線投了幾點（起始技能的第 1 級是送的，不算）。
static func spent(m: Dictionary, route: int) -> int:
	var n := 0
	for s in skills(m):
		if int(s.tree[m.id][0]) == route:
			n += int(m.sk.get(s.id, 0)) - int(is_starter(m, s))
	return n


static func max_lv(s: SkillDef) -> int:
	return PASSIVE_MAX if s.is_passive() else int(ContentDB.get_derived().skill_max_lv)


## 還差幾點才開放；0＝已開放。
static func missing(m: Dictionary, s: SkillDef) -> int:
	var at: Array = s.tree[m.id]
	return maxi(0, GATE[int(at[1])] - spent(m, int(at[0])))


static func can_learn(m: Dictionary, s: SkillDef) -> bool:
	return s.is_ready() and int(m.get("spts", 0)) > 0 and int(m.sk.get(s.id, 0)) < max_lv(s) and missing(m, s) == 0


static func learn(m: Dictionary, s: SkillDef) -> bool:
	if not can_learn(m, s): return false
	m.sk[s.id] = int(m.sk.get(s.id, 0)) + 1
	m.spts = int(m.spts) - 1
	return true


## 技能回到剛入隊的樣子，花掉的點數全數退還。
static func reset(m: Dictionary) -> void:
	if not has_tree(m): return
	var start := ContentDB.get_party_member(m.id).start_level
	m.sk = {}
	for s in skills(m):
		if is_starter(m, s): m.sk[s.id] = 1
	m.spts = (int(m.lv) - start) * int(ContentDB.get_derived().skill_points_per_level)


## 有屬性點欄位 pts 的是配點制的舊存檔：屬性依等級重算，技能點全退。
static func upgrade_save(m: Dictionary) -> void:
	if not m.has("pts"): return
	m.erase("pts")
	var def := ContentDB.get_party_member(m.get("id", ""))
	if def == null: return
	m.attrs = def.base.duplicate()
	for k in def.growth: m.attrs[k] = float(m.attrs.get(k, 0)) + float(def.growth[k]) * (int(m.lv) - def.start_level)
	reset(m)
