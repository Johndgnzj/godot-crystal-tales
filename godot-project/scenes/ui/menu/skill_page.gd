extends MenuPage
## 技能分頁：每位隊員三條路線、六層技能樹，右邊是選定招式的說明與升級按鈕。規則見 specs/BATTLE_FORMULAS.md F-12。
## 鍵盤兩層：先 ↑↓ 選隊員，Enter 進技能樹後用方向鍵選招、Enter 學習，Esc 退回。

const NUM := ["一", "二", "三", "四", "五", "六"]
const COL_X := 252.0
const COL_W := 112.0
const ROW_Y := 132.0
const ROW_H := 178.0

var _in_tree := false
var _route := 0
var _tier := 0


func page_enter() -> void:
	member = clampi(member, 0, maxi(0, GameState.party.size() - 1))
	_in_tree = false
	_route = 0
	_tier = 0
	_dirty = true


func at_top_zone() -> bool:
	return not _in_tree


func page_back() -> bool:
	if not _in_tree: return false
	_in_tree = false
	_dirty = true
	return true


func page_input() -> String:
	if not _in_tree:
		var was := member
		member = step(member, GameState.party.size())
		if was != member: _route = 0; _tier = 0
		if hit("ui_accept") and SkillTree.has_tree(_m()):
			_in_tree = true
			_dirty = true
			AudioManager.sfx("select.mp3")
		return "↑↓ 選隊員　Enter 進技能樹　←→ 切分頁　Esc 關閉"
	_route = step(_route, 3)
	_tier = step(_tier, 6, "move_left", "move_right")
	if hit("ui_accept"): _learn()
	return "方向鍵 選招式　Enter 學習或升級　Esc 返回"


func _m() -> Dictionary:
	return GameState.party[member]


func _at(route: int, tier: int) -> SkillDef:
	var id: String = _m().id
	for s in SkillTree.skills(_m()):
		if int(s.tree[id][0]) == route and int(s.tree[id][1]) == tier: return s
	return null


func _on_member(i: int) -> void:
	member = i
	_route = 0
	_tier = 0
	_dirty = true


func _on_skill(route: int, tier: int) -> void:
	_route = route
	_tier = tier
	_dirty = true
	AudioManager.sfx("cursor.mp3")


func _learn() -> void:
	var ok := SkillTree.learn(_m(), _at(_route, _tier))
	AudioManager.sfx("learn.mp3" if ok else "return.mp3")
	_dirty = true


func _build(root: Control) -> void:
	var m := _m()
	Derive.derive(m)
	MenuUI.rail(root, GameState.party, member, not _in_tree and not TouchControls.is_active(), _on_member)
	if not SkillTree.has_tree(m):
		_build_plain(root, m)
		return
	for t in 6:
		MenuUI.put(root, MenuUI.center(MenuUI.text("第%s層" % NUM[t], 15, MenuUI.GOLD)), COL_X + t * COL_W, 78, COL_W, 22)
		MenuUI.put(root, MenuUI.center(MenuUI.text("投滿 %d 點" % SkillTree.GATE[t] if t else "一開始就有", 14, MenuUI.SUB)), COL_X + t * COL_W, 99, COL_W, 22)
	for r in 3: _build_route(root, m, r)
	var g: HBoxContainer = MenuUI.put(root, MenuUI.line(20), 124, 678, 790, 24)
	for k in MenuUI.TAG_COLOR: g.add_child(MenuUI.tag(k, 14, MenuUI.SUB))
	_build_detail(root, m, _at(_route, _tier))


func _build_route(root: Control, m: Dictionary, r: int) -> void:
	var y := ROW_Y + r * ROW_H
	var info: Array = SkillTree.ROUTES[m.id][r]
	var pts := SkillTree.spent(m, r)
	MenuUI.put(root, MenuUI.rule(), 124, y - 4, 800, 1)
	var v: VBoxContainer = MenuUI.put(root, MenuUI.col(3), 124, y + 6, 126, 150)
	v.add_child(MenuUI.text(info[1], 14, MenuUI.GOLD))
	v.add_child(MenuUI.title(info[0], 21, MenuUI.INK))
	v.add_child(MenuUI.para(info[2], 14, MenuUI.SUB))
	v.add_child(MenuUI.text("已投 %d 點" % pts, 14))
	for t in range(1, 6):
		var l := ColorRect.new()
		l.color = MenuUI.GOLD if pts >= SkillTree.GATE[t] else Color("5d668a")
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		MenuUI.put(root, l, COL_X + t * COL_W - 23, y + 48, 46, 2)
	for t in 6: _node(root, m, _at(r, t), r, t, y)


func _node(root: Control, m: Dictionary, s: SkillDef, r: int, t: int, y: float) -> void:
	var lv := int(m.sk.get(s.id, 0))
	var open := s.is_ready() and SkillTree.missing(m, s) == 0
	var on := r == _route and t == _tier
	var color: Color = MenuUI.TAG_COLOR[s.tags[0]] if open else Color("8c95b6")
	var b: Button = MenuUI.put(root, MenuUI.hit(_on_skill.bind(r, t)), COL_X + t * COL_W, y + 4, COL_W, 160)
	b.draw.connect(func() -> void:
		var c := Vector2(COL_W / 2, 45)
		var edge := MenuUI.GOLD if lv > 0 else color
		var fill := Color("3b3a4f") if lv > 0 else Color("121935")
		if s.is_passive():
			if on: _diamond(b, c, 43, Color(1, 1, 1, .28))
			_diamond(b, c, 38, edge)
			_diamond(b, c, 35.5, fill)
		else:
			if on: b.draw_circle(c, 38, Color(1, 1, 1, .28), true, -1, true)
			b.draw_circle(c, 33, edge, true, -1, true)
			b.draw_circle(c, 31, fill, true, -1, true)
		MenuUI.draw_tag(b, s.tags[0], c, 30, color))
	MenuUI.put(b, MenuUI.center(MenuUI.text(s.display_name, 16, MenuUI.INK if open else MenuUI.SUB)), 0, 88, COL_W, 24)
	var sub := "Lv %d" % lv if lv > 0 else "可學習" if SkillTree.can_learn(m, s) else "・".join(s.tags.slice(0, 2))
	MenuUI.put(b, MenuUI.center(MenuUI.text(sub, 14, MenuUI.GOLD if lv > 0 else MenuUI.GOOD if SkillTree.can_learn(m, s) else MenuUI.DIM)), 0, 111, COL_W, 22)


static func _diamond(c: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), color)


func _build_detail(root: Control, m: Dictionary, s: SkillDef) -> void:
	MenuUI.put(root, MenuUI.wash(Vector4(.22, 0, 0, 0)), 930, 64, 350, 656)
	var v: VBoxContainer = MenuUI.put(root, MenuUI.col(12), 968, 84, 276, 606)
	var top := MenuUI.line()
	top.add_child(MenuUI.text("可用技能點", 16, MenuUI.SUB))
	top.add_child(PixelUI.spacer())
	top.add_child(MenuUI.title(str(int(m.spts)), 32))
	v.add_child(top)
	v.add_child(MenuUI.rule())
	var tags := MenuUI.line(14)
	for k in s.tags: tags.add_child(MenuUI.tag(k, 15))
	v.add_child(tags)
	v.add_child(MenuUI.title(s.display_name, 27, MenuUI.INK))
	v.add_child(MenuUI.text("被動技能，學會後一直有效" if s.is_passive() else "消耗 MP %d" % s.mp, 16, MenuUI.SUB))
	v.add_child(MenuUI.para(s.desc + "。", 17))
	var lv := int(m.sk.get(s.id, 0))
	var full := lv >= SkillTree.max_lv(s)
	var wait := SkillTree.missing(m, s)
	if s.is_ready():
		var pips := MenuUI.line(4)
		pips.add_child(MenuUI.text("等級", 15, MenuUI.SUB))
		var c := Control.new()
		c.custom_minimum_size = Vector2(22 * SkillTree.max_lv(s) + 8, 20)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.draw.connect(func() -> void:
			for i in SkillTree.max_lv(s):
				var at := Vector2(16 + i * 22, 12)
				_diamond(c, at, 8, MenuUI.GOLD)
				if i >= lv: _diamond(c, at, 6.4, MenuUI.NIGHT))
		pips.add_child(c)
		v.add_child(pips)
		v.add_child(MenuUI.para("Lv %d　%s" % [maxi(1, lv), MenuLogic.skill_effect(s, maxi(1, lv))], 15, MenuUI.SUB))
		if lv > 0 and not full: v.add_child(MenuUI.para("Lv %d　%s" % [lv + 1, MenuLogic.skill_effect(s, lv + 1)], 15, MenuUI.GOOD))
		if wait > 0: v.add_child(MenuUI.para("「%s」再投 %d 點開放" % [SkillTree.ROUTES[m.id][_route][0], wait], 15, MenuUI.GOLD))
	else:
		v.add_child(MenuUI.para("這一招會在之後的章節開放。", 15, MenuUI.GOLD))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(gap)
	var can := SkillTree.can_learn(m, s)
	var word := "尚未開放" if not s.is_ready() else "條件未到" if wait > 0 else "已滿級" if full else "技能點不足" if not can else "升級" if lv > 0 else "學習"
	var go := MenuUI.pill(word, _learn, can, _in_tree and can and not TouchControls.is_active(), 54)
	go.disabled = not can
	v.add_child(go)
	v.add_child(MenuUI.center(MenuUI.text("到旅店可以免費重新分配", 14, MenuUI.SUB)))


## 還沒有技能樹的隊員（例：同行的亞倫）只列出已會的招式。
func _build_plain(root: Control, m: Dictionary) -> void:
	var v: VBoxContainer = MenuUI.put(root, MenuUI.col(14), 150, 96, 640, 560)
	MenuUI.heading(v, "%s會的招式" % m.name)
	for s in MenuLogic.skill_list(m):
		v.add_child(MenuUI.title("%s　消耗 MP %d" % [s.display_name, s.mp], 22, MenuUI.INK))
		v.add_child(MenuUI.para(MenuLogic.skill_effect(s, int(m.sk[s.id])), 16, MenuUI.SUB))
