extends CanvasLayer
## menu_root.tscn 的控制腳本 —— 選單「框架＋分頁路由」。
##
## 取代舊版的「6 分頁文字列渲染器」：頂部 6 分頁列（隊伍/技能/道具/任務/地圖/系統）＋金幣，切換顯示對應
## MenuPage；角色頁由隊伍頁進入。各頁版面由 Control 節點樹表達（見 scenes/ui/menu/*.gd、menu_ui.gd），
## 本檔只負責「開關狀態機＋分頁路由＋輸入分派」，不再組 rows/bars。
##
## ## 維持不變的對外契約（世界場景/商店依賴）
## - 根路徑 res://scenes/ui/menu_root.tscn（CanvasLayer, layer 10），由 world_scene.gd _setup_ui() 掛載。
## - is_open()：world_scene.gd 每幀 poll 來鎖世界移動。
## - group "cq_menu" ＋ force_close()：shop.gd 靠 group 找選單並強制關閉（選單/商店互斥）。
## - set_scene_id(id)：地圖頁需要目前世界場景 id。
## - 訊號 menu_opened/menu_closed：文件化契約（目前無外部訂閱者），開/關時 emit。
##
## ## 輸入（沿用 CORE-6 InputBridge，edge-triggered）
## - menu_toggle(M) 開；開啟中 menu_toggle/ui_cancel 先問 active page 是否消費（page_back），否則關。
## - ←→ 切頂部分頁（僅當 active page.at_top_zone()）；↑↓/Enter/1・2・3 交給 page（focus-zone 模型）。
##
## 開選單前確認商店未開（_shop_open）；世界移動鎖由整合端（world_scene）查 is_open() 處理，本檔不改世界場景。

signal menu_opened
signal menu_closed

const TABS := ["隊伍", "技能", "道具", "任務", "地圖", "系統"]
const PAGES := {
	"隊伍": preload("res://scenes/ui/menu/party_page.gd"),
	"技能": preload("res://scenes/ui/menu/skill_page.gd"),
	"道具": preload("res://scenes/ui/menu/items_page.gd"),
	"任務": preload("res://scenes/ui/menu/quests_page.gd"),
	"地圖": preload("res://scenes/ui/menu/map_page.gd"),
	"系統": preload("res://scenes/ui/menu/system_page.gd"),
	"角色": preload("res://scenes/ui/menu/char_page.gd"),   # 沒有自己的分頁，算在隊伍底下
}

@onready var _root: Control = $Root

var _open := false
var scene_id: String = ""
var page := "隊伍"

var _pages := {}
var _tab_buttons: Array[Button] = []
var _gold_label: Label
var _hint_label: Label


func _ready() -> void:
	add_to_group("cq_menu")
	_build_ui()
	_root.visible = false


func _build_ui() -> void:
	for k in PAGES:
		var p: MenuPage = PAGES[k].new()
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.scene_id = scene_id
		p.visible = false
		_root.add_child(p)
		_pages[k] = p

	MenuUI.put(_root, MenuUI.wash(Vector4(0, 0, 0, 1), .9), 0, 0, 1280, 72)
	var back := MenuUI.hit(_back)
	MenuUI.put(_root, back, 24, 6, 56, 56)
	MenuUI.put(back, MenuUI.picture(load("res://assets/ui/battle/seal_back.png"), 52), 2, 2, 52, 52)
	var tabs: HBoxContainer = MenuUI.put(_root, MenuUI.line(26), 108, 8, 480, 50)
	for t in TABS:
		var b := MenuUI.hit(_set_tab.bind(t), 56, 50)
		b.text = t
		b.add_theme_font_override("font", MenuUI.Serif)
		b.add_theme_font_size_override("font_size", 20)
		var l := ColorRect.new()
		l.name = "Line"
		l.color = MenuUI.GOLD
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		l.offset_top = -2
		tabs.add_child(b)
		_tab_buttons.append(b)
	_gold_label = MenuUI.text("", 18, MenuUI.GOLD)
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	MenuUI.put(_root, _gold_label, 1080, 20, 160, 26)
	_hint_label = MenuUI.text("", 14, MenuUI.SUB)
	MenuUI.put(_root, _hint_label, 640, 23, 440, 22)


func set_scene_id(id: String) -> void:
	scene_id = id
	for p in _pages.values():
		p.scene_id = id


func is_open() -> bool:
	return _open


func _hit(action: String) -> bool:
	return InputBridge.is_action_hit(action)


func _active_page() -> MenuPage:
	return _pages[page]


func _process(_delta: float) -> void:
	if not _open:
		if not DialogueSystem.is_busy() and not _shop_open():
			if _hit("menu_toggle"):
				_open_menu()
		return

	if _hit("menu_toggle") or _hit("ui_cancel"):
		_back()
		return

	if not ContentDB.is_loaded:
		return
	_tick_open()


## 返回一層；已經在最上層就關選單（左上角按鈕、Esc、M 共用）。
func _back() -> void:
	AudioManager.sfx("return.mp3")   # 對應 build_cq2.py L2000-2005：返回/關選單
	if _active_page().page_back():
		_active_page().page_refresh()
	else:
		_close_menu()


func _tick_open() -> void:
	var p := _active_page()
	# 頂部分頁切換：僅當 active page 焦點在 top zone 時吃 ←→（否則交給 page 自用）。
	if p.at_top_zone():
		if _hit("move_left"):
			_set_tab(TABS[TABS.find(page) - 1])
			return
		if _hit("move_right"):
			_set_tab(TABS[(TABS.find(page) + 1) % TABS.size()])
			return
	var hint := p.page_input()
	if not _open: return             # 這一幀離開了選單（讀檔、回標題）
	_active_page().page_refresh()    # page_input 可能已切到別頁
	_refresh_frame(hint)


func _set_tab(t: String) -> void:
	if t != page: AudioManager.sfx("cursor.mp3")
	show_page(t)


func show_page(t: String) -> void:
	if not _open: return
	page = t
	for p in _pages.values(): p.visible = false
	_pages[t].visible = true
	_pages[t].page_enter()
	_pages[t].page_refresh()
	_refresh_frame("")


func _refresh_frame(hint: String) -> void:
	_gold_label.text = "%d 金幣" % GameState.gold
	_hint_label.text = "" if TouchControls.is_active() else hint   # 觸控時不顯示按鍵說明
	for i in TABS.size():
		var on: bool = TABS[i] == ("隊伍" if page == "角色" else page)
		var b := _tab_buttons[i]
		b.get_node("Line").visible = on
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, MenuUI.GOLD if on else MenuUI.INK)


func _open_menu() -> void:
	_open = true
	_root.visible = true
	AudioManager.sfx("menu.mp3")   # 對應 build_cq2.py L1332：開選單
	show_page("隊伍")
	menu_opened.emit()


func _close_menu() -> void:
	_open = false
	_root.visible = false
	menu_closed.emit()


## 供商店開啟時強制關閉選單（對應 build_cq2 openShop() 的 st.menu=false，L1298）。
func force_close() -> void:
	if _open:
		_close_menu()


## 供 HUD 右上角選單圖示點擊開啟（與 M 鍵同一條開啟路徑、同樣的防護：對話/商店進行中不開）。
## to 可指定直接開到哪個分頁（例：HUD 任務追蹤與公會告示板開「任務」）。
func request_open(to: String = "隊伍") -> void:
	if _open:
		return
	if DialogueSystem.is_busy() or _shop_open():
		return
	_open_menu()
	show_page(to)


func _shop_open() -> bool:
	var s := get_tree().get_first_node_in_group("cq_shop")
	return s != null and s.has_method("is_open") and s.is_open()


## 回標題（對應 build_cq2 replaceScene("Title")）。system_page 的「離開遊戲」呼叫。
func quit_to_title() -> void:
	_close_menu()
	get_tree().change_scene_to_file("res://scenes/title/title.tscn")
