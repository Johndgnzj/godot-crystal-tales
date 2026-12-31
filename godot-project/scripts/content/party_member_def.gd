class_name PartyMemberDef
extends Resource
## 對應 CONTENT.json 的 party[] 元素（隊伍成員模板）。
## 規格來源：reference/gdevelop/CONTENT.json（唯讀快照，見 CORE-2）

@export var id: String = ""
@export var display_name: String = ""   ## 來源 JSON key: "name"
@export var char_class: String = ""     ## 來源 JSON key: "class"（GDScript 保留字，改名避開）
@export var main_attr: String = ""      ## str / agi / int，來源 JSON key: "mainAttr"
@export var sprite: String = ""
@export var base: Dictionary = {}       ## {str,agi,int,luck}（v4.0 起含 luck；缺 luck 視為 0）
@export var growth: Dictionary = {}     ## {str,agi,int,luck}，guest 角色可能是空 dict（缺項視為 0）
@export var growth_early: Array = []    ## 前幾次升級改用這裡的值，只寫跟 growth 不同的屬性（F-12）
@export var start_level: int = 1
@export var start_eq: Dictionary = {}   ## slot -> equipment id
@export var story: Array = []           ## Array[String]
@export var guest: bool = false


## 該等級的主屬性（specs/BATTLE_FORMULAS.md F-12）。
func attrs_at(lv: int) -> Dictionary:
	var out := base.duplicate()
	for i in lv - start_level:
		var up := growth.duplicate()
		if i < growth_early.size(): up.merge(growth_early[i], true)
		for k in up: out[k] = float(out.get(k, 0)) + float(up[k])
	return out


static func from_dict(d: Dictionary) -> PartyMemberDef:
	var result := PartyMemberDef.new()
	result.id = d.get("id", "")
	result.display_name = d.get("name", "")
	result.char_class = d.get("class", "")
	result.main_attr = d.get("mainAttr", "")
	result.sprite = d.get("sprite", "")
	result.base = d.get("base", {})
	result.growth = d.get("growth", {})
	result.growth_early = d.get("growthEarly", [])
	result.start_level = int(d.get("startLevel", 1))
	result.start_eq = d.get("startEq", {})
	result.story = d.get("story", [])
	result.guest = bool(d.get("guest", false))
	return result
