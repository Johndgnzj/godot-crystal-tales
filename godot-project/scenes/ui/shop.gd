extends CanvasLayer
## 商店 UI。上方分類（購買各類、販售各類），左邊商品清單，右邊詳情、隊員升降比較與成交鈕。
##
## 觸發：監聽 DialogueSystem.shop_requested（對話 action shop_gid／shop_don）。開店時關閉選單。
## 買賣規則同 build_cq2.py L2167-2230：買＝扣金幣入袋，賣＝sell 價；每筆成交自動存檔。
## 上架與否見 ItemInfo.in_stock()。
## 輸入：←→ 切分類、↑↓ 選商品、ui_accept 成交、ui_cancel 離開；觸控直接點。

signal shop_opened
signal shop_closed

const SELL_CATS := ["消耗品", "素材", "裝備"]

@onready var _root: Control = $Root

var _open := false
var _shop: ShopDef
var _tabs: Array = []        # [{"sell": bool, "cat": String}]
var _tab := 0
var _sel := 0
var _qty := 1
var _msg := ""
var _dirty := true
var _content: Control
var _scroll := {}


func _ready() -> void:
	add_to_group("cq_shop")
	DialogueSystem.shop_requested.connect(open_shop)


func is_open() -> bool:
	return _open


func open_shop(shop_id: String) -> void:
	_shop = ContentDB.get_shop(shop_id)
	if _shop == null:
		return
	_tabs = []
	for id in _shop.sell_ids:
		var def := _def(id)
		if def == null or not ItemInfo.in_stock(def):
			continue
		var t := {"sell": false, "cat": ItemInfo.category(def)}
		if not _tabs.has(t):
			_tabs.append(t)
	for c in SELL_CATS:
		_tabs.append({"sell": true, "cat": c})
	_set_tab(0)
	_open = true
	_root.visible = true
	var menu := get_tree().get_first_node_in_group("cq_menu")
	if menu != null:
		menu.force_close()
	shop_opened.emit()


func _close_shop() -> void:
	_open = false
	_root.visible = false
	AudioManager.sfx("return.mp3")
	shop_closed.emit()


func _process(_delta: float) -> void:
	if not _open:
		return
	if InputBridge.is_action_hit("ui_cancel"):
		_close_shop()
		return
	if InputBridge.is_action_hit("move_left"):
		_set_tab(posmod(_tab - 1, _tabs.size()))
	if InputBridge.is_action_hit("move_right"):
		_set_tab((_tab + 1) % _tabs.size())
	var list := _list()
	if InputBridge.is_action_hit("move_up") and _sel > 0:
		_select(_sel - 1)
	if InputBridge.is_action_hit("move_down") and _sel < list.size() - 1:
		_select(_sel + 1)
	if InputBridge.is_action_hit("ui_accept"):
		_trade()
	if _dirty:
		_dirty = false
		_rebuild()


func _def(id: String) -> Resource:
	var it := ContentDB.get_item(id)
	return it if it != null else ContentDB.get_equipment(id)


func _selling() -> bool:
	return _tabs[_tab].sell


## 目前分類的商品。
func _list() -> Array:
	var cat: String = _tabs[_tab].cat
	var out: Array = []
	if not _selling():
		for id in _shop.sell_ids:
			var def := _def(id)
			if def != null and ItemInfo.in_stock(def) and ItemInfo.category(def) == cat:
				out.append(def)
	elif cat == "裝備":
		for id: String in GameState.eq_inv:
			var e := ContentDB.get_equipment(id)
			if e != null and e.sell > 0 and not out.has(e):
				out.append(e)
	else:
		out = ContentDB.get_all_items().filter(func(it: ItemDef) -> bool:
			return it.sell > 0 and GameState.inv_get(it.id) > 0 and ItemInfo.category(it) == cat)
	return out


func _owned(def: Resource) -> int:
	return GameState.eq_inv.count(def.id) if def is EquipmentDef else GameState.inv_get(def.id)


func _set_tab(i: int) -> void:
	_tab = i
	_scroll.clear()
	_select(0)


func _select(i: int) -> void:
	_sel = i
	_qty = 1
	_msg = ""
	_dirty = true
	if _open:
		AudioManager.sfx("cursor.mp3")


func _max_qty(def: Resource) -> int:
	if _selling():
		return _owned(def)
	return clampi(GameState.gold / def.buy, 1, 1 if def is EquipmentDef else 99) if def.buy > 0 else 1


func _add_qty(n: int) -> void:
	var list := _list()
	if _sel < list.size():
		_qty = clampi(_qty + n, 1, _max_qty(list[_sel]))
		AudioManager.sfx("cursor.mp3")
		_dirty = true


## 成交：買或賣 _qty 件目前選取的商品。
func _trade() -> void:
	var list := _list()
	if _sel >= list.size():
		return
	var def: Resource = list[_sel]
	_dirty = true
	if _selling():
		GameState.gold += def.sell * _qty
		for i in _qty:
			if def is EquipmentDef:
				GameState.eq_inv.erase(def.id)
		if def is ItemDef:
			GameState.inv_add(def.id, -_qty)
		_msg = "賣出%s×%d，收下 %d 金幣。" % [def.display_name, _qty, def.sell * _qty]
		_sel = clampi(_sel, 0, maxi(0, _list().size() - 1))
	else:
		var cost: int = def.buy * _qty
		if GameState.gold < cost:
			_msg = "金幣不夠，還差 %d。" % (cost - GameState.gold)
			AudioManager.sfx("return.mp3")
			return
		GameState.gold -= cost
		if def is EquipmentDef:
			GameState.eq_inv.append(def.id)
			_msg = "買下%s了，記得到「角色→裝備」換上。" % def.display_name
		else:
			GameState.inv_add(def.id, _qty)
			_msg = "買下%s×%d。" % [def.display_name, _qty]
	_qty = 1
	AudioManager.sfx("learn.mp3")
	SaveManager.save_game()


# =========================================================================
# 畫面
# =========================================================================

func _rebuild() -> void:
	if _content != null:
		_content.queue_free()
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_content)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.05, 0.85)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.add_child(dim)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 40
	col.offset_right = -40
	col.offset_top = 24
	col.offset_bottom = -24
	col.add_theme_constant_override("separation", 12)
	_content.add_child(col)

	# 店名、招呼語、金幣、離開
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	col.add_child(head)
	head.add_child(PixelUI.label(_shop.display_name, 28, PixelUI.GOLD, 5))
	head.add_child(PixelUI.label(_shop.greet, 16, PixelUI.SUBTLE))
	head.add_child(PixelUI.spacer())
	head.add_child(PixelUI.picture(load(PixelUI.ICON_DIR + "gold.png"), 34))
	head.add_child(PixelUI.label("%d" % GameState.gold, 24, PixelUI.GOLD))
	var leave := PixelUI.button("離開", PixelUI.WHITE, 18)
	leave.custom_minimum_size = Vector2(92, 48)
	leave.pressed.connect(_close_shop)
	head.add_child(leave)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 7)
	col.add_child(bar)
	for i in _tabs.size():
		if i == 0 or _tabs[i].sell != _tabs[i - 1].sell:
			if i > 0:
				bar.add_child(PixelUI.spacer())
			var t := PixelUI.label("販售" if _tabs[i].sell else "購買", 18, PixelUI.CYAN)
			t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.add_child(t)
		bar.add_child(PixelUI.tab_button(_tabs[i].cat, i == _tab, _set_tab.bind(i)))

	var wrap := HBoxContainer.new()
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 14)
	col.add_child(wrap)
	var list := _list()
	var left := PixelUI.panel()
	left.custom_minimum_size = Vector2(500, 0)
	wrap.add_child(left)
	var sl := PixelUI.scroll_list(_scroll, "goods")
	left.add_child(sl[0])
	if list.is_empty():
		sl[1].add_child(PixelUI.label("沒有可以賣的%s。" % _tabs[_tab].cat, 17, PixelUI.DIM))
	for i in list.size():
		sl[1].add_child(_goods_row(i, list[i]))
	wrap.add_child(_detail(list[_sel] if _sel < list.size() else null))


func _goods_row(i: int, def: Resource) -> Control:
	var r := PixelUI.row(_select.bind(i), i == _sel, 58)
	r[0].name = "Goods%d" % i
	r[1].add_child(PixelUI.item_icon(def, 46))
	var nm := PixelUI.label(def.display_name, 19)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r[1].add_child(nm)
	if _owned(def) > 0:
		r[1].add_child(PixelUI.label("持有 %d" % _owned(def), 15, PixelUI.SUBTLE, 3))
	var price: int = def.sell if _selling() else def.buy
	var pl := PixelUI.label("%d" % price, 19, PixelUI.GOLD if _selling() or GameState.gold >= price else PixelUI.BAD)
	pl.custom_minimum_size = Vector2(48, 0)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r[1].add_child(pl)
	r[1].add_child(PixelUI.picture(load(PixelUI.ICON_DIR + "gold.png"), 24))
	return r[0]


func _detail(def: Resource) -> Control:
	var p := PixelUI.panel(PixelUI.PANEL_BG2)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 11)
	p.add_child(v)
	if def == null:
		v.add_child(PixelUI.para("冒險帶回來的素材和用不到的裝備，都可以在這裡換成金幣。", 17))
		if _msg != "":
			v.add_child(PixelUI.para(_msg, 17, PixelUI.GOOD))
		return p
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	v.add_child(head)
	head.add_child(PixelUI.item_icon(def, 104))
	var t := VBoxContainer.new()
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_theme_constant_override("separation", 6)
	head.add_child(t)
	t.add_child(PixelUI.label(def.display_name, 26, PixelUI.GOLD, 5))
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 8)
	tags.add_child(PixelUI.chip(ItemInfo.category(def), PixelUI.SUBTLE, 15))
	tags.add_child(PixelUI.chip(ItemInfo.RARITY.get(def.rarity, ""), ItemInfo.rarity_color(def), 15))
	if def is EquipmentDef and def.attr_type != "":
		tags.add_child(PixelUI.chip(ItemInfo.ATTR[def.attr_type], PixelUI.CYAN, 15))
	t.add_child(tags)
	t.add_child(PixelUI.para(MenuLogic.eq_desc(def) if def is EquipmentDef else def.effect, 17, PixelUI.CYAN))
	if def.desc != "":
		v.add_child(PixelUI.para(def.desc, 16))

	# 成交列放在比較表上面：右下角留給觸控的「取消」鈕
	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 10)
	v.add_child(act)
	var top := _max_qty(def)
	if top > 1:
		for n in [-1, 0, 1]:
			if n == 0:
				var q := PixelUI.label("%d" % _qty, 24)
				q.custom_minimum_size = Vector2(44, 0)
				q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				act.add_child(q)
				continue
			var b := PixelUI.button("−" if n < 0 else "＋", PixelUI.WHITE, 22)
			b.custom_minimum_size = Vector2(54, 54)
			b.disabled = _qty + n < 1 or _qty + n > top
			b.pressed.connect(_add_qty.bind(n))
			act.add_child(b)
	var total: int = (def.sell if _selling() else def.buy) * _qty
	var can := _selling() or GameState.gold >= total
	var go := PixelUI.button(("賣出　%d 金幣" if _selling() else "購買　%d 金幣") % total, PixelUI.GOLD if can else PixelUI.BAD, 20)
	go.name = "Trade"
	go.custom_minimum_size = Vector2(230, 54)
	go.pressed.connect(_trade)
	act.add_child(go)
	if _msg != "":
		v.add_child(PixelUI.para(_msg, 16, PixelUI.GOOD if can else PixelUI.BAD))

	if def is EquipmentDef and not _selling():
		v.add_child(PixelUI.label("換上之後", 17, PixelUI.GOLD))
		for m: Dictionary in GameState.party:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 14)
			var nm := PixelUI.label(m.get("name", ""), 17)
			nm.custom_minimum_size = Vector2(60, 0)
			h.add_child(nm)
			h.add_child(PixelUI.diff_line(MenuLogic.equip_diff(m, def.id)))
			v.add_child(h)
	return p
