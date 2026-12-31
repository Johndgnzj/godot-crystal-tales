extends MenuPage
## 系統分頁：存檔、讀檔、刪除存檔、設定、操作教學、回到標題。先列出項目，點進去再顯示內容。
##
## 存檔槽**數量無上限**（2026-07-28，見 autoload/save_manager.gd 檔頭）：「存檔」最後多一列「新增存檔」
## （配下一個空號），「刪除存檔」按兩次才真的刪。迷宮不能手動存檔：存檔頁只顯示說明；讀檔與刪檔照常。
## 鍵盤兩層：項目(↑↓、Enter)、內容(↑↓、Enter、Esc 返回)。

const MENU := [["存檔", "記錄目前進度"], ["讀檔", "回到之前的進度"], ["刪除存檔", "清掉用不到的存檔"],
	["設定", "音樂與音效音量"], ["操作教學", "觸控與鍵盤的操作方式"], ["回到標題", "沒有存檔的進度會消失"]]
const M_SAVE := 0
const M_LOAD := 1
const M_DELETE := 2
const M_SET := 3
const M_HELP := 4
const M_EXIT := 5
const VOLUMES := [["Bgm", "音樂"], ["Sfx", "音效"]]

const HELP := [
	["觸控", "左下搖桿移動，點右下的「對話」「調查」互動"],
	["觸控選單", "直接點項目，左上角的箭頭返回"],
	["方向鍵", "移動、選擇"],
	["Enter、空白鍵", "確定、互動、推進對話"],
	["Esc", "返回、關閉選單"],
	["M", "開關選單"],
	["← →", "切換選單分頁"],
]

var _level := 0
var _menu := 0
var _sub := 0
var _msg := ""
## SaveManager.list_saves() 的快取；存/刪檔後與進頁時重讀（每幀重掃目錄太浪費）。
var _saves: Array[Dictionary] = []
## 刪除的二次確認對象（槽號；0＝沒有待確認的刪除）。
var _pending_delete := 0
## 目前選取列的節點與外層 ScrollContainer，重建版面後用來把選取列捲進視野。
var _sel_row: Control
var _list_box: ScrollContainer


func page_enter() -> void:
	_level = 0
	_menu = 0
	_sub = 0
	_msg = ""
	_pending_delete = 0
	_reload()


func at_top_zone() -> bool:
	return _level == 0


func page_back() -> bool:
	if _level == 1:
		_level = 0
		_msg = ""
		_pending_delete = 0
		_dirty = true
		return true
	return false


func page_input() -> String:
	if _level == 0:
		if move_hit("move_up", _menu > 0):
			_menu -= 1; _dirty = true
		if move_hit("move_down", _menu < MENU.size() - 1):
			_menu += 1; _dirty = true
		if hit("ui_accept"):
			_level = 1; _sub = 0; _msg = ""; _pending_delete = 0
			_reload()
			AudioManager.sfx("select.mp3")
		return "↑↓ 選項目　Enter 進入　←→ 切分頁　Esc 關閉"

	# level 1
	match _menu:
		M_SAVE, M_LOAD, M_DELETE:
			var n := _row_count()
			if move_hit("move_up", _sub > 0):
				_sub -= 1; _pending_delete = 0; _dirty = true
			if move_hit("move_down", _sub < n - 1):
				_sub += 1; _pending_delete = 0; _dirty = true
			if hit("ui_accept"):
				_activate_row(_sub)
			if n == 0:
				return "Esc 返回"
			if _menu == M_DELETE:
				return "↑↓ 選存檔　Enter 刪除（需按兩次）　Esc 返回"
			return "↑↓ 選存檔槽　Enter 執行　Esc 返回"
		M_SET:
			_sub = step(_sub, 2)
			for d in [["move_left", -.1], ["move_right", .1]]:
				if hit(d[0]): _on_volume(snappedf(clampf(AudioManager.volume(VOLUMES[_sub][0]) + d[1], 0, 1), .1), VOLUMES[_sub][0], true)
			return "↑↓ 選項目　←→ 調整音量　Esc 返回"
		M_EXIT:
			if move_hit("move_up", _sub > 0):
				_sub -= 1; _dirty = true
			if move_hit("move_down", _sub < 1):
				_sub += 1; _dirty = true
			if hit("ui_accept"):
				if _sub == 0:
					_do_exit()
				else:
					_level = 0; _dirty = true
					AudioManager.sfx("return.mp3")
			return "↑↓ 選擇　Enter 確認　Esc 返回"
		_:
			return "操作說明　Esc 返回"


## 目前右面板的可選列數：存檔頁多一列「＋ 新增存檔」。
func _row_count() -> int:
	if _menu == M_SAVE:
		return _saves.size() + 1 if can_save() else 0
	return _saves.size()


func _reload() -> void:
	_saves = SaveManager.list_saves()
	_sub = clampi(_sub, 0, maxi(0, _row_count() - 1))
	_dirty = true


func _activate_row(row: int) -> void:
	if row < 0 or row >= _row_count():
		return
	# 存檔頁的最後一列＝新增存檔（slot 0 交給 SaveManager 配新槽）。
	var slot := 0 if row >= _saves.size() else int(_saves[row]["slot"])
	match _menu:
		M_SAVE:
			var written := SaveManager.save_to_slot(slot)
			if written > 0:
				AudioManager.sfx("win.wav")   # 對應 build_cq2.py L1688：存檔
				_msg = "已存到第 %d 格" % written
			else:
				AudioManager.sfx("return.mp3")
				_msg = "存檔失敗，請再試一次"
			_reload()
		M_LOAD:
			if slot > 0 and SaveManager.load_game(slot):
				# 讀檔後切到存檔場景（load_game 已設 result=resume 與 return 座標）。
				AudioManager.sfx("select.mp3")
				SceneRouter.go_to(SaveManager.loaded_scene, "")
			else:
				AudioManager.sfx("return.mp3")   # 讀不到（檔案壞掉/已被刪）
		M_DELETE:
			if slot <= 0:
				return
			if _pending_delete != slot:
				# 第一次 Enter 只是問「真的要刪？」，避免一鍵誤刪。
				_pending_delete = slot
				AudioManager.sfx("cursor.mp3")
				_msg = "再按一次就會刪除存檔 %d" % slot
				_dirty = true
				return
			SaveManager.delete_save(slot)
			AudioManager.sfx("return.mp3")
			_pending_delete = 0
			_msg = "已刪除第 %d 格" % slot
			_reload()


func _do_exit() -> void:
	AudioManager.sfx("select.mp3")
	find_menu().quit_to_title()


func _on_volume(v: float, bus: String, redraw: bool) -> void:
	AudioManager.set_volume(bus, v)
	if redraw:
		AudioManager.sfx("cursor.mp3")
		_dirty = true


# --- 滑鼠 ---
func _on_menu(i: int) -> void:
	AudioManager.sfx("select.mp3")
	_menu = i; _level = 1; _sub = 0; _msg = ""; _pending_delete = 0
	_reload()


func _on_row(i: int) -> void:
	_level = 1
	if _sub != i:
		_sub = i
		_pending_delete = 0
	_activate_row(i)


func _on_exit_btn(do_exit: bool) -> void:
	if do_exit:
		_do_exit()
	else:
		_level = 0; _dirty = true


func page_refresh() -> void:
	if not _dirty: return
	_sel_row = null
	_list_box = null
	super()
	if _list_box != null and _sel_row != null:
		_list_box.call_deferred("ensure_control_visible", _sel_row)


func _build(root: Control) -> void:
	var keys := not TouchControls.is_active()
	var v: VBoxContainer = MenuUI.put(root, MenuUI.col(4), 260, 100, 760, 580)
	if _level == 0:
		for i in MENU.size():
			var r := MenuUI.row(_on_menu.bind(i), keys and i == _menu, 80)
			var t := MenuUI.title(MENU[i][0], 23, MenuUI.INK)
			t.custom_minimum_size.x = 170
			r[1].add_child(t)
			r[1].add_child(MenuUI.text("迷宮裡不能手動存檔" if i == M_SAVE and not can_save() else MENU[i][1], 17, MenuUI.SUB))
			v.add_child(r[0])
			v.add_child(MenuUI.rule())
		return
	v.add_theme_constant_override("separation", 14)
	v.add_child(MenuUI.title(MENU[_menu][0], 28))
	v.add_child(MenuUI.rule())
	match _menu:
		M_SET: _build_settings(v, keys)
		M_HELP: _build_help(v)
		M_EXIT: _build_exit(v, keys)
		_: _build_slots(v)


func _build_slots(box: VBoxContainer) -> void:
	if _msg != "":
		box.add_child(MenuUI.text(_msg, 17, MenuUI.GOOD if _pending_delete == 0 else MenuUI.BAD))
	if _menu == M_SAVE and not can_save():
		box.add_child(MenuUI.para("迷宮裡不能手動存檔，回到鎮上才能存。走動時會自動存檔。", 18))
		return
	if _saves.is_empty() and _menu != M_SAVE:
		box.add_child(MenuUI.text("目前沒有任何存檔。", 18, MenuUI.SUB))
		return
	var sl := PixelUI.scroll_list(_scroll, "slots")
	_list_box = sl[0]
	box.add_child(sl[0])
	for i in _saves.size(): _slot_row(sl[1], i, _saves[i])
	if _menu == M_SAVE:
		_row(sl[1], _saves.size(), "＋", "新增存檔", "存到新的一格", "存檔", MenuUI.GOLD)
	box.add_child(MenuUI.text("存檔格數沒有上限；自動存檔會寫進這次遊玩使用的那一格。", 14, MenuUI.SUB))


func _row(list: VBoxContainer, i: int, num: String, head: String, sub: String, act: String, color: Color) -> void:
	var on := i == _sub and not TouchControls.is_active()
	var r := MenuUI.row(_on_row.bind(i), on, 70)
	if on: _sel_row = r[0]
	var n := MenuUI.title(num, 24)
	n.custom_minimum_size.x = 40
	r[1].add_child(n)
	var c := MenuUI.col(2)
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_child(MenuUI.text(head, 18))
	c.add_child(MenuUI.text(sub, 14, MenuUI.SUB))
	r[1].add_child(c)
	r[1].add_child(MenuUI.text(act, 17, color))
	list.add_child(r[0])


func _slot_row(list: VBoxContainer, i: int, info: Dictionary) -> void:
	var slot := int(info["slot"])
	var head := "%s　Lv %d　%d 金幣" % [MenuLogic.place_name(String(info["scene"])), int(info["lv"]), int(info["gold"])]
	if slot == SaveManager.current_slot: head += "　目前使用"
	var sub := "　".join([_time_text(int(info["at"])), "、".join(PackedStringArray(info["names"]))])
	var act: String = {M_SAVE: "覆寫", M_LOAD: "讀取", M_DELETE: "確認刪除" if _pending_delete == slot else "刪除"}[_menu]
	_row(list, i, str(slot), head, sub, act, MenuUI.BAD if _menu == M_DELETE else MenuUI.GOLD)


## 存檔時間（本機時區）。at=0（舊存檔沒有這個欄位）顯示佔位字。
func _time_text(at: int) -> String:
	if at <= 0:
		return "存檔時間不明"
	var tz: Dictionary = Time.get_time_zone_from_system()
	var d := Time.get_datetime_dict_from_unix_time(at + int(tz.get("bias", 0)) * 60)
	return "%04d/%02d/%02d %02d:%02d" % [d["year"], d["month"], d["day"], d["hour"], d["minute"]]


func _build_settings(box: VBoxContainer, keys: bool) -> void:
	for i in 2:
		var h := MenuUI.line(20)
		h.custom_minimum_size.y = 64
		var n := MenuUI.text(VOLUMES[i][1], 20, MenuUI.GOLD if keys and i == _sub else MenuUI.INK)
		n.custom_minimum_size.x = 90
		h.add_child(n)
		var s := HSlider.new()
		s.focus_mode = Control.FOCUS_NONE
		s.max_value = 1.0
		s.step = .1
		s.value = AudioManager.volume(VOLUMES[i][0])
		s.custom_minimum_size = Vector2(420, 48)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for k in [["slider", Color(1, 1, 1, .16)], ["grabber_area", MenuUI.GOLD], ["grabber_area_highlight", MenuUI.GOLD]]:
			var st := MenuUI.box(k[1], Color.WHITE, 0, 4)
			st.content_margin_top = 4
			st.content_margin_bottom = 4
			s.add_theme_stylebox_override(k[0], st)
		h.add_child(s)
		var pct := MenuUI.text("%d%%" % roundi(s.value * 100), 18)
		h.add_child(pct)
		s.value_changed.connect(func(v: float) -> void:
			_on_volume(v, VOLUMES[i][0], false)
			pct.text = "%d%%" % roundi(v * 100))
		if i == 1: s.drag_ended.connect(func(_c: bool) -> void: AudioManager.sfx("select.mp3"))
		box.add_child(h)


func _build_help(box: VBoxContainer) -> void:
	for row in HELP:
		var h := MenuUI.line(14)
		var k := MenuUI.text(row[0], 18, MenuUI.GOLD)
		k.custom_minimum_size.x = 170
		h.add_child(k)
		h.add_child(MenuUI.text(row[1], 18))
		box.add_child(h)
	box.add_child(MenuUI.text("旅店（瑪琳家）與神殿可以免費完全恢復。", 16, MenuUI.SUB))


func _build_exit(box: VBoxContainer, keys: bool) -> void:
	box.add_child(MenuUI.text("確定要回到標題嗎？沒有存檔的進度會消失。", 20))
	var h := MenuUI.line(16)
	for x in [["回到標題", true, 0], ["取消", false, 1]]:
		var b := MenuUI.pill(x[0], _on_exit_btn.bind(x[1]), false, keys and _sub == x[2])
		b.custom_minimum_size.x = 180
		h.add_child(b)
	box.add_child(h)
