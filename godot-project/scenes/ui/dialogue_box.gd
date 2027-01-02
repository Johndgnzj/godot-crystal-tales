extends CanvasLayer
## dialogue_box.tscn 的控制腳本 —— 對話框 UI。
##
## 由 MOD-A 建立的最簡陋堪用版，MOD-D 在此做「視覺換裝」：套用 ui_theme（統一面板底/accent 青名字）、
## 加上底部面板框與推進指示符（▽）。**對外契約完全不變**（見 TASKS/04_選單UI.md 開工前說明）：
## - 場景路徑維持 res://scenes/ui/dialogue_box.tscn（world_scene.tscn/MOD-H 以 instance 引用）。
## - 根節點仍是 CanvasLayer。
## - 仍純粹訂閱 DialogueSystem 的既有 signal（dialogue_started/line_changed/ended、
##   cutscene_started/line_changed/ended）來更新畫面，不碰 DialogueSystem 內部狀態、不改其介面。
## 只有內部節點結構與視覺換新（MOD-A 檔頭與 01_對話劇情.md 都明示 MOD-D 可直接重做節點結構）。
##
## 推進輸入維持 event 驅動（ui_accept＋滑鼠左鍵＋觸控點按），涵蓋 InputBridge 沒有處理的滑鼠/觸控點按；
## 對話推進在 GDevelop 版本來就吃「點畫面任一處」，故保留 _unhandled_input 事件式判斷。

@onready var _box: Control = $Box
@onready var _portrait: Control = $Box/Portrait      # 左右兩個立繪位置的容器
@onready var _speaker_label: Label = $Box/SpeakerLabel
@onready var _text_label: Label = $Box/TextLabel
# 事件演出（docs/design/事件演出規格.md）：全螢幕事件 CG（畫在對話框下）＋黑幕時間字卡（蓋住一切）
@onready var _cg: TextureRect = $Box/Cg
@onready var _timecard: ColorRect = $Box/Timecard
@onready var _timecard_label: Label = $Box/Timecard/TimecardLabel
@onready var _slots: Array[TextureRect] = [$Box/Portrait/Left, $Box/Portrait/Right]
var _who: Array[String] = ["", ""]   # 左右各站著誰（立繪 id）
var _spoke: Array[int] = [0, 0]      # 各自最後一次開口的順序
var _turn := 0
var _side := {}                      # 這段對話中每個人固定站的邊，換人時不左右跳
var _live: LivingPortrait            # 正在說話的會動立繪
var _lives := {}                     # 這個場景用過的會動立繪，換回同一人時不重建

# 立繪幾何（1280x720）：所有人同一個比例尺、站在同一條看不見的地面上，照身高呈現高矮（PortraitMap.BODY）。
# 左右各一個位置，容器裁在對話框上緣；有事件 CG 時整組縮小，免得蓋住 CG。
const PORTRAIT_CM := 5.3             # 1 公分畫幾像素
const PORTRAIT_FLOOR_Y := 1010.0
const PORTRAIT_CG_SCALE := 0.64
const PORTRAIT_X := 62.0             # 離左右邊緣的距離；對齊對話框
const PORTRAIT_DIM := Color(0.5, 0.5, 0.56)
const PORTRAIT_BOX_Y := 540.0        # 對話框上緣
const DAWN := Color(1.55, 1.38, 1.12)
const TIMECARD_HOLD := 1.8       ## 字卡沒指定 hold 時的最短停留

var _hold := 0.0                 ## 還要幾秒才能按下一句
var _auto := false               ## 停留結束後自動往下（無聲停頓、指定了 hold 的字卡）
var _box_fade: Tween = null
var _cg_fade: Tween = null


func _ready() -> void:
	_box.visible = false
	_speaker_label.add_theme_color_override("font_color", _box.get_theme_color("accent", "CQ"))
	DialogueSystem.dialogue_started.connect(_on_started)
	DialogueSystem.dialogue_line_changed.connect(_on_line_changed)
	DialogueSystem.dialogue_ended.connect(_on_ended)
	DialogueSystem.cutscene_started.connect(_on_cutscene_started)
	DialogueSystem.cutscene_line_changed.connect(_on_line_changed)
	DialogueSystem.cutscene_ended.connect(_on_cutscene_ended)


func _process(delta: float) -> void:
	if _hold <= 0.0:
		return
	_hold -= delta
	if _hold <= 0.0 and _auto and DialogueSystem.is_in_cutscene():
		DialogueSystem.advance()


func _unhandled_input(event: InputEvent) -> void:
	if not DialogueSystem.is_busy():
		return
	var confirm := false
	if event.is_action_pressed("ui_accept"):
		confirm = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:   # 觸控會另外模擬一次滑鼠，兩個都算會一次跳兩句
		confirm = true
	elif event is InputEventScreenTouch and event.pressed:
		confirm = true
	if confirm:
		if _hold <= 0.0:
			DialogueSystem.advance()
		# advance() 可能觸發轉場（過場的 transfer 欄位），本節點會連同舊場景一起被移出樹，
		# 這時 get_viewport() 是 null——不能無條件呼叫。
		var vp := get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _stop(t: Tween) -> void:
	if t != null:
		t.kill()


func _on_started(_npc_id: String, _entry: DialogueEntry) -> void:
	_clear_portraits()
	_stop(_box_fade)
	_box.modulate.a = 1.0
	_box.visible = true


func _on_cutscene_started(_cut_id: String) -> void:
	_clear_portraits()
	_box.visible = true
	# 0.3 秒淡入；第一行就是黑畫面時不淡，免得場景先露出來
	var first := DialogueSystem.current_cutscene_line()
	var dark := first != null and (first.style == "timecard" or first.image == "black")
	_stop(_box_fade)
	_box.modulate.a = 1.0 if dark else 0.0
	if not dark:
		_box_fade = create_tween()
		_box_fade.tween_property(_box, "modulate:a", 1.0, 0.3)
	_speaker_label.visible = false  # 過場旁白（speaker==""）常見，line_changed 會再依內容切回顯示
	_timecard.visible = false
	_stop(_cg_fade)
	_cg.visible = false             # CG 只活在單一過場內，開場先重置


func _on_line_changed(speaker: String, text: String) -> void:
	_speaker_label.visible = speaker != ""
	_speaker_label.text = speaker
	_text_label.text = text
	_set_portrait(speaker)
	if _live:
		var line := DialogueSystem.current_cutscene_line()
		_live.set_face(line.face if line else "")
		_live.talk(text)
	_apply_cutscene_visual()


## 事件演出（docs/design/事件演出規格.md）：讀當前過場行的 image/style。
## NPC 對話（DLG）沒有這兩欄，current_cutscene_line() 回 null → 只確保字卡收起。
func _apply_cutscene_visual() -> void:
	var line: CutsceneLine = DialogueSystem.current_cutscene_line()
	_hold = 0.0
	_auto = false
	_show_panel(true)
	if line == null:
		_timecard.visible = false
		return
	_hold = line.hold
	if line.text == "":
		_auto = true
		_show_panel(false)
	if line.style == "timecard":
		_timecard_label.text = line.text
		_timecard.visible = true
		_portrait.visible = false
		_auto = line.hold > 0.0
		if not _auto:
			_hold = TIMECARD_HOLD
	else:
		_timecard.visible = false
		if line.style in ["scene", "dawn"]:
			_portrait.visible = false
	if line.image == "none":
		_hide_cg()
	elif line.image == "black":
		_stop(_cg_fade)
		_cg.texture = GradientTexture2D.new()
		_cg.texture.gradient = Gradient.new()
		_cg.texture.gradient.colors = PackedColorArray([Color.BLACK, Color.BLACK])
		_cg.modulate.a = 1.0
		_cg.visible = true
	elif line.image != "":
		_show_cg(line.image)
	if line.style == "dawn":            # 天亮：這一行的停留時間內，CG 由夜色慢慢轉成晨光
		_stop(_cg_fade)
		_cg_fade = create_tween()
		_cg_fade.tween_property(_cg, "modulate", DAWN, line.hold)
	if _cg.visible and _cg.texture is GradientTexture2D:
		_portrait.visible = false   # 黑幕中只聽見聲音，不顯示立繪


func _show_panel(on: bool) -> void:
	$Box/Frame.visible = on
	$Box/Accent.visible = on
	_text_label.visible = on


func _show_cg(path: String) -> void:
	if not ResourceLoader.exists(path):
		push_warning("dialogue_box: 找不到事件 CG %s，略過" % path)
		return
	var tex := load(path) as Texture2D
	if tex == null:
		push_warning("dialogue_box: 事件 CG 載入失敗 %s，略過" % path)
		return
	_cg.texture = tex
	if not _cg.visible:
		_cg.visible = true
		_cg.modulate = Color(Color.WHITE, 0.0)
		_stop(_cg_fade)
		_cg_fade = create_tween()
		_cg_fade.tween_property(_cg, "modulate:a", 1.0, 0.5)   # 首張淡入（規格 B 層）
	else:
		_cg.modulate = Color.WHITE                        # 同過場換圖＝直接切


func _hide_cg() -> void:
	if not _cg.visible:
		return
	_stop(_cg_fade)
	_cg_fade = create_tween()
	_cg_fade.tween_property(_cg, "modulate:a", 0.0, 0.3)
	_cg_fade.tween_callback(func() -> void: _cg.visible = false)


## 立繪站位（2027-01-01 John：「一左一右，如果有第三人那也是一樣一左一右，讓有對白的人保留出現」）：
## 路德在左、對方在右；開過口的人留在畫面上，沒在說話的變暗；第三人開口時換掉最久沒說話的那位，
## 同一段對話裡每個人固定站同一邊。
## 對照走 PortraitMap（顯示名→立繪 id）；旁白、沒有立繪的人說話時兩邊都變暗。
func _set_portrait(speaker: String) -> void:
	_live = null
	# 立繪＋選單式室內：室內已有右下角的大型主人立繪（interior.gd），對話框不再重複顯示
	# （對應 build_cq2.py setFace L1414：intMode==="menu" 時 hide DlgArt）。
	var interior := get_tree().get_first_node_in_group("cq_interior")
	if interior != null and interior.has_method("is_open") and interior.is_open():
		_portrait.visible = false
		return
	var pid := PortraitMap.portrait_id(speaker)
	var line := DialogueSystem.current_cutscene_line()
	var cg: bool = line != null and (line.image.begins_with("res://") or (line.image == "" and _cg.visible))
	# 旁白配事件 CG、無聲停頓時讓出畫面
	_portrait.visible = pid != "" or not (cg or (line != null and line.text == ""))
	var now := -1
	if pid != "":
		now = _slot_for(pid)
		_turn += 1
		_spoke[now] = _turn
		if _who[now] != pid: _enter(now, pid)
		_live = _lives[pid]
	for i in 2:
		_slots[i].visible = _who[i] != "" and (i == now or not cg)   # CG 上只留說話的人
		if _slots[i].visible:
			_place(i, cg)
			create_tween().tween_property(_slots[i], "modulate", Color.WHITE if i == now else PORTRAIT_DIM, 0.15)


func _slot_for(pid: String) -> int:
	if not _side.has(pid):
		var side := 0 if pid == "ludo" else 1
		if _who[side] != "":
			side = 1 - side if _who[1 - side] == "" or _spoke[1 - side] < _spoke[side] else side
		_side[pid] = side
	return _side[pid]


func _enter(i: int, pid: String) -> void:
	_leave(i)
	_who[i] = pid
	if not _lives.has(pid): _lives[pid] = LivingPortrait.make(pid)
	if _lives[pid]: _slots[i].add_child(_lives[pid])
	else: _slots[i].texture = load("res://assets/ui/portrait_%s.png" % pid)
	_slots[i].modulate = Color(PORTRAIT_DIM, 0.0)


func _leave(i: int) -> void:
	if _who[i] != "" and _lives[_who[i]]: _slots[i].remove_child(_lives[_who[i]])
	_who[i] = ""
	_slots[i].texture = null
	_slots[i].visible = false


func _clear_portraits() -> void:
	_live = null
	_side.clear()
	for i in 2: _leave(i)


func _exit_tree() -> void:
	for p in _lives.values():
		if p and p.get_parent() == null: p.queue_free()


func _place(i: int, cg: bool) -> void:
	var tex := _slots[i].texture
	var body: Array = PortraitMap.BODY[_who[i]]
	var k := PORTRAIT_CM * (PORTRAIT_CG_SCALE if cg else 1.0)
	var floor_y := PORTRAIT_BOX_Y + (PORTRAIT_FLOOR_Y - PORTRAIT_BOX_Y) * PORTRAIT_CG_SCALE if cg else PORTRAIT_FLOOR_Y
	var h: float = k * body[0] / body[1]
	var w := h * (0.75 if tex == null else tex.get_size().aspect())   # 分層立繪都是 3:4
	_slots[i].size = Vector2(w, h)
	_slots[i].position = Vector2(PORTRAIT_X if i == 0 else _portrait.size.x - PORTRAIT_X - w, floor_y - k * body[0] - body[2] * h)
	if tex == null: _lives[_who[i]].size = _slots[i].size


func _on_ended(_npc_id: String) -> void:
	_box.visible = false


func _on_cutscene_ended(_cut_id: String) -> void:
	_box.visible = false
	_timecard.visible = false
	_hide_cg()
