extends Node3D
## 芳蕾鎮的 3D 畫面：掛在 painted/town.tscn（WorldScene）底下，只負責畫面與碰撞外形。
## 移動、對話、進屋、出入口、存讀檔仍由 WorldScene 以原本的 2D 像素座標運作，本節點每幀照著擺 3D 角色。
## 座標換算：32 像素＝1 公尺，2D 的 y＝3D 的 z。版面來自 town_map.json（由 map-def.json 的 40x40 藍圖與 props 轉出）。

const DIR := "res://scenes/world/hd2d_trial/"
const LightRig := preload("res://scenes/world/hd2d_trial/hd2d_light.gd")
const Hero := preload("res://scenes/world/hd2d_trial/hero.gd")
const PropShader := preload("res://scenes/world/hd2d_trial/prop.gdshader")
const PITCH := deg_to_rad(35.0)     ## 鏡頭俯角，人物圖也以同角度算出
const PLATEAU := 1.2
const TS := 32.0            ## 每公尺像素（同 WorldScene.TS）
const GAP := 12             ## 隊員之間相隔的走路格數
const PARTY := ["ludo", "marin", "alan"]

@export var night := false       ## 夜晚燈光；目前遊戲沒有時間變化，固定白天

@onready var world: WorldScene = get_parent()
@onready var player: PlayerController = world.get_node("YSort/Player")
var map: Dictionary
var party := {}                  ## sprite 名 -> Hero
var folk: Array[Hero] = []       ## 鎮民
var trail: Array[Vector3] = []
var cam: Camera3D
var sun: DirectionalLight3D
var rig := LightRig.new()
var post: ShaderMaterial
var mats: Dictionary = {}
var tex_cache: Dictionary = {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 11
	map = JSON.parse_string(FileAccess.get_file_as_string(DIR + "town_map.json"))
	_replace_2d()
	_build_ground()
	_build_cliffs()
	_build_forest()
	_build_props()
	_build_people()
	_build_view()
	set_night(night)


# --- 與 2D 場景的銜接 -----------------------------------------------------

## 2D 圖只留給編輯器對位；碰撞改用 3D 房屋的外形。
func _replace_2d() -> void:
	for n in ["Background", "GroundProps", "YSort"]: world.get_node(n).hide()
	for n in ["CollisionPaint", "CollisionDetail"]: world.get_node(n).collision_enabled = false
	var body := StaticBody2D.new()
	add_child(body)
	var rects := [Rect2(-1, 0, 1, 40), Rect2(40, 0, 1, 40), Rect2(0, -1, 40, 1), Rect2(0, 40, 40, 1)]
	for s in map.solids: rects.append(Rect2(s.x, s.z, s.X - s.x, s.Z - s.z))
	for q: Rect2 in rects:
		var shape := CollisionShape2D.new()
		shape.shape = RectangleShape2D.new()
		shape.shape.size = q.size * TS
		shape.position = q.get_center() * TS
		body.add_child(shape)


func height_at(z: float) -> float:
	return PLATEAU * clampf((9.0 - z) / 2.0, 0.0, 1.0)


# --- 材質與網格小工具 ----------------------------------------------------

func _load_tex(path: String) -> Texture2D:
	if not tex_cache.has(path):
		var img: Image = load(path).get_image()
		if img.is_compressed(): img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		img.generate_mipmaps()
		tex_cache[path] = ImageTexture.create_from_image(img)
	return tex_cache[path]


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
	return _load_tex(DIR + "tex/" + name_ + ".png")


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
	var xf := [[], [], [], []]; var tints := [[], [], [], []]
	for z in range(-5, 7):
		for x in range(-8, 48):
			var c: String = map.terrain[maxi(z, 0)][clampi(x, 0, 39)]
			if c != "^" or (z >= 0 and absf(x + .5 - 23.5) < 3.2 and z == 2): continue
			for k in 2:
				var h := .7 + (6 - z) * .62 + rng.randf() * 1.5
				var side := absf(x + .5 - 23.5)
				if z >= 3 and side < 3.0: h = minf(h, 1.0 + rng.randf() * .9)
				var p := Vector3(x + .25 + .5 * k + rng.randf_range(-.12, .12), PLATEAU, z + rng.randf_range(.15, .85))
				if z >= 3 and absf(p.x - 23.5) < 1.95: continue
				var q := rng.randi() % 4
				xf[q].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.15, h, 1.15)), p))
				var v := rng.randf_range(.78, 1.12)
				tints[q].append(Color(v, v, v * 1.03))
	for q in 4:
		var rock: Node = load(DIR + "buildings/cliff_%d.glb" % q).instantiate()
		_scatter(rock.get_child(0).mesh, _mat(_load_tex(DIR + "buildings/tex/stone.png")), xf[q], tints[q])
		rock.free()


func _build_forest() -> void:
	# 立體樹：0-1 松樹、2-3 橡樹。不可用負縮放翻轉，法線會反向變暗；橡樹葉叢朝鏡頭，只能小角度轉
	var ids := ["pine_0", "pine_1", "oak_0", "oak_1"]
	var xf := [[], [], [], []]; var tints := [[], [], [], []]
	var add := func(kind: int, x: float, z: float, s: float):
		var turn := (rng.randf() - .5) * (TAU if kind == 0 else .8)
		kind = kind * 2 + int(xf[kind * 2].size() > xf[kind * 2 + 1].size())
		xf[kind].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * s), Vector3(x, PLATEAU if z < 7.0 else 0.0, z)))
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
	for i in ids.size():
		var tree: Node = load(DIR + "trees/%s.glb" % ids[i]).instantiate()
		_scatter(tree.get_child(0).mesh, _mat(_load_tex(DIR + "trees/%s.png" % ids[i].get_slice("_", 0)), Color.WHITE, 0.0, .008), xf[i], tints[i])
		tree.free()


# --- 物件 ---------------------------------------------------------------

func _build_props() -> void:
	var cottages := 0
	var wheat := []; var wt := []
	var soil := []
	for p in map.props:
		var id: String = p.id
		var at := Vector3(p.x, 0, p.z)
		if id.begins_with("building"): _building(id, at)
		elif "cottage" in id:
			_building("%s_%d" % [id, cottages], at)
			cottages += 1
		elif "lamp" in id:
			_building("street_lamp_iron_a", at)
			var l := OmniLight3D.new()
			l.position = Vector3(p.x, 2.45, p.z + .25)
			l.light_energy = 1.0
			l.omni_range = 5.5
			l.omni_attenuation = 1.2
			l.add_to_group("town_lamps")
			add_child(l)
		elif "well" in id: _building("street_well_stone_a", at)
		elif "haystack" in id: _building("haystack_small_a", at)
		elif "scarecrow" in id: _building("scarecrow_field_a", at)
		elif "crop" in id:
			soil.append_array(_box_polys(Vector3(p.x + .1, 0, p.z + .1), Vector3(p.x + 3.9, .1, p.z + 3.9), 1.0))
			for r in 6:
				for c in 11:
					wheat.append(Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(.8, 1.05)), Vector3(p.x + .35 + c * .33, .08, p.z + .5 + r * .62)))
					var v := rng.randf_range(.8, 1.05)
					wt.append(Color(v, v, v))
	_polys(self, _mat(_own("path"), Color("8a6a4e")), soil)
	_scatter(_card(_own("wheat"), .62, .8), _mat(_own("wheat"), Color.WHITE, 0.0, .07), wheat, wt)
	_building("landmark_mine_entrance_floret_a", Vector3(23.5, PLATEAU, 2.9))
	# 依 town_map.json 整批建模，座標已在模型裡
	for id in ["fences", "stonework"]: _building(id, Vector3.ZERO)


## 每個網格以材質命名（大件另加「__區塊」），貼圖在 buildings/tex/，明暗與色差在頂點色。
func _building(id: String, at: Vector3) -> void:
	var root: Node3D = load(DIR + "buildings/%s.glb" % id).instantiate()
	root.position = at
	add_child(root)
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D"):
		var kind := String(m.name).get_slice("__", 0)
		m.material_override = _mat(_load_tex(DIR + "buildings/tex/%s.png" % kind), Color.WHITE, .3 if kind == "lit" else 0.0)


# --- 角色 ---------------------------------------------------------------

func _build_people() -> void:
	for who in PARTY: party[who] = _model(who, Vector3.ZERO)
	for n in world.npc_list: folk.append(_model(n.sprite, _ground(n.pos)))


func _ground(px: Vector2) -> Vector3:
	return Vector3(px.x / TS, height_at(px.y / TS), px.y / TS)


func _model(who: String, at: Vector3) -> Hero:
	var h := Hero.new()
	h.setup(who)
	h.position = at
	add_child(h)
	return h


# --- 鏡頭、光線 -----------------------------------------------------------

func _build_view() -> void:
	cam = Camera3D.new()
	cam.fov = 26
	cam.near = 1.0
	cam.far = 140
	add_child(cam)
	cam.rotation.x = -PITCH
	cam.current = true
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -40, 0)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	rig.attach(cam, sun, get_tree().get_nodes_in_group("town_lamps"))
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


func set_night(on: bool) -> void:
	night = on
	rig.set_look("lantern" if on else "coast")
	rig.env.ambient_light_energy = .75 if on else 1.0
	sun.light_energy = .3 if on else .72
	rig.env.tonemap_exposure = 1.0 if on else .72
	for m in mats.values():
		m.set_shader_parameter("glow", float(m.get_meta("glow")) * (1.6 if on else .12))
	for h in party.values() + folk: h.set_night(on)
	for l in get_tree().get_nodes_in_group("town_lamps"):
		l.light_energy = 1.5 if on else 0.0
		l.light_color = Color("ffe0b0")
		l.visible = on


func _follow(hero: Vector3, delta: float) -> void:
	var goal := Vector3(clampf(hero.x, 6.5, 33.5), hero.y + .9, clampf(hero.z, 5.0, 36.0)) + Vector3(0, sin(PITCH), cos(PITCH)) * 21.0
	cam.position = goal if delta == 0.0 else cam.position.lerp(goal, 1.0 - exp(-9.0 * delta))
	rig.focus([hero], 1.5, false, delta, 14.0)
	var chest := hero + Vector3(0, .7, 0)
	for m in mats.values(): m.set_shader_parameter("hero", chest)
	post.set_shader_parameter("focus", clampf(cam.unproject_position(chest).y / get_viewport().get_visible_rect().size.y, .2, .8))


func _physics_process(delta: float) -> void:
	var at := _ground(player.global_position)
	# 進場、出屋等瞬間移動：全隊直接到位、面向鏡頭
	var jumped := trail.is_empty() or trail[0].distance_to(at) > 1.0
	if jumped:
		trail.assign([at])
		_follow(at, 0.0)
	var moved := trail[0].distance_to(at) > .005
	if moved:
		trail.push_front(at)
		if trail.size() > GAP * 3 + 1: trail.pop_back()
	# 領頭是隊伍第一位（同 WorldScene._leader_sprite），劇情換隊伍時每幀跟著變
	var line: Array = GameState.party.map(func(m): return m.get("sprite", "")).filter(func(w): return party.has(w))
	for who in party:
		var h: Hero = party[who]
		var i := line.find(who)
		h.visible = i >= 0
		if i < 0: continue
		var to := trail[mini(i * GAP, trail.size() - 1)]
		var v := Vector2(to.x - h.position.x, to.z - h.position.z)
		if jumped: h.yaw = 0.0
		h.pose(v if moved and not jumped and v.length() > .005 else Vector2.ZERO, delta)
		h.position = to
	for h in folk: h.pose(Vector2.ZERO, delta)
	_follow(at, delta)
