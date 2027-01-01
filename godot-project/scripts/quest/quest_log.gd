class_name QuestLog
extends RefCounted
## 任務狀態查詢與獎勵發放。只讀既有旗標，不增加存檔欄位，舊存檔讀進來就有正確進度。

const KIND_NAME := {"main": "主線", "guild": "委託", "side": "支線"}
const TRACK_KEY := "q_track"   ## GameState.flags 內存任務 id（String，同 eqTitle 的做法）

## 第一章場景連通（給指引箭頭找路用）；tests/check_quests.gd 會和場景的出口節點對照。
const LINKS := {
	"Town": ["EFA", "NMA"], "Home": [], "Loft": [],
	"EFA": ["Town", "EFB"], "EFB": ["EFA", "EFE", "EFC"], "EFC": ["EFB", "EFD"], "EFD": ["EFC"],
	"EFE": ["EFB", "EFH", "EFG", "EFF"], "EFF": ["EFE"], "EFG": ["EFE"], "EFH": ["EFE", "EFI"], "EFI": ["EFH"],
	"NMA": ["Town", "NMB"], "NMB": ["NMA", "NMC", "NMD"], "NMC": ["NMB", "NME"], "NMD": ["NMB", "NME"],
	"NME": ["NMC", "NMD", "NMF"], "NMF": ["NME"],
}


static func ok(when: String) -> bool:
	return FlagMatcher.matches(GameState.match_state(), when)


static func is_done(q: QuestDef) -> bool:
	return ok(q.done_when)


static func is_active(q: QuestDef) -> bool:
	return ok(q.start_when) and not is_done(q)


static func active() -> Array[QuestDef]:
	return ContentDB.get_all_quests().filter(is_active)


static func finished() -> Array[QuestDef]:
	return ContentDB.get_all_quests().filter(is_done)


## 現在該做的步驟：循序任務＝第一個未完成的必做步驟；parallel＝全部未完成的步驟。
static func current_steps(q: QuestDef) -> Array[QuestStep]:
	var out: Array[QuestStep] = []
	for s in q.steps.slice(0 if q.parallel else _reached(q)):
		if s.optional or ok(s.done_when):
			continue
		out.append(s)
		if not q.parallel:
			break
	return out


## 循序任務走到第幾步：後面的步驟成立，就當前面的都做過了（舊存檔沒有新步驟的旗標）。
static func _reached(q: QuestDef) -> int:
	for i in range(q.steps.size() - 1, -1, -1):
		if not q.steps[i].optional and ok(q.steps[i].done_when):
			return i + 1
	return 0


## 任務頁要列的步驟：做過的、現在的；循序任務不預告後面的步驟，免得破梗。
static func visible_steps(q: QuestDef) -> Array[QuestStep]:
	if q.parallel or is_done(q):
		return q.steps.duplicate()
	var reached := _reached(q)
	var out: Array[QuestStep] = []
	for i in q.steps.size():
		var s := q.steps[i]
		out.append(s)
		if i < reached:
			continue
		if not s.optional and not ok(s.done_when):
			break
	return out


static func progress(s: QuestStep) -> String:
	if s.count_key == "":
		return ""
	var keys := s.count_key.split(",")   # 多個旗標以逗號分開＝數有幾項成立
	var state := GameState.match_state()
	var n := int(state.get(s.count_key, 0)) if keys.size() == 1 else Array(keys).filter(func(k: String) -> bool: return int(state.get(k, 0)) != 0).size()
	return "%d/%d" % [mini(n, s.need), s.need]


## 一行版目標（畫面追蹤用）。
static func brief(q: QuestDef) -> String:
	var steps := current_steps(q)
	if steps.is_empty():
		return ""
	if q.parallel:
		var done := q.steps.filter(func(s: QuestStep) -> bool: return ok(s.done_when)).size()
		return "%s　%d/%d" % [steps[0].text, done, q.steps.size()]
	var p := progress(steps[0])
	return steps[0].text + ("　" + p if p != "" else "")


static func reward_list(q: QuestDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if q.reward_gold > 0:
		out.append({"icon": "res://assets/icons/gold.png", "text": "%d 金幣" % q.reward_gold})
	for id: String in q.reward_items:
		var it := ContentDB.get_item(id)
		out.append({"def": it, "text": "%s×%d" % [it.display_name, q.reward_items[id]]})
	for id in q.reward_equipment:
		var e := ContentDB.get_equipment(id)
		out.append({"def": e, "text": e.display_name})
	return out


static func reward_text(q: QuestDef) -> String:
	return "、".join(reward_list(q).map(func(r: Dictionary) -> String: return r.text))


static func grant(quest_id: String) -> void:
	var q := ContentDB.get_quest(quest_id)
	GameState.gold += q.reward_gold
	for id: String in q.reward_items:
		GameState.inv_add(id, int(q.reward_items[id]))
	for id in q.reward_equipment:
		GameState.eq_inv.append(id)


# --- 追蹤與指引 ---

## 指引箭頭跟著哪件任務：玩家指定的優先，其次主線，主線沒有地點時跟第一件委託。
static func tracked() -> QuestDef:
	var list := active()
	var pick := String(GameState.flags.get(TRACK_KEY, ""))
	for q in list:
		if q.id == pick:
			return q
	for q in list:
		if not targets(q).is_empty():
			return q
	return list[0] if not list.is_empty() else null


static func set_tracked(quest_id: String) -> void:
	GameState.flags[TRACK_KEY] = quest_id


## 目前步驟還有效的地點：[{scene, node}]，node 可為 ""、"@npc id"、Zones 節點名。
static func targets(q: QuestDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in current_steps(q):
		for t in s.targets:
			var parts := t.split("!")
			if parts.size() > 1 and GameState.flag_get(parts[1]) != 0:
				continue
			out.append({"scene": parts[0].get_slice("/", 0), "node": parts[0].get_slice("/", 1) if parts[0].contains("/") else ""})
	return out


## 從 from 走到 to 的下一個場景；同場景或走不到回傳 ""。
static func next_scene(from: String, to: String) -> String:
	var prev := {to: ""}
	var queue := [to]
	while not queue.is_empty():
		var at: String = queue.pop_front()
		if at == from:
			return prev[at]
		for n: String in LINKS.get(at, []):
			if not prev.has(n):
				prev[n] = at
				queue.append(n)
	return ""
