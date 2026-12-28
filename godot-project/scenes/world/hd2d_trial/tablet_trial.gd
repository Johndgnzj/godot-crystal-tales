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
var theme: Theme = load("res://resources/ui_theme.tres")   ## 留住參照，快取才不會重載回原字型
var last_pos := Vector3.INF
var stalls := FileAccess.open("user://stalls.txt", FileAccess.WRITE)


## 新版 iPadOS 的 PingFang 檔案格式 Godot 讀不出字形（整行空白），試跑版先改用系統的 Hiragino。
func _init() -> void:
	if OS.get_name() == "iOS":
		(theme.default_font as SystemFont).font_names = PackedStringArray(["Hiragino Sans"])


func _ready() -> void:
	var ui := CanvasLayer.new()
	ui.layer = 30
	add_child(ui)
	var box := VBoxContainer.new()
	box.theme = theme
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
	if "--bench" in OS.get_cmdline_args() or "--bench" in OS.get_cmdline_user_args():
		var bench := preload("res://scenes/world/hd2d_trial/tablet_bench.gd").new()
		bench.town = town
		add_child(bench)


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


## 搖桿推著、角色卻沒動：記到 user://stalls.txt，之後從 iPad 取回，分辨是輸入斷掉還是撞到東西。
func _physics_process(_delta: float) -> void:
	var stick: Vector2 = TouchControls._stick_vec
	var p: Vector3 = town.hero.position
	if stick.length() > 0.05 and p.is_equal_approx(last_pos):
		var held := []
		for a in TouchControls._held: if TouchControls._held[a]: held.append(a)
		stalls.store_line("%d stick=(%.2f,%.2f) held=%s pos=(%.2f,%.2f)" % [Time.get_ticks_msec(), stick.x, stick.y, held, p.x, p.z])
		stalls.flush()
	last_pos = p


func _process(delta: float) -> void:
	clock += delta
	frames.append(Vector2(clock, delta * 1000.0))
	while frames[0].x < clock - WINDOW: frames.pop_front()
	refresh -= delta
	if refresh > 0.0: return
	refresh = 0.5
	var worst := 0.0
	for f in frames: worst = maxf(worst, f.y)
	var px: Vector2 = get_viewport().get_visible_rect().size * get_window().get_final_transform().get_scale() * SCALES[scale_i]
	label.text = "FPS %d　最慢一格 %d ms\n%s　影子%s　後製%s\n3D %d×%d　繪製 %d" % [
		Engine.get_frames_per_second(), roundi(worst),
		"夜晚" if town.night else "白天",
		"開" if town.sun.shadow_enabled else "關",
		"開" if _post_layer().visible else "關",
		px.x, px.y, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
