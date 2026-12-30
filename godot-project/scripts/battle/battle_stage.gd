class_name BattleStage
extends Node3D
## 戰鬥的 3D 舞台：場景、光線、鏡頭、雙方單位與特效。沿用地圖（scenes/world/hd2d_trial/）的模型與貼圖，
## 只負責畫面；勝負、傷害、時序由 battle_state_machine.gd 決定。

const MAP := "res://scenes/world/hd2d_trial/"
const LightRig := preload("res://scenes/world/hd2d_trial/hd2d_light.gd")
const PropShader := preload("res://scenes/world/hd2d_trial/prop.gdshader")
const HazeShader := preload("res://scenes/world/hd2d_trial/haze.gdshader")
const FxShader := preload("res://scenes/battle/battle_fx.gdshader")
const ORIGIN := Vector3(20, 0, 20)         ## 地面遮罩以 40×40 公尺取樣，舞台放正中央
const FOV := 26.0
const AIM := Vector3(0, .62, 0)            ## 鏡頭平時看的點
const DIST := 12.8
const SUN := Vector3(-46, -40, 0)
const HERO_POS := {1: [Vector2(2.5, .2)], 2: [Vector2(2.1, .9), Vector2(2.9, -.8)], 3: [Vector2(1.7, 1.0), Vector2(2.75, -.9), Vector2(3.8, .75)], 4: [Vector2(1.9, 1.1), Vector2(2.5, -.7), Vector2(3.7, .9), Vector2(4.2, -.8)]}
const FOE_POS := [Vector2(-1.9, .8), Vector2(-2.9, -.7), Vector2(-3.9, .9), Vector2(-1.5, -1.9), Vector2(-4.5, -1.6)]
const BOSS_POS := [Vector2(-2.7, -.3), Vector2(-1.2, 1.1), Vector2(-4.0, 1.0), Vector2(-1.1, -1.7), Vector2(-4.8, -1.3)]
## 地面、空地、燈光範本、環境光、日光、曝光、霧色、單位明暗、日光色（同 wild_3d.gd 的 THEMES）
const THEMES := {
	"forest": ["forest", "path", "forest", 1.0, .82, .76, "8fae8c", .64, "ffe9c0"],
	"depths": ["forest", "path", "forest", 1.0, .62, .76, "4f7d84", .72, "cfe0dc"],
	"road": ["grass", "path", "coast", 1.0, .74, .72, "a6dcec", .66, "fff0d2"],
	"mine": ["gravel", "minefloor", "overcast", .80, .48, .84, "3a3f4a", .70, "ffdcb0"],
	"cave": ["gravel", "minefloor", "cavern", 1.0, .40, .92, "1b1f2b", .68, "cdc8ff"],
}
const LAMPS := {"lamp": ["ffb56a", 2.4, 7.5], "fire": ["ff9a4a", 2.4, 6.0], "blue": ["58b4ff", 2.0, 5.5], "dark": ["b070ff", 2.6, 7.0], "dim": ["b090ff", 1.1, 6.0], "ember": ["ffc48a", 1.3, 7.0]}

var units: Array[BattleUnit] = []
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var rig := LightRig.new()
var mats := {}
var tex_cache := {}
var rng := RandomNumberGenerator.new()
var theme: Array
var clock := 0.0
var focus := AIM                   ## 鏡頭目標與推近程度，慢慢追過去
var focus_to := AIM
var zoom := .86
var zoom_to := 1.0
var shake := 0.0
var kick := Vector3.ZERO           ## 命中時鏡頭被力道推一下


func setup(enc: String, heroes: Array, foes: Array) -> void:
	var name_ := theme_of(enc)
	theme = THEMES[name_]
	rng.seed = hash(enc)
	position = ORIGIN
	_build_view(name_)
	_build_ground()
	_dress(name_, enc)
	var boss := foes.any(func(f): return f.get("big", false))
	var n := 1
	for i in foes.size():
		var slot := i
		if boss:                   # 頭目站中間，手下圍在旁邊
			slot = 0 if foes[i].get("big", false) else n
			if slot > 0: n += 1
		_add_unit(foes[i], (BOSS_POS if boss else FOE_POS)[slot % 5])
	var spots: Array = HERO_POS[clampi(heroes.size(), 1, 4)]
	for i in heroes.size():
		_add_unit(heroes[i], spots[i])
		if not heroes[i].alive: units[-1].fall()


static func theme_of(enc: String) -> String:
	if enc in ["necro", "prologue_demon"] or "cave" in enc: return "cave"
	if enc.begins_with("mine"): return "mine"
	if enc.begins_with("eforest") or enc.begins_with("bear") or enc.ends_with("_bear") or enc == "ch1_boss": return "depths"
	if enc.begins_with("str") or enc.begins_with("nfr"): return "road"
	return "forest"


func _add_unit(u: Dictionary, at: Vector2) -> void:
	var b := BattleUnit.new()
	add_child(b)
	b.setup(u, deg_to_rad(SUN.y), theme[7])
	b.home = Vector3(at.x, 0, at.y)
	b.position = b.home
	units.append(b)


func unit(u: Variant) -> BattleUnit:
	for b in units:
		if is_same(b.data, u): return b
	return null


# --- 場景 ----------------------------------------------------------------

func _build_view(name_: String) -> void:
	cam.fov = FOV
	cam.near = 1.0
	cam.far = 90
	cam.rotation.x = -BattleUnit.PITCH
	add_child(cam)
	cam.current = true
	sun.rotation_degrees = SUN
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	rig.attach(cam, sun)
	rig.set_look(theme[2])
	rig.env.ambient_light_energy = theme[3]
	sun.light_energy = theme[4]
	sun.light_color = Color(theme[8])
	rig.env.tonemap_exposure = theme[5]
	rig.env.fog_light_color = Color(theme[6])
	rig.env.background_color = Color(theme[6])
	if name_ == "depths":
		rig.env.ambient_light_color = Color("86a9c4")
		rig.env.fog_density *= 1.6
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post := ShaderMaterial.new()
	post.shader = load(MAP + "post.gdshader")
	post.set_shader_parameter("focus", .56)
	r.material = post
	layer.add_child(r)
	_move_camera(0.0)



func _build_ground() -> void:
	# 中央一塊踩實的空地，邊緣不規則
	var img := Image.create(40, 40, false, Image.FORMAT_RGB8)
	for z in 40:
		for x in 40:
			var d := Vector2((x - 19.5) / 6.4, (z - 19.8) / 2.7).length() + rng.randf() * .22
			img.set_pixel(x, z, Color(clampf(1.6 - d, 0, 1), 0, 0))
	var m := ShaderMaterial.new()
	m.shader = load(MAP + "ground.gdshader")
	m.set_shader_parameter("grass", _load_tex(MAP + "tex/%s.png" % theme[0]))
	m.set_shader_parameter("path", _load_tex(MAP + "tex/%s.png" % theme[1]))
	m.set_shader_parameter("mask", ImageTexture.create_from_image(img))
	# 切塊：Compatibility 每個物件最多受 8 盞燈影響
	for z in range(-24, 8, 8):
		for x in range(-20, 20, 8):
			var p := PlaneMesh.new()
			p.size = Vector2(8, 8)
			var mi := MeshInstance3D.new()
			mi.mesh = p
			mi.material_override = m
			mi.position = Vector3(x + 4, 0, z + 4)
			add_child(mi)


func _load_tex(path: String) -> Texture2D:
	if not tex_cache.has(path):
		var img: Image = load(path).get_image()
		if img.is_compressed(): img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		img.generate_mipmaps()
		tex_cache[path] = ImageTexture.create_from_image(img)
	return tex_cache[path]


func _mat(path: String, sway := 0.0, glow := 0.0, self_lit := 0.0) -> ShaderMaterial:
	var key := [path, sway, glow, self_lit]
	if not mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PropShader
		m.set_shader_parameter("tex", _load_tex(path))
		m.set_shader_parameter("fade", 0.0)
		m.set_shader_parameter("sway", sway)
		m.set_shader_parameter("glow", glow)
		m.set_shader_parameter("self_lit", self_lit)
		mats[key] = m
	return mats[key]


## 放一個地圖模型；材質規則同 wild_3d.gd 的 _build_scatter。
func _prop(id: String, x: float, z: float, size := 1.0, yaw := INF, y := 0.0) -> void:
	var tree := ResourceLoader.exists(MAP + "trees/%s.glb" % id)
	var root: Node3D = load(MAP + ("trees/%s.glb" if tree else "buildings/%s.glb") % id).instantiate()
	root.position = Vector3(x, y, z)
	root.rotation.y = rng.randf() * TAU if yaw == INF else yaw
	root.scale = Vector3.ONE * size
	add_child(root)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if tree:
			mi.material_override = _mat(MAP + "trees/%s.png" % ("pine" if id.begins_with("pine") else "oak"), 0.0 if id.begins_with("dead") or id.begins_with("old") else .008)
		else:
			var kind := String(mi.name).get_slice("__", 0)
			mi.material_override = _mat(MAP + "buildings/tex/%s.png" % kind, 0.0, 1.0 if kind == "lit" else 0.0, .9 if kind == "crystal" else 0.0)


func _light(kind: String, x: float, y: float, z: float) -> void:
	var o := OmniLight3D.new()
	o.position = Vector3(x, y, z)
	o.light_color = Color(LAMPS[kind][0])
	o.light_energy = LAMPS[kind][1]
	o.omni_range = LAMPS[kind][2]
	o.omni_attenuation = 1.1
	add_child(o)


## 草簇：直接用地圖的草貼圖立一小片。
func _tufts(count: int, names: Array) -> void:
	var grass_shader := Shader.new()               # 單片草不能重複貼圖，否則根部會從頂端漏出一條線
	grass_shader.code = PropShader.code.replace("repeat_enable", "repeat_disable")
	for i in count:
		var q := QuadMesh.new()
		q.size = Vector2(.8, .6) * rng.randf_range(.8, 1.25)
		q.center_offset = Vector3(0, q.size.y / 2, 0)
		q.orientation = PlaneMesh.FACE_Z
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = _mat(MAP + "tex/%s.png" % names[rng.randi() % names.size()], .06)
		mi.material_override.shader = grass_shader
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var at := Vector2.ZERO
		while Vector2(at.x / 6.0, at.y / 2.4).length() < 1.0: at = Vector2(rng.randf_range(-8, 8), rng.randf_range(-6, 3.6))
		mi.position = Vector3(at.x, 0, at.y)
		add_child(mi)


func _dress(name_: String, enc: String) -> void:
	var pick := func(a: Array): return a[rng.randi() % a.size()]
	var near := func(v: float) -> float: return rng.randf_range(-v, v)
	match name_:
		"forest", "road", "depths":
			var trees := ["oak_0", "oak_1", "pine_0", "pine_1"] if name_ != "depths" else ["pine_0", "pine_1", "old_tree", "dead_0", "oak_1", "pine_0"]
			for row in 4:                                    # 後方一層層往裡退的樹牆
				for i in 7:
					_prop(pick.call(trees), (i - 3) * 3.3 + near.call(.9) + (row % 2) * 1.5, -4.6 - row * 2.9 + near.call(.7), rng.randf_range(.85, 1.15))
			for s in [-1, 1]:
				_prop(pick.call(trees), s * rng.randf_range(7.4, 8.0), -.6 + near.call(.8))
				_prop(pick.call(["bush_0", "bush_1"]), s * rng.randf_range(5.7, 6.4), 1.9 + near.call(.4))
				_prop(pick.call(["boulder_0", "boulder_1", "stump_0"]), s * rng.randf_range(5.0, 6.2), -2.3 + near.call(.4))
			for x in [-4.6, -1.2, 2.4, 5.0]: _prop(pick.call(["bush_0", "bush_1", "mushrooms", "stump_1"]), x + near.call(.7), -3.2 + near.call(.3))
			_prop(pick.call(["log_0", "log_1"]), near.call(1.5), -3.0, 1.0, .1)
			_tufts(46, ["tuft0", "tuft1", "tuft2"] if name_ == "road" else ["tuft3", "tuft4", "tuft5", "fern", "tuft1"])
			if enc.begins_with("bear"): _prop("honeycomb", -.6, -3.4)
			if "boss" in enc:                                # 哥布林的營地
				_prop("tent", -4.6, -3.6, 1.0, .3)
				_prop("totem", -1.4, -3.2, 1.0, 0)
				_prop("campfire", 1.0, -3.0)
				_prop("crates", 3.2, -3.3)
				_light("fire", 1.0, 1.0, -2.6)
			_haze(Color("ffe9a8", .16) if name_ != "depths" else Color("b9d6d0", .14), name_ != "depths")
		"mine":
			_rock_wall()
			for x in [-5.4, 0.2, 5.6]: _prop("mine_strut", x, -3.5, 1.0, 0)
			for x in [-2.7, 3.0]:
				_prop("mine_lamp", x, -3.3, 1.0, 0)
				_light("lamp", x, 1.7, -2.6)
			for i in 14: _prop("rail", -6.5 + i, -2.5, 1.0, PI / 2)
			_prop("mine_cart", -4.0, -2.5, 1.0, PI / 2)
			_prop("ore_pile", 4.6, -2.9)
			_prop("crates", 6.4, -1.6)
			_prop("crystal_blue", -6.6, -1.4)
			_prop("boulder_1", 6.2, 1.8)
			_prop("boulder_2", -6.0, 1.7)
			for i in 10: _prop("pebble", near.call(6.5), [-1.9, 2.1][i % 2] + near.call(.4))
			_haze(Color("ffcf9a", .05), false)
		"cave":
			_rock_wall()
			var dark := enc in ["necro", "prologue_demon"]
			for x in [-6.6, -4.9, 4.4, 6.5]: _prop(pick.call(["stalagmite_0", "stalagmite_1"]), x, -2.6 + near.call(.6))
			for x in [-3.6, 2.9]: _prop("crystal_dark" if dark else "crystal_blue", x, -3.2)
			for x in [-6.4, 6.3]: _prop("crystal_dark" if dark else "crystal_blue", x, .9)
			_light("dark" if dark else "blue", -3.4, 1.4, -2.2)
			_light("dark" if dark else "blue", 3.0, 1.4, -2.2)
			_light("ember", 3.4, 2.2, 2.4)
			_light("dim" if dark else "blue", -2.6, 2.4, 2.2)
			if enc == "necro":
				_prop("dark_altar", -.4, -3.3, 1.0, 0)
				_light("dark", -.4, 1.8, -2.2)
				for i in 4: _prop("bones", near.call(5.0), [-2.0, 2.0][i % 2] + near.call(.3))
			for i in 8: _prop("pebble", near.call(6.5), [-1.9, 2.1][i % 2] + near.call(.4))
			_haze(Color("9b7cff", .10) if dark else Color("9fb8ff", .07), true)


## 岩壁：崖壁塊放大疊三層往後退。
func _rock_wall() -> void:
	for row in 3:
		for i in 9:
			_prop("cliff_%d" % (rng.randi() % 4), (i - 4 + row * .5 - .5) * 1.95, -5.4 - row * 1.5 + rng.randf_range(-.35, .35), 2.3, 0, row * 1.9)
	for s in [-1, 1]:
		for z in 3: _prop("boulder_%d" % (rng.randi() % 3), s * (7.6 + rng.randf() * .6), -3.6 + z * 1.6, 1.7)


func _haze(color: Color, shaft: bool) -> void:
	for i in 6:
		var q := QuadMesh.new()
		q.size = Vector2(2.4, 8.5) if shaft else Vector2(12, 2.8)
		var m := ShaderMaterial.new()
		m.shader = HazeShader
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("shaft", 1.0 if shaft else 0.0)
		m.set_shader_parameter("phase", i * 1.7)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(-6.5 + i * 2.7, 3.2 if shaft else .8, -2.6 - (i % 3) * 1.6)
		if shaft: mi.rotation.z = .42
		add_child(mi)
	var p := _particles(Color("fff3b8") if shaft else Color("c8d8e0"), 40, 7.0)
	p.one_shot = false
	p.explosiveness = 0.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(8, 1.8, 4)
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = .06
	p.initial_velocity_max = .25
	p.position = Vector3(0, 1.8, -1)
	p.emitting = true


# --- 鏡頭 ----------------------------------------------------------------

func _process(delta: float) -> void:
	delta /= Engine.time_scale             # 停格時鏡頭照樣震動
	clock += delta
	_move_camera(delta)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


## 命中停格：整個畫面幾乎靜止 time 秒（真實時間）。
func freeze(time: float) -> void:
	Engine.time_scale = .04
	await get_tree().create_timer(time, true, false, true).timeout
	Engine.time_scale = 1.0


func _move_camera(delta: float) -> void:
	focus = focus.lerp(focus_to, 1.0 - exp(-5.0 * delta))
	zoom = lerpf(zoom, zoom_to, 1.0 - exp(-4.0 * delta))
	shake = maxf(0.0, shake - delta * 1.6)
	kick = kick.lerp(Vector3.ZERO, 1.0 - exp(-14.0 * delta))
	var view := get_viewport().get_visible_rect().size
	# 比 16:9 窄的平板：拉遠到左右範圍不變
	var far := DIST * maxf(1.0, 16.0 / 9.0 / (view.x / view.y))
	var sway := Vector3(sin(clock * .35) * .07, sin(clock * .5) * .03, 0)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * .22 + kick
	cam.position = focus + sway + jolt + Vector3(0, sin(BattleUnit.PITCH), cos(BattleUnit.PITCH)) * far / zoom
	rig.focus([position], 1.5, false, delta, 10.0)


## 鏡頭往某個單位靠過去；null＝回到全景。
func look(at: Variant, close := 1.0) -> void:
	focus_to = AIM if at == null else AIM.lerp(at as Vector3, .30)
	zoom_to = close


func to_screen(p: Vector3) -> Vector2:
	return cam.unproject_position(to_global(p))


# --- 特效 ----------------------------------------------------------------

func _particles(color: Color, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = .92
	p.emitting = false
	p.direction = Vector3.UP
	p.spread = 180.0
	var dot := QuadMesh.new()
	dot.size = Vector2.ONE * .035
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	dot.material = m
	p.mesh = dot
	p.scale_amount_min = .6
	p.scale_amount_max = 1.5
	var fade := Curve.new()
	for k in [Vector2(0, 1), Vector2(.55, .85), Vector2(1, 0)]: fade.add_point(k)
	p.scale_amount_curve = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## 一次性的噴濺；speed 為初速，gravity 往下（負值往上飄）。
func burst(at: Vector3, color: Color, amount := 18, speed := 3.0, gravity := 7.0, life := .55, spread_box := 0.0) -> void:
	var p := _particles(color, amount, life)
	p.position = at
	p.initial_velocity_min = speed * .35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -gravity, 0)
	if spread_box > 0.0:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(spread_box, .15, spread_box * .5)
		p.explosiveness = .3
		p.spread = 20.0
	p.emitting = true
	get_tree().create_timer(life * 2.0).timeout.connect(p.queue_free)


## 一片特效面：kind 見 battle_fx.gdshader。
func card(at: Vector3, kind: int, size: Vector2, color: Color, time: float, turn := 0.0, side := 1.0, from := 0.0) -> void:
	var q := QuadMesh.new()
	q.size = size
	var m := ShaderMaterial.new()
	m.shader = FxShader
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("side", side)
	m.set_shader_parameter("grid", (size * 43.0).round())      # 和角色圖相近的顆粒
	m.render_priority = 3
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at + Vector3(0, sin(BattleUnit.PITCH), cos(BattleUnit.PITCH)) * .5    # 沿視線往前，畫面上不偏移
	mi.rotation = Vector3(-BattleUnit.PITCH, 0, turn)
	add_child(mi)
	var t := create_tween()
	t.tween_method(func(v: float): m.set_shader_parameter("t", v), from, 1.0, time)
	t.tween_callback(mi.queue_free)


func flash_light(at: Vector3, color: Color, energy := 3.0, time := .35) -> void:
	var o := OmniLight3D.new()
	o.position = at + Vector3(0, .3, 1.0)
	o.light_color = color
	o.light_energy = energy * .45
	o.omni_range = 5.0
	add_child(o)
	var t := create_tween()
	t.tween_property(o, "light_energy", 0.0, time)
	t.tween_callback(o.queue_free)


## 打中的畫面效果。kind：slash／stab／claw／blunt／burst／magic／heal／buff。
func hit(b: BattleUnit, kind: String, crit := false, by: BattleUnit = null) -> void:
	var blade: Variant = by.blade_tip(by.anim) if by else null
	var at := b.chest()
	if blade != null: at.y = clampf(by.at_height(blade.y).y, b.at_height(b.top * .3).y, b.at_height(b.top * .75).y)      # 落在刀砍到的高度
	var left := 1.0 if b.data.side == "hero" else -1.0       # 力道往哪邊去
	var big := 1.35 if crit else 1.0
	var swing := at + Vector3(-left * .62, 0, 0)            # 弧光的圓心在出手的人那邊，刀路才會劃過目標
	match kind:
		"slash":
			if blade == null: card(swing, 0, Vector2(2.2, 2.2) * big, Color("ffd98a"), .30, 0.0, -left)
			else: _cut(at, left, 1.0 * big, Color("ffe2a0"))
			burst(at, Color("fff0c0"), 16)
			flash_light(at, Color("ffe0a0"))
		"slash_all":
			if blade == null: card(swing, 0, Vector2(2.6, 1.3) * big, Color("ff9a5c"), .34, 0.0, -left)
			else: _cut(at, left, big, Color("ffb070"), .1)
			burst(at, Color("ffb070"), 14)
			flash_light(at, Color("ffb070"), 2.0)
		"heavy":
			if blade == null: card(swing, 0, Vector2(2.9, 2.9) * big, Color("ff7a4a"), .36, 0.0, -left)
			else: _cut(at, left, 1.25 * big, Color("ffb070"))
			card(at, 2, Vector2(2.6, 2.6), Color("ffb070", .75), .30, 0.0, 1.0, .35)
			burst(at, Color("ffb878"), 28, 4.4)
			burst(b.position + Vector3(0, .1, .3), Color("8a7458"), 14, 2.4, 3.0)
			flash_light(at, Color("ff9a60"), 5.0, .45)
		"stab":
			card(at + Vector3(left * .7, 0, 0), 1, Vector2(2.4, .8) * big, Color("a8e4ff"), .22, 0.0, -left, .2)
			card(at, 4, Vector2(.85, .85) * big, Color("dff6ff"), .18)
			burst(at, Color("dff6ff"), 14)
			flash_light(at, Color("a8e4ff"))
		"gale":
			for i in [1, 0, 2]: get_tree().create_timer(.06 if i != 1 else .0).timeout.connect(func(): card(at + Vector3(left * .8, (i - 1) * .28, 0), 1, Vector2(3.0, .8), Color("8cf0d0"), .24, (i - 1) * .22, -left, .2))
			card(at, 4, Vector2(1.2, 1.2), Color("dffff2"), .24)
			burst(at, Color("b0ffe0"), 24, 4.2)
			flash_light(at, Color("8cf0d0"), 4.0)
		"claw":
			for i in 3: card(swing + Vector3((i - 1) * .26, 0, 0), 0, Vector2(1.7, 1.9) * big, Color("ff6a5a"), .28, 0.0, -left)
			burst(at, Color("ff9a80"), 14)
			flash_light(at, Color("ff8070"), 2.4)
		"magic", "dark":
			var c := Color("b070ff") if kind == "dark" else Color("70b8ff")
			card(b.position + Vector3(0, 1.75, 0), 3, Vector2(1.7, 3.4), c, .55)
			card(at, 2, Vector2(2.1, 2.1), c, .42)
			burst(at, c.lightened(.3), 26, 3.4, -1.0, .7)
			flash_light(at, c, 5.0, .55)
		"buff":
			card(b.position + Vector3(0, 1.6, 0), 3, Vector2(1.3, 3.0), Color("ffd98a"), .7)
			card(at, 2, Vector2(1.9, 1.9), Color("ffe6a8", .8), .4)
			burst(b.position + Vector3(0, .1, .4), Color("fff0b8"), 18, 1.7, -1.2, .9, .5)
			flash_light(at, Color("ffe0a0"), 2.6, .7)
		"heal":
			card(b.position + Vector3(0, 1.6, 0), 3, Vector2(1.3, 3.0), Color("8cf09a"), .8)
			burst(b.position + Vector3(0, .1, .4), Color("d8ffb0"), 26, 1.7, -1.2, 1.0, .5)
			flash_light(at, Color("a0ffb0"), 2.6, .8)
		_:
			card(at, 4, Vector2(1.5, 1.5) * big, Color("fff0d0"), .22)
			card(at, 2, Vector2(1.7, 1.7) * big, Color("ffd8a0"), .28)
			burst(at, Color("ffe8c0"), 14)
			flash_light(at, Color("ffe0b0"), 2.4)
	if kind in ["heal", "buff"]: return
	# 力道方向的火花、被打退並後仰，再站回來
	var heavy := crit or kind in ["heavy", "gale"]
	_sparks(at, left, heavy)
	b.flash(Color(1, 1, 1, .8), .16)
	b.rattle = .07 if heavy else .045
	if not b.gone: b.play("hurt")
	var push := (.62 if heavy else .38) * (.45 if b.data.get("big", false) else 1.0)
	var t := create_tween()
	t.tween_property(b, "position:x", b.home.x + left * push, .09).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(b, "rotation:z", -left * (.20 if heavy else .12), .07)
	t.tween_callback(func(): dust(b.position))
	t.tween_interval(.10)
	t.tween_property(b, "position:x", b.home.x, .26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(b, "rotation:z", 0.0, .18)


## 刀口：一道斜劃過目標的亮痕，turn 為傾斜角。
func _cut(at: Vector3, left: float, size: float, color: Color, turn := .55) -> void:
	card(at, 1, Vector2(2.0, .5) * size, color, .20, -turn * left, -left, .32)      # 由高往低劃，方向和刀一致
	card(at, 4, Vector2(.95, .95) * size, Color("fff4d8"), .16)


## 往力道方向噴的長條火花。
func _sparks(at: Vector3, left: float, heavy: bool) -> void:
	var p := _particles(Color("ffe9b0"), 26 if heavy else 14, .34)
	(p.mesh as QuadMesh).size = Vector2(.028, .15)
	(p.mesh.material as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	p.particle_flag_align_y = true
	p.position = at
	p.direction = Vector3(left, .45, 0)
	p.spread = 42.0
	p.flatness = 1.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 9.0 if heavy else 6.5
	p.damping_min = 9.0
	p.damping_max = 14.0
	p.gravity = Vector3(0, -6, 0)
	p.emitting = true
	get_tree().create_timer(.8).timeout.connect(p.queue_free)


## 閃開：往後跳一步。
func dodge(b: BattleUnit) -> void:
	var t := create_tween()
	t.tween_property(b, "position:x", b.home.x + (.7 if b.data.side == "hero" else -.7), .10).set_ease(Tween.EASE_OUT)
	t.tween_interval(.12)
	t.tween_property(b, "position:x", b.home.x, .2)


func dust(at: Vector3) -> void:
	burst(at + Vector3(0, .08, .4), Color("a8946c") if theme[0] != "gravel" else Color("8a8c94"), 8, 1.3, 1.5, .5)


# --- 行動演出 ------------------------------------------------------------

## 演出一次行動，回傳 [打中的秒數, 整段秒數]。targets 為空＝原地。
func act(b: BattleUnit, name_: String, targets: Array, melee: bool) -> Array:
	var rate := 1.0
	if not melee or targets.is_empty():
		b.play(name_, rate)
		var mid := b.home
		for t in targets: mid += (t.home - b.home) * .5 / targets.size()      # 出手的人和目標都留在畫面內
		look(mid + Vector3(0, .6, 0), 1.05)
		_aura(b, name_)
		var back := create_tween()
		back.tween_interval(b.length(name_, rate))
		back.tween_callback(func(): look(null))
		return [b.contact(name_, rate), b.length(name_, rate) + .1]
	var goal := Vector3.ZERO
	for t in targets: goal += t.home / targets.size()
	var dir := -1.0 if b.data.side == "hero" else 1.0
	var reach := .75 + .35 * maxf(b.top, targets[0].top) if targets.size() == 1 else 2.2
	# 有刀的資料：站到劍尖剛好穿進目標身體的地方；先停在一步外蓄力，出手才撲上去
	var tip: Variant = b.blade_tip(name_)
	if tip != null and targets.size() == 1: reach = maxf(absf(tip.x) - .15, .5)
	var leap := .55 if tip != null else .30
	goal += Vector3(-dir * reach, 0, .12)
	var ready: Vector3 = goal - Vector3(dir * leap, 0, 0)
	var run := clampf(b.home.distance_to(ready) / 15.0, .16, .34)
	if b.has_anim("run"): b.play("run", 1.3)
	dust(b.position)
	look(goal + Vector3(0, .5, 0), 1.16)
	var hit_at := run + b.contact(name_, rate)
	var total := run + b.length(name_, rate)
	var t := create_tween()
	t.tween_property(b, "position", ready, run).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_callback(func(): b.play(name_, rate, "idle"); dust(b.position))
	t.tween_interval(b.contact(name_, rate) - .11)
	t.tween_callback(func(): dust(b.position))
	t.tween_property(b, "position", goal, .10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_interval(b.length(name_, rate) - b.contact(name_, rate) + .03)
	t.tween_callback(func(): look(null))
	# 往後跳回原位
	t.tween_method(func(v: float): b.position = goal.lerp(b.home, v) + Vector3(0, sin(v * PI) * .35, 0), 0.0, 1.0, .24)
	t.tween_callback(func(): dust(b.position))
	return [hit_at, total + .28]


## 施法時腳下的光環與聚光。
func _aura(b: BattleUnit, name_: String) -> void:
	if name_ == "attack": return
	var c := Color("ffe08a") if b.data.side == "hero" else Color("a060ff")
	card(b.position + Vector3(0, .25, 0), 2, Vector2(2.4, 1.1), c, .5)
	burst(b.position + Vector3(0, .1, .3), c, 18, 1.6, -2.0, .8, .5)
	flash_light(b.chest(), c, 2.4, .7)


## 打中的瞬間：停格、鏡頭往力道方向一推、震動、推近。power：0 普通、1 會心或重擊、2 打倒。
func impact(attacker: BattleUnit, power: int) -> void:
	shake = maxf(shake, [.45, .85, 1.0][power])
	kick = Vector3((-1.0 if attacker.data.side == "hero" else 1.0) * [.10, .20, .24][power], -.04, 0)
	zoom *= [1.025, 1.06, 1.08][power]
	freeze([.07, .12, .16][power])


func victory() -> void:
	look(Vector3(5.5, .9, .4), 1.28)
	for b in units:
		if b.data.side == "hero" and not b.gone: b.play("win", 1.0, "")
