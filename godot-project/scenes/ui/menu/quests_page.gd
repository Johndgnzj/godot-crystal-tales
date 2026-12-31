extends MenuPage
## 任務分頁：左邊進行中／已完成清單，右邊目標、指引、報酬。
## ↑↓ 選任務、Enter 設為追蹤（地圖上的指引箭頭跟著它走）。

const MARK := {"main": "mark_main", "guild": "mark_side", "side": "mark_side"}

var _cursor := 0
var _list: Array[QuestDef] = []


func page_enter() -> void:
	_list = QuestLog.active()
	var done := QuestLog.finished()
	done.reverse()   # 最近的里程碑在前
	_list.append_array(done)
	var t := QuestLog.tracked()
	_cursor = maxi(0, _list.find(t))
	_scroll.clear()
	_dirty = true


func page_input() -> String:
	if move_hit("move_up", _cursor > 0):
		_on_pick(_cursor - 1)
	if move_hit("move_down", _cursor < _list.size() - 1):
		_on_pick(_cursor + 1)
	if hit("ui_accept"):
		_on_track()
	return "↑↓ 選任務　Enter 設為追蹤　←→ 切分頁　Esc 關閉"


func _on_pick(i: int) -> void:
	_cursor = i
	_dirty = true


func _on_track() -> void:
	if _cursor < _list.size() and QuestLog.is_active(_list[_cursor]):
		QuestLog.set_tracked(_list[_cursor].id)
		AudioManager.sfx("select.mp3")
		_dirty = true


func _build(root: Control) -> void:
	var sl := PixelUI.scroll_list(_scroll, "quests", 4)
	MenuUI.put(root, sl[0], 56, 88, 430, 596)
	var tracked := QuestLog.tracked()
	var section := ""
	for i in _list.size():
		var q := _list[i]
		var done := QuestLog.is_done(q)
		var sec := "已完成" if done else "進行中"
		if sec != section:
			section = sec
			MenuUI.heading(sl[1], sec)
		var r := MenuUI.row(_on_pick.bind(i), i == _cursor, 50 if done else 66)
		if done: r[0].modulate.a = .7
		r[1].add_child(MenuUI.picture(load(PixelUI.ICON_DIR + MARK[q.kind] + ".png"), 26 if done else 34))
		var c := MenuUI.col(2)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		c.add_child(MenuUI.text(q.title, 19, MenuUI.GOLD if i == _cursor else MenuUI.INK))
		if not done:
			var b := MenuUI.text(QuestLog.brief(q), 14, MenuUI.SUB)
			b.clip_text = true
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			c.add_child(b)
		r[1].add_child(c)
		if q == tracked: r[1].add_child(MenuUI.text("追蹤中", 14, MenuUI.GOLD))
		sl[1].add_child(r[0])
	_build_detail(root, _list[_cursor] if _cursor < _list.size() else null, tracked)


func _build_detail(root: Control, q: QuestDef, tracked: QuestDef) -> void:
	if q == null:
		MenuUI.put(root, MenuUI.text("目前沒有任務。", 18, MenuUI.DIM), 560, 100)
		return
	MenuUI.put(root, MenuUI.title(q.title, 32, MenuUI.INK), 560, 84, 460, 46)
	MenuUI.put(root, MenuUI.text(QuestLog.KIND_NAME[q.kind] + ("　委託人 " + q.giver if q.giver != "" else ""), 15, MenuUI.SUB), 562, 132, 460, 24)
	MenuUI.put(root, MenuUI.picture(load("res://assets/ui/battle/line.png"), 0), 530, 156, 560, 26)
	var active := QuestLog.is_active(q)
	if active:
		var b := MenuUI.pill("追蹤中" if q == tracked else "追蹤這件", _on_track)
		b.disabled = q == tracked
		MenuUI.put(root, b, 1060, 86, 160, 50)
	var sl := PixelUI.scroll_list({}, "detail", 14)
	MenuUI.put(root, sl[0], 560, 192, 670, 492)
	var v: VBoxContainer = sl[1]
	v.add_child(MenuUI.para(q.summary, 18))
	v.add_child(MenuUI.title("目標"))
	var now := QuestLog.current_steps(q)
	for s in QuestLog.visible_steps(q):
		var ok := QuestLog.ok(s.done_when) or not active
		if s.optional and not ok and not active: continue
		var h := MenuUI.line(14)
		var prog := "完成" if ok else QuestLog.progress(s)
		var mark := MenuUI.text(prog if prog != "" else "進行" if now.has(s) else "未到", 15, MenuUI.GOOD if ok else MenuUI.GOLD)
		mark.custom_minimum_size.x = 48
		h.add_child(mark)
		var c := MenuUI.col(2)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_child(MenuUI.para(("（選做）" if s.optional else "") + s.text, 18, MenuUI.DIM if ok else MenuUI.INK))
		if not ok and s.hint != "" and (now.has(s) or s.optional): c.add_child(MenuUI.para(s.hint, 15, MenuUI.SUB))
		h.add_child(c)
		v.add_child(h)
	var rewards := QuestLog.reward_list(q)
	if rewards.is_empty(): return
	v.add_child(MenuUI.title("報酬"))
	var g := HFlowContainer.new()
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 8)
	for r in rewards:
		var h := MenuUI.line(8)
		h.add_child(MenuUI.picture(PixelUI.icon_texture(r.def) if r.has("def") else load(r.icon), 40))
		h.add_child(MenuUI.text(r.text))
		g.add_child(h)
	v.add_child(g)
