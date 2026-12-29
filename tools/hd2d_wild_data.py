"""野外與礦坑地圖的 3D 場景資料產生器（只用標準函式庫）。

用法：python3 tools/hd2d_wild_data.py [場景 id…]
讀 map-def.json 的 40x40 藍圖（terrain），加上本檔 PROPS 的地標，
產出 godot-project/scenes/world/hd2d_trial/maps/<場景 id>.json，由 wild_3d.gd 顯示。
改藍圖或地標後重跑，再跑 tests/check_wild_maps.gd 確認出入口都走得到。

地形字元：g 草地、d 路面（可走）；f 森林、^ 岩壁、~ 水（不可走）；B 橋（可走）。
"""
import json, math, random, re, sys
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'godot-project/scenes/world/hd2d_trial/maps'
DEF = json.load(open(ROOT / 'assets-source/map/map-def.json'))['regions']
N, E0, E1 = 40, -9, 49                      # 藍圖邊長、向外延伸的範圍
THEME = {'M2': 'mine', 'M3': 'forest', 'M4': 'depths', 'M5': 'road'}
CAVE = ('NMD', 'NME', 'NMF')                # 礦坑深處：沒有天光

# 會擋路的模型：半寬、半深（公尺）；沒列的不擋路
SIZE = {'boulder_0': (.5, .35), 'boulder_1': (.32, .26), 'boulder_2': (.75, .45), 'stump_0': (.28, .24), 'stump_1': (.22, .2),
        'log_0': (.85, .26), 'log_1': (.75, .22), 'menhir_0': (.34, .26), 'menhir_1': (.34, .26), 'menhir_2': (.34, .26),
        'waystone': (.45, .4), 'campfire': (.45, .4), 'fence_old_0': (.55, .12), 'fence_old_1': (.55, .12), 'mine_cart': (.5, .56),
        'mine_platform': (1.2, .85), 'mine_shed': (1.05, .75), 'ore_pile': (.5, .4), 'mine_lamp': (.12, .12), 'stalagmite_0': (.34, .26),
        'stalagmite_1': (.36, .22), 'crystal_blue': (.42, .34), 'crystal_dark': (.42, .34), 'dark_altar': (1.5, 1.4), 'old_tree': (.95, .7),
        'dead_0': (.25, .22), 'dead_1': (.25, .22), 'totem': (.3, .25), 'spikes': (.6, .2), 'tent': (1.0, .8), 'barricade': (2.1, .3), 'crates': (.45, .35), 'haystack_small_a': (.6, .6)}

# 地標：(模型, x, z[, 轉角度數[, 縮放]])。rail 以折線給點，自動鋪軌
PROPS = {
    'EFA': [('waystone', 5.2, 17.6, 0, .8), ('fence_old_0', 26.6, 26.6), ('fence_old_1', 27.9, 26.7), ('log_1', 24.4, 24.8, 20), ('stump_0', 23.2, 13.4), ('boulder_1', 13.4, 13.9), ('mushrooms', 14.0, 14.3), ('stump_1', 10.6, 28.6), ('menhir_1', 23.6, 5.6), ('menhir_0', 27.0, 6.2), ('ledge_1', 11.8, 11.75), ('ledge_2', 12.8, 11.7), ('ledge_0', 13.8, 11.8, 12), ('mushrooms', 17.6, 28.7)],
    'EFB': [('tuft1', 21.7, 6.3, 0, 1.15), ('tuft1', 23.5, 6.4, 0, 1.15), ('tuft1', 22.1, 5.9, 0, 1.15), ('tuft1', 23.0, 5.8, 0, 1.15), ('tuft1', 21.4, 7.0, 0, 1.15), ('tuft1', 23.9, 7.0, 0, 1.15), ('tuft1', 22.0, 7.2, 0, 1.15), ('tuft1', 23.3, 7.2, 0, 1.15), ('stump_0', 21.4, 8.6), ('log_0', 27.0, 15.6, 25), ('boulder_1', 12.8, 14.0), ('stump_1', 13.6, 26.6), ('mushrooms', 14.2, 26.9), ('fence_old_0', 32.4, 18.6), ('boulder_0', 19.0, 32.0, 0, .7)],
    'EFC': [('mushrooms', 18.6, 27.6), ('stump_1', 21.6, 11.3), ('boulder_1', 18.5, 29.4)],
    'EFD': [('old_tree', 32.9, 19.5, 0, .72), ('menhir_0', 13.0, 16.8), ('menhir_1', 26.6, 16.6), ('menhir_2', 19.8, 12.6), ('menhir_0', 14.2, 24.6), ('menhir_2', 26.0, 24.6), ('log_0', 28.8, 18.6, -25), ('stump_0', 12.0, 21.4), ('mushrooms', 29.9, 21.4), ('stump_1', 31.0, 21.6)],
    'EFE': [('waystone', 20.0, 20.0), ('boulder_1', 17.0, 16.5), ('log_1', 30.6, 17.7, -10), ('stump_0', 12.6, 17.8), ('fence_old_1', 7.2, 17.5), ('boulder_0', 24.6, 21.6, 0, .8), ('mushrooms', 16.5, 23.6)],
    'EFF': [('campfire', 20.4, 24.2), ('log_1', 18.0, 24.4, 80), ('log_0', 20.6, 22.2, 4), ('crates', 24.0, 21.6), ('tent', 15.8, 21.4, 12), ('stump_0', 22.9, 25.6), ('stump_1', 17.4, 10.6), ('mushrooms', 18.3, 29.4), ('boulder_1', 23.2, 18.2)],
    'EFG': [('fence_old_0', 9.4, 17.8), ('fence_old_1', 11.0, 17.9), ('fence_old_0', 27.4, 18.3), ('log_1', 32.4, 21.6, 15), ('stump_0', 15.6, 18.7), ('boulder_1', 5.4, 21.7)],
    'EFH': [('log_0', 17.7, 20.6, 60), ('stump_0', 23.6, 20.4), ('boulder_1', 17.6, 11.4), ('mushrooms', 21.6, 9.6), ('fence_old_1', 21.4, 27.6)],
    'EFI': [('old_tree', 19.9, 9.4), ('menhir_0', 14.4, 11.4), ('menhir_2', 25.4, 11.4), ('menhir_1', 16.6, 17.6), ('menhir_1', 23.2, 17.6), ('honeycomb', 20.9, 10.4), ('log_1', 11.0, 14.8, 10), ('stump_0', 28.0, 13.4), ('mushrooms', 21.8, 12.7), ('mushrooms', 17.6, 12.5)],
    'NMA': [('mine_platform', 14.4, 11.6), ('mine_shed', 24.4, 13.1), ('mine_cart', 12.0, 19.4, 80), ('ore_pile', 10.6, 21.4), ('mine_portal', 34.0, 18.2), ('rail', (34.0, 18.3), (33.8, 20.4), (31.0, 22.7), (26.0, 23.5), (20.0, 22.9), (14.6, 21.2), (11.2, 19.4)), ('mine_planks', 17.6, 26.0, 12), ('mine_tools', 27.0, 14.6), ('mine_planks', 22.0, 16.6, -70), ('mine_cart', 27.2, 23.5, 85), ('crates', 25.2, 25.4), ('stairs', 21.0, 28.4), ('ore_pile', 22.6, 14.0, 0, .7)],
    'NMB': [('mine_portal', 20.0, 3.2), ('rail', (20.0, 3.4), (20.0, 13.6), (20.6, 18.0), (23.4, 20.7), (28.0, 20.9), (39.6, 20.9)), ('mine_planks', 15.6, 21.6, 8), ('mine_tools', 11.4, 17.2), ('mine_planks', 24.0, 27.0, -30), ('mine_cart', 20.0, 13.8), ('strut_side', 36.4, 20.9), ('rail', (30.2, 27.2), (28.6, 25.0), (28.4, 22.6)), ('ore_pile', 14.4, 14.2), ('crates', 28.8, 15.8), ('stalagmite_0', 12.8, 24.4), ('mine_platform', 14.2, 28.6, 0, .9), ('strut', 5.5, 26.0, 0, 1.0)],
    'NMC': [('mine_portal', 20.4, 3.0), ('mine_platform', 26.2, 15.6), ('ore_pile', 24.0, 14.7), ('rail', (0.4, 20.7), (9.0, 20.7), (15.0, 21.2), (19.2, 19.0), (20.4, 14.6), (20.4, 3.3)), ('mine_planks', 24.6, 18.8, 20), ('mine_planks', 16.4, 27.4, -10), ('mine_tools', 26.6, 24.8), ('rail', (8.6, 26.0), (11.0, 28.4), (14.2, 29.6)), ('mine_cart', 11.6, 28.6, 60), ('crates', 12.6, 13.6), ('strut_side', 4.4, 20.4), ('bones', 30.6, 25.2), ('stalagmite_1', 31.0, 21.3), ('crystal_blue', 24.6, 28.4, 0, .7)],
    'NMD': [('mine_portal', 19.5, 7.4, 0, .85), ('mine_cart', 9.0, 14.8, 10), ('rail', (6.0, 25.6), (7.2, 28.2)), ('rail', (18.6, 39.4), (18.6, 30.0), (19.6, 25.0), (22.0, 20.6)), ('mine_planks', 23.4, 24.0, 14), ('mine_tools', 24.6, 19.2), ('mine_shed', 28.8, 11.8, 0, .85), ('strut_side', 36.6, 20.9), ('strut', 18.4, 36.0), ('stalagmite_0', 22.8, 15.2), ('bones', 17.0, 17.4), ('ore_pile', 7.0, 19.0), ('crystal_blue', 17.4, 22.4, 0, .9), ('crystal_blue', 36.6, 13.4, 0, .7), ('stalagmite_1', 12.6, 26.6)],
    'NME': [('strut_side', 3.8, 20.8), ('strut_side', 36.6, 20.8), ('strut', 20.0, 36.6), ('rail', (12.6, 11.4), (12.4, 14.4)), ('rail', (0.4, 19.6), (8.0, 19.6), (18.6, 19.4)), ('mine_cart', 17.6, 19.4, 90), ('mine_planks', 10.4, 22.0, 6), ('mine_tools', 5.8, 18.4), ('mine_cart', 12.5, 12.8), ('crystal_blue', 20.4, 7.4, 0, 1.1), ('crystal_dark', 26.6, 12.6, 0, .8), ('bones', 22.4, 25.4), ('stalagmite_0', 8.4, 23.2), ('crystal_blue', 11.6, 29.4, 0, .8), ('stalagmite_1', 32.6, 25.6), ('crystal_dark', 28.0, 28.6, 0, .9)],
    'NMF': [('dark_altar', 20.0, 9.4), ('ritual', 20.0, 14.4), ('rail', (0.4, 19.6), (7.0, 19.8), (11.4, 21.4)), ('mine_planks', 13.6, 23.0, 24), ('mine_tools', 6.8, 18.2), ('crystal_dark', 14.6, 9.0, 0, 1.3), ('crystal_dark', 25.8, 9.2, 0, 1.2), ('crystal_dark', 9.4, 14.6, 0, .9), ('crystal_dark', 31.6, 16.8, 0, 1.1), ('bones', 12.4, 13.4), ('bones', 27.6, 14.6), ('bones', 16.0, 27.0), ('crystal_blue', 9.2, 25.4), ('stalagmite_0', 30.2, 24.6), ('stalagmite_1', 12.4, 29.0), ('strut_side', 3.6, 21.0), ('mine_cart', 27.6, 27.6, 40)],
    'EFDA': [('menhir_1', 5.2, 18.4), ('menhir_0', 8.0, 21.8), ('dead_0', 27.0, 17.6)],
    'EFDB': [('dead_1', 18.0, 17.0), ('log_0', 24.0, 22.0, 15), ('mushrooms', 16.6, 21.6)],
    'EFDC': [('waystone', 20.0, 18.0, 0, .9), ('dead_0', 25.0, 17.6), ('stump_0', 15.0, 21.6)],
    'EFDD': [('boulder_2', 20.0, 21.6), ('mushrooms', 17.0, 19.0), ('log_1', 24.0, 19.0, 8)],
    'EFDE': [('menhir_2', 17.0, 17.6), ('menhir_0', 23.6, 17.4), ('dead_1', 14.0, 21.0)],
    'EFDF': [('menhir_0', 21.6, 15.0), ('menhir_1', 30.4, 15.2), ('menhir_2', 20.4, 25.0), ('menhir_0', 31.6, 24.6), ('crystal_blue', 26.0, 13.6, 0, .9), ('bones', 24.6, 18.0), ('bones', 28.4, 22.6), ('log_0', 29.6, 26.4, -10)],
    'EFDG': [('stump_1', 21.4, 21.4), ('mushrooms', 18.4, 36.6)],
    'EFDH': [('waystone', 19.4, 21.4, 0, .9), ('dead_0', 24.6, 21.2), ('stump_0', 15.0, 19.6)],
    'EFDI': [('campfire', 20.0, 18.0), ('log_1', 17.6, 18.4, 80), ('crates', 22.8, 17.6), ('bones', 21.6, 21.6)],
    'EFDJ': [('dead_1', 14.8, 17.0), ('spikes', 27.0, 20.0, 0), ('totem', 30.0, 19.6), ('mushrooms', 20.4, 21.2)],
    'EFDK': [('menhir_1', 16.0, 16.0), ('mushrooms', 18.0, 18.0), ('mushrooms', 22.6, 20.4), ('log_0', 24.0, 17.0, 12)],
    'EFDL': [('crystal_blue', 14.0, 18.0), ('menhir_0', 10.0, 18.0), ('menhir_2', 10.0, 23.0), ('dead_0', 18.0, 17.0)],
    'EFDM': [('totem', 18.6, 15.2), ('totem', 29.2, 15.0), ('tent', 24.4, 13.2), ('tent', 20.6, 14.2, 10, .85), ('campfire', 24.6, 18.4, 0, 1.2), ('spikes', 17.6, 24.4, 20), ('spikes', 29.4, 24.6, -20), ('crates', 28.4, 16.4), ('bones', 21.0, 21.6), ('bones', 27.0, 22.6), ('barricade', 34.5, 20.0, 90)],
    'EFDN': [('dead_1', 21.6, 17.0), ('boulder_1', 17.6, 21.0), ('mushrooms', 19.0, 24.0)],
    'NFRA': [('waystone', 21.4, 14.0, 0, .8), ('fence_old_0', 24.4, 9.0), ('fence_old_0', 25.5, 9.0), ('fence_old_1', 26.7, 9.1), ('log_1', 12.0, 26.4, 12), ('haystack_small_a', 30.0, 26.0), ('haystack_small_a', 31.4, 27.2, 40, .8)],
    'NFRB': [('waystone', 19.0, 11.4, 0, .8), ('fence_old_0', 9.4, 11.0), ('fence_old_1', 10.6, 11.0), ('stump_0', 25.4, 25.0), ('log_0', 12.0, 26.0, 18), ('campfire', 25.0, 19.0, 0, .9)],
}
# 寶箱、採集點、事件魔物的位置（與 painted/*.tscn 一致）
SPOTS = {'EFA': [(12.7, 12.5), (28.5, 20.5)], 'EFB': [(22.6, 6.5)], 'EFC': [(21.5, 6.5)], 'EFD': [(31.5, 20.5)], 'EFF': [(20.5, 29.5)], 'EFG': [(20.0, 22.1)],
         'EFH': [(23.5, 19.5)], 'EFI': [(20.0, 15.3)], 'NMA': [(28.5, 13.5)], 'NMC': [(10.5, 16.5), (31.5, 24.5)], 'NMD': [(29.5, 25.5)], 'NME': [(12.5, 11.5)], 'EFDM': [(27.5, 17.5)]}
TREES = {'forest': ('pine', 'pine', 'oak'), 'depths': ('pine', 'pine', 'pine', 'oak', 'dead'), 'road': ('oak', 'oak', 'pine')}
TUFTS = {'forest': ('tuft0', 'tuft0', 'tuft3', 'tuft4', 'tuft1', 'tuft5'), 'depths': ('tuft3', 'tuft3', 'tuft3', 'tuft4'), 'road': ('tuft0', 'tuft0', 'tuft1', 'tuft2', 'tuft4')}


def curve(pts):
    """折線轉成平滑曲線，每公尺取一點（鋪軌用）。"""
    P, fine = [pts[0], *pts, pts[-1]], []
    for a, b, c, d in zip(P, P[1:], P[2:], P[3:]):
        for k in range(40):
            t = k / 40; fine.append(tuple(.5 * (2 * b[i] + (c[i] - a[i]) * t + (2 * a[i] - 5 * b[i] + 4 * c[i] - d[i]) * t * t + (3 * b[i] - a[i] - 3 * c[i] + d[i]) * t ** 3) for i in (0, 1)))
    out = [fine[0]]
    for q in fine: out += [q] if math.dist(q, out[-1]) >= 1 else []
    return out


def roads_out(T, sid):
    """森林的出口在圖內 2～4 公尺處：把路接到出口，再往外鋪到圖外（只影響畫面，能走的範圍不變）。"""
    T = [list(r) for r in T]
    f = ROOT / f'godot-project/scenes/world/painted/{sid[:-1].lower()}_{sid[-1].lower()}.tscn'
    for m in re.finditer(r'position = Vector2\(([\d.]+), ([\d.]+)\)\nscript = [^\n]+\nto_scene', f.read_text()):
        x, z = (float(v) / 32 for v in m.groups())
        d, dx, dz = min((x, -1, 0), (N - x, 1, 0), (z, 0, -1), (N - z, 0, 1))
        a = round(z if dx else x)
        pair = lambda k: [(k, a - 1), (k, a)] if dx else [(a - 1, k), (a, k)]
        k = int(x if dx else z); step = dx or dz
        for i in range(k, N if step > 0 else -1, step):
            for c, r in pair(i): T[r][c] = 'd'
        for i in range(k - step, k - 9 * step, -step):
            if any(T[r][c] == 'd' for c, r in pair(i)): break
            for c, r in pair(i): T[r][c] = 'd' if T[r][c] == 'g' else T[r][c]
    return [''.join(r) for r in T]


def build(region, key, sid):
    T0, theme = DEF[region]['maps'][key]['terrain'], THEME[region]
    T = roads_out(T0, sid) if theme == 'forest' else T0
    R = random.Random(sid)
    at = lambda x, z: T[min(N - 1, max(0, z))][min(N - 1, max(0, x))]
    walk = lambda x, z: at(x, z) in 'gdB'
    # 與可走區的距離（含延伸範圍）
    far, q = {}, deque()
    for z in range(E0, E1):
        for x in range(E0, E1):
            if walk(x, z): far[x, z] = 0; q.append((x, z))
    while q:
        x, z = q.popleft()
        for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            c = (x + a, z + b)
            if E0 <= c[0] < E1 and E0 <= c[1] < E1 and c not in far: far[c] = far[x, z] + 1; q.append(c)
    # 往北數幾格會遇到路：擋在鏡頭與路之間的東西要壓低
    def behind(x, z, n=7):
        for k in range(1, n + 1):
            if any(walk(x + a, z - k) for a in (-1, 0, 1)): return k
        return 99
    # 往左右數幾格是路：樹冠不蓋住路
    def beside(x, z, n=3):
        for k in range(1, n + 1):
            if any(walk(x + a, z + b) for a in (-k, k) for b in (-1, 0)): return k
        return n + 1
    grid = [[R.random() for _ in range(20)] for _ in range(20)]
    def noise(x, z, s=5.0):
        x, z = (x - E0) / s, (z - E0) / s; i, j = int(x), int(z); f, g = x - i, z - j
        return (grid[j][i] * (1 - f) + grid[j][i + 1] * f) * (1 - g) + (grid[j + 1][i] * (1 - f) + grid[j + 1][i + 1] * f) * g
    # 小塊不可走區（路中央的障礙）改放石頭、樹樁
    small, seen = set(), set()
    for z in range(N):
        for x in range(N):
            if walk(x, z) or (x, z) in seen: continue
            comp, st = [], [(x, z)]; seen.add((x, z))
            while st:
                c = st.pop(); comp.append(c)
                for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    d = (c[0] + a, c[1] + b)
                    if 0 <= d[0] < N and 0 <= d[1] < N and d not in seen and not walk(*d): seen.add(d); st.append(d)
            if len(comp) <= 9 and at(x, z) != '~': small.update(comp)
    # 高低差：路北側與兩側的林地墊高成石壁
    level = {}
    for (x, z), d in far.items():
        up = theme in ('forest', 'depths') and at(x, z) == 'f' and d > 0 and (x, z) not in small and behind(x, z) == 99 and noise(x, z) > .30
        level[x, z] = (2 if d >= 4 and noise(x + 3, z + 7) > .52 and behind(x, z, 10) == 99 else 1) if up else 0
    for _ in range(3):
        for c, v in list(level.items()):
            nb = [level.get((c[0] + a, c[1] + b), v) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            if v and sum(n >= v for n in nb) < 3: level[c] = v - 1
    H = lambda x, z: level.get((math.floor(x), math.floor(z)), 0)
    S = {}                                   # 模型 -> [[x, y, z, 轉角, 橫縮放, 高縮放, 明暗]]
    put = lambda m, x, z, r=0.0, s=1.0, h=None, t=1.0, y=None: S.setdefault(m, []).append([round(v, 3) for v in (x, H(x, z) if y is None else y, z, r, s, s if h is None else h, t)])
    marks = PROPS.get(sid, [])
    spots = SPOTS.get(sid, [])               # 寶箱、採集點、事件魔物：周圍留空
    clear = [(p[1], p[2]) for p in marks if p[0] not in ('rail', 'ritual')] + [(x, z + b) for x, z in spots for b in (0, 1.3)] + [(x + a, z + 1.0) for x, z in spots for a in (-1.4, 1.4)]
    free = lambda x, z, r: all((x - a) ** 2 + (z - b) ** 2 > r * r for a, b in clear)
    # 石壁
    for (x, z), v in level.items():
        for a, b, rot in ((0, 1, 0), (1, 0, 90), (-1, 0, -90)):
            w = level.get((x + a, z + b), v)
            for y in range(w, v):
                cx, cz = x + .5 + a * .5, z + .5 + b * .5
                put(f'ledge_{R.randrange(4)}', cx, cz, math.radians(rot), 1.08, 1.0, R.uniform(.84, 1.06), y)
                if y == v - 1 and R.random() < .75: put(R.choice(TUFTS[theme]), cx + R.uniform(-.4, .4) * (a == 0) - a * .12, cz + R.uniform(-.4, .4) * (b == 0) - b * .12, 0, R.uniform(.7, 1.05), None, R.uniform(.7, 1), v - .02)
    solids, blocked = [], lambda x, z: T0[z][x] not in 'gdB'
    for z in range(N):
        x = 0
        while x < N:
            if not blocked(x, z): x += 1; continue
            s = x
            while x < N and blocked(x, z): x += 1
            solids.append([s, z, x, z + 1])
    lights, lit = [], []
    # 樹、灌木、岩柱
    for (x, z), d in sorted(far.items(), key=lambda c: (c[0][1], c[0][0])):
        k, c = behind(x, z), at(x, z)
        if d == 0:
            if theme == 'mine':
                if min(far.get((x + a, z + b), 1) for a in (-1, 0, 1) for b in (-1, 0, 1)) == 0 and any(far.get((x + a, z + b), 0) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))) and R.random() < .5:
                    put(R.choice(('rubble_0', 'rubble_1', 'pebble', 'pebble')), x + R.random(), z + R.random(), R.random() * 6.28, R.uniform(.35, .75), None, R.uniform(.6, .8)) if 0 <= x < N and 0 <= z < N else None
                elif 0 <= x < N and 0 <= z < N and noise(x + 5, z, 3.0) > .60 and R.random() < .55:   # 場中央的碎石堆
                    put(R.choice(('pebble', 'pebble', 'rubble_1')), x + R.random(), z + R.random(), R.random() * 6.28, R.uniform(.18, .42), None, R.uniform(.6, .85))
                continue
            edge = any(far.get((x + a, z + b), 0) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if c == 'g':
                for _ in range(3 if edge else R.choice((0, 1, 1, 2))): put(R.choice(TUFTS[theme]), x + R.random(), z + R.random(), 0, R.uniform(.5, .95), None, R.uniform(.72, 1))
                if edge and R.random() < .30: put('fern', x + R.random(), z + R.random(), 0, R.uniform(.5, .8), None, R.uniform(.75, 1))
            continue
        if d > 10: continue
        if c == '~': continue
        if (x, z) in small and theme != 'mine':
            if free(x + .5, z + .5, 1.3): put(R.choice(('boulder_0', 'boulder_1', 'stump_0', 'bush_0', 'bush_1', 'boulder_2')), x + .5, z + .6, R.uniform(-.4, .4), R.uniform(.8, 1.05), None, R.uniform(.85, 1.05))
            continue
        if c == '^':
            if theme == 'mine':
                n = 2 if d <= 3 else 1
                for i in range(n):
                    h = min(.55 + .30 * k, 2.4) if k < 9 else R.uniform(1.7, 2.6) + min(d, 5) * .30
                    if (x, z) in small: h = R.uniform(.5, 1.0)
                    h *= R.uniform(.72, 1.2); px, pz = x + (.27 + .5 * i if n == 2 else .5) + R.uniform(-.1, .1), z + R.uniform(.2, .8)
                    if free(px, pz, 1.1) or d > 2: put(f'cliff_{R.randrange(4)}', px, pz, R.random() * 6.28, 1.12 if n == 2 else 1.9, h, R.uniform(.70, 1.0))
            else:
                for i in range(2): put(f'cliff_{R.randrange(4)}', x + .25 + .5 * i + R.uniform(-.1, .1), z + R.uniform(.25, .75), R.random() * 6.28, 1.15, R.uniform(.8, 1.5) if k < 9 else R.uniform(1.1, 2.0), R.uniform(.92, 1.2))
            continue
        # 森林
        s = R.uniform(.86, 1.2) * (.30 + .085 * k if k < 8 else 1.0)
        px, pz = x + R.uniform(.15, .85), z + R.uniform(.25, .85)
        if not free(px, pz, 2.0): continue
        if k <= 3 or R.random() > (.62 if d <= 3 else .42):
            if d <= 3:
                for _ in range(2 if k < 99 else 1): put(R.choice(('bush_0', 'bush_1', 'fern', 'fern', 'boulder_1')), x + R.random(), z + R.random(), 0, R.uniform(.7, 1.15), None, R.uniform(.7, 1.0))
            continue
        kind = R.choice(TREES[theme])
        s = min(s, max(.42, (beside(x, z) - .15) / (1.9 if kind == 'oak' else 1.35)))
        t = R.uniform(.74, 1.02)
        put(f'{kind}_{R.randrange(2)}', px, pz, R.uniform(-3.14, 3.14) if kind != 'oak' else R.uniform(-.4, .4), s, s * R.uniform(.95, 1.15), t)
        if d <= 3 and R.random() < .5: put(R.choice(('fern', 'bush_0', 'bush_1')), x + R.random(), min(z + .95, pz + .4), 0, R.uniform(.7, 1.0), None, R.uniform(.7, 1.0))
    # 路北側的雜樹：開闊草原另外散種幾棵
    if theme == 'road':
        for p in DEF[region]['maps'][key].get('props', []):
            x, z = p['cell'][0] + .5, p['cell'][1] + .8
            put(f'oak_{R.randrange(2)}', x, z, R.uniform(-.4, .4), 1.05); solids.append([x - .3, z - .3, x + .3, z + .3])
    # 地標
    for p in marks:
        if p[0] == 'rail':
            pts = curve(p[1:])
            for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
                put('rail', (x0 + x1) / 2, (z0 + z1) / 2, math.atan2(x1 - x0, z1 - z0), 1.05)
            continue
        m, x, z, rot, s = (*p, *((0, 1.0)[len(p) - 3:]))
        if m in ('strut', 'strut_side'): put('mine_strut', x, z, math.pi / 2 if m == 'strut_side' else 0, 1.9 if m == 'strut' else 1.7, 1.25); continue
        if m == 'stairs':
            for i in range(17): put('step_slab', x, z + i * .5, math.pi * (i % 2), 1.0, 1.0, R.uniform(.7, .9))
            continue
        put(m, x, z, math.radians(rot), s)
        if m in ('campfire', 'crystal_blue', 'crystal_dark', 'dark_altar', 'honeycomb'): lights.append([x, {'campfire': .7, 'dark_altar': 1.8}.get(m, 1.0), z, {'campfire': 'fire', 'honeycomb': 'fire', 'crystal_blue': 'blue'}.get(m, 'dark')])
        if m in SIZE:
            w, h = SIZE[m]; a = abs(math.radians(rot)); w, h = abs(w * math.cos(a)) + abs(h * math.sin(a)), abs(h * math.cos(a)) + abs(w * math.sin(a))
            solids.append([round(v, 2) for v in (x - w * s, z - h * s, x + w * s, z + h * s)])
    # 礦坑燈：沿著路北側岩壁，每隔幾公尺一盞
    if theme == 'mine':
        for (x, z), d in sorted(far.items(), key=lambda c: (c[0][1], c[0][0])):
            if d == 0 and 1 <= x < N - 1 and 1 <= z < N and not walk(x, z - 1) and walk(x, z + 1) and all((x - a) ** 2 + (z - b) ** 2 > 52 for a, b in lit) and free(x + .5, z + .3, 1.6):
                lit.append((x, z)); put('mine_lamp', x + .4, z + .3); solids.append([x + .28, z + .18, x + .52, z + .42]); lights.append([x + .75, 1.35, z + .45, 'lamp'])
    ext = [''.join(str(level[x, z]) for x in range(E0, E1)) for z in range(E0, E1)]
    for m in S:                              # 草叢不穿過寶箱與採集物
        if m[:4] in ('tuft', 'fern'): S[m] = [e for e in S[m] if all((e[0] - a) ** 2 + (e[2] - b) ** 2 > .49 for a, b in spots)]
    json.dump({'theme': 'cave' if sid in CAVE else theme, 'terrain': T, 'level': ext, 'solids': [dict(zip('xzXZ', s)) for s in solids], 'lights': lights, 'scatter': S},
              open(OUT / f'{sid}.json', 'w'), ensure_ascii=False, separators=(',', ':'))
    print(sid, theme, 'trees', sum(len(v) for m, v in S.items() if m[:3] in ('pin', 'oak')), 'items', sum(map(len, S.values())), 'lights', len(lights))


OUT.mkdir(exist_ok=True)
for region in THEME:
    for key, m in DEF[region]['maps'].items():
        sid = DEF[region]['scene_prefix'] + key.upper()
        if 'terrain' in m and (sid in sys.argv[1:] or len(sys.argv) == 1) and (region != 'M5' or key in 'ab'): build(region, key, sid)
