"""把 Codex 產的素材混成五款命中音效 → godot-project/assets/sfx/hit_*.mp3。
用法：python3 mix_hits.py（需要 numpy、ffmpeg）。只做疊層、濾波、飽和、修長度，不自己合成波形。"""
import subprocess, pathlib
import numpy as np
SR = 44100
D = pathlib.Path(__file__).parent
SFX = D.parents[3] / 'godot-project/assets/sfx'

def load(f, start=0.0):
    r = subprocess.run(['ffmpeg', '-v', 'error', '-i', str(f), '-ac', '2', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True, check=True)
    x = np.frombuffer(r.stdout, np.float32).reshape(-1, 2)[int(start * SR):]
    return x / abs(x).max()

def band(x, lo=0, hi=1e9):                     # 平緩的高低通
    q = np.fft.rfftfreq(len(x) * 2, 1 / SR)[:, None] + 1e-6
    g = 1 / np.sqrt(1 + (lo / q) ** 6) / np.sqrt(1 + (q / hi) ** 6)
    return np.fft.irfft(np.fft.rfft(x, len(x) * 2, axis=0) * g, axis=0)[:len(x)]

def drive(x, k):                               # 飽和：讓低頻長出 150～600 Hz 的泛音，平板喇叭才聽得到厚度
    return np.tanh(x * k) / np.tanh(k)

def mix(name, sec, *layers):                   # layers：(聲音, 音量)
    n = int(sec * SR); out = np.zeros((n, 2))
    for x, g in layers: out[:min(n, len(x))] += x[:n] * g
    out = band(out, 45)
    out = np.tanh(out / abs(out).max() * 2.0)
    out[:44] *= np.linspace(0, 1, 44)[:, None]
    f = int(sec * .4 * SR); out[-f:] *= np.linspace(1, 0, f)[:, None] ** 2
    out *= 10 ** (-1.5 / 20) / abs(out).max()
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '2', '-i', '-', '-b:a', '192k', str(SFX / f'hit_{name}.mp3')], input=out.astype(np.float32).tobytes(), check=True)

low, blunt = load(D / 'low_punch_b.wav'), load(D / 'hit_blunt_b.wav')
body = band(drive(blunt, 6), 140, 900)         # 「咚」的實體感
sword = band(load(SFX / 'att_sword.mp3', .18), 500)   # 專案原有的刀劍聲，只取砍中之後、去掉低頻

mix('slash', .50, (sword, 1.8), (low, .7), (body, .7))
mix('stab', .28, (load(D / 'hit_stab_b.wav'), 1.4), (load(D / 'hit_stab_a.wav'), .5), (low, .4))
mix('blunt', .34, (blunt, .8), (low, .5), (body, 1.3))
mix('heavy_sword', .85, (band(load(SFX / 'att_sword.mp3', .18), 700), 3.0), (band(load(SFX / 'att_sword_skill.mp3', .28), 1500), .8), (low, .9), (body, .8))
def dry(x, hold, fall):                        # 收成單聲道，hold 秒後每 fall 秒降 20 dB：去掉回音與空間感
    t = np.arange(len(x)) / SR
    return x.mean(1, keepdims=True).repeat(2, 1) * 10 ** (-np.maximum(t - hold, 0) / fall)[:, None]

# 木棒：club_hit_b 只有一下、最乾（a 在 35 ms 有第二下，聽起來像回音）；它的超低頻像岩石，濾掉後改墊 low_punch
club = dry(band(drive(load(D / 'club_hit_b.wav'), 2), 250), .02, .06)
mix('heavy_blunt', .28, (club / abs(club).max(), 1.0), (dry(low, .06, .12), .7), (dry(body, .05, .1), 1.0))
