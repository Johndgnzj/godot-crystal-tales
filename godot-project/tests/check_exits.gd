extends SceneTree
## 逐一核對每個出入口：從該圖的每個落點，用方向鍵實際走進每個出口（途中避開其他出口與門），
## 確認到對的地圖、站在對的落點、按住方向鍵不會又被傳走，且兩邊出口互相對應；另查有條件的出口與室內的門。
## 寶箱與撿取物也逐一走過去按互動鍵，確認真的拿得到；開箱前後從八個方向推，都走不上寶箱。
##   godot --headless --fixed-fps 60 --path godot-project -s res://tests/check_exits.gd [-- Town EFA …]
## 隨機遭遇與過場關閉。只用自己新增的存檔槽，結束時刪除。

const STEP := 8.0
const OPEN := 99      ## 所有有條件的出口都開放的進度

var _fail := 0
var _walks := 0
var _exits := 0
var _taken := []
var gs: Node
var ds: Node
var sr: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	gs = root.get_node("GameState")
	ds = root.get_node("DialogueSystem")
	sr = root.get_node("SceneRouter")
	load("res://scripts/game_flow.gd").new_game()
	for f in DirAccess.get_files_at("res://resources/content/dialogue/cuts"):
		var cut: Resource = load("res://resources/content/dialogue/cuts/" + f.trim_suffix(".remap"))
		if cut.once != "": gs.flags[cut.once] = 1
	var ids: Array = Array(OS.get_cmdline_user_args())
	if ids.is_empty(): ids = sr.SCENE_PATHS.keys().filter(func(k): return sr.SCENE_PATHS[k].contains("/world/") and k != "CALA")
	for id in ids: await _check(id)
	root.get_node("SaveManager").delete_save()
	print("=== EXITS %s ===（%d 個出口，走了 %d 趟；拿到 %d 個寶箱與撿取物：%s）" % ["OK" if _fail == 0 else "FAIL %d" % _fail, _exits, _walks, _taken.size(), "、".join(_taken)])
	quit(0 if _fail == 0 else 1)


func _check(id: String) -> void:
	await _enter(id, "start")
	if not _here(id):
		_expect(false, "%s 進不去，停在 %s" % [id, current_scene.get("scene_id")])
		return
	var spawns: Array = current_scene.spawns.keys()
	var names: Array = _zones().map(func(z): return String(z.name))
	for n in names:
		_exits += 1
		await _enter(id, "start")
		var z: Node = _zone(n)
		if not z.enabled or z.to_scene == "":
			await _walk("start", z)
			_expect(_here(id), "%s.%s 未開放，走進去不換場景" % [id, n])
			continue
		await _pair(id, z)
		await _enter(id, "start")
		z = _zone(n)
		if z.has_min_step: await _locked(id, n, z.min_step)
		for s in spawns:
			await _enter(id, s)
			z = _zone(n)
			var to: String = z.to_scene
			var at: String = z.spawn_id
			_walks += 1
			var keys: Array = await _walk(s, z)
			if not _here(to):
				_expect(false, "%s 由 %s 走 %s：應到 %s，實際在 %s %s，按著 %s" % [id, s, n, to, current_scene.get("scene_id"), _player().global_position.round(), keys])
				_hold([])
				continue
			var off: float = _player().global_position.distance_to(current_scene.spawns[at])
			for i in 60: await physics_frame      # 換圖後玩家通常還按著方向鍵
			var stay := _here(to)
			_hold([])
			for i in 20: await physics_frame
			_expect(off < 16.0 and stay and _here(to), "%s 由 %s 走 %s 到 %s.%s（落點差 %.0f，按著 %s 一秒後在 %s）" % [id, s, n, to, at, off, keys, current_scene.scene_id])
	for d in current_scene.door_list.duplicate(true) if id == "Town" else []: await _door(id, d)
	await _enter(id, "start")
	for c in current_scene.chest_list.duplicate():
		await _push(id, c, "開箱前")
		await _take(id, c.id, func(): return current_scene._find_near_chest().get("id") == c.id, func(): return gs.chest_is_opened(c.id))
		await _push(id, c, "開箱後")
	await _enter(id, "start")
	for z in _zones_all().filter(func(z): return z.has_method("investigate")).map(func(z): return z.name):
		await _take(id, z, func(): return current_scene._find_near_pickup() == _zone(z), func(): return not _zone(z).visible)


## 從寶箱四周走得到的位置，按住方向鍵朝寶箱推，腳下的碰撞框不能壓到寶箱模型。
func _push(id: String, c: Dictionary, when: String) -> void:
	await _enter(id, "start")
	var p := _player()
	var seen: Array = _search(p.global_position).seen.keys()
	var mid := Vector2(c.tx + .5, c.ty + .5) * 32.0
	var box := Rect2()
	for m in current_scene.get_node("View3D").chests.filter(func(e): return e[0] == c.id)[0].slice(1).filter(func(n): return n.visible)[0].find_children("*", "MeshInstance3D", true, false):
		var a: AABB = m.global_transform * m.get_aabb()
		var r := Rect2(a.position.x * 32.0, a.position.z * 32.0, a.size.x * 32.0, a.size.z * 32.0)
		box = r if box.size == Vector2.ZERO else box.merge(r)
	var feet: CollisionShape2D = p.get_node("Shape")
	var tried := 0
	var on := 0.0      # 壓到寶箱最深幾像素
	for d in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var near := seen.filter(func(at): return at.distance_to(mid + d * 40.0) < 9.0)
		if near.is_empty(): continue
		tried += 1
		p.global_position = near[0]
		var keys := []
		if d.x != 0: keys.append("move_left" if d.x > 0 else "move_right")
		if d.y != 0: keys.append("move_up" if d.y > 0 else "move_down")
		_hold(keys)
		for i in 40:
			await physics_frame
			var over := Rect2(feet.global_position - feet.shape.size / 2.0, feet.shape.size).intersection(box).size
			on = maxf(on, minf(over.x, over.y))
		_hold([])
	_expect(tried > 0 and on < 1.0, "%s %s %s：從 %d 個方向推，走不上去（最多壓到 %.1f 像素）" % [id, c.id, when, tried, on])


## 由起點走到摸得到的最近位置，按互動鍵，確認拿到了。
func _take(id: String, what: String, near: Callable, got: Callable) -> void:
	await _enter(id, "start")
	var p := _player()
	var from := p.global_position
	var prev: Dictionary = _search(from).seen
	var path := []
	for at in prev:      # 由近到遠
		var ok := true      # 走路停下來會差幾像素，四周也要摸得到
		for d in [Vector2(-6, -6), Vector2(6, -6), Vector2(-6, 6), Vector2(6, 6)]:
			p.global_position = at + d
			ok = ok and near.call()
		if ok: path = [at]; break
	p.global_position = from
	if path.is_empty():
		_expect(false, "%s 走不到 %s" % [id, what])
		return
	while path[0] != from: path.push_front(prev[path[0]])
	await _follow(path, func(): return _player().global_position.distance_to(path[-1]) < 5.0)
	_hold([])
	Input.action_press("ui_accept")
	for i in 4: await process_frame
	Input.action_release("ui_accept")
	for i in 4: await process_frame
	var done: bool = _here(id) and got.call()
	_expect(done, "%s 走過去拿到 %s" % [id, what])
	if done: _taken.append(what)
	for i in 600:
		if not ds.is_busy(): break
		ds.advance()
		await process_frame


## 兩邊互相對應：對面有出口回來，兩端的落點都緊鄰自己那一側的出口。
func _pair(id: String, z: Node) -> void:
	var n := String(z.name)
	var to: String = z.to_scene
	var at: String = z.spawn_id
	await _enter(to, at)
	var back: Array = _zones().filter(func(b): return b.to_scene == id and b.enabled)
	if back.size() != 1:
		_expect(false, "%s.%s：%s 有 %d 個出口回 %s" % [id, n, to, back.size(), id])
		return
	_expect(_nearest(_player().global_position) == back[0], "%s.%s：落點 %s.%s 就在回程出口旁" % [id, n, to, at])
	var home: String = back[0].spawn_id
	await _enter(id, home)
	_expect(String(_nearest(current_scene.spawns[home]).name) == n, "%s.%s：回程落點 %s 就在原出口旁" % [id, n, home])


## 有條件的出口：差一步時擋下、顯示提示、不會卡住；達到條件後開放（由後面的實走確認）。
func _locked(id: String, n: String, need: int) -> void:
	gs.flags["ch1_step"] = need - 1
	var msgs := []
	_zone(n).exit_denied.connect(func(m): msgs.append(m))
	await _walk("start", _zone(n))
	for i in 90: await physics_frame
	_hold([])
	for i in 10: await physics_frame
	var p := _player()
	var free: bool = not p.test_move(p.global_transform, Vector2.ZERO) and _search(p.global_position).seen.size() > 200
	_expect(_here(id) and not msgs.is_empty() and free, "%s.%s 進度 %d 擋下並提示「%s」，仍可走回去（在 %s %s）" % [id, n, need - 1, msgs[0] if msgs else "", current_scene.scene_id, p.global_position.round()])
	gs.flags["ch1_step"] = OPEN


func _door(id: String, d: Dictionary) -> void:
	await _enter(id, "home")
	var path: Array = _search(_player().global_position, d.key).path.get(d.key, [])
	_expect(not path.is_empty(), "%s：走得到門 %s" % [id, d.label])
	await _follow(path, func(): return current_scene._interior.is_open())
	_hold([])
	for i in 6: await process_frame
	var view: Node = current_scene.get_node("View3D")
	_expect(current_scene._interior.is_open() and view.room != null and current_scene._interior._door.key == d.key, "%s：走進 %s" % [id, d.label])
	current_scene._exit_building()
	for i in 60: await physics_frame
	var p := _player()
	_expect(view.room == null and not current_scene._interior.is_open() and p.global_position.distance_to(d.outside_pos) < 4.0, "%s：離開 %s 站在門外，沒有又被帶進去" % [id, d.label])
	_expect(_search(p.global_position).path.size() == _zones().size(), "%s：由 %s 門外走得到全部出口" % [id, d.label])


func _enter(id: String, spawn: String) -> void:
	_hold([])
	gs.flags["ch1_step"] = OPEN
	gs.flags["mira2"] = 1      # 鏡草委託進行中，鏡草才會出現
	gs.result = ""
	sr.go_to(id, spawn)
	await process_frame
	await process_frame
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	_quiet()
	for i in 4: await physics_frame


func _quiet() -> void:
	if current_scene.get("_tracker") != null: current_scene._tracker.set_physics_process(false)


func _here(id: String) -> bool:
	return current_scene != null and current_scene.get("scene_id") == id


func _player() -> CharacterBody2D:
	return current_scene.get_node("YSort/Player")


func _zones_all() -> Array:
	return current_scene.get_node("Zones").get_children()


func _zones() -> Array:
	return _zones_all().filter(func(z): return "to_scene" in z)


func _zone(n: String) -> Node:
	return current_scene.get_node("Zones/" + n)


func _rect(z: Node) -> Rect2:
	var s: CollisionShape2D = z.get_node("Shape")
	return Rect2(s.global_position - s.shape.size / 2.0, s.shape.size)


func _nearest(at: Vector2) -> Node:
	var best: Node = null
	var d := INF
	for z in _zones():
		var r := _rect(z)
		var gap: float = at.distance_to(at.clamp(r.position, r.end))
		if gap < d: d = gap; best = z
	return best


func _walk(from: String, z: Node) -> Array:
	var path: Array = _search(_player().global_position).path.get(String(z.name), [])
	if path.is_empty():
		_expect(false, "%s 由 %s 走不到 %s" % [current_scene.scene_id, from, z.name])
		return []
	return await _follow(path + [_into(path[-1], _rect(z))], func(): return false)


## 路徑最後再往出口外側直走一段。
func _into(p: Vector2, r: Rect2) -> Vector2:
	var d := r.get_center() - p
	return p + (Vector2(signf(d.x), 0) if r.size.x < r.size.y else Vector2(0, signf(d.y))) * 80.0


## 按方向鍵沿路徑走；換場景、until 成立或走完就停，回傳最後按著的鍵（不放開）。
func _follow(path: Array, until: Callable) -> Array:
	var here := current_scene
	var keys: Array = []
	var i := 0
	var last := Vector2.INF
	for frame in 1800:
		if current_scene != here or not is_instance_valid(here) or until.call(): break
		var at := _player().global_position
		while i < path.size() - 1 and at.distance_to(path[i]) < 5.0: i += 1
		var d: Vector2 = path[i] - at
		if i == path.size() - 1 and d.length() < 5.0: break
		var slack := .2 if at == last else 1.5      # 卡在牆角時對準到路徑正中
		last = at
		keys = []
		if absf(d.x) > slack: keys.append("move_right" if d.x > 0 else "move_left")
		if absf(d.y) > slack: keys.append("move_down" if d.y > 0 else "move_up")
		_hold(keys)
		await physics_frame
	for f in 30:
		if current_scene != null and current_scene != here and current_scene.is_node_ready(): break
		if until.call(): break
		await process_frame
	if current_scene != here: _quiet()
	return keys


func _hold(keys: Array) -> void:
	for k in ["move_up", "move_down", "move_left", "move_right"]:
		if k in keys: Input.action_press(k)
		else: Input.action_release(k)


## 用玩家的碰撞形狀搜尋可走範圍；出口與門只當終點、不穿過。回傳 {seen, path:{出口或門 -> 路徑}}。
func _search(from: Vector2, door := "") -> Dictionary:
	var p := _player()
	var ends := {}
	for z in _zones(): ends[String(z.name)] = _rect(z).grow_individual(11, 6, 11, 8)
	for d in current_scene.door_list: ends[d.key] = Rect2(d.entry_pos, Vector2.ZERO).grow(d.entry_radius)
	var prev := {from: from}
	var queue: Array = [from]
	var path := {}
	var i := 0
	while i < queue.size():
		var at: Vector2 = queue[i]
		i += 1
		var hit := ends.keys().filter(func(k): return ends[k].has_point(at))
		if not hit.is_empty() and at != from:
			if not path.has(hit[0]) and (door != "" or not current_scene.door_list.any(func(d): return d.key == hit[0])):
				var line := [at]
				while line[0] != from: line.push_front(prev[line[0]])
				path[hit[0]] = line
			continue
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var to: Vector2 = at + d * STEP
			if prev.has(to) or p.test_move(Transform2D(0.0, at), d * STEP): continue
			prev[to] = at
			queue.append(to)
	return {"seen": prev, "path": path}


func _expect(cond: bool, msg: String) -> void:
	print(("  [OK]   " if cond else "  [FAIL] ") + msg)
	if not cond: _fail += 1
