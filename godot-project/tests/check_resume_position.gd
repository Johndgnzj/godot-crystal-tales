extends SceneTree

## headless 驗證：讀檔回到存檔時的場景與座標（實際切世界場景，走零參數存檔這條遊戲內路徑）。
##   /Applications/Godot.app/Contents/MacOS/Godot --headless -s res://tests/check_resume_position.gd --path .
## 只動自己新增的存檔槽，結束時刪除，不碰既有存檔。

var _fail := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	print("=== check_resume_position ===")
	var gs: Node = root.get_node("GameState")
	var sm: Node = root.get_node("SaveManager")
	var ds: Node = root.get_node("DialogueSystem")
	load("res://scripts/game_flow.gd").new_game()

	# --- 進場自動存檔 ---
	await _go("EFA", "from_Town")
	var slot: int = sm.current_slot
	_expect(slot > 0, "進場自動存檔配到新槽")
	_expect(_saved(sm, slot).get("scene") == "EFA", "進場存檔場景=EFA")

	# --- 迷宮不能手動存檔，但打完一場回到地圖會自動存、讀檔照常 ---
	_expect(await _save_rows() == 0, "迷宮：存檔頁沒有可存的列")
	var count: int = sm.list_slots().size()
	current_scene._menu._pages["系統"]._on_row(0)
	_expect(sm.list_slots().size() == count, "迷宮：點存檔頁不會寫出存檔")
	gs.party[0]["exp"] = 7
	gs.encounter = "forest"
	gs.return_scene = "EFA"
	root.get_node("SceneRouter").battle_result("win")
	for i in 5:
		await process_frame
	_expect(int(_saved(sm, slot)["party"][0]["exp"]) == 7, "迷宮：打贏回到地圖後自動存下經驗值")
	await _go("EFA", "from_Town")

	# --- 走動後存檔 → 換場景 → 讀檔回原位 ---
	var pos: Vector2 = _player().global_position + Vector2(24, 0)
	_player().global_position = pos
	sm.save_game()
	await _go("Town", "home")
	_expect(ds.is_busy(), "Town 開場過場播放中")
	_expect(_saved(sm, slot).get("scene") == "EFA", "過場播放中進場不覆寫存檔")
	await _resume(sm, slot)
	_expect(current_scene.scene_id == "EFA", "讀檔回到 EFA（得到 %s）" % current_scene.scene_id)
	_expect(_player().global_position.distance_to(pos) < 2.0, "讀檔回到原座標（%s，期望 %s）" % [_player().global_position, pos])

	# --- 過場播完後恢復進場存檔；東之森深處也能續玩 ---
	while ds.is_busy():
		ds.advance()
	await _go("EFDA", "")
	await _resume(sm, slot)
	_expect(current_scene.scene_id == "EFDA", "讀檔回到 EFDA（得到 %s）" % current_scene.scene_id)

	# --- 室內存檔記門外座標 ---
	gs.flags["c_s1_open"] = 1
	await _go("Town", "home")
	var door: Dictionary = current_scene.door_list[0]
	current_scene._enter_building(door)
	sm.save_game()
	var outside: Vector2 = current_scene._door_outside_pos(door)
	var d := _saved(sm, slot)
	_expect(d.get("scene") == "Town" and Vector2(d["x"], d["y"]).distance_to(outside) < 2.0, "室內存檔＝門外座標")

	current_scene._exit_building()
	_expect(await _save_rows() == sm.list_saves().size() + 1, "鎮上：可以存檔與新增存檔")

	# --- 不在世界場景時沿用舊位置 ---
	await _go("Title", "")
	sm.save_game()
	_expect(_saved(sm, slot).get("scene") == "Town", "標題畫面存檔不覆寫場景")

	# --- 閣樓只用來演出、沒有出口：演完切回鎮上的途中關遊戲，讀檔要回家門口，不能困在閣樓 ---
	gs.flags["ch1_step"] = 4
	await _go("Loft", "start")
	_expect(ds.is_busy(), "閣樓的夜晚播放中")
	while ds.is_busy():
		ds.advance()
	for i in 120:
		await process_frame
	_expect(current_scene.scene_id == "Town" and ds.is_busy(), "已切回鎮上，隔天早上播放中")
	await _resume(sm, slot)
	_expect(current_scene.scene_id == "Town", "讀檔回到鎮上（得到 %s）" % current_scene.scene_id)
	_expect(_player().global_position.distance_to(current_scene.spawns["home"]) < 2.0, "站在家門口（%s）" % _player().global_position)

	sm.delete_save(slot)
	print("=== %s ===" % ("RESUME_POSITION OK" if _fail == 0 else "RESUME_POSITION FAIL（%d）" % _fail))
	quit(0 if _fail == 0 else 1)


## 開選單到系統→存檔，回傳可存的列數。
func _save_rows() -> int:
	var menu: Node = current_scene._menu
	menu._open_menu()
	menu._set_tab("系統")
	menu._pages["系統"]._on_menu(0)
	await process_frame
	return menu._pages["系統"]._row_count()


func _go(scene: String, spawn: String) -> void:
	root.get_node("SceneRouter").go_to(scene, spawn)
	for i in 5:
		await process_frame


func _resume(sm: Node, slot: int) -> void:
	_expect(sm.load_game(slot), "讀檔成功")
	await _go(sm.loaded_scene, "")


func _player() -> Node2D:
	return current_scene.get_node("YSort/Player")


func _saved(sm: Node, slot: int) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(sm.slot_path(slot)))


func _expect(cond: bool, msg: String) -> void:
	print(("  [OK]   " if cond else "  [FAIL] ") + msg)
	if not cond:
		_fail += 1
