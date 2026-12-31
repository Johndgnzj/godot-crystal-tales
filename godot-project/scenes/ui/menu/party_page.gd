extends MenuPage
## 隊伍分頁（選單首頁）：全身立繪與狀態，右邊是可以做的事、追蹤中的任務、現在位置。
## ↑↓ 選隊員，Enter 或點立繪進角色頁。


func page_enter() -> void:
	member = clampi(member, 0, maxi(0, GameState.party.size() - 1))
	_dirty = true


func page_input() -> String:
	member = step(member, GameState.party.size())
	if hit("ui_accept"): _open(member)
	return "↑↓ 選隊員　Enter 看角色　←→ 切分頁　Esc 關閉"


func _open(i: int, page: String = "角色") -> void:
	member = i
	AudioManager.sfx("select.mp3")
	find_menu().show_page(page)


func _build(root: Control) -> void:
	var ps := GameState.party
	var w := minf(330, (732.0 - 24 * (ps.size() - 1)) / ps.size())
	var head := 999.0   # 最高的人頭頂貼齊上緣，其他人照身高往下
	for m in ps: head = minf(head, MenuUI.BODY.get(m.id, Rect2()).position.y)
	for i in ps.size():
		Derive.derive(ps[i])
		_card(root, i, 40 + i * (w + 24), w, head)

	var v: VBoxContainer = MenuUI.put(root, MenuUI.col(14), 812, 96, 428, 560)
	var free := ps.filter(func(m): return SkillTree.has_tree(m) and int(m.get("spts", 0)) > 0)
	if not free.is_empty():
		MenuUI.heading(v, "可以做的事")
		for m in free:
			var r := MenuUI.row(_open.bind(ps.find(m), "技能"), false)
			r[1].add_child(MenuUI.face(m.id, 48))
			r[1].add_child(MenuUI.text("%s有 %d 點技能點可以用" % [m.name, m.spts]))
			r[1].add_child(PixelUI.spacer())
			r[1].add_child(MenuUI.text("去分配", 16, MenuUI.GOLD))
			v.add_child(r[0])
	var q := QuestLog.tracked()
	if q != null:
		MenuUI.heading(v, "追蹤中的任務")
		var b := MenuUI.row(func() -> void: find_menu().show_page("任務"), false, 74)
		var t := MenuUI.col(4)
		t.alignment = BoxContainer.ALIGNMENT_CENTER
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_child(MenuUI.text(q.title, 19))
		t.add_child(MenuUI.para(QuestLog.brief(q), 16, MenuUI.SUB))
		b[1].add_child(t)
		v.add_child(b[0])
	MenuUI.heading(v, "現在位置")
	v.add_child(MenuUI.text(MenuLogic.place_name(scene_id), 19))
	v.add_child(MenuUI.text("這裡可以存檔" if can_save() else "迷宮裡不能手動存檔，會自動存檔", 16, MenuUI.SUB))


func _card(root: Control, i: int, x: float, w: float, head: float) -> void:
	var m: Dictionary = GameState.party[i]
	var b: Button = MenuUI.put(root, MenuUI.hit(_open.bind(i)), x, 66, w, 626)
	b.clip_contents = true
	var tex := MenuUI.body_texture(m.id)
	if tex != null:
		var s := tex.get_size() * .52
		MenuUI.put(b, MenuUI.picture(tex, 0), (w - s.x) / 2, 6 + (MenuUI.BODY.get(m.id, Rect2()).position.y - head) * .52, s.x, s.y)
	MenuUI.put(b, MenuUI.wash(Vector4(0, .45, 0, 0), .95), 0, 326, w, 300)
	var v: VBoxContainer = MenuUI.put(b, MenuUI.col(8), 18, 470, w - 36, 140)
	var n := MenuUI.line(10)
	n.add_child(MenuUI.title(m.name, 30, MenuUI.INK))
	n.add_child(MenuUI.text("Lv %d" % m.lv, 18, MenuUI.GOLD))
	n.add_child(PixelUI.spacer())
	if w > 260: n.add_child(MenuUI.text(MenuLogic.cls_name(m), 15, MenuUI.SUB))
	v.add_child(n)
	MenuUI.bars(v, m)
	if i == member and not TouchControls.is_active():
		var l := MenuUI.rule()
		l.modulate = Color(1.6, 1.6, 1.6)
		MenuUI.put(b, l, 0, 622, w, 3)
