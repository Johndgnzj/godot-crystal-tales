extends MenuPage
## 道具分頁：上方分類（消耗品／裝備／素材／任務道具）、左邊圖示格、右邊詳情與使用對象。
##
## 鍵盤三層：分類(↑↓)、圖示格(方向鍵、Enter 使用)、使用對象(↑↓、Enter)。
## 觸控：點分類、點圖示、直接點隊員就用在他身上。heal/mp 對單人、rest（帳篷）對全隊、裝備換到該隊員身上。

const CATS := [["consumable", "消耗品"], ["equipment", "裝備"], ["material", "素材"], ["key", "任務道具"]]
const COLS := 5

var _level := 0
var _cat := 0
var _cursor := 0
var _who := 0
var _msg := ""


func page_enter() -> void:
	_level = 0
	_cursor = 0
	_msg = ""
	_dirty = true


func at_top_zone() -> bool:
	return _level == 0


func page_back() -> bool:
	if _level > 0:
		_level -= 1
		_dirty = true
		return true
	return false


func _items_for_cat() -> Array:
	if CATS[_cat][0] == "equipment":
		var out := []
		for t in MenuLogic.SORD: out.append_array(MenuLogic.bag_for_slot(t).map(func(e): return e.def))
		return out
	return ContentDB.get_all_items().filter(func(it: ItemDef) -> bool:
		return it.cat == CATS[_cat][0] and GameState.inv_get(it.id) > 0)


func _count(it: Resource) -> int:
	return GameState.eq_inv.count(it.id) if it is EquipmentDef else GameState.inv_get(it.id)


func _current() -> Resource:
	var list := _items_for_cat()
	return list[_cursor] if _cursor < list.size() else null


func page_input() -> String:
	var list := _items_for_cat()
	if _level == 0:
		if move_hit("move_up", _cat > 0): _on_cat(_cat - 1)
		if move_hit("move_down", _cat < CATS.size() - 1): _on_cat(_cat + 1)
		if hit("ui_accept") and not list.is_empty():
			AudioManager.sfx("select.mp3")
			_on_pick(0)
		return "↑↓ 切分類　Enter 選道具　←→ 切分頁　Esc 關閉"

	if _level == 1:
		for d in [["move_left", -1], ["move_right", 1], ["move_up", -COLS], ["move_down", COLS]]:
			var to: int = _cursor + d[1]
			if move_hit(d[0], to >= 0 and to < list.size()): _on_pick(to)
		if hit("ui_accept"): _try_use(_current())
		return "方向鍵 選道具　Enter 使用　Esc 返回"

	_who = step(_who, GameState.party.size())
	if hit("ui_accept"): _apply_to(_who)
	return "↑↓ 選隊員　Enter 使用　Esc 返回"


func _try_use(it: Resource) -> void:
	if it is EquipmentDef or (it != null and it.kind in ["heal", "mp"]):
		_level = 2
		_who = 0
		_dirty = true
		AudioManager.sfx("select.mp3")   # 對應 build_cq2.py L2251：可用道具→選對象
	elif it != null and it.kind == "rest":
		_rest()
	else:
		AudioManager.sfx("return.mp3")   # 對應 build_cq2.py L2252：不可用


func _apply_to(who: int) -> void:
	var it := _current()
	if it == null or who >= GameState.party.size():
		return
	var tgt: Dictionary = GameState.party[who]
	Derive.derive(tgt)
	if it is EquipmentDef:
		MenuLogic.equip_to(tgt, it.id)
		_msg = "%s換上了%s。" % [tgt.get("name", ""), it.display_name]
		AudioManager.sfx("learn.mp3")
		_after_use(it)
		return
	var key := "mp" if it.kind == "mp" else "hp"
	var before := float(tgt.get(key, 0))
	var top := float(tgt.get("max" + key, 0))
	_dirty = true
	if before >= top:
		_msg = "%s的 %s 已經滿了。" % [tgt.get("name", ""), key.to_upper()]
		AudioManager.sfx("return.mp3")   # 對應 build_cq2.py L2269：已滿
		return
	tgt[key] = minf(top, before + it.power)
	_msg = "%s回復了 %s %s。" % [tgt.get("name", ""), MenuLogic.num(tgt[key] - before), key.to_upper()]
	AudioManager.sfx("learn.mp3")
	_consume(it)


## 帳篷：全隊回滿。
func _rest() -> void:
	var it := _current()
	var hurt := false
	for m: Dictionary in GameState.party:
		Derive.derive(m)
		hurt = hurt or float(m.get("hp", 0)) < float(m.maxhp) or float(m.get("mp", 0)) < float(m.maxmp)
	_dirty = true
	if not hurt:
		_msg = "大家精神都很好，先不用紮營。"
		AudioManager.sfx("return.mp3")
		return
	for m: Dictionary in GameState.party:
		m["hp"] = m.maxhp
		m["mp"] = m.maxmp
	_msg = "紮營休息了一會兒，全隊的 HP 與 MP 都滿了。"
	AudioManager.sfx("learn.mp3")
	_consume(it)


func _consume(it: ItemDef) -> void:
	GameState.inv_use(it.id)
	_after_use(it)


func _after_use(it: Resource) -> void:
	_dirty = true
	if _count(it) <= 0:
		_level = mini(_level, 1)
		_cursor = clampi(_cursor, 0, maxi(0, _items_for_cat().size() - 1))


func _on_cat(i: int) -> void:
	_cat = i; _level = 0; _cursor = 0; _msg = ""; _scroll.clear(); _dirty = true


func _on_pick(i: int) -> void:
	_level = 1; _cursor = i; _msg = ""; _dirty = true


func _build(root: Control) -> void:
	var keys := not TouchControls.is_active()
	var tabs: HBoxContainer = MenuUI.put(root, MenuUI.line(30), 60, 84, 640, 46)
	for i in CATS.size():
		var b := MenuUI.hit(_on_cat.bind(i), 0, 46)
		b.text = CATS[i][1]
		b.add_theme_font_size_override("font_size", 19)
		for k in ["font_color", "font_hover_color", "font_pressed_color"]: b.add_theme_color_override(k, MenuUI.GOLD if i == _cat else MenuUI.INK)
		if i == _cat:
			var l := ColorRect.new()
			l.color = MenuUI.GOLD
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(l)
			l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			l.offset_top = -2
		tabs.add_child(b)

	var list := _items_for_cat()
	var sl := PixelUI.scroll_list(_scroll, "items")
	MenuUI.put(root, sl[0], 60, 148, 690, 530)
	if list.is_empty(): sl[1].add_child(MenuUI.text("目前沒有%s。" % CATS[_cat][1], 17, MenuUI.DIM))
	var g := GridContainer.new()
	g.columns = COLS
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 14)
	sl[1].add_child(g)
	for i in list.size():
		var b := MenuUI.hit(_on_pick.bind(i), 128, 138)
		var pic: Panel = MenuUI.put(b, MenuUI.icon(list[i], 104, i == _cursor), 12, 2, 104, 104)
		var n := MenuUI.text("×%d" % _count(list[i]), 16)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		MenuUI.put(pic, n, 0, 78, 96, 22)
		MenuUI.put(b, MenuUI.center(MenuUI.text(list[i].display_name, 15)), 0, 110, 128, 24)
		g.add_child(b)
	_build_detail(root, _current(), keys)


func _build_detail(root: Control, it: Resource, keys: bool) -> void:
	MenuUI.put(root, MenuUI.wash(Vector4(.18, 0, 0, 0)), 780, 64, 500, 656)
	var v: VBoxContainer = MenuUI.put(root, MenuUI.col(12), 850, 84, 384, 606)
	if it == null:
		v.add_child(MenuUI.para("打倒魔物、打開寶箱、完成委託，都能得到道具。", 17, MenuUI.SUB))
		return
	var pic := MenuUI.picture(PixelUI.icon_texture(it), 112)
	v.add_child(pic)
	v.add_child(MenuUI.center(MenuUI.title(it.display_name, 27, MenuUI.INK)))
	v.add_child(MenuUI.center(MenuUI.text("%s・%s・持有 %d" % [ItemInfo.category(it), ItemInfo.RARITY.get(it.rarity, ""), _count(it)], 15, MenuUI.SUB)))
	v.add_child(MenuUI.rule())
	v.add_child(MenuUI.para(MenuLogic.eq_desc(it) if it is EquipmentDef else it.effect, 18, MenuUI.GOLD))
	if it.desc != "": v.add_child(MenuUI.para(it.desc))
	var src := ItemInfo.sources(it)
	if src != "": v.add_child(MenuUI.para("取得方式：" + src, 15, MenuUI.SUB))
	if _msg != "": v.add_child(MenuUI.para(_msg, 17, MenuUI.GOOD))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(gap)
	if it is ItemDef and it.kind == "rest":
		v.add_child(MenuUI.pill("紮營休息", _rest, true, keys and _level == 1))
	elif it is EquipmentDef or it.kind in ["heal", "mp"]:
		v.add_child(MenuUI.text("換到誰身上" if it is EquipmentDef else "用在誰身上", 16, MenuUI.SUB))
		for i in GameState.party.size():
			var m: Dictionary = GameState.party[i]
			Derive.derive(m)
			var r := MenuUI.row(_apply_to.bind(i), keys and _level == 2 and i == _who, 62)
			r[1].add_child(MenuUI.face(m.id, 50))
			var c := MenuUI.col(2)
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c.alignment = BoxContainer.ALIGNMENT_CENTER
			c.add_child(MenuUI.text(m.name))
			if it is EquipmentDef: c.add_child(MenuUI.diff(MenuLogic.equip_diff(m, it.id)))
			elif it.kind == "mp": c.add_child(MenuUI.bar("MP", "%d／%d" % [m.mp, m.maxmp], float(m.mp) / maxf(1, m.maxmp), MenuUI.MP))
			else: c.add_child(MenuUI.bar("HP", "%d／%d" % [m.hp, m.maxhp], float(m.hp) / maxf(1, m.maxhp), MenuUI.HP))
			r[1].add_child(c)
			v.add_child(r[0])
