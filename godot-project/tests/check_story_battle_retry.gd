extends SceneTree

## headless 驗證：主線定點戰沒打贏（戰敗／逃跑／中途關遊戲）之後仍能重新觸發，不會卡死主線。
##   /Applications/Godot.app/Contents/MacOS/Godot --headless -s res://tests/check_story_battle_retry.gd --path .
## 只動自己新增的存檔槽，結束時刪除，不碰既有存檔。

var _fail := 0
var gs: Node
var sm: Node
var ds: Node
var sr: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	print("=== check_story_battle_retry ===")
	gs = root.get_node("GameState")
	sm = root.get_node("SaveManager")
	ds = root.get_node("DialogueSystem")
	sr = root.get_node("SceneRouter")

	await _check_boss("死靈術士", "NMF", 12, "necro", "c_necro_intro", 13)
	await _check_boss("熊複戰", "EFI", 10, "bear_rematch", "c_s5_bear", 11)
	await _check_quit("魔影必敗戰", "NMF", 6, "prologue_demon", 7)
	await _check_quit("森林熊必敗戰", "EFG", 1, "bear_forced", 3)

	print("=== %s ===" % ("STORY_BATTLE_RETRY OK" if _fail == 0 else "STORY_BATTLE_RETRY FAIL（%d）" % _fail))
	quit(0 if _fail == 0 else 1)


## 可勝可敗的頭目戰：不能逃跑跳過；戰敗後能再戰；打贏才算完成並推進主線。
func _check_boss(label: String, scene: String, step: int, enc: String, once: String, next_step: int) -> void:
	_new_game(step)
	await _reach_battle(scene)
	_expect(_in_battle(enc), label + "：首次觸發")
	for i in 30:
		if _in_battle(enc):
			current_scene.actor = current_scene.heroes[0]
			current_scene._pick_menu(3)
	await _frames(5)
	_expect(_in_battle(enc), label + "：不能逃跑跳過")

	sr.battle_result("lose")
	await _finish_dialogue()
	await _reach_battle(scene)
	_expect(_in_battle(enc), label + "：戰敗後能再次觸發")

	gs.encounter = enc
	gs.return_scene = scene
	sr.battle_result("win")
	await _frames(5)
	_expect(gs.flag_get(once) == 1, label + "：獲勝後標記完成")
	await _finish_dialogue()
	_expect(gs.flag_get("ch1_step") == next_step, "%s：獲勝後主線推進到 %d（得到 %d）" % [label, next_step, gs.flag_get("ch1_step")])
	await create_timer(1.5).timeout   # 等過場的淡出轉場跑完，免得影響下一段
	await _finish_dialogue()   # 回到芳蕾鎮後可能接著播進場過場
	sm.delete_save()


## 戰鬥中關掉遊戲再讀檔：回到現場要能重新開打。
func _check_quit(label: String, scene: String, step: int, enc: String, next_step: int) -> void:
	_new_game(step)
	sm.save_game(scene, 640.0, 740.0)
	await _reach_battle(scene)
	_expect(_in_battle(enc), label + "：首次觸發")
	_expect(sm.load_game(sm.current_slot), label + "：讀檔")
	await _reach_battle(scene)
	_expect(_in_battle(enc), label + "：中途關遊戲後能再次觸發")
	sr.battle_result("story")
	await _finish_dialogue()
	_expect(gs.flag_get("ch1_step") == next_step, "%s：撐過後主線推進到 %d（得到 %d）" % [label, next_step, gs.flag_get("ch1_step")])
	await create_timer(1.5).timeout   # 等過場的淡出轉場跑完，免得影響下一段
	await _finish_dialogue()   # 回到芳蕾鎮後可能接著播進場過場
	sm.delete_save()


func _new_game(step: int) -> void:
	load("res://scripts/game_flow.gd").new_game()
	gs.flags["ch1_step"] = step


## 進場景 → 播完過場 →（EF-I 熊站在路中，走進觸發區）→ 等切到戰鬥。
func _reach_battle(scene: String) -> void:
	sr.go_to(scene, "start")
	await _frames(5)
	var trigger := current_scene.get_node_or_null("Zones/TriggerBear")
	if trigger != null:
		for i in 10:
			await physics_frame
		current_scene.get_node("YSort/Player").global_position = trigger.global_position
		for i in 5:
			await physics_frame
	await _finish_dialogue()
	for i in 400:   # 自動走位演出最長 5 秒
		if current_scene != null and current_scene.scene_file_path.contains("/battle/"):
			return
		await physics_frame


func _in_battle(enc: String) -> bool:
	return current_scene != null and current_scene.scene_file_path.contains("/battle/") and gs.encounter == enc


func _finish_dialogue() -> void:
	await _frames(5)
	while ds.is_busy():
		ds.advance()
	await _frames(5)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _expect(cond: bool, msg: String) -> void:
	print(("  [OK]   " if cond else "  [FAIL] ") + msg)
	if not cond:
		_fail += 1
