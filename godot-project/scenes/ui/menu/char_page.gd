extends MenuPage
## 角色頁（由隊伍頁進入）：左邊立繪、中間六個裝備部位、右邊能力。
## 點部位右邊換成可更換的裝備；最下面兩顆按鈕通往技能樹與「稱號與故事」。
## 鍵盤：↑↓ 選部位或按鈕、Enter 進入、←→ 換隊員、Esc 返回。

enum { STATS, SWAP, STORY }

var _mode := STATS
var _cursor := 0      ## 0～5 部位，6 技能樹，7 稱號與故事
var _pick := 0        ## 換裝候選或稱號的游標


func page_enter() -> void:
	_mode = STATS
	_cursor = 0
	_dirty = true


func at_top_zone() -> bool:
	return false


func page_back() -> bool:
	if _mode == STATS:
		find_menu().show_page("隊伍")
	else:
		_mode = STATS
		_dirty = true
	return true


func _m() -> Dictionary:
	return GameState.party[member]


func _slot() -> String:
	return MenuLogic.SLOTS[mini(_cursor, 5)][0]


func _candidates() -> Array:
	return MenuLogic.bag_for_slot(MenuLogic.slot_type(_slot()))


func page_input() -> String:
	match _mode:
		SWAP:
			var n := _candidates().size()
			_pick = step(_pick, n + 1)       # 最後一格是卸下
			if hit("ui_accept"):
				if _pick < n: _equip(_candidates()[_pick].id)
				else: _unequip()
			return "↑↓ 選裝備　Enter 換上或卸下　Esc 返回"
		STORY:
			_pick = step(_pick, TitlesData.ALL.size())
			if hit("ui_accept"): _wear(_pick)
			return "↑↓ 選稱號　Enter 佩戴　Esc 返回"
	member = step(member, GameState.party.size(), "move_left", "move_right")
	_cursor = step(_cursor, 8)
	if hit("ui_accept"):
		if _cursor < 6: _open_slot(_cursor)
		elif _cursor == 6: _open_skill()
		else: _open_story()
	return "↑↓ 選部位　Enter 更換　←→ 換隊員　Esc 返回"


func _open_slot(i: int) -> void:
	_cursor = i
	_pick = 0
	_mode = SWAP
	_scroll.clear()
	_dirty = true
	AudioManager.sfx("select.mp3")


func _open_skill() -> void:
	AudioManager.sfx("select.mp3")
	find_menu().show_page("技能")


func _open_story() -> void:
	_cursor = 7
	_pick = 0
	_mode = STORY
	_scroll.clear()
	_dirty = true
	AudioManager.sfx("select.mp3")


func _on_member(i: int) -> void:
	member = i
	_mode = STATS
	_dirty = true


func _equip(id: String) -> void:
	MenuLogic.equip_to(_m(), id, _slot())
	AudioManager.sfx("learn.mp3")
	_mode = STATS
	_dirty = true


func _unequip() -> void:
	MenuLogic.unequip(_m(), _slot())
	AudioManager.sfx("select.mp3")
	_mode = STATS
	_dirty = true


## eqTitle 存稱號 id（字串），直接寫容器，不走會轉成整數的 flag_set。
func _wear(i: int) -> void:
	var t: Dictionary = TitlesData.ALL[i]
	var ok := TitlesData.title_earned(t.req)
	if ok: GameState.flags["eqTitle"] = t.id
	AudioManager.sfx("select.mp3" if ok else "return.mp3")
	_pick = i
	_dirty = true


func _build(root: Control) -> void:
	member = clampi(member, 0, GameState.party.size() - 1)
	var m := _m()
	Derive.derive(m)
	var keys := not TouchControls.is_active()
	MenuUI.rail(root, GameState.party, member, false, _on_member)
	var tex := MenuUI.body_texture(m.id)
	if tex != null:
		var s := tex.get_size() * .45
		MenuUI.put(root, MenuUI.picture(tex, 0), 330 - s.x / 2, 698 - s.y, s.x, s.y)

	var left: VBoxContainer = MenuUI.put(root, MenuUI.col(10), 548, 90, 240, 580)
	MenuUI.heading(left, "裝備")
	for i in 6:
		var slot: String = MenuLogic.SLOTS[i][0]
		var ed := _worn(slot)
		var on := i == _cursor and (keys or _mode == SWAP)
		var r := MenuUI.row(_open_slot.bind(i), false, 78)
		r[1].offset_left = 0
		r[1].add_child(MenuUI.icon(ed, 64, on, true))
		var t := MenuUI.col(2)
		t.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(MenuUI.text(MenuLogic.SLOTS[i][1], 14, MenuUI.SUB))
		t.add_child(MenuUI.text(ed.display_name if ed != null else "未裝備", 17, MenuUI.INK if ed != null else MenuUI.DIM))
		r[1].add_child(t)
		left.add_child(r[0])

	var v: VBoxContainer = MenuUI.put(root, MenuUI.col(10), 832, 84, 408, 600)
	match _mode:
		SWAP: _build_swap(v, m, keys)
		STORY: _build_story(v, m, keys)
		_: _build_stats(v, m, keys)


func _worn(slot: String) -> EquipmentDef:
	var id: Variant = _m().get("eq", {}).get(slot, "")
	return ContentDB.get_equipment(String(id)) if id != null and String(id) != "" else null


func _build_stats(v: VBoxContainer, m: Dictionary, keys: bool) -> void:
	var n := MenuUI.line()
	n.add_child(MenuUI.title(m.name, 32, MenuUI.INK))
	n.add_child(MenuUI.text("Lv %d" % m.lv, 20, MenuUI.GOLD))
	n.add_child(PixelUI.spacer())
	var worn := TitlesData.equipped_name()
	n.add_child(MenuUI.text(worn if worn != "" else MenuLogic.cls_name(m), 16, MenuUI.SUB))
	v.add_child(n)
	MenuUI.bars(v, m)
	MenuUI.heading(v, "主屬性")
	var row := MenuUI.line(0)
	var def := ContentDB.get_party_member(m.id)
	var next: Dictionary = def.attrs_at(int(m.lv) + 1) if def != null else {}
	for p in MenuLogic.PRIMARY:
		var c := MenuUI.col(0)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var up := float(next.get(p[0], 0)) - float(m.attrs.get(p[0], 0))
		c.add_child(MenuUI.center(MenuUI.text(p[1], 15, MenuUI.SUB)))
		c.add_child(MenuUI.center(MenuUI.title(MenuLogic.num(m.attrs.get(p[0], 0)), 26, MenuUI.INK)))
		c.add_child(MenuUI.center(MenuUI.text("下一級 +%s" % MenuLogic.num(up) if up > 0 else " ", 14, MenuUI.GOLD)))
		row.add_child(c)
	v.add_child(row)
	MenuUI.heading(v, "戰鬥能力")
	var g := GridContainer.new()
	g.columns = 2
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_theme_constant_override("h_separation", 36)
	g.add_theme_constant_override("v_separation", 3)
	for d in MenuLogic.DERIVED6:
		var l := MenuUI.line()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_child(MenuUI.text(d[1], 17, MenuUI.SUB))
		l.add_child(PixelUI.spacer())
		var s := MenuLogic.num(m.get(d[0], 0))
		l.add_child(MenuUI.text("×" + s if d[0] == "critdmg" else s + "%" if d[0] in ["critV", "critresV"] else s))
		g.add_child(l)
	v.add_child(g)
	var b := MenuUI.line(14)
	b.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	for x in [["看技能樹", _open_skill, 6], ["稱號與故事", _open_story, 7]]:
		var p := MenuUI.pill(x[0], x[1], false, keys and _cursor == x[2])
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_child(p)
	v.add_child(b)


func _build_swap(v: VBoxContainer, m: Dictionary, keys: bool) -> void:
	var slot := _slot()
	MenuUI.heading(v, "更換%s" % MenuLogic.slot_label(slot))
	var ed := _worn(slot)
	var now := MenuUI.line(16)
	now.add_child(MenuUI.icon(ed, 84, false, true))
	var t := MenuUI.col(4)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_child(MenuUI.title(ed.display_name if ed != null else "未裝備", 23, MenuUI.INK))
	if ed != null:
		t.add_child(MenuUI.para(MenuLogic.eq_desc(ed), 16, MenuUI.GOLD))
	now.add_child(t)
	v.add_child(now)
	if ed != null and ed.desc != "": v.add_child(MenuUI.para(ed.desc, 15, MenuUI.SUB))
	v.add_child(MenuUI.text("背包裡可以換上的", 16, MenuUI.SUB))
	var sl := PixelUI.scroll_list(_scroll, "swap")
	v.add_child(sl[0])
	var list := _candidates()
	if list.is_empty(): sl[1].add_child(MenuUI.text("沒有可以換的%s" % MenuLogic.slot_label(slot), 16, MenuUI.DIM))
	for i in list.size():
		var d: EquipmentDef = list[i].def
		var r := MenuUI.row(_equip.bind(d.id), keys and i == _pick, 76)
		r[1].add_child(MenuUI.icon(d, 56, false, true))
		var c := MenuUI.col(2)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		c.add_child(MenuUI.text(d.display_name + ("　×%d" % list[i].count if list[i].count > 1 else ""), 18))
		c.add_child(MenuUI.diff(MenuLogic.equip_diff(m, d.id, slot)))
		r[1].add_child(c)
		sl[1].add_child(r[0])
	var b := MenuUI.line(14)
	for x in [["返回", page_back, false], ["卸下", _unequip, keys and _pick == list.size()]]:
		var p := MenuUI.pill(x[0], x[1], false, x[2])
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.disabled = x[0] == "卸下" and ed == null
		b.add_child(p)
	v.add_child(b)


func _build_story(v: VBoxContainer, m: Dictionary, keys: bool) -> void:
	var sl := PixelUI.scroll_list(_scroll, "story", 8)
	v.add_child(sl[0])
	MenuUI.heading(sl[1], "稱號")
	for i in TitlesData.ALL.size():
		var t: Dictionary = TitlesData.ALL[i]
		var got := TitlesData.title_earned(t.req)
		var r := MenuUI.row(_wear.bind(i), keys and i == _pick, 56)
		var c := MenuUI.col(0)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		c.add_child(MenuUI.text(t.name if got else "？？？", 18, MenuUI.INK if got else MenuUI.DIM))
		c.add_child(MenuUI.text(t.desc if got else "取得方式：" + t.hint, 14, MenuUI.SUB))
		r[1].add_child(c)
		if got: r[1].add_child(MenuUI.text("佩戴中" if GameState.flags.get("eqTitle", "") is String and GameState.flags.get("eqTitle", "") == t.id else "佩戴", 15, MenuUI.GOLD))
		sl[1].add_child(r[0])
	var def := ContentDB.get_party_member(m.id)
	if def != null and not def.story.is_empty():
		MenuUI.heading(sl[1], "%s的故事" % m.name)
		for s in def.story: sl[1].add_child(MenuUI.para(s, 16))
	v.add_child(MenuUI.pill("返回", page_back))
