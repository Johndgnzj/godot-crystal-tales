class_name Stroll
extends RefCounted
## 鎮民、屋主在固定範圍內走走停停。座標單位由呼叫端決定（鎮上是像素、屋內是公尺）。

var at: Vector2
var speed: float
var pick: Callable      ## () -> Vector2：範圍內隨機一點
var clear: Callable     ## (from, to) -> bool：這段路走得過去
var _goal: Vector2
var _wait := randf_range(0.5, 3.0)


func _init(home: Vector2, pace: float, pick_fn: Callable, clear_fn: Callable) -> void:
	at = home
	_goal = home
	speed = pace
	pick = pick_fn
	clear = clear_fn


## 被過場帶到別處：從那裡重新開始。
func halt(where: Vector2) -> void:
	at = where
	_goal = where


## hold：對話、選單或玩家靠近時站著不動。
func tick(delta: float, hold: bool) -> void:
	if hold: return
	if at != _goal:
		at = at.move_toward(_goal, speed * delta)
		if at == _goal: _wait = randf_range(1.5, 5.0)
		return
	_wait -= delta
	if _wait > 0.0: return
	_wait = 0.5      # 這個方向走不通，稍後再挑
	var to: Vector2 = pick.call()
	if clear.call(at, to): _goal = to
