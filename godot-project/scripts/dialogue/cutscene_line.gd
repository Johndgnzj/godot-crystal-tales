class_name CutsceneLine
extends Resource
## 過場的一句台詞，對應 specs/DIALOGUE_SPEC.md D-3 的 cuts[].lines[] 元素。
## speaker 為空字串＝旁白／系統提示（無名字框）。
##
## v3.0（2026-07-18）起 CutsceneEntry.lines 從 Array[Dictionary{speaker,text}] 改用
## Array[CutsceneLine]，讓過場台詞能在 Godot Inspector 逐句編輯（每句 speaker/text 兩欄），
## 與 DLG 的編輯體驗一致。
##
## v3.1（2026-08-16）事件演出欄位（規格＝docs/design/事件演出規格.md）：
##   - image：res:// 事件 CG 路徑。非空＝這一行起顯示／切換全螢幕 CG；空＝沿用當前狀態；
##     過場結束由 dialogue_box 自動收掉。
##   - style：""＝一般對話框；"timecard"＝黑幕置中字卡（時間跳躍／章名卡，蓋住對話框）；
##     "scene"＝不放立繪，讓畫面自己演（例：s2_night）；
##     "dawn"＝CG 在 hold 秒數內由夜色轉成晨光（v3.6，例：s6_report）。
##     image 另有兩個保留字："black"＝整個畫面轉暗（對話框照常）；"none"＝收掉 CG 或黑幕，露出場景。
##
## v3.5（2027-01-01）演出節奏欄位：
##   - hold：這一行至少停留幾秒才能按下一句。text 留空＋hold＝無聲停頓（對話框收起，時間到自動往下）；
##     字卡有填 hold 時同樣時間到自動往下，沒填則停 1.8 秒後等玩家按鍵。
##   - sfx：這一行出現時播的音效檔名。
##   - bgm："stop"＝音樂淡出、"resume"＝接回，其他＝切到該曲。
##   - stage：場景人物的動作，由 WorldScene 執行（語法見 world_scene.gd 的 _run_stage）。
##
## v3.7（2027-01-02）face：說這句時的表情（docs/pipeline/對話立繪分層流程.md）；空＝平常的臉，
##   該角色還沒畫這種表情時也用平常的臉。
## 各欄皆有安全預設值，未填的既有 .tres 行為完全不變。

@export var speaker: String = ""
@export_multiline var text: String = ""
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, "serious,worry,sad,pain,angry,shout") var face: String = ""
@export var image: String = ""
@export var style: String = ""
@export var hold: float = 0.0
@export var sfx: String = ""
@export var bgm: String = ""
@export var stage: PackedStringArray = PackedStringArray()


static func from_dict(d: Dictionary) -> CutsceneLine:
	var r := CutsceneLine.new()
	r.speaker = str(d.get("speaker", ""))
	r.text = str(d.get("text", ""))
	r.face = str(d.get("face", ""))
	r.image = str(d.get("image", ""))
	r.style = str(d.get("style", ""))
	r.hold = float(d.get("hold", 0.0))
	r.sfx = str(d.get("sfx", ""))
	r.bgm = str(d.get("bgm", ""))
	r.stage = PackedStringArray(d.get("stage", []))
	return r
