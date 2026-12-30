"""Gera a mesma festa da praça para Godot e Three.js. Arte e som originais."""
import json
import math
import random
import struct
import wave
from pathlib import Path

root = Path(__file__).resolve().parents[1]
assets = root / "assets"
pages = json.loads((assets / "living/descent.json").read_text(encoding="utf8"))["pages"]
inks = [p["tint"] for p in pages]
bronze, copper, gold, light, jade = "542e2a", "b35832", "f6a744", "fff5ad", "309284"


def box(x, y, z, w, h, d, ink):
    return [round(x, 4), round(y, 4), round(z, 4), w, h, d, 0, "#" + ink]


def band(y, width, height, ink):
    return box(0, y, 0, width, height, width, ink)


def frame(x):
    return round(.84 * (x / 5.6) ** 2, 4)


# Duas travessas de cobre entre os beirais. Cada elo tem um rebite.
chain = []
for i in range(-22, 23):
    x = i * .25
    y = frame(x)
    chain.append(box(x, y, 0, .27, .12, .12, bronze))
    chain.append(box(x, y + .035, 0, .26, .055, .14, gold if i % 5 == 0 else copper))
    if i % 5 == 0:
        chain.append(box(x, y, 0, .11, .2, .18, gold))
lamps = []
for i, x in enumerate([-4.35, -3, -1.65, 1.65, 3, 4.35]):
    tint = inks[i]
    parts = [
        band(-.13, .075, .28, bronze), band(-.27, .24, .12, gold),
        band(-.38, .48, .12, jade), band(-.47, .64, .09, bronze),
        band(-.535, .56, .05, gold), band(-.84, .48, .58, tint),
        band(-.85, .51, .16, light), band(-1.15, .59, .09, bronze),
        band(-1.23, .39, .09, gold), band(-1.34, .085, .16, copper),
        band(-1.44, .15, .17, tint)
    ]
    for u in [-.24, .24]:
        for v in [-.24, .24]:
            parts.append(box(u, -.84, v, .055, .61, .055, copper))
    lamps.append([[x, frame(x), 0], parts])

bell = [band(-.1, .16, .21, bronze), band(-.23, .47, .16, gold),
        band(-.36, .78, .13, jade), band(-.5, 1.03, .15, bronze),
        band(-.59, 1.09, .08, light), band(-.84, 1.06, .43, gold),
        band(-1.08, 1.19, .13, copper), band(-1.17, 1.33, .09, gold),
        band(-1.27, 1.49, .14, light), band(-1.38, 1.56, .11, copper),
        band(-1.46, 1.36, .06, bronze), band(-1.59, .12, .22, bronze),
        band(-1.76, .32, .24, gold), band(-1.91, .16, .1, light)]
for s in [-1, 1]:
    for w, d in [(.51, .17), (.17, .51)]:
        bell.append(box(0, -.84, .55*s, w, d, .055, jade))
        bell.append(box(.55*s, -.84, 0, .055, d, w, jade))
    bell.append(box(0, -.84, .59*s, .16, .16, .08, light))
    bell.append(box(.59*s, -.84, 0, .08, .16, .16, light))

# Sete foguetes de fagulhas. Mesmos vetores de velocidade nas duas edições.
rng = random.Random(121126)
sparks = []
for i, x in enumerate([-7, -5, -2.6, 2.6, 5, 7, 0]):
    for k in range(20):
        angle = math.tau * k / 20
        radius = rng.uniform(2.7, 4.6)
        sparks.append([round(i * .28, 3), x, 2.7 + (i % 3) * 1.35 + (3 if i == 6 else 0),
                       round(math.cos(angle) * radius, 3), round(math.sin(angle) * radius, 3),
                       round(rng.uniform(-2.3, 2.3), 3), "#" + (inks[i] if k % 3 else light)])
data = dict(at=[8.5, 69.85, 31.5], chain=chain, lamps=lamps, bell=bell, sparks=sparks, duration=4.5)
(assets / "living/vigil.json").write_text(json.dumps(data, separators=(",", ":")) + "\n", encoding="utf8")

# Uma batida de bronze, com parciais inarmônicos e ruído do badalo. Sem samples.
rate = 24000
clip = bytearray()
for n in range(rate * 3):
    t = n / rate
    noise = rng.uniform(-1, 1) * .15 * math.exp(-90 * t)
    body = sum(a * math.sin(math.tau * hz * t) * math.exp(-decay * t) for hz, a, decay in [
        (196, .23, 1.65), (197.4, .13, 1.55), (393, .24, 2.1), (472, .13, 2.6),
        (589, .11, 3.7), (788, .08, 4.2), (1118, .065, 6.4), (1754, .06, 8.6)])
    gain = min(1, 700 * t, (3 - t) * 8)
    clip.extend(struct.pack("<h", round(28000 * (noise + body) * gain)))
with wave.open(str(assets / "audio/brisa/vigil.wav"), "wb") as out:
    out.setparams((1, 2, rate, 0, "NONE", ""))
    out.writeframes(clip)
