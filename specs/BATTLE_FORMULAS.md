# 規格：衍生屬性與戰鬥公式

- Spec 版本: v6.3
- 對應 GDevelop 原始碼快照: `scripts/build_cq2.py`（WORLD 版 `derive()` L1326-1345；BATTLE 版 `derive()`
  L2641-2661 為同一份公式的重複實作——**已知技術債，DEV_開發指南.md L63 有提及「改公式要同步兩處」**）
- 狀態: 定案（F-1~F-8 原始抄錄自現行程式碼、**F-9 已於 v4.2 移除**；**F-10/F-11 為 Godot 端刻意新增；v4.0 屬性系統擴充進一步刻意偏離 GDevelop，見版本紀錄**）
- 用途: MOD-F（衍生屬性/戰鬥公式）、MOD-E（ATB 戰鬥系統）實作依據；屬性系統擴充見 [TASKS/14](../TASKS/14_屬性系統擴充.md)、`docs/design/屬性戰鬥設計.md`

## 版本紀錄

- **v6.3（2027-01-01，必敗戰演出）**：F-11 新增 `scripted_hits`／`scripted_lines`／`open_msg`；`bear_forced` 的
  `scripted_survive` 2→3，三次受傷固定為 20%／45%／打到剩 1 HP。一般戰鬥公式不變。
- **v6.2（2026-12-31，拉平路德 1、2 級的落差；John 試玩回饋）**：路德起始力量 4→6，前三次升級的力量改為 +2／+5／+6
  （`growth_early`），4 級起與 v6.1 完全相同。F-11 小節 1 的「最多 2 隻」只套用在 1 級。主屬性一律由
  `PartyMemberDef.attrs_at()` 依等級算出，讀檔時也重算。
- **v6.1（2026-12-31，六層技能樹；John 指示）**：F-12 由四階改六層，門檻改 2／5／9／14／20 點；路德、瑪琳各 18 招入表，
  其中 24 招尚未製作效果（`kind` 留空），遊戲內顯示「尚未開放」、不能學。新增分類 `tags` 與被動技能上限 3 級。
  瑪琳的路線順序改為 疾刃／照應／破綻。已做好的 11 招數值不變。
- **v6.0（2026-12-31，固定成長與技能樹；John 指示）**：**破壞性變動——拿掉屬性配點**，升級只照角色的 `growth`
  成長；技能改走技能樹。新增 F-12。技能等級上限由 10 改 5。`derived.tres` 移除 `points_per_level`。
  刻意偏離 GDevelop。
- **v5.3（2026-12-29）**：勝利畫面改顯示每位隊員實得的 EXP（平分後的 `each`），原本顯示未平分的總和。分配規則不變。
- **v5.2（2026-12-29）**：F-7 `ATB_K` 由 1.05 改為 1.84（約 1.75 倍），John 確認。原值開場要空等 4～5 秒。
  敵我同步加快，先後順序與傷害不變；GDevelop 原值仍為 1.05。
- **v5.1（2026-12-27）**：遭遇有 `win_cut` 的主線頭目戰（`necro`／`bear_rematch`）不可逃跑，比照既有
  `ch1_boss` 與 scripted 戰鬥；逃掉會跳過主線推進。公式不變。
- **v5.0（2026-07-28，經驗改查表；John 指示）**：**破壞性變動——F-2 升級所需經驗由公式改為 100 級
  經驗表** `godot-project/resources/content/exp_table.json`（`required_exp = round(100 × lv^1.7)` 產出，
  **之後以表內數值為準**，微調曲線直接改 JSON）。滿級 Lv100 的 `required_exp = 0`＝不再升級；
  `battle_state_machine._settle_win()` 的升級迴圈以 `need > 0` 為終止條件。`derived.tres` 的
  `exp_base`/`exp_coef`/`exp_pow` 降為「經驗表讀不到時的 fallback」，不再是正常路徑。
- **v4.2（2026-07-28，移除 EXP 縮放；John 指示）**：**破壞性變動——F-9 EXPSCALE 整條移除**，實得 EXP
  ＝敵人資料表 `exp` 總和，與設定集 codex 標示一致（原本係數 0.15~0.57 使實測值遠低於設定集）。刪除
  `scripts/battle/exp_scale.gd`，`battle_state_machine._settle_win()` 不再縮放；EXP 隊員平分行為不變。
  升級速度回升（各圖 ×1.8~×6.8），`pacing.tres` 的 entry/target/battles 降為文件性質參考值。
- **v4.1（2026-07-20，第一章 Phase 3 地基）**：F-11 新增 `scripted_survive`（劇情/必敗戰資料驅動）＋
  `story_cut`/`win_cut`（戰後過場資料驅動），取代 `battle_state_machine` 原本寫死的 `enc=="prologue_demon"`。
  純新增，不動 F-1~F-10 數值。
- **v4.0（2026-07-19，屬性系統擴充；John 指示，see TASKS/14）**：**破壞性變動——新增第四主屬性 `luck`(幸運)、
  裝備可加主屬性、戰鬥拆「命中/爆擊/傷害」三段、新增命中/抗爆/爆傷三個戰鬥數值**。
  1. **F-1 改寫**：裝備 `stats` 的 `str/agi/int/luck/spd` 先疊進「有效屬性」再算衍生（舊版裝備加主屬性不生效）；
     `attrs` 由 `{str,agi,int}` 擴為 `{str,agi,int,luck}`；新增衍生輸出 `accV`(命中)/`critresV`(抗爆)/`critdmg`(爆傷)/`luckV`；
     `critV` 納入 luck、`dodgeV` 納入 luck。新增係數 `critPerLuck=0.1`、`dodgePerLuck=0.05`、`accPerAgi=1.5`、
     `critresPerLuck=0.1`、`critDmgBase=1.4`、`critCap=100`、`dropPerLuck=0.1`；`critPerAgi` 0.15→**0.2**。
  2. **F-3 改寫（爆擊＋抗爆＋爆傷）**：會心改「有效會心率 = clamp(會心攻 − 抗爆守, 0, critCap)」；爆擊傷害倍率由
     寫死的 **1.5** 改為攻方 `critdmg`（基礎 `critDmgBase=1.4` + 裝備 `critdmg`）——**全域爆傷小幅下修、改由裝備養成**。
     敵方會心 = `critBase + luck×critPerLuck`（一般怪 luck=0＝沿用基礎 6.25%）。
  3. **F-4 改寫（命中/閃避成對）**：命中值 `acc` 改用獨立係數 `accPerAgi`（與 `dodgePerAgi` 同值 1.5，
     **agi 相等時淨閃避與 v3.0 完全相同、零重平衡震盪**）；`dodge` 納入 luck；新增命中率 `hit% = 100 − 淨閃避`。
  4. **F-10 掉寶納入 luck**：最終掉率 `+= 全隊最高 luckV × dropPerLuck / 100`（含裝備幸運）。
  5. **平衡影響**：agi 會心 0.15→0.2（agi 每點多 +0.05% 會心，全體會心微升，低敏角色 <0.5%、alan 約 +1.2%）；
     爆傷 1.5→1.4（爆擊傷害 −約 6.7%，可用裝備 critdmg 補回）；luck 起始值低（隊員 2/3/8、四 boss 3~5），
     其餘敵人 luck=0 行為不變。**閃避手感未變**（見 F-4）。伴隨資料在 `.tres`（3 隊員 base 加 luck、
     4 boss 加 luck、3 件劇情裝備轉正 str/agi/luck）。
- **v3.0（2026-07-19，遭遇系統重製；John 指示）**：**破壞性變動——`EncounterDef.formations` 資料結構改變**。
  1. **新增 F-11 遭遇編組與抽選**：`formations` 由 `Array[Array[String]]`（固定編成）改為 `Array[Dictionary]`
     （帶 `weight` 權重與 `members` 數量範圍），支援同種怪複數、boss+隨從同組、加權抽組；新增戰場敵人上限
     `MAX_FOES = 5`（`battle_state_machine.FOE_SLOTS` 同步擴到 5 槽）。
  2. **F-9 EXP 平均改為加權期望**（隨 F-11，見 F-9 v3.0 註記）；member 全 `min=max` 且省略 weight 時與 v2.0 等價。
  3. **伴隨資料重排（值在 `.tres`）**：12 張 `encounters/*.tres` 重編權重/數量/隨從；15 隻 `enemies/*.tres`
     新增 `description` 圖鑑欄位（彙整見 `docs/design/魔物圖鑑.md`）。
- **v2.0（2026-07-15，遊玩回饋平衡調整；John 指示）**：**破壞性變動——非抄錄自 GDevelop，而是 Godot 端刻意偏離**。
  1. **新增 F-10 掉落公式**：`ItemDef` 新增 `rarity` 與 `base_drop_rate` 兩欄；`EnemyDef.drops[].rate` 語意由
     「絕對掉落機率」改為「加成倍率」，最終掉率 = `clamp(item.base_drop_rate × rate, 0, 1)`。
  2. **伴隨資料再平衡（值在 `.tres`，非本文件）**：一般怪 hp ×約1.7、Boss ×約1.3（`enemies/*.tres`）；
     `pacing.tres` 各地圖 entry/target 級距收斂（森林 1→2、森林2 2→3、礦坑 3→5、洞窟 5→7），透過 F-9
     EXPSCALE 自動使升級變緩；掉落率經 F-10 重算，一般素材淨掉率由 0.4~0.6 降到 0.20~0.30。
- **v1.1（2026-07-14，MOD-E 實作時發現並修正）**：
  1. **F-8 敵人技能**：v1.0 只有行為輪廓，本版回 `build_cq2.py foeAct()`（L3019-3068）逐行核對，補齊
     healer / foeSkills(40%) / allAttack(30%) / 一般攻擊的完整優先序與精確算式（見下方 F-8）。
  2. **F-7 修正一處抄錄錯誤**：v1.0 原文寫「敵人初始化時 `m.atb = random()*40`（L2852），英雄未特別提及
     初值」，經回原始碼核對**寫反了**——L2852 `m.atb=Math.random()*40` 實際是在**英雄**建構迴圈內
     （L2850-2854），敵人的初始 ATB 是 L2862（`b.foes.push({...atb:Math.random()*30})`）**單獨一個
     inline 物件欄位**，即敵人是 `random()*30`。已更正，見下方 F-7。

> Godot 端**只需要實作一份** `derive()` 等價物（不要複製 GDevelop 的兩份技術債），這是 MOD-F 相對於原始碼的
> 唯一刻意偏離之處，其餘公式原樣照搬。

## F-1　衍生屬性 `derive(m)`（L1326 / L2641，兩處邏輯相同；v4.0 屬性系統擴充改寫）

輸入 `m`：`{id, lv, attrs:{str,agi,int,luck}, mainAttr, eq?, hp?, mp?, sk?, spts?}`，`CONTENT.derived` 提供係數
表 `d`。**v4.0：主屬性先疊裝備加成成「有效屬性」再算衍生**（舊版只讀角色 base，裝備放 `str/agi/int/luck`
不生效——本次修正的核心落差）：

```
# 有效主屬性 = 角色 base + 裝備（eqStat 加總）
STR = attrs.str + eqStat(m,"str")
AGI = attrs.agi + eqStat(m,"agi")
INT = attrs.int + eqStat(m,"int")
LUK = attrs.luck + eqStat(m,"luck")
MAIN = attrs[mainAttr] + eqStat(m,mainAttr)

maxhp    = d.hpBase + STR * d.hpPerStr + eqStat(m,"hp")
maxmp    = d.mpBase + INT * d.mpPerInt + eqStat(m,"mp")
patk     = d.weaponAtk + MAIN * 2 + eqStat(m,"patk")
matk     = round(INT * d.matkPerInt) + eqStat(m,"matk")
pdef     = STR + eqStat(m,"pdef")
mdef     = round(INT * d.mdefPerInt) + eqStat(m,"mdef")
dodgeV   = round(AGI * d.dodgePerAgi + LUK * d.dodgePerLuck) + eqStat(m,"dodge")   # v4.0 納入 luck
critV    = round((d.critBase + AGI * d.critPerAgi + LUK * d.critPerLuck + eqStat(m,"crit")) * 10)/10   # 取一位小數（WORLD 版）；v4.0 納入 luck
accV     = round(AGI * d.accPerAgi) + eqStat(m,"acc")           # v4.0 命中值（F-4）
critresV = round(LUK * d.critresPerLuck * 10)/10 + eqStat(m,"critres")   # v4.0 抗爆（F-3）
critdmg  = d.critDmgBase + eqStat(m,"critdmg")                  # v4.0 爆擊傷害倍率（F-3），取代寫死的 1.5
luckV    = LUK                                                  # 有效幸運（供 F-10 掉寶、UI 顯示）
spd      = AGI + eqStat(m,"spd")                                # v4.0：裝備也能直接加行動力
```

- **係數表 `d`（`CONTENT.derived` / `derived.tres`）v4.0 值**：`critPerAgi=0.2`、`critPerLuck=0.1`、
  `dodgePerAgi=1.5`、`dodgePerLuck=0.05`、`accPerAgi=1.5`、`critresPerLuck=0.1`、`critDmgBase=1.4`、
  `critCap=100`、`dropPerLuck=0.1`、`dodgeCap=30`、`critBase=6.25`（其餘 hp/mp/exp 等見 `derived.tres`）。
- `eqStat(m,k)`：把 `m.eq` 裡每個部位對應的 `CONTENT.equipment[eqId][k]` 加總（沒有該屬性視為 0）。
- 若 `m.eq === undefined`：從 `CONTENT.party` 找同 id 的模板套用 `startEq`（初始裝備），之後才進入上面公式。
- `hp`/`mp` 初值：未定義或超過上限時 clamp 到 `maxhp`/`maxmp`（不會因裝備變動被治療到滿血以外）。
- `sk`（已學技能表）：若未定義，依 `CONTENT.skills` 篩出 `class===m.cls && lv>=unlockLv` 的技能，初值皆為
  Lv1（`sk[id]=1`）。
- `spts`（技能點）：未定義則設 0。
- **v6.0**：路德與瑪琳有技能樹，`sk` 初值只有起始技能（見 F-12）；沒有技能樹的角色沿用上面的規則。

## F-2　升級所需經驗 `expNeed(lv)`（v5.0 起改查表）

**真相源＝`godot-project/resources/content/exp_table.json`**（100 級表；實作
`scripts/content/exp_need.gd`）：

```
expNeed(lv) = exp_table.levels[lv-1].required_exp     # lv 超出表範圍（滿級）→ 0
```

| 欄位 | 意義 |
|---|---|
| `level` | 等級（1..`meta.max_level`，目前 100）|
| `required_exp` | 該級升到下一級所需 EXP；**滿級固定 0＝不再升級** |
| `total_exp` | 升到該級的累積 EXP（＝所有較低等級 `required_exp` 之和），Lv1 為 0 |

- 表由 `required_exp = round(100 × lv^1.7)` 產出（`meta.formula`），**之後以表內數值為準**——調曲線
  直接改 JSON，不用回頭改公式。設計意圖（`meta.design_targets`）：Lv1~10 教學期快速成長、Lv10~50
  正常 JRPG 節奏、Lv50~100 長期養成。
- **升級迴圈必須以 `need > 0` 為終止條件**（`while need > 0 and exp >= need`），否則滿級時
  `required_exp = 0` 會無限迴圈。見 `scripts/battle/battle_state_machine.gd` `_settle_win()`。
- 舊公式 `expNeed(lv) = d.expBase + round(d.expCoef * lv^d.expPow)`（build_cq2.py L1325 / L2662，
  `derived.tres` 的 `exp_base=10 / exp_coef=8 / exp_pow=1.4`）自 v5.0 起**只剩 fallback 用途**：
  經驗表讀不到時 `exp_need.gd` 退回這條並 `push_error`。

## F-3　普攻傷害 `phys(att, defn)`（L2945-2953；v4.0 加入抗爆與可變爆傷）

```
atk = att.attrs ? att.patk : att.atk      # 我方走 patk，敵方走敵人資料表的 atk
df  = defn.attrs ? defn.pdef : defn.def
base = atk*1.8 - df; base = max(1, base)
if defn.defending: base *= 0.5             # 防禦指令減傷 50%
critCh% = critChance(att, defn)            # v4.0：有效會心率（含抗爆），見下
crit = random()*100 < critCh%
cdm = critMult(att)                         # v4.0：爆擊傷害倍率（角色 critdmg=1.4+裝備；敵人 critDmgBase=1.4）
final = max(1, round(base * (0.85~1.00 隨機, 均勻分布) * (crit ? cdm : 1)))
```

**有效會心率 `critChance(att, defn)`（%，0~critCap）＝ 會心攻 − 抗爆守（v4.0 新增抗爆）：**
```
critAtt = att.attrs  ? att.critV     : d.critBase + att.luck * d.critPerLuck    # 敵人無 critV，用 base+luck（luck=0＝基礎 6.25%）
critRes = defn.attrs ? defn.critresV : defn.luck * d.critresPerLuck             # 敵人抗爆由 luck 現算
critCh% = clamp(critAtt - critRes, 0, d.critCap)
```
**爆擊傷害倍率 `critMult(att)`：** 角色＝`att.critdmg`（derive 算好＝`critDmgBase + eqStat("critdmg")`）；敵人＝`d.critDmgBase`。
取代 v3.0 以前寫死的 `1.5`——爆傷改成可由裝備養成的維度。

## F-4　命中/閃避判定 `dodge(att, defn)`（L2938-2944；v4.0 命中值改用獨立係數、閃避納 luck）

```
dv = defn.attrs ? defn.dodgeV : defn.spd * d.dodgePerAgi + defn.luck * d.dodgePerLuck   # v4.0 敵人閃避納 luck
av = att.attrs  ? att.accV    : att.spd * d.accPerAgi                                    # v4.0 命中值 acc（角色用 derive 的 accV）
淨閃避% = clamp(dv - av, 0, d.dodgeCap)
命中率 hit% = 100 - 淨閃避%
是否閃避 = random()*100 < 淨閃避%     （＝ 是否命中 = random()*100 < hit%）
```

- **v4.0 關鍵：`accPerAgi = dodgePerAgi`（皆 1.5）**，所以雙方 agi 相等、無裝備 acc/luck 時，淨閃避 =
  `1.5 × (defn.agi − att.agi)`，**與 v3.0 完全相同**——閃避手感不變，只是把「命中值」明式化成可被裝備
  `acc` 撐高的獨立維度、並讓 luck 微幅加閃避。要弱化/強化敏捷閃避，改 `dodgePerAgi`（連動）即可。
- 命中/閃避判定在**普攻**（`applyOne` 的 `pd.t==="atk"`）與**敵人具名單體技能**（F-8）才會呼叫；玩家技能傷害
  （`sk.kind==="damage"`）與全體技能 `applyAll` 刻意不判——Godot 端不要「順手」補上。`DamageCalc` 提供
  `hit_chance()`/`is_hit()`（命中視角）與 `dodge_chance()`/`is_dodge()`（閃避視角，互為補數），呼叫端沿用 `is_dodge`。

## F-5　技能傷害/治療

**技能威力倍率** `skPow(a, sk)`（L2669）：
```
slv = a.sk[sk.id] 或 1（技能等級）
skPow = 1 + d.skillPowerPerLv * (slv - 1)
```

**技能基礎值** `skBase(a, sk)`（L2670-2673）：
```
若 sk.attr === "int":
    a 是角色（有 attrs） → matk；a 是敵人 → round(a.atk * 0.8)
否則:
    a 是角色 → patk；a 是敵人 → a.atk
```

**技能防禦值** `skDef(t, sk)`（L2954-2957）：
```
若 sk.attr === "int":
    t 是角色 → mdef；t 是敵人 → round(t.def * 0.5)
否則:
    t 是角色 → pdef；t 是敵人 → t.def
```

**單體技能傷害**（`applyOne` L2975-2981，`applyAll` 對全體敵人邏輯相同 L3002-3017）：
```
dmg = max(1, round( ((skBase(a,sk)*sk.mult + sk.flat) * skPow(a,sk) - skDef(t,sk)*0.6)
                     * (0.85~1.00 隨機) ))
```
注意係數是 `skDef * 0.6`（普攻是全額 `df`，技能只吃六成防禦），這是刻意設計差異，不是筆誤。

**治療技能**（`sk.kind !== "damage"` 分支，L2982-2987）：
```
heal = round((skBase(a,sk)*sk.mult + sk.flat) * skPow(a,sk))
t.hp = min(t.maxhp, t.hp + heal)
```
治療同樣吃 `skBase`（int 系技能治療量跟 matk 掛鉤），沒有防禦修正。

## F-6　道具使用（`applyOne` 的 `pd.t==="item"` 分支，L2988-2997）

```
道具 meta 來自 CONTENT.items[id]，預設 {name:"藥水", kind:"heal", power:60}（找不到 id 時的 fallback，理論上不該發生）
kind === "mp"：mp = min(maxmp, mp + power)
其他（含 "heal"）：hp = min(maxhp, hp + power)
```
使用後扣庫存 `invUse(id)`（即 `invAdd(id, -1)`）。戰鬥可用道具僅限
`itemUsableInBattle` 判斷為真者：`meta.kind === "heal" || meta.kind === "mp"`（L2632）。

## F-7　ATB（Active Time Battle）蓄力（L2675, L2708-2721）

```
ATB_K = 1.84   # 原 1.05，見 v5.2；全域速度倍率，Design Tweaks 定案值，不要當成可調參數隨意改
每幀（僅 b.state === "run" 時蓄力）：
    對存活單位 u： u.atb = min(100, (u.atb||0) + (10 + (u.attrs ? attrs.agi : u.spd)) * ATB_K * dt)
我方優先權：任一 hero.atb >= 100 → 開指令選單（openCmd），且同一幀只處理第一個達標的英雄
敵方：沒有英雄就緒時，任一 foe.atb >= 100 → 觸發 foeAct，同一幀只處理第一個
行動後：actor.atb = 0（L2838, L3020）
初始 ATB（`initB()`，L2842-2882）：**英雄** `m.atb = random()*40`（L2852，在英雄建構迴圈
`for(i<ps.length&&i<4)` 內，逐一設定）；**敵人** `atb: random()*30`（L2862，`b.foes.push({...})` 物件
字面量裡的一個欄位，逐一設定）。v1.0 這裡曾經寫反（敵人抄成 40、英雄抄成「無初值」），已於 v1.1 更正——
兩邊都有非零初值，不是「英雄預設 0 要等第一輪蓄滿」。
```

- 只有 `state === "run"` 時才蓄力，任何選單/演出（`menu`/`target`/`anim`/…）都暫停 ATB，等同「等待模式」，
  DEV 指南提到的「waitMode=true 由狀態機天然實現」在這裡對應：Godot 版狀態機只要複製「非 run 狀態不蓄力」
  這條規則即可，不需要額外維護一個 waitMode 旗標。

## F-8　敵人技能（`foeAct(a)`，build_cq2.py L3019-3068，MOD-E 逐行核對後補齊，v1.1）

`foeAct(a)` 在敵方單位 `a` 的 ATB 蓄滿時觸發（見 F-7）。整體流程是**依序 4 段機率/條件檢查，第一個
成立的分支執行後直接結束本回合**（不是把 healer/foeSkills/allAttack/一般攻擊揉成一次加權抽獎；是連續
的「若條件成立就做這個然後 return，否則往下一段檢查」）：

```
a.atb = 0   # 無條件，回合一開始就重置（L3020）
若 b.scripted：b.acted++

【第 1 段：healer（若 a.healer 為真）】
  low = b.foes 中「還活著 且 hp < maxhp*0.55 且 不是 a 自己」的敵方單位，依 b.foes 陣列原始順序（不是
        依血量排序，也不是隨機）
  若 low 非空：
      t = low[0]                       # 固定取第一個符合者
      heal = 20 + round(random()*10)   # 20~30（含端點，連續均勻分布後取整）
      t.hp = min(t.maxhp, t.hp + heal)
      結束本回合（finishFoe()）；不再往下檢查
  若 low 為空：不 return，繼續往下（healer 旗標這回合沒有可治的對象，退化成普通攻擊者）

【檢查存活英雄】
  alive = b.heroes 中還活著的
  若 alive 為空：呼叫 checkEnd() 後直接結束（不經過 finishFoe()/anim 演出）

【第 2 段：具名技能（若 a.foeSkills 非空陣列）】
  40% 機率（Math.random()<0.4）觸發：
      fsk = a.foeSkills 中隨機一個 {name, target: "all" | 其他（實務上是 "one"）, mult}
      若 fsk.target === "all"：
          對 alive 內「每一位」英雄，各自：
              r = phys(a, hero)                    # F-3 完整流程（含隨機 0.85~1.00、會心 1.5 倍）
              d = max(1, round(r.d * fsk.mult))
              hero.hp -= d
          不做 dodge 判定（跟 F-4 提到的 applyAll 同一原則：全體技能不判閃避）
          結束本回合
      否則（target 不是 "all"，實務上資料只會是 "one"）：
          t = alive 中隨機一位
          若 dodge(a, t) 成立（F-4 標準公式）：不造成傷害，顯示 MISS，結束本回合
          否則：
              r = phys(a, t)
              d = max(1, round(r.d * fsk.mult))    # 同一個 phys() 結果先乘 fsk.mult 再取整、下限 1
              t.hp -= d
          結束本回合
  40% 沒中：不 return，繼續往下

【第 3 段：allAttack（若 a.allAttack 為真）】
  30% 機率（Math.random()<0.3，只在第 2 段沒有觸發時才會檢查到這裡，兩段機率不是同時擲）觸發：
      對 alive 內每一位英雄，各自：r = phys(a, hero)；hero.hp -= r.d   # 注意：不乘任何 mult，就是原始
                                                                         # phys() 傷害，也不判 dodge
      結束本回合
  30% 沒中：不 return，繼續往下

【第 4 段：一般單體攻擊（fallback，前三段都沒有觸發或都不適用時）】
  t = alive 中隨機一位
  若 dodge(a, t) 成立：不造成傷害，顯示 MISS，結束本回合
  否則：r = phys(a, t)；t.hp -= r.d   # 不乘 mult，就是標準 F-3 phys() 結果
  結束本回合
```

重點澄清（避免實作時抄錯）：

- **healer / foeSkills / allAttack 三個旗標可以同時出現在同一隻敵人身上**（例如 `bear_dire` 同時有
  `allAttack:true` 且 `foeSkills` 非空——CONTENT.json 實際資料如此）。三段機率各自獨立判定、依序短路，
  不是「三選一」的單次加權抽獎。以 `bear_dire`（無 healer）為例：本回合触發具名技能機率＝40%；觸發
  allAttack 機率＝60%（第2段沒中）×30%＝18%；剩下的 42% 落回一般攻擊。
- **具名技能單體目標（"one"）會判定 dodge，具名技能全體目標（"all"）與 allAttack 都不判 dodge**——這跟
  F-4 記載的「技能傷害一律不判閃避」不完全一樣：具名技能的單體分支底層直接複用 `phys()`/`dodge()`
  （物理攻擊那一套），不是 F-5 的技能傷害流程，所以它**會**判 dodge；F-4 的「技能不判閃避」規則只適用於
  F-5（`skPow`/`skBase`/`skDef` 那條路徑，即玩家角色的技能與 `applyAll`）。
- **具名技能的傷害＝`phys(a, target)` 的結果（已含隨機 0.85~1.00、會心 1.5 倍）再乘 `fsk.mult`、四捨五入、
  下限 1**——不是拿 `atk*mult` 重新走一次獨立的傷害公式；`mult` 是套在 `phys()` 的最終輸出上，會心與
  隨機浮動已經算過一次，`mult` 純粹是二次縮放。
- **allAttack 沒有自己的倍率**：純粹是「對全體英雄各打一次標準 `phys()` 攻擊」，跟一般單體攻擊的傷害公式
  完全相同，只是目標從一位變全體，也不判 dodge。
- **healer 治療量 `20 + round(random()*10)` 與角色/敵人的任何屬性無關**（不是照 F-5 的 `skBase`/
  `skPow` 算，是寫死的常數公式），目標永遠是「陣列中第一個血量低於 55% 上限的隊友」，不是隨機也不是
  血量最低者優先。
- Boss（`big:true`）血條規則：頂部固定顯示「☠ 名稱」且不顯示數字（`FoeName`/`HpV` 一類的血量文字全都
  沒有搭配敵人血條），血條本身仍依 `hp/maxhp` 比例畫出（`refresh()` L3221-3229）；非 boss 的一般敵人也
  同樣沒有血量數字，只有名字（受擊或被選取時短暫顯示）＋小血條（L3211-3219）——這是 UI 呈現規則，數值
  歸屬 MOD-D，MOD-E 只需要保證 `hp`/`maxhp` 是正確算好的即可。

## F-9　EXP 縮放（**v4.2 起移除，保留條號當歷史紀錄**）

```
EXP 實際獲得 = 敵人資料表原始值總和（不縮放）
最終取整：exp = max(1, rawExpSum)
```

**2026-07-28（v4.2，John 指示）移除**：原本抄自 GDevelop 的 `EXPSCALE` 係數（下方歷史算式）會把實得 EXP
壓到 0.15~0.57 倍，導致遊戲內獲得的經驗值與**設定集 codex 標示的敵人 EXP 對不上**（設定集印的是資料表原始
值）。現在戰鬥結算直接用敵人 `exp` 總和，`battle_state_machine._settle_win()` 不再乘任何係數，
`scripts/battle/exp_scale.gd` 已刪除。EXP **在隊員間平均分配**的行為不變（`each = ceil(exp / 非客座隊員數)`）。
**平衡影響**：各圖升級速度變成原本的 1/係數倍（森林 ×6.7、森林2 ×6.8、礦坑 ×3.9、洞窟 ×2.7、
東森林 1-3 ×2.4~2.6、教學 ×1.8）；`pacing.tres` 的 `entryLv`/`targetLv`/`battles` 從此**只是文件性質的
節奏參考**，不再影響實際數值。

<details>
<summary>歷史算式（GDevelop `EXPSCALE`，已不再實作）</summary>

`EXPSCALE` 的精確計算（`build_cq2.py` L3304-3317，Python 端 build-time 計算後用字串替換內嵌進 JS，
**不是** CONTENT.json 的欄位，也不是執行期公式）：

```python
for map_id, cfg in CONTENT.pacing.maps.items():
    groups = CONTENT.encounters[map_id]                      # 若沒有這個 key 直接跳過（不進表）
    avg = mean( sum(enemy.exp for enemy in group) for group in groups )   # 每個 formation 總 exp 的平均
    need = sum( expNeed(lv) for lv in range(cfg.entryLv, cfg.targetLv) ) # Python range，不含 targetLv
    party = cfg.get("party", pacing.partySize)
    EXPSCALE[map_id] = round(party * need / (cfg.battles * avg), 3)  if avg > 0 else 1
# 查表用 b.enc（GameState.encounter）當 key；ch1_boss/ch2_bear/prologue_demon 這類不在
# CONTENT.pacing.maps 裡的特殊戰鬥，EXPSCALE 沒有對應項，效果等同係數 1（不縮放，用原始 exp 總和）。
```

Godot 端曾在 `scripts/battle/exp_scale.gd` 用同一條公式現場計算（v3.0 起 `avg` 改為依 `weight` 加權的
期望 EXP，配合 F-11 的編組結構）。v4.2 連同該檔一起移除。

</details>

## F-10　掉落機率（Godot 端設計，非 GDevelop 抄錄）

戰鬥勝利結算時，對每個敵人的每筆 `drops` 元素獨立擲骰（`battle_state_machine.gd` 勝利結算段）：

```
mult      = enemy.drops[i].rate           # 怪物端「加成倍率」，不再是絕對機率
baseRate  = ContentDB.get_item(id).base_drop_rate   # 物品自身基礎掉落率；查不到物品則視同 1.0
luckBonus = maxPartyLuckV * d.dropPerLuck / 100     # v4.0：全隊最高 luckV（含裝備）× 0.1%/luck
chance    = clamp(baseRate * mult + luckBonus, 0, 1)
掉落 = randf() < chance
```

- **v4.0 幸運加成（`dropPerLuck=0.1`）**：`luckBonus` 取全隊存活/陣亡英雄中最高的 `luckV`（`derive` 算好、含
  裝備幸運），加算進最終掉率。例：全隊最高 luckV=8（如戴瑪莎護身戒）→ 每筆掉落 +0.8%。設計為「加法微幅
  提升」，避免與怪物倍率相乘造成失控。

- **物品端**（`ItemDef`）：`rarity`（common/uncommon/rare/key）為分級標籤；`base_drop_rate` 是該物品的基礎掉率。
  現行分級：普通素材 0.20、優良素材 0.12、稀有素材（水晶碎片）0.05；消耗品/關鍵物品 `base_drop_rate = 0`
  （不從戰鬥掉落，只走商店/寶箱/劇情）。
- **怪物端**（`EnemyDef.drops[].rate`）：作為倍率去「加成或抑制」該物品的基礎掉率。一般怪主素材倍率約 1.0~2.5；
  Boss 對稀有素材給高倍率（例：食人魔水晶碎片 ×16 → clamp 到 0.8）以維持「Boss 幾乎必掉」的手感。
- 設計理由：同一素材由不同怪掉落時，稀有度由**物品**統一定義，怪物只調整權重，避免每隻怪各自寫死絕對機率造成
  同物品掉率四散、難以維護。
- 與 GDevelop 差異：GDevelop 端 `drops[].rate` 是絕對機率、且物品無 rarity 概念；此為遷移期刻意重構，回頭若要
  從 GDevelop 重新拉資料，`sync_content.py`/種子 JSON 不含這兩欄，需由設計員在 Godot Inspector 補回。

## F-11　遭遇編組與抽選（Godot 端設計，非 GDevelop 抄錄；v3.0）

`EncounterDef.formations` 由 v2.0 的「固定敵人 id 陣列清單」(`Array[Array[String]]`) 升級為「帶權重與數量
範圍的編組清單」(`Array[Dictionary]`)。真相源＝`resources/content/encounters/*.tres`。

**單一 formation 結構：**

```
{
  "weight": 3.0,                                          # 選填，加權抽組用，預設 1.0
  "members": [{"id": "goblin", "min": 1, "max": 3}, ...] # 每種怪的數量範圍（同隻可複數）
}
```

- boss/精英與其隨從放進**同一組** members 即可（例：`ch1_boss` = 頭目 ×1 + 哥布林 ×2~3 + 野狼 ×0~1）。
- `min = 0` 代表「該成員有時不出現」。

**遇敵抽選 `EncounterDef.roll()`（`scripts/content/encounter_def.gd`，`battle_state_machine._init_battle` 呼叫）：**

1. 依各 formation 的 `weight` 加權隨機挑一組（權重總和 ≤ 0 時退化為均勻隨機）。
2. 對該組每個 member，在 `[min, max]` 間均勻隨機決定隻數，展開成敵人 id 陣列。
3. `shuffle()` 洗牌（讓混編排列多樣）。
4. **保底**：若展開後為空（所有 member 都抽到 0），補該組第一個有效成員 1 隻——不會有 0 隻空戰鬥。
5. **上限**：截斷到 `EncounterDef.MAX_FOES = 5`。此值＝`battle_state_machine.FOE_SLOTS` 的槽位數（戰場座標
   槽）；要放更多敵人必須先擴 `FOE_SLOTS` 佈局，屬另一項工作，故目前 boss 亦受此硬上限約束。

**小節 1 的數量限制**：`ch1_step <= 2` 且全隊都是 1 級時，隨機遭遇最多 2 隻（有頭目的編組不裁）；升到 2 級就照遭遇表出。

**下限**：無全域硬性下限，最少 1 隻（保底）。「一般遭遇 2+ 隻、單隻留給精英/boss/劇情戰」是**編排慣例**
（由各表 `min` 值落實），非程式強制。

**劇情戰／必敗戰（`scripted_survive`，v4.1 新增）**：`EncounterDef.scripted_survive > 0` 時本場為劇情強制戰
——我方 hp 保底 1（不會真死），撐過該數值次數的敵方行動後以 `story` 結果收場（`battle_state_machine` 讀此欄位，
取代原本寫死的 `enc=="prologue_demon"`）。搭配 `EncounterDef.story_cut`（story 收場後播的過場 id）／`win_cut`
（win 收場後播）做資料驅動的戰後劇情銜接——世界場景 `_apply_entry_state()` 依戰後 `GameState.encounter` 查這兩欄，
取代原本寫死的 `scene_id=="Cave"→demon_post`。目前 `prologue_demon` = `scripted_survive:3, story_cut:"demon_post"`
（小節1 熊必敗、小節6 necro 於 CH1-07/CH1-12 各自設定）。

**必敗戰演出（v6.3 新增）**：`scripted_hits[i]` 為第 i 次敵方行動造成的傷害，占我方 `maxhp` 的比例，必中、防禦時減半，取代傷害公式（仍受 hp 保底 1 限制，
所以 ≥1 等於打到剩 1）；超出陣列長度的行動照一般公式。`scripted_lines[i]` 為該次攻擊的畫面字幕，`open_msg` 為開場字幕。

**與 GDevelop 差異**：GDevelop 端 encounter 是固定編成、均勻隨機、無數量範圍與權重；此為遷移期刻意重構。
種子 JSON（`sync_content.py`）不含新結構，`region_generator._make_formations()` 已同步產出 v2 格式。

## F-12　固定成長與技能樹（Godot 端設計，非 GDevelop 抄錄；v6.0）

實作：`scripts/content/skill_tree.gd`（解鎖、升級、重置）、`scripts/battle/battle_state_machine.gd`（新招效果）。

**成長**：每升一級，主屬性加上 `party/<id>.tres` 的 `growth`，不再配點。幸運不隨等級成長。
`growth_early` 可以替前幾次升級改用別的值，只寫不同的屬性。某等級的主屬性＝`PartyMemberDef.attrs_at(lv)`，升級與讀檔都用它，
所以改了成長表，既有存檔讀取後就會換成新值。

| 角色 | 力量 | 敏捷 | 智力 |
|---|---|---|---|
| 路德 | +5 | +1 | +1 |
| 瑪琳 | +2 | +4 | +1 |

路德的力量起始為 6，前三次升級是 +2／+5／+6，之後每級 +5：

| 等級 | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| 力量 | 6 | 8 | 13 | 19 | 24 | 29 |

力量同時加 HP、物攻與物防，而傷害是直接減去物防，所以低等級時一次加太多會讓難度突然掉下來。

**技能點**：每升一級 1 點。學一招或升一級都花 1 點，主動技能最高 5 級（`skill_max_lv`）、被動技能最高 3 級（`SkillTree.PASSIVE_MAX`），威力沿用 F-5 的每級 +15%。

**技能樹**：每人三條路線，每條六層，每層一招；技能位置寫在 `SkillDef.tree`，格式 `{角色 id: [路線, 層]}`，都從 0 起算。

- 三條路線依序是攻擊、防禦、輔助，但每位角色的發展方向不同（`SkillTree.ROUTES`）。
- 同一條路線投滿 2／5／9／14／20 點，開放第 2～6 層。
- 第一條路線的第 1 層是起始技能，入隊就有 1 級；送的這一級不算投點。
- `kind` 留空＝效果還沒做：技能樹看得到、顯示「尚未開放」、不能學（`SkillDef.is_ready()`）。
- `tags` 是玩家看到的分類：單體、群體、控場、回復、增益、減益、防護、被動。含「被動」就是被動技能。
- 旅店可免費重置：技能回到入隊時的樣子，點數全退。

粗體＝已做好，其餘尚未開放。目前每條路線只有第 1、2 層可學。

| 角色 | 路線 | 第 1 層 | 第 2 層 | 第 3 層 | 第 4 層 | 第 5 層 | 第 6 層 |
|---|---|---|---|---|---|---|---|
| 路德 | 劍術 | **強力斬**（單體） | **旋風斬**（群體） | 破勢斬（單體・控場） | 乘勝追擊（被動） | 不顧一切（單體） | 秘劍・一閃（單體） |
| 路德 | 守護 | **架刃援護**（防護） | **回刃反擊**（防護・單體） | 衝我來（控場） | 咬牙撐住（被動） | 短時護域（防護・增益） | 不退之志（被動） |
| 路德 | 風之祈願 | **治癒之風**（回復） | **順風**（增益） | 淨化微風（回復） | 女神的回應（被動） | 和風（回復・群體） | 女神之風（回復・增益・群體） |
| 瑪琳 | 疾刃 | **疾風刺**（單體） | **連刺**（單體） | 裂傷（單體・減益） | 輕身（被動） | 落葉迴旋（群體） | 疾風亂舞（單體・群體） |
| 瑪琳 | 照應 | **治癒之風**（回復） | **牽引掩護**（防護） | 隨手包紮（回復） | 脫離反擊（被動） | 並肩（增益・群體） | 別逞強（回復） |
| 瑪琳 | 破綻 | **破綻標記**（單體・減益） | **葉影側斬**（單體） | 絆步（控場） | 看穿（被動） | 煙幕（減益・群體） | 致命一刺（單體） |

尚未開放的招式（效果為設計方向，數值未定）：

| 招式 | 預定效果 |
|---|---|
| 破勢斬 | 砍一劍並把目標的行動往後推，能打斷蓄力 |
| 乘勝追擊 | 打倒敵人後，自己的行動條立刻前進一半 |
| 不顧一切 | 打出極重的一劍，但下次行動前自己受到的傷害增加 |
| 秘劍・一閃 | 亞倫傳下的招式。無視防禦，對血量低於三成的敵人傷害加倍 |
| 衝我來 | 嘲諷全部敵人，讓牠們接下來都打自己 |
| 咬牙撐住 | 替隊友擋下攻擊時，受到的傷害再降低，並回復少量 MP |
| 短時護域 | 全隊受到的魔法傷害減半，持續三回合 |
| 不退之志 | 每場戰鬥一次，受到致命傷時留下 1 點血，並得到護盾 |
| 淨化微風 | 解除一位隊友的異常狀態。劇情中的黑咒印除外 |
| 女神的回應 | 隊友生命低於三成時，自己對他的治療效果提高 |
| 和風 | 恢復全隊的生命 |
| 女神之風 | 恢復全隊生命，並讓全隊加速 |
| 裂傷 | 割出傷口，目標每次行動都會流血扣血 |
| 輕身 | 打出會心時，自己的行動條往前進 |
| 落葉迴旋 | 對全部敵人各刺兩下，流血中的敵人受傷更重 |
| 疾風亂舞 | 連續刺出六下，每一下隨機挑選敵人 |
| 隨手包紮 | 替一位隊友止血，接下來三回合持續回復 |
| 脫離反擊 | 閃開攻擊後，立刻還手一次 |
| 並肩 | 全隊的閃避提高，持續三回合 |
| 別逞強 | 扶起一位倒下的隊友，並讓他閃開下一擊 |
| 絆步 | 絆住一個敵人，讓牠的行動變慢 |
| 看穿 | 攻擊有減益的敵人時，會心率提高 |
| 煙幕 | 全部敵人的命中下降，持續三回合 |
| 致命一刺 | 必定會心。目標身上每有一種減益，傷害再提高 |

**新招規則**（`skPow` 見 F-5；數值在 `skills/*.tres`）：

| `kind`／欄位 | 效果 |
|---|---|
| `cover` | 到自己下次行動前，替選定隊友承受敵人的單體攻擊，期間自己受到的單體傷害 ×`mult / skPow` |
| `counter` | 下次被敵人近身的單體攻擊打中，還手一次，傷害＝普攻 ×`mult × skPow`；還手後失效 |
| `haste` | 自己與選定隊友的行動條各加 `flat × skPow`，上限 100 |
| `evade` | 選定隊友必定閃開接下來的單體攻擊；次數見 `DamageCalc.evade_count()` |
| `hits` | 連續打幾下，每下各算一次傷害 |
| `mark` | 在目標身上留下破綻，下一次受到的傷害 ×(1 + `mark`)，用掉就消失 |
| `vs_mark` | 目標有破綻時，再加這個比例 |

全體攻擊不受援護、反擊與掩護影響。隊友同時有掩護與援護時，先用掩護閃開。

## 待確認事項

- ~~F-8 敵人技能傷害公式需要在實作 MOD-E 時回 `foeAct` 函式精確核對~~——**已於 v1.1 補齊**，見上方 F-8。
- WORLD/BATTLE 兩份 `derive()` 在 `critV` 是否取一位小數上不一致（見 F-1 註記），Godot 版統一用 WORLD
  版寫法（取一位小數），此為刻意修正技術債，不是誤譯——MOD-F 實作時若發現任何實測數值跟 GDevelop 版對不上，
  優先檢查是不是踩到這個已知差異點。
- ~~F-9 EXPSCALE 要不要搬進 CORE-2 轉存階段預先算好~~——**已無此問題**，F-9 於 v4.2 整條移除（見上方 F-9）。
- `pacing.tres` 在 F-9 移除後不再有任何數值作用（只剩節奏文件參考）；若要重新做「升級節奏控制」，
  應改為調整 `enemies/*.tres` 的 `exp` 與 F-2 `expNeed` 係數，不要再引入隱藏縮放係數。
