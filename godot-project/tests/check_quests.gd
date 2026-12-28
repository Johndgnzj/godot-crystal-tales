extends SceneTree
## 第一章任務：資料引用、地圖連通、狀態推導、獎勵發放。
## 執行：godot --headless --path godot-project -s res://tests/check_quests.gd

var _fail := 0
var _gs: Node
var _ds: Node
var _db: Node
var _log: GDScript


func _initialize() -> void:
	_run()


func _ck(ok: bool, msg: String) -> void:
	print("  [%s] %s" % ["OK" if ok else "FAIL", msg])
	if not ok:
		_fail += 1


func _run() -> void:
	await process_frame
	_gs = root.get_node("GameState")
	_ds = root.get_node("DialogueSystem")
	_db = root.get_node("ContentDB")
	_log = load("res://scripts/quest/quest_log.gd")
	load("res://scripts/game_flow.gd").new_game()
	_check_places()
	_check_flow()
	print("=== QUESTS %s ===" % ("OK" if _fail == 0 else "FAIL（%d）" % _fail))
	quit(_fail)


## 任務指到的場景、人物、節點都存在；LINKS 和場景出口一致；獎勵與寶箱內容查得到。
func _check_places() -> void:
	var router: GDScript = root.get_node("SceneRouter").get_script()
	var worlds := {}
	for id: String in _log.LINKS:
		worlds[id] = load(router.SCENE_PATHS[id]).instantiate()
	var bad: Array[String] = []
	for id: String in worlds:
		var exits: Array = []
		for z in worlds[id].get_node("Zones").get_children():
			if z.get("to_scene") != null and _log.LINKS.has(z.to_scene):
				exits.append(z.to_scene)
		exits.sort()
		var want: Array = _log.LINKS[id].duplicate()
		want.sort()
		if exits != want:
			bad.append("%s 出口 %s，LINKS 寫 %s" % [id, exits, want])
	_ck(bad.is_empty(), "場景連通與 LINKS 一致 %s" % "；".join(bad))
	bad.clear()
	for q in _db.get_all_quests():
		for s in q.steps:
			for t: String in s.targets:
				var scene: String = t.get_slice("!", 0).get_slice("/", 0)
				var node: String = t.get_slice("!", 0).get_slice("/", 1) if t.contains("/") else ""
				var w: Node = worlds.get(scene)
				var ok := w != null
				if ok and node.begins_with("@"):
					var who := node.substr(1)
					ok = w.npc_list.any(func(n: Dictionary) -> bool: return n.id == who) \
						or w.door_list.any(func(d: Dictionary) -> bool: return d.owners.has(who))
				elif ok and node != "":
					ok = w.has_node("Zones/" + node)
				if not ok:
					bad.append("%s→%s" % [q.id, t])
		for id: String in q.reward_items:
			if _db.get_item(id) == null: bad.append("%s 獎勵 %s" % [q.id, id])
		for id in q.reward_equipment:
			if _db.get_equipment(id) == null: bad.append("%s 獎勵 %s" % [q.id, id])
	_ck(bad.is_empty(), "任務地點、人物、獎勵都存在 %s" % "；".join(bad))
	bad.clear()
	for id: String in worlds:
		for c in worlds[id].chest_list:
			if _db.get_chest(c.id) == null: bad.append(c.id)
		worlds[id].free()
	for c in _db.get_all_chests():
		for l: Dictionary in c.loot:
			if l.type == "item" and _db.get_item(l.id) == null or l.type == "eq" and _db.get_equipment(l.id) == null:
				bad.append("%s %s" % [c.id, l])
	for def in _db.get_all_items():
		if def.icon == "" or not ResourceLoader.exists(def.icon): bad.append("%s 沒有圖示" % def.id)
	_ck(bad.is_empty(), "寶箱與道具圖示都對得上 %s" % "；".join(bad))
	_ck(_log.next_scene("Town", "EFI") == "EFA" and _log.next_scene("EFB", "EFI") == "EFE" and _log.next_scene("NMB", "Town") == "NMA", "指引會走最短路")


## 從開場走到章末，每一步的任務狀態與發放。
func _check_flow() -> void:
	_ck(_active() == ["main_1"], "開場只有「勇者的日常？」 %s" % [_active()])
	_gs.flag_set("ch1_step", 4)
	_ck(_active() == ["main_2"], "被熊打敗後換成「不甘心的少年」 %s" % [_active()])
	_gs.flag_set("ch1_step", 9)
	_ck(_active() == ["main_4"], "瑪琳入隊後，等著登錄 %s" % [_active()])
	_talk("tina", "quest")
	_ck(_gs.inv_get("guild_card") == 1 and _gs.eq_inv.has("adventurer_boots"), "登錄拿到登錄證與冒險者靴")
	_ck(_active() == ["main_5", "g_herb", "g_wolf", "g_rumor"], "登錄後三件委託同時開放 %s" % [_active()])
	_ck(_log.tracked().id == "g_herb", "主線沒有地點時，指引改跟委託")

	_talk("mira")
	_gs.flag_set("herb", 3)
	_gs.inv_add("mirror_herb", 3)
	var gold: int = _gs.gold
	var potion: int = _gs.inv_get("potion")
	_talk("mira")
	_ck(_gs.gold == gold + 60 and _gs.inv_get("potion") == potion + 3 and _gs.inv_get("mana_herb") >= 2 and _gs.inv_get("mirror_herb") == 0, "採藥：報酬發放、鏡草交出")
	_gs.inv_add("wolf_fang", 2)
	_talk("tina", "wolf_turnin")
	_ck(_gs.gold == gold + 180 and _gs.eq_inv.has("hunter_bracer"), "討伐取證：報酬發放")
	_talk("dora", "rumor_dora")
	_talk("don", "rumor_don")
	_ck(not _log.is_done(_db.get_quest("g_rumor")), "打聽消息：兩位還不夠")
	_talk("barton")
	_ck(_gs.gold == gold + 230 and _gs.inv_get("hi_potion") == 1 and _gs.flag_get("fq") == 3, "打聽消息：報酬發放，三件委託湊滿")
	_ck(_log.brief(_db.get_quest("main_5")) == "到水井旁找老葛雷", "主線改指老葛雷")
	_talk("gray")
	_ck(_active() == ["main_6"], "老葛雷託付後換成「一壺蜂蜜酒」 %s" % [_active()])
	_gs.flag_set("got_honey", 1)
	_gs.inv_add("fire_honey", 1)
	_talk("gid")
	_talk("warden")
	_ck(_active() == ["main_7"], "守衛放行後換成「被汙染的真相」 %s" % [_active()])

	_gs.flag_set("relic", 1)
	_gs.inv_add("miner_helmet", 1)
	_ck(_active() == ["main_7", "s_relic"], "撿到頭盔出現「故人之託」")
	gold = _gs.gold
	_talk("gray")
	_ck(_gs.gold == gold + 100 and _gs.eq_inv.has("guardian_pendant") and _gs.inv_get("miner_helmet") == 0, "歸還頭盔：報酬發放")
	_gs.flag_set("ch1_step", 13)
	_gs.flag_set("c_s6_report", 1)
	_ck(_active().is_empty() and _log.finished().size() == _db.get_all_quests().size(), "章末全部完成 %s" % [_active()])


func _active() -> Array:
	return _log.active().map(func(q: Resource) -> String: return q.id)


func _talk(who: String, cmd: String = "") -> void:
	if cmd == "":
		_ds.open_npc_dialogue(who)
	else:
		_ds.open_owner_cmd(who, cmd)
	while _ds.is_busy():
		_ds.advance()
