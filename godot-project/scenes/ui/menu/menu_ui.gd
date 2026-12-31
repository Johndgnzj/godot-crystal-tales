class_name MenuUI
extends RefCounted
## 選單的共用畫法：不用外框，靠暗幕、金線、宋體標題與圖示，和戰鬥介面同一套外觀。版面見 docs/design/選單畫面規格.md。
## 座標一律是 1280×720 的絕對位置。商店與地圖提示仍用 PixelUI。

const Serif := preload("res://assets/fonts/NotoSerifTC-Bold.otf")
const Wash := preload("res://scenes/battle/hud_wash.gdshader")
const GOLD := Color("f0cf83")
const INK := Color("f4f1e8")
const SUB := Color("c3c8dc")
const DIM := Color("9aa2c0")
const GOOD := Color("93e3ad")
const BAD := Color("ff9d92")
const NIGHT := Color("0a0f22")
const CELL := Color(.055, .075, .16, .82)
const HP := Color("6fd08a")
const MP := Color("79b6ff")
const TAG_COLOR := {"單體": Color("ffab8c"), "群體": Color("ffc27a"), "控場": Color("c9b0ff"), "回復": Color("93e3ad"),
	"增益": Color("ffe08a"), "減益": Color("ffa3cf"), "防護": Color("95ccff"), "被動": Color("e8ecff")}
## 分類圖示的筆畫，24×24 格
const TAG_ICON := {
	"單體": [[5, 19, 8, 18, 19, 5, 6, 16, 5, 19], [5, 14, 10, 19]],
	"群體": [[12, 3, 12, 8], [12, 16, 12, 21], [3, 12, 8, 12], [16, 12, 21, 12], [5.6, 5.6, 9.1, 9.1], [14.9, 14.9, 18.4, 18.4], [18.4, 5.6, 14.9, 9.1], [9.1, 14.9, 5.6, 18.4]],
	"控場": [[6, 4, 18, 4], [6, 20, 18, 20], [8, 4, 8, 7, 16, 17, 16, 20], [16, 4, 16, 7, 8, 17, 8, 20]],
	"回復": [[12, 5, 12, 19], [5, 12, 19, 12]],
	"增益": [[6, 12, 12, 6, 18, 12], [6, 19, 12, 13, 18, 19]],
	"減益": [[6, 5, 12, 11, 18, 5], [6, 12, 12, 18, 18, 12]],
	"防護": [[12, 3, 19, 6, 19, 12, 17, 17, 12, 21, 7, 17, 5, 12, 5, 6, 12, 3]],
	"被動": [[12, 3, 14.6, 9.4, 21, 12, 14.6, 14.6, 12, 21, 9.4, 14.6, 3, 12, 9.4, 9.4, 12, 3]],
}
## 全身立繪在圖上的範圍；沒列到的用整張圖
const BODY := {"ludo": Rect2(145, 111, 817, 1298), "marin": Rect2(360, 164, 379, 1245), "lily": Rect2(247, 174, 527, 1235),
	"jess": Rect2(260, 138, 495, 1270), "alan": Rect2(156, 25, 763, 1384)}


static func text(s: String, px: int = 17, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = s
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	return l


static func title(s: String, px: int = 20, color: Color = GOLD) -> Label:
	var l := text(s, px, color)
	l.add_theme_font_override("font", Serif)
	return l


static func para(s: String, px: int = 17, color: Color = INK) -> Label:
	var l := text(s, px, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_constant_override("line_spacing", 5)
	return l


static func put(parent: Control, c: Control, x: float, y: float, w: float = 0, h: float = 0) -> Control:
	parent.add_child(c)
	c.position = Vector2(x, y)
	c.size = Vector2(w, h)
	return c


static func center(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func col(sep: int = 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", sep)
	return v


static func line(sep: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", sep)
	return h


## 由左往右淡掉的金線。
static func rule() -> TextureRect:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(GOLD, .6), Color(GOLD, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.height = 1
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func heading(v: VBoxContainer, s: String) -> void:
	v.add_child(title(s))
	v.add_child(rule())


## 暗幕；edge＝左、上、右、下淡出的比例。
static func wash(edge: Vector4, alpha: float = .92) -> ColorRect:
	var c := ColorRect.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.material = ShaderMaterial.new()
	c.material.shader = Wash
	c.material.set_shader_parameter("tint", Color(NIGHT, alpha))
	c.material.set_shader_parameter("edge", edge)
	return c


static func box(fill: Color, edge: Color, width: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.corner_detail = 16
	return s


## 名稱、量條、數字排成一行。
static func bar(name_: String, value: String, ratio: float, color: Color) -> HBoxContainer:
	var h := line(10)
	var n := text(name_, 15, SUB)
	n.custom_minimum_size.x = 34
	h.add_child(n)
	var p := ProgressBar.new()
	p.show_percentage = false
	p.max_value = 1.0
	p.step = 0.0
	p.value = ratio
	p.custom_minimum_size = Vector2(40, 6)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("background", box(Color(1, 1, 1, .14), Color.WHITE, 0, 3))
	p.add_theme_stylebox_override("fill", box(color, Color.WHITE, 0, 3))
	h.add_child(p)
	h.add_child(text(value, 15))
	return h


static func bars(v: VBoxContainer, m: Dictionary) -> void:
	v.add_child(bar("HP", "%d／%d" % [m.hp, m.maxhp], float(m.hp) / maxf(1, m.maxhp), HP))
	v.add_child(bar("MP", "%d／%d" % [m.mp, m.maxmp], float(m.mp) / maxf(1, m.maxmp), MP))
	var need := ExpNeed.exp_need(int(m.lv))   # 0＝滿級（specs/BATTLE_FORMULAS.md F-2）
	v.add_child(bar("經驗", "還需 %d" % maxi(0, need - int(m.exp)) if need > 0 else "滿級", float(m.exp) / need if need > 0 else 1.0, GOLD))


## 沒有底色的觸控區。拖曳會交給外層捲動。
static func hit(pressed: Callable, w: float = 0, h: float = 44) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = Vector2(w, h)
	for k in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	b.pressed.connect(pressed)
	return b


## 清單列：[按鈕, 放內容的 HBox]。選到時左側亮起金色。
static func row(pressed: Callable, on: bool, h: float = 60) -> Array:
	var b := hit(pressed, 0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if on:
		var w := wash(Vector4(0, 0, 1, 0), .5)
		w.material.set_shader_parameter("tint", Color(.80, .58, .24, .42))
		w.set_anchors_preset(Control.PRESET_FULL_RECT)
		b.add_child(w)
	var l := line(14)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 10
	l.offset_right = -10
	b.add_child(l)
	return [b, l]


## 膠囊按鈕。strong＝實心金色；on＝鍵盤游標停在上面。
static func pill(s: String, pressed: Callable, strong: bool = false, on: bool = false, h: float = 50) -> Button:
	var b := hit(pressed, 0, h)
	b.text = s
	b.add_theme_font_override("font", Serif)
	b.add_theme_font_size_override("font_size", 18)
	var ink := Color("1a1c2e") if strong else GOLD
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, ink)
	b.add_theme_color_override("font_disabled_color", SUB)
	var st := box(GOLD if strong else Color(GOLD, .18 if on else .0), Color.WHITE if on else GOLD, 2 if on else 1, int(h / 2))
	for k in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(k, st)
	b.add_theme_stylebox_override("disabled", box(Color.TRANSPARENT, Color(GOLD, .5), 1, int(h / 2)))
	return b


static func picture(tex: Texture2D, w: float, h: float = 0) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.custom_minimum_size = Vector2(w, h if h > 0 else w)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## 圖示格；round＝圓形（裝備欄），否則圓角方形（背包）。def 為 null 是空格。
static func icon(def: Resource, px: float, on: bool, round_: bool = false) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = Vector2.ONE * px
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge := GOLD if on else ItemInfo.rarity_color(def).darkened(.1) if def != null else Color("5d668a")
	p.add_theme_stylebox_override("panel", box(CELL, edge, 2, int(px / 2) if round_ else 14))
	if def != null:
		var t := picture(PixelUI.icon_texture(def), px * .66)
		put(p, t, px * .17, px * .17, px * .66, px * .66)
	return p


static func body_texture(id: String) -> Texture2D:
	var path := "res://assets/ui/menuart_%s.png" % id
	if not ResourceLoader.exists(path): return null
	var t := AtlasTexture.new()
	t.atlas = load(path)
	t.region = BODY.get(id, Rect2(Vector2.ZERO, t.atlas.get_size()))
	return t


static func face(id: String, px: float, on: bool = false) -> Control:
	var c := Panel.new()
	c.custom_minimum_size = Vector2.ONE * px
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	c.add_theme_stylebox_override("panel", box(Color("2a3358"), Color.WHITE, 0, int(px / 2)))
	var path := "res://assets/ui/face_%s.png" % id
	var t := picture(load(path if ResourceLoader.exists(path) else "res://assets/ui/face_default.png"), px)
	put(c, t, 0, 0, px, px)
	var wrap := Control.new()   # 圓框畫在裁切之外
	wrap.custom_minimum_size = c.custom_minimum_size
	wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	put(wrap, c, 0, 0, px, px)
	var ring := Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.add_theme_stylebox_override("panel", box(Color.TRANSPARENT, GOLD if on else Color("7d86a8"), 2, int(px / 2)))
	put(wrap, ring, 0, 0, px, px)
	return wrap


## 左側的隊員頭像欄（角色頁與技能頁）。
static func rail(parent: Control, party: Array, now: int, focus: bool, pick: Callable) -> void:
	for i in party.size():
		var b := put(parent, hit(pick.bind(i), 80, 90), 24, 88 + i * 100, 80, 90)
		if focus and i == now:
			var w := wash(Vector4(.3, .3, .3, .3), .5)
			w.material.set_shader_parameter("tint", Color(.80, .58, .24, .6))
			put(b, w, -8, -6, 96, 100)
		put(b, face(party[i].id, 64, i == now), 8, 0, 64, 64)
		put(b, center(text(party[i].name, 15, GOLD if i == now else INK)), 0, 66, 80, 22)


static func draw_tag(c: CanvasItem, tag: String, at: Vector2, px: float, color: Color) -> void:
	for s: Array in TAG_ICON.get(tag, []):
		var pts := PackedVector2Array()
		for i in range(0, s.size(), 2): pts.append(at + Vector2(s[i] - 12, s[i + 1] - 12) * px / 24.0)
		c.draw_polyline(pts, color, maxf(1.5, px / 13.0), true)


## 分類圖示加文字。
static func tag(name_: String, px: int = 14, color: Color = Color.TRANSPARENT) -> HBoxContainer:
	var h := line(5)
	var i := Control.new()
	i.custom_minimum_size = Vector2.ONE * (px + 4)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	i.draw.connect(func() -> void: draw_tag(i, name_, i.size / 2, px + 4, TAG_COLOR[name_]))
	h.add_child(i)
	h.add_child(text(name_, px, TAG_COLOR[name_] if color == Color.TRANSPARENT else color))
	return h


## 換裝前後的差異（綠升紅降），差異來自 MenuLogic.equip_diff。
static func diff(difs: Array, px: int = 14) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("h_separation", 10)
	h.add_theme_constant_override("v_separation", 0)
	if difs.is_empty(): h.add_child(text("能力不變", px, DIM))
	for d: Dictionary in difs:
		h.add_child(text("%s %s%s" % [d.name, "+" if d.up else "−", MenuLogic.num(snappedf(absf(float(d.to) - float(d.from)), .01))], px, GOOD if d.up else BAD))
	return h
