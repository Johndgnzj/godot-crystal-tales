class_name BattleHud
extends Control
## 戰鬥的平面介面：水晶指令、技能與道具清單、隊伍狀態、行動順序、敵人血條、目標標記、飄字、結算。
## 不用外框：字與肖像直接浮在場景上，靠暗幕襯底、金線收邊。版面見 docs/design/戰鬥畫面規格.md 四。
## 只讀 battle_state_machine.gd 的狀態來畫；點擊一律轉交狀態機的 _on_*_gui_input()。

const ART := "res://assets/ui/battle/"
const Bar := preload("res://scenes/battle/hud_bar.gdshader")
const Wash := preload("res://scenes/battle/hud_wash.gdshader")
const Fade := preload("res://scenes/battle/hud_portrait.gdshader")
const Serif := preload("res://assets/fonts/NotoSerifTC-Bold.otf")
const TokenHero := preload("res://assets/ui/battle/token_hero.png")
const TokenFoe := preload("res://assets/ui/battle/token_foe.png")
const Glow := preload("res://assets/ui/battle/glow.png")
const Gem := preload("res://assets/ui/battle/gem_skill.png")
const IVORY := Color("fff4dc")
const GOLD := Color("ffd98a")
const PALE := Color("b9c6e4")
const NIGHT := Color(.018, .026, .07, .86)
const HP_COL := Color("4fb866")
const LOW_COL := Color("e0502f")
const MP_COL := Color("3f8fe0")
const ATB_COL := Color("e8a93a")
const FOE_COL := Color("d3301f")
const DRAIN := 1.6                    ## 血條每秒最多追幾成
const DIGIT_KERN := 0.82
const CMD := ["攻擊", "技能", "道具", "逃跑"]
const CMD_ART := ["gem_atk", "gem_skill", "gem_item", "gem_run"]
const CMD_X := [78.0, 190.0, 290.0, 388.0]
const ROW := Vector2(420, 58)
const PARTY_X := 456.0                ## 隊伍狀態從這裡排到右緣
const WIDE := 380.0                    ## 結算內容欄寬
const TRACK := Rect2(620, 48, 440, 0) ## 行動順序的軌道
## 半身像裁切：[臉中心 x, 頂 y, 邊長]，皆為佔圖寬的比例
const BUST := {"ludo": [.5, .0, .62], "marin": [.5, .0, .68], "alan": [.5, .0, .5]}

## 頭目特寫裁切：[中心 x, 中心 y, 寬]，皆為佔圖寬的比例；沒列到的用場上的模型圖
const BOSS_CUT := {"necro": [.50, .25, .42], "goblin_chief": [.58, .46, .86], "bear_dire": [.60, .50, .98], "shadow_demon": [.54, .36, .66]}
## 頭目特寫的範圍：上緣與血條齊平，右側的斜線與弧線對齊 boss_frame.png
const BOSS_FACE := [Vector2(26, 62), Vector2(186, 62), Vector2(173, 101), Vector2(165, 119), Vector2(158, 138), Vector2(152, 156), Vector2(147, 170), Vector2(139, 180), Vector2(128, 186), Vector2(26, 186)]
const BOSS_EYE := Vector2(92, 122)    ## 臉的中心放在這裡
const BOSS_SPAN := 124.0              ## 裁切寬度對應的畫面寬

static var log_on := false            ## 戰鬥訊息預設不顯示，同一次遊戲記住玩家的切換

var b: Node                           ## 狀態機
var cmds: Array = []
var cmd_art: Array = []
var skill_rows: Array = []
var item_rows: Array = []
var foe_nodes: Array = []
var hero_nodes: Array = []
var cards: Array = []
var cmd_box := Control.new()
var cmd_glow: TextureRect
var list_box := Control.new()
var list_gem: TextureRect
var list_title: Label
var list_wash: ColorRect
var list_line: TextureRect
var list_back: Control
var empty: Label
var aim_box := Control.new()
var aim_head: Label
var aim_name: Label
var aim_num: Label
var aim_bar: Dictionary
var auto_btn: Control
var log_btn: Control
var log_box := Control.new()
var log_text: Label
var boss_box := Control.new()
var boss_name: Label
var boss_bar: Dictionary
var boss_pic := Polygon2D.new()
var boss_of: Variant = null
var boss_jolt := 0.0
var boss_was := 0.0
var cap_box := Control.new()
var cap_text: Label
var cap_tween: Tween
var track := Control.new()
var tokens: Array = []
var pointer: TextureRect
var ring_turn: MeshInstance3D
var ring_aim: MeshInstance3D
var result: Control = null
var result_page: VBoxContainer
var before := {}                       ## 開打前的等級、技能、金幣、道具，結算時比較用
var digits: Texture2D = load("res://assets/ui/dmg_digits.png")
var clock := 0.0


func setup(machine: Node) -> void:
	b = machine
	before = {"gold": GameState.gold, "inv": GameState.item_inv.duplicate(), "gear": GameState.eq_inv.size()}
	for u in b.heroes: before[u.id] = {"lv": u.lv, "sk": u.sk.duplicate()}
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_wash(Rect2(0, size.y - 250, size.x, 250), Color(.012, .02, .055, .90), Vector4(0, .95, 0, 0)))
	add_child(_wash(Rect2(0, 0, size.x, 130), Color(.012, .02, .055, .62), Vector4(0, 0, 0, 1)))
	for u in b.foes: foe_nodes.append(_unit_node(u))
	for u in b.heroes: hero_nodes.append(_unit_node(u))
	ring_turn = _ring(Color(1.0, .80, .36), 1.5)
	ring_aim = _ring(Color(1.0, .36, .22), 1.9)
	_build_track()
	_build_commands()
	_build_list()
	_build_cards()
	_build_aim()
	_build_top()
	pointer = _art("pointer", Vector2(34, 51))
	add_child(pointer)
	# 開場由黑淡入，同時鏡頭往前推（battle_stage.gd 的 zoom）
	var veil := ColorRect.new()
	veil.color = Color.BLACK
	veil.size = size
	veil.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(veil)
	var t := create_tween()
	t.tween_property(veil, "modulate:a", 0.0, .5)
	t.tween_callback(veil.queue_free)


# --- 零件 ----------------------------------------------------------------

func _wash(r: Rect2, tint: Color, edge: Vector4) -> ColorRect:
	var c := ColorRect.new()
	c.position = r.position
	c.size = r.size
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.material = ShaderMaterial.new()
	c.material.shader = Wash
	c.material.set_shader_parameter("tint", tint)
	c.material.set_shader_parameter("edge", edge)
	return c


func _text(text: String, px: int, color := IVORY) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", Serif)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(.03, .03, .08, .82))
	l.add_theme_constant_override("outline_size", maxi(4, px / 5))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


func _put(l: Label, r: Rect2, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	l.position = r.position
	l.size = r.size
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _picture(tex: Texture2D, size_: float, filter := TEXTURE_FILTER_LINEAR_WITH_MIPMAPS) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.texture_filter = filter
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2.ONE * size_
	t.mouse_filter = MOUSE_FILTER_IGNORE
	return t


func _art(name_: String, size_: Vector2) -> TextureRect:
	var t := _picture(load(ART + name_ + ".png"), 0)
	t.size = size_
	return t


func _bar(color: Color, size_: Vector2) -> Dictionary:
	var r := ColorRect.new()
	r.size = size_
	r.mouse_filter = MOUSE_FILTER_IGNORE
	r.material = ShaderMaterial.new()
	r.material.shader = Bar
	r.material.set_shader_parameter("px", size_)
	r.material.set_shader_parameter("tint", color)
	return {"node": r, "mat": r.material, "shown": 1.0}


## 實際血量立刻到位，後面一截淺色慢慢追上。
func _set_bar(bar: Dictionary, now: float, full: float, delta: float) -> void:
	var r := clampf(now / maxf(1.0, full), 0, 1)
	bar.shown = r if r > bar.shown else move_toward(bar.shown, r, DRAIN * delta * maxf(.15, bar.shown - r))
	bar.mat.set_shader_parameter("ratio", r)
	bar.mat.set_shader_parameter("trail", bar.shown)


func _touch(r: Rect2, input: Callable) -> Control:
	var c := Control.new()
	c.position = r.position
	c.size = r.size
	c.mouse_filter = MOUSE_FILTER_STOP
	c.gui_input.connect(input)
	return c


## 圓章按鈕。
func _seal(art: String, label: String, pressed: Callable) -> Control:
	var c := _touch(Rect2(0, 0, 64, 76), func(e: InputEvent): if b._is_click(e): pressed.call())
	var p := _art(art, Vector2(52, 52))
	p.position = Vector2(6, 0)
	c.add_child(p)
	c.add_child(_put(_text(label, 15, PALE), Rect2(-10, 50, 84, 24), HORIZONTAL_ALIGNMENT_CENTER))
	return c


## 腳下的法陣：放在 3D 地面上，會被角色擋住、隨鏡頭透視。
func _ring(color: Color, width: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = PlaneMesh.new()
	m.mesh.size = Vector2.ONE * width
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = load(ART + "ring.png")
	mat.albedo_color = color
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	b.stage.add_child(m)
	return m


func _set_ring(ring: MeshInstance3D, u: Variant, spin: float) -> void:
	ring.visible = u != null
	if u == null: return
	ring.position = b.stage.unit(u).position + Vector3(0, .03, .12)
	ring.rotation.y = clock * spin
	ring.scale = Vector3.ONE * (1.0 + sin(clock * 4.0) * .03) * (1.35 if u.get("big", false) else 1.0)


## 頭像貼圖與裁切範圍（貼圖座標 0～1）。敵人取待機第一格的上半身。
func _face(u: Dictionary) -> Dictionary:
	if u.side == "hero":
		var path := "res://assets/ui/face_%s.png" % u.get("sprite", "")
		return {"tex": load(path if ResourceLoader.exists(path) else "res://assets/ui/face_default.png"), "uv": Rect2(.04, .0, .92, .92)}
	var body: BattleUnit = b.stage.unit(u)
	var tex: Texture2D = body.mat.get_shader_parameter("tex")
	var full := tex.get_size()
	var side: float = clampf(body.meta.top * .62, 40, 130)
	var at := Vector2(body.meta.foot[0] - side * .42, body.meta.foot[1] - body.meta.top - side * .06)
	return {"tex": tex, "uv": Rect2(at / full, Vector2.ONE * side / full)}


# --- 版面 ----------------------------------------------------------------

func _build_commands() -> void:
	cmd_box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cmd_box)
	cmd_glow = _art("glow", Vector2(210, 210))
	cmd_glow.material = CanvasItemMaterial.new()
	cmd_glow.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	cmd_box.add_child(cmd_glow)
	for i in 4:
		var w := 116.0 if i == 0 else 96.0
		var c := _touch(Rect2(CMD_X[i] - w * .5, size.y - 164, w, 156), b._on_cmd_gui_input.bind(i))
		var h := 124.0 if i == 0 else 102.0
		var g := _art(CMD_ART[i], Vector2(h * 440 / 560, h))
		g.position = Vector2((w - g.size.x) * .5, 122 - h)
		g.pivot_offset = Vector2(g.size.x * .5, h)
		c.add_child(g)
		c.add_child(_put(_text(CMD[i], 23 if i == 0 else 20), Rect2(-10, 120, w + 20, 32), HORIZONTAL_ALIGNMENT_CENTER))
		cmd_box.add_child(c)
		cmds.append(c)
		cmd_art.append(g)


func _build_list() -> void:
	list_box.mouse_filter = MOUSE_FILTER_STOP
	add_child(list_box)
	list_wash = _wash(Rect2(), Color(.015, .025, .07, .93), Vector4(0, .30, .30, 0))
	list_box.add_child(list_wash)
	list_gem = _art("gem_skill", Vector2(50, 64))
	list_gem.position = Vector2(20, 36)
	list_box.add_child(list_gem)
	list_title = _put(_text("", 28, GOLD), Rect2(82, 40, 200, 40))
	list_box.add_child(list_title)
	list_line = _art("line_l", Vector2(390, 26))
	list_line.position = Vector2(76, 76)
	list_line.stretch_mode = TextureRect.STRETCH_SCALE
	list_box.add_child(list_line)
	list_back = _seal("seal_back", "返回", b._on_back_pressed)
	list_box.add_child(list_back)
	for i in 10:
		skill_rows.append(_row(b._on_skill_gui_input.bind(i)))
		item_rows.append(_row(b._on_item_gui_input.bind(i)))
	empty = _put(_text("沒有可用的道具", 20, PALE), Rect2(84, 114, 300, 60))
	list_box.add_child(empty)


func _row(input: Callable) -> Control:
	var c := _touch(Rect2(Vector2.ZERO, ROW), input)
	var lit := _wash(Rect2(Vector2.ZERO, ROW), Color(.86, .58, .20, .55), Vector4(.0, .0, .9, .0))
	c.add_child(lit)
	var pic := _picture(null, 0)
	pic.position = Vector2(22, 7)
	pic.size = Vector2(44, 44)
	c.add_child(pic)
	c.add_child(_put(_text("", 22), Rect2(82, 1, 240, 32)))
	c.add_child(_put(_text("", 15, PALE), Rect2(82, 31, 260, 24)))
	c.add_child(_put(_text("", 22, Color("9fd4ff")), Rect2(ROW.x - 116, 4, 96, 48), HORIZONTAL_ALIGNMENT_RIGHT))
	list_box.add_child(c)
	return c


func _fill_row(c: Control, on: bool, tex: Texture2D, name_: String, sub: String, right: String, usable: bool) -> void:
	c.show()
	c.get_child(0).visible = on
	c.get_child(1).texture = tex
	c.get_child(2).text = name_
	c.get_child(3).text = sub
	c.get_child(4).text = right
	c.modulate = Color.WHITE if usable else Color(.7, .7, .8, .5)


func _build_cards() -> void:
	var n: int = b.heroes.size()
	var w := minf(272.0, (size.x - 12 - PARTY_X) / n)
	for i in n:
		var u: Dictionary = b.heroes[i]
		var small := w < 240
		var c := _touch(Rect2(size.x - 12 - (n - i) * w, size.y - 164, w, 160), b._on_unit_gui_input.bind(u))
		add_child(c)
		var light := _art("glow", Vector2(230, 230))
		light.position = Vector2(-52, -34)
		light.material = CanvasItemMaterial.new()
		light.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		c.add_child(light)
		var pic := _bust(u, 128.0 if small else 156.0)
		pic.position = Vector2(-16 if small else -18, 160 - pic.size.y - 6)
		c.add_child(pic)
		var x := 84.0 if small else 114.0
		var bw := w - x - 14
		var name_ := _put(_text(u.name, 23), Rect2(x + 2, 6, bw, 32))
		c.add_child(name_)
		c.add_child(_put(_text("Lv %d" % u.lv, 15, PALE), Rect2(x, 10, bw, 28), HORIZONTAL_ALIGNMENT_RIGHT))
		var card := {"unit": u, "node": c, "pic": pic, "name": name_, "light": light, "y": c.position.y, "jolt": 0.0, "was": u.hp}
		for k in [["hp", HP_COL, 38.0, 30, 13.0, 76.0], ["mp", MP_COL, 88.0, 20, 9.0, 115.0]]:
			c.add_child(_put(_text(k[0].to_upper(), 14, PALE), Rect2(x + 2, k[2] + (7 if k[0] == "hp" else 0), 30, 24)))
			var num := _put(_text("", k[3] - (5 if small and k[0] == "hp" else 0)), Rect2(x + 26, k[2], bw - 26 - 44, 32 if k[0] == "hp" else 24), HORIZONTAL_ALIGNMENT_RIGHT)
			c.add_child(num)
			c.add_child(_put(_text("/%d" % u["max" + k[0]], 15, PALE), Rect2(x + bw - 42, k[2] + (8 if k[0] == "hp" else 2), 46, 24)))
			var bar := _bar(k[1], Vector2(bw, k[4]))
			bar.node.position = Vector2(x, k[5])
			c.add_child(bar.node)
			card[k[0]] = bar
			card[k[0] + "t"] = num
		card.atb = _bar(ATB_COL, Vector2(bw + 8, 11))
		card.atb.node.position = Vector2(x - 4, 137)
		c.add_child(card.atb.node)
		cards.append(card)


func _bust(u: Dictionary, h: float) -> TextureRect:
	var path := "res://assets/ui/portrait_%s.png" % u.get("sprite", "")
	var tex: Texture2D = load(path if ResourceLoader.exists(path) else "res://assets/ui/face_default.png")
	var cut: Array = BUST.get(u.get("sprite", ""), [.5, .0, .62])
	var full := tex.get_size()
	var a := AtlasTexture.new()
	a.atlas = tex
	a.region = Rect2(full.x * (cut[0] - cut[2] / 2), full.x * cut[1], full.x * cut[2], full.x * cut[2])
	var t := _picture(a, 0)
	t.size = Vector2(h, h)
	t.material = ShaderMaterial.new()
	t.material.shader = Fade
	t.material.set_shader_parameter("region", Vector4(a.region.position.x / full.x, a.region.position.y / full.y, a.region.size.x / full.x, a.region.size.y / full.y))
	return t


func _build_track() -> void:
	track.mouse_filter = MOUSE_FILTER_IGNORE
	track.draw.connect(_draw_track)
	add_child(track)
	for u in b.foes + b.heroes:
		var f := _face(u)
		f.unit = u
		f.at = 0.0
		f.fade = 1.0
		tokens.append(f)


## 行動順序：頭像沿金線往右走，碰到右端的水晶就輪到他。我方在線上、敵方在線下。
func _draw_track() -> void:
	var y := TRACK.position.y
	var x0 := TRACK.position.x
	var x1 := TRACK.end.x
	track.draw_line(Vector2(x0, y), Vector2(x1, y), Color(.05, .04, .06, .8), 7.0, true)
	track.draw_line(Vector2(x0, y), Vector2(x1, y), Color("e9c375"), 2.5, true)
	for i in 5:
		var x := lerpf(x0, x1, i / 5.0)
		track.draw_colored_polygon(PackedVector2Array([Vector2(x, y - 6), Vector2(x + 4, y), Vector2(x, y + 6), Vector2(x - 4, y)]), Color("e9c375"))
	track.draw_texture_rect(Glow, Rect2(x1 - 34, y - 48, 96, 96), false, Color(1, 1, 1, .6))
	var order := tokens.duplicate()
	order.sort_custom(func(p, q): return p.at < q.at)
	# 同一邊的頭像至少錯開 34，擠在一起時後面的往左讓
	var limit := {"hero": x1 - 6, "foe": x1 - 6}
	for i in range(order.size() - 1, -1, -1):
		var side: String = order[i].unit.side
		order[i].x = minf(lerpf(x0, x1 - 6, order[i].at), limit[side])
		if order[i].fade > .01: limit[side] = order[i].x - 34
	for f in order:
		if f.fade <= .01: continue
		var hero: bool = f.unit.side == "hero"
		var hot: bool = f.get("hot", false)
		var r := 25.0 if hot else 20.0
		var c := Vector2(f.x, y + (-17.0 if hero else 21.0))
		var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		var uv := PackedVector2Array()
		for d in [Vector2(.5, 0), Vector2(1, .5), Vector2(.5, 1), Vector2(0, .5)]: uv.append(f.uv.position + d * f.uv.size)
		track.draw_colored_polygon(pts, Color(.10, .16, .30, f.fade) if hero else Color(.26, .08, .09, f.fade))
		track.draw_colored_polygon(pts, Color(1, 1, 1, f.fade), uv, f.tex)
		var o := r * 1.32
		track.draw_texture_rect(TokenHero if hero else TokenFoe, Rect2(c - Vector2(o, o), Vector2(o, o) * 2), false, Color(1.25, 1.2, 1.1, f.fade) if hot else Color(1, 1, 1, f.fade))
	track.draw_texture_rect(Gem, Rect2(x1 + 2, y - 28, 44, 56), false)


func _build_aim() -> void:
	aim_box.mouse_filter = MOUSE_FILTER_IGNORE
	aim_box.position = Vector2(0, size.y - 150)
	add_child(aim_box)
	var back := _seal("seal_back", "返回", b._on_back_pressed)
	back.position = Vector2(20, 46)
	aim_box.add_child(back)
	aim_head = _put(_text("", 18, GOLD), Rect2(104, 14, 300, 26))
	aim_name = _put(_text("", 30), Rect2(104, 40, 330, 42))
	aim_num = _put(_text("", 17, PALE), Rect2(104, 104, 320, 26))
	var line := _art("line_l", Vector2(320, 24))
	line.stretch_mode = TextureRect.STRETCH_SCALE
	line.position = Vector2(98, 78)
	aim_bar = _bar(FOE_COL, Vector2(310, 14))
	aim_bar.node.position = Vector2(102, 104)
	for c in [aim_head, aim_name, line, aim_bar.node]: aim_box.add_child(c)


func _build_top() -> void:
	log_btn = _seal("seal_log", "訊息", func(): log_on = not log_on)
	log_btn.position = Vector2(size.x - 152, 14)
	auto_btn = _seal("seal_auto", "自動", b._on_auto_pressed)
	auto_btn.position = Vector2(size.x - 80, 14)
	add_child(log_btn)
	add_child(auto_btn)
	log_box.mouse_filter = MOUSE_FILTER_IGNORE
	log_box.position = Vector2(0, 204)
	log_box.add_child(_wash(Rect2(0, 0, 380, 92), Color(.015, .025, .07, .85), Vector4(0, .15, .35, .15)))
	log_text = _put(_text("", 18), Rect2(24, 8, 320, 76))
	log_text.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	log_box.add_child(log_text)
	add_child(log_box)
	boss_box.mouse_filter = MOUSE_FILTER_IGNORE
	boss_box.add_child(_wash(Rect2(0, 14, 700, 96), Color(.03, .01, .03, .72), Vector4(.0, .3, .4, .3)))
	boss_name = _put(_text("", 27, Color("ffe0c0")), Rect2(38, 18, 480, 36))
	boss_bar = _bar(FOE_COL, Vector2(438, 24))
	boss_bar.node.position = Vector2(172, 62)
	boss_box.add_child(boss_name)
	boss_box.add_child(boss_bar.node)
	var under := Polygon2D.new()          # 弧線與血條之間的小三角
	under.polygon = PackedVector2Array([Vector2(168, 86), Vector2(222, 86), Vector2(190, 92), Vector2(173, 106)])
	under.color = Color("14080f")
	boss_box.add_child(under)
	var back := Polygon2D.new()
	back.polygon = PackedVector2Array(BOSS_FACE)
	back.color = Color("2c1020")
	boss_box.add_child(back)
	boss_pic.polygon = back.polygon
	boss_pic.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	boss_box.add_child(boss_pic)
	var frame := _art("boss_frame", Vector2(632, 176))
	frame.position = Vector2(2, 38)
	boss_box.add_child(frame)
	add_child(boss_box)
	cap_box.mouse_filter = MOUSE_FILTER_IGNORE
	cap_box.size = Vector2(760, 74)
	cap_box.position = Vector2((size.x - 760) / 2, 158)
	cap_box.pivot_offset = cap_box.size / 2
	cap_box.add_child(_wash(Rect2(0, 6, 760, 62), Color(.015, .02, .06, .9), Vector4(.42, .06, .42, .06)))
	for y in [-11, 53]:
		var l := _art("line", Vector2(700, 33))
		l.stretch_mode = TextureRect.STRETCH_SCALE
		l.position = Vector2(30, y)
		cap_box.add_child(l)
	cap_text = _put(_text("", 34, Color("fff0c4")), Rect2(0, 6, 760, 60), HORIZONTAL_ALIGNMENT_CENTER)
	cap_box.add_child(cap_text)
	cap_box.modulate.a = 0
	add_child(cap_box)


## 單位的點擊範圍與血條，每幀跟著 3D 位置走。
func _unit_node(u: Dictionary) -> Dictionary:
	var hit := _touch(Rect2(), b._on_unit_gui_input.bind(u))
	add_child(hit)
	var n := {"unit": u, "sprite": hit, "body": b.stage.unit(u)}
	n.tag = _put(_text("", 17, GOLD), Rect2(0, 0, 220, 26), HORIZONTAL_ALIGNMENT_CENTER)
	add_child(n.tag)
	if u.side == "foe" and not u.big:
		n.bar = _bar(FOE_COL, Vector2(92, 11))
		add_child(n.bar.node)
	return n


# --- 每幀 ----------------------------------------------------------------

func _over(body: BattleUnit) -> Vector2:
	return b.stage.to_screen(body.position + Vector3(0, body.top + .1, BattleUnit.FORWARD * .3))


func refresh(delta: float) -> void:
	clock += delta
	var st: String = b.state
	var mine: bool = b.actor != null and b.actor.side == "hero"
	var over := st in ["win", "lose"]
	var choosing: bool = mine and st in ["menu", "skill", "item", "target", "target_ally"]
	var aim: Variant = null
	if st in ["target", "target_ally"]:
		var pool: Array = b.foes.filter(func(u): return u.alive) if st == "target" else b.ally_pool()
		if not pool.is_empty(): aim = pool[b.t_sel % pool.size()]
	for n in foe_nodes + hero_nodes:
		var body: BattleUnit = n.body
		var head := _over(body)
		var foot: Vector2 = b.stage.to_screen(body.position)
		var half: float = maxf(44.0, (foot.y - head.y) * .42)
		n.sprite.position = Vector2(foot.x - half, head.y)
		n.sprite.size = Vector2(half * 2, foot.y - head.y + 16)
		n.sprite.visible = n.unit.alive and not over
		n.tag.visible = n.sprite.visible
		n.tag.text = _tags(n.unit)
		n.tag.position = Vector2(foot.x - 110, head.y - 26)
		if n.has("bar"):
			n.bar.node.visible = n.sprite.visible
			n.bar.node.position = Vector2(foot.x - 46, foot.y + 12)
			_set_bar(n.bar, n.unit.hp, n.unit.maxhp, delta)
	_set_ring(ring_turn, b.actor if choosing else null, .5)
	_set_ring(ring_aim, aim, -.8)
	ring_aim.material_override.albedo_color = Color(1.0, .36, .22) if st == "target" else Color(.35, 1.0, .55)
	pointer.visible = aim != null
	if aim != null: pointer.position = _over(b.stage.unit(aim)) - Vector2(17, 60 - sin(clock * 6.0) * 5.0)
	_refresh_commands(st, mine, over)
	_refresh_list(st, mine)
	_refresh_aim(st, aim, delta)
	_refresh_cards(aim, choosing, over, delta)
	for f in tokens:
		var u: Dictionary = f.unit
		f.at = lerpf(f.at, clampf(u.atb / 100.0, 0, 1), minf(1.0, delta * 12.0))
		f.hot = aim != null and is_same(u, aim) or choosing and is_same(u, b.actor)
		f.fade = move_toward(f.fade, 1.0 if u.alive else 0.0, delta * 2.0)
	track.visible = not over
	track.queue_redraw()
	var boss: Array = b.foes.filter(func(f): return f.big and (f.alive or boss_bar.shown > .01))
	boss_box.visible = not boss.is_empty() and not over
	if boss_box.visible:
		if not is_same(boss_of, boss[0]): _show_boss(boss[0])
		if boss[0].hp < boss_was: boss_jolt = 1.0
		boss_was = boss[0].hp
		boss_jolt = move_toward(boss_jolt, 0.0, delta * 3.0)
		boss_box.position = Vector2(sin(clock * 70.0) * 4.0 * boss_jolt, 0)
		boss_pic.color = Color(1.2, 1.2, 1.2).lerp(Color(1.6, .6, .5), boss_jolt)
		_set_bar(boss_bar, boss[0].hp, boss[0].maxhp, delta)
	log_box.visible = log_on and not over
	log_text.text = b.msg
	for k in [[auto_btn, AutoBattle.is_enabled()], [log_btn, log_on]]:
		k[0].visible = not over
		k[0].modulate = Color(1.35, 1.2, .85) if k[1] else Color(.85, .87, .95, .9)
	if over and result == null: _build_result(st == "win")


func _show_boss(u: Dictionary) -> void:
	boss_of = u
	boss_was = u.hp
	boss_name.text = u.name
	var path := "res://assets/ui/portrait_%s.png" % u.id
	var eye: Vector2                      ## 貼圖上對到 BOSS_EYE 的點（像素）
	var width: float                      ## 貼圖上對到 BOSS_SPAN 的寬
	if BOSS_CUT.has(u.id) and ResourceLoader.exists(path):
		boss_pic.texture = load(path)
		var cut: Array = BOSS_CUT[u.id]
		var w: float = boss_pic.texture.get_width()
		eye = Vector2(cut[0], cut[1]) * w
		width = cut[2] * w
	else:
		var f := _face(u)
		boss_pic.texture = f.tex
		eye = f.uv.get_center() * f.tex.get_size()
		width = f.uv.size.x * f.tex.get_width()
	var uv := PackedVector2Array()
	for p in BOSS_FACE: uv.append(eye + (p - BOSS_EYE) * width / BOSS_SPAN)
	boss_pic.uv = uv


func _refresh_commands(st: String, mine: bool, over: bool) -> void:
	var on := mine and st == "menu"
	cmd_box.visible = not over and st not in ["skill", "item", "target", "target_ally"]
	cmd_box.modulate = Color.WHITE if on else Color(.42, .44, .55, .8)
	cmd_glow.visible = on
	for i in 4:
		var g: TextureRect = cmd_art[i]
		var hot: bool = on and i == b.sel
		g.scale = g.scale.lerp(Vector2.ONE * (1.10 if hot else 1.0), .25)
		g.modulate = Color(1.18, 1.14, 1.08) if hot else Color(.86, .88, .95)
		cmds[i].get_child(1).add_theme_color_override("font_color", GOLD if hot else IVORY)
		if hot:
			cmd_glow.position = cmds[i].position + Vector2(cmds[i].size.x * .5 - 105, -42)
			cmd_glow.modulate.a = .75 + sin(clock * 3.5) * .2


func _refresh_cards(aim: Variant, choosing: bool, over: bool, delta: float) -> void:
	for c in cards:
		var u: Dictionary = c.unit
		var now: bool = choosing and is_same(u, b.actor)
		var picked: bool = aim != null and is_same(u, aim)
		if u.hp < c.was: c.jolt = 1.0
		c.was = u.hp
		c.jolt = move_toward(c.jolt, 0.0, delta * 3.0)
		c.node.visible = not over
		c.node.position.y = lerpf(c.node.position.y, c.y - (10.0 if now or picked else 0.0), minf(1.0, delta * 14.0)) + sin(clock * 70.0) * 4.0 * c.jolt
		c.light.visible = now or picked
		c.light.modulate = Color(.5, 1.2, .7, .7) if picked and not now else Color(1, 1, 1, .95 + sin(clock * 3.5) * .15)
		c.name.add_theme_color_override("font_color", GOLD if now else IVORY)
		for k in ["hp", "mp"]:
			_set_bar(c[k], u[k], u["max" + k], delta)
			c[k + "t"].text = str(int(u[k]))
		var low: bool = u.hp < u.maxhp * .3
		c.hp.mat.set_shader_parameter("tint", LOW_COL if low else HP_COL)
		c.hpt.add_theme_color_override("font_color", Color("ff8a66") if low else IVORY)
		c.atb.shown = 0.0
		_set_bar(c.atb, u.atb if u.alive else 0.0, 100.0, delta)
		c.atb.mat.set_shader_parameter("pulse", .35 + .25 * sin(clock * 6.0) if u.atb >= 100 else 0.0)
		c.pic.material.set_shader_parameter("gray", 0.0 if u.alive else 1.0)
		c.pic.material.set_shader_parameter("lit", 1.0 if now else 0.0)
		c.pic.modulate = Color.WHITE.lerp(Color(1.5, .55, .45), c.jolt)


func _refresh_aim(st: String, aim: Variant, delta: float) -> void:
	aim_box.visible = aim != null
	if aim == null: return
	aim_head.text = "選擇目標" if st == "target" else "選擇同伴"
	aim_name.text = aim.name
	aim_bar.shown = 0.0
	aim_bar.mat.set_shader_parameter("tint", FOE_COL if st == "target" else HP_COL)
	_set_bar(aim_bar, aim.hp, aim.maxhp, delta)


## 單位頭上的狀態字。
func _tags(u: Dictionary) -> String:
	var out := PackedStringArray()
	for k in [["cover", "受援護"], ["guard", "架刃"], ["counter", "反擊"], ["mark", "破綻"]]:
		if u.has(k[0]): out.append(k[1])
	if int(u.get("evade", 0)) > 0: out.append("掩護 %d" % u.evade)
	return "・".join(out)


## 技能清單的說明；沒寫說明的由資料組出「對象・類型・倍率」。
func _skill_note(sk: SkillDef) -> String:
	if sk.desc != "": return sk.desc
	var who: String = {"enemy": "敵方單體", "all_enemies": "敵方全體", "ally": "我方單體"}.get(sk.target, "")
	var what := "回復" if sk.kind == "heal" else "魔法" if sk.attr == "int" else "物理"
	return "%s・%s・威力 %s 倍" % [who, what, MenuLogic.num(sk.mult)]


func _refresh_list(st: String, mine: bool) -> void:
	list_box.visible = mine and st in ["skill", "item"]
	if not list_box.visible: return
	var skills := st == "skill"
	list_title.text = "技能" if skills else "道具"
	list_gem.texture = load(ART + ("gem_skill.png" if skills else "gem_item.png"))
	var data: Array = b._skills_for(b.actor) if skills else b._battle_items()
	var rows := skill_rows if skills else item_rows
	for r in item_rows if skills else skill_rows: r.hide()
	empty.visible = data.is_empty()
	var cols := 1 if data.size() <= 5 else 2
	var lines := maxi(2, ceili(data.size() / float(cols)))
	# 一欄時收在隊伍狀態左邊；兩欄時抬到隊伍狀態上方
	var w := ROW.x * cols + 30.0
	var h := 110.0 + lines * (ROW.y + 2) + 14
	list_box.size = Vector2(w, h)
	list_box.position = Vector2(0, size.y - h - (0.0 if cols == 1 else 166.0))
	list_wash.size = Vector2(w + 150, h)
	list_back.position = Vector2(w - 92, 28)
	for i in rows.size():
		if i >= data.size():
			rows[i].hide()
			continue
		rows[i].position = Vector2((i % cols) * ROW.x, 110 + (i / cols) * (ROW.y + 2))
		if skills:
			var sk: SkillDef = data[i]
			var art := "gem_item.png" if sk.kind == "heal" else "gem_atk.png" if sk.kind == "damage" and sk.attr != "int" else "gem_skill.png"
			_fill_row(rows[i], i == b.s_sel, load(ART + art), "%s  Lv %d" % [sk.display_name, b.actor.sk.get(sk.id, 1)], _skill_note(sk), "%d MP" % sk.mp, b.actor.mp >= sk.mp)
		else:
			var it: ItemDef = data[i].meta
			_fill_row(rows[i], i == b.i_sel, load(it.icon) if ResourceLoader.exists(it.icon) else null, it.display_name, it.effect.trim_suffix("。"), "× %d" % data[i].n, DamageCalc.item_usable_in_battle(it))


# --- 飄字與字幕 ----------------------------------------------------------

func caption(text: String, hold := .85) -> void:
	cap_text.text = text
	if cap_tween: cap_tween.kill()
	cap_box.scale = Vector2(.7, 1)
	cap_tween = create_tween()
	cap_tween.tween_property(cap_box, "modulate:a", 1.0, .1)
	cap_tween.parallel().tween_property(cap_box, "scale:x", 1.0, .22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	cap_tween.tween_interval(hold)
	cap_tween.tween_property(cap_box, "modulate:a", 0.0, .25)


func popup(body: BattleUnit, text: String, color: Color) -> void:
	var l := PixelUI.label(text, 34, color, 7)
	l.reset_size()
	_launch(body, l, l.get_minimum_size(), false)


## 傷害用圖片數字，會心放大變紅並彈一下。
func popup_damage(body: BattleUnit, amount: int, crit: bool) -> void:
	var cell := Vector2(digits.get_width() / 10.0, digits.get_height())
	var s := (62.0 if crit else 42.0) / cell.y
	var line := Control.new()
	line.modulate = PixelUI.CRIT if crit else Color.WHITE
	var x := 0.0
	for ch in str(amount):
		var a := AtlasTexture.new()
		a.atlas = digits
		a.region = Rect2(cell.x * int(ch), 0, cell.x, cell.y)
		var t := _picture(a, 0)
		t.size = cell * s
		t.position.x = x
		line.add_child(t)
		x += cell.x * s * DIGIT_KERN
	_launch(body, line, Vector2(x, cell.y * s), crit)


func _launch(body: BattleUnit, c: Control, size_: Vector2, crit: bool) -> void:
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.pivot_offset = size_ / 2
	c.position = _over(body) + Vector2(-size_.x / 2 + randf_range(-10, 10), -size_.y * .4)
	c.scale = Vector2.ONE * .3
	add_child(c)
	var t := create_tween()
	t.tween_property(c, "scale", Vector2.ONE * (1.35 if crit else 1.12), .10).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2.ONE, .10)
	t.tween_interval(.25)
	t.tween_property(c, "position:y", c.position.y - 40, .4).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(c, "modulate:a", 0.0, .4)
	t.tween_callback(c.queue_free)


# --- 結算 ----------------------------------------------------------------

func _build_result(won: bool) -> void:
	result = Control.new()
	result.size = size
	result.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(result)
	# 勝利時只壓暗左側，右側留給主角
	result.add_child(_wash(Rect2(0, 0, size.x * (.62 if won else 1.0), size.y), Color(.012, .02, .05, .92), Vector4(0, 0, .48 if won else 0.0, 0)))
	if won: result.add_child(_wash(Rect2(size.x * .5 - 300, size.y - 130, 600, 130), Color(.012, .02, .05, .8), Vector4(.45, .6, .45, 0)))
	var title := _put(_plain("勝\n利" if won else "敗\n北", 58), Rect2(60, 56, 70, 170), HORIZONTAL_ALIGNMENT_CENTER)
	result.add_child(title)
	var rule := _hair(Vector2(1, size.y - 128))
	rule.position = Vector2(152, 64)
	result.add_child(rule)
	result_page = VBoxContainer.new()
	result_page.position = Vector2(184, 62)
	result_page.custom_minimum_size.x = WIDE
	result_page.mouse_filter = MOUSE_FILTER_IGNORE
	result_page.add_theme_constant_override("separation", 0)
	result.add_child(result_page)
	if won: _fill_result()
	else: result_page.add_child(_plain(b.win_msg, 20))
	# 點任何地方都能繼續；淡入完成前不收，避免戰鬥中連點直接跳過結算
	var ok := _touch(Rect2(Vector2.ZERO, size), func(e: InputEvent): if b._is_click(e) and result.modulate.a >= 1.0: b._on_result_confirm())
	var word := _plain("繼續" if won else "回到鎮上", 25)
	var w := 38.0 + word.get_minimum_size().x
	var gem := _art("gem_skill" if won else "gem_atk", Vector2(26, 33))
	gem.position = Vector2((size.x - w) * .5, size.y - 86)
	ok.add_child(gem)
	ok.add_child(_put(word, Rect2((size.x - w) * .5 + 38, size.y - 92, w - 38, 46)))
	result.add_child(ok)
	result.modulate.a = 0.0
	create_tween().tween_property(result, "modulate:a", 1.0, .5)


func _fill_result() -> void:
	var gain := Control.new()
	gain.custom_minimum_size.y = 38
	var x := 0.0
	for g in [["經驗", b.win_exp], ["金幣", GameState.gold - before.gold]]:
		x = _on_line(gain, _plain(g[0], 16, PALE), x, 28) + 10
		x = _on_line(gain, _plain("%d" % g[1], 26), x, 28) + 32
	result_page.add_child(gain)
	result_page.add_child(_space(Vector2(0, 20)))
	var points := false
	for u in b.heroes:
		var was: Dictionary = before[u.id]
		var up: bool = u.lv > was.lv
		points = points or up
		var need := ExpNeed.exp_need(int(u.lv))
		var row := Control.new()
		row.custom_minimum_size = Vector2(WIDE, 46)
		_on_line(row, _plain(u.name, 22), 0, 25)
		_on_line(row, _plain("Lv %d → %d" % [was.lv, u.lv] if up else "Lv %d" % u.lv, 18, GOLD if up else PALE), 100, 25)
		var tail := WIDE
		if need > 0: tail = _on_line(row, _plain("%d" % (need - int(u.exp)), 16, PALE), WIDE, 25, true) - 6
		_on_line(row, _plain("升級所需經驗" if need > 0 else "已滿級", 16, PALE), tail, 25, true)
		var under := _hair(Vector2(WIDE, 2))
		under.position.y = 37
		row.add_child(under)
		var fill := ColorRect.new()
		fill.color = GOLD if up else IVORY
		fill.position.y = 37
		fill.size = Vector2(0, 2)
		fill.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(fill)
		create_tween().tween_property(fill, "size:x", WIDE * (clampf(float(u.exp) / need, 0, 1) if need > 0 else 1.0), .9).set_delay(.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		result_page.add_child(row)
		var learned := PackedStringArray()
		for id in u.sk:
			if u.sk[id] and not was.sk.get(id, 0): learned.append(ContentDB.get_skill(id).display_name)
		if not learned.is_empty(): result_page.add_child(_note("習得　" + "、".join(learned), GOLD))
		result_page.add_child(_space(Vector2(0, 12)))
	if points: result_page.add_child(_note("可到選單使用新的技能點", PALE))
	var things := GridContainer.new()
	things.columns = 2
	things.add_theme_constant_override("h_separation", 0)
	things.add_theme_constant_override("v_separation", 4)
	for id in GameState.item_inv:
		var more: int = int(GameState.item_inv[id]) - int(before.inv.get(id, 0))
		var def: ItemDef = ContentDB.get_item(id)
		if more > 0 and def != null: things.add_child(_thing(def.icon, def.display_name + (" ×%d" % more if more > 1 else "")))
	for id in GameState.eq_inv.slice(before.gear):
		var gear: EquipmentDef = ContentDB.get_equipment(id)
		if gear != null: things.add_child(_thing(gear.icon, gear.display_name))
	if things.get_child_count() > 0:
		result_page.add_child(_space(Vector2(0, 14)))
		result_page.add_child(_plain("獲得", 16, PALE))
		result_page.add_child(_space(Vector2(0, 6)))
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_left", 20)
		pad.add_child(things)
		result_page.add_child(pad)
	if b.win_note != "":
		result_page.add_child(_space(Vector2(0, 18)))
		result_page.add_child(_plain(b.win_note, 18))


## 結算畫面的字：不描邊，只留一點影子。
func _plain(text: String, px: int, color := IVORY) -> Label:
	var l := _text(text, px, color)
	l.add_theme_constant_override("outline_size", 0)
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	return l


## 不同字級的字底部對齊，回傳另一側的邊緣。數字的底比中文高，往下補 1～2 像素。
func _on_line(box: Control, l: Label, x: float, base: float, right := false) -> float:
	var s := l.get_minimum_size()
	if l.text.unicode_at(0) < 0x2e80: base += 1 if l.get_theme_font_size("font_size") <= 16 else 2
	l.position = Vector2(x - s.x if right else x, base - Serif.get_ascent(l.get_theme_font_size("font_size")))
	box.add_child(l)
	return x - s.x if right else x + s.x


func _note(text: String, color: Color) -> Label:
	var l := _plain(text, 17, color)
	l.custom_minimum_size.x = WIDE
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	return l


func _hair(size_: Vector2) -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(IVORY, .24)
	c.size = size_
	c.mouse_filter = MOUSE_FILTER_IGNORE
	return c


func _space(size_: Vector2) -> Control:
	var c := Control.new()
	c.custom_minimum_size = size_
	c.mouse_filter = MOUSE_FILTER_IGNORE
	return c


func _thing(icon: Variant, name_: String) -> Control:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(180, 38)
	h.add_theme_constant_override("separation", 10)
	var path := String(icon if icon else "")
	h.add_child(_picture(load(path) if ResourceLoader.exists(path) else null, 34))
	h.add_child(_plain(name_, 18))
	return h