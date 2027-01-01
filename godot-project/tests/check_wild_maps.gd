extends SceneTree
## 野外與礦坑的 3D 地圖：由每個落點走得到所有出口、觸發區、寶箱與採集點；3D 畫面載入沒有缺件。
##   godot --headless --path godot-project -s res://tests/check_wild_maps.gd [-- EFA NMC …]

const STEP := 8.0   ## 通行搜尋的格距（像素）

var _fail := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	load("res://scripts/game_flow.gd").new_game()
	var ids := OS.get_cmdline_user_args()
	if ids.is_empty():
		for f in DirAccess.get_files_at("res://scenes/world/hd2d_trial/maps"): if f not in ["HOME.json", "LOFT.json"]: ids.append(f.get_basename())   # 室內，沒有野外地形
	for id in ids: await _check(id)
	print("=== WILD_MAPS %s ===" % ("OK" if _fail == 0 else "FAIL（%d）" % _fail))
	quit(0 if _fail == 0 else 1)


func _check(id: String) -> void:
	var router: Node = root.get_node("/root/SceneRouter")
	var map: Node = load(router.SCENE_PATHS[id]).instantiate()
	root.add_child(map)
	for i in 4: await physics_frame
	var bad := []
	var view: Node = map.get_node_or_null("View3D")
	if view == null or view.cam == null or view.party.is_empty(): bad.append("3D 畫面沒有建立")
	var goals := {}      # 名稱 -> [位置, 可接受的半寬高]
	for z in map.get_node("Zones").get_children():
		if not z is Area2D or z.get("enabled") == false: continue
		var shape: CollisionShape2D = z.get_node("Shape")
		var half: Vector2 = shape.shape.get_rect().size / 2.0
		if z.has_method("investigate"): half = Vector2.ONE * (map.TALK_RADIUS - STEP)
		goals[z.name] = [shape.global_position, half]
	for c in map.chest_list: goals[c.id] = [Vector2(c.tx + .5, c.ty + .5) * 32.0, Vector2.ONE * 40.0]
	var player: CharacterBody2D = map.get_node("YSort/Player")
	var seen := {}
	for k in map.spawns:
		var at: Vector2 = map.spawns[k]
		if player.test_move(Transform2D(0.0, at), Vector2.ZERO): bad.append("落點 %s 卡在障礙裡" % k)
		if seen.is_empty(): seen = _reachable(player, at)
		elif not seen.keys().any(func(p): return (p as Vector2).distance_to(at) < STEP): bad.append("落點 %s 與其他落點不相通" % k)
	for g in goals:
		if not seen.keys().any(func(p): return Rect2(goals[g][0], Vector2.ZERO).grow_individual(goals[g][1].x, goals[g][1].y, goals[g][1].x, goals[g][1].y).has_point(p)): bad.append("走不到 %s" % g)
	_fail += bad.size()
	print("  [%s] %s（%d 項目標）%s" % ["OK" if bad.is_empty() else "FAIL", id, goals.size(), "、".join(bad)])
	map.free()


func _reachable(player: CharacterBody2D, from: Vector2) -> Dictionary:
	var seen := {from: true}
	var queue: Array = [from]
	while not queue.is_empty():
		var at: Vector2 = queue.pop_back()
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var to: Vector2 = at + d * STEP
			if seen.has(to) or player.test_move(Transform2D(0.0, at), d * STEP): continue
			seen[to] = true
			queue.append(to)
	return seen
