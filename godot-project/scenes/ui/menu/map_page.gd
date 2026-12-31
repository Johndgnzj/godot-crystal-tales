extends MenuPage
## 地圖分頁：第一章去得到的地方與相連關係，標出現在位置。只能看，沒有游標。

## 地名: [x, y, 種類]
const PLACES := {"芳蕾鎮": [500, 470, "城鎮"], "北方礦山": [500, 220, "地下城"], "東之森": [760, 470, "野外"], "東之森深處": [1020, 470, "地下城"]}
const ROADS := [[500, 450, 500, 316], [520, 470, 742, 470], [778, 470, 1002, 470]]


func page_input() -> String:
	return "←→ 切分頁　Esc 關閉"


func page_enter() -> void:
	_dirty = true


func _build(root: Control) -> void:
	var here := MenuLogic.region_name(scene_id)
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	MenuUI.put(root, c, 0, 0, 1280, 720)
	c.draw.connect(func() -> void:
		for r in ROADS: c.draw_line(Vector2(r[0], r[1]), Vector2(r[2], r[3]), Color(MenuUI.GOLD, .5), 2, true)
		for k in PLACES:
			var at := Vector2(PLACES[k][0], PLACES[k][1])
			var r := 17.0 if k == here else 12.0
			var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0), at + Vector2(0, -r)])
			c.draw_colored_polygon(pts.slice(0, 4), MenuUI.GOLD if k == here else MenuUI.NIGHT)
			c.draw_polyline(pts, MenuUI.GOLD, 2, true))
	for k in PLACES:
		var p: Array = PLACES[k]
		MenuUI.put(root, MenuUI.center(MenuUI.title(k, 22, MenuUI.INK)), p[0] - 110, p[1] + 24, 220, 32)
		MenuUI.put(root, MenuUI.center(MenuUI.text("現在位置" if k == here else p[2], 16, MenuUI.GOLD if k == here else MenuUI.SUB)), p[0] - 110, p[1] + 56, 220, 24)
