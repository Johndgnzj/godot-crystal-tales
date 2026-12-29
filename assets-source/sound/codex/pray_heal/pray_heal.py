"""離線重製。保留 originals/ 內的 Sound 原音，依序使用 seed 122901～122903。"""
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

ROOT = Path(__file__).resolve().parent
SR = 44100
TAKES = [
    ("a", "music-2.8s-20271ad1c238.wav", 293.665, .32, .15),
    ("b", "music-3s-cd5846344d44.wav", 261.626, .105, .07),
    ("c", "music-2.1s-7950a2c11b62.wav", 262.5, .13, .21),
]


def render(seed, key, source, root, glass, warmth):
    rng = np.random.default_rng(seed)
    rate, raw = wavfile.read(ROOT / "originals" / source)
    x = signal.resample_poly(raw.astype(float), SR, rate, axis=0)
    x = signal.sosfiltfilt(signal.butter(2, 55, 'high', fs=SR, output='sos'), x, axis=0)
    if key == 'a':
        x[:, 1] *= -1
    x /= x.std(axis=0)
    x /= np.abs(x).max()
    start = max(0, np.argmax(np.abs(x).max(axis=1) > .04) - 220)
    x = np.pad(x[start:], ((0, start), (0, 0)))
    t = np.arange(len(x)) / SR
    duration = len(x) / SR
    chord = root * 2 ** (np.array([0, 4, 7, 12, 16]) / 12)

    def bell(at, freq, level, pan, decay):
        u = np.maximum(t - at, 0)
        phase = 2 * np.pi * freq * u
        tone = (np.sin(phase) + .38 * np.sin(1.0022 * phase)
                + .19 * np.sin(2.004 * phase) + .06 * np.sin(3.01 * phase))
        env = (1 - np.exp(-u / .007)) * np.exp(-u / decay)
        x[:] += (level * tone * env)[:, None] * np.sqrt([1 - pan, 1 + pan])

    for i, freq in enumerate(chord[:4]):
        bell(.006 + i * dict(a=.151, b=.205, c=.084)[key], freq * 2,
             glass * .81 ** i, -.32 + i * .22, duration * .15)
    for i, at in enumerate(np.linspace(.34, .74, 9) * duration):
        bell(at + rng.uniform(-.03, .03), rng.choice(chord) * 4,
             (.052 if key == 'c' else .031) * .88 ** i, rng.uniform(-.8, .8), .128)

    env = (1 - np.exp(-t / .11)) * np.exp(-3.6 * t / duration)
    for freq in chord[:3]:
        phase = 2 * np.pi * freq * t[:, None] * np.array([.998, 1.002])
        x += warmth * env[:, None] * (np.sin(phase) + .26 * np.sin(2 * phase))

    for ch in range(2):
        ir = rng.standard_normal(len(t)) * np.exp(-6 * t / duration)
        ir[t < .032] = 0
        ir = signal.lfilter([.3], [1, -.7], ir)
        wet = signal.fftconvolve(x[:, ch], ir)[:len(t)]
        x[:, ch] += .29 * wet * x[:, ch].std() / wet.std()
    x = signal.sosfiltfilt(signal.butter(3, 6800, fs=SR, output='sos'), x, axis=0)
    if key == "c":
        x = np.tanh(2.15 * x)
    fade = np.sin(np.pi / 2 * np.clip(np.minimum(t / .004, (t[-1] - t) / .55), 0, 1)) ** 2
    x -= np.average(x, axis=0, weights=fade)
    x *= fade[:, None]
    pcm = np.rint(x * (32768 * 10 ** (-3 / 20) / np.abs(x).max())).astype('<i2')
    # 分散 16-bit 量化後的殘差，讓各聲道樣本總和精確為零。
    for ch, residual in enumerate(pcm.sum(axis=0)):
        idx = rng.choice(np.flatnonzero(fade == 1), abs(residual), replace=False)
        pcm[idx, ch] -= np.sign(residual)
    path = ROOT / f'pray_heal_{key}.wav'
    wavfile.write(path, SR, pcm)
    verify(path)


def verify(path):
    rate, pcm = wavfile.read(path)
    assert rate == SR and pcm.dtype == np.int16 and pcm.shape[1] == 2
    assert 1.8 <= len(pcm) / SR <= 3 and not pcm.sum(axis=0).any()
    assert not pcm[[0, -1]].any()
    x = pcm / 32768.
    peak, rms = 20 * np.log10([np.abs(x).max(), np.sqrt(np.mean(x ** 2))])
    onset = np.flatnonzero(np.abs(x).max(axis=1) >= .01)[0] * 1000 / SR
    assert abs(peak + 3) < .01 and onset < 50
    print(path.name, f'{len(x)/SR:.3f}s peak={peak:.3f} RMS={rms:.2f} dBFS',
          f'onset={onset:.2f}ms', pcm[[0, -1]].tolist(), 'corr', np.corrcoef(x.T)[0, 1])


if __name__ == '__main__':
    for number, take in enumerate(TAKES, 122901):
        render(number, *take)
