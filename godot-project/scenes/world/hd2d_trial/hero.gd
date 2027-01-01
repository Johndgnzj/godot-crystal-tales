extends Node3D
## 新模型角色（重畫的主角、鎮民）：8 方向像素圖受場景光，影子由看不見的 3D 模型投出。
## 圖格 12 欄（0-3 站立、4-11 走路）× 8 列（由正面起每 45 度一列）。主角站立 4 格是同一張。

const DIR := "res://scenes/world/hd2d_trial/heroes/"
const HeroShader := preload("res://scenes/world/hd2d_trial/hero.gdshader")
const FOOT := 22.0                  ## 腳底離格底的像素
const PX := 1.0 / 86.0              ## 每像素公尺
const PITCH := deg_to_rad(35.0)     ## 場景鏡頭俯角
const FINE := {                     ## 重畫過的主角、鎮民、屋主：每公尺 120 像素，值是腳底離格底的像素
	"ludo": 31.0, "marin": 31.0, "alan": 31.0, "martha": 36.0, "gray": 36.0, "mira": 36.0, "rossel": 36.0, "hank": 36.0, "warden": 36.0,
	"tina": 36.0, "dora": 36.0, "shea": 36.0, "barton": 36.0, "gid": 36.0, "don": 36.0}
const FORWARD := 0.62               ## 往鏡頭前移，避免被自己的影子蓋到
const BIG := {"goblin_chief": [35.0, .80], "bear": [39.0, .85]}   ## 體型大的魔物：自己的 [FOOT, FORWARD]

var mat := ShaderMaterial.new()
var model: Node3D
var anim: AnimationPlayer
var yaw := 0.0
var clock := 0.0
var state := "Idle"
var card: MeshInstance3D          ## 畫角色的那張圖


func setup(who: String) -> void:
	model = load(DIR + who + "_shadow.glb").instantiate()
	add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	mat.shader = HeroShader
	var tex: Texture2D = load(DIR + who + ".png")
	var cell := tex.get_size() / Vector2(12, 8)
	mat.set_shader_parameter("tex", tex)
	mat.set_shader_parameter("nrm", load(DIR + who + "_normal.png"))
	var quad := QuadMesh.new()
	var stretch := 1.0 / cos(PITCH)
	var px := 1.0 / 120.0 if FINE.has(who) else PX
	quad.size = Vector2(cell.x, cell.y * stretch) * px
	var fit: Array = BIG.get(who, [FINE.get(who, FOOT), FORWARD])
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, (cell.y / 2.0 - fit[0]) * px * stretch + fit[1] * tan(PITCH), fit[1])
	add_child(mi)
	card = mi
	pose(Vector2.ZERO, 0.0)


func set_night(on: bool) -> void:
	mat.set_shader_parameter("tint", .74 if on else .66)
	mat.set_shader_parameter("fill", .11 if on else .10)


## 依散步狀態擺位置與面向；look：對話對象的位置，null＝沒有在對話。
func stroll(to: Vector3, look: Variant, delta: float) -> void:
	var v := Vector2(to.x - position.x, to.z - position.z)
	position = to
	if look != null: yaw = lerp_angle(yaw, atan2(look.x - to.x, look.z - to.z), 1.0 - exp(-12.0 * delta))
	pose(v if v.length() > .0005 else Vector2.ZERO, delta, .7)


## 倒在地上：整張圖側放、貼近地面。
func lie() -> void:
	if card.rotation.z != 0.0: return
	card.rotation.z = PI / 2
	card.position.y = .55
	model.hide()


## v：這一格的移動方向；零向量＝站著，保持原本面向。pace：走路動畫的速度。
func pose(v: Vector2, delta: float, pace := 1.35) -> void:
	var next := "Idle" if v == Vector2.ZERO else "Walk"
	clock = clock + delta * (pace if next == "Walk" else 1.0) if next == state else 0.0
	state = next
	if state == "Walk": yaw = lerp_angle(yaw, atan2(v.x, v.y), 1.0 - exp(-16.0 * delta))
	model.rotation.y = yaw
	anim.play(state)
	var length := anim.current_animation_length
	var t := fmod(clock, length)
	anim.seek(t, true)
	var first := 0 if state == "Idle" else 4
	var count := 4 if state == "Idle" else 8
	mat.set_shader_parameter("cell", Vector2(first + mini(int(t / length * count), count - 1), posmod(roundi(yaw / (PI / 4.0)), 8)))
