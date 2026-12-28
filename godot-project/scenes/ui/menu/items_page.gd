extends MenuPage
## 道具分頁：上方分類（消耗品／素材／任務道具）、左清單、右詳情。
##
## 三層 focus：level0 分類(↑↓)、level1 清單(↑↓ 選道具、Enter 使用)、level2 選使用對象。
## 觸控：點分類、點道具、直接點隊員就用在他身上。heal/mp 對單人、rest（帳篷）對全隊。

const CATS := [["consumable", "消耗品"], ["material", "素材"], ["key", "任務道具"]]

var _level := 0
var _cat := 0
var _cursor := 0
var _who := 0
var _msg := ""
var _dirty := true
var _content: Control
var _scroll := {}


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
	return ContentDB.get_all_items().filter(func(it: ItemDef) -> bool:
		return it.cat == CATS[_cat][0] and GameState.inv_get(it.id) > 0)


func _current() -> ItemDef:
	var list := _items_for_cat()
	return list[_cursor] if _cursor < list.size() else null


func page_input() -> String:
	var list := _items_for_cat()
	if _level == 0:
		if move_hit("move_up", _cat > 0):
			_on_cat(_cat - 1)
		if move_hit("move_down", _cat < CATS.size() - 1):
			_on_cat(_cat + 1)
		if hit("ui_accept") and not list.is_empty():
			AudioManager.sfx("select.mp3")
			_on_pick(0)
		return "↑↓ 切分類　Enter 進入清單　←→ 切分頁　Esc 關閉"

	if _level == 1:
		if move_hit("move_up", _cursor > 0):
			_on_pick(_cursor - 1)
		if move_hit("move_down", _cursor < list.size() - 1):
			_on_pick(_cursor + 1)
		if hit("ui_accept"):
			_try_use(_current())
		return "↑↓ 選道具　Enter 使用　Esc 返回"

	if move_hit("move_up", _who > 0):
		_who -= 1; _dirty = true
	if move_hit("move_down", _who < GameState.party.size() - 1):
		_who += 1; _dirty = true
	if hit("ui_accept"):
		_apply_to(_who)
	return "↑↓ 選隊員　Enter 使用　Esc 返回"


func _try_use(it: ItemDef) -> void:
	if it != null and (it.kind == "heal" or it.kind == "mp"):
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
	if GameState.inv_get(it.id) <= 0:
		_level = mini(_level, 1)
		_cursor = clampi(_cursor, 0, maxi(0, _items_for_cat().size() - 1))


func _on_cat(i: int) -> void:
	_cat = i; _level = 0; _cursor = 0; _msg = ""; _scroll.clear(); _dirty = true


func _on_pick(i: int) -> void:
	_level = 1; _cursor = i; _msg = ""; _dirty = true


# =========================================================================
func page_refresh() -> void:
	if not _dirty or not ContentDB.is_loaded:
		return
	_dirty = false
	if _content != null:
		_content.queue_free()
	_content = _build()
	add_child(_content)


func _build() -> Control:
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 10)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	for i in CATS.size():
		head.add_child(PixelUI.tab_button(CATS[i][1], i == _cat, _on_cat.bind(i)))
	col.add_child(head)

	var wrap := HBoxContainer.new()
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 14)
	col.add_child(wrap)

	var list := _items_for_cat()
	var left := PixelUI.panel()
	left.custom_minimum_size = Vector2(470, 0)
	wrap.add_child(left)
	var sl := PixelUI.scroll_list(_scroll, "items")
	left.add_child(sl[0])
	if list.is_empty():
		sl[1].add_child(PixelUI.label("目前沒有%s。" % CATS[_cat][1], 17, PixelUI.DIM))
	for i in list.size():
		var it: ItemDef = list[i]
		var r := PixelUI.row(_on_pick.bind(i), i == _cursor)
		r[1].add_child(PixelUI.item_icon(it, 44))
		var nm := PixelUI.label(it.display_name, 19)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r[1].add_child(nm)
		r[1].add_child(PixelUI.label("×%d" % GameState.inv_get(it.id), 18, PixelUI.SEL))
		sl[1].add_child(r[0])
	wrap.add_child(_build_detail(_current()))
	return col


func _build_detail(it: ItemDef) -> Control:
	var p := PixelUI.panel(PixelUI.PANEL_BG2)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	if it == null:
		v.add_child(PixelUI.para("打倒魔物、打開寶箱、完成委託，都能得到道具。", 17, PixelUI.DIM))
		return p

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	v.add_child(head)
	head.add_child(PixelUI.item_icon(it, 112))
	var title := VBoxContainer.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.alignment = BoxContainer.ALIGNMENT_CENTER
	title.add_theme_constant_override("separation", 6)
	head.add_child(title)
	title.add_child(PixelUI.label(it.display_name, 27, PixelUI.GOLD, 5))
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 8)
	tags.add_child(PixelUI.chip(ItemInfo.category(it), PixelUI.SUBTLE, 15))
	tags.add_child(PixelUI.chip(ItemInfo.RARITY.get(it.rarity, ""), ItemInfo.rarity_color(it), 15))
	tags.add_child(PixelUI.label("持有 %d" % GameState.inv_get(it.id), 16, PixelUI.SEL))
	title.add_child(tags)
	title.add_child(PixelUI.para(it.effect, 18, PixelUI.CYAN))

	if it.desc != "":
		v.add_child(PixelUI.para(it.desc, 17, PixelUI.WHITE))
	var src := ItemInfo.sources(it)
	if src != "":
		v.add_child(PixelUI.para("取得方式：" + src, 15))
	if it.sell > 0:
		v.add_child(PixelUI.label("賣價　%d 金幣" % it.sell, 15, PixelUI.SUBTLE, 3))

	if it.kind == "heal" or it.kind == "mp":
		v.add_child(_build_who(it))
	elif it.kind == "rest":
		var b := PixelUI.button("紮營休息", PixelUI.GOLD, 20)
		b.custom_minimum_size = Vector2(200, 54)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(_rest)
		v.add_child(b)
	if _msg != "":
		v.add_child(PixelUI.para(_msg, 17, PixelUI.GOOD))
	return p


func _build_who(it: ItemDef) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.add_child(PixelUI.label("用在誰身上？", 17, PixelUI.GOLD))
	var key := "mp" if it.kind == "mp" else "hp"
	for i in GameState.party.size():
		var m: Dictionary = GameState.party[i]
		Derive.derive(m)
		var r := PixelUI.row(_apply_to.bind(i), _level == 2 and i == _who, 52)
		r[0].custom_minimum_size.x = 440
		r[0].size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var nm := PixelUI.label("%s　Lv%d" % [m.get("name", ""), int(m.get("lv", 1))], 18)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r[1].add_child(nm)
		var pb := PixelUI.progress(PixelUI.MP if key == "mp" else PixelUI.HP, 130)
		pb.max_value = maxf(1.0, float(m.get("max" + key, 1)))
		pb.value = float(m.get(key, 0))
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r[1].add_child(pb)
		r[1].add_child(PixelUI.label("%s %s/%s" % [key.to_upper(), MenuLogic.num(m.get(key, 0)), MenuLogic.num(m.get("max" + key, 0))], 15))
		box.add_child(r[0])
	return box
