extends Node
## 平板效能試跑：包住 town_3d.tscn，右上角顯示 FPS，並提供找瓶頸用的開關。
## 只由 "tablet_trial" 匯出 feature 啟動（project.godot 的 run/main_scene.tablet_trial）。

const WINDOW := 5.0                 ## 「最慢一格」的統計秒數
const SCALES := [1.0, 0.75, 0.5]

@onready var town: Node3D = $Town
var label := Label.new()
var frames: Array[Vector2] = []     ## x=時間點, y=該格毫秒
var clock := 0.0
var refresh := 0.0
var scale_i := 0


func _ready() -> void:
	var ui := CanvasLayer.new()
	ui.layer = 30
	add_child(ui)
	var box := VBoxContainer.new()
	box.theme = load("res://resources/ui_theme.tres")
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ui.add_child(box)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	box.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(row)
	for item in [["影子", _toggle_shadow], ["後製", _toggle_post], ["解析度", _next_scale]]:
		var b := Button.new()
		b.text = item[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(90, 48)
		b.pressed.connect(item[1])
		row.add_child(b)


func _toggle_shadow() -> void:
	town.sun.shadow_enabled = not town.sun.shadow_enabled


## 整個拿掉全螢幕模糊那一層；場景自己的「景深」鈕只把強度歸零，GPU 仍照算。
func _toggle_post() -> void:
	var layer := _post_layer()
	layer.visible = not layer.visible


func _next_scale() -> void:
	scale_i = (scale_i + 1) % SCALES.size()
	get_viewport().scaling_3d_scale = SCALES[scale_i]


func _post_layer() -> CanvasLayer:
	for c in town.get_children():
		if c is CanvasLayer and c.layer == 0:
			return c
	return null


func _process(delta: float) -> void:
	clock += delta
	frames.append(Vector2(clock, delta * 1000.0))
	while frames[0].x < clock - WINDOW: frames.pop_front()
	refresh -= delta
	if refresh > 0.0: return
	refresh = 0.5
	var worst := 0.0
	for f in frames: worst = maxf(worst, f.y)
	var px: Vector2 = Vector2(get_viewport().get_texture().get_size()) * SCALES[scale_i]
	label.text = "FPS %d　最慢一格 %d ms\n%s　影子%s　後製%s\n3D %d×%d　繪製 %d" % [
		Engine.get_frames_per_second(), roundi(worst),
		"夜晚" if town.night else "白天",
		"開" if town.sun.shadow_enabled else "關",
		"開" if _post_layer().visible else "關",
		px.x, px.y, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
