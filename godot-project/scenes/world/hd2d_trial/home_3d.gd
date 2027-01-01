extends Map3D
## 路德家一樓：可以走動的室內。房間模型與其他室內同一套（buildings/room_home.glb），鏡頭固定。

const AT := Vector3(6, 0, 0)        ## 房間中線在地圖上的位置
const LOOK := Vector3(0, .75, 3.5)   ## 鏡頭對準處：比其他室內偏前，人物才不會被對話框蓋住
const AIR := ["ffdcb8", .46, .22, "1a1210"]   ## 環境光、強度、日光、底色：入夜，只剩爐火和燈
## [位置, 顏色, 強度, 範圍, 是否搖曳]
const LAMPS := [
	[Vector3(-3.7, .55, .95), "ff8a3c", 2.8, 6.0, true], [Vector3(-.35, 1.9, 3.0), "ffc47c", 1.6, 5.0, false],
	[Vector3(1.6, 2.2, 2.0), "ffbc80", 1.4, 4.5, false], [Vector3(4.2, 1.8, 3.6), "ffb868", .8, 3.5, true]]

var lights := []


func _map_path() -> String:
	return DIR + "maps/HOME.json"


func _build() -> void:
	_building("room_home", AT)
	for l in LAMPS:
		var o := OmniLight3D.new()
		o.position = AT + l[0]
		o.light_color = Color(l[1])
		o.light_energy = l[2]
		o.omni_range = l[3]
		o.omni_attenuation = 1.1
		add_child(o)
		lights.append([o, l[2], l[4]])


func _set_mood() -> void:
	rig.env.fog_enabled = false
	rig.env.ambient_light_color = Color(AIR[0])
	rig.env.ambient_light_energy = AIR[1]
	sun.light_energy = AIR[2]
	rig.env.background_color = Color(AIR[3])
	rig.env.tonemap_exposure = .92
	for m in mats.values():
		m.set_shader_parameter("glow", m.get_meta("glow") * .3)   # 窗外是晚上
		m.set_shader_parameter("hero", Vector3(0, 0, 99))         # 室內沒有東西要淡出
	for h in party.values() + folk: h.mat.set_shader_parameter("tint", .56)
	post.set_shader_parameter("focus", .5)
	post.set_shader_parameter("vivid", .9)


func _follow(_hero: Vector3, _delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	cam.position = AT + LOOK + Vector3(0, sin(Room.TILT), cos(Room.TILT)) * maxf(13.4, 23.4 * size.y / size.x)
	var t := Time.get_ticks_msec() / 1000.0
	for l in lights:
		if l[2]: l[0].light_energy = l[1] * (1.0 + .10 * sin(t * 9.0 + l[0].position.x) + .06 * sin(t * 23.0))
