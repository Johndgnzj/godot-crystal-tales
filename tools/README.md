# 開發工具集（tools/）

本機小工具，都是**純 Python 標準庫的網頁**，不裝任何套件。

## 啟動

```bash
./tools/start.sh        # 起 hub，自動開瀏覽器 → http://localhost:8800
```

hub 一個入口用漢堡選單整合下面四個網頁工具，同一視窗切換（不用開四次）。

## 各目錄

| 目錄 | 用途 | 單獨啟動（可選）|
|---|---|---|
| `hub/` | **統一入口**：漢堡選單整合下面四個工具（`start.sh` 起的就是它）| `python3 tools/hub/serve.py` → `:8800` |
| `map_editor/` | 地圖連通維護：regions/maps 連通、出入口、備註 → `map-def.json` | `python3 tools/map_editor/serve.py` → `:8770` |
| `role_slicer/` | 角色立繪切圖：去背＋框選，匯出 face/portrait/menuart 三張 | `python3 tools/role_slicer/serve.py` → `:8777` |
| `frame_aligner/` | Sprite 幀對齊：去背＋錨點對齊＋統一裁切，輸出多幀戰鬥呼吸圖（分離幀／幀條兩模式）| `python3 tools/frame_aligner/serve.py` → `:8779` |
| `stickman_animator/` | 火柴人骨架動畫：動作參考 | `python3 tools/stickman_animator/serve.py` → `:8778` |
| `codex/` | 設定集 codex（push 後 CI 自動發佈 GitHub Pages）| 見 [`codex/README.md`](codex/README.md) |
| `living_portrait/` | 對話立繪拆圖層與動作設定（流程見 `docs/pipeline/對話立繪分層流程.md`）| `cd tools/living_portrait && python3 tina.py && python3 rig.py` |
| `map_terrain_audit.py` | 比對手繪成圖與 map-def 地格，抓出「產圖沒照藍圖」的偏差（偏差要回寫 map-def，不可手刷碰撞）| `python3 tools/map_terrain_audit.py M1 town --out /tmp/a.png` |
| `blueprint_from_image.py` | **反向**：從已定稿的手繪成圖逆推 40×40 藍圖（藍圖機制之前產的圖用）。`--full-bleed` 另做滿版化（留白／邊界石牆填森林、走廊接到畫布邊緣並統一開口帶、走廊分泥徑核心＋草地邊緣）；預設只印統計，`--write` 才寫回 map-def | `python3 tools/blueprint_from_image.py M4 --all --full-bleed --preview /tmp/bp` |
| `githooks/` | git pre-commit hook | — |
| `compose_map_overviews.py` | 舊地圖總覽拼圖腳本（**已過時**）| — |

## 使用說明

各工具的操作說明**寫在工具網頁內**。地圖工具另有完整設計手冊：[`docs/pipeline/地圖製作流程.md`](../docs/pipeline/地圖製作流程.md)。
