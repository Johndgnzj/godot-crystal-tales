extends MenuPage
## 任務分頁：左邊進行中／已完成清單，右邊目標、指引、報酬。
## ↑↓ 選任務、Enter 設為追蹤（地圖上的指引箭頭跟著它走）。

const MARK := {"main": "mark_main", "guild": "mark_side", "side": "mark_side"}
const KIND_COLOR := {"main": PixelUI.GOLD, "guild": PixelUI.CYAN, "side": Color("a8e8b0")}

var _cursor := 0
var _list: Array[QuestDef] = []
var _dirty := true
var _content: Control
var _scroll := {}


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


func page_refresh() -> void:
	if not _dirty or not ContentDB.is_loaded:
		return
	_dirty = false
	if _content != null:
		_content.queue_free()
	_content = _build()
	add_child(_content)


func _build() -> Control:
	var wrap := HBoxContainer.new()
	wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	wrap.add_theme_constant_override("separation", 14)
	var left := PixelUI.panel()
	left.custom_minimum_size = Vector2(440, 0)
	wrap.add_child(left)
	var sl := PixelUI.scroll_list(_scroll, "quests")
	left.add_child(sl[0])
	var tracked := QuestLog.tracked()
	var section := ""
	for i in _list.size():
		var q := _list[i]
		var done := QuestLog.is_done(q)
		var sec := "已完成" if done else "進行中"
		if sec != section:
			section = sec
			sl[1].add_child(PixelUI.label(sec, 16, PixelUI.SUBTLE))
		var r := PixelUI.row(_on_pick.bind(i), i == _cursor, 48 if done else 62)
		if done:
			r[0].modulate.a = 0.65
		r[1].add_child(PixelUI.picture(load(PixelUI.ICON_DIR + MARK[q.kind] + ".png"), 26 if done else 36))
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 0)
		r[1].add_child(v)
		v.add_child(PixelUI.label(q.title, 18, KIND_COLOR[q.kind]))
		if not done:
			var b := PixelUI.label(QuestLog.brief(q), 14, PixelUI.WHITE, 3)
			b.clip_text = true
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			v.add_child(b)
		if q == tracked:
			r[1].add_child(PixelUI.chip("追蹤中", PixelUI.SEL, 13))
			r[1].get_child(-1).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl[1].add_child(r[0])
	wrap.add_child(_build_detail(_list[_cursor] if _cursor < _list.size() else null, tracked))
	return wrap


func _build_detail(q: QuestDef, tracked: QuestDef) -> Control:
	var p := PixelUI.panel(PixelUI.PANEL_BG2)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if q == null:
		p.add_child(PixelUI.label("目前沒有任務。", 18, PixelUI.DIM))
		return p
	var sl := PixelUI.scroll_list({}, "detail", 12)
	p.add_child(sl[0])
	var v: VBoxContainer = sl[1]
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	head.add_child(PixelUI.label(q.title, 27, PixelUI.GOLD, 5))
	var tag := PixelUI.chip(QuestLog.KIND_NAME[q.kind], KIND_COLOR[q.kind], 15)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tag)
	head.add_child(PixelUI.spacer())
	var active := QuestLog.is_active(q)
	if active:
		var b := PixelUI.button("追蹤中" if q == tracked else "追蹤這件", PixelUI.SEL if q == tracked else PixelUI.WHITE, 17)
		b.custom_minimum_size = Vector2(130, 48)
		b.disabled = q == tracked
		b.pressed.connect(_on_track)
		head.add_child(b)
	if q.giver != "":
		v.add_child(PixelUI.label("委託人　" + q.giver, 16, PixelUI.SUBTLE, 3))
	v.add_child(PixelUI.para(q.summary, 17, PixelUI.WHITE))

	v.add_child(PixelUI.label("目標", 18, PixelUI.GOLD))
	var now := QuestLog.current_steps(q)
	for s in QuestLog.visible_steps(q):
		var ok := QuestLog.ok(s.done_when)
		if s.optional and not ok and not active:
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		h.add_child(_check(ok or not active))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		h.add_child(col)
		var prog := "" if ok else QuestLog.progress(s)
		var line := ("（選做）" if s.optional else "") + s.text + ("　" + prog if prog != "" else "")
		col.add_child(PixelUI.para(line, 18, PixelUI.DIM if ok or not active else PixelUI.WHITE))
		if active and not ok and s.hint != "" and (now.has(s) or s.optional):
			col.add_child(PixelUI.para(s.hint, 15, PixelUI.CYAN))
		v.add_child(h)

	var rewards := QuestLog.reward_list(q)
	if not rewards.is_empty():
		v.add_child(PixelUI.label("報酬", 18, PixelUI.GOLD))
		var grid := HFlowContainer.new()
		grid.add_theme_constant_override("h_separation", 18)
		grid.add_theme_constant_override("v_separation", 8)
		for r in rewards:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			h.add_child(PixelUI.item_icon(r.def, 46) if r.has("def") else PixelUI.picture(load(r.icon), 46))
			h.add_child(PixelUI.label(r.text, 17))
			grid.add_child(h)
		v.add_child(grid)
	return p


## 勾選格（畫的，不靠字型符號）。
func _check(on: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(24, 24)
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	c.draw.connect(func() -> void:
		c.draw_rect(Rect2(2, 3, 20, 20), PixelUI.GOOD if on else PixelUI.SEL, false, 2.0)
		if on:
			c.draw_polyline(PackedVector2Array([Vector2(6, 13), Vector2(11, 18), Vector2(19, 7)]), PixelUI.GOOD, 3.0))
	return c
