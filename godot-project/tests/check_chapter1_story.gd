extends SceneTree
## 第一章主線全程：由新遊戲開始，沿 3D 地圖實際走過每個出口、觸發區與採集點，推進到第一章結束。
##   godot --headless --path godot-project -s res://tests/check_chapter1_story.gd
## 戰鬥只驗證有開打，勝負直接指定；隨機遭遇關閉。只用自己新增的存檔槽，結束時刪除。

const STEP := 8.0

var _fail := 0
var gs: Node
var ds: Node
var sr: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	gs = root.get_node("GameState")
	physics_frame.connect(_watch_walls)
	ds = root.get_node("DialogueSystem")
	sr = root.get_node("SceneRouter")
	load("res://scripts/game_flow.gd").new_game()
	sr.go_to("Town", "home")
	await _settle()
	_at("開場", 1, "Town")
	await _travel(["EFA", "EFB", "EFE", "EFG"])
	await _battle("bear_forced", "story")
	_at("熊的必敗戰，亞倫救場", 2, "EFG")
	_expect(current_scene.is_led() and _cast("alan"), "亞倫在前面帶路")
	_expect(not current_scene._is_enc_at(Vector2(400, 656)), "帶路途中不遇敵")
	await _walk_to(_zone("TriggerTalk"))
	_expect(gs.flag_get("c_s1_walk_talk") == 1, "途中的對話")
	await _walk_to(_zone("TriggerHome"))
	_at("回到家", 4, "Home")
	_expect(not current_scene._npc_nodes[0].node.visible, "漢克已經離開")
	await _walk_to(_zone("TriggerBed"))
	_at("還沒和瑪莎說話，不能上樓", 4, "Home")
	await _talk("marin")
	await _talk("martha")
	_expect(gs.flag_get("gotRing") == 1, "瑪莎交出戒指")
	await _walk_to(_zone("TriggerBed"))
	_at("隔天", 4, "Town")
	_expect(gs.flag_get("gotSword") == 1 and gs.eq_inv.has("hank_blade"), "漢克把劍交給路德")
	await _walk_to(_zone("TriggerFollow"))
	_at("委託還沒出現，不會提早跟蹤", 4, "Town")
	await _walk_to(_zone("TriggerCommission"))
	_expect(gs.flag_get("c_s2_commission") == 1 and not current_scene.is_led() and not _cast("alan"), "亞倫接下委託，自己先走了")
	await _walk_to(_zone("TriggerFollow"))
	_at("偷跟亞倫", 5, "Town")
	await _travel(["NMA"])
	_at("礦山入口與亞倫同行", 6, "NMA")
	_expect(_shown() == ["ludo", "alan"], "3D 畫面有路德與亞倫（%s）" % [_shown()])
	await _travel(["NMB", "NMC", "NME", "NMF"])
	await _battle("prologue_demon", "story")
	_at("魔影必敗戰，逃回鎮上", 7, "Town")
	await _walk_to(_zone("TriggerReport"))
	_at("向公會回報", 8, "Town")
	_expect(current_scene._npc_nodes.any(func(n): return n.id == "marin" and n.node.visible), "瑪琳站在等路德的地方")
	await _walk_to(_zone("TriggerJoin"))
	_at("瑪琳入隊", 9, "Town")
	_expect(_shown() == ["ludo", "marin"], "3D 畫面有路德與瑪琳（%s）" % [_shown()])
	await _visit("guild")
	_expect(gs.flag_get("reg") == 1, "公會登錄")
	await _talk("mira")
	await _travel(["EFA"])
	await _pick("Herb")
	await _travel(["EFB"])
	await _pick("Herb")
	await _travel(["EFC", "EFD"])
	await _pick("Herb")
	_expect(gs.flag_get("herb") == 3, "鏡草三株（%d）" % gs.flag_get("herb"))
	await _travel(["EFC", "EFB", "EFA", "Town"])
	await _talk("mira")
	_expect(gs.flag_get("fq_herb") == 1, "米拉收下鏡草")
	gs.flags["fq"] = 3        # 狼牙與打聽兩件委託不牽涉地圖
	await _talk("gray")
	_at("老葛雷的私託", 10, "Town")
	await _talk("warden")
	_expect(gs.flag_get("ask_warden") == 1, "先問過守衛")
	await _travel(["EFA", "EFB", "EFE", "EFG", "EFDA"])
	sr.go_to("EFDM", "from_j")
	await _settle()
	await _walk_to(_zone("BossChief"))
	await _battle("eforest3_boss", "win")
	_expect(gs.flag_get("efd_boss") == 1 and gs.flag_get("c_efd_chief_win") == 1, "擊退哥布林頭目，戰後對話播完")
	sr.go_to("EFE", "from_g")
	await _settle()
	await _travel(["EFH", "EFI"])
	await _walk_to(_zone("TriggerBear"))
	gs.flags["got_honey"] = 1 # 戰利品由戰鬥場景發放，這裡直接給
	gs.inv_add("fire_honey", 1)
	await _battle("bear_rematch", "win")
	_at("熊的複戰，得到烈火蜂蜜", 11, "EFI")
	await _travel(["EFH", "EFE", "EFB", "EFA", "Town"])
	await _visit("shop")
	_expect(gs.flag_get("honey_wine") == 1, "吉德調好蜂蜜酒")
	await _talk("warden")
	_at("守衛放行", 12, "Town")
	await _travel(["NMA", "NMB", "NMD", "NME", "NMF"])
	await _battle("necro", "win")
	_at("擊退死靈術士，回鎮", 13, "Town")
	_expect(gs.flag_get("c_s6_report") == 1, "向公會回報，第一章完")
	root.get_node("SaveManager").delete_save()
	print("=== CHAPTER1_STORY %s ===" % ("OK" if _fail == 0 else "FAIL（%d）" % _fail))
	quit(0 if _fail == 0 else 1)


## 等轉場與過場都結束。
func _settle() -> void:
	var quiet := 0
	while quiet < 120:
		quiet += 1
		if ds.is_busy():
			ds.advance()
			quiet = 0
		await process_frame
	if current_scene.get("_tracker") != null: current_scene._tracker.set_physics_process(false)


func _travel(ids: Array) -> void:
	for id in ids:
		var from: String = current_scene.scene_id
		var exits := current_scene.get_node("Zones").get_children().filter(func(z): return z.get("to_scene") == id)
		if exits.is_empty():
			_expect(false, "%s 沒有往 %s 的出口" % [from, id])
			return
		await _walk_to(exits[0], id != "EFG" and id != "NMF")
		if current_scene == null or current_scene.get("scene_id") != id:
			_expect(false, "由 %s 走到 %s" % [from, id])
			return


func _zone(id: String) -> Node:
	return current_scene.get_node("Zones/" + id)


## 逐格走到區域中央；中途換場景就停。
func _walk_to(zone: Node, settle := true) -> void:
	var player: CharacterBody2D = current_scene.get_node("YSort/Player")
	var here := current_scene
	var shape: CollisionShape2D = zone.get_node("Shape")
	var path := _path(player, shape.global_position, shape.shape.get_rect().size / 2.0)
	_expect(not path.is_empty(), "%s：走得到 %s" % [here.scene_id, zone.name])
	for p in path:
		if current_scene != here or ds.is_busy(): break
		if here.world_state.inside: here._exit_building()   # 路過門口會自動進屋
		player.global_position = p
		await physics_frame
	for i in 4: await physics_frame
	if settle: await _settle()
	else:
		for i in 6: await process_frame


## 可走格之中最靠近目標中心的一格的路徑；不在範圍內則回傳空陣列。
func _path(player: CharacterBody2D, goal: Vector2, half: Vector2) -> Array:
	var from := player.global_position
	var prev := {from: from}
	var queue: Array = [from]
	var best := from
	var i := 0
	while i < queue.size():
		var at: Vector2 = queue[i]
		i += 1
		if at.distance_to(goal) < best.distance_to(goal): best = at
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var to: Vector2 = at + d * STEP
			if prev.has(to) or player.test_move(Transform2D(0.0, at), d * STEP): continue
			prev[to] = at
			queue.append(to)
	if not Rect2(goal - half, half * 2.0).has_point(best): return []
	var path := [best]
	while path[0] != from: path.push_front(prev[path[0]])
	return path


func _battle(enc: String, result: String) -> void:
	for i in 500:
		if ds.is_busy(): ds.advance()
		if current_scene != null and current_scene.scene_file_path.contains("/battle/"): break
		await physics_frame
	_expect(current_scene.scene_file_path.contains("/battle/") and gs.encounter == enc, "開打 %s" % enc)
	sr.battle_result(result)
	await _settle()


func _talk(id: String) -> void:
	var npc: Dictionary = current_scene.npc_list.filter(func(n): return n.id == id)[0]
	var player: CharacterBody2D = current_scene.get_node("YSort/Player")
	var path := _path(player, npc.pos, Vector2.ONE * (current_scene.TALK_RADIUS - STEP) * .7)
	_expect(not path.is_empty(), "走得到 %s" % id)
	if path.is_empty(): return
	player.global_position = path[-1]
	for i in 4: await physics_frame
	_expect(current_scene._try_interact(), "和 %s 對話" % id)
	await _settle()


## 進屋，把任務相關的指令都做一遍，離開。
func _visit(key: String) -> void:
	var door: Dictionary = current_scene.door_list.filter(func(d): return d.key == key)[0]
	current_scene._enter_building(door)
	for i in 4: await process_frame
	var view: Node = current_scene.get_node("View3D")
	_expect(view.room != null and view.room.folk.size() == gs.party.size() + 1, "%s 的 3D 室內" % key)
	var ui: Node = current_scene._interior
	var done := ["leave", "trade", "rest", "board"]      # 其餘指令逐一執行；完成一件後可能出現下一件
	while true:
		var next: Array = ui._cmds.filter(func(c): return not c.cmd in done)
		if next.is_empty(): break
		done.append(next[0].cmd)
		ui._run_cmd(next[0])
		await _settle()
	current_scene._exit_building()
	await _settle()
	_expect(view.room == null, "離開 %s" % key)


func _pick(prefix: String) -> void:
	var zone: Node = current_scene.get_node("Zones").get_children().filter(func(z): return z.has_method("investigate") and z.flag_name == prefix.to_lower())[0]
	var player: CharacterBody2D = current_scene.get_node("YSort/Player")
	var before: int = gs.flag_get("herb")
	var path := _path(player, zone.global_position, Vector2.ONE * 40.0)
	_expect(not path.is_empty(), "%s：走得到鏡草" % current_scene.scene_id)
	if path.is_empty(): return
	player.global_position = path[-1]
	for i in 6: await physics_frame
	current_scene._try_interact()
	await _settle()
	_expect(gs.flag_get("herb") == before + 1, "%s：採到鏡草" % current_scene.scene_id)


func _cast(who: String) -> bool:
	return current_scene.actors.has(who) and current_scene.actors[who].node.visible


func _shown() -> Array:
	var party: Dictionary = current_scene.get_node("View3D").party
	return party.keys().filter(func(w): return party[w].visible)


func _at(what: String, step: int, scene: String) -> void:
	_expect(gs.flag_get("ch1_step") == step and current_scene.get("scene_id") == scene, "%s：進度 %d 在 %s（得到 %d、%s）" % [what, step, scene, gs.flag_get("ch1_step"), current_scene.get("scene_id")])


func _expect(cond: bool, msg: String) -> void:
	print(("  [OK]   " if cond else "  [FAIL] ") + msg)
	if not cond:
		_fail += 1
		if _fail > 5: quit(1)


var _in_wall := {}

## 過場走位、帶路的人（含被帶走的鎮民）每一幀都不能在牆或房子裡。
func _watch_walls() -> void:
	var s := current_scene
	if s == null or s.get("_npc_nodes") == null or not s.has_node("View3D"): return
	for a in s._npc_nodes + s.actors.values():
		if not a["node"].visible or a["node"].is_queued_for_deletion(): continue
		var at: Vector2 = a["node"].position / 32.0
		for w in s.get_node("View3D").map.get("solids", []):
			if at.x > w.x and at.x < w.X and at.y > w.z and at.y < w.Z and not _in_wall.has([s.scene_id, a["id"]]):
				_in_wall[[s.scene_id, a["id"]]] = true
				_expect(false, "%s 在 %s 走進牆或房子（%s）" % [a["id"], s.scene_id, a["node"].position])
