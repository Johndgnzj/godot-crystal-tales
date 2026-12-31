extends Node3D
## 3D 室內：進屋時由 Map3D.open_room() 放在地圖正下方，鏡頭移進來；離開後鏡頭與光線還給地圖。
## 房間模型（buildings/room_*.glb）地板 y=0、北牆 z=0、寬 10.4 公尺，朝鏡頭的一面敞開。

const DEPTH := -200.0
const CENTER := Vector3(0, .75, 2.75)
const TILT := deg_to_rad(35.0)
## owner：屋主位置；roam：屋主散步範圍（x、z；大小 0＝站著，唐恩等其他方向的圖補畫後再走）；party：領頭位置；air：環境光、日光、底色；lamps：[位置, 顏色, 強度, 範圍, 是否搖曳]
const ROOMS := {
	"guild": {"owner": Vector3(2.3, 0, .72), "roam": Rect2(1.3, .72, 2.0, 0), "party": Vector3(1.6, 0, 3.7), "air": ["ffe8cc", .80, .44, "2a1c12"], "lamps": [
		[Vector3(-3.55, .55, .95), "ff8a3c", 2.6, 5.5, true], [Vector3(-.8, 2.2, 2.4), "ffc47c", 2.0, 6.5, false], [Vector3(-1.3, 1.6, .9), "ffe2b0", 1.0, 3.5, false], [Vector3(2.35, 1.35, 1.4), "ffb060", .5, 2.6, true]]},
	"inn": {"owner": Vector3(2.95, 0, .95), "roam": Rect2(2.0, .95, 1.5, 0), "party": Vector3(1.2, 0, 3.9), "air": ["ffecd6", .80, .44, "2c1c12"], "lamps": [
		[Vector3(4.05, .55, .85), "ff8a3c", 1.8, 4.5, true], [Vector3(-1.9, 2.2, 2.4), "ffbc80", 2.0, 5.0, false], [Vector3(.4, 2.2, 2.2), "ffbc80", 1.6, 5.0, false], [Vector3(3.4, 2.2, 3.0), "ffbc80", 1.2, 4.5, false]]},
	"shrine": {"owner": Vector3(0, 0, 1.75), "roam": Rect2(-.8, 1.65, 1.6, .5), "party": Vector3(0, 0, 4.3), "air": ["d4e2fa", .76, .40, "1c2638"], "lamps": [
		[Vector3(0, 2.3, .8), "bfe0ff", 1.2, 5.0, false], [Vector3(-2.15, 1.5, 1.9), "ffc070", 1.0, 3.6, true], [Vector3(2.15, 1.5, 1.9), "ffc070", 1.0, 3.6, true]]},
	"mayor": {"owner": Vector3(1.3, 0, 1.35), "roam": Rect2(.3, 1.35, 2.2, 0), "party": Vector3(.4, 0, 4.1), "air": ["ffe6d4", .92, .50, "22120f"], "lamps": [
		[Vector3(1.05, .5, .72), "ff8a3c", 1.6, 4.0, true], [Vector3(-3.9, 1.9, 1.6), "ffe6bc", 2.6, 5.5, false], [Vector3(3.2, 1.6, 2.4), "ffb868", .9, 3.6, true], [Vector3(-.6, 2.4, 3.2), "ffd6a0", 1.4, 5.5, false]]},
	"shop": {"owner": Vector3(1.6, 0, .98), "roam": Rect2(.4, .98, 3.2, 0), "party": Vector3(1.0, 0, 3.7), "air": ["ffeccc", .80, .44, "281c10"], "lamps": [
		[Vector3(-3.7, 1.8, 1.6), "fff0c8", 2.2, 5.0, false], [Vector3(-1.4, 2.0, 2.4), "ffb868", 1.8, 5.0, false], [Vector3(3.7, 2.1, 2.2), "ffb868", 1.5, 5.0, false]]},
	"smithy": {"owner": Vector3(.35, 0, 1.75), "roam": Rect2(.35, 1.75, 0, 0), "party": Vector3(-.2, 0, 4.1), "air": ["f0dcd0", .80, .42, "181214"], "lamps": [
		[Vector3(1.15, .65, 1.2), "ff6a22", 3.4, 6.0, true], [Vector3(-3.4, 2.0, 2.2), "ffa050", 2.0, 4.5, false], [Vector3(3.4, 2.0, 2.4), "ffa050", 2.0, 4.5, false]]},
}

var view: Map3D
var folk := []
var strolls: Array[Stroll] = []  ## 屋主，順序同 folk 前幾位
var lamps := []


func setup(map: Map3D, key: String, owners: Array) -> void:
	view = map
	position.y = DEPTH
	var room: Dictionary = ROOMS[key]
	view.add_child(self)
	view._building("room_" + key, Vector3.ZERO).reparent(self, false)
	for i in owners.size():
		var h := view._model(owners[i], room.owner + Vector3(-1.1 * i, 0, 0))
		h.reparent(self, false)
		folk.append(h)
		var area: Rect2 = room.roam
		strolls.append(Stroll.new(Vector2(h.position.x, h.position.z), .8,
			func() -> Vector2: return area.position + area.size * Vector2(randf(), randf()), func(_a: Vector2, _b: Vector2) -> bool: return true))
	for l in room.lamps:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_color = Color(l[1])
		o.light_energy = l[2]
		o.omni_range = l[3]
		o.omni_attenuation = 1.1
		add_child(o)
		lamps.append([o, l[2], l[4]])
	var env := view.rig.env
	env.fog_enabled = false
	env.ambient_light_color = Color(room.air[0])
	env.ambient_light_energy = room.air[1]
	view.sun.light_energy = room.air[2]
	env.background_color = Color(room.air[3])
	env.tonemap_exposure = .92
	for m in view.mats.values():
		m.set_shader_parameter("glow", m.get_meta("glow") * 2.0)
		m.set_shader_parameter("hero", Vector3(0, DEPTH, 99))     # 室內沒有東西要淡出
	for h in folk: h.mat.set_shader_parameter("tint", .48)
	for h in view.party.values(): h.mat.set_shader_parameter("tint", .56)
	# 隊伍站在屋主前方，面向屋主
	var line: Array = GameState.party.map(func(p): return p.get("sprite", "")).filter(func(w): return view.party.has(w))
	for i in line.size():
		var h: Node3D = view.party[line[i]]
		h.position = room.party + Vector3([0, -1.05, 1.05][i % 3], DEPTH, .55 * signi(i))
		h.yaw = atan2(room.owner.x - h.position.x, room.owner.z - h.position.z)
		folk.append(h)
	var size := get_viewport().get_visible_rect().size
	view.cam.position = CENTER + Vector3(0, DEPTH, 0) + Vector3(0, sin(TILT), cos(TILT)) * maxf(13.4, 23.4 * size.y / size.x)
	view.post.set_shader_parameter("focus", .5)
	view.post.set_shader_parameter("vivid", .86)


func tick(delta: float) -> void:
	for i in folk.size():
		if i >= strolls.size():
			folk[i].pose(Vector2.ZERO, delta)
			continue
		var busy := DialogueSystem.is_busy()
		strolls[i].tick(delta, busy)
		var look: Variant = folk[strolls.size()].position if busy and folk.size() > strolls.size() else null
		folk[i].stroll(Vector3(strolls[i].at.x, 0, strolls[i].at.y), look, delta)
	var t := Time.get_ticks_msec() / 1000.0
	for l in lamps:
		if l[2]: l[0].light_energy = l[1] * (1.0 + .10 * sin(t * 9.0 + l[0].position.x) + .06 * sin(t * 23.0))


## 之後由呼叫端恢復地圖的光線與鏡頭。
func close() -> void:
	view.rig.env.fog_enabled = true
	view.post.set_shader_parameter("vivid", 1.06)
	for h in view.party.values(): h.mat.set_shader_parameter("tint", .66)
	queue_free()
