extends Node2D
## MOD-E　戰鬥系統主狀態機（specs/BATTLE_FORMULAS.md F-3~F-8、TASKS/05_戰鬥ATB.md）。
##
## 對應 build_cq2.py BATTLE_JS 全段的 ATB 主狀態機（L2708 起）＋ `initB()`（L2842）／`openCmd()`
## （L2829）／`applyOne()`（L2961）／`applyAll()`（L3002）／`foeAct()`（L3019）／`checkEnd()`
## （L3084）／`back()`（L2819）。狀態值對應 `b.state`：
##
##   run　　　　── ATB 蓄力中，等待任一單位蓄滿（見 atb.gd）
##   anim　　　── 演出/訊息停留（含 initB() 開場、每次行動後的短暫停頓）
##   menu　　　── 英雄指令選單（攻/技/道/防禦/逃）
##   skill　　　── 選技能
##   item　　　── 選道具
##   target　　── 選攻擊目標（敵方）
##   target_ally ── 選治療/道具對象（我方）
##   win / lose ── 結算畫面，等待玩家確認後呼叫 SceneRouter.battle_result()
##
## **`target_ally` 說明**：TASKS/05_戰鬥ATB.md 列出的狀態清單只寫了
## run/anim/menu/target/skill/item/win/lose 八種，沒有列這一種。回 build_cq2.py 核對後發現治療技能
## 與道具都需要選我方目標（L2762「else if(sk.target==="ally")b.state="target_ally"」、
## L2780「b.state="target_ally"」），原始碼確實有這個獨立狀態，這裡照原始碼補上，不是自創需求——
## 沒有它，治療技能/補血道具就選不了對象。
##
## 我方戰鬥數值一律用 MOD-F 的 `Derive.derive()` 算（不自己重算，見 `_init_battle()`）。
## 傷害/治療/機率算式全部委派給 `damage_calc.gd`（F-3~F-6、F-8）／`atb.gd`（F-7）／
## `auto_battle.gd`（自動戰鬥）。
##
## ## 資料形狀
##
## `heroes`：`GameState.party` 前 4 名成員的深複製 + `Derive.derive()` 處理結果 + 戰鬥暫態欄位
## （`side`/`slot`/`alive`/`atb`/`defending`）。**深複製**是刻意設計——battle 內的傷害/升級變動不會
## 直接寫回 `GameState.party`，要等 `_sync_party_to_game_state()`（對應原始碼 `saveParty()`，只在
## 逃跑成功／獲勝時呼叫）或 `_settle_lose()`（戰敗：捨棄本場戰鬥所有變動，只把血量/魔力重置滿，其餘
## 完全比照戰前狀態，對應原始碼 `checkEnd()` 的 `ha===0` 分支重新從 `g_party` 讀一份全新的）才會真的
## 影響 `GameState.party`。
##
## `foes`：由 `ContentDB.get_enemy(id)` 建構出的 Dictionary，欄位刻意跟 heroes **不**共用「hero 專屬」
## 欄位（沒有 `attrs`/`patk`/`pdef`/... 這些 key）——`damage_calc.gd`/`atb.gd` 到處用
## `dict.has("attrs")` 判斷角色 vs 敵人，跟 build_cq2.py 的 `att.attrs ? X : Y` 寫法對應，這裡的欄位
## 形狀差異是刻意的，不要為了「統一」而幫 foes 補上空的 `attrs:{}`。
##
## ## 畫面
##
## 本檔案只管規則與時序。3D 舞台、單位動作、鏡頭與特效在 `battle_stage.gd`／`battle_unit.gd`，
## 指令、狀態、血條、飄字與結算畫面在 `battle_hud.gd`。每次行動都走 `_perform()`：先交給舞台演出，
## 舞台回報「打中的秒數」，到那一刻才扣血、出數字與播受擊動作（`_apply_pending_hits()`）。


# =========================================================================
# 戰鬥狀態
# =========================================================================

var state: String = "run"
var heroes: Array = []
var foes: Array = []

var actor: Variant = null   ## Dictionary or null，目前行動中的英雄（對應 b.actor）
var pend: Variant = null    ## Dictionary or null，{t:"atk"/"skill"/"item", sk?, item?}（對應 b.pend）

var sel: int = 0     ## 指令選單游標（0~3：攻/技/道/逃——防禦已依 John 要求移除）
var s_sel: int = 0   ## 技能選單游標
var i_sel: int = 0   ## 道具選單游標
var t_sel: int = 0   ## 選標游標

var anim_t: float = 0.0
var msg: String = ""

var enc: String = ""
var scripted: bool = false
var survive_acts: int = 3
var acted: int = 0
var story_end: bool = false
var scripted_def: EncounterDef = null   ## 劇情戰的固定攻擊（scripted_hits）

var win_msg: String = ""
var end_state: String = ""

var win_exp := 0
var win_note := ""           ## 劇情戰的結語

const SFX_LEAD := 0.2        ## 攻擊音效從起音到最響約 0.2 秒，提前這麼久播，聲音才會落在打中的瞬間
const HIT_LEAD := 0.03       ## hit_*.mp3 與 att_monster_punch.mp3 一開始就最響，幾乎不用提前
## 我方技能的打擊畫面；沒列到的依屬性給魔法或重擊
const SKILL_FX := {"power_strike": "heavy", "whirl": "slash_all", "flash": "heavy", "swift_stab": "gale", "double_stab": "stab", "weak_mark": "stab", "leaf_slash": "gale"}
## 沒有專屬動作的技能借用的動作；沒列到的物理技能用 skill、其餘用 cast
const SKILL_ANIM := {"cover_blade": "guard", "riposte": "guard", "weak_mark": "attack"}
## 敵人普攻的打擊畫面；沒列到的用 blunt
const FOE_FX := {"wolf": "claw", "bear": "claw", "bear_dire": "claw", "bird": "claw", "worm": "claw", "goblin": "slash", "goblin_chief": "heavy", "skeleton": "slash", "orc": "heavy", "wogol": "stab", "necro": "dark", "shadow_demon": "claw"}
const FOE_RANGED := ["necro"]                ## 站在原地施法攻擊的敵人
const ATTR_WTYPE := {"str": "sword", "agi": "dagger", "int": "staff"}   # weapon_type 留空時依 attr_type 推定
## 打擊種類 → 命中音效；沒列到的（魔法、暗影）由呼叫端給
const HIT_SFX := {"slash": "hit_slash.mp3", "slash_all": "hit_slash.mp3", "claw": "hit_slash.mp3", "stab": "hit_stab.mp3", "gale": "hit_stab.mp3", "blunt": "hit_blunt.mp3", "heavy": "hit_heavy_blunt.mp3"}
const HEAVY_SWORD := "hit_heavy_sword.mp3"   ## 用刀劍打出的重擊

var stage: BattleStage
var hud: BattleHud
var _performer: BattleUnit = null    ## 正在行動的單位（打中瞬間停格用）
var _pending_hits: Array = []        ## [{t, dmg, crit, fx} / {t, miss} / {t, heal, kind}]
var _hit_sound := ""
var _hit_in := 0.0                   ## 再幾秒打中
var _act_time := 0.0                 ## 這次演出的總長
var _sounds: Array = []
var _next_hits: Array = []           ## 連續技還沒打出的後幾下
var _counter: Variant = null         ## 等敵人收招後要還手的 {by, to}
const MULTI_GAP := 0.22              ## 連續技每下的間隔

# 點選測試與除錯工具會用到的節點
var _cmd_labels: Array:
	get: return hud.cmds
var _skill_labels: Array:
	get: return hud.skill_rows
var _item_labels: Array:
	get: return hud.item_rows
var _foe_nodes: Array:
	get: return hud.foe_nodes


func _ready() -> void:
	AudioManager.play_bgm("bgm_battle.mp3", true)   # 對應 build_cq2.py L2870（戰鬥循環）；transient＝不覆蓋場景循環曲記憶
	AudioManager.play_bgm_overlay("bgm_battle_opening.mp3")   # 開場層：非 loop，疊在戰鬥循環上一次性播放
	_init_battle()


func _process(delta: float) -> void:
	if not _pending_hits.is_empty():
		_hit_in -= delta
		if _hit_in <= (HIT_LEAD if _sounds.any(func(f): return f.begins_with("hit_") or f == "att_monster_punch.mp3") else SFX_LEAD):
			for f in _sounds: AudioManager.sfx(f)
			_sounds = []
		if _hit_in <= 0.0:
			_apply_pending_hits()
			if not _next_hits.is_empty():
				_pending_hits = [_next_hits.pop_front()]
				_hit_in = MULTI_GAP
				_sounds = [_hit_sound]
	_handle_auto_toggle()
	match state:
		"run":
			_process_run(delta)
		"anim":
			_process_anim(delta)
		"menu":
			_process_menu()
		"skill":
			_process_skill()
		"item":
			_process_item()
		"target":
			_process_target()
		"target_ally":
			_process_target_ally()
		"win", "lose":
			_process_end()
	hud.refresh(delta)


# =========================================================================
# 初始化（對應 initB()，build_cq2.py L2842-2882）
# =========================================================================

func _init_battle() -> void:
	enc = GameState.encounter
	if enc == "":
		enc = "forest"

	var encounter_def: EncounterDef = ContentDB.get_encounter(enc)
	if encounter_def == null or encounter_def.formations.is_empty():
		encounter_def = ContentDB.get_encounter("forest")
	var group: Array = []
	if encounter_def != null and not encounter_def.formations.is_empty():
		group = encounter_def.roll()   # 加權抽組＋數量展開＋上限截斷，see EncounterDef / F-11
	# 小節1（ch1_step<=2，路德單人）1 級時：隨機遭遇最多 2 隻，避免走到熊之前就被群毆掛掉（John 2026-07-27）；
	# 升到 2 級後照遭遇表出，免得突然變得太輕鬆（see specs/BATTLE_FORMULAS.md F-11）。
	# 頭目戰不裁，否則頭目可能不在場。
	var has_boss := group.any(func(id): return ContentDB.get_enemy(String(id)).big)
	if int(GameState.flag_get("ch1_step")) <= 2 and GameState.party.all(func(m): return int(m.get("lv", 1)) < 2) and group.size() > 2 and not has_boss:
		group.resize(2)

	scripted = encounter_def != null and encounter_def.scripted_survive > 0
	scripted_def = encounter_def
	survive_acts = encounter_def.scripted_survive if scripted else 3
	acted = 0

	heroes.clear()
	for i in range(mini(GameState.party.size(), 4)):
		var src = GameState.party[i]
		if typeof(src) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = (src as Dictionary).duplicate(true)
		Derive.derive(m)
		m["side"] = "hero"
		m["slot"] = i
		m["alive"] = float(m.get("hp", 0)) > 0.0
		m["atb"] = randf() * Atb.HERO_INITIAL_ATB_MAX   # see specs/BATTLE_FORMULAS.md F-7
		m["defending"] = false
		heroes.append(m)

	foes.clear()
	for i in range(mini(group.size(), EncounterDef.MAX_FOES)):
		var eid := String(group[i])
		var ed: EnemyDef = ContentDB.get_enemy(eid)
		if ed == null:
			continue
		foes.append({
			"id": ed.id,
			"name": ed.display_name,
			"sprite": ed.sprite,
			"hp": ed.hp,
			"maxhp": ed.hp,
			"atk": ed.atk,
			"def": ed.def_stat,
			"spd": ed.spd,
			"luck": ed.luck,   # v4.0：敵方會心/抗爆/閃避加成（see specs/BATTLE_FORMULAS.md F-1）
			"exp": ed.exp,
			"gold": ed.gold,
			"big": ed.big,
			"battle_scale": ed.battle_scale,
			"healer": ed.healer,
			"allAttack": ed.all_attack,
			"foeSkills": ed.foe_skills,
			"drops": ed.drops,
			"side": "foe",
			"slot": i,
			"alive": true,
			"atb": randf() * Atb.FOE_INITIAL_ATB_MAX,   # see specs/BATTLE_FORMULAS.md F-7
		})

	state = "anim"
	anim_t = 1.0
	story_end = false
	win_msg = ""
	msg = "強敵當前，實力懸殊……" if scripted else "遭遇敵人！行動條蓄滿即可下令"
	if encounter_def != null and encounter_def.open_msg != "":
		msg = encounter_def.open_msg
		anim_t = 2.6
	sel = 0
	s_sel = 0
	i_sel = 0
	t_sel = 0

	_build_view()
	if encounter_def != null and encounter_def.open_msg != "":
		hud.caption(msg, 2.0)


# =========================================================================
# 自動戰鬥開關（對應 build_cq2.py L2702-2706）
# =========================================================================

func _handle_auto_toggle() -> void:
	if state == "win" or state == "lose":
		return
	if InputBridge.is_action_hit("battle_auto"):
		var enabled := AutoBattle.toggle()
		AudioManager.sfx("select.mp3")   # 對應 build_cq2.py L2885
		_banner("自動戰鬥：" + ("開啟──我方自動普攻" if enabled else "關閉"))
		if enabled and state == "menu" and actor != null:
			_auto_attack(actor)


# =========================================================================
# run（ATB 蓄力，F-7）
# =========================================================================

func _process_run(delta: float) -> void:
	Atb.tick(heroes + foes, delta)
	var ready_hero = Atb.find_ready_hero(heroes)
	if ready_hero != null:
		_open_cmd(ready_hero)
	else:
		var ready_foe = Atb.find_ready_foe(foes)
		if ready_foe != null:
			_foe_act(ready_foe)


func _open_cmd(h: Dictionary) -> void:
	h["defending"] = false
	# 援護只撐到自己下次行動（see specs/BATTLE_FORMULAS.md F-12）
	h.erase("guard")
	for u in heroes:
		if u.get("cover", -1) == h["slot"]: u.erase("cover")
	if AutoBattle.is_enabled() and _auto_attack(h):
		return
	state = "menu"
	actor = h
	sel = 0
	_banner(String(h.get("name", "")) + " 的回合──選擇指令")


func _auto_attack(h: Dictionary) -> bool:
	var target = AutoBattle.pick_target(foes)
	if target == null:
		return false
	actor = h
	h["defending"] = false
	pend = {"t": "atk"}
	state = "target"
	t_sel = 0
	_apply_one([target])
	return true


# =========================================================================
# anim（演出/訊息停留，對應 b.state==="anim" 分支 L2722-2727）
# =========================================================================

func _process_anim(delta: float) -> void:
	anim_t -= delta
	if anim_t <= 0.0:
		if story_end:
			_sync_party_to_game_state()
			SceneRouter.battle_result("story")
			return
		if _counter != null and _do_counter():
			return
		if not _check_end():
			state = "run"


# =========================================================================
# menu（英雄指令選單，對應 L2728-2746）
# =========================================================================

func _process_menu() -> void:
	# 2×2 指令格：攻擊(0) 技能(1) / 道具(2) 逃跑(3)（防禦已移除）。
	if InputBridge.is_action_hit("ui_left"):
		sel = (sel + 3) % 4
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_right"):
		sel = (sel + 1) % 4
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_up") or InputBridge.is_action_hit("ui_down"):
		sel = (sel + 2) % 4   # 上下＝切換另一排（0↔2、1↔3）
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_accept"):
		AudioManager.sfx("select.mp3")   # 對應 build_cq2.py L2918-2924：選指令一律 select.wav
		_pick_menu(sel)


func _pick_menu(pick: int) -> void:
	if pick == 0:
		pend = {"t": "atk"}
		state = "target"
		t_sel = 0
	elif pick == 1:
		state = "skill"
		s_sel = 0
	elif pick == 2:
		state = "item"
		i_sel = 0
	elif pick == 3:
		# 逃跑（原 index 4，防禦移除後遞補為 3）。逃跑成功條件：不是 scripted 戰鬥，也不是 ch1_boss／eforest3_boss，
		# 也不是有 win_cut 的主線頭目戰（逃掉等於跳過主線）
		# （見 specs/BATTLE_FORMULAS.md 抄錄自 build_cq2.py L2744：這兩個條件 && 短路，任一為真直接判失敗）。
		var enc_def: EncounterDef = ContentDB.get_encounter(enc)
		var can_flee: bool = (not scripted) and enc not in ["ch1_boss", "eforest3_boss"] and (enc_def == null or enc_def.win_cut == "")
		if can_flee and randf() < 0.7:
			_sync_party_to_game_state()
			SceneRouter.battle_result("flee")
			return
		_banner(String(actor.get("name", "")) + " 想逃跑，但是失敗了！")
		_end_action(0.6)


# =========================================================================
# skill（選技能，對應 L2747-2765）
# =========================================================================

func _process_skill() -> void:
	var sl := _skills_for(actor)
	if InputBridge.is_action_hit("ui_up") and s_sel > 0:
		s_sel -= 1
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_down") and s_sel < sl.size() - 1:
		s_sel += 1
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_cancel"):
		state = "menu"
		AudioManager.sfx("return.mp3")
		return
	if InputBridge.is_action_hit("ui_accept") and s_sel < sl.size():
		_confirm_skill()


## 確定選用 s_sel 這個技能：鍵盤 ui_accept 與點擊技能列都走這裡（對應 build_cq2.py L2747-2765）。
func _confirm_skill() -> void:
	var sl := _skills_for(actor)
	if s_sel >= sl.size():
		return
	var sk: SkillDef = sl[s_sel]
	if float(actor.get("mp", 0)) < float(sk.mp):
		_banner("MP 不足！")
		AudioManager.sfx("return.mp3")
		return
	AudioManager.sfx("select.mp3")
	pend = {"t": "skill", "sk": sk}
	t_sel = 0
	if sk.target == "enemy":
		state = "target"
	elif sk.target == "ally":
		if ally_pool().is_empty():
			_banner("沒有可以選的隊友！")
			return
		state = "target_ally"
	elif sk.target == "self":
		_apply_one([actor])
	else:
		_apply_all(sk)


func _skills_for(m: Dictionary) -> Array:
	# 對應 skillsFor()，L2663-2668：依 C.skills 原始順序，篩出 m.sk 裡有記錄的技能。
	var out: Array = []
	var sk_table: Dictionary = m.get("sk", {})
	for skill in ContentDB.get_all_skills():
		var sd: SkillDef = skill
		if sk_table.get(sd.id, 0):
			out.append(sd)
	return out


# =========================================================================
# item（選道具，對應 L2766-2781）
# =========================================================================

func _process_item() -> void:
	var items := _battle_items()
	if i_sel >= items.size():
		i_sel = maxi(0, items.size() - 1)
	if InputBridge.is_action_hit("ui_up") and i_sel > 0:
		i_sel -= 1
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_down") and i_sel < items.size() - 1:
		i_sel += 1
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_cancel"):
		state = "menu"
		AudioManager.sfx("return.mp3")
		return
	if InputBridge.is_action_hit("ui_accept"):
		_confirm_item()


## 確定使用 i_sel 這個道具：鍵盤 ui_accept 與點擊道具列都走這裡（對應 build_cq2.py L2766-2781）。
func _confirm_item() -> void:
	var items := _battle_items()
	if items.is_empty():
		_banner("沒有可用的道具！")
		AudioManager.sfx("return.mp3")
		return
	if i_sel >= items.size():
		return
	var picked: Dictionary = items[i_sel]
	var meta: ItemDef = picked["meta"]
	if not DamageCalc.item_usable_in_battle(meta):
		_banner(meta.display_name + " 無法在戰鬥中使用")
		AudioManager.sfx("return.mp3")
		return
	AudioManager.sfx("select.mp3")
	pend = {"t": "item", "item": picked["id"]}
	state = "target_ally"
	t_sel = 0


func _battle_items() -> Array:
	# 對應 battleItems()，L2634-2639：依 C.items 原始順序，篩出背包裡數量 > 0 的 consumable。
	var out: Array = []
	for item in ContentDB.get_all_items():
		var it: ItemDef = item
		if it.cat == "consumable":
			var n: int = GameState.inv_get(it.id)
			if n > 0:
				out.append({"id": it.id, "n": n, "meta": it})
	return out


# =========================================================================
# target / target_ally（選目標，對應 L2782-2811）
# =========================================================================

func _process_target() -> void:
	var alive: Array = foes.filter(func(u): return bool(u.get("alive", false)))
	if alive.is_empty():
		if InputBridge.is_action_hit("ui_cancel"):
			state = "menu"
		return
	if InputBridge.is_action_hit("ui_up") or InputBridge.is_action_hit("ui_left"):
		t_sel = (t_sel + alive.size() - 1) % alive.size()
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_down") or InputBridge.is_action_hit("ui_right"):
		t_sel = (t_sel + 1) % alive.size()
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_cancel"):
		state = "menu"
		AudioManager.sfx("return.mp3")
		return
	if InputBridge.is_action_hit("ui_accept"):
		var chosen: Dictionary = alive[t_sel % alive.size()]
		_apply_one([chosen])


## 可以選的同伴；援護與加速不能選自己。
func ally_pool() -> Array:
	var not_self: bool = pend != null and pend["t"] == "skill" and pend["sk"].kind in ["cover", "haste"]
	return heroes.filter(func(u): return bool(u.get("alive", false)) and not (not_self and is_same(u, actor)))


func _process_target_ally() -> void:
	var alive := ally_pool()
	if alive.is_empty():
		if InputBridge.is_action_hit("ui_cancel"):
			state = "menu"
		return
	if InputBridge.is_action_hit("ui_up") or InputBridge.is_action_hit("ui_left"):
		t_sel = (t_sel + alive.size() - 1) % alive.size()
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_down") or InputBridge.is_action_hit("ui_right"):
		t_sel = (t_sel + 1) % alive.size()
		AudioManager.sfx("cursor.mp3")
	if InputBridge.is_action_hit("ui_cancel"):
		state = "menu"
		AudioManager.sfx("return.mp3")
		return
	if InputBridge.is_action_hit("ui_accept"):
		var chosen: Dictionary = alive[t_sel % alive.size()]
		_apply_one([chosen])


# =========================================================================
# 觸控／滑鼠點選（TASKS/21 階段 2：指令／技能／道具／目標都能直接點）
#
# 一律「點下去＝選它＋確認」，等同鍵盤移游標再按 Enter；鍵盤流程原樣保留並存。
# 指令 Label 與單位立繪都常駐畫面，故每個 handler 先檢查 state，避免非該階段被點到。
# =========================================================================

func _is_click(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT


func _on_cmd_gui_input(event: InputEvent, index: int) -> void:
	if not _is_click(event) or state != "menu":
		return
	sel = index
	AudioManager.sfx("select.mp3")
	_pick_menu(index)


func _on_skill_gui_input(event: InputEvent, index: int) -> void:
	if not _is_click(event) or state != "skill":
		return
	if index >= _skills_for(actor).size():
		return
	s_sel = index
	_confirm_skill()


func _on_item_gui_input(event: InputEvent, index: int) -> void:
	if not _is_click(event) or state != "item":
		return
	if index >= _battle_items().size():
		return
	i_sel = index
	_confirm_item()


## 點單位立繪＝選定該目標（敵方在 target、我方在 target_ally）。unit 的 slot 各不相同，
## 故用 Array.find() 在存活名單裡定位安全。
func _on_unit_gui_input(event: InputEvent, u: Dictionary) -> void:
	if not _is_click(event) or not bool(u.get("alive", false)):
		return
	var pool: Array = []
	if state == "target":
		pool = foes
	elif state == "target_ally":
		pool = ally_pool()
	if not pool.has(u):
		return
	var alive: Array = pool.filter(func(x): return bool(x.get("alive", false)))
	t_sel = maxi(0, alive.find(u))
	AudioManager.sfx("select.mp3")
	_apply_one([u])


# =========================================================================
# 行動執行（對應 applyOne() L2961-3001 / applyAll() L3002-3018）
# =========================================================================

func _apply_one(ts: Array) -> void:
	var a: Dictionary = actor
	var pd: Dictionary = pend
	var t: Dictionary = ts[0]
	var who := String(a.get("name", ""))
	var whom := String(t.get("name", ""))

	if pd["t"] == "atk":
		var fx := "stab" if _weapon_type(a) == "dagger" else "blunt" if _weapon_type(a) in ["staff", ""] else "slash"
		if DamageCalc.is_dodge(a, t):
			_banner(whom + " 靈巧地閃開了！")
			_perform(a, "attack", [{"t": t, "miss": true}], true, ["att_miss.mp3"])
		else:
			var r := DamageCalc.phys_damage(a, t)
			r["dmg"] = _use_mark(t, r["dmg"])
			_banner(who + " 攻擊 " + whom + "，造成 " + str(r["dmg"]) + " 傷害" + ("（會心！）" if r["crit"] else ""))
			_perform(a, "attack", [{"t": t, "dmg": float(r["dmg"]), "crit": bool(r["crit"]), "fx": fx}], true, [HIT_SFX[fx]])

	elif pd["t"] == "skill":
		var sk: SkillDef = pd["sk"]
		a["mp"] = float(a.get("mp", 0)) - float(sk.mp)
		hud.caption(sk.display_name)
		if sk.kind == "damage":
			var hits: Array = []
			var dmg := 0
			for i in sk.hits:
				var one := _use_mark(t, DamageCalc.skill_damage(a, t, sk), sk.vs_mark)
				dmg += one
				hits.append({"t": t, "dmg": float(one), "fx": _skill_fx(sk)})
			if sk.mark > 0.0: t["mark"] = sk.mark
			_banner(who + _skill_tag(a, sk) + "！" + whom + " 受到 " + str(dmg) + " 傷害")
			_perform(a, _skill_anim(sk), [hits.pop_front()], sk.attr != "int", [_skill_sfx(a, sk)])
			_next_hits = hits
			_act_time += MULTI_GAP * hits.size()
		elif sk.kind != "heal":
			_support(a, t, sk)
		else:
			var gain := _room(t, "hp", DamageCalc.skill_heal(a, sk))
			_banner(who + _skill_tag(a, sk) + "！" + whom + " 恢復 " + str(gain) + " HP")
			_perform(a, "cast", [{"t": t, "heal": gain, "kind": "hp"}], false, [sk.sfx if sk.sfx != "" else "heal.wav"])

	elif pd["t"] == "item":
		var item_id: String = pd["item"]
		var meta: ItemDef = ContentDB.get_item(item_id)
		var eff: Dictionary = DamageCalc.item_effect(meta) if meta != null else {"kind": "heal", "power": 60}
		var item_name := meta.display_name if meta != null else "藥水"
		GameState.inv_use(item_id)
		hud.caption(item_name)
		var kind := "mp" if eff["kind"] == "mp" else "hp"
		var gain := _room(t, kind, eff["power"])
		_banner(who + " 使用" + item_name + "！" + whom + " 恢復 " + str(gain) + " " + kind.to_upper())
		_perform(a, "cast", [{"t": t, "heal": gain, "kind": kind}], false, ["heal.wav"])

	_end_action(_act_time + 0.15)


func _apply_all(sk: SkillDef) -> void:
	var a: Dictionary = actor
	a["mp"] = float(a.get("mp", 0)) - float(sk.mp)
	hud.caption(sk.display_name)
	var tot := 0
	var hits: Array = []
	for f in foes.filter(func(u): return bool(u.get("alive", false))):
		var dmg := _use_mark(f, DamageCalc.skill_damage(a, f, sk))
		tot += dmg
		hits.append({"t": f, "dmg": float(dmg), "fx": _skill_fx(sk)})
	_banner(String(a.get("name", "")) + _skill_tag(a, sk) + "橫掃全體敵人！共 " + str(tot) + " 傷害")
	_perform(a, _skill_anim(sk), hits, sk.attr != "int", [_skill_sfx(a, sk)])
	_end_action(_act_time + 0.15)


## 援護、反擊、加速、掩護（see specs/BATTLE_FORMULAS.md F-12）。
func _support(a: Dictionary, t: Dictionary, sk: SkillDef) -> void:
	var pw := DamageCalc.skill_power(a, sk)
	var note := ""
	var run: Callable
	match sk.kind:
		"cover":
			note = "援護"
			run = func():
				t["cover"] = a["slot"]
				a["guard"] = sk.mult / pw
		"counter":
			note = "反擊架式"
			run = func(): a["counter"] = sk.mult * pw
		"haste":
			note = "加速"
			run = func(): for u in [a, t]: u["atb"] = minf(100.0, float(u["atb"]) + sk.flat * pw)
		"evade":
			note = "掩護"
			run = func(): t["evade"] = DamageCalc.evade_count(a, sk)
	_banner(String(a["name"]) + _skill_tag(a, sk) + "！" + ("" if is_same(a, t) else String(t["name"]) + " 獲得" + note))
	_perform(a, _skill_anim(sk), [{"t": t, "note": note, "run": run}], false, [sk.sfx if sk.sfx != "" else "learn.mp3" if sk.kind in ["cover", "counter"] else "heal.wav"])


## 目標有破綻就加傷，並用掉破綻。
func _use_mark(t: Dictionary, dmg: int, extra := 0.0) -> int:
	if not t.has("mark"): return dmg
	var k: float = 1.0 + t["mark"] + extra
	t.erase("mark")
	return int(roundf(dmg * k))


## 敵人的單體攻擊實際打到誰：有人援護就由他承受；有掩護的人自己會閃開。
func _cover_for(t: Dictionary) -> Dictionary:
	if t.has("cover") and int(t.get("evade", 0)) <= 0:
		for u in heroes:
			if u["slot"] == t["cover"] and u["alive"]: return u
	return t


func _foe_misses(a: Dictionary, t: Dictionary) -> bool:
	if int(t.get("evade", 0)) > 0:
		t["evade"] = int(t["evade"]) - 1
		return true
	return DamageCalc.is_dodge(a, t)


## 敵人單體攻擊的傷害：架著刀的人減傷，並記下要不要還手。
func _foe_blow(a: Dictionary, t: Dictionary, r: Dictionary, melee: bool) -> void:
	if t.has("guard"): r["dmg"] = maxi(1, int(roundf(r["dmg"] * float(t["guard"]))))
	if melee and t.has("counter"): _counter = {"by": t, "to": a}


func _do_counter() -> bool:
	var a: Dictionary = _counter["by"]
	var t: Dictionary = _counter["to"]
	_counter = null
	if not a["alive"] or not t["alive"]: return false
	var r := DamageCalc.phys_damage(a, t)
	var dmg := _use_mark(t, maxi(1, int(roundf(r["dmg"] * float(a["counter"])))))
	a.erase("counter")
	hud.caption("反擊")
	_banner(String(a["name"]) + " 還手反擊！" + String(t["name"]) + " 受到 " + str(dmg) + " 傷害")
	_perform(a, "attack", [{"t": t, "dmg": float(dmg), "crit": r["crit"], "fx": "slash"}], true, [HIT_SFX["slash"]])
	anim_t = _act_time + 0.15
	return true


## 還能補多少（不超過上限）。
func _room(t: Dictionary, kind: String, amount: float) -> int:
	return int(minf(float(t.get("max" + kind, 0)) - float(t.get(kind, 0)), amount))


func _skill_tag(a: Dictionary, sk: SkillDef) -> String:
	var lv := int(a.get("sk", {}).get(sk.id, 1))
	return "「" + sk.display_name + (" Lv" + str(lv) if lv > 1 else "") + "」"


func _skill_anim(sk: SkillDef) -> String:
	if stage.unit(actor).has_anim(sk.id): return sk.id
	return SKILL_ANIM.get(sk.id, "skill" if sk.kind == "damage" and sk.attr != "int" else "cast")


func _skill_fx(sk: SkillDef) -> String:
	return SKILL_FX.get(sk.id, "magic" if sk.attr == "int" else "heavy")


func _end_action(t: float) -> void:
	if actor != null:
		Atb.reset(actor)
	actor = null
	pend = null
	state = "anim"
	anim_t = t


## 把一次行動交給舞台演出；hits 到打中的瞬間才結算。melee＝衝到目標面前，否則留在原地。
func _perform(a: Dictionary, anim: String, hits: Array, melee: bool, sounds: Array) -> void:
	_performer = stage.unit(a)
	var time := stage.act(_performer, anim, hits.map(func(h): return stage.unit(h["t"])), melee)
	_pending_hits = hits
	_hit_in = time[0]
	_act_time = time[1]
	_sounds = sounds.map(func(f): return _sfx_or(f, "att_sword.mp3"))
	_hit_sound = _sounds[0]
	_next_hits = []


## 打中的瞬間：扣血或補血、數字、受擊動作、倒下。
func _apply_pending_hits() -> void:
	var hits := _pending_hits
	_pending_hits = []
	var hurt := false
	var power := 0
	for h in hits:
		var t: Dictionary = h["t"]
		var b := stage.unit(t)
		if h.get("miss", false):
			stage.dodge(b)
			hud.popup(b, "MISS", Color(0.85, 0.92, 1.0))
		elif h.has("note"):
			h["run"].call()
			stage.hit(b, "buff")
			hud.popup(b, h["note"], PixelUI.GOLD)
		elif h.has("heal"):
			t[h["kind"]] = minf(float(t["max" + h["kind"]]), float(t.get(h["kind"], 0)) + h["heal"])
			stage.hit(b, "heal")
			if h["heal"] > 0: hud.popup(b, "+%d" % h["heal"], PixelUI.GOOD if h["kind"] == "hp" else PixelUI.MP)
		elif t["alive"]:
			hurt = true
			power = maxi(power, int(h.get("crit", false) or h["fx"] in ["heavy", "gale"]))
			t["hp"] = float(t.get("hp", 0)) - h["dmg"]
			stage.hit(b, h["fx"], h.get("crit", false), _performer)
			hud.popup_damage(b, int(h["dmg"]), h.get("crit", false))
			_kill(t)
			if not t["alive"]:
				b.fall()
				power = 2
				if t["side"] == "foe": AudioManager.sfx("enemy_down.mp3")
	if hurt:
		stage.impact(_performer, power)


# =========================================================================
# 敵人行動（對應 foeAct()，L3019-3068；精確算式見 specs/BATTLE_FORMULAS.md F-8 v1.1）
# =========================================================================

func _foe_act(a: Dictionary) -> void:
	Atb.reset(a)
	if scripted:
		acted += 1
		if acted <= scripted_def.scripted_hits.size():
			_scripted_blow(a)
			return
	# 第 1 段：healer
	if bool(a.get("healer", false)):
		var low: Array = foes.filter(func(u):
			return bool(u.get("alive", false)) \
				and float(u.get("hp", 0)) < float(u.get("maxhp", 0)) * 0.55 \
				and u != a
		)
		if not low.is_empty():
			var t2: Dictionary = low[0]
			var heal := DamageCalc.foe_heal_amount()
			_perform(a, "skill", [{"t": t2, "heal": heal, "kind": "hp"}], false, ["heal.wav"])
			_banner(String(a.get("name", "")) + " 治療了 " + String(t2.get("name", "")) + "（+" + str(heal) + " HP）")
			_finish_foe()
			return

	var alive: Array = heroes.filter(func(u): return bool(u.get("alive", false)))
	if alive.is_empty():
		_check_end()
		return

	var who := String(a.get("name", ""))
	var fx: String = FOE_FX.get(a["id"], "blunt")
	var melee: bool = a["id"] not in FOE_RANGED

	# 第 2 段：具名技能（40%）
	var foe_skills: Array = a.get("foeSkills", [])
	if not foe_skills.is_empty() and randf() < 0.4:
		var fsk: Dictionary = foe_skills[randi() % foe_skills.size()]
		var title := String(fsk.get("name", ""))
		var mult: float = float(fsk.get("mult", 1.0))
		hud.caption(title)
		if String(fsk.get("target", "")) == "all":
			_foe_sweep(a, alive, func(h): return DamageCalc.foe_named_skill_damage(a, h, mult), who + " 使出【" + title + "】！", "dark" if fx in ["dark", "claw"] and a["big"] else fx, "skill", false)
			return
		var t3 := _cover_for(alive[randi() % alive.size()])
		if _foe_misses(a, t3):
			_foe_miss(a, t3, " 閃開了 " + who + " 的【" + title + "】！", melee)
			return
		var r2 := DamageCalc.foe_named_skill_damage(a, t3, mult)
		_foe_blow(a, t3, r2, melee)
		var hfx := "heavy" if fx in ["slash", "blunt"] else fx
		_perform(a, "skill" if not melee else "attack", [{"t": t3, "dmg": float(r2["dmg"]), "crit": bool(r2["crit"]), "fx": hfx}], melee, [HEAVY_SWORD if fx == "slash" else HIT_SFX.get(hfx, "att_monster_punch.mp3")])
		_banner(who + " 使出【" + title + "】，對 " + String(t3.get("name", "")) + " 造成 " + str(r2["dmg"]) + " 傷害" + ("（會心！）" if r2["crit"] else ""))
		_finish_foe()
		return

	# 第 3 段：allAttack（30%，只在第 2 段沒觸發時才擲）
	if bool(a.get("allAttack", false)) and randf() < 0.3:
		_foe_sweep(a, alive, func(h): return DamageCalc.phys_damage(a, h), who + " 的橫掃攻擊！", fx, "attack", melee)
		return

	# 第 4 段：一般單體攻擊（fallback）
	var t := _cover_for(alive[randi() % alive.size()])
	if _foe_misses(a, t):
		_foe_miss(a, t, " 靈巧地閃開了 " + who + " 的攻擊！", melee)
		return
	var r4 := DamageCalc.phys_damage(a, t)
	_foe_blow(a, t, r4, melee)
	_perform(a, "attack", [{"t": t, "dmg": float(r4["dmg"]), "crit": bool(r4["crit"]), "fx": fx}], melee, [HIT_SFX.get(fx, "att_monster_punch.mp3")])
	_banner(who + " 攻擊 " + String(t.get("name", "")) + "，造成 " + str(r4["dmg"]) + " 傷害" \
		+ ("（會心！）" if r4["crit"] else "") + ("（防禦中）" if bool(t.get("defending", false)) else ""))
	_finish_foe()


## 劇情戰的固定攻擊（EncounterDef.scripted_hits）：傷害照比例，不看運氣，強弱順序才演得出來。
func _scripted_blow(a: Dictionary) -> void:
	var t: Dictionary = heroes.filter(func(u): return bool(u.get("alive", false)))[0]
	var dmg := roundf(float(t["maxhp"]) * scripted_def.scripted_hits[acted - 1] * (0.5 if bool(t.get("defending", false)) else 1.0))
	_foe_blow(a, t, {"dmg": int(dmg), "crit": false}, true)
	_perform(a, "attack", [{"t": t, "dmg": dmg, "crit": false, "fx": "claw"}], true, [HIT_SFX.get("heavy" if acted > 1 else "claw", "att_monster_punch.mp3")])
	_banner(scripted_def.scripted_lines[acted - 1])
	hud.caption(msg, 1.8)
	_finish_foe()
	anim_t = maxf(anim_t, 2.3)


func _foe_miss(a: Dictionary, t: Dictionary, line: String, melee: bool) -> void:
	_perform(a, "attack", [{"t": t, "miss": true}], melee, ["att_miss.mp3"])
	_banner(String(t.get("name", "")) + line)
	_finish_foe()


## 打全隊：roll 對每個人各算一次傷害。
func _foe_sweep(a: Dictionary, alive: Array, roll: Callable, line: String, fx: String, anim: String, melee: bool) -> void:
	var tot := 0
	var hits: Array = []
	for h in alive:
		var r: Dictionary = roll.call(h)
		tot += int(r["dmg"])
		hits.append({"t": h, "dmg": float(r["dmg"]), "crit": bool(r["crit"]), "fx": fx})
	_perform(a, anim, hits, melee, [HIT_SFX.get(fx, "att_monster_punch.mp3")])
	_banner(line + "全體共受到 " + str(tot) + " 傷害")
	_finish_foe()


func _finish_foe() -> void:
	if scripted and acted >= survive_acts:
		story_end = true
	state = "anim"
	anim_t = _act_time + 0.15


func _kill(u: Dictionary) -> void:
	if float(u.get("hp", 0)) <= 0.0:
		u["hp"] = 0
		if scripted and String(u.get("side", "")) == "hero":
			u["hp"] = 1   # scripted 戰鬥（序章強制戰）英雄不會真的死，對應 kill() L2958-2960
			return
		u["alive"] = false


func _banner(m: String) -> void:
	msg = m


# =========================================================================
# 勝敗結算（對應 checkEnd()，L3084-3145）
# =========================================================================

func _check_end() -> bool:
	if scripted:
		return false
	var ha := heroes.filter(func(u): return bool(u.get("alive", false))).size()
	var fa := foes.filter(func(u): return bool(u.get("alive", false))).size()

	if fa == 0:
		_settle_win()
		return true
	if ha == 0:
		_settle_lose()
		return true
	return false


func _settle_win() -> void:
	# F-9 EXPSCALE 已於 spec v4.2 移除：實得 EXP＝敵人資料表原始值總和，與設定集標示一致。
	var exp := 0
	var gold := 0
	for f in foes:
		exp += int(f.get("exp", 0))
		gold += int(f.get("gold", 0))
	exp = maxi(1, exp)

	GameState.gold += gold

	var members: Array = heroes.filter(func(h2): return not bool(h2.get("guest", false)))
	var each := int(ceil(float(exp) / float(maxi(1, members.size()))))
	var gain: Array = []
	var any_up := false
	var d: DerivedParams = ContentDB.get_derived()

	for h in members:
		var m: Dictionary = h
		m["exp"] = int(m.get("exp", 0)) + each
		var ups := 0
		var learned: Array = []
		# need == 0 ＝ 已達經驗表的滿級（see specs/BATTLE_FORMULAS.md F-2）；沒有這個條件會無限迴圈。
		while ExpNeed.exp_need(int(m.get("lv", 1))) > 0 and int(m["exp"]) >= ExpNeed.exp_need(int(m.get("lv", 1))):
			m["exp"] = int(m["exp"]) - ExpNeed.exp_need(int(m.get("lv", 1)))
			m["lv"] = int(m.get("lv", 1)) + 1
			ups += 1
			var tmpl: PartyMemberDef = ContentDB.get_party_member(String(m.get("id", "")))
			if tmpl != null: m["attrs"] = tmpl.attrs_at(m["lv"])
			m["spts"] = int(m.get("spts", 0)) + int(d.skill_points_per_level)
			var sk_table: Dictionary = m.get("sk", {})
			for skill in ContentDB.get_all_skills():
				var sd: SkillDef = skill
				if sd.tree.is_empty() and sd.char_class == String(m.get("cls", "")) and sd.unlock_lv == int(m["lv"]) and not sk_table.get(sd.id, 0):
					sk_table[sd.id] = 1
					learned.append(sd.display_name)
			m["sk"] = sk_table
			Derive.derive(m)
			m["hp"] = m["maxhp"]
			m["mp"] = m["maxmp"]
		if ups > 0:
			any_up = true
			var line := String(m.get("name", "")) + " 升級 Lv" + str(m["lv"]) + "！"
			if not learned.is_empty():
				line += "　習得『" + "』『".join(PackedStringArray(learned)) + "』！"
			gain.append(line)

	_sync_party_to_game_state()

	# v4.0 F-10：隊伍幸運加成掉寶。取全隊最高 luckV（Derive 算好、含裝備效果），+drop_per_luck%/luck。
	var party_luck := 0.0
	for h in heroes:
		party_luck = maxf(party_luck, float((h as Dictionary).get("luckV", 0.0)))
	var luck_drop_bonus := party_luck * d.drop_per_luck / 100.0

	var drop_count: Dictionary = {}
	for f in foes:
		var drops: Array = f.get("drops", [])
		for drop in drops:
			var dd: Dictionary = drop
			var did := String(dd.get("id", ""))
			# see specs/BATTLE_FORMULAS.md F-10：最終掉率 = clamp(物品基礎率 × 怪物加成倍率 + 幸運加成, 0, 1)
			var mult := float(dd.get("rate", 0.0))
			var idef: ItemDef = ContentDB.get_item(did)
			var base_rate := idef.base_drop_rate if idef != null else 1.0
			if randf() < clampf(base_rate * mult + luck_drop_bonus, 0.0, 1.0):
				drop_count[did] = int(drop_count.get(did, 0)) + 1
	var drop_names: Array = []
	for did: String in drop_count.keys():
		GameState.inv_add(did, drop_count[did])
		var item_def: ItemDef = ContentDB.get_item(did)
		var dnm := item_def.display_name if item_def != null else did
		drop_names.append(dnm + (" ×" + str(drop_count[did]) if drop_count[did] > 1 else ""))
	var drop_msg := ""
	if not drop_names.is_empty():
		drop_msg = "\n獲得道具：「" + "」「".join(PackedStringArray(drop_names)) + "」"

	# 特殊戰役獎勵（對應 checkEnd() L3124-3129，寫死的兩場劇情 boss 戰）
	if enc == "ch1_boss":
		GameState.flag_set("ch1", 2)
		GameState.eq_inv.append("leather_vest")
		GameState.eq_inv.append("hunter_bracer")
		drop_msg += "\n獲得『皮革護胸』『獵人護腕』！（選單→裝備 分頁）"
	if enc == "eforest3_boss":
		GameState.flag_set("efd_boss", 1)
	if enc == "ch2_bear":
		GameState.flag_set("ch2", 2)
		GameState.eq_inv.append("swift_boots")
		win_note = "崩塌的礦道鬆動了……"
		drop_msg += "\n擊退了狂暴洞熊！獲得『疾風靴』！崩塌的礦道鬆動了……"
	if enc == "bear_rematch":
		GameState.inv_add("fire_honey", 1)
		GameState.flag_set("got_honey", 1)
		win_note = "這次，我沒有逃。"
		drop_msg += "\n這次，我沒有逃。老樹上的『烈火蜂蜜』到手了！"
	if enc == "necro":
		GameState.flag_set("marin_curse", 1)
		win_note = "瑪琳的手腕，浮現出一圈黑色咒印。"
		drop_msg += "\n擊退了死靈術士……但瑪琳的手腕，浮現出一圈黑色咒印。"

	win_exp = each
	win_msg = ("每人獲得 " if members.size() > 1 else "獲得 ") + str(each) + " 經驗值 · " + str(gold) + " 金幣" + drop_msg
	if not gain.is_empty():
		win_msg += "\n" + "\n".join(PackedStringArray(gain))
	if any_up:
		win_msg += "\n（獲得技能點，可到選單的角色→技能使用）"

	# 勝利短曲（bgm/ 底下）：停掉 battle BGM、播一次不循環；升級時用專屬版本。
	# 原版是 sfx(levelup/win) 疊在戰鬥音樂上（L3325），這裡改成 John 提供的專屬勝利小段。
	AudioManager.play_bgm_oneshot("bgm_battle_level_up.mp3" if any_up else "bgm_battle_win.mp3")
	stage.victory()
	end_state = "win"
	state = "win"


func _settle_lose() -> void:
	# 對應 checkEnd() 的 ha===0 分支：捨棄本場戰鬥所有變動，直接從（未被本場戰鬥碰過的）
	# GameState.party 重新 derive 一份、血/魔滿血，不使用 heroes（本場戰鬥的深複製）。
	for m in GameState.party:
		if typeof(m) == TYPE_DICTIONARY:
			Derive.derive(m)
			m["hp"] = m["maxhp"]
			m["mp"] = m["maxmp"]
	AudioManager.sfx("lose.wav")   # 對應 build_cq2.py L3333
	win_msg = "隊伍全滅……被送回了鎮上"
	end_state = "lose"
	state = "lose"


## 對應 saveParty()（L3073-3083）：只把 hp/mp/lv/exp/spts/sk/eq/attrs 這 8 個欄位寫回
## GameState.party 裡 id 相同的既有項目，**不寫回**衍生屬性（maxhp/patk/...），維持
## 「GameState.party 不內建衍生屬性」的既有約定（見 game_state.gd 檔頭）。
func _sync_party_to_game_state() -> void:
	for h in heroes:
		var hero: Dictionary = h
		for i in range(GameState.party.size()):
			var m = GameState.party[i]
			if typeof(m) == TYPE_DICTIONARY and m.get("id") == hero.get("id"):
				m["hp"] = maxi(1, int(hero.get("hp", 0)))
				m["mp"] = hero.get("mp", 0)
				m["lv"] = hero.get("lv", 1)
				m["exp"] = hero.get("exp", 0)
				m["spts"] = hero.get("spts", 0)
				m["sk"] = hero.get("sk", {})
				m["eq"] = hero.get("eq", {})
				m["attrs"] = hero.get("attrs", {})
				break


func _process_end() -> void:
	if InputBridge.is_action_hit("ui_accept"):
		AudioManager.sfx("select.mp3")   # 對應 build_cq2.py L2994
		# SceneRouter.battle_result() 內建 "lose" -> Town/shrine 的覆寫規則，這裡不用重複判斷。
		SceneRouter.battle_result(state)


# =========================================================================
# UI（Canvas-2.dc.html 戰鬥設計的落地；MOD-D 換裝——狀態機/戰鬥邏輯不動，見檔頭「UI 現況」）


func _on_result_confirm() -> void:
	if state == "win" or state == "lose":
		SceneRouter.battle_result(state)


func _on_auto_pressed() -> void:
	if state == "win" or state == "lose":
		return
	var enabled := AutoBattle.toggle()
	_banner("自動戰鬥：" + ("開啟──我方自動普攻" if enabled else "關閉"))
	if enabled and state == "menu" and actor != null:
		_auto_attack(actor)


## 觸控的「返回」：從技能、道具或選目標退回指令。
func _on_back_pressed() -> void:
	if state in ["skill", "item", "target", "target_ally"]:
		state = "menu"
		AudioManager.sfx("return.mp3")


# =========================================================================
# 畫面
# =========================================================================

func _build_view() -> void:
	stage = BattleStage.new()
	add_child(stage)
	stage.setup(enc, heroes, foes)
	hud = BattleHud.new()
	$View/Root.add_child(hud)
	hud.setup(self)


## 取行動者裝備武器的類別（weapon_type；留空則依 attr_type 推定）。敵人/徒手回 ""。
func _weapon_type(a: Dictionary) -> String:
	var w: EquipmentDef = ContentDB.get_equipment(String(a.get("eq", {}).get("weapon", "")))
	if w == null:
		return ""
	return w.weapon_type if w.weapon_type != "" else String(ATTR_WTYPE.get(w.attr_type, ""))


## 音效檔存在就用它，否則回 fallback。
func _sfx_or(name: String, fallback: String) -> String:
	return name if ResourceLoader.exists("res://assets/sfx/" + name) else fallback


func _skill_sfx(a: Dictionary, sk: SkillDef) -> String:
	if sk.sfx == "" and _skill_fx(sk) == "heavy" and _weapon_type(a) not in ["staff", ""]:
		return HEAVY_SWORD
	return sk.sfx if sk.sfx != "" else HIT_SFX.get(_skill_fx(sk), "att_staff.mp3")
