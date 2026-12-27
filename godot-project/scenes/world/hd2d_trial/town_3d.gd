extends Node3D
## 芳蕾鎮 HD-2D 試驗場景（獨立場景，不接劇情／存檔／SceneRouter）。
## 版面來自 town_map.json（由 map-def.json 的 40x40 藍圖與 props 轉出，1 格＝1 公尺）。
## 操作：方向鍵或左下搖桿移動；T 切換白天／夜晚，F 開關景深，B 鳥瞰。

const DIR := "res://scenes/world/hd2d_trial/"
const CHAR := "res://assets/char/"
const WORLD := "res://assets/props/world/"
const LightRig := preload("res://scenes/world/hd2d_trial/hd2d_light.gd")
const PropShader := preload("res://scenes/world/hd2d_trial/prop.gdshader")
const PLATEAU := 1.2
const RADIUS := 0.26
const SPEED := 5.0
const PX := 0.0285          ## 角色每像素公尺
const CELL := 0.125         ## 碰撞點陣解析度
const PARTY := ["ludo", "marin", "alan"]
## 素材裁切座標（以去掉透明邊後的圖為準）：wall=[x0,x1,屋簷y,底y]
## gables=[中心x,半寬,簷y,尖y,底y,前凸公尺]；底y 等於屋簷表示門廊，與牆面相接。
const HOUSES := {
	"house_cottage_floret_a": {"wall": [3, 72, 58, 89], "sy": 1.75, "roof": [55, 25, 70, 53], "src": "building_smithy_floret_a", "tint": "b9b3aa", "gables": [[28, 17, 57, 42, 58, .22]], "chimney": 54},
	"building_shrine_floret_a": {"wall": [3, 94, 112, 155], "sy": 1.7, "roof": [68, 72, 24, 34], "gables": [[48, 19, 112, 92, 112, .3]], "tower": true},
	"building_mayor_floret_a": {"wall": [2, 148, 82, 124], "sy": 1.65, "roof": [100, 32, 45, 44], "gables": [[33, 26, 82, 58, 82, .45], [76, 15, 65, 50, 75, 0]], "chimney": 130},
	"building_shop_floret_a": {"wall": [2, 150, 56, 120], "sy": 1.3, "roof": [5, 24, 110, 28], "gables": [], "chimney": 130, "awning": [48, 60, 137, 77]},
	"building_smithy_floret_a": {"wall": [2, 165, 82, 143], "sy": 1.3, "roof": [55, 25, 70, 53], "gables": [[36, 13, 58, 44, 70, 0]], "chimney": 140},
	"building_guild_floret_a": {"wall": [0, 195, 72, 123], "sy": 1.55, "roof": [55, 25, 70, 53], "src": "building_smithy_floret_a", "gables": [[97, 32, 77, 46, 82, .4], [39, 12, 54, 42, 64, 0], [155, 12, 54, 42, 64, 0]], "chimney": 14},
	"building_inn_floret_a": {"wall": [20, 174, 72, 139], "sy": 1.3, "roof": [55, 25, 70, 53], "src": "building_smithy_floret_a", "gables": [[46, 16, 65, 50, 72, .12], [93, 31, 79, 53, 80, .3], [142, 13, 55, 46, 65, 0]], "chimney": 155, "awning": [125, 98, 165, 113]},
}

var map: Dictionary
var hero: Node3D
var party: Array[AnimatedSprite3D] = []
var trail: Array[Vector3] = []
var facing := "Down"
var cam: Camera3D
var sun: DirectionalLight3D
var rig := LightRig.new()
var post: ShaderMaterial
var night := false
var overview := false
var solid := PackedByteArray()
var mats: Dictionary = {}
var tex_cache: Dictionary = {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 11
	map = JSON.parse_string(FileAccess.get_file_as_string(DIR + "town_map.json"))
	_bake_solids()
	_build_ground()
	_build_cliffs()
	_build_forest()
	_build_props()
	_build_people()
	_build_view()
	set_night(false)
	_follow(0.0)


# --- 通行 ---------------------------------------------------------------

func _bake_solids() -> void:
	var n := int(40 / CELL)
	solid.resize(n * n)
	for s in map.solids:
		for z in range(maxi(0, int(ceilf(s.z / CELL - .5))), mini(n, int(ceilf(s.Z / CELL - .5)))):
			for x in range(maxi(0, int(ceilf(s.x / CELL - .5))), mini(n, int(ceilf(s.X / CELL - .5)))):
				solid[z * n + x] = 1


func height_at(z: float) -> float:
	return PLATEAU * clampf((9.0 - z) / 2.0, 0.0, 1.0)


func can_stand(x: float, z: float) -> bool:
	var n := int(40 / CELL)
	for i in 8:
		var a := i * PI / 4.0
		var c := Vector2i(int(floorf((x + cos(a) * RADIUS) / CELL)), int(floorf((z + sin(a) * RADIUS) / CELL)))
		if c.x < 0 or c.y < 0 or c.x >= n or c.y >= n or solid[c.y * n + c.x] == 1:
			return false
	return true


func walk(d: Vector2) -> bool:
	var p := hero.position
	var steps := maxi(1, int(ceilf(d.length() / .08)))
	for i in steps:
		if can_stand(p.x + d.x / steps, p.z): p.x += d.x / steps
		if can_stand(p.x, p.z + d.y / steps): p.z += d.y / steps
	p.y = height_at(p.z)
	var moved := hero.position.distance_to(p) > .001
	hero.position = p
	return moved


# --- 材質與網格小工具 ----------------------------------------------------

func _region(path: String, r: Rect2i, trim := false) -> Texture2D:
	var key := path + str(r)
	if not tex_cache.has(key):
		var img: Image = load(path).get_image()
		if img.is_compressed(): img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		if trim: img = img.get_region(img.get_used_rect())
		if r.size.x > 0: img = img.get_region(r)
		img.generate_mipmaps()
		tex_cache[key] = ImageTexture.create_from_image(img)
	return tex_cache[key]


func _mat(tex: Texture2D, tint := Color.WHITE, glow := 0.0, sway := 0.0, fade := true) -> ShaderMaterial:
	var key := [tex, tint, glow, sway, fade]
	if not mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PropShader
		m.set_shader_parameter("tex", tex)
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("sway", sway)
		m.set_shader_parameter("fade", 1.0 if fade else 0.0)
		m.set_meta("glow", glow)
		mats[key] = m
	return mats[key]


func _own(name_: String) -> Texture2D:
	return _region(DIR + "tex/" + name_ + ".png", Rect2i())


## 以頂點與 UV 組面；每個 polygon 為凸多邊形（扇形展開），法線朝外由呼叫端給定。
func _polys(parent: Node3D, mat: Material, polys: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in polys:
		for i in range(1, p.v.size() - 1):
			for k in [0, i, i + 1]:
				st.set_normal(p.n)
				st.set_color(p.get("c", Color.WHITE))
				st.set_uv(p.uv[k])
				st.add_vertex(p.v[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## 六面盒子；UV 依公尺鋪貼，scale=每公尺重複次數。
func _box_polys(a: Vector3, b: Vector3, s := 1.0) -> Array:
	var out := []
	var q := func(v: Array, n: Vector3, u: Array, shade: float): out.append({"v": v, "n": n, "uv": u, "c": Color(shade, shade, shade)})
	var w := (b.x - a.x) * s; var h := (b.y - a.y) * s; var d := (b.z - a.z) * s
	q.call([Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z)], Vector3.BACK, [Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)], 1.0)
	q.call([Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z)], Vector3.RIGHT, [Vector2(0, 0), Vector2(d, 0), Vector2(d, h), Vector2(0, h)], .9)
	q.call([Vector3(a.x, b.y, a.z), Vector3(a.x, b.y, b.z), Vector3(a.x, a.y, b.z), Vector3(a.x, a.y, a.z)], Vector3.LEFT, [Vector2(0, 0), Vector2(d, 0), Vector2(d, h), Vector2(0, h)], .9)
	q.call([Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)], Vector3.UP, [Vector2(0, 0), Vector2(w, 0), Vector2(w, d), Vector2(0, d)], 1.12)
	q.call([Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z)], Vector3.FORWARD, [Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)], .85)
	return out


func _card(tex: Texture2D, w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v := [Vector3(-w / 2, h, 0), Vector3(w / 2, h, 0), Vector3(w / 2, 0, 0), Vector3(-w / 2, 0, 0)]
	var u := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3(0, .45, .9).normalized()); st.set_color(Color.WHITE); st.set_uv(u[k]); st.add_vertex(v[k])
	return st.commit()


func _scatter(mesh: Mesh, mat: Material, xforms: Array, tints: Array, shadow := true) -> void:
	if xforms.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, tints[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# --- 地形 ---------------------------------------------------------------

func _build_ground() -> void:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "ground.gdshader")
	for k in ["grass", "path", "mask"]:
		m.set_shader_parameter(k, _own(k))
	# 切成小塊：Compatibility 每個物件最多受 8 盞燈影響。
	var plane := func(x: float, z: float, w: float, d: float, y: float):
		var pm := PlaneMesh.new()
		pm.size = Vector2(w, d)
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = m
		mi.position = Vector3(x + w / 2, y, z + d / 2)
		add_child(mi)
	for gx in range(-2, 10):
		plane.call(gx * 5.0, -5.0, 5.0, 12.0, PLATEAU)
		for gz in range(0, 8):
			plane.call(gx * 5.0, 7.0 + gz * 5.0, 5.0, 5.0, 0.0)
	var stone := _mat(_own("stone"))
	var walls := []
	# 北坡擋土牆（藍圖第 7~8 列的石牆）與石階
	for r in [[-10.0, 22.0], [25.0, 50.0]]:
		walls.append_array(_box_polys(Vector3(r[0], 0, 7), Vector3(r[1], PLATEAU, 8.35), .5))
		walls.append_array(_box_polys(Vector3(r[0], PLATEAU, 8.0), Vector3(r[1], PLATEAU + .32, 8.45), .5))
	for i in 6:
		walls.append_array(_box_polys(Vector3(22, 0, 7 + i / 3.0), Vector3(25, PLATEAU * (1.0 - i / 6.0), 7 + (i + 1) / 3.0), .5))
	for x in [21.75, 24.85]:
		walls.append_array(_box_polys(Vector3(x, 0, 6.9), Vector3(x + .4, PLATEAU + .55, 9.1), .5))
	# 南側石牆
	for z in range(35, 40):
		for x in 40:
			if map.terrain[z][x] == "#":
				walls.append_array(_box_polys(Vector3(x, 0, z), Vector3(x + 1, .95 + .1 * ((x * 7 + z) % 3), z + 1), .5))
	_polys(self, stone, walls)
	# 草叢與小花
	var spots := [[], [], []]; var tints := [[], [], []]
	for i in 2600:
		var x := rng.randf() * 40.0; var z := 9.0 + rng.randf() * 30.0
		if map.terrain[int(z)][int(x)] != "g": continue
		var near_path := false
		for o in [Vector2(.45, 0), Vector2(-.45, 0), Vector2(0, .45), Vector2(0, -.45)]:
			var c := Vector2i(clampi(int(x + o.x), 0, 39), clampi(int(z + o.y), 0, 39))
			if map.terrain[c.y][c.x] in ["d", "B"]: near_path = true
		if not near_path and rng.randf() < .45: continue
		var t := 0 if rng.randf() < .84 else 1 + rng.randi() % 2
		spots[t].append(Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(.55, 1.0)), Vector3(x, 0, z)))
		var v := rng.randf_range(.72, 1.0)
		tints[t].append(Color(v, v, v))
	for t in 3:
		var tex := _own("tuft%d" % t)
		_scatter(_card(tex, .8, .6), _mat(tex, Color.WHITE, 0.0, .06, false), spots[t], tints[t], false)


func _build_cliffs() -> void:
	var st := CylinderMesh.new()
	st.top_radius = .42; st.bottom_radius = .46; st.height = 1.0; st.radial_segments = 6; st.rings = 0
	var xf := []; var tints := []
	for z in range(-5, 7):
		for x in range(-8, 48):
			var c: String = map.terrain[maxi(z, 0)][clampi(x, 0, 39)]
			if c != "^" or (z >= 0 and absf(x + .5 - 23.5) < 3.2 and z == 2): continue
			for k in 2:
				var h := .7 + (6 - z) * .62 + rng.randf() * 1.5
				var side := absf(x + .5 - 23.5)
				if z >= 3 and side < 3.0: h = minf(h, 1.0 + rng.randf() * .9)
				var p := Vector3(x + .25 + .5 * k + rng.randf_range(-.12, .12), PLATEAU + h / 2, z + rng.randf_range(.15, .85))
				if z >= 3 and absf(p.x - 23.5) < 1.95: continue
				xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * PI).scaled(Vector3(1, h, 1)), p))
				var v := rng.randf_range(.78, 1.12)
				tints.append(Color(v, v, v * 1.03))
	_scatter(st, _mat(_own("rock"), Color("c9c2bd")), xf, tints)


func _build_forest() -> void:
	var pine := _region(WORLD + "nature/1x1/tree_pine_tall_a.png", Rect2i(), true)
	var oak := _region(WORLD + "nature/1x1/tree_oak_round_a.png", Rect2i(), true)
	var xf := [[], []]; var tints := [[], []]
	var add := func(kind: int, x: float, z: float, s: float):
		xf[kind].append(Transform3D(Basis().scaled(Vector3(s * (1 if rng.randf() < .5 else -1), s, s)), Vector3(x, PLATEAU if z < 7.0 else 0.0, z)))
		var v := rng.randf_range(.72, 1.0)
		tints[kind].append(Color(v * rng.randf_range(.94, 1.06), v, v * .96))
	for z in range(-4, 46):
		for x in range(-9, 49):
			var inside := z >= 0 and z < 40 and x >= 0 and x < 40
			var c: String = map.terrain[clampi(z, 0, 39)][clampi(x, 0, 39)]
			if not inside and c == "d": continue
			if inside and c != "f": continue
			if not inside and c == "^": continue
			if rng.randf() > .5: continue
			# 道路南緣的樹壓低，避免整排擋住出口
			var s := rng.randf_range(.85, 1.2)
			for k in range(1, 4):
				var up: String = map.terrain[clampi(z - k, 0, 39)][clampi(x, 0, 39)]
				if up in ["d", "B"]: s = .5 + .06 * k
			add.call(0 if rng.randf() < .66 else 1, x + rng.randf(), z + rng.randf_range(.3, .9), s)
	for p in map.props:
		if p.id.begins_with("tree"): add.call(0 if "pine" in p.id else 1, p.x, p.z, 1.0)
	_scatter(_card(pine, 3.0, 5.4), _mat(pine, Color.WHITE, 0.0, .008), xf[0], tints[0])
	_scatter(_card(oak, 4.3, 4.1), _mat(oak, Color.WHITE, 0.0, .008), xf[1], tints[1])


# --- 物件 ---------------------------------------------------------------

func _build_props() -> void:
	var fence := []
	var wheat := []; var wt := []
	var soil := []
	for p in map.props:
		var id: String = p.id
		if HOUSES.has(id):
			_house(id, p)
		elif "lamp" in id:
			_sprite_prop("street/1x1/street_lamp_iron_a", p, 2.9, .55)
			var l := OmniLight3D.new()
			l.position = Vector3(p.x, 2.45, p.z + .25)
			l.light_energy = 1.0
			l.omni_range = 5.5
			l.omni_attenuation = 1.2
			l.add_to_group("trial_lamps")
			add_child(l)
		elif "well" in id: _sprite_prop("street/1x1/street_well_stone_a", p, 2.0)
		elif "haystack" in id: _sprite_prop("nature/1x1/haystack_small_a", p, 1.7)
		elif "scarecrow" in id: _sprite_prop("nature/1x1/scarecrow_field_a", p, 1.9)
		elif "fence" in id: _fence(fence, id.get_slice("tile_", 1), p.x, p.z)
		elif "crop" in id:
			soil.append_array(_box_polys(Vector3(p.x + .1, 0, p.z + .1), Vector3(p.x + 3.9, .1, p.z + 3.9), 1.0))
			for r in 6:
				for c in 11:
					wheat.append(Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(.8, 1.05)), Vector3(p.x + .35 + c * .33, .08, p.z + .5 + r * .62)))
					var v := rng.randf_range(.8, 1.05)
					wt.append(Color(v, v, v))
	_polys(self, _mat(_own("wood")), fence)
	_polys(self, _mat(_own("path"), Color("8a6a4e")), soil)
	_scatter(_card(_own("wheat"), .62, .8), _mat(_own("wheat"), Color.WHITE, 0.0, .07), wheat, wt)
	# 礦坑口
	var mine := {"x": 23.5, "z": 2.9}
	_sprite_prop("landmark/4x3/landmark_mine_entrance_floret_a", mine, 4.4, 0.0, PLATEAU)


func _sprite_prop(path: String, p: Dictionary, h: float, glow := 0.0, y := 0.0) -> void:
	var tex := _region(WORLD + path + ".png", Rect2i(), true)
	var mi := MeshInstance3D.new()
	mi.mesh = _card(tex, h * tex.get_width() / tex.get_height(), h)
	mi.material_override = _mat(tex, Color.WHITE, glow)
	mi.position = Vector3(p.x, y, p.z)
	add_child(mi)


func _fence(out: Array, kind: String, x: float, z: float) -> void:
	var post_ := func(px: float, pz: float): out.append_array(_box_polys(Vector3(px - .07, 0, pz - .07), Vector3(px + .07, .95, pz + .07), 1.0))
	var c := Vector2(x + .5, z + .5)
	var dirs := []
	if "corner_bl" in kind: dirs = [Vector2(1, 0), Vector2(0, -1)]
	elif "corner_br" in kind: dirs = [Vector2(-1, 0), Vector2(0, -1)]
	elif "corner_tl" in kind: dirs = [Vector2(1, 0), Vector2(0, 1)]
	elif "corner_tr" in kind: dirs = [Vector2(-1, 0), Vector2(0, 1)]
	elif "open" in kind: return
	elif "_h" in kind: dirs = [Vector2(1, 0), Vector2(-1, 0)]
	else: dirs = [Vector2(0, 1), Vector2(0, -1)]
	post_.call(c.x, c.y)
	for d in dirs:
		for y in [.35, .7]:
			var e: Vector2 = c + d * .5
			var lo := Vector2(minf(c.x, e.x), minf(c.y, e.y)); var hi := Vector2(maxf(c.x, e.x), maxf(c.y, e.y))
			var t := Vector2(.035, .035)
			out.append_array(_box_polys(Vector3(lo.x - t.x, y - .06, lo.y - t.y), Vector3(hi.x + t.x, y + .06, hi.y + t.y), 1.0))


func _house(id: String, p: Dictionary) -> void:
	var s: Dictionary = HOUSES[id]
	var root := Node3D.new()
	root.position = Vector3(p.x, 0, p.z)
	add_child(root)
	var path := ""
	for d in ["2x1", "3x2", "5x2", "6x2"]:
		if ResourceLoader.exists(WORLD + "architecture/%s/%s.png" % [d, id]): path = WORLD + "architecture/%s/%s.png" % [d, id]
	var face := _region(path, Rect2i(), true)
	var tw := float(face.get_width()); var th := float(face.get_height())
	var w0: float = s.wall[0]; var w1: float = s.wall[1]; var eave: float = s.wall[2]; var base: float = s.wall[3]
	var sy: float = s.sy
	var mid := (w0 + w1) / 2.0
	var W := (w1 - w0) / 32.0; var D: float = p.depth
	var H := (base - eave) / 32.0 * sy
	var rise := D * .56
	var facade := _mat(face, Color.WHITE, .9)
	var wx := func(x: float) -> float: return (x - mid) / 32.0
	var uv := func(x: float, y: float) -> Vector2: return Vector2(x / tw, y / th)
	# 牆
	var hw := W / 2.0
	_polys(root, facade, [{"v": [Vector3(-hw, H, 0), Vector3(hw, H, 0), Vector3(hw, 0, 0), Vector3(-hw, 0, 0)], "n": Vector3.BACK, "uv": [uv.call(w0, eave), uv.call(w1, eave), uv.call(w1, base), uv.call(w0, base)]}])
	var sides := []
	for sx in [-1.0, 1.0]:
		var X: float = sx * hw
		var top := H + rise
		var vy := func(y: float) -> float: return (.48 * (1.0 - (y - H) / rise)) if y > H else 1.0 - (y / H) * .52
		sides.append({"v": [Vector3(X, 0, 0), Vector3(X, H, 0), Vector3(X, top, -D / 2), Vector3(X, H, -D), Vector3(X, 0, -D)], "n": Vector3(sx, 0, 0),
			"uv": [Vector2(0, 1), Vector2(0, vy.call(H)), Vector2(.5, 0), Vector2(1, vy.call(H)), Vector2(1, 1)]})
	sides.append({"v": [Vector3(hw, H, -D), Vector3(-hw, H, -D), Vector3(-hw, 0, -D), Vector3(hw, 0, -D)], "n": Vector3.FORWARD, "uv": [Vector2(0, .48), Vector2(W / 3, .48), Vector2(W / 3, 1), Vector2(0, 1)]})
	_polys(root, _mat(_own("side")), sides)
	# 屋頂（含出簷與厚度）
	var rs: Array = s.roof
	var src: String = path if not s.has("src") else WORLD + "architecture/5x2/%s.png" % s.src
	var rt := _region(src, Rect2i(rs[0], rs[1], rs[2], rs[3]), true)
	var tint := Color(s.get("tint", "ffffff"))
	var roof := _mat(rt, tint)
	var ru := float(rt.get_width()) / 32.0; var rv := float(rt.get_height()) / 32.0
	var over := .28
	var slope := rise / (D / 2)
	var planes := []
	var len_ := sqrt(pow(D / 2 + over, 2) + pow((D / 2 + over) * slope, 2))
	var ox := hw + .2
	for f in [1.0, -1.0]:
		var ze: float = -D / 2 + f * (D / 2 + over); var ye := H - over * slope + .06; var yt := H + rise + .06
		var n := Vector3(0, D / 2, f * rise).normalized()
		planes.append({"v": [Vector3(-ox, yt, -D / 2), Vector3(ox, yt, -D / 2), Vector3(ox, ye, ze), Vector3(-ox, ye, ze)], "n": n, "uv": [Vector2(0, 0), Vector2(ox * 2 / ru, 0), Vector2(ox * 2 / ru, len_ / rv), Vector2(0, len_ / rv)]})
	_polys(root, roof, planes)
	var trim := []
	trim.append_array(_box_polys(Vector3(-ox, H + rise - .02, -D / 2 - .1), Vector3(ox, H + rise + .13, -D / 2 + .1), 1.0))
	_polys(root, _mat(_own("stone"), Color("8d93ad")), trim)
	var eaves := _box_polys(Vector3(-ox, H - over * slope - .1, over - .08), Vector3(ox, H - over * slope + .04, over), 1.0)
	_polys(root, _mat(_own("wood")), eaves)
	# 門廊與老虎窗：正面取原圖像素，兩片小屋頂往後插進主屋頂
	for g in s.gables:
		var cx: float = wx.call(g[0]); var gw: float = g[1] / 32.0
		var porch: bool = g[4] >= eave - 2
		var y0: float; var z0: float
		if porch:
			y0 = H - (g[4] - eave) / 32.0 * sy
			z0 = .06 + float(g[5])
		else:
			# 老虎窗：底邊落在屋頂斜面的對應高度
			var f2: float = clampf((eave - g[4]) / 60.0 + .12, .1, .4)
			z0 = -f2 * D / 2
			y0 = H + f2 * rise
		var gs := 1.25
		var ys: float = y0 + (g[4] - g[2]) / 32.0 * gs
		var yp: float = y0 + (g[4] - g[3]) / 32.0 * gs
		_polys(root, facade, [{"v": [Vector3(cx, yp, z0), Vector3(cx + gw, ys, z0), Vector3(cx + gw, y0, z0), Vector3(cx - gw, y0, z0), Vector3(cx - gw, ys, z0)], "n": Vector3.BACK,
			"uv": [uv.call(g[0], g[3]), uv.call(g[0] + g[1], g[2]), uv.call(g[0] + g[1], g[4]), uv.call(g[0] - g[1], g[4]), uv.call(g[0] - g[1], g[2])]}])
		var back := -D / 2
		var small := []
		for sx in [-1.0, 1.0]:
			var e := Vector3(cx + sx * (gw + .1), ys - .1, z0 + .12)
			var t := Vector3(cx, yp + .06, z0 + .12)
			var L := (t - e).length()
			var n := Vector3(sx * (yp - ys + .16), gw + .1, 0).normalized()
			var dz := z0 + .12 - back
			small.append({"v": [t, Vector3(t.x, t.y, back), Vector3(e.x, e.y, back), e], "n": n, "uv": [Vector2(0, 0), Vector2(dz / ru, 0), Vector2(dz / ru, L / rv), Vector2(0, L / rv)]})
			if not porch:
				small.append({"v": [Vector3(cx + sx * gw, ys, z0), Vector3(cx + sx * gw, ys, back), Vector3(cx + sx * gw, y0, back), Vector3(cx + sx * gw, y0, z0)], "n": Vector3(sx, 0, 0), "uv": [Vector2(0, 0), Vector2(1, 0), Vector2(1, .5), Vector2(0, .5)]})
		_polys(root, roof, small)
		if porch and g[5] >= .2:
			var posts := []
			for sx in [-1.0, 1.0]:
				posts.append_array(_box_polys(Vector3(cx + sx * (gw - .12) - .07, 0, z0 - .12), Vector3(cx + sx * (gw - .12) + .07, y0 + .05, z0 + .02), 1.0))
			_polys(root, _mat(_own("wood")), posts)
	if s.has("awning"):
		var a: Array = s.awning
		var y1: float = (base - a[1]) / 32.0 * sy; var y2: float = (base - a[3]) / 32.0 * sy
		_polys(root, _mat(face), [{"v": [Vector3(wx.call(a[0]), y1, .03), Vector3(wx.call(a[2]), y1, .03), Vector3(wx.call(a[2]), y2, .62), Vector3(wx.call(a[0]), y2, .62)], "n": Vector3(0, .8, .6),
			"uv": [uv.call(a[0], a[1]), uv.call(a[2], a[1]), uv.call(a[2], a[3]), uv.call(a[0], a[3])]}])
	if s.has("chimney"):
		var c: float = clampf(wx.call(s.chimney), -hw + .35, hw - .35)
		_polys(root, _mat(_own("stone"), Color("b8ab98")), _box_polys(Vector3(c - .27, H + rise * .4, -D * .5 - .3), Vector3(c + .27, H + rise + .62, -D * .5 + .3), .5) + _box_polys(Vector3(c - .33, H + rise + .52, -D * .5 - .36), Vector3(c + .33, H + rise + .68, -D * .5 + .36), .5))
	if s.has("tower"):
		var tz := -D * .5 + .62; var tw2 := .58; var tb := H + rise * .3; var tt := tb + 1.9
		_polys(root, _mat(_own("stone"), Color("e8dcc4")), _box_polys(Vector3(-tw2, tb, tz - 1.16), Vector3(tw2, tt, tz), .5))
		_polys(root, facade, [{"v": [Vector3(-tw2, tt, tz + .01), Vector3(tw2, tt, tz + .01), Vector3(tw2, tb + .35, tz + .01), Vector3(-tw2, tb + .35, tz + .01)], "n": Vector3.BACK, "uv": [uv.call(31, 42), uv.call(65, 42), uv.call(65, 78), uv.call(31, 78)]}])
		var apex := Vector3(0, tt + 1.5, tz - .58); var spire := []
		var q := [Vector3(-.8, tt - .05, tz + .22), Vector3(.8, tt - .05, tz + .22), Vector3(.8, tt - .05, tz - 1.38), Vector3(-.8, tt - .05, tz - 1.38)]
		for i in 4:
			var b0: Vector3 = q[i]; var b1: Vector3 = q[(i + 1) % 4]
			spire.append({"v": [apex, b1, b0], "n": ((b0 + b1) / 2 - Vector3(0, tt - .8, tz - .58)).normalized(), "uv": [Vector2(1, 0), Vector2(2, 2), Vector2(0, 2)]})
		_polys(root, roof, spire)


# --- 角色 ---------------------------------------------------------------

func _frames(who: String) -> SpriteFrames:
	var sf := SpriteFrames.new()
	for dn in ["Down", "Left", "Right", "Up"]:
		var idle := "%s%s_%s_0.png" % [CHAR, who, dn]
		if not ResourceLoader.exists(idle): continue
		sf.add_animation("Idle" + dn)
		sf.add_frame("Idle" + dn, load(idle))
		sf.add_animation("Walk" + dn)
		sf.set_animation_speed("Walk" + dn, 8.75)
		for i in range(1, 9):
			var f := "%s%s_%s_%d.png" % [CHAR, who, dn, i]
			if ResourceLoader.exists(f): sf.add_frame("Walk" + dn, load(f))
	return sf


func _person(who: String, at: Vector3) -> AnimatedSprite3D:
	var a := AnimatedSprite3D.new()
	a.sprite_frames = _frames(who)
	var h: float = a.sprite_frames.get_frame_texture("IdleDown", 0).get_height()
	a.pixel_size = PX * 64.0 / h if h > 64.0 else PX
	a.offset = Vector2(0, h / 2.0 - h * 4.0 / 64.0)
	a.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	a.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	a.shaded = true
	a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	a.position = at
	a.play("IdleDown")
	add_child(a)
	return a


func _build_people() -> void:
	var start := Vector3(map.spots[0][1], 0, map.spots[0][2])
	for who in PARTY:
		party.append(_person(who, start))
	hero = party[0]
	trail.append(start)
	for who in map.npc:
		_person(who, Vector3(map.npc[who][0], height_at(map.npc[who][1]), map.npc[who][1]))


func _anim(a: AnimatedSprite3D, state: String, dir: String) -> void:
	if a.animation != state + dir: a.play(state + dir)


func _dir_name(d: Vector2, old: String) -> String:
	if d.length() < .01: return old
	if absf(d.x) >= absf(d.y): return "Right" if d.x > 0 else "Left"
	return "Down" if d.y > 0 else "Up"


# --- 鏡頭、光線 -----------------------------------------------------------

func _build_view() -> void:
	cam = Camera3D.new()
	cam.fov = 26
	cam.near = 1.0
	cam.far = 140
	add_child(cam)
	cam.current = true
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -40, 0)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	rig.attach(cam, sun, get_tree().get_nodes_in_group("trial_lamps"))
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = load(DIR + "post.gdshader")
	r.material = post
	layer.add_child(r)
	var ui := CanvasLayer.new()
	add_child(ui)
	var row := HBoxContainer.new()
	row.position = Vector2(20, 16)
	ui.add_child(row)
	for item in [["白天／夜晚", func(): set_night(not night)], ["景深", toggle_blur], ["鳥瞰", func(): overview = not overview]]:
		var b := Button.new()
		b.text = item[0]
		b.theme = load("res://resources/ui_theme.tres")
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(110, 48)
		b.pressed.connect(item[1])
		row.add_child(b)


func set_night(on: bool) -> void:
	night = on
	rig.set_look("lantern" if on else "coast")
	rig.env.ambient_light_energy = .75 if on else 1.0
	sun.light_energy = .3 if on else .72
	rig.env.tonemap_exposure = 1.0 if on else .72
	for m in mats.values():
		m.set_shader_parameter("glow", float(m.get_meta("glow")) * (1.6 if on else .12))
	for l in get_tree().get_nodes_in_group("trial_lamps"):
		l.light_energy = 1.5 if on else 0.0
		l.light_color = Color("ffe0b0")
		l.visible = on


func toggle_blur() -> void:
	post.set_shader_parameter("strength", 0.0 if float(post.get_shader_parameter("strength") if post.get_shader_parameter("strength") != null else 1.0) > 0.0 else 1.0)


func _follow(delta: float) -> void:
	var focus := hero.position + Vector3(0, .9, 0)
	var pitch := deg_to_rad(58.0 if overview else 35.0)
	var dist := 62.0 if overview else 21.0
	if overview: focus = Vector3(20, 0, 21)
	else:
		focus.x = clampf(focus.x, 6.5, 33.5)
		focus.z = clampf(focus.z, 5.0, 36.0)
	var goal := focus + Vector3(0, sin(pitch), cos(pitch)) * dist
	cam.position = goal if delta == 0.0 else cam.position.lerp(goal, 1.0 - exp(-9.0 * delta))
	cam.rotation = Vector3(-pitch, 0, 0) if delta == 0.0 else Vector3(lerp_angle(cam.rotation.x, -pitch, 1.0 - exp(-9.0 * delta)), 0, 0)
	rig.focus([hero.position], 1.5, overview, delta, 14.0)
	for m in mats.values(): m.set_shader_parameter("hero", hero.position + Vector3(0, .7, 0))
	var size := get_viewport().get_visible_rect().size
	post.set_shader_parameter("sharp", 1.0 if overview else 0.0)
	post.set_shader_parameter("focus", .5 if overview else clampf(cam.unproject_position(hero.position + Vector3(0, .7, 0)).y / size.y, .2, .8))


func _unhandled_key_input(e: InputEvent) -> void:
	if not e.is_pressed() or e.is_echo(): return
	match (e as InputEventKey).physical_keycode:
		KEY_T: set_night(not night)
		KEY_F: toggle_blur()
		KEY_B: overview = not overview


func _physics_process(delta: float) -> void:
	var d := Vector2(
		float(InputBridge.is_action_held("move_right")) - float(InputBridge.is_action_held("move_left")),
		float(InputBridge.is_action_held("move_down")) - float(InputBridge.is_action_held("move_up"))).normalized()
	step(d, delta)


func step(d: Vector2, delta: float) -> void:
	var moved := d != Vector2.ZERO and walk(d * SPEED * delta)
	facing = _dir_name(d, facing)
	_anim(hero, "Walk" if moved else "Idle", facing)
	if moved:
		trail.push_front(hero.position)
		if trail.size() > 60: trail.pop_back()
	for i in range(1, party.size()):
		var a := party[i]
		var t := trail[mini(i * 13, trail.size() - 1)]
		var v := Vector2(t.x - a.position.x, t.z - a.position.z)
		var dir := _dir_name(v, a.animation.trim_prefix("Walk").trim_prefix("Idle"))
		_anim(a, "Walk" if moved and v.length() > .01 else "Idle", dir)
		a.position = t
	_follow(delta)
