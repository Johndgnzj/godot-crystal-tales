extends SceneTree

## headless 冒煙：選單/HUD 場景實例化 ＋ 各分頁建節點不崩，並用按鍵與點擊實際操作。
##   /Applications/Godot.app/Contents/MacOS/Godot --headless -s res://tests/check_menu_smoke.gd --path .
##
## 視覺正確性仍須目視（tests/screenshot.gd menu:頁）。

var _fail := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame   # 等 autoload 掛上
	print("=== check_menu_smoke ===")
	var gf: GDScript = load("res://scripts/game_flow.gd")
	if gf == null:
		print("  [FAIL] game_flow.gd 載入失敗"); print("=== MENU_SMOKE FAIL ==="); quit(1); return
	gf.new_game()   # 合法隊伍，讓各分頁有資料可組

	# --- HUD（未改動，維持覆蓋）---
	var hud_ps: PackedScene = load("res://scenes/ui/hud.tscn")
	_expect(hud_ps != null, "hud.tscn 載入為 PackedScene")
	var hud: Node = hud_ps.instantiate()
	root.add_child(hud)
	await process_frame
	if hud.has_method("set_scene_id"):
		hud.set_scene_id("Town")
	await process_frame
	var menu_btn: Node = hud.get_node_or_null("Root/MenuBtn")
	_expect(menu_btn != null, "HUD 右上角選單圖示鈕存在")

	# --- 實例化選單（新框架）---
	var menu_ps: PackedScene = load("res://scenes/ui/menu_root.tscn")
	_expect(menu_ps != null, "menu_root.tscn 載入為 PackedScene")
	var menu: Node = menu_ps.instantiate()
	root.add_child(menu)
	await process_frame   # _ready 建框架與各頁

	menu.set_scene_id("Town")
	menu._open_menu()
	_expect(menu.is_open(), "選單開啟 is_open()=true")
	await process_frame

	for t in menu.PAGES:
		menu.show_page(t)
		await process_frame
		_expect(menu._pages[t].visible and menu._pages[t]._content.get_child_count() > 0, "[%s] 顯示且有內容" % t)

	# -s 主腳本編譯早於 autoload 掛上，不可直接引用會鏈到 autoload 的 class_name（MenuLogic／Derive）。
	var gs: Node = root.get_node("/root/GameState")
	gs.party = [gf.make_member("ludo"), gf.make_member("marin")]
	var m: Dictionary = gs.party[0]
	gs.eq_inv = ["iron_sword"]

	# --- 鍵盤 ---
	menu.show_page("隊伍")
	await _key("move_down")
	await _key("ui_accept")
	_expect(menu.page == "角色" and menu._pages["角色"]._m().id == "marin", "按鍵：選瑪琳進角色頁")
	await _key("move_left")
	_expect(menu._pages["角色"]._m().id == "ludo", "按鍵：左右換隊員")
	await _key("ui_accept")
	await _key("ui_accept")
	_expect(m.eq.weapon == "iron_sword" and gs.eq_inv == ["short_sword"], "按鍵：換武器")
	await _key("ui_cancel")
	_expect(menu.page == "隊伍" and menu.is_open(), "按鍵：Esc 回隊伍頁")
	await _key("move_right")
	_expect(menu.page == "技能", "按鍵：切到技能分頁")
	m.spts = 2
	await _key("ui_accept")
	await _key("ui_accept")
	_expect(int(m.sk.power_strike) == 2 and int(m.spts) == 1, "按鍵：強力斬升級")
	await _key("move_down")
	await _key("move_right")
	await _key("ui_accept")
	_expect(not m.sk.has("riposte") and int(m.spts) == 1, "按鍵：未開放的招式不能學")
	await _key("ui_cancel")
	await _key("ui_cancel")
	_expect(not menu.is_open(), "按鍵：Esc 逐層退出")

	# --- 點擊（觸控同一條路徑）---
	menu.request_open("技能")
	await process_frame
	await _tap(Vector2(308, 350))
	_expect(menu._pages["技能"]._route == 1 and menu._pages["技能"]._tier == 0, "點擊：選架刃援護")
	await _tap(Vector2(1106, 640))
	_expect(int(m.sk.get("cover_blade", 0)) == 1 and int(m.spts) == 0, "點擊：學會架刃援護")
	await _tap(Vector2(64, 220))
	_expect(menu._pages["技能"]._m().id == "marin", "點擊：換成瑪琳")
	await _tap(Vector2(300, 32))
	_expect(menu.page == "道具", "點擊：切到道具")
	m.hp = 1
	gs.inv_add("potion", 1)
	var had: int = gs.inv_get("potion")
	menu.show_page("道具")
	await process_frame
	await _tap(Vector2(1040, 590))
	_expect(m.hp > 1 and gs.inv_get("potion") == had - 1, "點擊：對路德用藥水")
	menu.show_page("系統")
	await process_frame
	await _tap(Vector2(500, 400))
	_expect(menu._pages["系統"]._menu == 3 and menu._pages["系統"]._level == 1, "點擊：打開設定")
	var am: Node = root.get_node("/root/AudioManager")
	await _tap(Vector2(581, 207))
	_expect(am.volume("Bgm") < .8, "點擊：音樂音量調低（%.1f）" % am.volume("Bgm"))
	am.set_volume("Bgm", 1.0)
	await _tap(Vector2(52, 34))
	_expect(menu._pages["系統"]._level == 0, "點擊：左上角返回一層")
	await _tap(Vector2(52, 34))
	_expect(not menu.is_open(), "點擊：左上角關閉選單")

	# 稱號：ALL 依解鎖先後排列，index 0 即 t_rookie（req ch1_step>=8）。
	gs.flag_set("ch1_step", 8)
	menu.request_open("角色")
	menu._pages["角色"]._open_story()
	menu._pages["角色"]._wear(0)
	_expect(String(gs.flags.get("eqTitle", "")) == "t_rookie", "稱號佩戴寫入 eqTitle")

	# 三人隊（含沒有技能樹的亞倫）
	gs.party.append(gf.make_member("alan"))
	for t in ["隊伍", "角色", "技能"]:
		menu.show_page(t)
		if t != "隊伍": menu._pages[t]._on_member(2)
		await process_frame
		await process_frame
		_expect(menu._pages[t]._content.get_child_count() > 0, "三人隊[%s] 正常" % t)

	print("=== %s ===" % ("MENU_SMOKE OK" if _fail == 0 else "MENU_SMOKE FAIL（%d）" % _fail))
	quit(0 if _fail == 0 else 1)


func _expect(cond: bool, msg: String) -> void:
	if cond:
		print("  [OK]   " + msg)
	else:
		_fail += 1
		print("  [FAIL] " + msg)


func _key(action: String) -> void:
	Input.action_press(action)
	await process_frame
	await process_frame
	Input.action_release(action)
	await process_frame


func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e, true)
		await process_frame
	await process_frame
