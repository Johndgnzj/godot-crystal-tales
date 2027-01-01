extends Map3D
## 芳蕾鎮。版面來自 town_map.json（由 map-def.json 的 40x40 藍圖與 props 轉出，tools/hd2d_town_data.py）。

const PLATEAU := 1.2

@export var night := false       ## 夜晚燈光；目前遊戲沒有時間變化，固定白天


func _map_path() -> String:
	return DIR + "town_map.json"


func _build() -> void:
	_build_ground()
	_build_cliffs()
	_build_forest()
	_build_props()


func _set_mood() -> void:
	set_night(night)


func height_at(z: float) -> float:
	return PLATEAU * clampf((9.0 - z) / 2.0, 0.0, 1.0)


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
			l.add_to_group("map_lamps")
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


## 過場另有 night、day：換成夜晚或白天的燈光。
func view(to: String, seconds: float) -> void:
	if to in ["night", "day"]: set_night(to == "night")
	else: super(to, seconds)


func set_night(on: bool) -> void:
	night = on
	rig.set_look("lantern" if on else "coast")
	rig.env.ambient_light_energy = .75 if on else 1.0
	sun.light_energy = .3 if on else .72
	rig.env.tonemap_exposure = 1.0 if on else .72
	for m in mats.values():
		m.set_shader_parameter("glow", float(m.get_meta("glow")) * (1.6 if on else .12))
	for h in party.values() + folk: h.set_night(on)
	for l in get_tree().get_nodes_in_group("map_lamps"):
		l.light_energy = 1.5 if on else 0.0
		l.light_color = Color("ffe0b0")
		l.visible = on
