class_name BattleHud
extends Control
## 戰鬥的平面介面：指令、技能與道具清單、隊伍狀態、敵人血條、目標游標、飄字、結算。
## 只讀 battle_state_machine.gd 的狀態來畫；點擊一律轉交狀態機的 _on_*_gui_input()。

const Arrow := preload("res://scripts/battle/marker_arrow.gd")
const BG := Color(.055, .063, .11, .84)
const EDGE := Color("6a5c3c")
const DRAIN := 1.6                    ## 血條每秒最多追幾成
const CMD := Vector2(152, 60)
const ROW := Vector2(312, 52)
const DIGIT_KERN := 0.82
## 指令圖示：12×12 點陣，. 透明、# 深、o 主色、* 亮
const ICONS := {
	"攻擊": "..........**|.........*o*|........*o*.|.......*o*..|......*o*...|.....*o*....|#...*o*.....|##.*o*......|.##o*.......|..###.......|.##.##......|##...##.....",
	"技能": ".....**.....|.....**.....|....*oo*....|....*oo*....|****oooo****|.*oooooooo*.|..*oooooo*..|...*oooo*...|..*oooooo*..|..*oo**oo*..|.*o*....*o*.|.**......**.",
	"道具": "....####....|.....**.....|.....oo.....|....*oo*....|...*o..o*...|..*o....o*..|.*o......o*.|.*oooooooo*.|.*oooooo*o*.|.*ooooo**o*.|..*oooooo*..|...******...",
	"逃跑": ".......**...|.......**...|....****....|...*.oo*.*..|..*..oo.**..|.....oo.....|....*oo*....|....*..*....|.***...*....|.*......**..|.........*..|............",
}

static var log_on := false            ## 戰鬥訊息預設不顯示，同一次遊戲記住玩家的切換

var b: Node                           ## 狀態機
var cmds: Array = []
var skill_rows: Array = []
var item_rows: Array = []
var foe_nodes: Array = []
var hero_nodes: Array = []
var cards: Array = []
var cmd_box := Control.new()
var list_box := PanelContainer.new()
var list_title: Label
var skill_grid := GridContainer.new()
var item_grid := GridContainer.new()
var empty: Label
var hint := PanelContainer.new()
var hint_text: Label
var auto_btn: Button
var log_btn: Button
var log_box := PanelContainer.new()
var log_text: Label
var boss_box := VBoxContainer.new()
var boss_name: Label
var boss_bar: Dictionary
var cap_box := PanelContainer.new()
var cap_text: Label
var cap_tween: Tween
var turn_mark: Control
var target_mark: Control
var result: Control = null
var digits: Texture2D = load("res://assets/ui/dmg_digits.png")
var clock := 0.0


func setup(machine: Node) -> void:
	b = machine
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for u in b.foes: foe_nodes.append(_unit_node(u))
	for u in b.heroes: hero_nodes.append(_unit_node(u))
	_build_commands()
	_build_list()
	_build_cards()
	_build_top()
	turn_mark = Arrow.new()
	turn_mark.scale = Vector2.ONE * .62
	add_child(turn_mark)
	target_mark = Arrow.new()
	target_mark.modulate = Color(2.2, 1.7, .7)
	add_child(target_mark)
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

static func box(fill := BG, edge := EDGE, pad := 10.0) -> StyleBoxFlat:
	var s := PixelUI.panel_style(fill, 2, edge)
	s.set_content_margin_all(pad)
	s.shadow_color = Color(0, 0, 0, .35)
	s.shadow_size = 4
	return s


func _bar(color: Color, size_: Vector2) -> Dictionary:
	var back := Panel.new()
	back.custom_minimum_size = size_
	back.size = size_
	back.size_flags_vertical = SIZE_SHRINK_CENTER
	back.mouse_filter = MOUSE_FILTER_IGNORE
	var s := StyleBoxFlat.new()
	s.bg_color = Color(.07, .08, .12, .9)
	s.set_border_width_all(1)
	s.border_color = PixelUI.OUTLINE
	back.add_theme_stylebox_override("panel", s)
	var out := {"node": back, "w": size_.x - 4, "shown": 1.0}
	for part in [["trail", Color(1, .93, .75, .85)], ["fill", color], ["shine", color.lightened(.35)]]:
		var r := ColorRect.new()
		r.color = part[1]
		r.position = Vector2(2, 2)
		r.size = Vector2(out.w, size_.y - 4 if part[0] != "shine" else maxf(1, (size_.y - 4) * .3))
		r.mouse_filter = MOUSE_FILTER_IGNORE
		back.add_child(r)
		out[part[0]] = r
	return out


## 實際血量立刻到位，後面一截淺色慢慢追上。
func _set_bar(bar: Dictionary, now: float, full: float, delta: float) -> void:
	var r := clampf(now / maxf(1.0, full), 0, 1)
	bar.shown = r if r > bar.shown else move_toward(bar.shown, r, DRAIN * delta * maxf(.15, bar.shown - r))
	bar.fill.size.x = bar.w * r
	bar.shine.size.x = bar.w * r
	bar.trail.size.x = bar.w * bar.shown


func _icon(art: String, color: Color, px := 3) -> TextureRect:
	var rows := art.split("|")
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	for y in 12:
		for x in 12:
			var c := rows[y][x]
			if c != ".": img.set_pixel(x, y, {"#": color.darkened(.55), "o": color, "*": color.lightened(.55)}[c])
	return _picture(ImageTexture.create_from_image(img), 12 * px, TEXTURE_FILTER_NEAREST)


func _picture(tex: Texture2D, size_: float, filter := TEXTURE_FILTER_PARENT_NODE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.texture_filter = filter
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2.ONE * size_
	t.size_flags_vertical = SIZE_SHRINK_CENTER
	t.mouse_filter = MOUSE_FILTER_IGNORE
	return t


## 可點的一格：外框加一列內容。
func _cell(size_: Vector2, input: Callable) -> Dictionary:
	var p := PanelContainer.new()
	p.custom_minimum_size = size_
	p.mouse_filter = MOUSE_FILTER_STOP
	p.gui_input.connect(input)
	var line := HBoxContainer.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 10)
	p.add_child(line)
	return {"node": p, "line": line}


func _mark(p: PanelContainer, on: bool) -> void:
	if p.get_meta("on", 0) is bool and p.get_meta("on") == on: return
	p.set_meta("on", on)
	p.add_theme_stylebox_override("panel", box(Color(.22, .20, .20, .94) if on else BG, PixelUI.SEL if on else EDGE))


# --- 版面 ----------------------------------------------------------------

func _build_commands() -> void:
	cmd_box.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	cmd_box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cmd_box)
	var tint := [Color("e0785a"), Color("6fa8e6"), Color("7cc47a"), Color("c8b078")]
	for i in 4:
		var name_: String = ICONS.keys()[i]
		var c := _cell(CMD, b._on_cmd_gui_input.bind(i))
		c.line.add_child(_icon(ICONS[name_], tint[i]))
		c.line.add_child(PixelUI.label(name_, 25))
		c.node.position = Vector2(24 + (i % 2) * (CMD.x + 8), -24 - CMD.y * 2 - 8 + (i / 2) * (CMD.y + 8))
		cmd_box.add_child(c.node)
		cmds.append(c.node)


func _build_list() -> void:
	list_box.add_theme_stylebox_override("panel", box(BG, EDGE, 12))
	add_child(list_box)
	var v := VBoxContainer.new()
	list_box.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	list_title = PixelUI.label("", 20, PixelUI.GOLD)
	list_title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(list_title)
	head.add_child(_back_button())
	for i in 10:
		skill_rows.append(_row(skill_grid, b._on_skill_gui_input.bind(i)))
		item_rows.append(_row(item_grid, b._on_item_gui_input.bind(i)))
	v.add_child(skill_grid)
	v.add_child(item_grid)
	empty = PixelUI.label("沒有可用的道具", 18, PixelUI.DIM)
	v.add_child(empty)
	# 選目標時的提示
	hint.add_theme_stylebox_override("panel", box(BG, EDGE, 12))
	add_child(hint)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	hint.add_child(h)
	hint_text = PixelUI.label("", 20)
	h.add_child(hint_text)
	h.add_child(_back_button())


func _back_button() -> Button:
	var k := PixelUI.button("返回", PixelUI.WHITE, 18)
	k.custom_minimum_size = Vector2(84, 44)
	k.pressed.connect(b._on_back_pressed)
	return k


func _row(grid: GridContainer, input: Callable) -> PanelContainer:
	var c := _cell(ROW, input)
	c.line.add_child(_picture(null, 32))
	var name_ := PixelUI.label("", 20)
	name_.size_flags_horizontal = SIZE_EXPAND_FILL
	c.line.add_child(name_)
	c.line.add_child(PixelUI.label("", 18, PixelUI.CYAN))
	grid.add_child(c.node)
	return c.node


func _fill_row(p: PanelContainer, on: bool, tex: Texture2D, name_: String, right: String, usable: bool) -> void:
	p.show()
	_mark(p, on)
	var line := p.get_child(0)
	line.get_child(0).texture = tex
	line.get_child(0).visible = tex != null
	line.get_child(1).text = name_
	line.get_child(2).text = right
	line.modulate = Color.WHITE if usable else Color(1, 1, 1, .4)


func _build_cards() -> void:
	var n: int = b.heroes.size()
	var w := minf(290.0, (1280.0 - 372.0) / n - 8)
	for i in n:
		var u: Dictionary = b.heroes[i]
		var c := _cell(Vector2(w, 112), b._on_unit_gui_input.bind(u))
		c.line.add_theme_constant_override("separation", 8)
		var small := w < 240
		var face := "res://assets/ui/face_%s.png" % u.get("sprite", "")
		var pic := _picture(load(face) if ResourceLoader.exists(face) else null, 56 if small else 80)
		c.line.add_child(pic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		v.mouse_filter = MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 3)
		c.line.add_child(v)
		var top := HBoxContainer.new()
		top.mouse_filter = MOUSE_FILTER_IGNORE
		var name_ := PixelUI.label(u.name, 20)
		name_.size_flags_horizontal = SIZE_EXPAND_FILL
		top.add_child(name_)
		top.add_child(PixelUI.label("Lv %d" % u.lv, 14, PixelUI.CYAN))
		v.add_child(top)
		var bar_w: float = w - pic.custom_minimum_size.x - 32
		var card := {"unit": u, "node": c.node, "pic": pic, "name": name_}
		for k in [["hp", Color("5cbf5a")], ["mp", PixelUI.MP]]:
			var over := _bar(k[1], Vector2(bar_w, 19))
			var t := PixelUI.label("", 14, PixelUI.WHITE, 4)
			t.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			t.offset_right = -6
			t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			over.node.add_child(t)
			var tag := PixelUI.label(k[0].to_upper(), 12, PixelUI.WHITE, 4)
			tag.position = Vector2(5, 1)
			over.node.add_child(tag)
			v.add_child(over.node)
			card[k[0]] = over
			card[k[0] + "t"] = t
		card.atb = _bar(PixelUI.GOLD, Vector2(bar_w, 9))
		v.add_child(card.atb.node)
		c.node.set_anchors_preset(PRESET_BOTTOM_RIGHT)
		c.node.position = Vector2(-24 - (n - i) * (w + 8) + 8, -24 - 112)
		add_child(c.node)
		cards.append(card)


func _build_top() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	log_btn = PixelUI.button("訊息", PixelUI.CYAN, 18)
	log_btn.pressed.connect(func(): log_on = not log_on)
	auto_btn = PixelUI.button("自動", PixelUI.CYAN, 18)
	auto_btn.pressed.connect(b._on_auto_pressed)
	for k in [log_btn, auto_btn]:
		k.custom_minimum_size = Vector2(104, 46)
		row.add_child(k)
	row.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	row.position = Vector2(size.x - 240, 20)
	log_box.add_theme_stylebox_override("panel", box())
	log_box.position = Vector2(24, 20)
	log_box.mouse_filter = MOUSE_FILTER_IGNORE
	log_text = PixelUI.label("", 17)
	log_text.custom_minimum_size.x = 350
	log_text.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	log_box.add_child(log_text)
	add_child(log_box)
	boss_box.mouse_filter = MOUSE_FILTER_IGNORE
	boss_box.add_theme_constant_override("separation", 3)
	boss_name = PixelUI.label("", 21, Color("ffd0a8"), 6)
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_bar = _bar(Color("d2503c"), Vector2(520, 18))
	boss_box.add_child(boss_name)
	boss_box.add_child(boss_bar.node)
	boss_box.set_anchors_preset(PRESET_CENTER_TOP)
	boss_box.position = Vector2(-260, 14)
	add_child(boss_box)
	cap_box.add_theme_stylebox_override("panel", box(Color(.05, .05, .09, .9), PixelUI.GOLD, 12))
	cap_box.mouse_filter = MOUSE_FILTER_IGNORE
	cap_text = PixelUI.label("", 24, PixelUI.GOLD)
	cap_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_text.custom_minimum_size.x = 210
	cap_box.add_child(cap_text)
	cap_box.modulate.a = 0
	add_child(cap_box)


## 單位的點擊範圍與血條，每幀跟著 3D 位置走。
func _unit_node(u: Dictionary) -> Dictionary:
	var hit := Control.new()
	hit.mouse_filter = MOUSE_FILTER_STOP
	hit.gui_input.connect(b._on_unit_gui_input.bind(u))
	add_child(hit)
	var n := {"unit": u, "sprite": hit, "body": b.stage.unit(u)}
	if u.side == "foe" and not u.big:
		n.bar = _bar(PixelUI.HP, Vector2(84, 9))
		add_child(n.bar.node)
	if u.side == "foe":
		n.name = PixelUI.label(u.name, 18, PixelUI.SEL, 5)
		n.name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.name.size.x = 200
		add_child(n.name)
	return n


# --- 每幀 ----------------------------------------------------------------

func _over(body: BattleUnit) -> Vector2:
	return b.stage.to_screen(body.position + Vector3(0, body.top + .1, BattleUnit.FORWARD * .3))


func refresh(delta: float) -> void:
	clock += delta
	var st: String = b.state
	var mine: bool = b.actor != null and b.actor.side == "hero"
	var over := st in ["win", "lose"]
	var aim: Variant = null
	if st in ["target", "target_ally"]:
		var pool: Array = (b.foes if st == "target" else b.heroes).filter(func(u): return u.alive)
		if not pool.is_empty(): aim = pool[b.t_sel % pool.size()]
	for n in foe_nodes + hero_nodes:
		var body: BattleUnit = n.body
		var head := _over(body)
		var foot: Vector2 = b.stage.to_screen(body.position)
		var half: float = maxf(44.0, (foot.y - head.y) * .42)
		n.sprite.position = Vector2(foot.x - half, head.y)
		n.sprite.size = Vector2(half * 2, foot.y - head.y + 16)
		n.sprite.visible = n.unit.alive and not over
		if n.has("bar"):
			n.bar.node.visible = n.sprite.visible
			n.bar.node.position = Vector2(foot.x - 42, foot.y + 12)
			_set_bar(n.bar, n.unit.hp, n.unit.maxhp, delta)
		if n.has("name"):
			n.name.visible = aim != null and is_same(aim, n.unit)
			n.name.position = Vector2(foot.x - 100, foot.y + 20)
	var bob := sin(clock * 6.0) * 4.0
	turn_mark.visible = mine and st in ["menu", "skill", "item", "target", "target_ally"]
	if turn_mark.visible: turn_mark.position = _over(b.stage.unit(b.actor)) - Vector2(0, 26 - bob * .5)
	target_mark.visible = aim != null
	if aim != null: target_mark.position = _over(b.stage.unit(aim)) - Vector2(0, 38 - bob)
	cmd_box.visible = not over and st not in ["skill", "item", "target", "target_ally"]
	cmd_box.modulate = Color.WHITE if mine and st == "menu" else Color(.5, .5, .55, .85)
	for i in 4: _mark(cmds[i], mine and st == "menu" and i == b.sel)
	_refresh_list(st, mine)
	hint.visible = aim != null
	if hint.visible:
		hint_text.text = "選擇目標" if st == "target" else "選擇同伴"
		hint.reset_size()
		hint.position = Vector2(24, size.y - 24 - hint.size.y)
	for c in cards:
		var u: Dictionary = c.unit
		c.node.visible = not over
		_mark(c.node, mine and is_same(u, b.actor) or aim != null and is_same(u, aim))
		for k in ["hp", "mp"]:
			_set_bar(c[k], u[k], u["max" + k], delta)
			c[k + "t"].text = "%d / %d" % [u[k], u["max" + k]]
		var low: bool = u.hp < u.maxhp * .3
		c.hp.fill.color = PixelUI.HP if low else Color("5cbf5a")
		c.hp.shine.color = c.hp.fill.color.lightened(.35)
		c.atb.shown = 0.0
		_set_bar(c.atb, u.atb if u.alive else 0.0, 100.0, delta)
		c.atb.trail.size.x = 0
		c.pic.modulate = Color.WHITE if u.alive else Color(.4, .4, .5)
	var boss: Array = b.foes.filter(func(f): return f.big and (f.alive or boss_bar.shown > .01))
	boss_box.visible = not boss.is_empty() and not over
	if boss_box.visible:
		boss_name.text = boss[0].name
		_set_bar(boss_bar, boss[0].hp, boss[0].maxhp, delta)
	log_box.visible = log_on and not over
	log_text.text = b.msg
	auto_btn.get_parent().visible = not over
	auto_btn.add_theme_color_override("font_color", PixelUI.SEL if AutoBattle.is_enabled() else PixelUI.CYAN)
	auto_btn.text = "自動 開" if AutoBattle.is_enabled() else "自動 關"
	log_btn.text = "訊息 開" if log_on else "訊息 關"
	if over and result == null: _build_result(st == "win")


func _refresh_list(st: String, mine: bool) -> void:
	list_box.visible = mine and st in ["skill", "item"]
	if not list_box.visible: return
	var skills := st == "skill"
	list_title.text = "技能" if skills else "道具"
	skill_grid.visible = skills
	item_grid.visible = not skills
	var data: Array = b._skills_for(b.actor) if skills else b._battle_items()
	empty.visible = data.is_empty()
	var rows := skill_rows if skills else item_rows
	(skill_grid if skills else item_grid).columns = 1 if data.size() <= 4 else 2
	for i in rows.size():
		if i >= data.size():
			rows[i].hide()
		elif skills:
			var sk: SkillDef = data[i]
			_fill_row(rows[i], i == b.s_sel, null, "%s  Lv%d" % [sk.display_name, b.actor.sk.get(sk.id, 1)], "%d MP" % sk.mp, b.actor.mp >= sk.mp)
		else:
			var it: ItemDef = data[i].meta
			var path := String(it.get("icon") if it.get("icon") else "")
			_fill_row(rows[i], i == b.i_sel, load(path) if ResourceLoader.exists(path) else null, it.display_name, "× %d" % data[i].n, DamageCalc.item_usable_in_battle(it))
	list_box.reset_size()
	list_box.position = Vector2(24, size.y - 24 - list_box.size.y)


# --- 飄字與字幕 ----------------------------------------------------------

func caption(text: String) -> void:
	cap_text.text = text
	cap_box.reset_size()
	cap_box.position = Vector2((size.x - cap_box.size.x) / 2, 82)
	if cap_tween: cap_tween.kill()
	cap_tween = create_tween()
	cap_tween.tween_property(cap_box, "modulate:a", 1.0, .1)
	cap_tween.tween_interval(.95)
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
	var shade := TextureRect.new()          # 勝利時只壓暗左側，右側留給主角
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color(.02, .025, .05, .9), Color(.02, .025, .05, .0 if won else .85)])
	shade.texture = g
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.size = size
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	result.add_child(shade)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	v.position = Vector2(70, 120)
	v.custom_minimum_size = Vector2(560, 0)
	result.add_child(v)
	v.add_child(PixelUI.label("勝利" if won else "敗北", 68, PixelUI.GOLD if won else PixelUI.HP, 9))
	var line := ColorRect.new()
	line.color = PixelUI.GOLD if won else PixelUI.HP
	line.custom_minimum_size = Vector2(560, 2)
	v.add_child(line)
	var text := PixelUI.label(b.win_msg, 21)
	text.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	text.custom_minimum_size.x = 560
	v.add_child(text)
	var bag := HBoxContainer.new()
	for d in b.win_drops:
		var path := String(d.get("icon") if d.get("icon") else "")
		if ResourceLoader.exists(path): bag.add_child(_picture(load(path), 56))
	v.add_child(bag)
	var ok := PixelUI.button("繼續" if won else "回到鎮上", PixelUI.WHITE, 24)
	ok.custom_minimum_size = Vector2(240, 60)
	ok.size_flags_horizontal = SIZE_SHRINK_BEGIN
	ok.pressed.connect(b._on_result_confirm)
	v.add_child(ok)
	result.modulate.a = 0.0
	create_tween().tween_property(result, "modulate:a", 1.0, .35)
