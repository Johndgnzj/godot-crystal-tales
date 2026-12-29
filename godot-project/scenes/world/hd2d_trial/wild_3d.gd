extends Map3D
## 野外與礦坑地圖。內容來自 maps/<場景 id>.json（tools/hd2d_wild_data.py 由藍圖產生）。

const HazeShader := preload("res://scenes/world/hd2d_trial/haze.gdshader")
const EDGE := -9                ## level 陣列起點
const TILE := 12.0              ## 植被分區邊長：鏡頭外的整區不畫
## 主題：草地貼圖、路面貼圖、燈光範本、環境光、日光、曝光、霧色、角色明暗、日光色、隊伍提燈亮度
const THEMES := {
	"forest": ["forest", "cobble", "forest", .95, .80, .74, "8fae8c", .62, "ffe9c0", 0.0],
	"depths": ["forest", "path", "forest", 1.10, .62, .74, "5d8c8c", .60, "c4e0e2", .9],
	"road": ["grass", "path", "coast", 1.0, .74, .72, "a6dcec", .66, "fff0d2", 0.0],
	"mine": ["gravel", "minefloor", "overcast", .74, .46, .80, "4b5361", .60, "ffdcb0", .5],
	"cave": ["gravel", "minefloor", "cavern", .95, .22, .84, "20242f", .58, "9fb4ff", 1.7],
}
const LAMPS := {"lamp": ["ffb56a", 2.2, 6.5], "fire": ["ff9a4a", 2.4, 6.0], "blue": ["58b4ff", 1.7, 4.5], "dark": ["b070ff", 2.2, 6.0]}
const CARDS := {"tuft0": Vector2(.8, .6), "tuft1": Vector2(.8, .6), "tuft2": Vector2(.8, .6), "tuft3": Vector2(.85, .62), "tuft4": Vector2(.85, .62), "tuft5": Vector2(.85, .62), "fern": Vector2(1.2, .87)}
const FLAT := ["rail", "mine_planks", "ritual"]     ## 貼地的東西，走過時不淡出

var theme: Array
var lantern: OmniLight3D       ## 礦坑裡隊伍提的燈


func _map_path() -> String:
	return DIR + "maps/%s.json" % world.scene_id


func _build() -> void:
	theme = THEMES[map.theme]
	_build_ground()
	for id: String in map.scatter: _build_scatter(id, map.scatter[id])
	for l in map.lights:
		var o := OmniLight3D.new()
		o.position = Vector3(l[0], l[1], l[2])
		o.light_color = Color(LAMPS[l[3]][0])
		o.light_energy = LAMPS[l[3]][1]
		o.omni_range = LAMPS[l[3]][2]
		o.omni_attenuation = 1.1
		add_child(o)


func _build_ground() -> void:
	var img := Image.create(40, 40, false, Image.FORMAT_RGB8)
	for z in 40:
		for x in 40:
			var c: String = map.terrain[z][x]
			var road := c in "dB"
			# 礦坑：靠岩壁的一圈鋪碎石
			if theme[1] == "minefloor" and road:
				for o in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					if _terrain(x + o[0], z + o[1]) == "^": road = false
			img.set_pixel(x, z, Color(1.0 if road else 0.0, 1.0 if c == "f" else 0.0, 0.0))
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "ground.gdshader")
	m.set_shader_parameter("grass", _own(theme[0]))
	m.set_shader_parameter("path", _own(theme[1]))
	if theme[1] == "minefloor": m.set_shader_parameter("span", 7.0)
	m.set_shader_parameter("mask", ImageTexture.create_from_image(img))
	var n: int = map.level.size()
	# 切成 5 公尺小塊：Compatibility 每個物件最多受 8 盞燈影響
	for gz in range(0, n, 5):
		for gx in range(0, n, 5):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_normal(Vector3.UP)
			for z in range(gz, mini(gz + 5, n)):
				for x in range(gx, mini(gx + 5, n)):
					var p := Vector3(x + EDGE, int(map.level[z][x]), z + EDGE)
					if _terrain(p.x, p.z) == "~": continue
					for o in [Vector3.ZERO, Vector3.RIGHT, Vector3(1, 0, 1), Vector3.ZERO, Vector3(1, 0, 1), Vector3.BACK]: st.add_vertex(p + o)
			var mesh := st.commit()
			if mesh.get_surface_count() == 0: continue
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = m
			add_child(mi)
	if map.terrain.any(func(row): return "~" in row): _build_water()


func _terrain(x: float, z: float) -> String:
	return map.terrain[clampi(int(z), 0, 39)][clampi(int(x), 0, 39)]


func _build_water() -> void:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "water.gdshader")
	var pm := PlaneMesh.new()
	pm.size = Vector2(58, 58)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = m
	mi.position = Vector3(20, -.28, 20)
	add_child(mi)


## 同一種模型依區塊各用一個 MultiMesh；資料欄位＝x, y, z, 轉角, 橫縮放, 高縮放, 明暗
func _build_scatter(id: String, items: Array) -> void:
	var parts := []     # [網格, 材質]
	if CARDS.has(id):
		var tex := _own(id)
		parts.append([_card(tex, CARDS[id].x, CARDS[id].y), _mat(tex, Color.WHITE, 0.0, .06, false)])
	else:
		var tree := ResourceLoader.exists(DIR + "trees/%s.glb" % id)
		var root: Node = load(DIR + ("trees/%s.glb" if tree else "buildings/%s.glb") % id).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D"):
			var mat: ShaderMaterial
			if tree: mat = _mat(_load_tex(DIR + "trees/%s.png" % ("pine" if id.begins_with("pine") else "oak")), Color.WHITE, 0.0, .0 if id.begins_with("dead") or id.begins_with("old") else .008)
			else:
				var kind := String(mi.name)
				mat = _mat(_load_tex(DIR + "buildings/tex/%s.png" % kind), Color.WHITE, 1.0 if kind == "lit" else 0.0, 0.0, not id in FLAT)
				if kind == "crystal": mat.set_shader_parameter("self_lit", .9)
			parts.append([mi.mesh, mat])
		root.free()
	var tiles := {}
	for i in items:
		var key := Vector2i(floori(i[0] / TILE), floori(i[2] / TILE))
		if not tiles.has(key): tiles[key] = [[], []]
		tiles[key][0].append(Transform3D(Basis(Vector3.UP, i[3]).scaled_local(Vector3(i[4], i[5], i[4])), Vector3(i[0], i[1], i[2])))
		tiles[key][1].append(Color(i[6], i[6], i[6]))
	for t in tiles.values():
		for p in parts: _scatter(p[0], p[1], t[0], t[1], not CARDS.has(id))


func _set_mood() -> void:
	rig.set_look(theme[2])
	rig.env.ambient_light_energy = theme[3]
	sun.light_energy = theme[4]
	sun.light_color = Color(theme[8])
	if map.theme == "depths":      # 東之森深處：偏冷、霧重
		rig.env.ambient_light_color = Color("a4bcc0")
		rig.env.fog_density *= 2.2
	rig.env.tonemap_exposure = theme[5]
	rig.env.fog_light_color = Color(theme[6])
	rig.env.background_color = Color(theme[6])
	for m in mats.values(): m.set_shader_parameter("glow", m.get_meta("glow"))
	for h in party.values() + folk: h.mat.set_shader_parameter("tint", theme[7])
	_build_air()


func _follow(hero: Vector3, delta: float) -> void:
	super(hero, delta)
	if theme[9] == 0.0: return
	if lantern == null:
		lantern = OmniLight3D.new()
		lantern.light_color = Color("ffca8c")
		lantern.light_energy = theme[9]
		lantern.omni_range = 9.0
		lantern.omni_attenuation = .8
		add_child(lantern)
	lantern.position = hero + Vector3(.4, 2.4, 1.6)


## 林間光柱與薄霧、飄浮的光點
func _build_air() -> void:
	var kind: String = map.theme
	var ray := kind in ["forest", "depths", "cave"]
	for i in 9 if ray else 0:
		var q := QuadMesh.new()
		var shaft := kind == "forest" or i % 2 == 0 and kind == "cave"
		q.size = Vector2(2.6, 9.0) if shaft else Vector2(13, 3.2)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		var m := ShaderMaterial.new()
		m.shader = HazeShader
		m.set_shader_parameter("color", Color("ffe9a8", .16) if kind == "forest" else Color("9fb8ff", .07) if kind == "cave" else Color("b9d6d0", .20))
		m.set_shader_parameter("shaft", 1.0 if shaft else 0.0)
		m.set_shader_parameter("phase", i * 1.7)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(5.0 + (i * 13) % 31, 3.4 if shaft else .9, 6.0 + i * 3.6)
		if shaft: mi.rotation.z = .42
		add_child(mi)
	var p := CPUParticles3D.new()
	p.amount = 46
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(11, 1.6, 7)
	p.direction = Vector3(1, .2, 0)
	p.spread = 60.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = .08
	p.initial_velocity_max = .30
	var dot := QuadMesh.new()
	dot.size = Vector2.ONE * .05
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.albedo_color = {"forest": Color("fff3b8"), "depths": Color("c4ff9a"), "road": Color("fffdf0"), "mine": Color("b8a892"), "cave": Color("9fb4ff")}[kind]
	dot.material = dm
	p.mesh = dot
	var fade := Curve.new()
	for k in [Vector2(0, 0), Vector2(.3, 1), Vector2(.7, 1), Vector2(1, 0)]: fade.add_point(k)
	p.scale_amount_curve = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0, -10.4, -15.0)      # 鏡頭前方的地面附近
	p.rotation.x = PITCH
	cam.add_child(p)
