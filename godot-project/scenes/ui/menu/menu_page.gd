class_name MenuPage
extends Control

## 選單分頁的共用基底（隊伍/角色/技能/道具/任務/地圖/系統）。menu_root 只認這個介面，各 page override。
##
## focus-zone 模型：每頁分「選擇區(top zone)」與更深的內容區。at_top_zone()==true 時 ←→ 由 menu_root
## 拿去切頂部分頁；==false 時 ←→ 交給 page 自己用（子頁/隊員/分類切換）。所有輸入走 InputBridge
## edge-trigger（見 menu_root._hit）。

var _dirty := true
var _content: Control
var _scroll := {}           ## 清單的捲動位置
static var member := 0       ## 正在看哪位隊員，隊伍、角色、技能三頁共用
var scene_id: String = ""   ## 地圖頁需要；menu_root 於 set_scene_id/建構時灌入。


## 進入本頁（切到此分頁時呼叫）：重設游標到 top zone。
func page_enter() -> void:
	pass


## 每幀（開啟且本頁為 active 時）讀輸入、改狀態，回傳底部提示字。
func page_input() -> String:
	return ""


## 只在狀態變動時整頁重建；每幀重建會讓按鈕吃不到點擊。
func page_refresh() -> void:
	if not _dirty or not ContentDB.is_loaded: return
	_dirty = false
	if _content != null: _content.queue_free()
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_content)
	_build(_content)


func _build(_root: Control) -> void:
	pass


## 沿清單移動一格並重畫。
func step(now: int, count: int, back: String = "move_up", fwd: String = "move_down") -> int:
	if move_hit(back, now > 0): now -= 1; _dirty = true
	if move_hit(fwd, now < count - 1): now += 1; _dirty = true
	return now


func find_menu() -> Node:
	return get_tree().get_first_node_in_group("cq_menu")


## 迷宮（會隨機遇敵的地圖）不能手動存檔。
func can_save() -> bool:
	var world := get_tree().current_scene
	return world == null or not world.has_method("can_manual_save") or world.can_manual_save()


## Esc/返回：若焦點在深層則退一層並回 true（已消費）；若已在 top zone 回 false（→ menu_root 關選單）。
func page_back() -> bool:
	return false


## 焦點是否在最上層 zone（決定 ←→ 歸 menu_root 切分頁還是本頁自用）。
func at_top_zone() -> bool:
	return true


# --- 輸入小工具（轉呼叫 InputBridge，edge-triggered）---
func hit(action: String) -> bool:
	return InputBridge.is_action_hit(action)


## 游標移動：action 觸發且 can_move 為真才播 cursor.mp3 並回 true（對應原版每次成功移動 sfx("cursor.mp3")）。
## 用法把 `if hit("move_up") and _cursor > 0:` 改成 `if move_hit("move_up", _cursor > 0):`，
## 游標被夾在邊界（can_move=false）時不發聲，與原版一致。無邊界的切換傳 can_move 預設值 true 即可。
func move_hit(action: String, can_move: bool = true) -> bool:
	if hit(action) and can_move:
		AudioManager.sfx("cursor.mp3")
		return true
	return false
