class_name BattleUnit
extends Node3D
## 戰鬥中的一個單位：由 3D 模型算出的像素動作圖（25 度俯角），受場景光並投影。
## 圖集與動作表在 scenes/battle/units/<名>.png、_n.png、.json；沒有新圖的角色退回舊立繪單張。

const DIR := "res://scenes/battle/units/"
const UnitShader := preload("res://scenes/battle/battle_unit.gdshader")
const TrailShader := preload("res://scenes/battle/battle_trail.gdshader")
const PITCH := deg_to_rad(25.0)
const FORWARD := 0.55              ## 往鏡頭前移，腳尖才不會插進地面、也不被自己的影子蓋到
const CONTACT := {"hero": 0.57, "foe": 0.60}   ## 攻擊、技能動作打中目標的時間點（佔整段比例）

var px := 1.0 / 86.0               ## 圖上一像素幾公尺；圖集的 px 欄位是每公尺像素
var data: Dictionary               ## 狀態機裡的單位資料
var home := Vector3.ZERO
var top := 1.3                     ## 站立時頭頂高度（公尺）
var meta: Dictionary
var mat := ShaderMaterial.new()
var anim := ""
var clock := 0.0
var speed := 1.0
var next := "idle"
var gone := false
var body := MeshInstance3D.new()
var body_x := 0.0
var rattle := 0.0                  ## 停格時身體左右顫動的幅度（公尺）
var trail_mat: ShaderMaterial      ## 刀光；圖集沒有刀的資料就沒有


func setup(u: Dictionary, sun_yaw: float, tint: float) -> void:
	data = u
	var hero: bool = u.side == "hero"
	var id := String(u.get("sprite" if hero else "id", ""))
	var tex: Texture2D
	mat.shader = UnitShader
	if FileAccess.file_exists(DIR + id + ".json"):
		meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + id + ".json"))
		tex = load(DIR + id + ".png")
		mat.set_shader_parameter("nrm", load(DIR + id + "_n.png"))
	else:
		tex = _old_art(String(u.get("sprite", "")), hero)
	mat.set_shader_parameter("tex", tex)
	mat.set_shader_parameter("tint", tint)
	px = 1.0 / float(meta.get("px", 86))
	top = meta.top * px
	var cell := Vector2(meta.cell[0], meta.cell[1])
	var foot := Vector2(meta.foot[0], meta.foot[1])
	var quad := QuadMesh.new()
	quad.size = Vector2(cell.x, cell.y / cos(PITCH)) * px
	var at := Vector3((cell.x / 2.0 - foot.x) * px, (foot.y - cell.y / 2.0) * px / cos(PITCH), 0)
	body.mesh = quad
	body.material_override = mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.position = at + Vector3(0, FORWARD * tan(PITCH), FORWARD)
	body_x = body.position.x
	add_child(body)
	if meta.has("blade"): _add_trail(quad, at)
	# 投影片面向太陽，影子才是完整的身形
	var pivot := Node3D.new()
	pivot.rotation.y = sun_yaw
	add_child(pivot)
	var shade := MeshInstance3D.new()
	shade.mesh = quad
	shade.material_override = mat
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade.position = at
	pivot.add_child(shade)
	play("idle")
	clock = randf() * 1.1          # 同種魔物不要整齊劃一地呼吸


## 沒有新動作圖的角色（第二章的莉莉、潔絲與未翻新的魔物）：舊立繪縮成單張站姿。
func _old_art(sprite: String, hero: bool) -> Texture2D:
	var path := "res://assets/battle/%s_%s.png" % ["hero" if hero else "foe", sprite + ("_idle_0" if hero else "_0")]
	var img: Image = load(path).get_image()
	if img.is_compressed(): img.decompress()
	var used := img.get_used_rect()
	img = img.get_region(used)
	var h := 118 if hero else int((200 if data.get("big", false) else 120) * data.get("battle_scale", 1.0))
	img.resize(maxi(1, int(h * float(used.size.x) / used.size.y)), h, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	meta = {"cell": [w, h], "foot": [w / 2, h - 2], "cols": 1, "top": h, "anims": {"idle": [0, 1, 1, 1]}}
	var n := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	n.fill(Color(.5, .6, .95, 1))
	mat.set_shader_parameter("nrm", ImageTexture.create_from_image(n))
	return ImageTexture.create_from_image(img)


## 刀光：蓋在身體上的一片，照圖集記的護手與劍尖位置，把刀掃過的範圍畫亮。
func _add_trail(quad: QuadMesh, at: Vector3) -> void:
	trail_mat = ShaderMaterial.new()
	trail_mat.shader = TrailShader
	trail_mat.render_priority = 2
	var q := QuadMesh.new()
	q.size = quad.size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = trail_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at + Vector3(0, FORWARD * tan(PITCH), FORWARD) + Vector3(0, sin(PITCH), cos(PITCH)) * .06
	add_child(mi)
	trail_mat.set_shader_parameter("cell", Vector2(meta.cell[0], meta.cell[1]))


func _show_trail(a: Array, f: int) -> void:
	var on: bool = a.size() > 4 and f >= a[4] - 1 and f <= a[4] + 3
	trail_mat.set_shader_parameter("on", on)
	if not on: return
	var at: float = clock * a[2]                                       # 刀走到第幾格（含小數）
	var path := PackedVector4Array()
	for i in 17:                                                 # 由打中前兩格起，格與格之間把刀的角度補滿
		var g: float = minf(lerpf(a[4] - 2.0, a[4] + 1.0, i / 16.0), at)
		var p: Array = meta.blade[int(a[0]) + int(g)]
		var q: Array = meta.blade[int(a[0]) + mini(int(g) + 1, a[1] - 1)]
		var hilt := Vector2(p[0], p[1]).lerp(Vector2(q[0], q[1]), g - int(g))
		var u := Vector2(p[2] - p[0], p[3] - p[1])
		var v := Vector2(q[2] - q[0], q[3] - q[1])
		var arm := Vector2.from_angle(lerp_angle(u.angle(), v.angle(), g - int(g))) * lerpf(u.length(), v.length(), g - int(g))
		path.append(Vector4(hilt.x, hilt.y, hilt.x + arm.x, hilt.y + arm.y))
	trail_mat.set_shader_parameter("path", path)
	trail_mat.set_shader_parameter("fade", clampf((at - a[4] - .6) / 2.4, 0.0, 1.0))


func has_anim(name_: String) -> bool:
	return meta.anims.has(name_)


## 播一段動作，播完接 then（空字串＝停在最後一格）。
func play(name_: String, rate := 1.0, then := "idle") -> void:
	if gone: return
	if not has_anim(name_): name_ = "attack" if name_ in ["skill", "cast"] and has_anim("attack") else "idle"
	anim = name_
	clock = 0.0
	speed = rate
	next = then
	_show()


## 這個動作從開始到打中要幾秒。
func contact(name_: String, rate := 1.0) -> float:
	var a: Array = meta.anims.get(name_, meta.anims.get("attack", []))
	if a.size() > 4: return (a[4] + .4) / a[2] / rate       # 圖集有寫打中的那一格
	return length(name_, rate) * CONTACT[data.side]


## 打中那一格，劍尖離腳底多遠（公尺，x 為負＝畫面左邊）；圖集沒有刀的資料就回 null。
func blade_tip(name_: String) -> Variant:
	var a: Array = meta.anims.get(name_, [])
	if a.size() < 5 or not meta.has("blade"): return null
	var b: Array = meta.blade[int(a[0] + a[4])]
	return Vector2(b[2] - meta.foot[0], meta.foot[1] - b[3]) * px


func length(name_: String, rate := 1.0) -> float:
	var a: Array = meta.anims.get(name_, meta.anims.get("attack", [0, 1, 2.0, 0]))
	return a[1] / a[2] / rate


func chest() -> Vector3:
	return at_height(top * .5)


## 離腳底 h 公尺（圖上的高度）的位置，落在角色圖那一片上。
func at_height(h: float) -> Vector3:
	return position + Vector3(0, h / cos(PITCH) + FORWARD * tan(PITCH), FORWARD)


func flash(color: Color, time := .16) -> void:
	mat.set_shader_parameter("flash", color)
	create_tween().tween_method(func(a: float): mat.set_shader_parameter("flash", Color(color, a)), color.a, 0.0, time)


## 倒下。敵人倒地後化成碎光消失，我方留在場上。
func fall() -> void:
	if gone: return
	play("down", 1.0, "")
	gone = true
	if data.side == "hero": return
	var t := create_tween()
	t.tween_interval(length("down") * .8 if has_anim("down") else .1)
	t.tween_method(func(v: float): mat.set_shader_parameter("dissolve", v), 0.0, 1.05, .55)
	t.tween_callback(hide)


func _process(delta: float) -> void:
	body.position.x = body_x + (randf_range(-1, 1) * rattle if Engine.time_scale < 1.0 else 0.0)
	clock += delta * speed
	_show()


func _show() -> void:
	var a: Array = meta.anims[anim]
	var f := int(clock * a[2])
	if a[3]: f %= int(a[1])
	elif f >= a[1]:
		if next != "":
			play(next)
			return
		f = a[1] - 1
	var i := int(a[0]) + f
	if meta.has("seq"): i = int(meta.seq[i])      # 圖只存一次，動作表記每一格用哪張
	var cols := int(meta.cols)
	if trail_mat: _show_trail(a, f)
	mat.set_shader_parameter("rect", Vector4(i % cols * meta.cell[0], i / cols * meta.cell[1], meta.cell[0], meta.cell[1]))
