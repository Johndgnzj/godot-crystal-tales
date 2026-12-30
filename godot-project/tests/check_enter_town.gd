extends SceneTree

## headless：新遊戲 → 進 Town，把世界場景 _ready/_physics_process 的 runtime bug 逼出來。
##   /Applications/Godot.app/Contents/MacOS/Godot --headless --quit-after 300 -s res://tests/check_enter_town.gd --path .

const STEP := 8.0   ## 通行搜尋的格距（像素）

var _fail := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	print("=== check_enter_town ===")
	var gs: Node = root.get_node("/root/GameState")
	var flow: GDScript = load("res://scripts/game_flow.gd")   # runtime load：autoload 註冊後才編譯
	flow.new_game()
	# 2026-08-19：第一章重構後開場只有路德（亞倫小節3 guest 入隊、瑪琳小節4 入隊，見 TASKS/13 附錄A）；
	# 對 flow.START_PARTY.size() 斷言，之後起始隊伍再改也不用回頭修這裡。
	_expect(gs.party.size() == flow.START_PARTY.size(),
		"新遊戲隊伍就緒（%d 人，期望 %d）" % [gs.party.size(), flow.START_PARTY.size()])

	# 2026-08-19：改讀 SceneRouter 對照表的 Town（＝手繪版 painted/town.tscn）。
	# 先前寫死 res://scenes/world/town.tscn＝已封存的舊 tile 版，等於一直在測不是遊戲在跑的那張。
	var town_path: String = root.get_node("SceneRouter").SCENE_PATHS.get("Town", "")
	var packed: PackedScene = load(town_path) if town_path != "" else null
	if packed == null:
		print("  [FAIL] Town 場景載入失敗（path=%s）" % town_path); _finish(); return
	var town: Node = packed.instantiate()
	if town == null:
		print("  [FAIL] town 實例化回 null"); _finish(); return
	root.add_child(town)          # 觸發 world_scene._ready()
	for i in 8:
		await process_frame       # 跑幾幀讓 _ready + _physics_process 執行

	var player: Node = town.get_node_or_null("YSort/Player")
	_expect(player != null, "玩家節點 YSort/Player 存在")
	if player != null:
		var pos: Vector2 = player.global_position
		_expect(pos != Vector2.ZERO, "玩家有被定位到出生點（pos=%s）" % pos)
	if player == null:
		_finish(); return

	# 芳蕾鎮的畫面與碰撞外形由 3D 場景提供
	var view: Node = town.get_node_or_null("View3D")
	_expect(view != null and view.cam != null and view.cam.current, "3D 畫面的鏡頭啟用中")
	_expect(view != null and view.folk.size() == town.npc_list.size(), "鎮民全部出現在 3D 畫面")

	# 由出生點走得到每扇門、每位鎮民、每個出入口與觸發點
	var seen := _reachable(player)
	for d in town.door_list:
		_expect(_near(seen, d["entry_pos"], d["entry_radius"]), "走得到門口：%s" % d["label"])
		_expect(_near(seen, d["outside_pos"], STEP), "門外可站立：%s" % d["label"])
		# 對話優先於進屋，鎮民太靠近門口會進不去
		_expect(town.npc_list.all(func(n): return (n["pos"] as Vector2).distance_to(d["entry_pos"]) > town.TALK_RADIUS + d["entry_radius"]), "門口沒有被鎮民擋住：%s" % d["label"])
	for n in town.npc_list:
		_expect(_near(seen, n["pos"], town.TALK_RADIUS - STEP), "可以對話：%s" % n["id"])
	for k in town.spawns:
		_expect(_near(seen, town.spawns[k], STEP), "出生點可通行：%s" % k)
	for z in town.get_node("Zones").get_children():
		var shape: CollisionShape2D = z.get_node("Shape")
		var half: Vector2 = shape.shape.size / 2.0
		_expect(seen.any(func(p): return Rect2(shape.global_position - half, half * 2.0).has_point(p)), "走得進觸發區：%s" % z.name)

	town.queue_free()
	_finish()


## 用玩家自己的碰撞形狀，由目前位置往四方搜尋能走到的所有點。
func _reachable(player: CharacterBody2D) -> Array:
	var seen := {player.global_position: true}
	var queue: Array = [player.global_position]
	while not queue.is_empty():
		var at: Vector2 = queue.pop_back()
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var to: Vector2 = at + d * STEP
			if seen.has(to) or player.test_move(Transform2D(0.0, at), d * STEP):
				continue
			seen[to] = true
			queue.append(to)
	return seen.keys()


func _near(points: Array, to: Vector2, radius: float) -> bool:
	return points.any(func(p): return (p as Vector2).distance_to(to) <= radius)


func _finish() -> void:
	print("=== ENTER_TOWN %s ===" % ("OK" if _fail == 0 else "FAIL（%d）" % _fail))
	quit(0 if _fail == 0 else 1)


func _expect(cond: bool, msg: String) -> void:
	if cond:
		print("  [OK]   " + msg)
	else:
		_fail += 1
		print("  [FAIL] " + msg)
