extends Node
## 真機自動量測：啟動參數帶 --bench 時由 tablet_trial.gd 掛上，自動走路並把數據寫到 user://bench.txt（iOS 的 print 不進 devicectl console）。
## xcrun devicectl device process launch --console --device <id> <bundle> -- --bench

const DIRS := {"up": Vector2.UP, "right": Vector2.RIGHT, "down": Vector2.DOWN, "left": Vector2.LEFT}
const SPOTS := {   ## 名稱 -> [位置, 走動方向]
	"north wall": [Vector2(23.5, 10.5), Vector2.DOWN],
	"mine cliffs": [Vector2(23.5, 6.0), Vector2.UP],
	"east forest": [Vector2(38.0, 18.8), Vector2.LEFT],
	"west forest": [Vector2(1.5, 18.0), Vector2.RIGHT],
	"south wall": [Vector2(19.0, 38.0), Vector2.UP],
}
var town: Node3D
var times: PackedFloat32Array = []
var hops: PackedFloat32Array = []   ## 主角每一格畫面的位移（公分）
var last := Vector3.ZERO
var last_tick := 0
var steps := {}
var on := false
var out := FileAccess.open("user://bench.txt", FileAccess.WRITE)


func _ready() -> void:
	process_priority = 100
	_run()


func _process(delta: float) -> void:
	if not on: return
	times.append(delta * 1000.0)
	hops.append(town.hero.position.distance_to(last) * 100.0)
	last = town.hero.position
	var n := Engine.get_physics_frames() - last_tick
	last_tick = Engine.get_physics_frames()
	steps[n] = steps.get(n, 0) + 1


func _log(line: String) -> void:
	print(line)
	out.store_line(line)
	out.flush()


func _run() -> void:
	_log(str("BENCH ", OS.get_model_name(), " hz=", DisplayServer.screen_get_refresh_rate(), " tps=", Engine.physics_ticks_per_second,
		" win=", DisplayServer.window_get_size(), " 3d=", get_viewport().get_visible_rect().size * get_window().get_final_transform().get_scale(), " gpu=", RenderingServer.get_video_adapter_name()))
	for f in ["PingFang TC", "PingFang SC", "Heiti TC", "Hiragino Sans", "Hiragino Sans GB", "Helvetica", "sans-serif"]:
		var sf := SystemFont.new()
		sf.font_names = [f]
		_log(str("FONT ", f, " path=", OS.get_system_font_path(f), " 白=", sf.get_string_size("白").x, " A=", sf.get_string_size("A").x, " has=", sf.has_char("白".unicode_at(0))))
	var ui_font: Font = load("res://resources/ui_theme.tres").default_font
	var missing := ""
	for c in "白天／夜晚景深鳥瞰影子後製解析度最慢一格開關繪×FPS0123456789": if not ui_font.has_char(c.unicode_at(0)): missing += c
	_log("UI font %s %s missing: [%s]" % [ui_font, ui_font.get("font_names"), missing])
	var fresh: SystemFont = ui_font.duplicate()
	_log("duplicate has=%s os=%s" % [fresh.has_char("白".unicode_at(0)), OS.get_name()])
	await get_tree().create_timer(2.0).timeout
	for night in [false, true]:
		town.set_night(night)
		town.hero.position = Vector3(23.5, 0, 24.0)
		for k in ["up", "right", "down", "left"]:
			await _segment("%s %s" % ["night" if night else "day", k], DIRS[k])
		for spot in SPOTS:
			var p: Vector2 = SPOTS[spot][0]
			town.hero.position = Vector3(p.x, town.height_at(p.y), p.y)
			await get_tree().create_timer(.7).timeout
			await _segment("%s %s" % ["night" if night else "day", spot], SPOTS[spot][1])
			if not night: await _shot(spot)
		town.overview = true
		await get_tree().create_timer(.7).timeout
		await _segment("%s overview" % ["night" if night else "day"], Vector2.ZERO)
		# 60Hz 上限看不出餘裕：把像素量加到 2.25 倍再量一次
		get_viewport().scaling_3d_scale = 1.5
		await _segment("  overview x2.25", Vector2.ZERO)
		town.overview = false
		await get_tree().create_timer(.7).timeout
		await _segment("  plaza x2.25", Vector2.ZERO)
		get_viewport().scaling_3d_scale = 1.0
	_log("BENCH DONE")


func _shot(title: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("user://bench_%s.jpg" % title.replace(" ", "_"))


func _segment(title: String, d: Vector2) -> void:
	TouchControls._update_stick(TouchControls._stick_center + d * TouchControls.STICK_R)
	await get_tree().create_timer(.3).timeout
	times.clear(); hops.clear(); steps.clear()
	last = town.hero.position; last_tick = Engine.get_physics_frames(); on = true
	await get_tree().create_timer(1.2).timeout
	on = false
	TouchControls._update_stick(TouchControls._stick_center)
	var s := times.duplicate(); s.sort()
	var still := 0
	for h in hops: if h < .01: still += 1
	_log("SEG %-15s n=%d fps=%.1f p50=%.1f p95=%.1f max=%.1f ms still=%d hop=%.1f..%.1f ticks/frame=%s draws=%d prims=%d" % [title, s.size(), s.size() / 1.2,
		s[s.size() / 2], s[int(s.size() * .95)], s[-1], still, Array(hops).slice(1).min(), Array(hops).max(), steps,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
