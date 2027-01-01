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
@onready var _portrait: TextureRect = $Box/Portrait
@onready var _speaker_label: Label = $Box/SpeakerLabel
@onready var _text_label: Label = $Box/TextLabel
# 事件演出（docs/design/事件演出規格.md）：全螢幕事件 CG（畫在對話框下）＋黑幕時間字卡（蓋住一切）
@onready var _cg: TextureRect = $Box/Cg
@onready var _timecard: ColorRect = $Box/Timecard
@onready var _timecard_label: Label = $Box/Timecard/TimecardLabel
var _live: LivingPortrait      # 目前說話者的會動立繪，掛在 _portrait 底下，顯示與否跟著 _portrait
var _lives := {}               # 這段對話用過的會動立繪，換回同一人時不重建

# 立繪幾何（1280x720）：與屋內立繪同大（畫面高×0.82），站在左側、下半身在對話框後面。
# 有事件 CG 時縮小、擱在對話框上緣，免得蓋住 CG。
const PORTRAIT_H := 590.0
const PORTRAIT_CG_H := 380.0
const PORTRAIT_MAX_W := 470.0
const PORTRAIT_X := 14.0
const PORTRAIT_BASELINE_Y := 720.0
const PORTRAIT_BOX_Y := 540.0


func _ready() -> void:
	_box.visible = false
	_speaker_label.add_theme_color_override("font_color", _box.get_theme_color("accent", "CQ"))
	DialogueSystem.dialogue_started.connect(_on_started)
	DialogueSystem.dialogue_line_changed.connect(_on_line_changed)
	DialogueSystem.dialogue_ended.connect(_on_ended)
	DialogueSystem.cutscene_started.connect(_on_cutscene_started)
	DialogueSystem.cutscene_line_changed.connect(_on_line_changed)
	DialogueSystem.cutscene_ended.connect(_on_cutscene_ended)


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
		DialogueSystem.advance()
		# advance() 可能觸發轉場（過場的 transfer 欄位），本節點會連同舊場景一起被移出樹，
		# 這時 get_viewport() 是 null——不能無條件呼叫。
		var vp := get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _on_started(_npc_id: String, _entry: DialogueEntry) -> void:
	_box.visible = true


func _on_cutscene_started(_cut_id: String) -> void:
	_box.visible = true
	_speaker_label.visible = false  # 過場旁白（speaker==""）常見，line_changed 會再依內容切回顯示
	_timecard.visible = false
	_cg.visible = false             # CG 只活在單一過場內，開場先重置


func _on_line_changed(speaker: String, text: String) -> void:
	_speaker_label.visible = speaker != ""
	_speaker_label.text = speaker
	_text_label.text = text
	_set_portrait(speaker)
	if _live: _live.talk(text)
	_apply_cutscene_visual()


## 事件演出（docs/design/事件演出規格.md）：讀當前過場行的 image/style。
## NPC 對話（DLG）沒有這兩欄，current_cutscene_line() 回 null → 只確保字卡收起。
func _apply_cutscene_visual() -> void:
	var line: CutsceneLine = DialogueSystem.current_cutscene_line()
	if line == null:
		_timecard.visible = false
		return
	if line.style == "timecard":
		_timecard_label.text = line.text
		_timecard.visible = true
		_portrait.visible = false
	else:
		_timecard.visible = false
	if line.image != "":
		_show_cg(line.image)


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
		_cg.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(_cg, "modulate:a", 1.0, 0.5)   # 首張淡入（規格 B 層）
	else:
		_cg.modulate.a = 1.0                              # 同過場換圖＝直接切


func _hide_cg() -> void:
	if not _cg.visible:
		return
	var tw := create_tween()
	tw.tween_property(_cg, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func() -> void: _cg.visible = false)


## 依當前說話者顯示名切換半身立繪（NPC 對話與過場共用；比照 build_cq2.py setFace L1410-1421）。
## 對照走 PortraitMap（顯示名→立繪 id）；查不到（旁白/無立繪角色）或素材缺檔一律隱藏，不擋對話。
func _set_portrait(speaker: String) -> void:
	if _live: _live.hide()
	_live = null
	# 立繪＋選單式室內：室內已有右下角的大型主人立繪（interior.gd），對話框不再重複顯示小頭像
	# （對應 build_cq2.py setFace L1414：intMode==="menu" 時 hide DlgArt）。
	var interior := get_tree().get_first_node_in_group("cq_interior")
	if interior != null and interior.has_method("is_open") and interior.is_open():
		_portrait.visible = false
		return
	var pid := PortraitMap.portrait_id(speaker)
	if pid == "":
		_portrait.visible = false
		return
	var path := "res://assets/ui/portrait_%s.png" % pid
	if not ResourceLoader.exists(path):
		push_warning("dialogue_box: 找不到立繪 %s（speaker=%s），改為不顯示" % [path, speaker])
		_portrait.visible = false
		return
	if not _lives.has(pid):
		_lives[pid] = LivingPortrait.make(pid)
		if _lives[pid]: _portrait.add_child(_lives[pid])
	_live = _lives[pid]
	var tex := load(path) as Texture2D
	if tex == null:
		push_warning("dialogue_box: 立繪載入失敗 %s（speaker=%s），改為不顯示" % [path, speaker])
		_portrait.visible = false
		return
	# 等比換算尺寸（see build_cq2.py L1417-1420）：先以高算寬，過寬則改以寬 470 回算高。
	var native := tex.get_size()
	var line := DialogueSystem.current_cutscene_line()
	var cg: bool = line != null and (line.image.begins_with("res://") or (line.image == "" and _cg.visible))
	var h := PORTRAIT_CG_H if cg else PORTRAIT_H
	var w := h
	if native.y > 0.0:
		var nr: float = native.x / native.y
		w = round(h * nr)
		if w > PORTRAIT_MAX_W:
			w = PORTRAIT_MAX_W
			h = round(w / nr)
	_portrait.texture = null if _live else tex
	_portrait.size = Vector2(w, h)
	# 方形的半身圖（哥布林頭目）沒有下半身，改成擱在對話框上緣
	_portrait.position = Vector2(PORTRAIT_X, (PORTRAIT_BOX_Y if cg or native.x > native.y * 0.9 else PORTRAIT_BASELINE_Y) - h)
	_portrait.visible = true
	if _live:
		_live.size = _portrait.size
		_live.show()


func _on_ended(_npc_id: String) -> void:
	_box.visible = false


func _on_cutscene_ended(_cut_id: String) -> void:
	_box.visible = false
	_timecard.visible = false
	_hide_cg()
