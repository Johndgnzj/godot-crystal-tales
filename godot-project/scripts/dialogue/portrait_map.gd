class_name PortraitMap
extends RefCounted
## 對話說話者「顯示名」→ 對話立繪 id 的對照表。
##
## 權威來源：build_cq2.py L1407-1409 的 `FACE` 物件（顯示名 → 立繪 id），由 setFace(nm) L1410-1421
## 以「當前說話者的顯示名」查表切立繪。Godot 端 DialogueSystem 的 signal 帶的 speaker 就是顯示名
## （dlg 的 entry.speaker、cuts 每行的 speaker），故直接沿用同一份對照，NPC 對話與過場共用。
##
## 對應素材：res://assets/ui/portrait_<id>.png（id 取自 build_cq2.py L521 FACE_IDS，共 13 個）。
## 查不到（旁白 speaker==""、或「？？？」等無立繪角色）回傳空字串，呼叫端不顯示立繪
## （比照 build_cq2.py L1416「無對應立繪（旁白等）→ 不顯示」）。

const FACE := {
	"路德": "ludo",
	"瑪琳": "marin",
	"亞倫": "alan",
	"緹娜": "tina",
	"朵拉": "dora",
	"希雅修女": "shea",
	"巴頓鎮長": "barton",
	"吉德": "gid",
	"唐恩": "don",
	"漢克": "hank",
	"瑪莎": "martha",
	"老葛雷": "gray",
	"米拉": "mira",
	"羅素隊長": "rossel",
	"死靈術士": "necro",
	"哥布林頭目": "goblin_chief",
	"守衛": "warden",
}

## 立繪比例：[身高 cm, 全身是圖高的幾倍, 頭頂在圖高的幾分之幾]，讓所有人用同一個比例尺。
## 後兩項由 menuart_（全身圖）和 portrait_ 比對量出；礦山守衛、哥布林頭目沒有全身圖，是估的。
## 主角三人的身高出自 docs/story/角色設定.md，其餘見 docs/design/角色立繪規格.md。
const BODY := {
	"ludo": [165, 1.630, 0.022],
	"marin": [158, 1.717, 0.019],
	"alan": [178, 1.380, 0.016],
	"hank": [175, 1.612, 0.027],
	"martha": [163, 1.738, 0.044],
	"tina": [164, 1.703, 0.017],
	"dora": [162, 1.389, 0.042],
	"shea": [163, 1.608, 0.015],
	"barton": [172, 1.507, 0.012],
	"gid": [174, 1.069, 0.011],
	"don": [170, 1.322, 0.010],
	"gray": [162, 1.443, 0.029],
	"mira": [160, 1.626, 0.040],
	"rossel": [177, 1.662, 0.020],
	"necro": [172, 1.485, 0.070],
	"warden": [170, 1.600, 0.038],
	"goblin_chief": [149, 1.230, 0.414],
}


## 顯示名 → 立繪 id；查不到回 ""（不顯示立繪）。
static func portrait_id(speaker: String) -> String:
	return FACE.get(speaker, "")
