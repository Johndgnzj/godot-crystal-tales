extends Node3D
## 過場用的魔物：沒有 3D 角色圖時，用戰鬥圖立在地上。介面同 hero.gd（mat、stroll、lie）。

const PITCH := deg_to_rad(35.0)
const TALL := {"demon": 4.2, "skeleton": 1.5}    ## 身高（公尺）
const SHADE := {"demon": 6.0, "skeleton": .6}    ## 明暗：不受場景光；魔影的圖近乎全黑，要提亮才看得出輪廓

var mat := ShaderMaterial.new()      ## 只為了和 hero.gd 同介面，這裡用不到
var sprite := Sprite3D.new()
var frames: Array[Texture2D] = []
var clock := 0.0


func setup(who: String) -> void:
	while ResourceLoader.exists("res://assets/battle/foe_%s_%d.png" % [who, frames.size()]):
		frames.append(load("res://assets/battle/foe_%s_%d.png" % [who, frames.size()]))
	if frames.is_empty():
		push_warning("foe_card: 找不到 %s 的戰鬥圖" % who)
		return
	var size := frames[0].get_size()
	var tall: float = TALL.get(who, 1.6)
	sprite.texture = frames[0]
	sprite.pixel_size = tall / size.y
	sprite.scale.y = 1.0 / cos(PITCH)
	sprite.position.y = tall * sprite.scale.y / 2.0
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.modulate = Color(Color.WHITE * float(SHADE.get(who, .6)), 0.0)
	add_child(sprite)


func stroll(to: Vector3, _look: Variant, delta: float) -> void:
	position = to
	clock += delta
	if frames.is_empty(): return
	sprite.texture = frames[int(clock * 4.0) % frames.size()]
	sprite.modulate.a = move_toward(sprite.modulate.a, 1.0, delta)    # 由黑暗中慢慢浮現


func lie() -> void:
	sprite.rotation.z = PI / 2
	sprite.position.y = .35
