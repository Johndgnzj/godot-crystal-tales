extends Map3D
## 路德的房間（小節 2 的夜晚）：只用來演出，過場用「view 鏡位 秒數」換鏡頭（WorldScene._run_stage）。

const AT := Vector3(6, 0, 0)        ## 房間中線在地圖上的位置
## 鏡位：對準處、俯角、距離
const SHOTS := {
	"wide": [Vector3(-.2, .7, 2.5), 35.0, 12.8],
	"window": [Vector3(.1, .85, 1.3), 35.0, 8.4],
	"sword": [Vector3(.75, .35, 2.2), 35.0, 7.2],
	"bed": [Vector3(1.95, .6, 1.3), 74.0, 6.2],       ## 由上往下看躺著的路德
	"above": [Vector3(1.95, .6, 1.3), 74.0, 8.6],
}
const CANDLE := Vector3(-1.9, 1.0, .85)
const MOON := Color("8fb4ff")

var candle: OmniLight3D
var lit := 1.0                     ## 燭光強度，吹熄後歸零
var lying: Node3D                  ## 躺在床上的路德與被子
var shot := ["wide", "wide"]       ## 從哪個鏡位移到哪個
var move := [1.0, 1.0]             ## 已經過、總秒數


func _map_path() -> String:
	return DIR + "maps/LOFT.json"


func _build() -> void:
	_building("room_loft", AT)
	candle = _light(CANDLE, Color("ffb060"), 2.0, 5.5)
	_light(Vector3(-.15, 1.9, 1.5), MOON, 1.5, 5.5)
	_light(Vector3(1.7, 2.0, 2.0), MOON, .7, 4.5)
	_moonbeam()
	lying = Node3D.new()
	lying.position = AT
	add_child(lying)
	_building("room_loft_quilt", Vector3(0, .07, .14)).reparent(lying, false)
	lying.hide()


func _light(at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.position = AT + at
	o.light_color = color
	o.light_energy = energy
	o.omni_range = reach
	o.omni_attenuation = 1.1
	add_child(o)
	return o


## 窗格落在地板上的月光，和從窗口斜下來的光束。
func _moonbeam() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(v: Array, a: Array):
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(MOON, a[k]))
			st.add_vertex(AT + v[k])
	for i in 2:
		for j in 3:
			var x := -.72 + i * .60; var z := 1.25 + j * .62
			quad.call([Vector3(x + z * .12, .025, z), Vector3(x + .52 + z * .12, .025, z), Vector3(x + .59 + z * .12, .025, z + .54), Vector3(x + .07 + z * .12, .025, z + .54)], [.34, .34, .26, .26])
	for i in 3:
		var x := -.62 + i * .36
		quad.call([Vector3(x, 1.95, .15), Vector3(x + .24, 1.95, .15), Vector3(x + .62, .05, 2.5), Vector3(x + .22, .05, 2.5)], [.11, .11, .0, .0])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _populate() -> void:
	super()
	# 站姿正面圖平放在床上，被子蓋到胸口
	var tex: Texture2D = load(DIR + "heroes/ludo.png")
	var quad := QuadMesh.new()
	quad.size = tex.get_size() / Vector2(12, 8) / 120.0
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = party.ludo.mat.duplicate()
	mi.material_override.set_shader_parameter("cell", Vector2.ZERO)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation.x = -PI / 2
	mi.position = Vector3(1.95, .66, 1.02)
	lying.add_child(mi)


func _set_mood() -> void:
	rig.env.fog_enabled = false
	rig.env.ambient_light_color = Color("7f95cc")
	rig.env.ambient_light_energy = .30
	rig.env.background_color = Color("0b0e1a")
	rig.env.tonemap_exposure = .92
	sun.light_color = MOON
	sun.light_energy = .16
	for m in mats.values():
		m.set_shader_parameter("glow", m.get_meta("glow"))
		m.set_shader_parameter("hero", Vector3(0, 0, 99))   # 室內沒有東西要淡出
	var pane := _mat(_load_tex(DIR + "buildings/tex/lit.png"), Color.WHITE, .3)
	pane.set_shader_parameter("tint", Color(.35, .55, 1.0))   # 窗外是月光
	for h in party.values(): h.mat.set_shader_parameter("tint", .56)
	post.set_shader_parameter("focus", .5)
	post.set_shader_parameter("vivid", .9)


## 過場指令。seconds 0＝直接切；「dark」只吹熄蠟燭、鏡頭不動；俯視床鋪的鏡位會顯示躺著的路德。
func view(to: String, seconds: float) -> void:
	if to == "dark":
		lit = 0.0
		return
	shot = [shot[1], to]
	move = [0.0 if seconds > 0.0 else 1.0, maxf(seconds, 1.0)]
	if to in ["bed", "above"]:
		lying.show()


func _physics_process(delta: float) -> void:
	super(delta)
	if lying.visible: party.ludo.hide()


func _follow(_hero: Vector3, delta: float) -> void:
	move[0] = minf(move[0] + delta, move[1])
	var k := smoothstep(0.0, 1.0, move[0] / move[1])
	var a: Array = SHOTS[shot[0]]; var b: Array = SHOTS[shot[1]]
	var tilt := deg_to_rad(lerpf(a[1], b[1], k))
	var size := get_viewport().get_visible_rect().size
	cam.position = AT + a[0].lerp(b[0], k) + Vector3(0, sin(tilt), cos(tilt)) * lerpf(a[2], b[2], k) * maxf(1.0, 1.75 * size.y / size.x)
	cam.rotation.x = -tilt
	var t := Time.get_ticks_msec() / 1000.0
	candle.light_energy = move_toward(candle.light_energy, 2.0 * lit * (1.0 + .10 * sin(t * 9.0) + .06 * sin(t * 23.0)), delta * 6.0)
