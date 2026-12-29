extends SceneTree
## 戰鬥介面：用真的滑鼠事件從指令點到結算，確認每個畫面上的東西點得到、量條與特寫框正常。
## 執行：godot --headless --fixed-fps 30 --path godot-project -s res://tests/check_battle_ui.gd
var fails := 0
var b: Node


func _initialize() -> void: run()


func _ck(what: String, ok: bool) -> void:
	print(("  ok  " if ok else "FAIL  ") + what)
	if not ok: fails += 1


func _frames(n: int) -> void:
	for i in n: await process_frame


func _tap(c: Control) -> void:
	var p := root.get_final_transform() * c.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.position = p
		e.global_position = p
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _until(states: Array, limit := 1500) -> bool:
	for i in limit:
		if b.state in states: return true
		await process_frame
	return false


func _open(enc: String, party: Array) -> void:
	var gs := root.get_node("GameState")
	var gf = load("res://scripts/game_flow.gd")
	gf.new_game()
	gs.party = party.map(func(id): return gf.make_member(id))
	for m in gs.party:
		for s in root.get_node("ContentDB").get_all_skills():
			if s.char_class == m.cls: m.sk[s.id] = 1
	gs.inv_add("potion", 3)
	gs.flag_set("ch1_step", 9)
	gs.encounter = enc
	b = load("res://scenes/battle/battle.tscn").instantiate()
	root.add_child(b)
	await _frames(3)
	for f in b.foes: f.atk = 1


func _close() -> void:
	b.queue_free()
	await _frames(2)


func run() -> void:
	await process_frame
	while not root.get_node("ContentDB").is_loaded: await process_frame
	seed(3)
	await _open("ch1_boss", ["ludo", "marin", "alan"])
	var hud = b.hud
	_ck("頭目特寫用立繪", hud.boss_box.visible and hud.boss_pic.texture.resource_path.ends_with("portrait_goblin_chief.png"))
	_ck("輪到我方", await _until(["menu"]))
	await _tap(hud.cmds[0])
	_ck("點攻擊寶石 → 選目標", b.state == "target")
	await _tap(hud.aim_box.get_child(0))
	_ck("點返回 → 指令", b.state == "menu")
	await _tap(hud.cmds[1])
	_ck("點技能寶石 → 清單", b.state == "skill" and hud.list_box.visible)
	await _tap(hud.list_back)
	_ck("清單點返回 → 指令", b.state == "menu")
	await _tap(hud.cmds[2])
	_ck("點道具寶石 → 清單", b.state == "item")
	await _tap(hud.item_rows[0])
	_ck("點藥水 → 選同伴", b.state == "target_ally")
	await _tap(hud.cards[0].node)
	_ck("點狀態列的同伴 → 使用", b.state == "anim")
	_ck("再輪到我方", await _until(["menu"]))
	await _tap(hud.cmds[1])
	await _tap(hud.skill_rows[0])
	_ck("點技能 → 選目標", b.state == "target")
	await _tap(hud.foe_nodes[0].sprite)
	_ck("點敵人 → 出招", b.state == "anim")
	await _tap(hud.log_btn)
	_ck("訊息開關", hud.log_box.visible)
	await _tap(hud.log_btn)
	await _tap(hud.auto_btn)
	_ck("自動開關", root.get_node("GameState").auto_battle)
	for f in b.foes: f.hp = 1
	for h in b.heroes: h.exp = 700      # 連升數級，結算文字最長
	_ck("自動打到勝利", await _until(["win"], 6000))
	root.get_node("GameState").auto_battle = false
	await _frames(20)
	var ok: Control = hud.result.get_child(hud.result.get_child_count() - 1)
	var page: Control = hud.result_page
	_ck("結算內容在畫面內（底 %d）" % page.get_global_rect().end.y, page.get_global_rect().end.y <= 700)
	await _close()

	# 四人隊伍、超過五樣道具：清單排兩欄、不蓋住狀態列
	await _open("forest", ["ludo", "marin", "lily", "jess"])
	hud = b.hud
	await _until(["menu"])
	_ck("沒有頭目時不顯示頭目血條", not hud.boss_box.visible)
	for c in hud.cards: _ck("狀態列在畫面內：" + c.unit.name, c.node.position.x >= 440 and c.node.position.x + c.node.size.x <= 1280)
	for c in hud.cmds: _ck("指令夠大", c.size.x >= 88 and c.size.y >= 88)

	# 只用鍵盤走一輪，最後敗北
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	_ck("鍵盤：技能清單", b.state == "skill" and hud.list_box.visible)
	await _key(KEY_ESCAPE)
	_ck("鍵盤：返回指令", b.state == "menu")
	await _key(KEY_LEFT)
	await _key(KEY_ENTER)
	_ck("鍵盤：選目標", b.state == "target")
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	_ck("鍵盤：出招", b.state == "anim")
	await _until(["menu"])
	for h in b.heroes:
		h.hp = 0
		h.alive = false
	b._check_end()
	await _frames(20)
	while hud.result.modulate.a < 1.0: await process_frame
	_ck("敗北畫面顯示", b.state == "lose" and hud.result.visible)
	var gone := [0]
	root.get_node("SceneRouter").scene_change_requested.connect(func(_t, _s): gone[0] += 1)
	var spot := Control.new()            # 右上角空白處
	spot.position = Vector2(1000, 200)
	root.add_child(spot)
	await _tap(spot)
	_ck("點空白處 → 離開結算", gone[0] == 1)
	print("[battle_ui] fails=", fails)
	quit(1 if fails else 0)
