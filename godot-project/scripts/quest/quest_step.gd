class_name QuestStep
extends Resource
## 任務的一個步驟。條件語法同 FlagMatcher（旗標與背包數量都查得到，見 GameState.match_state）。

@export var text: String = ""          ## 目標（玩家看到的一句話）
@export var hint: String = ""          ## 補充：往哪走、找誰
@export var done_when: String = ""     ## 成立＝這一步完成
@export var count_key: String = ""     ## 要顯示進度的旗標或道具 id；留空＝不顯示
@export var need: int = 0
@export var optional: bool = false     ## 選做：列出來但不擋後面的步驟
## 地點，格式「場景」「場景/@npc」「場景/Zones 節點名」，後面可加「!旗標」＝該旗標成立就不再指引。
## 例：Town/@tina、EFA/PickupHerb0!herb_p0、EFG
@export var targets: PackedStringArray = []
