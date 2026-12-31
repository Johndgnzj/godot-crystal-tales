extends SceneTree
## 固定成長與技能樹：舊存檔換算、解鎖與重置規則，以及援護、反擊、加速、破綻、連刺、掩護在真的戰鬥場景裡的效果。
## 執行：godot --headless --fixed-fps 30 --path godot-project -s res://tests/check_skill_tree.gd
var fails := 0
var b: Node
var tree: GDScript
var db: Node


func _initialize() -> void: run()


func _ck(what: String, ok: bool) -> void:
	print(("  ok  " if ok else "FAIL  ") + what)
	if not ok: fails += 1


## 直接替 who 出一招，等演出完全結束。
func _use(who: int, id: String, target: Dictionary) -> void:
	b.actor = b.heroes[who]
	b.actor.mp = 99.0
	b.pend = {"t": "skill", "sk": db.get_skill(id)}
	b._apply_one([target])
	await _settle()


func _settle() -> void:
	for i in 900:
		await process_frame
		for u in b.heroes + b.foes: if u.atb > 60 and b.state == "run": u.atb = 0.0
		if b.state == "run": return


## 敵人出手一次，回傳兩位主角各少了多少血。
func _foe_hits() -> Array:
	var was: Array = b.heroes.map(func(h): return float(h.hp))
	b._foe_act(b.foes[0])
	await _settle()
	return [was[0] - b.heroes[0].hp, was[1] - b.heroes[1].hp]


func run() -> void:
	await process_frame
	db = root.get_node("ContentDB")
	tree = load("res://scripts/content/skill_tree.gd")
	var gf = load("res://scripts/game_flow.gd")
	var gs := root.get_node("GameState")
	var skill := func(id): return db.get_skill(id)

	# --- 資料 ---
	for id in ["ludo", "marin"]:
		var list: Array = tree.skills({"id": id})
		var spots := {}
		for s in list: spots[s.tree[id]] = 1
		_ck(id + " 三條路線六層十八招、位置不重複", list.size() == 18 and spots.size() == 18)
		var done := list.filter(func(s): return s.is_ready())
		_ck(id + " 前兩層六招做好、說明 17 字內", done.size() == 6 and done.all(func(s): return s.tree[id][1] < 2 and s.desc != "" and s.desc.length() <= 17))
		_ck(id + " 每招都有分類、說明與名稱", list.all(func(s): return not s.tags.is_empty() and s.desc != "" and s.display_name != ""))
	var m: Dictionary = gf.make_member("ludo")
	var ma: Dictionary = gf.make_member("marin")
	_ck("路德起始只會強力斬", m.sk == {"power_strike": 1})
	_ck("瑪琳起始只會疾風刺", ma.sk == {"swift_stab": 1})
	_ck("亞倫照舊會一閃", gf.make_member("alan").sk == {"flash": 1})

	# --- 解鎖 ---
	_ck("沒有點數不能學", not tree.learn(m, skill.call("cover_blade")))
	m.spts = 4
	_ck("第二階未開放", not tree.learn(m, skill.call("whirl")) and tree.missing(m, skill.call("whirl")) == 2)
	_ck("投兩點後開放第二階", tree.learn(m, skill.call("power_strike")) and tree.learn(m, skill.call("power_strike")) and tree.learn(m, skill.call("whirl")))
	_ck("點數有扣", m.spts == 1 and m.sk.power_strike == 3)
	m.spts = 9
	while tree.learn(m, skill.call("power_strike")): pass
	_ck("每招最高 5 級", m.sk.power_strike == 5)
	m.sk.whirl = 2
	m.spts = 9
	_ck("還沒做的第三層點數夠也不能學", tree.missing(m, skill.call("break_slash")) == 0 and not tree.learn(m, skill.call("break_slash")) and m.spts == 9)
	m.lv = 5
	tree.reset(m)
	_ck("重置退還全部點數", m.spts == 4 and m.sk == {"power_strike": 1})

	# --- 舊存檔（JSON 讀回的數字是小數）---
	var old: Dictionary = JSON.parse_string('{"id":"ludo","name":"路德","cls":"explorer","mainAttr":"str","guest":false,"lv":4,"exp":10,"pts":2,"spts":1,"attrs":{"str":10,"agi":13,"int":5,"luck":2},"sk":{"power_strike":3,"swift_stab":1,"heal_wind":1},"hp":50,"mp":9}')
	gs.party = [old]
	var sm := root.get_node("SaveManager")
	var slot: int = sm.save_to_slot(97, "Town", 0, 0)
	sm.load_game(slot)
	sm.delete_save(slot)
	var got: Dictionary = gs.party[0]
	_ck("舊存檔屬性依等級重算", int(got.attrs.str) == 19 and int(got.attrs.agi) == 6 and int(got.attrs.int) == 5 and int(got.attrs.luck) == 2)
	_ck("舊存檔技能點全退", got.spts == 3 and got.sk == {"power_strike": 1} and not got.has("pts"))
	got.spts = 1
	tree.upgrade_save(got)
	_ck("新存檔不會再被重算", got.spts == 1)

	# --- 成長曲線（F-12）---
	var def: Resource = db.get_party_member("ludo")
	_ck("路德 1～6 級力量 6、8、13、19、24、29", range(1, 7).map(func(lv): return int(def.attrs_at(lv).str)) == [6, 8, 13, 19, 24, 29])
	got = gf.make_member("ludo")
	got.attrs.str = 4.0
	tree.upgrade_save(got)
	_ck("調整前存的 1 級路德，讀檔後力量換成新值", int(got.attrs.str) == 6)

	# --- 小節 1 的敵人數量（F-11）---
	seed(1)
	gf.new_game()
	gs.flag_set("ch1_step", 1)
	gs.encounter = "forest"
	var most := []
	for lv in [1, 2]:
		gs.party[0].lv = lv
		var top := 0
		for i in 12:
			b = load("res://scenes/battle/battle.tscn").instantiate()
			root.add_child(b)
			top = maxi(top, b.foes.size())
			b.free()
		most.append(top)
	_ck("小節 1：1 級最多 2 隻、2 級起會遇到 3 隻", most == [2, 3])

	# --- 戰鬥 ---
	seed(5)
	gf.new_game()
	gs.party = [gf.make_member("ludo"), gf.make_member("marin")]
	gs.flag_set("ch1_step", 9)
	gs.encounter = "forest"
	b = load("res://scenes/battle/battle.tscn").instantiate()
	root.add_child(b)
	await _settle()
	var ludo: Dictionary = b.heroes[0]
	var marin: Dictionary = b.heroes[1]
	while b.foes.size() > 1:
		b.foes[-1].alive = false
		b.foes[-1].hp = 0
		b.foes.pop_back()
	var foe: Dictionary = b.foes[0]
	foe.id = "bear"
	foe.merge({"hp": 9999.0, "maxhp": 9999.0, "atk": 40, "foeSkills": [], "allAttack": false, "healer": false, "spd": 999}, true)
	for h in b.heroes: h.merge({"hp": 5000.0, "maxhp": 5000.0, "dodgeV": 0.0}, true)

	b.actor = ludo
	b.pend = {"t": "skill", "sk": skill.call("cover_blade")}
	_ck("援護不能選自己", b.ally_pool() == [marin])
	await _use(0, "cover_blade", marin)
	var lost := [0.0, 0.0]
	for i in 6:
		var x := await _foe_hits()
		lost = [lost[0] + x[0], lost[1] + x[1]]
	_ck("援護：六次攻擊全由路德承受且減傷（%s）" % str(lost), lost[1] == 0 and lost[0] > 0 and lost[0] < 6 * 72 * .75)
	b._open_cmd(ludo)
	_ck("援護到路德下次行動結束", not marin.has("cover") and not ludo.has("guard"))
	b.state = "run"

	await _use(1, "decoy", ludo)
	await _use(1, "decoy", marin)
	_ck("掩護：下一次攻擊必定閃開", await _foe_hits() == [0.0, 0.0])
	marin.erase("evade")
	ludo.erase("evade")

	await _use(0, "riposte", ludo)
	marin.alive = false
	var hp: float = foe.hp
	await _foe_hits()
	_ck("反擊：被打後還手一次", foe.hp < hp and not ludo.has("counter"))
	hp = foe.hp
	await _foe_hits()
	_ck("反擊只有一次", foe.hp == hp)
	marin.alive = true

	marin.atb = 10.0
	b.actor = ludo
	b.pend = {"t": "skill", "sk": skill.call("tailwind")}
	b._apply_one([marin])
	while not b._pending_hits.is_empty(): await process_frame
	_ck("順風：兩人行動條都 +55", is_equal_approx(marin.atb, 65.0) and is_equal_approx(ludo.atb, 55.0))
	await _settle()

	await _use(1, "weak_mark", foe)
	_ck("留下破綻", is_equal_approx(foe.mark, .35))
	hp = foe.hp
	await _use(1, "leaf_slash", foe)
	var strong: float = hp - foe.hp
	hp = foe.hp
	await _use(1, "leaf_slash", foe)
	_ck("葉影側斬對破綻更痛並用掉破綻（%d、%d）" % [strong, hp - foe.hp], strong > (hp - foe.hp) * 1.4 and not foe.has("mark"))
	var hits := [0]
	hp = foe.hp
	b.actor = marin
	b.pend = {"t": "skill", "sk": skill.call("double_stab")}
	b._apply_one([foe])
	var seen := hp
	for i in 200:
		await process_frame
		if foe.hp < seen:
			seen = foe.hp
			hits[0] += 1
	_ck("連刺：分兩下打中", hits[0] == 2)

	print("[skill_tree] fails=", fails)
	quit(1 if fails else 0)
