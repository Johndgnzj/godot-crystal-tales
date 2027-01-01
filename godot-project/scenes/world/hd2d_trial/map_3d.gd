class_name Map3D
extends Node3D
## 世界地圖的 3D 畫面：掛在 painted/*.tscn（WorldScene）底下、名為 View3D，只負責畫面與碰撞外形。
## 移動、對話、進屋、出入口、存讀檔仍由 WorldScene 以原本的 2D 像素座標運作，本節點每幀照著擺 3D 角色。
## 座標換算：32 像素＝1 公尺，2D 的 y＝3D 的 z。各地圖的內容由子類別的 _build() 建立。

const DIR := "res://scenes/world/hd2d_trial/"
const LightRig := preload("res://scenes/world/hd2d_trial/hd2d_light.gd")
const Hero := preload("res://scenes/world/hd2d_trial/hero.gd")
const PropShader := preload("res://scenes/world/hd2d_trial/prop.gdshader")
const FoeCard := preload("res://scenes/world/hd2d_trial/foe_card.gd")
const Room := preload("res://scenes/world/hd2d_trial/room_3d.gd")
const PITCH := deg_to_rad(35.0)     ## 鏡頭俯角，人物圖也以同角度算出
const TS := 32.0                    ## 每公尺像素（同 WorldScene.TS）
const GAP := 12                     ## 隊員之間相隔的走路格數
const PARTY := ["ludo", "marin", "alan"]
## 採集點的旗標 -> 模型
const PICKUPS := {"herb": "mirror_herb", "relic": "miner_helmet"}

@onready var world: WorldScene = get_parent()
@onready var player: PlayerController = world.get_node("YSort/Player")
var map: Dictionary
var party := {}                  ## sprite 名 -> Hero
var folk: Array[Hero] = []       ## 鎮民
var cast := {}                   ## 過場臨時人物：名字 -> Hero（位置跟著 WorldScene.actors）
var mirrors := []                ## [2D 節點, 3D 節點]：顯示與否跟著 2D 節點（採集點、事件魔物）
var chests := []               ## [寶箱 id, 關著的模型, 打開的模型]
var trail: Array[Vector3] = []
var room: Node3D               ## 進屋時的 3D 室內
var cam: Camera3D
var sun: DirectionalLight3D
var rig := LightRig.new()
var post: ShaderMaterial
var mats: Dictionary = {}
var tex_cache: Dictionary = {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 11
	map = JSON.parse_string(FileAccess.get_file_as_string(_map_path()))
	_replace_2d()
	_build()
	_build_view()
	_populate.call_deferred()    # 等 WorldScene._ready() 建好寶箱清單


func _populate() -> void:
	_build_people()
	_set_mood()


## --- 子類別提供 ---

func _map_path() -> String:
	return ""


func _build() -> void:
	pass


func _set_mood() -> void:
	pass


func height_at(_z: float) -> float:
	return 0.0


# --- 與 2D 場景的銜接 -----------------------------------------------------

## 2D 圖只留給編輯器對位；碰撞改用 3D 房屋的外形。
func _replace_2d() -> void:
	for n in ["Background", "GroundProps", "Zones", "YSort"]:
		if world.has_node(n): world.get_node(n).hide()
	for n in ["CollisionPaint", "CollisionDetail"]: world.get_node(n).collision_enabled = false
	var body := StaticBody2D.new()
	add_child(body)
	var rects := [Rect2(-1, 0, 1, 40), Rect2(40, 0, 1, 40), Rect2(0, -1, 40, 1), Rect2(0, 40, 40, 1)]
	for s in map.solids: rects.append(Rect2(s.x, s.z, s.X - s.x, s.Z - s.z))
	for c in world.chest_list: rects.append(Rect2(c.tx + .05, c.ty - .03, .9, .86))
	for q: Rect2 in rects:
		var shape := CollisionShape2D.new()
		shape.shape = RectangleShape2D.new()
		shape.shape.size = q.size * TS
		shape.position = q.get_center() * TS
		body.add_child(shape)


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


## 每個網格以材質命名（大件另加「__區塊」），貼圖在 buildings/tex/，明暗與色差在頂點色。
func _building(id: String, at: Vector3) -> Node3D:
	var root: Node3D = load(DIR + "buildings/%s.glb" % id).instantiate()
	root.position = at
	add_child(root)
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D"):
		var kind := String(m.name).get_slice("__", 0)
		m.material_override = _mat(_load_tex(DIR + "buildings/tex/%s.png" % kind), Color.WHITE, .3 if kind == "lit" else 0.0)
		if kind in ["crystal", "flame"]: m.material_override.set_shader_parameter("self_lit", 1.0)
	return root


# --- 角色 ---------------------------------------------------------------

func _build_people() -> void:
	for who in PARTY: party[who] = _model(who, Vector3.ZERO)
	for n in world.npc_list: folk.append(_model(n.sprite, _ground(n.pos)))
	for z in world.get_node("Zones").get_children():
		if z is PickupZone: mirrors.append([z, _building(PICKUPS.get(z.flag_name, "chest_closed"), _ground(z.global_position))])
	for c in world.chest_list:
		var at := _ground(Vector2(c.tx + .5, c.ty + .5) * TS)
		chests.append([c.id, _building("chest_closed", at), _building("chest_open", at)])
	# 事件魔物（BearField、NecroField）
	for n in world.find_children("*Field", "Sprite2D", true, false):
		var who := String(n.name).trim_suffix("Field").to_snake_case()
		if not ResourceLoader.exists(DIR + "heroes/%s.png" % who): continue
		n.modulate.a = 0.0
		var h := _model(who, _ground(n.global_position))
		folk.append(h)
		mirrors.append([n, h])
	_sync_mirrors()


func _sync_mirrors() -> void:
	for c in chests:
		c[2].visible = GameState.chest_is_opened(c[0])
		c[1].visible = not c[2].visible
	for m in mirrors: m[1].visible = m[0].visible


func _ground(px: Vector2) -> Vector3:
	return Vector3(px.x / TS, height_at(px.y / TS), px.y / TS)


func _model(who: String, at: Vector3) -> Hero:
	var h := Hero.new()
	h.setup(who)
	h.position = at
	add_child(h)
	return h


func _foe(who: String) -> FoeCard:
	var f := FoeCard.new()
	f.setup(who.rstrip("0123456789"))
	add_child(f)
	return f


# --- 鏡頭、光線 -----------------------------------------------------------

## 過場的「view 名稱 秒數」：dim＝整個場景慢慢暗下來、lit＝恢復。子類別另有自己的鏡位。
func view(to: String, seconds: float) -> void:
	if not has_meta("exposure"): set_meta("exposure", rig.env.tonemap_exposure)
	var t := create_tween()
	t.tween_property(rig.env, "tonemap_exposure", get_meta("exposure") * (.52 if to == "dim" else 1.0), maxf(seconds, .01))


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
	rig.attach(cam, sun, get_tree().get_nodes_in_group("map_lamps"))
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


func _turn(h: Hero, toward: Vector2, delta: float) -> void:
	h.yaw = lerp_angle(h.yaw, atan2(toward.x / TS - h.position.x, toward.y / TS - h.position.z), 1.0 - exp(-12.0 * delta))


func _follow(hero: Vector3, delta: float) -> void:
	var goal := Vector3(clampf(hero.x, 6.5, 33.5), hero.y + .9, clampf(hero.z, 5.0, 36.0)) + Vector3(0, sin(PITCH), cos(PITCH)) * 21.0
	cam.position = goal if delta == 0.0 else cam.position.lerp(goal, 1.0 - exp(-9.0 * delta))
	rig.focus([hero], 1.5, false, delta, 14.0)
	var chest := hero + Vector3(0, .7, 0)
	for m in mats.values(): m.set_shader_parameter("hero", chest)
	post.set_shader_parameter("focus", clampf(cam.unproject_position(chest).y / get_viewport().get_visible_rect().size.y, .2, .8))


## 進屋、出屋（interior.gd 呼叫）。沒有這間的 3D 室內時回傳 false，沿用原本的室內圖。
func open_room(key: String, owners: Array) -> bool:
	if not Room.ROOMS.has(key): return false
	room = Room.new()
	room.setup(self, key, owners)
	return true


func close_room() -> void:
	if room == null: return
	room.close()
	room = null
	trail.clear()
	_set_mood()


func _physics_process(delta: float) -> void:
	if room:
		room.tick(delta)
		return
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
		h.visible = i >= 0 and not world.actors.has(who)   # 過場點名的隊員改由 cast 演
		if i < 0: continue
		var to := trail[mini(i * GAP, trail.size() - 1)]
		var v := Vector2(to.x - h.position.x, to.z - h.position.z)
		if jumped: h.yaw = 0.0
		if i == 0 and world.player_look != null and not moved: _turn(h, world.player_look, delta)
		h.pose(v if moved and not jumped and v.length() > .005 else Vector2.ZERO, delta)
		h.position = to
	# folk 前面是鎮民（順序同 npc_list），後面是事件魔物
	for i in folk.size():
		if i >= world.npc_list.size():
			folk[i].pose(Vector2.ZERO, delta)
			continue
		var npc: Dictionary = world._npc_nodes[i]
		var node: Node2D = npc["node"]
		folk[i].visible = node.visible
		var talking := DialogueSystem.is_busy() and node.position.distance_to(player.global_position) < WorldScene.TALK_RADIUS
		var look: Variant = _ground(npc["look"]) if npc["look"] != null else (at if talking and npc["goal"] == null and not DialogueSystem.is_in_cutscene() else null)
		folk[i].stroll(_ground(node.position), look, delta)
	for who in world.actors:
		var a: Dictionary = world.actors[who]
		if not cast.has(who):
			cast[who] = _model(who, _ground(a["node"].position)) if ResourceLoader.exists(DIR + "heroes/%s.png" % who) else _foe(who)
			cast[who].mat.set_shader_parameter("tint", party.ludo.mat.get_shader_parameter("tint"))
		var to := _ground(a["node"].position)
		if cast[who].position.distance_to(to) > 1.0 or a.get("slide", false): cast[who].position = to   # 剛上場、後退，不算走路
		if a.get("lie", false): cast[who].lie()
		cast[who].stroll(to, _ground(a["look"]) if a["look"] != null else null, delta)
		cast[who].visible = a["node"].visible
	for who in cast:
		if not world.actors.has(who): cast[who].visible = false
	_sync_mirrors()
	_follow(at, delta)
