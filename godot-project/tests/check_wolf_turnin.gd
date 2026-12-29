extends SceneTree
## 委託②「討伐取證」繳交流程：背包的狼牙要能讓公會出現「繳交狼牙」，否則主線停在 ch1_step 9。
## 執行：godot --headless --path godot-project -s res://tests/check_wolf_turnin.gd

func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var gs := root.get_node("GameState")
	var ds := root.get_node("DialogueSystem")
	gs.flag_set("reg", 1)
	gs.flag_set("ch1_step", 9)
	var fails := 0
	gs.inv_add("wolf_fang", 1)
	if _has_turnin(ds):
		print("FAIL 狼牙只有 1 個就能繳交")
		fails += 1
	gs.inv_add("wolf_fang", 1)
	if not _has_turnin(ds):
		print("FAIL 狼牙湊滿 2 個，公會沒有出現「繳交狼牙」")
		fails += 1
	if ds.open_owner_cmd("tina", "wolf_turnin"):
		while ds.is_busy():
			ds.advance()
	if gs.inv_get("wolf_fang") != 0 or gs.flag_get("fq_wolf") != 1 or gs.flag_get("fq") != 1:
		print("FAIL 繳交後狀態不對：狼牙 %d、fq_wolf %d、fq %d" % [gs.inv_get("wolf_fang"), gs.flag_get("fq_wolf"), gs.flag_get("fq")])
		fails += 1
	if _has_turnin(ds):
		print("FAIL 繳交完還能再繳一次")
		fails += 1
	print("CHECK_WOLF_TURNIN %s" % ("OK" if fails == 0 else "FAIL"))
	quit(fails)


func _has_turnin(ds: Node) -> bool:
	return ds.get_interior_commands(["tina"]).any(func(c: Dictionary) -> bool: return c.cmd == "wolf_turnin")
