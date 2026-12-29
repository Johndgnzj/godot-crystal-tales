extends Control
## 世界畫面上的任務引導：左上追蹤列、上方通知、人物與門口的驚嘆號、往下一張地圖的箭頭。
## 由 hud.gd 掛上；任務狀態全問 QuestLog，自己不存進度。

const CHECK_SECONDS := 0.3
const BANNER_SECONDS := 3.2
const EDGE := Rect2(70, 96, 1140, 520)   ## 指引箭頭可停留的範圍（基準座標）
const LIFT := {"npc": 2.15, "door": 2.2, "spot": 1.3}   ## 標記離地高度（公尺；2D 地圖以 32 像素計）

## 換地圖時 HUD 會重建，任務快照與待播通知要跨場景留著。
static var _seen := {}            # 任務 id -> 目前目標文字；完成＝"done"
static var _seen_flags: Dictionary
static var _queue: Array[Dictionary] = []

var _world: WorldScene
var _tracker: Button
var _lines: VBoxContainer
var _banner: PanelContainer
var _marks: Array[TextureRect] = []
var _check := 0.0
var _banner_time := 0.0
var _time := 0.0
var _shown := ""                  # 追蹤列目前內容，沒變就不重建


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_world = owner_world()
	_tracker = Button.new()
	_tracker.focus_mode = FOCUS_NONE
	_tracker.position = Vector2(14, 12)
	_tracker.custom_minimum_size = Vector2(330, 0)
	var st := PixelUI.panel_style(Color(0.047, 0.055, 0.102, 0.72), 2, PixelUI.EDGE)
	for k in ["normal", "hover", "pressed"]:
		_tracker.add_theme_stylebox_override(k, st)
	_tracker.pressed.connect(func() -> void: get_tree().get_first_node_in_group("cq_menu").request_open("任務"))
	add_child(_tracker)
	_lines = VBoxContainer.new()
	_lines.mouse_filter = MOUSE_FILTER_IGNORE
	_lines.position = Vector2(12, 8)
	_lines.add_theme_constant_override("separation", 1)
	_tracker.add_child(_lines)
	_banner = PixelUI.panel(Color(0.047, 0.055, 0.102, 0.92))
	_banner.mouse_filter = MOUSE_FILTER_IGNORE
	_banner.visible = false
	add_child(_banner)


func owner_world() -> WorldScene:
	var n := get_parent()
	while n != null and not n is WorldScene:
		n = n.get_parent()
	return n


func _process(delta: float) -> void:
	_time += delta
	var idle := _world != null and not DialogueSystem.is_busy() and not _world.world_state.lock
	_tracker.visible = idle and _shown != ""
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_SECONDS
		if ContentDB.is_loaded:
			_sync()
			_refresh_tracker()
	_update_banner(delta, idle)
	_update_marks(idle)


# --- 通知 ---

func _sync() -> void:
	var quiet := not is_same(_seen_flags, GameState.flags)   # 讀檔或新遊戲：先對齊，不通知
	if quiet:
		_seen_flags = GameState.flags
		_seen.clear()
		_queue.clear()
	var opened: Array[String] = []   # 同時開放的委託併成一則
	for q in ContentDB.get_all_quests():
		var now := ""
		if QuestLog.is_done(q):
			now = "done"
		elif QuestLog.is_active(q):
			var steps := QuestLog.current_steps(q)
			now = steps[0].text if not steps.is_empty() else ""
		var before: String = _seen.get(q.id, "")
		_seen[q.id] = now
		if quiet or now == before or now == "":
			continue
		if now == "done":
			var r := QuestLog.reward_text(q)
			_queue.append({"mark": q.kind, "title": "任務完成　" + q.title, "text": "報酬　" + r if r != "" else "", "sfx": "learn.mp3"})
		elif before == "" and q.kind == "guild":
			opened.append(q.title)
		elif before == "":
			_queue.append({"mark": q.kind, "title": "新任務　" + q.title, "text": now, "sfx": "select.mp3"})
		else:
			_queue.append({"mark": q.kind, "title": "目標更新", "text": now, "sfx": "select.mp3"})
	if not opened.is_empty():
		_queue.append({"mark": "guild", "title": "新委託", "text": "、".join(opened), "sfx": "select.mp3"})


func _update_banner(delta: float, idle: bool) -> void:
	if _banner_time > 0.0:
		_banner_time -= delta if idle else 0.0
		_banner.visible = idle and _banner_time > 0.0
		_banner.modulate.a = clampf(minf(_banner_time, BANNER_SECONDS - _banner_time) * 5.0, 0.0, 1.0)
		return
	if not idle or _queue.is_empty():
		return
	var n: Dictionary = _queue.pop_front()
	for c in _banner.get_children():
		c.free()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(PixelUI.picture(_mark_tex(n.mark), 40))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 1)
	v.add_child(PixelUI.label(n.title, 20, PixelUI.GOLD))
	if n.text != "":
		v.add_child(PixelUI.label(n.text, 17))
	h.add_child(v)
	_banner.add_child(h)
	_banner.reset_size()
	_banner.position = Vector2(640.0 - _banner.size.x * 0.5, 104)
	_banner.move_to_front()
	_banner.modulate.a = 0.0
	_banner_time = BANNER_SECONDS
	AudioManager.sfx(n.sfx)


# --- 左上追蹤列 ---

func _refresh_tracker() -> void:
	var tracked := QuestLog.tracked()
	var list := QuestLog.active()
	var text := ""
	for q in list:
		text += "%s|%s|%s\n" % [q.id, QuestLog.brief(q), q == tracked]
	if text == _shown:
		return
	_shown = text
	for c in _lines.get_children():
		c.free()
	for q in list:
		var h := HBoxContainer.new()
		h.mouse_filter = MOUSE_FILTER_IGNORE
		h.add_theme_constant_override("separation", 6)
		h.add_child(PixelUI.picture(_mark_tex(q.kind), 24))
		if q.kind == "main":
			var v := VBoxContainer.new()
			v.mouse_filter = MOUSE_FILTER_IGNORE
			v.add_theme_constant_override("separation", 0)
			v.add_child(PixelUI.label(q.title, 15, PixelUI.GOLD, 3))
			v.add_child(PixelUI.label(QuestLog.brief(q), 18))
			h.add_child(v)
		else:
			h.add_child(PixelUI.label(QuestLog.brief(q), 16, PixelUI.WHITE if q == tracked else PixelUI.SUBTLE, 3))
		_lines.add_child(h)
	_lines.reset_size()
	_tracker.custom_minimum_size = _lines.get_combined_minimum_size() + Vector2(24, 16)
	_tracker.reset_size()


func _mark_tex(kind: String) -> Texture2D:
	return load(PixelUI.ICON_DIR + ("mark_main.png" if kind == "main" else "mark_side.png"))


# --- 頭上標記與方向箭頭 ---

func _update_marks(show_marks: bool) -> void:
	for m in _marks:
		m.visible = false
	if not show_marks:
		return
	var used := 0
	var tracked := QuestLog.tracked()
	for q in QuestLog.active():
		var best := {}
		for t in QuestLog.targets(q):
			var here: bool = t.scene == _world.scene_id
			if here and t.node == "":
				continue
			var spot := _find_node(t.node) if here else _find_exit(QuestLog.next_scene(_world.scene_id, t.scene))
			if spot.is_empty():
				continue
			if here:
				_place(used, _mark_tex(q.kind), spot, false)
				used += 1
			if q == tracked:
				var d: float = spot.pos.distance_to(_world._player.global_position)
				if best.is_empty() or d < best.d:
					best = {"d": d, "spot": spot, "here": here}
		if q == tracked and not best.is_empty():
			var on_screen := EDGE.has_point(_to_screen(best.spot))
			if not best.here or not on_screen:
				_place(used, load(PixelUI.ICON_DIR + "mark_arrow.png"), best.spot, not on_screen)
				used += 1


## 節點名 → 2D 地圖座標與標記高度。NPC 站在戶外的用本人位置，室內的用他家門口。
func _find_node(node: String) -> Dictionary:
	if node.begins_with("@"):
		var id := node.substr(1)
		for n in _world._npc_nodes:
			if n.id == id:
				return {"pos": n.node.global_position, "lift": LIFT.npc}
		for d in _world.door_list:
			if d.owners.has(id):
				return {"pos": d.entry_pos, "lift": LIFT.door}
		return {}
	var z := _world.get_node_or_null("Zones/" + node) as Node2D
	return {"pos": z.global_position, "lift": LIFT.spot} if z != null else {}


func _find_exit(to: String) -> Dictionary:
	for z in _world.get_node("Zones").get_children():
		if z is ExitZone and z.to_scene == to:
			return {"pos": z.global_position, "lift": LIFT.spot}
	return {}


func _to_screen(spot: Dictionary) -> Vector2:
	var view := _world.get_node_or_null("View3D")
	if view == null:
		return _world.get_viewport().get_canvas_transform() * (spot.pos - Vector2(0, spot.lift * 32.0))
	var p: Vector3 = view._ground(spot.pos) + Vector3.UP * spot.lift
	return Vector2(-1, -1) if view.cam.is_position_behind(p) else view.cam.unproject_position(p)


func _place(i: int, tex: Texture2D, spot: Dictionary, at_edge: bool) -> void:
	if i >= _marks.size():
		var r := PixelUI.picture(null, 44)
		r.size = Vector2(44, 44)
		r.pivot_offset = Vector2(22, 22)
		add_child(r)
		_marks.append(r)
	var m := _marks[i]
	m.visible = true
	m.texture = tex
	m.rotation = 0.0
	var at := _to_screen(spot)
	if at_edge:   # 目標在畫面外：沿玩家→目標的方向停在畫面邊緣，箭頭轉向目標
		var from := _to_screen({"pos": _world._player.global_position, "lift": 1.0})
		var dir: Vector2 = (spot.pos - _world._player.global_position).normalized()
		var reach := INF
		if absf(dir.x) > 0.001:
			reach = minf(reach, ((EDGE.end.x if dir.x > 0.0 else EDGE.position.x) - from.x) / dir.x)
		if absf(dir.y) > 0.001:
			reach = minf(reach, ((EDGE.end.y if dir.y > 0.0 else EDGE.position.y) - from.y) / dir.y)
		at = from + dir * maxf(reach, 0.0)
		m.rotation = dir.angle() - PI / 2.0
	m.position = at - Vector2(22, 22) + Vector2(0, sin(_time * 4.0) * 4.0)
