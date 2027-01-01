extends Node2D
class_name WorldScene

## MOD-H 產出：世界場景通用控制器（Town/Forest/Forest2/Mine/Cave 五張室外地圖共用一支腳本，
## per-scene 差異全部走下方 @export 資料，由 scripts/map/region_generator.gd 生成新地圖時填入；既有 5 圖為凍結 authored 內容）。
##
## 對應 build_cq2.py WORLD_JS 的「場景生命週期」部分（init 出生點 L1425-1449、劇情佇列、
## 出口/觸發/撿取閘門 L2298-2392、NPC 對話/寶箱互動 L1711-1808、隊伍跟隨 L2272-2296）。
## 個別子系統的邏輯不在本檔案重複實作，而是把既有元件組起來：
##   - PlayerController／WorldSceneState／PartyTrail（MOD-C，scripts/world/）
##   - ExitZone／TriggerZone／PickupZone／BossMark（MOD-B，場景檔裡以節點實例存在，
##     生成時已把 CFG.exits/triggers/pickups 資料填進各節點的 export）
##   - EncounterTracker（MOD-G，本腳本在 _ready() 以程式建立並接線）
##   - DialogueSystem／SceneRouter／GameState／SaveManager／ContentDB／InputBridge（autoload）
##
## ## 座標約定（生成器與本腳本共用，務必一致）
##
## Godot 玩家節點 origin ＝ GDevelop 的「腳點」feet(p) = (左上x + 32, 左上y + 64*0.85 ≈ +54)
## （build_cq2.py L1386）。理由：GDevelop 版所有區域判定（exits/triggers/pickups/ENC 地形）都以
## 腳點為準，MOD-B/MOD-G 的既有腳本也都直接拿 `global_position` 判定，把 origin 定成腳點可以讓
## 兩邊語意一致。生成器把 CFG.spawns 的像素值 +(32,54) 之後才寫進 `spawns` export；戰鬥返回座標
## （return_x/y）在 Godot 端存的取的都是同一個腳點座標，內部自洽，不需要再轉換。
##
## ## 視覺資源採「執行期載入＋存在檢查」而非 .tscn ext_resource（重要設計決定）
##
## MOD-I（美術資產複製）與本任務平行進行，本 worktree 裡 `res://assets/**` 還不存在。若場景檔
## 直接 ext_resource 引用貼圖，資產就位前整個場景會載入失敗（連帶 SceneRouter 切場景失敗）。
## 因此所有貼圖（地磚 atlas、prop、NPC、玩家/跟隨者動畫幀、寶箱）一律由本腳本在 _ready() 用
## `ResourceLoader.exists()` 檢查後 `load()`：資產缺席時場景照常運作（碰撞/出入口/觸發/遭遇全部
## 有效，只是看不到圖），MOD-I 合併後不需要改任何檔案即自動顯示。TileSet .tres 同理，用路徑字串
## export＋執行期載入，不進場景的 ext_resource 清單。
##
## ## 本次範圍外（留待後續任務，見 TASKS/08_地圖管線.md「範圍外」）：
## 室內系統（INT_DRAWN 手繪大圖/門口進屋）、告示板動態文字、Town 母雞/戶外 NPC 遊走、BGM/SFX
## （尚無音訊 autoload）、觸控 UI。

const TS := 32
const ATLAS_COLS := 6
## AnimatedSprite2D 相對腳點 origin 的位移：LPC 幀 64x64、中心 (32,32)、腳點 (32,54) → (0,-22)。
const SPRITE_FEET_OFFSET := Vector2(0.0, -22.0)
## NPC 對話半徑，對應 build_cq2.py L1713 `_talkR=st.inside?134:72`（室內模式範圍外，固定用 72）。
const TALK_RADIUS := 72.0
## 「調查」撿取物的容許距離（px）：撿取物有擋路體、玩家會貼著站，不需要 NPC 那麼寬。
const INVESTIGATE_RADIUS := 56.0
## 鎮民散步：離原位最遠的距離（小於 TALK_RADIUS，走到原位一定能對話）與速度（px/s）。
const STROLL_RADIUS := 64.0
const STROLL_SPEED := 38.0
const PROMPT_SECONDS := 3.0
const CHAR_DIR := "res://assets/char"
## 跟隨者可用的行走圖白名單，對應 WORLD_JS `FSPRITES={marin:1,aaron:1}`（L2282；aaron 本專案已改名 alan）。
## 2026-07-30 加入 ludo：領頭是隊伍第一位，亞倫帶路時路德會變成跟隨者（見 _leader_sprite()）。
const FOLLOWER_SPRITES := ["marin", "alan", "ludo"]
## 使用像素 walk（貼腳偏移走 PIXEL_WALK_FEET_OFFSET）的角色；其餘沿用舊 LPC 的 SPRITE_FEET_OFFSET。
const PIXEL_WALK_SPRITES := ["ludo", "alan", "marin"]
## GDevelop 原值 12.5（timeBetweenFrames=0.08s）；2026-07-29 移動速度降 30% 後同步降到 8.75，
## 免得腳步看起來在地上滑。
const WALK_FPS := 8.75
const PIXEL_WALK_FEET_OFFSET := Vector2(0.0, -32.0)
## 路德／亞倫終版基準 walk 使用原生 64px cell；瑪琳仍是過渡期 96px walk，縮小 1/3 對回地圖尺度。
const LUDO_SPRITE_SCALE := 1.0
const PLAYER_SPRITE_SCALE := 2.0 / 3.0

@export var scene_id: String = ""            ## CFG.SCENE 邏輯名稱（"Town"…），交給 SceneRouter 用。
@export var map_w: int = 0
@export var map_h: int = 0
@export var ground_tiles: PackedInt32Array = PackedInt32Array()  ## row-major，值＝atlas tile id（1 起算，同 tmj）
@export var blk_rows: PackedStringArray = PackedStringArray()    ## CFG.BLK：每列 '0'/'1' 字串（阻擋格，除錯/驗證用；實際碰撞是 $Collision 烘好的矩形）
@export var enc_rows: PackedStringArray = PackedStringArray()    ## CFG.ENC：高草/碎石遭遇地形（encounter_tracker 接法 (b)）
@export var spawns: Dictionary = {}          ## spawn_id -> Vector2（已轉為腳點座標）
@export var enc_group: String = ""           ## CFG.encGroup；"" = 本場景無隨機遭遇
@export var bgm: String = ""                 ## CFG.bgm（目前無音訊系統，先保留資料）
@export var cut_on_enter: Array = []         ## CFG.cutOnEnter：[{"cut": String, "step": int?}]
## 「過場獨白→自動走向定點→觸發定點戰」演出（如小節1 EF-G 的熊）。空＝不啟用。
## 鍵：cut(觸發此流程的過場 id)／encounter(定點戰 id)／x,y(走向的目標點)／once(該過場的 once 旗標，
## 用來判斷事件是否已發生以決定 actor 顯示)／actor(事件美術節點名，如站在路中央的熊 sprite；事件後隱藏)。
@export var approach_battle: Dictionary = {}
@export var npc_list: Array = []             ## [{"id","sprite","x","y","face","shadow_width"}]；手繪圖可用 pos: Vector2 覆寫 tile 座標；when＝成立才出現（語法同 FlagMatcher）；still: true＝不散步
## 帶路：when（條件陣列，全部成立）期間，actor 沿 path（像素）走在玩家前面，玩家落後就停下來等。
## glance: false＝等的時候不回頭（玩家是偷偷跟著）；走到最後一點時 glance 的人原地等，不回頭的人離場。
@export var lead_walk: Dictionary = {}
@export var prop_list: Array = []            ## [{"tex","x","y","w","h"}]（x/y=GDevelop 左上像素；w/h=0 用原生尺寸）
@export var chest_list: Array = []           ## [{"id","tx","ty"}]（loot 資料查 ContentDB.get_chest()）
@export var door_list: Array = []            ## [{"tx","ty","key","label","owners":[id...]}]（僅 Town 有；立繪選單式室內進屋資料）
@export var tileset_path: String = ""        ## res://resources/map/tileset_*.tres
@export var atlas_path: String = ""          ## res://assets/map/atlas*.png（存在檢查用）
## 室外相機縮放（對應 GDevelop 室外固定 zoom 1.8，build_cq2.py L2574）：值越大＝畫面越拉近、可視範圍
## 越小。五張室外場景共用本腳本，改這裡的預設即全套；也可在各場景根節點 Inspector 覆寫微調手感。
@export_range(0.5, 3.0, 0.05) var camera_zoom: float = 1.8

var world_state: WorldSceneState = WorldSceneState.new()

var _player: PlayerController
var _trail := PartyTrail.new()
var _tracker: EncounterTracker = null
var _player_anim: AnimatedSprite2D = null
var _leader_current: String = ""   # 目前領頭視覺用的 sprite（過場換隊伍時比對用，見 _on_cutscene_ended_refresh_leader）
var _followers: Array = []      # [{node, anim}]
var _npc_nodes: Array = []      # [{id, node, stroll}]
var actors: Dictionary = {}     # 過場臨時上場的人物：名字 -> {id, node, goal, look}（Map3D 照著擺 3D 角色）
var player_look: Variant = null # 過場指定玩家面向的點；null＝照移動方向
var _lead: Dictionary = {}      # 帶路中的 actors 元素，另有 at（下一個路徑點）、waiting
var _chest_nodes: Array = []    # [{id, tx, ty, sprite}]
var _pickup_zones: Array[PickupZone] = []   # 要按鍵「調查」才撿得到的撿取點（見 _find_near_pickup）
var _prompt_timer: float = 0.0
var _missing_textures: int = 0
var _npc_shadow_textures: Dictionary = {}

# UI（選單/HUD）由本控制器在 _ready() 以程式建立，不進 .tscn ext_resource——這樣地圖生成器
# （region_generator.gd）生成場景檔時不會覆蓋掉 UI 掛載，也避免與地圖資料工作搶同一個 .tscn。
var _menu: CanvasLayer = null
var _hud_full: CanvasLayer = null
# 室內 overlay（立繪選單式進屋）；同樣以程式掛載，理由同上。無門的場景也掛，但永不開啟（無害）。
var _interior: CanvasLayer = null

# 對話推進與世界互動搶同一個 ui_accept 的協調狀態：對話結束後要求該鍵先放開，才能再次開啟新對話，
# 否則「結束對話的那一下」會在同一幀被 _update_interactions 當成開啟輸入導致無限重開。
var _was_busy: bool = false
var _accept_release_needed: bool = false


func _ready() -> void:
	_player = $YSort/Player
	_player.add_to_group("player")  # 保險；場景檔已宣告 groups=["player"]
	_player.world_state = world_state
	_ensure_prompt_ui()
	_clear_handpainted_doorways()
	_hide_paint_layers()
	_fill_ground()
	_spawn_props()
	_spawn_npcs()
	_spawn_chests()
	_setup_player_visual()
	_setup_followers()
	_setup_camera_limits()
	_wire_zones()
	_setup_ui()
	AudioManager.play_bgm(bgm)   # CFG.bgm；空字串＝維持現況。要在過場之前，過場才能自己停曲、換曲
	DialogueSystem.cutscene_line_changed.connect(_on_cut_line)
	DialogueSystem.cutscene_ended.connect(_on_cut_stage_ended)
	_apply_entry_state()
	_trail.reset(_player.global_position)
	_setup_encounter_tracker()
	DialogueSystem.battle_requested.connect(_on_cut_battle)
	DialogueSystem.scene_transfer_requested.connect(_on_cut_transfer)
	DialogueSystem.cutscene_ended.connect(_on_cutscene_ended_refresh_leader)
	_wire_approach_battle()
	_play_enter_cutscenes()
	# 進場自動存檔（specs/SAVE_SCHEMA.md「存檔時機」）。過場播放中不存：旗標要等過場結束才寫入，那時會自己存。
	if get_tree().current_scene == self and not DialogueSystem.is_busy():
		SaveManager.save_game()
	if _missing_textures > 0:
		push_warning(
			"WorldScene(%s): %d 張貼圖尚未就位（MOD-I 資產複製未合併？），先以隱形方式運作"
			% [scene_id, _missing_textures]
		)


## 新的手繪地圖只放遊戲內容節點；互動提示 UI 缺少時由共用控制器補上。
func _ensure_prompt_ui() -> void:
	var hud := get_node_or_null("HUD") as CanvasLayer
	if hud == null:
		hud = CanvasLayer.new()
		hud.name = "HUD"
		hud.layer = 5
		add_child(hud)
	if hud.get_node_or_null("Prompt") == null:
		var prompt := Label.new()
		prompt.name = "Prompt"
		prompt.position = Vector2(240, 500)
		prompt.size = Vector2(800, 32)
		prompt.add_theme_font_size_override("font_size", 22)
		prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hud.add_child(prompt)
	# 觸控（TASKS/21 階段 2）：互動提示改成可點按鈕——手機上不必按鍵，直接點右下角的「對話」（人物）或「調查」（道具、寶箱、場景）。
	# 舊 tile 場景的 Prompt 是 .tscn 內建的，這顆按鈕一律由程式補，依模式只顯示一個。
	if hud.get_node_or_null("PromptBtn") == null:
		var btn := Button.new()
		btn.name = "PromptBtn"
		btn.visible = false
		btn.focus_mode = Control.FOCUS_NONE
		btn.theme = load("res://resources/ui_theme.tres")   # CJK 字型，否則按鈕文字是豆腐
		btn.add_theme_font_size_override("font_size", 26)
		TouchControls.style_action_button(btn)
		btn.pressed.connect(_try_interact)
		hud.add_child(btn)


## 手繪屋舍的門洞可能落在舊有的繪制碰撞格上。entry_pos/outside_pos 開出的直線通道
## 只在場景執行期清除，不會改掉設計師在 Inspector 手刷的其他碰撞。
func _clear_handpainted_doorways() -> void:
	var collision := get_node_or_null("CollisionPaint") as TileMapLayer
	if collision == null:
		return
	for door in door_list:
		if typeof(door) != TYPE_DICTIONARY \
				or not door.has("entry_pos") or not door.has("outside_pos") \
				or not (door["entry_pos"] is Vector2) or not (door["outside_pos"] is Vector2):
			continue
		var entry_cell := Vector2i((door["entry_pos"] as Vector2) / TS)
		var outside_cell := Vector2i((door["outside_pos"] as Vector2) / TS)
		for y in range(mini(entry_cell.y, outside_cell.y), maxi(entry_cell.y, outside_cell.y) + 1):
			for x in range(mini(entry_cell.x, outside_cell.x), maxi(entry_cell.x, outside_cell.x) + 1):
				collision.erase_cell(Vector2i(x, y))


## 塊 B 的 PathPaint 設計標記層（可走區草稿）只在編輯器刷圖時看，執行期一律隱藏。
## 對沒有這些層的場景（如舊場景）無害。
func _hide_paint_layers() -> void:
	for n in ["PathPaint32", "PathPaint16"]:
		var layer := get_node_or_null(n)
		if layer is CanvasItem:
			(layer as CanvasItem).visible = false


func _physics_process(delta: float) -> void:
	# lock 同步：對話/過場進行中，或選單開啟時，鎖移動與 zones（對應 WORLD_JS 的 lock 旗標）。
	var busy_now: bool = DialogueSystem.is_busy()
	if _was_busy and not busy_now:
		# 對話/過場剛結束 → 要求 ui_accept 放開後才能再開新對話（見 _update_interactions 的 release gate）。
		_accept_release_needed = true
	_was_busy = busy_now
	var menu_open: bool = _menu != null and _menu.is_open()
	var interior_open: bool = _interior != null and _interior.is_open()
	world_state.set_lock(busy_now or menu_open or interior_open)
	if _tracker != null:
		# mine_step0 特例每幀重解析（見 encounter_tracker.gd 檔頭「encounter_id 語意」）。
		_tracker.encounter_id = _resolve_encounter_group()
	var walking: bool = _player.is_moving and not world_state.lock
	_trail.update_leader(_player.global_position, _player.facing)
	_update_player_anim(walking)
	_update_followers(walking)
	_update_npcs(delta)
	_update_lead(delta)
	for a: Dictionary in actors.values():
		_step_actor(a, delta)
	_update_interactions(delta)


# =========================================================================
# 地磚
# =========================================================================

@warning_ignore("integer_division")
func _fill_ground() -> void:
	var layer: TileMapLayer = $Ground
	if not layer.get_used_cells().is_empty():
		return   # 地磚已烘進場景（生成器產出，編輯器可見可編）——不重填
	if ground_tiles.is_empty():
		return   # 手繪背景不使用地磚 atlas
	if tileset_path == "" or not ResourceLoader.exists(tileset_path) \
			or (atlas_path != "" and not ResourceLoader.exists(atlas_path)):
		_missing_textures += 1
		return
	layer.tile_set = load(tileset_path)
	if layer.tile_set == null:
		return
	for y in range(map_h):
		for x in range(map_w):
			var t: int = ground_tiles[y * map_w + x]
			if t <= 0:
				continue
			var idx: int = t - 1
			layer.set_cell(Vector2i(x, y), 0, Vector2i(idx % ATLAS_COLS, idx / ATLAS_COLS))


# =========================================================================
# 視覺物件（props / NPC / 寶箱 / 玩家 / 跟隨者）——全部執行期載入，缺圖不擋功能
# =========================================================================

## 建立「底部中心為 origin」的 sprite 節點加進 $YSort（y_sort_enabled 以 node.y 排序，等價
## GDevelop 的 baseZ = y + height，見 build_cq2.py L1387）。x/y 是 GDevelop 左上角像素。
func _add_base_sprite(tex_path: String, x: float, y: float, w: float = 0.0, h: float = 0.0) -> Node2D:
	if not ResourceLoader.exists(tex_path):
		_missing_textures += 1
		return null
	var tex: Texture2D = load(tex_path)
	if tex == null:
		_missing_textures += 1
		return null
	var tw: float = float(tex.get_width())
	var th: float = float(tex.get_height())
	var sw: float = w if w > 0.0 else tw
	var sh: float = h if h > 0.0 else th
	var node := Node2D.new()
	node.position = Vector2(x + sw / 2.0, y + sh)
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.scale = Vector2(sw / tw, sh / th)
	spr.position = Vector2(0.0, -sh / 2.0)
	node.add_child(spr)
	$YSort.add_child(node)
	return node


func _spawn_props() -> void:
	for p in prop_list:
		_add_base_sprite(
			str(p["tex"]), float(p["x"]), float(p["y"]),
			float(p.get("w", 0.0)), float(p.get("h", 0.0))
		)


func _spawn_npcs() -> void:
	# GDevelop 把 NPC 放在 (x*TS, y*TS-16)（build_cq2.py L1224），64x64 幀 → 底部中心
	# (x*TS+32, y*TS+48)。互動半徑判定用這個底部中心點（≒GDevelop 用 sprite 中心，差 32px 內
	# 對 72px 半徑無實質影響）。
	for n in npc_list:
		var node := Node2D.new()
		node.position = Vector2(float(n["x"]) * TS + 32.0, float(n["y"]) * TS + 48.0)
		if n.has("pos") and n["pos"] is Vector2:
			node.position = n["pos"]
		var shadow_width := int(n.get("shadow_width", 0))
		if shadow_width > 0:
			var shadow := Sprite2D.new()
			shadow.texture = _npc_shadow_texture(shadow_width)
			shadow.position = Vector2(0.0, -32.0)
			shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			node.add_child(shadow)
		var tex_path := "%s/%s_%s_0.png" % [CHAR_DIR, str(n["sprite"]), str(n.get("face", "Down"))]
		if ResourceLoader.exists(tex_path):
			var spr := Sprite2D.new()
			spr.texture = load(tex_path)
			spr.position = Vector2(0.0, -32.0)
			node.add_child(spr)
		else:
			_missing_textures += 1
		$YSort.add_child(node)
		var home := node.position
		var stroll := Stroll.new(home, STROLL_SPEED, func() -> Vector2: return home + Vector2.from_angle(randf() * TAU) * STROLL_RADIUS * sqrt(randf()), _stroll_clear)
		_npc_nodes.append({"id": str(n["id"]), "node": node, "stroll": stroll, "goal": null, "look": null, "when": str(n.get("when", "")), "still": bool(n.get("still", false))})
		node.visible = QuestLog.ok(str(n.get("when", "")))


func _update_npcs(delta: float) -> void:
	for e in _npc_nodes:
		var node: Node2D = e["node"]
		if not DialogueSystem.is_busy():   # 過場中不變，免得人在眼前消失
			node.visible = QuestLog.ok(e["when"])
		if e["goal"] != null:
			_step_actor(e, delta)
			e["stroll"].halt(node.position)
			continue
		if e["still"]:
			continue
		e["stroll"].tick(delta, world_state.lock or node.position.distance_to(_player.global_position) < TALK_RADIUS)
		node.position = e["stroll"].at


## 用玩家的碰撞外形試走；目的地不可靠近門口（對話優先於進屋，會擋住門）。
func _stroll_clear(from: Vector2, to: Vector2) -> bool:
	for d in door_list:
		if d.has("entry_pos") and Geometry2D.get_closest_point_to_segment(d["entry_pos"], from, to).distance_to(d["entry_pos"]) <= TALK_RADIUS + float(d.get("entry_radius", 22.0)):
			return false
	var shape: CollisionShape2D = _player.get_node("Shape")
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = shape.shape
	q.transform = Transform2D(0.0, from + shape.position)
	q.motion = to - from
	q.collision_mask = _player.collision_mask
	q.exclude = [_player.get_rid()]
	return get_world_2d().direct_space_state.cast_motion(q)[0] >= 1.0


# =========================================================================
# 過場走位與帶路
# =========================================================================

const ACTOR_SPEED := 110.0
const LEAD_SPEED := 150.0
const LEAD_WAIT := 170.0     ## 玩家落後超過這個距離，帶路的人停下來等
const LEAD_RESUME := 95.0


## CutsceneLine.stage，一行一個動作。名字＝player、npc_list 的 id，或角色圖名（臨時上場）：
##   「alan at 585 660」放到該處　「alan walk 300 650」走過去　「alan face player」「alan face 300 650」面向
##   「alan slide 300 650」被逼退、後退：移動但不轉身　「marin lie」倒在地上
##   隊員、地圖上的事件魔物（NecroField 等）點名後由過場接手，位置從「at」或原處開始；
##   沒有 3D 角色圖的魔物用戰鬥圖上場，同種多隻在名字後加數字：「skeleton1 at 560 350」
##   「alan hide」離場　「player walk 300 650 60」路德可以指定走路速度（px/s）
##   「view 鏡位 秒數」換鏡頭或光線（各 3D 場景的 view()，例：loft_3d.gd 的 SHOTS、map_3d.gd 的 dim）
func _on_cut_line(_speaker: String, _text: String) -> void:
	var line := DialogueSystem.current_cutscene_line()
	if line == null:
		return
	_finish_walks()
	for cmd in line.stage:
		_run_stage(cmd)


func _run_stage(cmd: String) -> void:
	var w := cmd.split(" ", false)
	var who := w[0]
	if who == "view":
		$View3D.view(w[1], float(w[2]) if w.size() > 2 else 0.0)
		return
	var to := Vector2(float(w[2]), float(w[3])) if w.size() >= 4 else (_spot_of(w[2]) if w.size() == 3 else Vector2.ZERO)
	if who == "player":
		match w[1]:
			"at": _player.global_position = to
			"walk": _player.walk_to(to, float(w[4]) if w.size() > 4 else 0.0)
			"face": player_look = to
		return
	var a := _actor(who)
	match w[1]:
		"at":
			a["node"].position = to
			a["node"].visible = true
			a["goal"] = null
			if a.has("stroll"):
				a["stroll"].halt(to)
		"walk", "slide":
			a["goal"] = to
			a["slide"] = w[1] == "slide"
			if not a["slide"]:
				a["look"] = null
		"lie":
			a["lie"] = true
		"face":
			a["look"] = to
		"hide":
			a["node"].visible = false


func _spot_of(who: String) -> Vector2:
	return _player.global_position if who == "player" else _actor(who)["node"].position


func _actor(who: String) -> Dictionary:
	for e in _npc_nodes:
		if e["id"] == who:
			return e
	if not actors.has(who):
		var node := Node2D.new()
		$YSort.add_child(node)
		actors[who] = {"id": who, "node": node, "goal": null, "look": null}
		var field := find_child(who.to_pascal_case() + "Field", true, false) as Sprite2D
		if field != null and field.visible:
			node.position = field.global_position
			field.visible = false
	return actors[who]


func _step_actor(a: Dictionary, delta: float, speed := ACTOR_SPEED) -> void:
	if a["goal"] == null:
		return
	a["node"].position = a["node"].position.move_toward(a["goal"], speed * delta)
	if a["node"].position == a["goal"]:
		a["goal"] = null


## 玩家按得比走位快：直接到位，下一句的站位才對。
func _finish_walks() -> void:
	for a: Dictionary in _npc_nodes + actors.values():
		if a["goal"] != null:
			a["node"].position = a["goal"]
			a["goal"] = null
			if a.has("stroll"):
				a["stroll"].halt(a["node"].position)
	_player.finish_walk()


func _on_cut_stage_ended(_cut_id: String) -> void:
	_finish_walks()
	player_look = null
	for e in _npc_nodes:
		e["look"] = null
	for who in actors.keys():
		if not is_same(actors[who], _lead):
			_drop_actor(who)


func _drop_actor(who: String) -> void:
	actors[who]["node"].queue_free()
	actors.erase(who)


func is_led() -> bool:
	return not lead_walk.is_empty() and lead_walk["when"].all(QuestLog.ok)


func _update_lead(delta: float) -> void:
	if DialogueSystem.is_busy():
		return
	if not is_led():
		if not _lead.is_empty():
			_drop_actor(_lead["id"])
			_lead = {}
		return
	var path: PackedVector2Array = lead_walk["path"]
	var me := _player.global_position
	if _lead.is_empty():
		# 從離玩家最近的路徑點接著走（讀檔時不會從頭來）
		var near := 0
		for i in path.size():
			if path[i].distance_to(me) < path[near].distance_to(me):
				near = i
		_lead = _actor(lead_walk["actor"])
		_lead.merge({"at": near, "waiting": false}, true)
		_lead["node"].position = path[near]
	if world_state.lock or _lead["at"] >= path.size():
		return
	var gap: float = _lead["node"].position.distance_to(me)
	_lead["waiting"] = gap > (LEAD_RESUME if _lead["waiting"] else LEAD_WAIT)
	if _lead["waiting"]:
		_lead["look"] = me if lead_walk.get("glance", true) else null
		return
	_lead["look"] = null
	_lead["node"].position = _lead["node"].position.move_toward(path[_lead["at"]], LEAD_SPEED * delta)
	if _lead["node"].position == path[_lead["at"]]:
		_lead["at"] += 1
		if _lead["at"] == path.size() and not lead_walk.get("glance", true):
			_lead["node"].visible = false


func _npc_shadow_texture(width: int) -> Texture2D:
	width = clampi(width, 8, 48)
	if _npc_shadow_textures.has(width):
		return _npc_shadow_textures[width]
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var radius_x := float(width) / 2.0
	var radius_y := 4.0
	for y in range(57, 64):
		for x in range(7, 56):
			var nx := (float(x) - 31.0) / radius_x
			var ny := (float(y) - 60.0) / radius_y
			var distance := nx * nx + ny * ny
			if distance <= 1.0:
				var alpha := 13.0 + (127.0 - 13.0) * pow(1.0 - distance, 1.35)
				image.set_pixel(x, y, Color(58.0 / 255.0, 52.0 / 255.0, 44.0 / 255.0, alpha / 255.0))
	var texture := ImageTexture.create_from_image(image)
	_npc_shadow_textures[width] = texture
	return texture


func _spawn_chests() -> void:
	for c in chest_list:
		var cid := str(c["id"])
		var tx := int(c["tx"])
		var ty := int(c["ty"])
		var opened: bool = GameState.chest_is_opened(cid)
		var node := _add_base_sprite(_chest_tex(opened), float(tx * TS), float(ty * TS))
		var spr: Sprite2D = null
		if node != null and node.get_child_count() > 0:
			spr = node.get_child(0)
		_chest_nodes.append({"id": cid, "tx": tx, "ty": ty, "sprite": spr})


func _chest_tex(opened: bool) -> String:
	return "res://assets/props/chest_opened.png" if opened else "res://assets/props/chest_closed.png"


func _build_char_frames(sprite_names: Array, prefix_with_name: bool) -> SpriteFrames:
	# 動畫命名對齊 GDevelop char_anims()/follower_anims()（build_cq2.py L494-509）：
	# 玩家＝"WalkDown"/"IdleDown"…；跟隨者＝"marin_WalkDown"/"alan_IdleDown"…。
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	var any := false
	for cn in sprite_names:
		for dn in ["Down", "Left", "Right", "Up"]:
			var idle_path := "%s/%s_%s_0.png" % [CHAR_DIR, cn, dn]
			if not ResourceLoader.exists(idle_path):
				_missing_textures += 1
				continue
			any = true
			var pre := "%s_" % cn if prefix_with_name else ""
			var idle_name := "%sIdle%s" % [pre, dn]
			frames.add_animation(idle_name)
			frames.set_animation_loop(idle_name, false)
			frames.add_frame(idle_name, load(idle_path))
			var walk_name := "%sWalk%s" % [pre, dn]
			frames.add_animation(walk_name)
			frames.set_animation_speed(walk_name, WALK_FPS)
			for i in range(1, 9):
				var fp := "%s/%s_%s_%d.png" % [CHAR_DIR, cn, dn, i]
				if ResourceLoader.exists(fp):
					frames.add_frame(walk_name, load(fp))
	return frames if any else null


## 走在最前面的是**隊伍第一位**（`GameState.party[0]`），不是永遠的路德——小節 3 進礦山時隊伍是
## 「亞倫→路德」，該由老手亞倫帶路（John 2026-07-30）。玩家仍操控這個領頭節點，路德變成跟隨者。
func _leader_sprite() -> String:
	var party: Array = GameState.party
	if not party.is_empty() and typeof(party[0]) == TYPE_DICTIONARY:
		var s := String(party[0].get("sprite", ""))
		if s != "" and ResourceLoader.exists("%s/%s_Down_0.png" % [CHAR_DIR, s]):
			return s
	return "ludo"


func _setup_player_visual() -> void:
	var leader := _leader_sprite()
	var frames := _build_char_frames([leader], false)
	if frames == null:
		return
	_leader_current = leader
	var sprite_scale: float = _sprite_scale_for(leader)
	_player_anim = AnimatedSprite2D.new()
	_player_anim.sprite_frames = frames
	_player_anim.scale = Vector2(sprite_scale, sprite_scale)
	_player_anim.position = _feet_offset_for(leader) * sprite_scale
	_player_anim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_player.add_child(_player_anim)
	if frames.has_animation("IdleDown"):
		_player_anim.play("IdleDown")


## 過場可能中途更換隊伍（例：s3_mine_in 亞倫入隊改當領隊）。領頭行走圖只在 _ready() 建一次，
## 不刷新會出現「領頭還是路德＋跟隨位又一個路德」的雙路德，直到下一次場景重載（如打完一場仗）
## 才恢復——所以過場結束時偵測領隊變更、原地重建領頭視覺（跟隨者本來就逐幀讀隊伍，不用動）。
func _on_cutscene_ended_refresh_leader(_cut_id: String) -> void:
	if _leader_sprite() == _leader_current:
		return
	if _player_anim != null:
		_player_anim.queue_free()
		_player_anim = null
	_setup_player_visual()


## 行走圖尺度／貼腳偏移（領頭與跟隨者共用同一套規則）：路德與亞倫是終版 64px cell；
## 瑪琳仍是過渡期 96px walk，要縮 2/3 對回地圖尺度。非像素 walk 的舊 LPC 圖走 SPRITE_FEET_OFFSET。
func _sprite_scale_for(sprite_name: String) -> float:
	return PLAYER_SPRITE_SCALE if sprite_name == "marin" else LUDO_SPRITE_SCALE


func _feet_offset_for(sprite_name: String) -> Vector2:
	return PIXEL_WALK_FEET_OFFSET if PIXEL_WALK_SPRITES.has(sprite_name) else SPRITE_FEET_OFFSET


func _setup_followers() -> void:
	var frames := _build_char_frames(FOLLOWER_SPRITES, true)
	for _i in range(3):
		var node := Node2D.new()
		node.visible = false
		var anim: AnimatedSprite2D = null
		if frames != null:
			anim = AnimatedSprite2D.new()
			anim.sprite_frames = frames
			anim.scale = Vector2(PLAYER_SPRITE_SCALE, PLAYER_SPRITE_SCALE)
			anim.position = SPRITE_FEET_OFFSET * PLAYER_SPRITE_SCALE
			anim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			node.add_child(anim)
		$YSort.add_child(node)
		_followers.append({"node": node, "anim": anim})


func _setup_camera_limits() -> void:
	var cam: Camera2D = $YSort/Player/Camera2D
	cam.zoom = Vector2(camera_zoom, camera_zoom)   # 室外拉近（見 camera_zoom export）
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = map_w * TS
	cam.limit_bottom = map_h * TS


func _update_player_anim(walking: bool) -> void:
	if _player_anim == null:
		return
	var anim_name := ("Walk" if walking else "Idle") + _player.facing
	if _player_anim.sprite_frames.has_animation(anim_name) and _player_anim.animation != anim_name:
		_player_anim.play(anim_name)


func _update_followers(walking: bool) -> void:
	# 對應 WORLD_JS L2280-2295：party[1..3] 中 sprite 在白名單者依 trail 取樣點排隊。
	var party: Array = GameState.party
	var fi := 0
	for i in range(1, mini(party.size(), 4)):
		if fi >= _followers.size():
			break
		var mem = party[i]
		if typeof(mem) != TYPE_DICTIONARY:
			continue
		var spr_name := str(mem.get("sprite", ""))
		if not FOLLOWER_SPRITES.has(spr_name):
			continue
		var pt = _trail.sample_follower(i)
		if pt == null:
			continue
		var f: Dictionary = _followers[fi]
		fi += 1
		var node: Node2D = f["node"]
		node.visible = true
		node.position = pt["pos"]
		var anim: AnimatedSprite2D = f["anim"]
		if anim != null:
			var sprite_scale := _sprite_scale_for(spr_name)
			anim.scale = Vector2(sprite_scale, sprite_scale)
			anim.position = _feet_offset_for(spr_name) * sprite_scale
			var anim_name := "%s_%s%s" % [spr_name, "Walk" if walking else "Idle", pt["facing"]]
			if anim.sprite_frames.has_animation(anim_name) and anim.animation != anim_name:
				anim.play(anim_name)
	for j in range(fi, _followers.size()):
		(_followers[j]["node"] as Node2D).visible = false


# =========================================================================
# Zones（MOD-B 節點）接線
# =========================================================================

func _wire_zones() -> void:
	for z in $Zones.get_children():
		if z is ExitZone:
			world_state.register_gated_zone(z)
			z.exit_denied.connect(_show_prompt)
		elif z is TriggerZone:
			world_state.register_gated_zone(z)
			z.cutscene_requested.connect(_on_trigger_cutscene)
			z.message_requested.connect(_show_prompt)
		elif z is PickupZone:
			world_state.register_gated_zone(z)
			z.picked_up.connect(_on_picked_up)
			_pickup_zones.append(z)
			_attach_zone_sprite(z)
		elif z is BossMark:
			_attach_zone_sprite(z)


## Pickup/BossMark 的視覺貼圖：由生成器寫在節點 metadata（tex/w/h），這裡掛成 zone 的子節點，
## 跟著 zone 腳本自己的 visible 開關一起顯示/隱藏。
func _attach_zone_sprite(z: Node2D) -> void:
	# 場景檔已手掛可見 Sprite2D（供設計員在編輯器擺位）→ 不再 runtime 疊一張，避免雙圖。
	for c in z.get_children():
		if c is Sprite2D:
			return
	if not z.has_meta("tex"):
		return
	var tex_path := str(z.get_meta("tex"))
	if not ResourceLoader.exists(tex_path):
		_missing_textures += 1
		return
	var tex: Texture2D = load(tex_path)
	if tex == null:
		_missing_textures += 1
		return
	var spr := Sprite2D.new()
	spr.texture = tex
	var w := float(z.get_meta("w", 0.0))
	var h := float(z.get_meta("h", 0.0))
	if w > 0.0 and h > 0.0:
		spr.scale = Vector2(w / float(tex.get_width()), h / float(tex.get_height()))
	z.add_child(spr)


func _on_trigger_cutscene(cut_id: String) -> void:
	DialogueSystem.play_cutscene(cut_id)


func _on_picked_up(msg: String, _sfx_name: String) -> void:
	if msg != "":
		_show_prompt(msg)
	# sfx：尚無音訊 autoload，暫略（見檔頭「本次範圍外」）。


# =========================================================================
# 進場交握（scene_router.gd 檔頭「場景端交握約定」）
# =========================================================================

## 掛載選單與完整 HUD（隊伍血條/金幣/目標/[M]選單提示）。以程式建立而非 .tscn ext_resource，
## 見 `_menu`/`_hud_full` 欄位註解。世界的 `$HUD/Prompt`（互動提示）是另一個節點，兩者互不影響。
func _setup_ui() -> void:
	# 對話框：舊 tile 場景與 town 是在 .tscn 裡 instance 的；塊 C 生成的手繪場景只放遊戲內容節點，
	# 缺這個就會「過場一觸發就整個卡死」——DialogueSystem 進 busy 鎖住移動，但沒有節點畫出對話、
	# 也沒有節點呼叫 advance()（推進輸入在 dialogue_box.gd 的 _unhandled_input），玩家永遠解不開。
	# 2026-07-28 EFG 熊過場踩到。已有 DialogueBox 的場景不重複掛。
	if get_node_or_null("DialogueBox") == null \
			and ResourceLoader.exists("res://scenes/ui/dialogue_box.tscn"):
		var dlg: Node = load("res://scenes/ui/dialogue_box.tscn").instantiate()
		dlg.name = "DialogueBox"
		add_child(dlg)
	if ResourceLoader.exists("res://scenes/ui/menu_root.tscn"):
		var menu: Node = load("res://scenes/ui/menu_root.tscn").instantiate()
		menu.name = "MenuRootRuntime"
		add_child(menu)
		if menu.has_method("set_scene_id"):
			menu.set_scene_id(scene_id)
		_menu = menu
	if ResourceLoader.exists("res://scenes/ui/hud.tscn"):
		var hud: Node = load("res://scenes/ui/hud.tscn").instantiate()
		hud.name = "HudFull"
		add_child(hud)
		if hud.has_method("set_scene_id"):
			hud.set_scene_id(scene_id)
		_hud_full = hud
	# 室內 overlay：進屋時顯示室內大圖＋主人立繪＋指令選單。leave 訊號回頭讓本控制器重定位玩家並退出。
	if ResourceLoader.exists("res://scenes/ui/interior.tscn"):
		var interior: Node = load("res://scenes/ui/interior.tscn").instantiate()
		interior.name = "InteriorRuntime"
		add_child(interior)
		if interior.has_signal("leave_requested"):
			interior.leave_requested.connect(_exit_building)
		_interior = interior
	# 商店 UI：室內「交易」指令會發 DialogueSystem.shop_requested，shop.tscn 自行監聽開店。
	# 之前從未掛載（POC 進不了屋、談不到主人），這裡補上；無門場景掛了也不會被觸發。
	if ResourceLoader.exists("res://scenes/ui/shop.tscn"):
		var shop: Node = load("res://scenes/ui/shop.tscn").instantiate()
		shop.name = "ShopRuntime"
		add_child(shop)


## SaveManager 零參數存檔時取用。室內時玩家已被 _enter_building() 移到門外，直接用當下座標即可。
func get_save_location() -> Dictionary:
	return {"scene": scene_id, "x": _player.global_position.x, "y": _player.global_position.y}


## 選單的手動存檔可不可用：會隨機遇敵的地圖（迷宮）不行。自動存檔不受此限，否則 App 被系統關掉時，
## 離開城鎮後的進度會全部消失。
func can_manual_save() -> bool:
	return enc_group == ""


func _apply_entry_state() -> void:
	var res: String = GameState.result
	if SceneRouter.should_use_return_position():
		_player.global_position = Vector2(GameState.return_x, GameState.return_y)
	else:
		var spn: String = GameState.spawn
		if spn != "" and spawns.has(spn):
			_player.global_position = spawns[spn]
	# 戰後劇情推進（對應 build_cq2.py L1435-1439；once 閘門由 play_cutscene 內建檢查）
	var fought: EncounterDef = ContentDB.get_encounter(GameState.encounter)
	if res == "story":
		if fought != null and fought.story_cut != "":
			DialogueSystem.play_cutscene(fought.story_cut)
	elif res == "win":
		if fought != null and fought.win_cut != "":
			DialogueSystem.play_cutscene(fought.win_cut)
	elif res == "lose":
		_heal_all_party()
		DialogueSystem.play_defeat_narration()
	# 約定第 2 點：讀取完成後清空暫態欄位
	GameState.spawn = ""
	GameState.result = ""


func _play_enter_cutscenes() -> void:
	# CFG.cutOnEnter（build_cq2.py L1442-1448）：step 精確比對（未設 step＝不限），once 閘門由
	# DialogueSystem.play_cutscene() 統一檢查。
	for c in cut_on_enter:
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var ok_step: bool = (not c.has("step")) or GameState.flag_get("ch1_step") == int(c["step"])
		if ok_step:
			DialogueSystem.play_cutscene(str(c["cut"]))
	if _approach_battle_pending():
		_on_approach_cut_ended(String(approach_battle["cut"]))


## 對應 healAll()（build_cq2.py L1375）＋ dialogue_system.gd `_heal_all()` 的同款已知限制：
## 不重算衍生屬性（MOD-F 職責），只信任既有 maxhp/maxmp 欄位。
func _heal_all_party() -> void:
	for m in GameState.party:
		if typeof(m) != TYPE_DICTIONARY:
			continue
		if m.has("maxhp"):
			m["hp"] = m["maxhp"]
		if m.has("maxmp"):
			m["mp"] = m["maxmp"]


# =========================================================================
# 隨機遭遇（MOD-G）
# =========================================================================

func _setup_encounter_tracker() -> void:
	if enc_group == "":
		return
	_tracker = EncounterTracker.new()
	_tracker.player = _player
	_tracker.world_state = world_state
	_tracker.return_scene_id = scene_id
	_tracker.encounter_id = _resolve_encounter_group()
	_tracker.is_on_encounter_terrain = _is_enc_at
	add_child(_tracker)


## 對應 build_cq2.py L2341 `CFG.encGroup==="mine_step0"?(f.step===0?"tutorial":"mine"):CFG.encGroup`。
func _resolve_encounter_group() -> String:
	if enc_group == "mine_step0":
		return "tutorial" if GameState.flag_get("ch1_step") == 0 else "mine"
	return enc_group


## encounter_tracker.gd 檔頭「ENC 地形判定介面」接法 (b)：CFG.ENC 字串陣列逐字元查表。
func _is_enc_at(pos: Vector2) -> bool:
	if is_led():
		return false   # 有人帶路的路段不遇敵
	var tx := int(pos.x / TS)
	var ty := int(pos.y / TS)
	if ty < 0 or ty >= enc_rows.size() or tx < 0 or tx >= enc_rows[ty].length():
		return false
	return enc_rows[ty][tx] == "1"


# =========================================================================
# 過場的 battle/transfer side-effect（DialogueSystem 發訊號，場景補上場景端資訊）
# =========================================================================

func _on_cut_battle(encounter_id: String) -> void:
	SceneRouter.start_battle(
		encounter_id, scene_id, _player.global_position.x, _player.global_position.y
	)


## approach_battle 演出接線（見 approach_battle export）：依 once 旗標決定事件美術(actor)顯示、
## 掛 cutscene_ended 監聽，等觸發過場播完再自動走位開戰。
func _wire_approach_battle() -> void:
	if approach_battle.is_empty():
		return
	var actor_name := String(approach_battle.get("actor", ""))
	if actor_name != "":
		var actor := get_node_or_null(actor_name)
		if actor != null:
			var once := String(approach_battle.get("once", ""))
			actor.visible = once == "" or GameState.flag_get(once) == 0 or _approach_battle_pending()
	DialogueSystem.cutscene_ended.connect(_on_approach_cut_ended)


## 獨白已播完、但定點戰還沒打完（中途關遊戲再讀檔）→ 進場時要直接補打。
func _approach_battle_pending() -> bool:
	if approach_battle.is_empty() or DialogueSystem.is_busy():
		return false
	var enc: EncounterDef = ContentDB.get_encounter(String(approach_battle.get("encounter", "")))
	return (
		enc != null and DialogueSystem.is_cutscene_done(String(approach_battle.get("cut", "")))
		and not DialogueSystem.is_cutscene_done(enc.story_cut)
	)


## approach_battle 的觸發過場（獨白）播完 → 鎖輸入 → 自動走向定點 → 抵達即開定點戰。
func _on_approach_cut_ended(cut_id: String) -> void:
	if approach_battle.is_empty() or cut_id != String(approach_battle.get("cut", "")):
		return
	if world_state != null:
		world_state.lock = true
	var tx := float(approach_battle.get("x", _player.global_position.x))
	var ty := float(approach_battle.get("y", _player.global_position.y))
	_player.walk_to(Vector2(tx, ty))
	await _player.walk_finished
	SceneRouter.start_battle(String(approach_battle.get("encounter", "")), scene_id, tx, ty)


func _on_cut_transfer(to_scene: String, spawn_id: String) -> void:
	SceneRouter.go_to(to_scene, spawn_id)


# =========================================================================
# 互動（NPC 對話／寶箱）與提示列
# =========================================================================

func _update_interactions(delta: float) -> void:
	if _prompt_timer > 0.0:
		_prompt_timer -= delta
		if _prompt_timer <= 0.0:
			_clear_prompt()
	if not world_state.is_gate_open():
		_hide_prompt_button()   # 對話／過場中不讓觸控按鈕擋在畫面上
		if _prompt_timer <= 0.0:
			$HUD/Prompt.text = ""
		return
	# release gate：對話剛結束後，等 ui_accept 放開才解除，避免同一次按壓結束又立刻重開對話。
	if _accept_release_needed and not Input.is_action_pressed("ui_accept"):
		_accept_release_needed = false
	var near_npc := _find_near_npc()
	var near_chest := _find_near_chest()
	var near_pickup := _find_near_pickup()
	# 走到門口格「自動進屋」，不用按鍵（John 要求）。只認門口格本身（_find_near_door 判 pty==dty），
	# 離開時玩家被放到門下一格（dty+1），不落在門口格上 → 不會一出來就立刻重進。NPC/寶箱優先（保險，
	# 門口一般不會有戶外 NPC）。
	if near_npc == "" and near_chest.is_empty():
		var near_door := _find_near_door()
		if not near_door.is_empty():
			_enter_building(near_door)
			return
	if not _accept_release_needed and InputBridge.is_action_hit("ui_accept"):
		if _do_interact(near_npc, near_chest, near_pickup):
			return
	if _prompt_timer <= 0.0:
		var hint := ""
		if near_npc != "":
			hint = "對話"
		elif not near_chest.is_empty() or near_pickup != null:
			hint = "調查"
		_set_prompt_hint(hint)


## 互動的唯一入口：鍵盤 ui_accept 與觸控的 $HUD/PromptBtn 都走這裡（按鈕 signal 直接接本函式）。
func _try_interact() -> bool:
	if not world_state.is_gate_open():
		return false
	return _do_interact(_find_near_npc(), _find_near_chest(), _find_near_pickup())


func _do_interact(near_npc: String, near_chest: Dictionary, near_pickup: PickupZone) -> bool:
	if near_npc != "":
		DialogueSystem.open_npc_dialogue(near_npc)
		return true
	if not near_chest.is_empty():
		_open_chest(near_chest)
		return true
	if near_pickup != null:
		near_pickup.investigate()
		return true
	return false


## 互動提示的兩種樣子：鍵盤＝「空白鍵：調查」文字列；觸控＝右下角的可點按鈕（去掉按鍵名）。
func _set_prompt_hint(action_text: String) -> void:
	var touch: bool = TouchControls.is_active()
	$HUD/Prompt.text = "" if touch or action_text == "" else "空白鍵：" + action_text
	if not touch or action_text == "":
		_hide_prompt_button()
		return
	var btn := $HUD.get_node_or_null("PromptBtn") as Button
	if btn == null:
		return
	btn.text = action_text
	btn.position = TouchControls.action_center() - btn.size * 0.5
	btn.visible = true


func _hide_prompt_button() -> void:
	var btn := $HUD.get_node_or_null("PromptBtn") as Button
	if btn != null:
		btn.visible = false


## 清掉提示（文字列＋觸控按鈕）：轉場、進屋、對話開始等時機。
func _clear_prompt() -> void:
	$HUD/Prompt.text = ""
	_hide_prompt_button()


func _find_near_npc() -> String:
	# 對應 WORLD_JS L1712-1719；幾個人站得近時取最近的一個。
	var best := ""
	var best_d := TALK_RADIUS
	for e in _npc_nodes:
		var node: Node2D = e["node"]
		if not node.visible:
			continue
		var d := node.position.distance_to(_player.global_position)
		if d < best_d:
			best_d = d
			best = e["id"]
	return best


## 需要「調查」才撿得到的撿取點（`PickupZone.require_interact`）：取最近且在 INVESTIGATE_RADIUS 內的一個。
## 半徑比 TALK_RADIUS 小——鏡草有擋路體，玩家會貼著它站，不需要那麼寬的容許範圍。
func _find_near_pickup() -> PickupZone:
	var best: PickupZone = null
	var best_d := INVESTIGATE_RADIUS
	for z in _pickup_zones:
		if not z.can_investigate():
			continue
		var d := z.global_position.distance_to(_player.global_position)
		if d < best_d:
			best_d = d
			best = z
	return best


func _find_near_chest() -> Dictionary:
	# 對應 WORLD_JS L1738-1744：玩家腳點 tile 與寶箱 tile 的 Chebyshev 距離 <= 1。
	var ptx := int(_player.global_position.x / TS)
	var pty := int(_player.global_position.y / TS)
	for c in _chest_nodes:
		if GameState.chest_is_opened(c["id"]):
			continue
		if absi(ptx - int(c["tx"])) <= 1 and absi(pty - int(c["ty"])) <= 1:
			return c
	return {}


## 門偵測（自動進屋）：手繪圖優先使用 entry_pos 像素落點，避免門洞被舊 tile 座標綁住；
## 沒有 entry_pos 的舊場景才沿用「門內一格」tile 判定。Godot 玩家 origin＝腳點。
func _find_near_door() -> Dictionary:
	if door_list.is_empty():
		return {}
	var ptx := int(_player.global_position.x / TS)
	var pty := int(_player.global_position.y / TS)
	for d in door_list:
		if typeof(d) != TYPE_DICTIONARY:
			continue
		if d.has("entry_pos") and d["entry_pos"] is Vector2:
			var radius := float(d.get("entry_radius", 22.0))
			if _player.global_position.distance_to(d["entry_pos"]) <= radius:
				return d
			continue
		if ptx == int(d.get("tx", -999)) and pty == int(d.get("ty", -999)) - 1:
			return d
	return {}


## 進屋（對應 enterBuilding menu 路徑 L1588-1613）。玩家先移到門外一格中央（＝離開時位置＝室內存檔
## 座標，見 world_scene_state.get_save_position）——overlay 會遮住世界，此移動不影響視覺。世界層只切
## 狀態＋開 overlay；室內 UI/選單互動全在 interior.gd。
func _enter_building(door: Dictionary) -> void:
	if _interior == null:
		return
	world_state.enter_building(door)
	_player.global_position = _door_outside_pos(door)
	_player.facing = "Down"
	_clear_prompt()
	_interior.open(door)
	AudioManager.sfx("select.mp3")


## 離開（interior.leave_requested → 本函式；對應 exitBuilding L1631-1648）：還原狀態、把玩家放到門外一格。
func _exit_building() -> void:
	var door: Dictionary = world_state.exit_building()
	if door.has("tx") and door.has("ty"):
		_player.global_position = _door_outside_pos(door)
		_player.facing = "Down"
	if _interior != null:
		_interior.close()
	AudioManager.sfx("return.mp3")
	_accept_release_needed = true   # 選「離開」那次 ui_accept 不要立刻又觸發進屋


## 門外一格中央的腳點座標（對應 build_cq2.py exitBuilding L1644-1645 換算到 Godot 腳點 origin）。
func _door_outside_pos(door: Dictionary) -> Vector2:
	if door.has("outside_pos") and door["outside_pos"] is Vector2:
		return door["outside_pos"]
	return Vector2((int(door["tx"]) + 0.5) * TS, (int(door["ty"]) + 1.5) * TS)


## 對應 openChest()（build_cq2.py L1608-1618）＋ grantChestLoot()/chestLootDesc()（L1590-1607）。
func _open_chest(c: Dictionary) -> void:
	var cid: String = c["id"]
	if not GameState.chest_mark_opened(cid):
		return
	var chest_def: ChestDef = ContentDB.get_chest(cid)
	var parts: Array[String] = []
	if chest_def != null:
		for l in chest_def.loot:
			if typeof(l) != TYPE_DICTIONARY:
				continue
			match str(l.get("type", "")):
				"gold":
					var amount := int(l.get("amount", 0))
					GameState.gold += amount
					parts.append("%d 金幣" % amount)
				"item":
					var iid := str(l.get("id", ""))
					var n := int(l.get("count", 1))
					GameState.inv_add(iid, n)
					var item_def: ItemDef = ContentDB.get_item(iid)
					var nm := item_def.display_name if item_def != null else iid
					parts.append(nm + ("×%d" % n if n > 1 else ""))
				"eq":
					var eid := str(l.get("id", ""))
					GameState.eq_inv.append(eid)
					var eq_def: EquipmentDef = ContentDB.get_equipment(eid)
					parts.append(eq_def.display_name if eq_def != null else eid)
	if c["sprite"] != null and ResourceLoader.exists(_chest_tex(true)):
		(c["sprite"] as Sprite2D).texture = load(_chest_tex(true))
	DialogueSystem.show_message("寶箱", PackedStringArray(["打開了寶箱！獲得 %s。" % "、".join(parts)]))
	SaveManager.save_game()


func _show_prompt(msg: String) -> void:
	$HUD/Prompt.text = msg
	_prompt_timer = PROMPT_SECONDS
