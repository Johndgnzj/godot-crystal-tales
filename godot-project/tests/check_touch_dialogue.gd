extends SceneTree
## 用真的觸控事件走一遍芳蕾鎮的對話：屋外與六間室內，點畫面任一處都恰好推進一句，也點得到指令與離開。
##   godot --headless --fixed-fps 60 --path godot-project -s res://tests/check_touch_dialogue.gd

const SPOTS := [Vector2(640, 250), Vector2(640, 620), Vector2(200, 600), Vector2(1100, 400), Vector2(1148, 570)]

var _fail := 0
var _lines := 0
var ds: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	ds = root.get_node("DialogueSystem")
	ds.dialogue_line_changed.connect(func(_a, _b): _lines += 1)
	load("res://scripts/game_flow.gd").new_game()
	root.get_node("TouchControls").set_enabled(true)
	var flags: Dictionary = root.get_node("GameState").flags
	for f in DirAccess.get_files_at("res://resources/content/dialogue/cuts"):
		var cut: Resource = load("res://resources/content/dialogue/cuts/" + f.trim_suffix(".remap"))
		if cut.once != "": flags[cut.once] = 1
	flags["ch1_step"] = 9
	root.get_node("SceneRouter").go_to("Town", "home")
	await _wait(30)
	ds.open_npc_dialogue("gray")
	await _tap_through("屋外對話")
	for d in current_scene.door_list:
		current_scene._enter_building(d)
		await _wait(6)
		var ui: Node = current_scene._interior
		_lines = 0
		await _tap(ui._rows[0].get_global_rect().get_center())
		_expect(ds.is_busy(), "%s：點「交談」開始對話" % d.label)
		await _tap_through(d.label)
		await _tap(ui._rows[-1].get_global_rect().get_center())
		await _wait(30)
		_expect(not ui.is_open(), "%s：點「離開」回到鎮上，沒有又進屋" % d.label)
	root.get_node("SaveManager").delete_save()
	print("=== TOUCH_DIALOGUE %s ===" % ("OK" if _fail == 0 else "FAIL（%d）" % _fail))
	quit(0 if _fail == 0 else 1)


func _tap_through(what: String) -> void:
	await _wait(4)
	var ok := true
	var n := 0
	while ds.is_busy() and n < 30:
		var before := _lines
		await _tap(SPOTS[n % SPOTS.size()])
		n += 1
		if ds.is_busy() and _lines != before + 1: ok = false
	_expect(ok and not ds.is_busy(), "%s：每點一下推進一句，共 %d 下" % [what, n])
	_expect(n == _lines, "%s：沒有跳過任何一句（%d 句）" % [what, _lines])
	_lines = 0
	while ds.is_busy(): ds.advance()
	await _wait(6)


func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = at
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await _wait(2)


func _wait(frames: int) -> void:
	for i in frames: await process_frame


func _expect(cond: bool, msg: String) -> void:
	print(("  [OK]   " if cond else "  [FAIL] ") + msg)
	if not cond: _fail += 1
