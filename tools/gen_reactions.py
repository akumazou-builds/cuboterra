"""Regenera os Ogg de reação com Python, NumPy e FFmpeg. Créditos em LICENSES.txt."""
from pathlib import Path
import subprocess
import numpy as np

ROOT = Path(__file__).resolve().parents[1] / "assets/audio"
RATE = 24000
FF = ["ffmpeg", "-loglevel", "error"]
PCM = ["-f", "f32le", "-ar", str(RATE), "-ac", "1"]
rng = np.random.default_rng(121126)


def save(name, y):
    t = np.arange(len(y)) / RATE
    # Ataque curto sem estalo, queda suave e limite de pico antes do Vorbis.
    y *= np.minimum(t / .005, 1) * np.minimum((t[-1] - t) / .09, 1) ** 2
    y = np.tanh(y * (.145 / np.sqrt(np.mean(y*y))))
    y *= min(1, .73 / np.max(np.abs(y)))
    subprocess.run(FF + ["-y"] + PCM + ["-i", "-", "-c:a", "libvorbis", "-q:a", "5",
                   str(ROOT / f"hurt_{name}.ogg")], input=y.astype("<f4").tobytes(), check=True)


def cry(name, source, onset, duration, pitch):
    raw = subprocess.check_output(FF + ["-i", str(ROOT / (source + ".ogg"))] + PCM + ["-"])
    samples = np.frombuffer(raw, "<f4")
    u = np.linspace(0, 1, int(RATE * duration))
    speed = pitch * np.interp(u, [0, .14, .45, 1], [.94, 1.14, 1.04, .78])
    index = onset * RATE + np.cumsum(speed)
    assert index[-1] < len(samples)
    save(name, np.interp(index, np.arange(len(samples)), samples) * (1 - .44 * u))


def synth(name, seconds, contour, noise):
    t = np.arange(int(seconds * RATE)) / RATE
    u = t / seconds
    hz = np.interp(u, [0, .18, .48, 1], contour) * (1 + .035*np.sin(82*t))
    phase = np.cumsum(hz) * (2*np.pi/RATE)
    voice = np.sin(phase) + .42*np.sin(2*phase) + .2*np.sin(3*phase)
    grain = np.convolve(rng.normal(size=len(t)), np.ones(6)/6, mode="same")
    save(name, (voice + grain*noise) * np.exp(-1.9*u))


if __name__ == "__main__":
    cry("cow", "cattle_01", 1.04, .68, 1.18)
    cry("ox", "cattle_06", 1.32, .71, .89)
    cry("horse", "horse_select1", .48, .54, 1.09)
    cry("sheep", "sheep_11", .16, .53, 1.20)
    cry("ness", "ness_call", .84, .76, .96)
    cry("bee", "bee", .18, .32, 1.48)
    synth("rabbit", .24, [1050, 1570, 1380, 820], .16)
    synth("deer", .44, [340, 570, 405, 220], .95)
    synth("snow", .31, [175, 95, 75, 52], 5.4)
