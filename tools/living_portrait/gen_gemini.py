"""用 Gemini Nano Banana 3 產分層底圖：python3 tools/living_portrait/gen_gemini.py <id> [檔名…]
提示詞取自同資料夾 prompts.md；輸出到該角色的 live/gemini/（2K，每張約 0.05 美元）。
檔名 06_layers 是一次拆成多層的實驗，會存成 06_layers_0.png、_1.png…
金鑰：環境變數 GEMINI_API_KEY，或往上層找 .env。只用標準函式庫。"""
import base64, glob, importlib.util, json, os, re, sys, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
MODEL = "gemini-nano-banana-3"
LAYERS = ("把附上的立繪拆成 5 張同尺寸的 PNG 圖層，每個部位都留在原圖的精確像素位置與大小，不可移動、縮放、裁切、重畫："
          "第 0 層是純色 #00FFFF 背景；第 1 層是後腦的頭髮與披風；第 2 層是身體與衣服（被手臂、頭髮遮住的地方補畫完整，不含手臂）；"
          "第 3 層是頭（光頭、臉、五官）；第 4 層是瀏海、側髮與兩條手臂。第 1 到 4 層背景透明。")


def find_key():
    spec = importlib.util.spec_from_file_location("g", ROOT + "/.claude/skills/gen-art/gen_image.py")
    g = importlib.util.module_from_spec(spec); spec.loader.exec_module(g)
    return g.find_key()


def prompts(cid):
    s = open(HERE + "/prompts.md", encoding="utf-8").read()
    common = re.search(r"\*\*共通\*\*：(.+)", s)[1]
    desc = dict(re.findall(r"^\| `(\d\d_\w+)` \| (.+?) \|$", s, re.M))
    c = [x.strip() for x in re.search(r"^\|[^|]*`%s` \|(.+)\|$" % cid, s, re.M)[1].split("|")]
    extra = {"03_closed": "指定嘴型：" + c[0], "08_shut": "指定嘴型：" + c[0], "04_noarms": "還要移除：" + c[1], "05_under": "要移除的外層衣物：" + c[2]}
    note = "。補充（只看和這張有關的）：" + c[3] if c[3] else ""
    out = {k: f"{common}\n這次的修改：{v}。{extra.get(k, '')}{note}" for k, v in desc.items()}
    out["06_layers"] = LAYERS
    return out


def call(key, src, text, name, retry=True):
    img = base64.b64encode(open(src, "rb").read()).decode()
    body = {"model": MODEL, "input": [{"type": "image", "mime_type": "image/png", "data": img}, {"type": "text", "text": text}],
            "generation_config": {"thinking_level": "high"},
            "response_format": {"type": "image", "aspect_ratio": "3:4", "mime_type": "image/png", "image_size": "2K"}}
    req = urllib.request.Request("https://generativelanguage.googleapis.com/v1beta/interactions", json.dumps(body).encode(),
            {"x-goog-api-key": key, "Content-Type": "application/json", "Api-Revision": "2026-05-20"})
    try:
        d = json.load(urllib.request.urlopen(req, timeout=400))
    except urllib.error.HTTPError as e:
        if retry and e.code in (400, 500, 503): return call(key, src, text, name, False)   # 偶爾會誤報輸入過長
        return print(name, "HTTP", e.code, e.read()[:400].decode("utf-8", "replace"))
    except OSError as e:
        return print(name, "連線失敗", e)
    imgs = [base64.b64decode(c["data"]) for s in d.get("steps", []) if s.get("type") == "model_output"
            for c in s.get("content", []) if c.get("type") == "image"]
    for i, b in enumerate(imgs):
        open(f"{name}_{i}.png" if len(imgs) > 1 or name.endswith("layers") else name + ".png", "wb").write(b)
    print(os.path.basename(name), f"{len(imgs)} 張", d.get("usage", ""))


def main():
    cid, want = sys.argv[1], sys.argv[2:]
    live = glob.glob(f"{ROOT}/assets-source/role/*/{cid}/live")[0]
    p = prompts(cid); want = want or [k for k in p if k not in ("03_closed", "06_layers")]
    os.makedirs(live + "/gemini", exist_ok=True)
    key = find_key(); src = live + "/codex/00_input.png"
    base = {"05_under": "04_noarms", "08_shut": "07_eyes"}   # 以另一張產好的圖為底
    def run(k):
        b = f"{live}/gemini/{base.get(k)}.png"
        call(key, b if os.path.exists(b) else src, p[k], f"{live}/gemini/{k}")
    with ThreadPoolExecutor(5) as ex:
        list(ex.map(run, [k for k in want if k not in base])); list(ex.map(run, [k for k in want if k in base]))


if __name__ == "__main__": main()
