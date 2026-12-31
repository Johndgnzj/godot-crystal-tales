class_name SkillDef
extends Resource
## 對應 CONTENT.json 的 skills[] 元素。公式語意見 ../../../specs/BATTLE_FORMULAS.md F-5。

@export var id: String = ""
@export var display_name: String = ""   ## 來源 JSON key: "name"
@export var char_class: String = ""     ## 來源 JSON key: "class"（GDScript 保留字，改名避開）
@export var unlock_lv: int = 1
@export var mp: int = 0
@export var kind: String = ""           ## damage / heal / cover / counter / haste / evade（後四種見 specs/BATTLE_FORMULAS.md F-12）；留空＝還沒做，技能樹上顯示未開放
@export var attr: String = ""           ## str / agi / int（決定用 patk 還是 matk 當基礎值）
@export var mult: float = 0.0
@export var flat: float = 0.0
@export var target: String = ""         ## enemy / ally / all_enemies / self
@export var sfx: String = ""            ## 攻擊音效檔名（含副檔名，例 slash_skill.wav）；留空＝依 kind/attr 給預設（damage-str→slash_skill、int→magic、heal→heal），缺檔自動 fallback
@export var desc: String = ""           ## 一句說明（戰鬥清單與技能樹共用，17 字內）
@export var hits: int = 1               ## 連續打幾下
@export var mark: float = 0.0           ## 打中後留下破綻：目標下一次受到的傷害加成
@export var vs_mark: float = 0.0        ## 目標已有破綻時再加的傷害
@export var tags: PackedStringArray = []  ## 分類（單體／群體／控場／回復／增益／減益／防護／被動），第一個決定技能樹上的圖示
@export var tree: Dictionary = {}       ## 技能樹位置：隊員 id -> [路線, 階]，皆從 0 起；[0, 0] 是起始技能。空的＝依職業與等級自動習得


func is_ready() -> bool:
	return kind != ""


func is_passive() -> bool:
	return tags.has("被動")


static func from_dict(d: Dictionary) -> SkillDef:
	var result := SkillDef.new()
	result.id = d.get("id", "")
	result.display_name = d.get("name", "")
	result.char_class = d.get("class", "")
	result.unlock_lv = int(d.get("unlockLv", 1))
	result.mp = int(d.get("mp", 0))
	result.kind = d.get("kind", "")
	result.attr = d.get("attr", "")
	result.mult = float(d.get("mult", 0))
	result.flat = float(d.get("flat", 0))
	result.target = d.get("target", "")
	result.sfx = d.get("sfx", "")
	result.desc = d.get("desc", "")
	result.hits = int(d.get("hits", 1))
	result.mark = float(d.get("mark", 0))
	result.vs_mark = float(d.get("vsMark", 0))
	result.tags = PackedStringArray(d.get("tags", []))
	result.tree = d.get("tree", {})
	return result
