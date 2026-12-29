class_name QuestDef
extends Resource
## 一件任務。狀態全由既有旗標推導，不另外存檔（見 QuestLog）。

@export var id: String = ""
@export var title: String = ""
@export_enum("main", "guild", "side") var kind: String = "main"
@export var giver: String = ""                     ## 委託人顯示名；主線留空
@export_multiline var summary: String = ""
@export var start_when: String = "always"          ## 成立＝任務出現
@export var done_when: String = ""                 ## 成立＝任務完成
@export var parallel: bool = false                 ## true＝步驟可任意順序，同時列出
@export var steps: Array[QuestStep] = []
@export var reward_gold: int = 0
@export var reward_items: Dictionary = {}          ## {道具 id: 數量}
@export var reward_equipment: PackedStringArray = []
