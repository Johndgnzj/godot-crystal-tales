class_name LivingPortrait
extends Control
## 分層立繪：五官、臉、前後髮、身體、手臂、衣服、配件各是一張完整的圖，
## 只靠各層自己的位移、旋轉與換圖動起來，不做拉伸變形。
## 用法：LivingPortrait.make(id)，之後照一般 Control 設位置與大小；有新台詞時呼叫 talk()，換表情呼叫 set_face()。

const DIR := "res://assets/ui/portrait_live"
const BREATH_SEC := 3.8

var _id := ""
var _rig: Dictionary
var _face := {}                    # 目前的表情（空＝平常的臉）
var _tex := {}                     # 用過的圖，換回來時不重讀
var _root := Node2D.new()
var _node := {}
var _t := 0.0
var _head_lag := 0.0               # 慢半拍的擺頭角度，給髮絲和耳環用
var _look := Vector2.ZERO
var _look_to := Vector2.ZERO
var _next_look := 1.5
var _next_blink := 1.6
var _blink := -1.0                 # 眨眼已進行秒數，-1＝沒在眨
var _talk := 0.0                   # 還要說幾秒


## 沒有拆圖層的角色回傳 null。
static func make(id: String) -> LivingPortrait:
	if not LivingPortraitData.RIGS.has(id): return null
	var p := LivingPortrait.new()
	p._build(id)
	return p


func talk(text: String) -> void:
	_talk = clampf(text.length() * 0.09, 0.5, 2.6)


## 換表情：只換臉上有重畫的圖層（faces/<表情>/），其餘沿用平常的臉；沒有這種表情就用平常的臉。
func set_face(face: String) -> void:
	_face = _rig.get("faces", {}).get(face, {})
	var moved: Dictionary = _face.get("layers", {})
	for l in _rig.layers:
		if l[2] != "head": continue
		_node[l[0]].texture = _load(("faces/%s/" % face if moved.has(l[0]) else "") + l[0])
		_node[l[0]].offset = moved.get(l[0], l[1]) - l[3]


func _load(path: String) -> Texture2D:
	if not _tex.has(path): _tex[path] = load("%s/%s/%s.png" % [DIR, _id, path])
	return _tex[path]


func _build(id: String) -> void:
	_id = id
	mouse_filter = MOUSE_FILTER_IGNORE
	_rig = LivingPortraitData.RIGS[id]
	add_child(_root)
	for l in _rig.layers:
		var s := Sprite2D.new()
		s.texture = _load(l[0])
		s.centered = false
		s.offset = l[1] - l[3]      # 節點原點放在支點，旋轉就繞著支點
		s.position = l[3]
		_node[l[0]] = s
		if l[0].begins_with("iris_"):
			var white: Sprite2D = _node[l[0].replace("iris", "white")]
			white.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW   # 眼珠只在眼白範圍內看得到
			white.add_child(s)
			s.position = l[3] - _pivot("white_" + l[0].right(1))
		else:
			_root.add_child(s)
	resized.connect(func() -> void: _root.scale = size / (_rig.size as Vector2))


func _pivot(layer: String) -> Vector2:
	return _rig.layers.filter(func(l: Array) -> bool: return l[0] == layer)[0][3]


func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_t += delta
	_talk = maxf(_talk - delta, 0.0)
	var breath := _breath(_t)
	var chest := Vector2(0, -_rig.breath * breath)
	# 頭：比胸口慢一點上移，左右擺並微微轉向
	var tilt := deg_to_rad(1.1 * sin(_t * 0.83) + 0.5 * sin(_t * 1.37 + 1.0))
	_head_lag = lerpf(_head_lag, tilt, 1.0 - exp(-delta * 2.5))
	var turn := Vector2(1.7 * sin(_t * 0.61 + 0.6), 0.9 * sin(_t * 0.93))
	var head := Transform2D(tilt, _rig.neck + Vector2(0, -_rig.breath * 1.15 * _breath(_t - 0.25))) \
			* Transform2D(0.0, -_rig.neck)
	# 手臂：肩膀被胸口帶上去，手肘跟著微張
	var group := {
		"hip": Transform2D(),
		"chest": Transform2D(0.0, chest),
		"head": head,
		"hood": Transform2D(tilt * 0.3, _rig.neck + chest) * Transform2D(0.0, -_rig.neck),   # 兜帽、頭紗：跟著頭轉一點
		"arm_l": Transform2D(0.0, chest * 0.55),
		"arm_r": Transform2D(0.0, chest * 0.55),
		"hem": Transform2D(0.0, chest * 0.5),
	}
	for l in _rig.layers:
		if l[0].begins_with("iris_"): continue
		var a: float = deg_to_rad(l[4]) * sin(_t * TAU / l[5] + l[6]) - (tilt - _head_lag) * l[8]
		if l[2] == "arm_l": a += deg_to_rad(0.5) * breath
		elif l[2] == "arm_r": a -= deg_to_rad(0.5) * breath
		var own: Transform2D = Transform2D(a, l[3] + turn * l[7])
		_node[l[0]].transform = group[l[2]] * own
	_eyes(delta)
	_mouth()


func _breath(t: float) -> float:
	var c := fposmod(t / BREATH_SEC, 1.0)
	return smoothstep(0.0, 0.42, c) * (1.0 - smoothstep(0.48, 0.95, c))   # 吸得快、吐得慢


## 眨眼：上眼皮連睫毛一起落下 → 換成閉眼圖 → 再抬起。眼珠平常偶爾看向旁邊。
func _eyes(delta: float) -> void:
	_next_look -= delta
	if _next_look <= 0.0:
		_look_to = Vector2(randf_range(-2.2, 2.2), randf_range(-0.6, 0.6)) * _rig.glance if _look_to == Vector2.ZERO else Vector2.ZERO
		_next_look = randf_range(1.0, 2.8)
	_look = _look.lerp(_look_to, 1.0 - exp(-delta * 18.0))
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink = 0.0
		_next_blink = 0.34 if randf() < 0.18 else randf_range(2.2, 5.0)   # 偶爾連眨兩下
	if _blink >= 0.0: _blink += delta
	if _blink > 0.26: _blink = -1.0
	var shut := _blink >= 0.07 and _blink < 0.17
	var drop := 0.0
	if _blink >= 0.0: drop = clampf(_blink / 0.07, 0.0, 1.0) if _blink < 0.1 else clampf((0.26 - _blink) / 0.09, 0.0, 1.0)
	for s in ["l", "r"]:
		_node["iris_" + s].position = _pivot("iris_" + s) - _pivot("white_" + s) + _look
		for n in ["white_", "lid_", "lash_"]: _node[n + s].visible = not shut
		_node["shut_" + s].visible = shut
		for n in ["lid_", "lash_"]: _node[n + s].position += Vector2(0, _face.get("lid", _rig.lid) * drop)
		if _node.has("brow_" + s): _node["brow_" + s].position += Vector2(0, 1.5 * drop - (2.5 if _talk > 0.0 else 0.0) * (0.5 + 0.5 * sin(_t * 5.0)))


## 說話時嘴巴在張開與閉合兩張圖之間切換；說完回到這個表情原本的嘴型。
func _mouth() -> void:
	var closed: bool = _face.get("mouth", _rig.mouth) == "shut"
	if _talk > 0.0: closed = sin(_t * 17.0) + 0.6 * sin(_t * 10.3) < -0.1
	_node.mouth_open.visible = not closed
	_node.mouth_shut.visible = closed
