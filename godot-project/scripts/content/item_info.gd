class_name ItemInfo
extends RefCounted
## 道具與裝備的共用說明：分類名、稀有度、取得方式。選單、商店、任務頁共用。

const CAT := {"consumable": "消耗品", "material": "素材", "key": "任務道具"}
const SLOT := {"weapon": "武器", "armor": "防具", "boots": "靴子", "wrist": "護腕", "acc": "飾品"}
const ATTR := {"str": "力量型", "agi": "敏捷型", "int": "法力型"}
const RARITY := {"common": "普通", "uncommon": "精良", "rare": "稀有", "epic": "傳說", "key": "重要"}
const RARITY_COLOR := {"common": Color("7c89ad"), "uncommon": Color("6fcf7c"), "rare": Color("5fa8f5"), "epic": Color("c98bff"), "key": Color("ffd257")}


static func category(def: Resource) -> String:
	return SLOT.get(def.slot, "裝備") if def is EquipmentDef else CAT.get(def.cat, "道具")


static func rarity_color(def: Resource) -> Color:
	return RARITY_COLOR.get(def.rarity, RARITY_COLOR["common"])


## 取得方式：ItemDef.source 有寫就用它，否則由商店進貨與敵人掉落表列出。
static func sources(def: Resource) -> String:
	if def is ItemDef and def.source != "":
		return def.source
	var out: Array[String] = []
	for shop: ShopDef in ContentDB.get_all_shops():
		if shop.sell_ids.has(def.id):
			out.append("%s販售" % shop.display_name)
	var foes: Array[String] = []
	for e: EnemyDef in ContentDB.get_all_enemies():
		if e.drops.any(func(d: Dictionary) -> bool: return d.get("id", "") == def.id):
			foes.append(e.display_name)
	if not foes.is_empty():
		out.append("打倒%s有機會取得" % "、".join(foes))
	return "；".join(out)


## 商店上架規則：第二章裝備要 ch2 之後；隊伍裡沒有法力型角色時，不擺法力型裝備。
static func in_stock(def: Resource) -> bool:
	if not def is EquipmentDef:
		return true
	if def.tier >= 2 and GameState.flag_get("ch2") == 0:
		return false
	return def.attr_type != "int" or GameState.party.any(func(m: Dictionary) -> bool: return m.get("mainAttr", "") == "int")
