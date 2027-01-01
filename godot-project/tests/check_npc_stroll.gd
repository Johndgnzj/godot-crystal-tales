extends SceneTree
## 鎮民與屋主散步：會走動、不出固定範圍、不擋門口與出入口、玩家靠近或對話時停下並面向玩家。
## 執行：godot --headless --fixed-fps 60 --path godot-project -s res://tests/check_npc_stroll.gd

var _fail := 0


func _initialize() -> void:
	_run()


func _expect(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["OK" if ok else "FAIL", what])
	if not ok: _fail += 1


func _run() -> void:
	await process_frame
	seed(7)
	var flow: Script = load("res://scripts/game_flow.gd")
	flow.new_game()
	var gs := root.get_node("GameState")
	gs.flag_set("prologue", 1)
	gs.flag_set("ch1_step", 9)
	var dlg := root.get_node("DialogueSystem")
	var town: Node = load("res://scenes/world/painted/town.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	for i in 8: await physics_frame
	var view: Node = town.get_node("View3D")
	var player: Node2D = town.get_node("YSort/Player")
	var home: Array = town.npc_list.map(func(n): return n["pos"])
	var far: Array = home.map(func(_p): return 0.0)
	var walked: Array = home.map(func(_p): return false)
	var bad := {}
	var exits: Array = town.get_node("Zones").get_children().filter(func(z): return String(z.name).begins_with("Exit"))
	for f in 60 * 60:
		await physics_frame
		for i in home.size():
			var at: Vector2 = town._npc_nodes[i]["node"].position
			far[i] = maxf(far[i], at.distance_to(home[i]))
			if view.folk[i].state == "Walk": walked[i] = true
			for d in town.door_list:
				if at.distance_to(d["entry_pos"]) <= town.TALK_RADIUS + d["entry_radius"]: bad["%s 太靠近 %s 門口" % [town.npc_list[i].id, d.label]] = 1
			for z in exits:
				var shape: CollisionShape2D = z.get_node("Shape")
				if Rect2(shape.global_position - shape.shape.size / 2.0, shape.shape.size).has_point(at): bad["%s 走進 %s" % [town.npc_list[i].id, z.name]] = 1
	_expect(bad.is_empty(), "一分鐘內沒有人擋住門口或出入口 %s" % str(bad.keys()))
	for i in home.size():
		if town.npc_list[i].get("still", false): continue
		_expect(walked[i] and far[i] > 25.0 and far[i] <= town.STROLL_RADIUS + .1, "%s 在範圍內走動（最遠 %d）" % [town.npc_list[i].id, far[i]])

	# 走到漢克旁邊說話
	var hank: int = town.npc_list.map(func(n): return n.id).find("hank")
	var node: Node2D = town._npc_nodes[hank]["node"]
	player.global_position = node.position + Vector2(-50, 0)
	await physics_frame
	var stop := node.position
	for i in 400: await physics_frame
	_expect(node.position == stop, "玩家靠近時停下來")
	_expect(town._try_interact() and dlg.is_busy(), "停下來時可以對話")
	for i in 60: await physics_frame
	_expect(absf(angle_difference(view.folk[hank].yaw, -PI / 2.0)) < .2, "對話時面向左邊的玩家")
	while dlg.is_busy():
		dlg.advance()
		await physics_frame

	# 屋內
	for d in town.door_list:
		town._interior.open(d)
		var owner: Node3D = view.room.folk[0]
		var area: Rect2 = view.room.ROOMS[d.key].roam.grow(.01)
		var inside := true
		var from := owner.position
		var most := 0.0
		for i in 60 * 25:
			await physics_frame
			var at := Vector2(owner.position.x, owner.position.z)
			inside = inside and (area.has_point(at) or at.distance_to(Vector2(from.x, from.z)) < .5)
			most = maxf(most, owner.position.distance_to(from))
		_expect(inside and (most > .3 or view.room.ROOMS[d.key].roam.size == Vector2.ZERO), "%s在範圍內走動（最遠 %.1f 公尺）" % [d.label, most])
		town._interior.close()
		await physics_frame
	print("失敗 %d" % _fail)
	quit(1 if _fail else 0)
