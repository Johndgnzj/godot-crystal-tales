class_name BattleUnit
extends Node3D
## 戰鬥中的一個單位：由 3D 模型算出的像素動作圖（25 度俯角），受場景光並投影。
## 圖集與動作表在 scenes/battle/units/<名>.png、_n.png、.json；沒有新圖的角色退回舊立繪單張。

const DIR := "res://scenes/battle/units/"
const UnitShader := preload("res://scenes/battle/battle_unit.gdshader")
const PX := 1.0 / 86.0
const PITCH := deg_to_rad(25.0)
const FORWARD := 0.55              ## 往鏡頭前移，腳尖才不會插進地面、也不被自己的影子蓋到
const CONTACT := {"hero": 0.57, "foe": 0.65}   ## 攻擊、技能動作打中目標的時間點（佔整段比例）

var data: Dictionary               ## 狀態機裡的單位資料
var home := Vector3.ZERO
var top := 1.3                     ## 站立時頭頂高度（公尺）
var hold := 0.0                    ## 打中瞬間的停格
var meta: Dictionary
var mat := ShaderMaterial.new()
var anim := ""
var clock := 0.0
var speed := 1.0
var next := "idle"
var gone := false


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
	top = meta.top * PX
	var cell := Vector2(meta.cell[0], meta.cell[1])
	var foot := Vector2(meta.foot[0], meta.foot[1])
	var quad := QuadMesh.new()
	quad.size = Vector2(cell.x, cell.y / cos(PITCH)) * PX
	var at := Vector3((cell.x / 2.0 - foot.x) * PX, (foot.y - cell.y / 2.0) * PX / cos(PITCH), 0)
	var body := MeshInstance3D.new()
	body.mesh = quad
	body.material_override = mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.position = at + Vector3(0, FORWARD * tan(PITCH), FORWARD)
	add_child(body)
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
	return length(name_, rate) * CONTACT[data.side]


func length(name_: String, rate := 1.0) -> float:
	var a: Array = meta.anims.get(name_, meta.anims.get("attack", [0, 1, 2.0, 0]))
	return a[1] / a[2] / rate


func chest() -> Vector3:
	return position + Vector3(0, top * .5, .3)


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
	if hold > 0.0:
		hold -= delta
		return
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
	var cols := int(meta.cols)
	mat.set_shader_parameter("rect", Vector4(i % cols * meta.cell[0], i / cols * meta.cell[1], meta.cell[0], meta.cell[1]))
