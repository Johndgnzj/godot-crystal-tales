class_name PixelUI
extends RefCounted

## 像素風選單的共用建構工具（角色選單重設 3a 版）。
##
## 設計稿把遊戲原生視覺 DNA（深藍紫漸層底、深色半透明面板、8 向描邊字、金/青/選取黃色票）套到
## 整套選單。這裡把那套視覺收斂成一組 static factory，供 menu_root 與各 page 程序化建節點時共用，
## 避免每頁各自寫死顏色/StyleBox（比照 menu_panel.gd 程序化建列的既有作法）。
##
## 色票對齊設計稿（見計畫 Context）；面板一律用 StyleBoxFlat（panel.png 是 78-byte 佔位檔，不可依賴）。
## 字型沿用 ui_theme.tres 的 CJK SystemFont，靠 outline_size 營造像素描邊感（設計稿的 DotGothic16／
## Press Start 2P 未內建、環境無法下載，為已知偏差）。

# --- 色票（設計稿 tokens）---
const GOLD := Color("ffe178")        # 標題/金幣/強調
const CYAN := Color("aadceb")        # 次要標籤/衍生值
const SEL := Color("ffeb78")         # 選取黃
const OUTLINE := Color("0a0a14")     # 描邊/硬邊框
const WHITE := Color("ffffff")
const DIM := Color("788296")         # 停用/佔位灰
const SUBTLE := Color("aab4dc")      # 欄位標籤淺藍
const GOOD := Color("78e68c")        # 屬性上升
const BAD := Color("ff9696")         # 屬性下降/危險
const HP := Color("d0584a")
const CRIT := Color("ff3b2f")        # 會心傷害飄字（深底＋描邊下仍鮮明的紅）
const MP := Color("5aa0c8")
const PANEL_BG := Color(0.063, 0.070, 0.125, 0.86)   # ~rgba(16,18,32,.82)
const PANEL_BG2 := Color(0.117, 0.133, 0.211, 0.85)  # ~rgba(30,34,54,.85)
const CELL_BG := Color(0.039, 0.039, 0.078, 0.42)    # 內格底 rgba(10,10,20,.4)
const BAR_BG := Color(0.165, 0.180, 0.251)           # #2a2e40
const TOPBAR_BG := Color(0.047, 0.055, 0.102, 0.86)  # rgba(12,14,26,.82)
const BORDER := Color(0.275, 0.314, 0.478)           # #46507a 面板亮邊
const EDGE := Color(0.62, 0.50, 0.30)                # 暖金細邊（面板外框）
const INNER := Color(0.478, 0.549, 0.784, 0.22)      # 內側 2px 高光

const F_TITLE := 26
const F_NAME := 24
const F_ROW := 17
const F_SMALL := 14
const F_TINY := 12


## 描邊 Label（8 向描邊感 → Godot outline）。size/color 可調；預設白字。
static func label(text: String, size: int = F_ROW, color: Color = WHITE, outline_px: int = 4) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_constant_override("outline_size", outline_px)
	lbl.add_theme_color_override("font_outline_color", OUTLINE)
	return lbl


## 面板底（深色半透明 + 硬邊框 + 內側高光）。border_px<=0 則無邊。
static func panel_style(fill: Color = PANEL_BG, border_px: int = 3, border_col: Color = OUTLINE, inner: bool = true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	if border_px > 0:
		sb.set_border_width_all(border_px)
		sb.border_color = border_col
		if border_px >= 3 and border_col == OUTLINE:   # 大面板：細金邊＋柔影
			sb.set_border_width_all(2)
			sb.border_color = EDGE
			sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
			sb.shadow_size = 6
	if inner:
		# 內側高光靠額外 expand 難做，改用第二層邊近似：這裡只給外硬邊，內光交由呼叫端疊 ColorRect（多數情況省略）。
		pass
	sb.set_corner_radius_all(7 if border_px > 0 else 0)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


## 一個套好底的 PanelContainer。
static func panel(fill: Color = PANEL_BG, border_px: int = 3, border_col: Color = OUTLINE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(fill, border_px, border_col))
	return p


## 選取高亮底（選取黃邊 + 微亮底）。
static func selected_style(strong: bool = true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.235, 0.251, 0.353, 0.55) if strong else Color(0.078, 0.086, 0.149, 0.55)
	sb.set_border_width_all(2)
	sb.border_color = SEL if strong else BORDER
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


## HP/MP 條（ProgressBar 套色）。w 給最小寬。
static func progress(color: Color, w: float = 170.0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(w, 16)
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = BAR_BG
	bg.set_border_width_all(2)
	bg.border_color = OUTLINE
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb


## 像素按鈕（btn 底 + 描邊字色）。用於 使用/升級/裝備/卸下/存讀 等。
static func button(text: String, color: Color = GOLD, size: int = F_ROW) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", WHITE)
	b.add_theme_color_override("font_pressed_color", WHITE)
	b.add_theme_color_override("font_disabled_color", DIM)
	b.add_theme_constant_override("outline_size", 4)
	b.add_theme_color_override("font_outline_color", OUTLINE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.19, 0.25, 0.39, 0.96)   # 可見的藍灰（繼續按鈕太黑→換色；共用鈕一起改）
	normal.set_border_width_all(2)
	normal.border_color = OUTLINE
	normal.set_corner_radius_all(7)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 7
	normal.content_margin_bottom = 7
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.27, 0.34, 0.50, 0.98)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.098, 0.110, 0.157, 0.9)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("disabled", disabled)
	return b


## 小標籤 chip（部位/元素/種類 tag）。
static func chip(text: String, color: Color = SUBTLE, size: int = F_TINY) -> PanelContainer:
	var p := panel(Color(0.039, 0.039, 0.078, 0.35), 2, BORDER)
	var st := p.get_theme_stylebox("panel") as StyleBoxFlat
	st.content_margin_left = 7
	st.content_margin_right = 7
	st.content_margin_top = 1
	st.content_margin_bottom = 1
	var l := label(text, size, color, 3)
	p.add_child(l)
	return p


const ICON_DIR := "res://assets/icons/"
## 沒有專屬圖示的裝備（第二章）先用同部位的圖代替。
const ICON_FALLBACK := {"weapon": "iron_sword", "armor": "leather_vest", "boots": "leather_boots", "wrist": "hunter_bracer", "acc": "copper_ring"}


static func icon_texture(def: Resource) -> Texture2D:
	var path := String(def.icon)
	if path == "" or not ResourceLoader.exists(path):
		path = ICON_DIR + (ICON_FALLBACK[def.slot] if def is EquipmentDef else "slime_gel") + ".png"
	return load(path)


## 道具／裝備圖示格：底色與外框依稀有度。def 為 null＝空格（可給 slot 顯示淡淡的部位剪影）。
static func item_icon(def: Resource, size: int = 48, slot: String = "") -> PanelContainer:
	var col: Color = ItemInfo.rarity_color(def) if def != null else BORDER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.063, 0.118).lerp(col, 0.16 if def != null else 0.0)
	sb.set_border_width_all(2)
	sb.border_color = col.darkened(0.15)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(maxf(2.0, size * 0.06))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = null
	if def != null:
		tex = icon_texture(def)
	elif ICON_FALLBACK.has(slot):
		tex = load(ICON_DIR + ICON_FALLBACK[slot] + ".png")
	var r := picture(tex, 0)
	if def == null:
		r.modulate = Color(0.35, 0.4, 0.6, 0.35)
	p.add_child(r)
	return p


static func picture(tex: Texture2D, size: int) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.custom_minimum_size = Vector2(size, size)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## 可點的清單列：內容放進回傳的 HBox。整列都是觸控目標，手指拖曳會交給外層捲動。
static func row(pressed: Callable, selected: bool, height: int = 56) -> Array:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = Vector2(0, height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := selected_style(true) if selected else panel_style(Color(0.078, 0.086, 0.149, 0.7), 2, OUTLINE)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", st)
	b.add_theme_stylebox_override("pressed", panel_style(Color(0.137, 0.149, 0.235, 0.8), 2, SEL))
	b.pressed.connect(pressed)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -12
	h.add_theme_constant_override("separation", 10)
	b.add_child(h)
	return [b, h]


## 垂直捲動清單。內容每次重建，捲動位置記在 memo[key] 並於排版後還原。
static func scroll_list(memo: Dictionary, key: String, sep: int = 6) -> Array:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 12)
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(pad)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_theme_constant_override("separation", sep)
	pad.add_child(v)
	var bar := sc.get_v_scroll_bar()
	bar.changed.connect(func() -> void:
		sc.scroll_vertical = int(memo.get(key, 0))
		bar.value_changed.connect(func(y: float) -> void: memo[key] = y), CONNECT_ONE_SHOT)
	return [sc, v]


## 頁籤／分類鈕，選中時亮框。
static func tab_button(text: String, selected: bool, pressed: Callable, size: int = 17) -> Button:
	var b := button(text, GOLD if selected else SUBTLE, size)
	b.custom_minimum_size = Vector2(84, 46)
	if selected:
		var sb := selected_style(true)
		for k in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(k, sb)
	b.pressed.connect(pressed)
	return b


## 換裝前後的差異列（綠升紅降），差異來自 MenuLogic.equip_diff。
static func diff_line(difs: Array) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("h_separation", 12)
	if difs.is_empty():
		h.add_child(label("沒有變化", 15, DIM, 3))
	for d: Dictionary in difs:
		var delta := float(d.to) - float(d.from)
		h.add_child(label("%s %s%s" % [d.name, "+" if d.up else "−", MenuLogic.num(snappedf(absf(delta), 0.01))], 15, GOOD if d.up else BAD, 3))
	return h


## 會自動換行的說明文字。
static func para(text: String, size: int = F_ROW, color: Color = SUBTLE) -> Label:
	var l := label(text, size, color, 3)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## 佔位字（無資料欄位統一顯示「—」灰字）。
static func placeholder(size: int = F_ROW) -> Label:
	return label("—", size, DIM)
