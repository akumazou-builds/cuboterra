#!/usr/bin/env python3
"""Gera os assets 100% originais do Cuboterra (texturas, ícones, efeitos sonoros).
Saídas:
  assets/textures/atlas.png            (referência / edição)
  scripts/voxel/atlas_data.gd          (PNG em base64, embutido -> sem dependência do importador)
  scripts/audio/sfx_data.gd            (PCM 8 bits em base64)
Uso: python3 tools/gen_assets.py
O áudio gravado é carregado à parte de assets/audio/."""
import base64, io, math, os, random
import numpy as np
from materials import canopy_mask, master_atlas, reduce_art
from workshop import style
from pantry import polish
from familiars import egg, SHELLS
from PIL import Image
import subprocess, tempfile
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# ---------------------------------------------------------------- tiles (iguais a texture_atlas.gd)
T = dict(
 GRASS_TOP=0, GRASS_SIDE=1, DIRT=2, STONE=3, SAND=4, GRAVEL=5, SNOW=6, SNOW_SIDE=7,
 SANDSTONE_TOP=8, SANDSTONE_SIDE=9, COAL_ORE=10, IRON_ORE=11, GOLD_ORE=12, DIAMOND_ORE=13,
 COPPER_ORE=14, OAK_LOG_SIDE=15, OAK_LOG_TOP=16, PINE_LOG_SIDE=17, PINE_LOG_TOP=18, PLANKS=19,
 LEAVES=20, LEAVES_PINE=21, POLISHED=22, BRICKS=23, GLASS=24, WOOD_BLOCK=25, SAND_BLOCK=26,
 WATER=27, TORCH=28, BENCH_TOP=29, BENCH_SIDE=30, FURNACE_TOP=31, FURNACE_SIDE=32,
 CHEST_TOP=33, CHEST_SIDE=34, BEDROCK=35, FLOWER_RED=36, FLOWER_YELLOW=37, TALL_GRASS=38,
 DEAD_BUSH=39, BERRY_BUSH=40, DEBORITE_ORE=41, PLATINUM_ORE=42, MYCELIUM=43,
 MUSHROOM_RED=44, MUSHROOM_BROWN=45, MUSHROOM_STEM=46, MUSHROOM_CAP=47,
 STICK=48, COAL=49, IRON_INGOT=50, GOLD_INGOT=51, COPPER_INGOT=52, DIAMOND=53, BRICK=54,
 APPLE=55, RAW_MEAT=56, COOKED_MEAT=57, BERRIES=58,
 PICK_WOOD=59, PICK_STONE=60, PICK_IRON=61, AXE_WOOD=62, AXE_STONE=63, AXE_IRON=64,
 SHOVEL_WOOD=65, SHOVEL_STONE=66, SHOVEL_IRON=67, SWORD_WOOD=68, SWORD_STONE=69, SWORD_IRON=70, DEBORITE=71, PLATINUM_INGOT=72, WOOL=73,
 HEART_FULL=80, HEART_HALF=81, HEART_EMPTY=82, FOOD_FULL=83, FOOD_HALF=84, FOOD_EMPTY=85, BUBBLE=86,
 MOB_FACE=96, MOB_SKIN=97, MOB_COAT=98, MOB_CLOTH=99, MOB_BOOT=100, MOB_COAT_FRONT=101,
 PLAYER_FACE=112, PLAYER_SKIN=113, PLAYER_JACKET=114, PLAYER_JACKET_FRONT=115, PLAYER_DENIM=116,
 PLAYER_BOOT=117, PLAYER_HAIR=118, LONG_GRASS=119, LONG_GRASS_TOP=120, TULAMEENITE=121,
)

class C:
    """Tela de 16x16 RGBA (float 0..1)."""
    def __init__(self):
        self.a = np.zeros((16, 16, 4), np.float32)
    def set(self, x, y, c, a=1.0):
        x = int(x); y = int(y)
        if 0 <= x < 16 and 0 <= y < 16:
            self.a[y, x, :3] = c[:3]; self.a[y, x, 3] = a
    def alpha(self, x, y):
        return self.a[y, x, 3] if (0 <= x < 16 and 0 <= y < 16) else 0.0
    def rect(self, x0, y0, x1, y1, c, a=1.0):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.set(x, y, c, a)
    def line(self, x0, y0, x1, y1, c, a=1.0):
        x0, y0, x1, y1 = int(x0), int(y0), int(x1), int(y1)
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx = 1 if x0 < x1 else -1; sy = 1 if y0 < y1 else -1
        err = dx + dy
        while True:
            self.set(x0, y0, c, a)
            if x0 == x1 and y0 == y1: break
            e2 = 2 * err
            if e2 >= dy: err += dy; x0 += sx
            if e2 <= dx: err += dx; y0 += sy
    def disc(self, cx, cy, r, c, a=1.0):
        for y in range(16):
            for x in range(16):
                if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                    self.set(x, y, c, a)
    def poly(self, pts, c, a=1.0):
        n = len(pts)
        for y in range(16):
            for x in range(16):
                px, py = x + 0.5, y + 0.5
                inside = False
                j = n - 1
                for i in range(n):
                    xi, yi = pts[i]; xj, yj = pts[j]
                    if ((yi > py) != (yj > py)) and (px < (xj - xi) * (py - yi) / (yj - yi + 1e-9) + xi):
                        inside = not inside
                    j = i
                if inside: self.set(x, y, c, a)

def shade(c, f):
    return tuple(min(1.0, max(0.0, v * f)) for v in c)

def noisy(cv, base, amt, seed, cluster=0.5):
    r = random.Random(seed)
    cl = [[r.random() for _ in range(8)] for _ in range(8)]
    for y in range(16):
        for x in range(16):
            n = (1 - cluster) * r.random() + cluster * cl[y // 2][x // 2]
            cv.set(x, y, shade(base, 1 + (n - 0.5) * amt))

# ---------------------------------------------------------------- blocos
def dirt(seed=2):
    c = C(); noisy(c, (0.47, 0.33, 0.21), 0.32, seed)
    r = random.Random(seed * 7)
    for _ in range(9): c.set(r.randrange(16), r.randrange(16), (0.36, 0.25, 0.16))
    for _ in range(7): c.set(r.randrange(16), r.randrange(16), (0.58, 0.43, 0.29))
    return c

def grass_top():
    c = C(); noisy(c, (0.36, 0.62, 0.22), 0.30, 1)
    r = random.Random(11)
    for _ in range(14): c.set(r.randrange(16), r.randrange(16), (0.27, 0.5, 0.16))
    for _ in range(10): c.set(r.randrange(16), r.randrange(16), (0.47, 0.74, 0.3))
    return c

def grass_side():
    c = dirt(3); r = random.Random(5)
    for x in range(16):
        d = 3 + r.randrange(3)
        for y in range(d):
            c.set(x, y, shade((0.36, 0.62, 0.22), 0.85 + 0.3 * r.random()))
        c.set(x, d - 1, shade((0.28, 0.5, 0.17), 0.9 + 0.2 * r.random()))
    return c

def snow_side():
    c = dirt(8); r = random.Random(9)
    for x in range(16):
        d = 3 + r.randrange(3)
        for y in range(d):
            c.set(x, y, shade((0.94, 0.97, 0.99), 0.96 + 0.08 * r.random()))
        c.set(x, d - 1, (0.82, 0.9, 0.96))
    return c

def stone(seed=4):
    c = C(); noisy(c, (0.5, 0.5, 0.52), 0.24, seed, 0.6)
    r = random.Random(seed * 13)
    for _ in range(3):
        x = r.randrange(2, 11); y = r.randrange(2, 13)
        for k in range(r.randrange(3, 6)):
            c.set(x + k, y + (k % 2), (0.38, 0.38, 0.4))
    return c

def sand():
    c = C(); noisy(c, (0.85, 0.79, 0.54), 0.14, 12, 0.3)
    r = random.Random(13)
    for _ in range(12): c.set(r.randrange(16), r.randrange(16), (0.77, 0.7, 0.46))
    return c

def gravel():
    c = C(); noisy(c, (0.55, 0.52, 0.5), 0.2, 14, 0.2)
    r = random.Random(15)
    pal = [(0.44, 0.42, 0.41), (0.63, 0.61, 0.59), (0.5, 0.47, 0.45), (0.38, 0.36, 0.35)]
    for _ in range(16):
        x = r.randrange(15); y = r.randrange(15); col = r.choice(pal)
        for dx, dy in [(0, 0), (1, 0), (0, 1)] + ([(1, 1)] if r.random() < 0.5 else []):
            c.set(x + dx, y + dy, shade(col, 0.92 + 0.16 * r.random()))
    return c

def snow():
    c = C(); noisy(c, (0.94, 0.97, 0.99), 0.07, 16, 0.4)
    r = random.Random(17)
    for _ in range(10): c.set(r.randrange(16), r.randrange(16), (0.84, 0.91, 0.97))
    return c

def sandstone_top():
    c = C(); noisy(c, (0.82, 0.74, 0.5), 0.14, 18, 0.4)
    return c

def sandstone_side():
    c = C(); noisy(c, (0.84, 0.76, 0.52), 0.12, 19, 0.3)
    for x in range(16):
        c.set(x, 1, (0.9, 0.83, 0.6)); c.set(x, 5, (0.72, 0.63, 0.42)); c.set(x, 6, (0.76, 0.67, 0.45))
        c.set(x, 11, (0.72, 0.63, 0.42)); c.set(x, 12, (0.78, 0.7, 0.47))
    return c

def ore(col, seed, hi=None):
    c = stone(4); r = random.Random(seed)
    for _ in range(5):
        x = r.randrange(1, 14); y = r.randrange(1, 14)
        cells = [(0, 0), (1, 0), (0, 1), (1, 1)] if r.random() < 0.7 else [(0, 0), (1, 0), (0, 1)]
        for dx, dy in cells:
            c.set(x + dx, y + dy, shade(col, 0.85 + 0.3 * r.random()))
        if hi: c.set(x, y, hi)
    return c

def log_side(base, seed):
    c = C(); r = random.Random(seed)
    col = [0.8 + 0.35 * r.random() for _ in range(16)]
    for y in range(16):
        for x in range(16):
            c.set(x, y, shade(base, col[x] * (0.93 + 0.14 * r.random())))
    for _ in range(6):
        x = r.randrange(16); y = r.randrange(14)
        c.set(x, y, shade(base, 0.6)); c.set(x, y + 1, shade(base, 0.6))
    return c

def log_top(bark, ra, rb, seed):
    c = C(); r = random.Random(seed)
    for y in range(16):
        for x in range(16):
            d = max(abs(x - 7.5), abs(y - 7.5))
            col = bark if d > 6.5 else (ra if int(d) % 2 == 0 else rb)
            c.set(x, y, shade(col, 0.95 + 0.1 * r.random()))
    return c

def planks(base=(0.72, 0.56, 0.33), seed=19):
    c = C(); noisy(c, base, 0.14, seed, 0.3)
    for y in (3, 7, 11, 15):
        for x in range(16): c.set(x, y, shade(base, 0.72))
    for row, x in {0: 5, 1: 11, 2: 3, 3: 9}.items():
        for y in range(row * 4, row * 4 + 3): c.set(x, y, shade(base, 0.8))
    return c

def leaves(base, seed):
    c = C(); noisy(c, base, 0.7, seed, 0.55)
    r = random.Random(seed * 3)
    for _ in range(18): c.set(r.randrange(16), r.randrange(16), shade(base, 0.62))
    for _ in range(10): c.set(r.randrange(16), r.randrange(16), shade(base, 1.3))
    return c

def polished():
    c = C(); noisy(c, (0.62, 0.62, 0.65), 0.07, 22, 0.2)
    for i in range(16):
        c.set(i, 0, (0.78, 0.78, 0.8)); c.set(0, i, (0.78, 0.78, 0.8))
        c.set(i, 15, (0.46, 0.46, 0.49)); c.set(15, i, (0.46, 0.46, 0.49))
    for i in range(1, 15):
        c.set(i, 8, (0.55, 0.55, 0.58)); c.set(8, i, (0.55, 0.55, 0.58))
    return c

def bricks():
    c = C(); r = random.Random(23)
    for y in range(16):
        for x in range(16):
            off = 0 if (y // 4) % 2 == 0 else 4
            if y % 4 == 3 or (x + off) % 8 == 0:
                c.set(x, y, shade((0.72, 0.7, 0.66), 0.92 + 0.12 * r.random()))
            else:
                c.set(x, y, shade((0.62, 0.27, 0.2), 0.85 + 0.3 * r.random()))
    return c

def glass():
    c = C()
    for y in range(16):
        for x in range(16):
            if x in (0, 15) or y in (0, 15): c.set(x, y, (0.78, 0.93, 0.97), 0.8)
            else: c.set(x, y, (0.7, 0.88, 0.95), 0.10)
    for (x, y) in [(3, 3), (4, 4), (5, 5), (3, 5), (4, 6), (11, 10), (10, 11), (12, 9)]:
        c.set(x, y, (1, 1, 1), 0.75)
    return c

def wood_block():
    base = (0.45, 0.3, 0.17)
    c = C(); noisy(c, base, 0.16, 25, 0.3)
    for y in range(16):
        for x in (3, 7, 11, 15): c.set(x, y, shade(base, 0.7))
    for x in range(16):
        c.set(x, 0, shade(base, 1.25)); c.set(x, 15, shade(base, 0.6))
    return c

def sand_block():
    base = (0.86, 0.78, 0.52)
    c = C(); noisy(c, base, 0.1, 26, 0.3)
    for i in range(16):
        c.set(i, 7, shade(base, 0.8)); c.set(i, 15, shade(base, 0.8))
        c.set(7 if i < 8 else 3, i if i < 8 else i, shade(base, 0.8))
    for y in range(8, 16): c.set(3, y, shade(base, 0.8)); c.set(7, y, base)
    return c

def water():
    c = C(); noisy(c, (0.16, 0.37, 0.82), 0.12, 27, 0.5)
    r = random.Random(28)
    for _ in range(7):
        x = r.randrange(0, 12); y = r.randrange(16)
        for k in range(4): c.set(x + k, y, (0.32, 0.52, 0.92))
    return c

def torch():
    c = C()
    for y in range(6, 16):
        c.set(7, y, (0.5, 0.34, 0.17)); c.set(8, y, (0.38, 0.25, 0.12))
    c.set(7, 5, (0.5, 0.34, 0.17)); c.set(8, 5, (0.38, 0.25, 0.12))
    c.set(7, 4, (1.0, 0.85, 0.25)); c.set(8, 4, (1.0, 0.75, 0.2))
    c.set(7, 3, (1.0, 0.6, 0.1)); c.set(8, 3, (1.0, 0.55, 0.1))
    c.set(7, 2, (1.0, 0.4, 0.05), 0.9)
    for (x, y) in [(6, 3), (9, 3), (6, 4), (9, 4), (7, 1), (8, 2)]:
        c.set(x, y, (1.0, 0.7, 0.2), 0.45)
    return c

def bench_top():
    base = (0.66, 0.5, 0.28)
    c = C(); noisy(c, base, 0.14, 29, 0.3)
    for i in range(16):
        for k in (0, 5, 10, 15):
            c.set(i, k, shade(base, 0.6)); c.set(k, i, shade(base, 0.6))
    return c

def bench_side():
    base = (0.62, 0.46, 0.26)
    c = C(); noisy(c, base, 0.14, 30, 0.3)
    c.rect(0, 0, 15, 3, (0.48, 0.34, 0.19))
    c.rect(2, 1, 5, 2, (0.62, 0.62, 0.66)); c.rect(4, 2, 4, 3, (0.36, 0.25, 0.12))
    c.line(8, 1, 13, 2, (0.75, 0.75, 0.78)); c.line(8, 2, 13, 2, (0.55, 0.55, 0.6))
    c.rect(0, 4, 1, 15, (0.4, 0.28, 0.15)); c.rect(14, 4, 15, 15, (0.4, 0.28, 0.15))
    c.rect(2, 12, 13, 12, (0.45, 0.32, 0.17))
    return c

def furnace_top():
    c = stone(31)
    c.rect(4, 4, 11, 11, (0.3, 0.3, 0.33)); c.rect(5, 5, 10, 10, (0.16, 0.15, 0.16))
    return c

def furnace_side():
    c = stone(32)
    c.rect(2, 3, 13, 3, (0.36, 0.36, 0.39))
    c.rect(3, 5, 12, 12, (0.1, 0.09, 0.09))
    c.rect(4, 10, 11, 12, (0.95, 0.45, 0.12)); c.rect(6, 9, 9, 9, (1.0, 0.7, 0.2))
    c.rect(3, 13, 12, 13, (0.34, 0.34, 0.37))
    return c

def chest_top():
    base = (0.55, 0.36, 0.17)
    c = C(); noisy(c, base, 0.14, 33, 0.3)
    for i in range(16):
        c.set(i, 0, shade(base, 0.55)); c.set(i, 15, shade(base, 0.55)); c.set(0, i, shade(base, 0.55)); c.set(15, i, shade(base, 0.55))
    for i in range(1, 15): c.set(i, 8, shade(base, 0.8))
    return c

def chest_side():
    base = (0.6, 0.4, 0.2)
    c = C(); noisy(c, base, 0.14, 34, 0.3)
    for i in range(16):
        c.set(i, 0, shade(base, 0.55)); c.set(i, 15, shade(base, 0.55)); c.set(0, i, shade(base, 0.55)); c.set(15, i, shade(base, 0.55))
        c.set(i, 6, shade(base, 0.62)); c.set(i, 7, shade(base, 0.7))
    c.rect(7, 5, 8, 9, (0.78, 0.78, 0.82)); c.set(7, 8, (0.2, 0.2, 0.24)); c.set(8, 8, (0.2, 0.2, 0.24))
    return c

def bedrock():
    c = C(); noisy(c, (0.26, 0.26, 0.28), 0.85, 35, 0.6)
    r = random.Random(36)
    for _ in range(14): c.set(r.randrange(16), r.randrange(16), (0.12, 0.12, 0.14))
    for _ in range(8): c.set(r.randrange(16), r.randrange(16), (0.42, 0.42, 0.45))
    return c

def flower(petal, center, seed):
    c = C()
    for y in range(8, 16): c.set(7, y, (0.2, 0.5, 0.15))
    for (x, y) in [(6, 11), (5, 10), (8, 12), (9, 11)]: c.set(x, y, (0.25, 0.6, 0.2))
    for dx, dy in [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1), (0, -2), (0, 2), (-2, 0), (2, 0)]:
        c.set(7 + dx, 6 + dy, petal)
    c.set(7, 6, center)
    return c

def tall_grass():
    c = C(); r = random.Random(38)
    for x in (1, 3, 5, 7, 9, 11, 12, 14):
        h = 5 + r.randrange(0, 8)
        for y in range(16 - h, 16):
            c.set(x, y, shade((0.36, 0.62, 0.22), 0.75 + 0.45 * (y / 16)))
        if r.random() < 0.6: c.set(min(15, x + 1), 16 - h + 1, shade((0.36, 0.62, 0.22), 0.8))
    return c

def long_grass(top):
    c = C()
    r = random.Random(106)
    for root, tip, length in ((5, 2, 22), (7, 4, 29), (8, 9, 31), (10, 13, 26), (11, 14, 19), (7, 6, 24)):
        for row in range(length):
            y = 31 - row - (0 if top else 16)
            bend = (row / length) ** 1.7
            x = round(root + (tip - root) * bend)
            green = (0.29, 0.52, 0.18) if row < 12 else (0.42, 0.68, 0.25)
            c.set(x, y, shade(green, r.uniform(0.82, 1.1)))
            if row < length * 0.65:
                c.set(x + 1, y, shade(green, 0.85))
    return c

def dead_bush():
    c = C(); col = (0.5, 0.36, 0.2)
    for seg in [(8, 15, 8, 9), (8, 11, 4, 7), (8, 12, 12, 8), (4, 7, 3, 4), (12, 8, 13, 5), (8, 9, 9, 5), (6, 9, 5, 6)]:
        c.line(*seg, col)
    return c

def berry_bush():
    c = C(); r = random.Random(40)
    for y in range(6, 16):
        for x in range(16):
            dx = (x - 7.5) / 7.5; dy = (y - 11) / 5.0
            if dx * dx + dy * dy <= 1.0:
                c.set(x, y, shade((0.2, 0.45, 0.15), 0.7 + 0.6 * r.random()))
    for _ in range(7):
        x = r.randrange(3, 13); y = r.randrange(7, 14)
        if c.alpha(x, y) > 0: c.set(x, y, (0.85, 0.1, 0.15))
    return c

# ---------------------------------------------------------------- itens
WOOD = (0.52, 0.36, 0.18); WOOD_D = (0.3, 0.2, 0.1)

def stick():
    c = C(); c.line(3, 13, 12, 4, WOOD_D); c.line(2, 13, 11, 4, WOOD); return c

def coal():
    c = C(); r = random.Random(49)
    c.disc(8, 8.5, 5.2, (0.1, 0.1, 0.12))
    for _ in range(9):
        x = r.randrange(4, 12); y = r.randrange(4, 12)
        if c.alpha(x, y) > 0: c.set(x, y, (0.3, 0.3, 0.33))
    c.set(6, 6, (0.5, 0.5, 0.55)); c.set(7, 6, (0.4, 0.4, 0.44))
    return c

def ingot(col):
    c = C(); hi = shade(col, 1.25); lo = shade(col, 0.65); mid = col
    c.poly([(4, 5), (14, 5), (12, 8), (2, 8)], hi)
    c.poly([(2, 8), (12, 8), (12, 12), (2, 12)], mid)
    c.poly([(12, 8), (14, 5), (14, 9), (12, 12)], lo)
    c.line(2, 12, 12, 12, shade(col, 0.5)); c.line(2, 8, 12, 8, shade(col, 1.1))
    return c

def diamond():
    c = C()
    c.poly([(8, 1.5), (13.5, 6), (8, 14.5), (2.5, 6)], (0.35, 0.88, 0.93))
    c.poly([(8, 1.5), (13.5, 6), (2.5, 6)], (0.72, 1.0, 1.0))
    c.poly([(2.5, 6), (8, 6), (8, 14.5)], (0.22, 0.7, 0.8))
    c.poly([(8, 6), (13.5, 6), (8, 14.5)], (0.3, 0.78, 0.86))
    return c

def brick_item():
    c = C()
    c.rect(3, 5, 12, 10, (0.64, 0.28, 0.2)); c.rect(3, 5, 12, 5, (0.8, 0.4, 0.3)); c.rect(3, 10, 12, 10, (0.42, 0.17, 0.12))
    c.rect(12, 6, 13, 10, (0.5, 0.2, 0.14))
    return c

def apple():
    c = C()
    c.disc(8, 9.5, 5, (0.78, 0.1, 0.1)); c.disc(7, 8.5, 1.5, (1.0, 0.55, 0.5))
    c.line(8, 4, 9, 2, WOOD_D); c.rect(9, 2, 11, 3, (0.25, 0.6, 0.2))
    c.set(5, 12, (0.55, 0.05, 0.07)); c.set(10, 13, (0.55, 0.05, 0.07))
    return c

def meat(raw):
    c = C()
    body = (0.86, 0.42, 0.44) if raw else (0.55, 0.3, 0.15)
    hi = (0.98, 0.65, 0.66) if raw else (0.72, 0.45, 0.25)
    lo = (0.62, 0.22, 0.26) if raw else (0.34, 0.17, 0.08)
    c.poly([(3, 7), (7, 3), (13, 5), (13, 11), (8, 13), (3, 11)], body)
    c.poly([(4, 7), (7, 4), (11, 5), (6, 7)], hi)
    c.line(5, 11, 12, 10, lo); c.line(3, 11, 8, 13, lo)
    if raw:
        c.line(6, 8, 11, 8, (0.98, 0.8, 0.8)); c.line(6, 10, 10, 10, (0.98, 0.8, 0.8))
    else:
        c.line(5, 6, 9, 10, lo); c.line(8, 5, 12, 9, lo)
    return c

def berries():
    c = C()
    for (x, y) in [(5, 9), (9, 8), (7, 11), (10, 11), (6, 6)]:
        c.disc(x, y, 2.1, (0.7, 0.08, 0.28)); c.set(x - 1, y - 1, (1.0, 0.6, 0.7))
    c.poly([(7, 3), (11, 2), (10, 5)], (0.25, 0.6, 0.2))
    return c

def tool(kind, head, edge):
    c = C(); dk = shade(head, 0.62)
    if kind == 'pick':
        c.line(3, 14, 11, 5, WOOD_D); c.line(2, 14, 10, 5, WOOD)
        pts = []
        for i in range(0, 41):
            t = i / 40
            x = (1 - t) ** 2 * 2 + 2 * (1 - t) * t * 12 + t * t * 15
            y = (1 - t) ** 2 * 5 + 2 * (1 - t) * t * 0 + t * t * 12
            pts.append((round(x), round(y)))
        for (x, y) in pts:
            c.set(x, y + 1, dk); c.set(x, y, head)
        for (x, y) in pts[::7]: c.set(x, y - 1 if y > 1 else y, edge)
    elif kind == 'axe':
        c.line(3, 14, 11, 4, WOOD_D); c.line(2, 14, 10, 4, WOOD)
        c.poly([(6, 2), (12, 1), (15, 6), (11, 9), (9, 6)], head)
        c.poly([(12,1),(15,5),(13,8),(11,9),(12,6)],edge)
        c.line(6,2,11,1,shade(head,1.10))
        c.line(6,3,9,6,dk)
        c.set(10,4,shade(head,.76))
    elif kind == 'shovel':
        c.line(3, 14, 10, 7, WOOD_D); c.line(2, 14, 9, 7, WOOD)
        c.poly([(8, 5), (11, 1), (15, 2), (14, 7), (10, 9)], head)
        c.line(11, 1, 15, 2, edge); c.line(14, 7, 10, 9, dk); c.line(10,7,13,3,shade(head,1.18))
    elif kind == 'sword':
        c.line(5, 11, 14, 2, dk); c.line(4, 11, 13, 2, head); c.line(4, 12, 13, 3, head)
        c.line(4, 11, 13, 2, edge)
        c.line(3, 9, 8, 14, WOOD_D); c.line(2, 9, 7, 14, (0.45, 0.45, 0.5))
        c.line(2, 15, 4, 13, WOOD_D); c.line(1, 15, 3, 13, WOOD)
    return c

def heart(state):
    c = C()
    def inside(px, py):
        x = (px - 7.5) / 6.4; y = -(py - 7.0) / 6.0
        return (x * x + y * y - 1) ** 3 - x * x * y ** 3 <= 0
    for y in range(16):
        for x in range(16):
            if not inside(x, y): continue
            left = x < 8
            full = state == 'full' or (state == 'half' and left)
            c.set(x, y, (0.86, 0.1, 0.16) if full else (0.22, 0.12, 0.14))
    for y in range(16):
        for x in range(16):
            if c.alpha(x, y) > 0 and any(c.alpha(x + dx, y + dy) == 0 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                col = c.a[y, x, :3].copy()
                c.set(x, y, shade(tuple(col), 0.6))
    if state != 'empty':
        for (x, y) in [(4, 4), (5, 4), (4, 5)]: c.set(x, y, (1.0, 0.6, 0.62))
    return c

def food(state):
    c = C()
    meat_full = (0.82, 0.46, 0.2); bone = (0.93, 0.9, 0.8)
    empty = (0.24, 0.2, 0.17)
    def col_for(x): return meat_full if (state == 'full' or (state == 'half' and x < 8)) else empty
    for y in range(16):
        for x in range(16):
            if (x + 0.5 - 9.5) ** 2 + (y + 0.5 - 6) ** 2 <= 4.6 ** 2:
                c.set(x, y, col_for(x))
    c.line(7, 9, 3, 13, bone if state != 'empty' else (0.4, 0.38, 0.34))
    c.disc(2.5, 13.5, 1.4, bone if state != 'empty' else (0.4, 0.38, 0.34)); c.disc(4, 14.5, 1.2, bone if state != 'empty' else (0.4, 0.38, 0.34))
    for y in range(16):
        for x in range(16):
            if c.alpha(x, y) > 0 and any(c.alpha(x + dx, y + dy) == 0 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                c.set(x, y, shade(tuple(c.a[y, x, :3]), 0.55))
    if state != 'empty': c.set(8, 4, (1.0, 0.8, 0.5)); c.set(9, 4, (1.0, 0.8, 0.5))
    return c

def bubble():
    c = C()
    c.disc(8, 8, 5.5, (0.65, 0.84, 1.0), 0.95); c.disc(8, 8, 4.0, (0.45, 0.68, 0.95), 0.55)
    c.set(6, 6, (1, 1, 1)); c.set(7, 6, (1, 1, 1)); c.set(6, 7, (1, 1, 1))
    return c

def deborite_ore():
    c = C()
    noisy(c, (0.12, 0.10, 0.15), 0.60, 590)
    for x, y in [(2, 4), (10, 2), (7, 8), (3, 11), (12, 12)]:
        c.poly([(x, y + 1), (x + 2, y), (x + 3, y + 2), (x + 1, y + 3)], (0.37, 0.20, 0.52))
        c.set(x + 2, y + 1, (0.66, 0.37, 0.82))
        c.set(x + 1, y + 2, (0.46, 0.24, 0.65))
    return c


def fungal_tile(name):
    c = C()
    if name in ('MUSHROOM_RED', 'MUSHROOM_BROWN'):
        c.rect(7, 8, 9, 14, (0.77, 0.67, 0.53))
        color = (0.63, 0.22, 0.29) if name == 'MUSHROOM_RED' else (0.50, 0.34, 0.23)
        c.poly([(2, 10), (3, 7), (6, 4), (11, 4), (14, 8), (14, 10)], color)
        c.rect(6, 6, 7, 6, (0.93, 0.75, 0.66))
        c.set(11, 8, (0.86, 0.66, 0.57))
    else:
        color = {'MYCELIUM': (0.37, 0.30, 0.38), 'MUSHROOM_STEM': (0.72, 0.62, 0.50),
                 'MUSHROOM_CAP': (0.57, 0.23, 0.31)}[name]
        noisy(c, color, 0.36, 996 + T[name])
        r = random.Random(T[name])
        for _ in range(15):
            x, y = r.randrange(16), r.randrange(16)
            c.set(x, y, shade(color, 1.48))
    return c


TILES = {
 'TULAMEENITE': ingot((0.70, 0.51, 0.47)),
 'DEBORITE_ORE': deborite_ore(),
 'PLATINUM_ORE': ore((0.71, 0.76, 0.79), 591, (0.94, 0.98, 0.99)),
 'MYCELIUM': fungal_tile('MYCELIUM'), 'MUSHROOM_RED': fungal_tile('MUSHROOM_RED'),
 'MUSHROOM_BROWN': fungal_tile('MUSHROOM_BROWN'), 'MUSHROOM_STEM': fungal_tile('MUSHROOM_STEM'), 'MUSHROOM_CAP': fungal_tile('MUSHROOM_CAP'),
 'DEBORITE': ingot((0.43, 0.22, 0.64)), 'PLATINUM_INGOT': ingot((0.77, 0.84, 0.89)), 'WOOL': ingot((0.9, 0.87, 0.78)),
 'GRASS_TOP': grass_top(), 'GRASS_SIDE': grass_side(), 'DIRT': dirt(2), 'STONE': stone(4), 'SAND': sand(),
 'GRAVEL': gravel(), 'SNOW': snow(), 'SNOW_SIDE': snow_side(), 'SANDSTONE_TOP': sandstone_top(),
 'SANDSTONE_SIDE': sandstone_side(),
 'COAL_ORE': ore((0.1, 0.1, 0.12), 101, (0.35, 0.35, 0.4)),
 'IRON_ORE': ore((0.83, 0.64, 0.5), 102), 'GOLD_ORE': ore((0.98, 0.82, 0.2), 103, (1.0, 0.95, 0.6)),
 'DIAMOND_ORE': ore((0.35, 0.88, 0.92), 104, (0.8, 1.0, 1.0)), 'COPPER_ORE': ore((0.8, 0.46, 0.28), 105, (0.35, 0.72, 0.55)),
 'OAK_LOG_SIDE': log_side((0.4, 0.3, 0.18), 201), 'OAK_LOG_TOP': log_top((0.38, 0.28, 0.17), (0.72, 0.57, 0.33), (0.62, 0.47, 0.26), 202),
 'PINE_LOG_SIDE': log_side((0.27, 0.19, 0.12), 203), 'PINE_LOG_TOP': log_top((0.26, 0.18, 0.11), (0.58, 0.43, 0.27), (0.48, 0.35, 0.21), 204),
 'PLANKS': planks(), 'LEAVES': leaves((0.22, 0.52, 0.16), 205), 'LEAVES_PINE': leaves((0.12, 0.36, 0.22), 206),
 'POLISHED': polished(), 'BRICKS': bricks(), 'GLASS': glass(), 'WOOD_BLOCK': wood_block(), 'SAND_BLOCK': sand_block(),
 'WATER': water(), 'TORCH': torch(), 'BENCH_TOP': bench_top(), 'BENCH_SIDE': bench_side(), 'FURNACE_TOP': furnace_top(),
 'FURNACE_SIDE': furnace_side(), 'CHEST_TOP': chest_top(), 'CHEST_SIDE': chest_side(), 'BEDROCK': bedrock(),
 'FLOWER_RED': flower((0.88, 0.12, 0.15), (1.0, 0.85, 0.2), 1), 'FLOWER_YELLOW': flower((1.0, 0.86, 0.15), (0.9, 0.5, 0.1), 2),
 'LONG_GRASS': long_grass(False), 'LONG_GRASS_TOP': long_grass(True),
 'TALL_GRASS': tall_grass(), 'DEAD_BUSH': dead_bush(), 'BERRY_BUSH': berry_bush(),
 'STICK': stick(), 'COAL': coal(), 'IRON_INGOT': ingot((0.84, 0.84, 0.88)), 'GOLD_INGOT': ingot((0.98, 0.8, 0.2)),
 'COPPER_INGOT': ingot((0.82, 0.46, 0.28)), 'DIAMOND': diamond(), 'BRICK': brick_item(), 'APPLE': apple(),
 'RAW_MEAT': meat(True), 'COOKED_MEAT': meat(False), 'BERRIES': berries(),
 'PICK_WOOD': tool('pick', (0.72, 0.56, 0.33), (0.85, 0.7, 0.45)), 'PICK_STONE': tool('pick', (0.55, 0.55, 0.58), (0.72, 0.72, 0.75)),
 'PICK_IRON': tool('pick', (0.82, 0.82, 0.86), (0.97, 0.97, 1.0)),
 'AXE_WOOD': tool('axe', (0.72, 0.56, 0.33), (0.85, 0.7, 0.45)), 'AXE_STONE': tool('axe', (0.55, 0.55, 0.58), (0.72, 0.72, 0.75)),
 'AXE_IRON': tool('axe', (0.82, 0.82, 0.86), (0.97, 0.97, 1.0)),
 'SHOVEL_WOOD': tool('shovel', (0.72, 0.56, 0.33), (0.85, 0.7, 0.45)), 'SHOVEL_STONE': tool('shovel', (0.55, 0.55, 0.58), (0.72, 0.72, 0.75)),
 'SHOVEL_IRON': tool('shovel', (0.82, 0.82, 0.86), (0.97, 0.97, 1.0)),
 'SWORD_WOOD': tool('sword', (0.72, 0.56, 0.33), (0.85, 0.7, 0.45)), 'SWORD_STONE': tool('sword', (0.55, 0.55, 0.58), (0.72, 0.72, 0.75)),
 'SWORD_IRON': tool('sword', (0.82, 0.82, 0.86), (0.97, 0.97, 1.0)),
 'HEART_FULL': heart('full'), 'HEART_HALF': heart('half'), 'HEART_EMPTY': heart('empty'),
 'FOOD_FULL': food('full'), 'FOOD_HALF': food('half'), 'FOOD_EMPTY': food('empty'), 'BUBBLE': bubble(),
}

TILE_SIZE = 32
ATLAS_SIZE = TILE_SIZE * 16


def detail_tile(name, canvas):
    """Mantém a imagem e acrescenta grão e veios em escala de um pixel."""
    pixels = canvas.a
    out = np.repeat(np.repeat(pixels, 2, axis=0), 2, axis=1)
    rng = np.random.default_rng(1921 + T[name])
    y, x = np.indices((TILE_SIZE, TILE_SIZE))
    jitter = rng.uniform(-1, 1, x.shape)
    alpha = out[:, :, 3]
    if T[name] < 36:
        grain = jitter * 0.035
        if name in ('GRASS_TOP', 'GRASS_SIDE', 'LEAVES', 'LEAVES_PINE'):
            blades = rng.random(x.shape)
            green = out[:, :, 1] > out[:, :, 0] * 1.19
            grain += np.where(green & (blades > 0.83), 0.08, 0)
            grain -= np.where(green & (np.roll(blades, 1, axis=0) > 0.91), 0.07, 0)
        elif 'LOG_SIDE' in name or name in ('PLANKS', 'WOOD_BLOCK'):
            axis, along = (x, y) if 'LOG_SIDE' in name else (y, x)
            grain += np.sin(axis * 1.8 + np.sin(along * 0.31 + axis) * 0.55) * 0.06
            grain -= np.where((jitter < -0.90) & (np.roll(jitter, 1, axis=1) < 0.0), 0.09, 0)
        elif name == 'STONE' or name.endswith('_ORE') or name == 'BEDROCK':
            mineral = np.sin(x * 0.83 + np.sin(y * 0.54) * 1.4) + np.sin(y * 0.88 - x * 0.19)
            grain += np.where(mineral < -1.51, -0.08, np.where(mineral > 1.6, 0.085, 0))
        elif name == 'WATER':
            grain += np.sin(y * 1.04 + np.sin(x * 0.35) * 1.7) * 0.065
        elif name in ('GLASS', 'SNOW', 'SNOW_SIDE'):
            grain *= 0.60
        out[:, :, :3] *= (1 + grain[:, :, None])
    else:
        # As bordas dos ícones continuam nítidas. O sombreado interno ganha um segundo tom.
        out[:, :, :3] *= (1 + (jitter * 0.027 + ((x + y) % 2) * 0.016)[:, :, None])
    out[:, :, :3] = material_detail(name, out, rng)
    out[alpha == 0, :3] = 0
    return out


def mob_tile(name):
    y, x = np.indices((TILE_SIZE, TILE_SIZE))
    rng = np.random.default_rng(590 + T[name])
    palette = {
        'MOB_FACE': (0.39, 0.46, 0.33), 'MOB_SKIN': (0.37, 0.43, 0.31),
        'MOB_COAT': (0.29, 0.29, 0.22), 'MOB_COAT_FRONT': (0.33, 0.30, 0.23),
        'MOB_CLOTH': (0.25, 0.28, 0.31), 'MOB_BOOT': (0.20, 0.17, 0.15),
    }
    color = np.array(palette[name])
    grain = 1 + rng.uniform(-0.105, 0.105, x.shape) + np.sin(x * 1.56 + y * 0.58) * 0.031
    tile = np.ones((TILE_SIZE, TILE_SIZE, 4), np.float32)
    tile[:, :, :3] = color * grain[:, :, None]
    if name in ('MOB_FACE', 'MOB_SKIN'):
        hair_edge = 5 + ((x * 5 + x // 3) % 4)
        tile[y < hair_edge, :3] *= 0.58
        tile[(y > 23) & ((x + y * 2) % 7 < 3), :3] *= 0.85
        if name == 'MOB_FACE':
            for left in (6, 20):
                tile[12:17, left:left + 6, :3] = (0.17, 0.20, 0.15)
                tile[14:16, left + 1:left + 5, :3] = (0.65, 0.63, 0.39)
                tile[14:16, left + 3:left + 4, :3] = (0.24, 0.26, 0.18)
            tile[22:25, 12:20, :3] = (0.20, 0.23, 0.17)
            tile[22, 14:17, :3] = (0.55, 0.54, 0.36)
    elif name.startswith('MOB_COAT'):
        tile[(x % 15 < 2) | (y >= 27 + (x % 3)), :3] *= 0.73
        if name == 'MOB_COAT_FRONT':
            tile[0:9, 14:18, :3] = (0.46, 0.40, 0.27)
            tile[8:29, 15:17, :3] *= 0.56
            tile[14:20, 4:11, :3] *= 0.78
            tile[13:15, 4:11, :3] *= 1.18
            for row in (12, 19, 25):
                tile[row:row + 2, 16:18, :3] = (0.53, 0.45, 0.29)
    elif name == 'MOB_CLOTH':
        tile[(x % 14 < 2) | (y > 28), :3] *= 0.78
        tile[18:24, 10:21, :3] *= 1.21
    else:
        tile[26:, :, :3] *= 0.65
        tile[8:21:5, 8:24, :3] *= 1.33
    return tile


def player_tile(name):
    y, x = np.indices((TILE_SIZE, TILE_SIZE))
    rng = np.random.default_rng(81 + T[name])
    palette = {
        'PLAYER_FACE': (0.77, 0.55, 0.39), 'PLAYER_SKIN': (0.73, 0.51, 0.36),
        'PLAYER_JACKET': (0.36, 0.43, 0.27), 'PLAYER_JACKET_FRONT': (0.39, 0.46, 0.30),
        'PLAYER_DENIM': (0.24, 0.37, 0.45), 'PLAYER_BOOT': (0.25, 0.20, 0.18),
        'PLAYER_HAIR': (0.25, 0.16, 0.12),
    }
    tile = np.ones((32, 32, 4), np.float32)
    grain = 1 + rng.uniform(-0.032, 0.032, x.shape)
    grain += np.where((x // 2 + 2 * (y // 2)) % 5 == 0, 0.045, 0)
    tile[:, :, :3] = np.array(palette[name]) * grain[:, :, None]
    if name == 'PLAYER_FACE':
        edge = 5 + ((x * 9 + x // 5) % 5)
        tile[y < edge, :3] = (0.27, 0.17, 0.12)
        tile[10:12, 5:12, :3] = (0.42, 0.27, 0.20)
        tile[10:12, 20:27, :3] = (0.42, 0.27, 0.20)
        for left in (6, 20):
            tile[13:16, left:left + 6, :3] = (0.86, 0.78, 0.66)
            tile[13:16, left + 2:left + 4, :3] = (0.25, 0.33, 0.33)
        tile[17:22, 14:17, :3] *= 1.10
        tile[23:25, 12:20, :3] = (0.55, 0.32, 0.24)
        tile[18:20, 3:7, :3] *= (1.02, 0.85, 0.90)
        tile[18:20, 25:29, :3] *= (1.02, 0.85, 0.90)
    elif name == 'PLAYER_SKIN':
        facets = np.cos((x//4)*.64 + (y//5)*.39)
        tile[:,:,:3] = np.asarray(palette[name]) * (1.0 + 0.065*facets[:,:,None])
        tile[19:22,6:14,:3] *= (0.95,0.90,0.87)
        tile[22:24,14:20,:3] *= (0.96,0.92,0.89)
        tile[:, :4, :3] *= 0.94
        tile[y > 26, :3] *= 0.87
    elif name.startswith('PLAYER_JACKET'):
        tile[(x < 3) | (x > 28) | (y > 27), :3] *= 0.72
        tile[27:28, :, :3] *= 1.24
        if name.endswith('FRONT'):
            tile[0:8, 10:22, :3] = (0.70, 0.58, 0.38)
            tile[7:29, 15:17, :3] *= 0.54
            tile[13:19, 4:11, :3] *= 0.69
            tile[12:14, 4:11, :3] *= 1.29
            tile[10:27:5, 16:18, :3] = (0.73, 0.62, 0.42)
    elif name == 'PLAYER_DENIM':
        tile[:, 5:7, :3] *= 0.73
        tile[:, 7:8, :3] *= 1.23
        tile[21:25, :, :3] *= 1.12
    elif name == 'PLAYER_BOOT':
        tile[24:, :, :3] *= 0.56
        tile[7:20:4, 7:24, :3] *= 1.46
    elif name == 'PLAYER_HAIR':
        tile[np.sin(x * 1.2 + np.sin(y * 0.22)) > 0.54, :3] *= 1.27
    return tile


def material_detail(name, out, rng):
    """Desenha grãos angulares e veios próprios dos materiais do Cuboterra."""
    y, x = np.indices((32, 32))
    relief = np.zeros((32, 32), np.float32)
    if name in ('STONE', 'GRAVEL', 'BEDROCK', 'DIRT'):
        cells = rng.uniform(0.2, 0.8, (7, 7, 2))
        values = rng.uniform(-0.26, 0.23, (7, 7))
        nearest = np.full((32, 32), np.inf)
        second = nearest.copy()
        for cz in range(-1, 8):
            for cx in range(-1, 8):
                point = cells[cz % 7, cx % 7]
                d = (x / 32 * 7 - cx - point[0]) ** 2 + (y / 32 * 7 - cz - point[1]) ** 2
                hit = d < nearest
                second = np.where(hit, nearest, np.minimum(second, d))
                nearest = np.minimum(nearest, d)
                relief = np.where(hit, values[cz % 7, cx % 7], relief)
        relief -= np.where(second - nearest < 0.082, 0.14, 0)
        if name == 'DIRT':
            relief *= 0.73
    elif name in ('GRASS_TOP', 'GRASS_SIDE', 'LEAVES', 'LEAVES_PINE'):
        tips = rng.random((32, 32))
        field = np.where((tips > 0.86) | (np.roll(tips, 1, axis=0) > 0.93), 0.15,
                         np.where(np.roll(tips, -1, axis=1) < 0.13, -0.16, 0.0))
        green = out[:, :, 1] > out[:, :, 0] * 1.17
        relief = np.where(green, field, 0)
    elif 'LOG_SIDE' in name or name in ('PLANKS', 'WOOD_BLOCK'):
        axis, along = (x, y) if 'LOG_SIDE' in name else (y, x)
        grain = np.sin(axis * 1.17 + np.sin(along * 0.28 + axis * 0.21) * 1.44)
        relief = np.where(grain < -0.70, -0.19, np.where(grain > 0.82, 0.13, 0.0))
    rgb = out[:, :, :3]
    return rgb * (1.0 + relief[:, :, None])


def armor_icon(material, piece):
    c = C()
    colors = [(0.27,0.24,0.30), (0.66,0.72,0.74), (0.85,0.64,0.25),
              (0.40,0.79,0.76), (0.47,0.32,0.64), (0.71,0.51,0.47)]
    shapes = [
        [(2,12),(2,6),(4,3),(12,3),(14,6),(14,12),(11,12),(11,8),(5,8),(5,12)],
        [(5,3),(7,5),(9,5),(11,3),(14,5),(14,9),(12,9),(12,14),(4,14),(4,9),(2,9),(2,5)],
        [(3,3),(13,3),(13,14),(9,14),(9,8),(7,8),(7,14),(3,14)],
        [(3,4),(6,4),(6,11),(8,11),(8,14),(1,14),(1,10),(3,10)],
    ]
    color = colors[material]
    c.poly(shapes[piece], color)
    if piece == 3:
        c.poly([(15-x,y) for x,y in shapes[piece]], color)
    for y in range(16):
        for x in range(16):
            if c.alpha(x,y) <= 0:
                continue
            if c.alpha(x,y-1) <= 0:
                c.set(x,y,shade(color,1.32))
            elif c.alpha(x,y+1) <= 0 or c.alpha(x-1,y) <= 0:
                c.set(x,y,shade(color,0.66))
            elif y in (7,11) and (x+y) % 4 != 0:
                c.set(x,y,shade(color,1.15))
    return c.a.repeat(2,axis=0).repeat(2,axis=1)


def grade_atlas(atlas):
    """Paleta terrosa e relevos discretos, com transparência original."""
    graded = atlas.copy()
    y, x = np.indices((32, 32))
    for tile in range(228):
        row, col = divmod(tile, 16)
        slab = graded[row*32:(row+1)*32, col*32:(col+1)*32]
        if not np.any(slab[:,:,3]):
            continue
        rgb = slab[:,:,:3]
        luminance = np.sum(rgb * [0.26, 0.60, 0.14], axis=2)
        saturation = 0.78 if tile in (0,1,20,21,38,119,120) else 0.88
        warm_grays = np.stack([luminance*1.08, luminance*1.01, luminance*0.91], axis=2)
        rgb[:] = rgb * saturation + warm_grays * (1.0 - saturation)
        if tile in (3,5,22,23,26,35,41,42):
            planes = np.sin((x//3)*1.19 + (y//4)*0.73)
            rgb[:] *= (1.0 + 0.065*planes[:,:,None])
        elif tile in (15,17,19,25,29,30,33,34,184):
            wood_fibers = np.sin(x*1.33 + np.sin(y*0.24)*1.4)
            if tile in (19,25,29,30,33):
                wood_fibers = wood_fibers.T
            rgb[:] *= 1.0 + 0.07 * wood_fibers[:,:,None]
        elif tile in (0,1,20,21,38,119,120,185):
            clusters = np.sin(x*0.43 + np.cos(y*0.32))*np.cos(y*0.48)
            rgb[:] *= 1.0 + 0.125*clusters[:,:,None]
        rgb[slab[:,:,3] == 0] = 0
    return graded


def regional_meat(species, cooked):
    """Cortes na ordem ovelha, vaca, boi, cavalo, coelho, veado, abelha, Ness."""
    c = C()
    shapes = (
        [(2,8),(5,5),(9,5),(12,8),(11,12),(8,14),(4,13),(2,11)],
        [(1,9),(4,6),(9,3),(13,4),(15,7),(12,11),(6,13),(2,12)],
        [(2,7),(12,3),(15,7),(14,10),(4,14),(2,12)],
        [(1,8),(7,3),(12,3),(14,5),(14,9),(9,13),(4,13),(1,11)],
        [(3,8),(5,5),(9,5),(11,7),(10,10),(6,13),(3,12)],
        [(4,5),(9,3),(13,5),(14,8),(11,11),(7,12),(4,10)],
        [(2,8),(5,6),(7,3),(11,3),(14,6),(13,10),(9,13),(5,13),(2,11)],
        [(1,6),(6,3),(11,3),(15,7),(14,12),(11,14),(8,10),(4,12),(1,11)])
    palette = [(0.90,.45,.41),(.80,.24,.23),(.69,.23,.21),(.62,.18,.23),
               (.98,.66,.58),(.68,.17,.15),(.98,.76,.28),(.95,.46,.43)]
    roasts = [(.73,.41,.20),(.65,.32,.14),(.75,.35,.17),(.62,.295,.17),
              (.84,.51,.26),(.64,.25,.12),(.91,.55,.13),(.81,.39,.22)]
    flesh = roasts[species] if cooked else palette[species]
    cream = (.99,.87,.69) if not cooked else (.94,.65,.31)
    bone = (.98,.91,.75)
    if species in (0,4,5):
        x,y = (12,4) if species != 5 else (3,12)
        c.line(x,y,8,8,bone)
        c.line(x+1,y,9,8,shade(bone,.8))
        c.rect(x-1,y-2,x+1,y,bone)
        c.rect(x+1,y,x+2,y+1,bone)
    if species == 2:
        for x in [3,6,9,12]:
            c.rect(x,6-x//3,x+1,8,bone)
    c.poly(shapes[species],flesh)
    mask = np.all(c.a[:,:,:3]==np.array(flesh,np.float32),axis=2)
    for y,x in zip(*np.where(mask)):
        if not mask[y+1,x]:
            c.set(x,y,shade(flesh,.56))
        elif not mask[y-1,x]:
            c.set(x,y,cream)
        elif not mask[y,x-1]:
            c.set(x,y,shade(flesh,1.22))
        elif not mask[y,x+1]:
            c.set(x,y,shade(flesh,.83))
        elif (x+2*y)%9 == 0:
            c.set(x,y,shade(flesh,1.12))
    if species == 7:
        c.line(1,10,4,11,(.16,.43,.45))
        c.line(11,13,14,11,(.16,.43,.45))
        c.disc(8,7,1.5,bone)
    if species == 0:
        c.disc(6,9,2.1,bone)
        c.disc(6,9,1,shade(flesh,.8))
    if cooked:
        for x in [5,8,11]:
            for i in range(4):
                if mask[6+i,x+i-1]:
                    c.set(x+i-1,6+i,shade(flesh,.48))
    elif species in (1,2,3):
        c.line(4,9,10,6,cream)
        c.line(10,6,12,7,cream)
    elif species == 6:
        c.line(5,7,8,10,shade(flesh,.65))
        c.line(8,5,11,8,shade(flesh,.65))
    else:
        c.line(6,6,8,5,shade(flesh,1.26))
    return c.a


def village_tiles(put):
    """Vilas. As cores variam com a matéria, o acabamento e a direção das fibras."""
    ochre = (.79,.53,.26)
    wood = (.54,.34,.19)
    oak = (.38,.235,.15)
    ink = (.22,.15,.12)
    iron = (.25,.26,.28)
    brass = (.94,.67,.26)
    pine = (.20,.41,.36)
    stone = (.51,.50,.47)
    clay = (.715,.345,.22)
    rng = random.Random(235)
    grain = np.random.default_rng(1640)

    def tile(index, c, roughness=.027):
        surface = c.a.repeat(2, axis=0).repeat(2, axis=1)
        surface[:,:,:3] *= grain.normal(1,roughness,(32,32,1))
        put(index, surface)

    def boards(col, spacing=4):
        c=C()
        noisy(c,col,.14,43)
        for x in range(0,16,spacing):
            c.line(x,0,x,15,shade(col,.72))
            for y in (0,6,11):
                c.line(x+1,y,x+1,y+rng.randint(1,5),shade(col,1.18))
        return c

    for tid,base in [(235,(.92,.83,.69)),(236,(.81,.66,.49))]:
        c=C()
        noisy(c,base,.069,tid,.88)
        for x,y in [(2,4),(11,13),(8,8)]:
            c.line(x,y,x+2,y,shade(base,.935))
            c.set(x+2,y+1,shade(base,1.045))
        tile(tid,c,.012)
    c=boards(oak,8)
    for x,y in [(4,5),(12,11)]:
        c.line(x,y-4,x-1,y+1,shade(oak,.78))
        c.line(x-1,y+1,x,y+3,shade(oak,.78))
        c.line(x+1,y-1,x+1,y+2,shade(oak,1.25))
    tile(237,c)
    c=C()
    c.rect(0,0,15,15,shade(stone,.66))
    for row, spans in enumerate([[5,7,4],[3,6,7],[6,5,5],[4,4,8]]):
        x,y=0,row*4
        for w in spans:
            col=shade(stone,rng.uniform(.90,1.14))
            c.rect(x,y,x+w-2,y+2,col)
            c.line(x+1,y,x+w-2,y,shade(col,1.16))
            c.set(x,y,shade(col,.77))
            c.set(x+w-2,y+2,shade(col,.81))
            x+=w
    tile(238,c,.045)
    for tid in (239,240,243):
        c=C()
        if tid==239:
            for y in range(0,16,4):
                for x in range(16):
                    u=(x+y//2)%4
                    col=shade(clay,[.75,1.16,1.03,.93][u])
                    c.line(x,y,x,y+2,col)
                    c.set(x,y+3,shade(col,.69 if u in (1,2) else .48))
        else:
            noisy(c,ochre,.17,tid)
            for y in range(0,16,4):
                for x in range(16):
                    c.line(x,y,x,y+rng.randrange(1,4),shade(ochre,rng.uniform(.78,1.3)))
            for y in (4,12):
                if tid==243:
                    c.line(0,y,15,y,oak)
                    c.line(0,y+1,15,y+1,shade(wood,1.3))
                else:
                    for x in range(16):
                        c.set(x,y+rng.randrange(2),shade(wood,1.17))
        tile(tid,c)
    c=C()
    c.rect(0,0,15,15,iron)
    c.rect(2,2,13,13,brass)
    c.rect(3,3,12,12,(1,.82,.39))
    c.rect(5,4,10,11,(1,.96,.69))
    for x in [1,14]:
        c.line(x,1,x,14,wood)
        c.set(x,1,brass)
        c.set(x,14,brass)
    tile(241,c,.009)
    c=boards(wood,3)
    for y in (2,12):
        c.rect(0,y,15,y+1,iron)
        c.line(0,y,15,y,shade(iron,1.52))
        for x in (3,11):
            c.set(x,y+1,shade(iron,2.3))
    tile(242,c)
    c=C()
    for x,y in [(1,4),(10,4),(5,1),(13,2),(8,6),(3,7)]:
        c.line(x,15,x,y,(.61,.56,.22))
        c.line(x,12,x-3,9,(.78,.68,.25))
        for h in (1,3,5):
            c.line(x-1,y+h-1,x,y+h,brass)
            c.set(x+1,y+h-1,ochre)
        c.set(x,y-1,(1,.93,.61))
    tile(244,c)
    for tid,base in [(245,wood),(248,wood),(249,oak),(254,stone),(255,wood),(124,wood)]:
        c=boards(base,8 if tid in [245,249] else 4)
        if tid in (248,254,255,124):
            c.a=c.a.transpose(1,0,2)
        tile(tid,c)
    for tid in (122,123,246,247,253):
        c=boards(pine if tid==246 else wood)
        if tid in (122,246,247):
            for dx in (-1,0,1):
                c.line(0,13+dx,15,2+dx,oak)
                if tid==247:
                    c.line(0,2+dx,15,13+dx,oak)
        for y in (1,12):
            c.rect(0,y,15,y+2,iron if tid==123 else oak)
            c.line(0,y,15,y,shade(iron,1.55) if tid==123 else wood)
            for x in (1,14):
                c.set(x,y+1,brass if tid==253 else shade(iron,1.86))
        if tid in (123,253):
            c.rect(11,7,13,9,ink)
            c.rect(11,7,12,8,brass)
        tile(tid,c)
    c=C()
    noisy(c,(.66,.23,.20),.12,250)
    c.rect(0,0,15,4,(.93,.83,.65))
    c.line(0,5,15,5,brass)
    c.line(0,14,15,14,brass)
    for x in range(2,16,5):
        c.set(x,9,brass)
        c.set(x,11,brass)
        c.line(x-1,10,x+1,10,brass)
    tile(250,c)
    c=boards(ochre,8)
    c.a=c.a.transpose(1,0,2)
    c.rect(3,7,11,8,oak)
    c.poly([(9,4),(14,8),(9,12)],oak)
    tile(251,c)
    c=C()
    noisy(c,clay,.14,252)
    c.rect(0,1,15,3,shade(clay,.74))
    c.line(0,2,15,2,shade(clay,1.12))
    c.line(0,8,15,8,ochre)
    for x in range(0,16,4):
        c.line(x,9,x+2,11,brass)
        c.line(x+2,11,x+4,9,brass)
    tile(252,c)

    # Bosque de outono e campo de lavanda.
    for tid,base in [(74,(.88,.46,.105)),(75,(.77,.225,.112))]:
        c=leaves(base,tid)
        for x,y in [(1,1),(3,8),(6,5),(9,13),(11,2),(13,9)]:
            c.line(x,y,x+1,y+1,shade(base,.73))
            c.line(x+1,y,x+2,y,shade(base,1.19))
        tile(tid,c,.032)
    c=C()
    for x,y in [(3,5),(8,1),(13,4)]:
        c.line(8,15,x,y+4,(.25,.42,.26))
        c.line(8,15,x,10,(.41,.57,.31))
        for h in range(6):
            c.set(x,y+h,(.54,.34,.78))
            c.set(x+1-2*(h%2),y+h,(.73,.57,.88) if h%2 else (.42,.29,.63))
        c.set(x,y,(.84,.73,.96))
    tile(76,c,.012)
    c=C()
    noisy(c,(.95,.71,.74),.078,77)
    for i,(x,y) in enumerate([(1,1),(6,0),(11,2),(14,1),(0,6),(4,4),(8,5),
                              (13,7),(2,9),(6,9),(10,10),(14,11),(1,14),(5,13),(9,14),(12,14)]):
        pink=[(.88,.48,.58),(1,.84,.84),(.94,.59,.67),(1,.77,.79)][i%4]
        sign=1 if i%3 else -1
        c.line(x,y,x+sign,y+1,pink)
        c.set(x+sign,y,pink)
        c.set(x,y+1,shade(pink,.92))
        c.set(x-sign,y+1,shade(pink,1.08))
    tile(77,c,.018)


def inventory_art(atlas, put):
    """Miniaturas originais com luz à esquerda, borda recortada e metais chanfrados."""
    for index, palette in {
        50: ('525064','9197a9','cddbe1','f9ffff'),
        51: ('98512a','d88a23','ffd652','fff5ad'),
        52: ('743231','b65737','ef9158','ffdaa0'),
        72: ('48636c','81a4aa','b6ded6','edfffc'),
    }.items():
        dark, mid, light, glint = [np.array(list(bytes.fromhex(s)))/255 for s in palette]
        c = C()
        c.poly([(1,8),(6,4),(14,4),(15,9),(10,13),(2,13)],dark)
        c.poly([(2,8),(6,4),(14,4),(10,8)],light)
        c.poly([(2,8),(10,8),(10,12),(2,12)],mid)
        c.poly([(10,8),(14,4),(14,8),(10,12)],dark)
        c.line(2,8,9,8,glint)
        c.line(10,7,13,4,mid)
        c.line(3,7,6,4,glint)
        c.line(6,7,9,4,glint)
        c.line(7,7,10,4,glint)
        c.line(3,9,3,10,light)
        c.line(8,9,8,11,light)
        c.line(11,10,13,8,mid)
        put(index,c.a)
    c = C()
    c.poly([(1,6),(4,3),(12,3),(15,6),(8,15)],(.04,.39,.48))
    c.poly([(1,6),(4,3),(12,3),(15,6)],(.43,.93,.91))
    c.poly([(1,6),(6,6),(8,14)],(.14,.71,.77))
    c.poly([(6,6),(10,6),(8,14)],(.38,.91,.89))
    c.poly([(10,6),(15,6),(8,14)],(.09,.55,.68))
    c.line(2,6,13,6,(.78,1,1))
    c.line(5,3,4,6,(1,1,1))
    c.line(3,4,6,4,(1,1,1))
    put(53,c.a)
    c = C()
    c.poly([(2,6),(5,4),(8,5),(11,4),(14,6),(14,10),(11,14),(5,14),(2,10)],(.60,.12,.13))
    c.disc(6,8,4,(.91,.20,.16))
    c.disc(10,7,3,(.84,.13,.11))
    c.line(8,5,7,2,(.37,.21,.1))
    c.rect(9,2,12,3,(.38,.65,.21))
    c.rect(10,1,12,1,(.70,.85,.29))
    c.rect(4,6,5,7,(1,.79,.6))
    c.line(3,8,3,9,(1,.42,.22))
    c.set(11,6,(1,.51,.25))
    put(55,c.a)
    for index in [*range(48,73),*range(128,168)]:
        y,x=divmod(index,16)
        tile=atlas[y*32:y*32+32,x*32:x*32+32]
        solid=tile[:,:,3]>.5
        # Arestas de um pixel, sem interpolação entre as células do atlas.
        pad=np.pad(solid,1)
        up,left,down,right=pad[:-2,1:-1],pad[1:-1,:-2],pad[2:,1:-1],pad[1:-1,2:]
        tile[solid & ~up,:3]=tile[solid & ~up,:3]*1.08+.075
        tile[solid & ~down,:3]*=.79
        tile[~solid & (up|left|down|right)]=[.145,.093,.084,1]


def coat_detail(index,tile,x,y):
    """Mechas agrupadas, lã curta, pintas do cervo e faixas de mel."""
    rgb=tile[:,:,:3]
    wave=(x//3+(y//4)%2)*7+(y//4)*11+index
    strands=(x+((y//3)*2))%6
    rgb[:]*=np.where((strands<3)&(wave%4==0),1.10,
                     np.where((strands==4)&(wave%5==1),.86,1.0))[:,:,None]
    if index in (192,198,223):
        wool=(x+(y//5%2)*3)%7
        row=y%5
        rgb[(row==1)&(wool>=2)&(wool<5)]*=1.09
        rgb[(row==3)&(wool>=4)]*=.9
    elif index==199:
        for cx,cy in [(3,5),(10,8),(17,4),(24,8),(29,5),(6,13),(14,16),(23,14),(28,18)]:
            rgb[cy:cy+3,cx-1:cx+2]=[.86,.66,.44]
            rgb[cy:cy+2,cx:cx+2]=[1,.91,.70]
    elif index==200:
        band=(x+(y//6)%2)%16
        rgb[band==1]=[1,.81,.32]
        rgb[band==7]=[.57,.27,.08]
        rgb[band==13]=[.36,.23,.15]


def build_atlas():
    atlas = np.zeros((ATLAS_SIZE, ATLAS_SIZE, 4), np.float32)
    for name, index in T.items():
        x0, y0 = (index & 15) * TILE_SIZE, (index >> 4) * TILE_SIZE
        if name.startswith('MOB_'):
            tile = mob_tile(name)
        elif name.startswith('PLAYER_'):
            tile = player_tile(name)
        else:
            tile = detail_tile(name, TILES[name])
        atlas[y0:y0 + TILE_SIZE, x0:x0 + TILE_SIZE] = tile
    for material in range(6):
        for piece in range(4):
            index = 128 + material * 4 + piece
            x0, y0 = (index & 15) * TILE_SIZE, (index >> 4) * TILE_SIZE
            atlas[y0:y0 + TILE_SIZE, x0:x0 + TILE_SIZE] = armor_icon(material, piece)
    def put(index, tile):
        x0, y0 = (index & 15) * TILE_SIZE, (index >> 4) * TILE_SIZE
        if tile.shape[0] == 16:
            tile = tile.repeat(2, axis=0).repeat(2, axis=1)
        atlas[y0:y0+32, x0:x0+32] = tile

    metals = [(0.84,0.62,0.24), (0.39,0.78,0.76), (0.69,0.49,0.45), (0.38,0.20,0.54)]
    for material, color in enumerate(metals):
        for index, name in enumerate(('pick', 'axe', 'shovel', 'sword')):
            put(152+material*4+index, tool(name, color, shade(color, 1.4)).a)
    for index, (color, shape) in enumerate([
        (metals[3], [(2,10),(5,5),(12,5),(14,9),(11,12),(3,12)]),
        ((0.53,0.69,0.77),[(3,4),(8,2),(12,5),(13,12),(8,14),(3,12)]),
        ((0.61,0.32,0.16),[(2,5),(14,5),(13,9),(10,10),(9,14),(7,14),(7,10),(3,9)]),
        ((0.64,0.38,0.19),[(1,6),(15,6),(13,11),(11,13),(4,13),(2,11)]),
        ((0.44,0.24,0.15),[(3,3),(13,3),(13,13),(3,13)])]):
        c = C()
        c.poly(shape, color)
        c.line(*shape[0], *shape[1], shade(color,1.35))
        c.line(*shape[-2], *shape[-1], shade(color,0.60))
        put(168+index,c.a)
    coats = [(0.84,0.78,0.67),(0.63,0.44,0.34),(0.43,0.34,0.28),
             (0.55,0.35,0.24),(0.83,0.92,0.94),(0.59,0.42,0.31),
             (0.58,0.49,0.39),(0.60,0.37,0.20),(0.94,0.70,0.25),(0.27,0.49,0.45)]
    for index,color in enumerate(coats):
        c = C()
        c.poly([(7,2),(10,3),(13,8),(13,11),(11,14),(5,14),(3,11),(4,7)],color)
        for x,y in [(7,4),(10,5),(6,8),(9,9),(5,11),(10,12)]:
            c.set(x,y,shade(color,0.62))
            c.set(x+1,y,shade(color,0.75))
        c.line(6,4,4,8,shade(color,1.27))
        put(173+index,c.a)
    rng = np.random.default_rng(182)
    y,x = np.indices((32,32))
    for index,color in [(184,(0.49,0.26,0.22)),(185,(0.85,0.48,0.62)),*enumerate(coats,192)]:
        surface = np.ones((32,32,4))
        grain = 0.89 + 0.15*(rng.random((32,32)) > 0.4) + 0.11*np.sin(x*1.4+y*.5)
        if index == 184:
            grain += 0.22 * np.sin(x*1.6 + np.sin(y*.2))
        if index == 185:
            grain += 0.16 * np.sin(x*.9) * np.sin(y*1.05)
        if index in (193,199):
            grain += 0.22 * (np.sin(x*.4 + y*.24) > .72)
        surface[:,:,:3] = np.asarray(color) * grain[:,:,None]
        if 192 <= index <= 201:
            patches = np.sin(x*.29 + np.cos(y*.25)*2.4) + np.cos(y*.32-x*.11)
            if index == 193:
                surface[:,:,:3] = np.where((patches > .16)[:,:,None], [0.19,0.15,0.13], [0.88,0.82,0.72]) * grain[:,:,None]
            elif index == 200:
                surface[:,:,:3] = np.where(((x//7)%2 == 0)[:,:,None], [0.91,0.65,0.19], [0.27,0.19,0.13]) * grain[:,:,None]
            elif index == 192:
                surface[:,:,:3] *= (0.86 + 0.15*((x//3 + y//4)%2))[:,:,None]
            elif index == 199:
                surface[2:15:5,2:30:7,:3] = [0.89,0.77,0.60]
            else:
                surface[:,:,:3] *= (0.92 + .12*(patches > 0))[:,:,None]
        put(index,surface)
    # Pelagens: grandes massas de valor permitem reconhecer o animal mesmo à distância.
    # Mantém a textura do coelho no tile 198.
    field = np.sin(x*.20+np.sin(y*.27)*1.25)+.72*np.cos(y*.36-x*.12)
    stroke = np.sin((x+y//3)*1.6)*.020 + rng.normal(0,.016,(32,32))
    for index,base in [(195,(.53,.282,.156)),(197,(.66,.47,.31)),(219,(.18,.135,.112)),
                       (220,(.286,.247,.23)),(221,(.305,.212,.15)),(222,(.80,.72,.60)),
                       (194,(.37,.285,.22)),(199,(.61,.405,.235)),(192,(.83,.79,.69)),(193,(.90,.86,.76))]:
        tile=np.ones((32,32,4))
        tone=1.02+.08*np.cos((y-8)*.13)+.046*field+stroke
        tile[:,:,:3]=np.asarray(base)*tone[:,:,None]
        if index==193:
            # Grandes manchas escuras de contorno irregular na pelagem malhada.
            tile[:,:,:3]=np.where((field>.22)[:,:,None],[.16,.143,.13],base)*tone[:,:,None]
        elif index==192:
            tufts=np.floor((np.cos(x*.87+np.sin(y*.76))+np.sin(y*.81))*1.5)/3
            tile[:,:,:3]*=(1+tufts*.075)[:,:,None]
        elif index==199:
            for px,py in [(4,8),(10,5),(17,9),(25,6),(13,13),(28,12)]:
                tile[py:py+2,px:px+3,:3]=[.82,.68,.48]
        elif index==219:
            tile[:,:,:3]*=(1+.09*np.sin(x*1.2+y*.16))[:,:,None]
        put(index,tile)
    for index,base in [(223,(.59,.64,.64)),(224,(.49,.29,.183)),(225,(.69,.47,.27))]:
        tile=np.ones((32,32,4))
        shoulder=np.exp(-((x-7)/7)**2-((y-11)/9)**2)
        flank=np.exp(-((x-22)/7)**2-((y-18)/8)**2)
        value=1+.14*shoulder-.1*flank+.07*np.cos(y*.17)+stroke
        tile[:,:,:3]=np.asarray(base)*value[:,:,None]
        if index==223:
            for dx,dy,rad in [(5,12,2),(9,16,3),(18,14,3),(25,16,2),(22,21,2),(13,23,2),(5,22,2),(29,9,2)]:
                tile[:,:,:3]+=np.exp(-((x-dx)**2+(y-dy)**2)/(rad**2))[:,:,None]*.13
        if index==224:
            piebald = np.cos(x*.20+.55*np.cos(y*.4))+np.sin(y*.21+.35*np.sin(x*.5))
            tile[:,:,:3]=np.where((piebald>.32)[:,:,None],np.asarray([.89,.84,.74])*value[:,:,None],tile[:,:,:3])
        put(index,tile)
    # Pedra lisa sem cruz de rejunte e tijolos com variação entre peças, não entre pixels.
    for index in (22,23):
        tile=np.ones((32,32,4))
        if index==22:
            variation=.016*np.cos(x*.2+y*.12)+rng.normal(0,.010,(32,32))
            tile[:,:,:3]=np.asarray([.59,.60,.58])+variation[:,:,None]
        else:
            for row in range(4):
                for px in range(32):
                    col=(px+(row%2)*8)%32
                    brick=(col//16+row*2)
                    color=np.asarray([.57,.295,.21])+(.025*np.sin(brick*17))
                    for py in range(row*8,row*8+8):
                        v=(1.07 if py%8==0 else .94 if py%8==6 else 1.0)+rng.normal(0,.023)
                        tile[py,px,:3]=np.asarray([.64,.60,.50]) if py%8==7 or col%16==15 else color*v
        put(index,tile)
    # Granulado seco e concreto de grão fechado, sem contorno artificial nas juntas.
    for index,base,rough in [(217,(.69,.67,.59),.048),(218,(.59,.59,.565),.012)]:
        tile=np.ones((32,32,4))
        variation=rng.normal(0,rough,(32,32))+.017*np.sin(x*.37)*np.cos(y*.3)
        tile[:,:,:3]=np.asarray(base)+variation[:,:,None]
        put(index,tile)
    wood=(.53,.33,.18); gold=(.96,.66,.14); amber=(.74,.42,.085)
    c=C()
    c.rect(0,0,15,15,(.22,.14,.11)); c.rect(0,0,15,1,wood); c.rect(0,14,15,15,wood)
    for row in [2,9]:
        for xx,hh,col in [(2,4,(.57,.22,.21)),(5,5,(.23,.46,.39)),(8,4,(.67,.46,.22)),(11,5,(.27,.37,.53))]:
            c.rect(xx,row+5-hh,xx+1,row+4,col); c.set(xx,row+3,shade(col,1.45))
    c.rect(0,7,15,8,wood); put(226,c.a)
    for tid in [227,228,229,234]:
        c=C(); noisy(c,(.68,.49,.255),.075,tid)
        for yy in range(2,16,4):
            c.line(0,yy,15,yy,(.52,.34,.17))
            c.line(1,yy+1,14,yy+1,(.78,.59,.33))
        if tid!=228:
            c.rect(5,8,11,10,(.24,.16,.095))
            c.line(4,11,12,11,wood)
        if tid==229:
            c.line(4,10,12,10,gold); c.rect(5,11,6,14,amber); c.rect(9,10,10,12,gold)
        if tid==234:
            for yy in (2,6,13): c.rect(2,yy,12,yy,(.80,.62,.34))
        put(tid,c.a)
    for tid in [230,231]:
        c=C(); c.poly([(6,4),(9,4),(9,7),(13,10),(13,13),(11,15),(4,15),(2,13),(2,10),(6,7)],(.48,.69,.72),.80)
        c.poly([(4,10),(11,10),(12,12),(10,14),(5,14),(4,13)],gold if tid==231 else (.73,.88,.90),1.0 if tid==231 else .62)
        c.rect(5,3,10,4,(.75,.89,.9)); c.line(4,10,4,12,(.94,.98,.97))
        if tid==231: c.rect(6,1,9,3,wood)
        put(tid,c.a)
    c=C()
    for xx,yy in [(3,7),(7,4),(10,8),(6,11)]:
        c.poly([(xx-2,yy-1),(xx,yy-3),(xx+3,yy-2),(xx+3,yy+1),(xx+1,yy+3),(xx-2,yy+2)],gold)
        c.rect(xx,yy-1,xx+1,yy+1,amber)
    put(232,c.a)
    c=C(); c.line(3,13,12,2,(.80,.83,.79)); c.line(12,12,6,2,(.54,.64,.64))
    c.rect(1,11,5,14,(.68,.36,.24)); c.rect(10,10,14,13,(.68,.36,.24)); c.set(7,8,gold)
    put(233,c.a)
    blade_colors = [(0.57,0.39,0.24), (0.49,0.53,0.54), (0.65,0.74,0.78),
                    (0.76,0.57,0.25), (0.31,0.73,0.72), (0.68,0.49,0.45),
                    (0.44,0.29,0.60), (0.48,0.34,0.23)]
    for index, color in enumerate(blade_colors, 209):
        surface = np.ones((32,32,4))
        facets = np.where((x < 5) | (x > 26), 1.31, np.where(x < 16, 1.07, 0.83))
        facets *= 1.0 + 0.055 * np.sin((x + y) * 1.2)
        if index == 215:
            facets[(abs(x-16) <= 1) & ((y % 9) < 6)] *= 1.6
        surface[:,:,:3] = np.asarray(color) * facets[:,:,None]
        put(index, surface)
    village_tiles(put)
    for species in range(8):
        put(87+species, regional_meat(species, False))
        put(102+species, regional_meat(species, True))
    linen = (.92, .82, .62)
    c = C()
    c.rect(4,2,11,13,wood)
    for row in range(4,12):
        c.rect(3,row,12,row,linen if row%2 else (.74,.61,.48))
    c.rect(13,10,13,14,linen)
    put(202,c.a)
    c = C()
    c.rect(1,1,14,14,wood)
    c.rect(2,2,13,13,gold)
    c.rect(3,3,12,12,linen)
    c.poly([(3,12),(6,6),(9,10),(11,8),(12,12)],(.23,.39,.28))
    c.rect(9,4,10,5,(.82,.42,.19))
    put(203,c.a)
    c = C()
    for i in range(10):
        c.rect(i+1,13-i,i+2,14-i,wood)
    c.rect(9,4,11,6,gold)
    c.poly([(9,3),(14,1),(13,5),(12,6)],linen)
    c.rect(12,1,14,3,(.62,.16,.12))
    put(204,c.a)
    inventory_art(atlas,put)
    for index in [*range(192,202),*range(219,225)]:
        row,col=divmod(index,16)
        coat_detail(index,atlas[row*32:row*32+32,col*32:col*32+32],x,y)
    return grade_atlas(atlas)

# ---------------------------------------------------------------- áudio
SR = 16000

def _t(n): return np.arange(n) / SR
def _noise(n, seed): return np.random.default_rng(seed).uniform(-1, 1, n)
def _filt(x, kind, fc):
    from scipy.signal import butter, lfilter
    b, a = butter(2, np.array(fc) / (SR / 2), kind)
    return lfilter(b, a, x)
def _env(n, attack, decay):
    t = _t(n); e = np.exp(-t * decay)
    k = max(1, int(attack * SR)); e[:k] *= np.linspace(0, 1, k)
    return e
def _finish(x, peak=0.85):
    x = x - np.mean(x)
    m = np.max(np.abs(x)) + 1e-9
    x = x / m * peak
    f = min(len(x) // 4, int(0.01 * SR))
    x[-f:] *= np.linspace(1, 0, f)
    return x

def mat_hit(kind, dur, seed, boom=1.0):
    n = int(dur * SR); t = _t(n); nz = _noise(n, seed)
    if kind == 'stone':
        x = _filt(nz, 'band', [1200, 5500]) * _env(n, 0.001, 38) + 0.5 * np.sin(2 * np.pi * 680 * t) * _env(n, 0.0005, 70)
    elif kind == 'dirt':
        x = _filt(nz, 'low', 900) * _env(n, 0.002, 28) + 0.7 * np.sin(2 * np.pi * 110 * t) * _env(n, 0.001, 40) * boom
    elif kind == 'wood':
        x = 0.9 * np.sin(2 * np.pi * 190 * t) * _env(n, 0.0007, 45) + 0.5 * _filt(nz, 'band', [500, 2600]) * _env(n, 0.001, 60)
    elif kind == 'sand':
        x = _filt(nz, 'band', [2000, 6500]) * _env(n, 0.012, 16)
    elif kind == 'grass':
        x = _filt(nz, 'band', [900, 4200]) * _env(n, 0.018, 18) * 0.8
    else:  # glass
        x = sum(np.sin(2 * np.pi * f * t) * _env(n, 0.0004, d) for f, d in ((2400, 22), (3100, 30), (3900, 40))) / 2.5 + 0.3 * _filt(nz, 'high', 3000) * _env(n, 0.0005, 80)
    return _finish(x)

def soft_foley(name, seconds, seed):
    # Coelho: dois contatos de pata em folhas. Veado: expiração nasal curta.
    n=int(SR*seconds)
    t=_t(n)
    air=_filt(_noise(n,seed),'band',[850,3600])
    if name=='rabbit':
        env=np.exp(-((t-.04)/.027)**2)+.50*np.exp(-((t-.135)/.045)**2)
    else:
        env=np.sin(np.pi*t/seconds)**1.3*(.6+.4*np.exp(-((t-.15)/.08)**2))
    return _finish(air*env,.53)

def build_sfx():
    clips = {}
    for i, m in enumerate(['stone', 'dirt', 'wood', 'sand', 'grass', 'glass']):
        clips['dig_' + m] = mat_hit(m, 0.10, 10 + i)
        clips['break_' + m] = mat_hit(m, 0.24, 30 + i, 1.4)
        clips['place_' + m] = mat_hit(m, 0.12, 50 + i, 1.2)
    t = _t(int(0.12 * SR)); f = 560 + 900 * (t / t[-1])
    clips['pickup'] = _finish(np.sin(2 * np.pi * np.cumsum(f) / SR) * _env(len(t), 0.002, 14))
    n = int(0.3 * SR); t = _t(n); f = 320 - 200 * (t / t[-1])
    clips['hurt'] = _finish((np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * 0.5 + 0.6 * _filt(_noise(n, 71), 'low', 1600)) * _env(n, 0.001, 9))
    n = int(0.4 * SR); t = _t(n)
    clips['splash'] = _finish(_filt(_noise(n, 72), 'band', [400, 3200]) * _env(n, 0.01, 8))
    n = int(0.035 * SR); clips['click'] = _finish(_filt(_noise(n, 73), 'band', [1500, 6000]) * _env(n, 0.0003, 120))
    n = int(0.28 * SR); e = np.zeros(n)
    for k in range(3):
        s = int(k * 0.085 * SR); m = int(0.04 * SR)
        e[s:s + m] += _noise(m, 80 + k) * np.exp(-_t(m) * 90)
    clips['eat'] = _finish(_filt(e, 'band', [800, 4500]))

    n = int(0.22 * SR); t = _t(n)
    clips['craft'] = _finish((np.sin(2 * np.pi * 880 * t) * _env(n, 0.001, 18) + 0.7 * np.sin(2 * np.pi * 1320 * np.maximum(t - 0.07, 0)) * (t > 0.07) * _env(n, 0.001, 16)))
    n = int(0.14 * SR); t = _t(n)
    clips['open'] = _finish(np.sin(2 * np.pi * 150 * t) * _env(n, 0.002, 30) + 0.4 * _filt(_noise(n, 75), 'low', 700) * _env(n, 0.002, 40))
    n = int(0.7 * SR); t = _t(n); f = 420 - 360 * (t / t[-1]) ** 0.7
    clips['death'] = _finish(np.sin(2 * np.pi * np.cumsum(f) / SR) * _env(n, 0.004, 3.5))
    n = int(0.16 * SR); t = _t(n); f = 400 + 500 * (t / t[-1])
    clips['jump'] = _finish(_filt(_noise(n, 76), 'band', [300, 1800]) * _env(n, 0.01, 22) * 0.6)
    clips['animal_rabbit'] = soft_foley('rabbit',.26,133)
    clips['animal_deer'] = soft_foley('deer',.74,134)
    return clips

# ---------------------------------------------------------------- saída
def write_gd(path, text):
    with open(path, 'w', encoding='utf-8') as f: f.write(text)

def frontier(t):
    from medieval import Panel, temper
    if t in SHELLS:
        return egg(t)
    if t == 365:
        # Rios de rocha quente. Domínio periódico em ambas as direções.
        z,x = np.indices((64,64))
        x,z = x//2*np.pi/16, z//2*np.pi/16
        ridge = np.abs(np.sin(x+np.cos(z*2)*.7)+np.sin(z*2+np.sin(x*3)*.31)*.6)
        heat = np.abs(np.sin(2*z+x)+.65*np.cos(3*x-2*z))
        q = np.minimum(ridge,heat*.84)
        pal = np.array([[255,230,108,255],[255,163,30,255],[244,84,15,255],
                        [196,45,17,255],[121,33,28,255],[68,26,32,255]],np.float32)/255
        return pal[np.digitize(q,[.065,.155,.25,.39,.58])]
    a = Panel()
    p,l = a.p,a.l
    if t == 358:
        p('733921',7,15,19,5,28,12,38,12,46,5,58,15,51,26,54,39,59,47,48,57,37,52,29,59,22,54,10,55,5,45,13,36,15,24)
        p('b06435',7,15,19,5,28,12,38,12,46,5,56,15,47,24,50,39,54,46,45,50,34,46,28,54,19,48,9,50,15,39,19,24)
        l('edaa5d',4,9,15,19,8,27,15,39,15,45,10)
        for x,y in ((19,28),(17,36),(24,43),(31,42),(39,37),(43,30)):
            l('773622',3,x,y,x+4,y+2)
    else:
        l('aa7446',3,15,34,24,52,40,52,49,34)
        p('852033',9,15,18,6,31,3,47,7,55,16,54,30,43,43,20,43,9,30)
        p('d34a32',10,15,20,6,31,3,42,10,44,27,38,40,21,39,10,28)
        p('ffca64',17,11,26,5,21,20,24,38,19,35,15,22)
        p('ffbd51',32,5,38,8,44,18,42,30,37,39,38,19)
        l('ffeaaa',4,25,11,30,8)
        l('733224',5,12,29,22,35,32,29,42,35,52,29)
        l('ffda76',3,12,27,22,33,32,27,42,33,52,27)
        p('8f442a',22,49,42,49,39,60,25,60)
        l('ecac57',4,22,51,42,51)
        l('ffcc62',4,32,44,32,47)
    return temper(a.result())


def complete_atlas():
    # Reutiliza os mesmos moldes do suporte a pacotes externos em vez de duplicar receitas.
    base = master_atlas(build_atlas())
    with tempfile.TemporaryDirectory() as root:
        src, dst = (os.path.join(root,p) for p in ('base.png','extras.png'))
        reduce_art(base,32).save(src)
        subprocess.run([os.environ.get('GODOT','godot'),'--headless','--audio-driver','Dummy',
                        '--path',ROOT,'--script','res://tools/bake_details.gd','--',src,dst],
                       check=True,timeout=80,env=dict(os.environ,APPDATA=root,LOCALAPPDATA=root,
                       XDG_DATA_HOME=root), creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
        with Image.open(dst) as img:
            molds = np.asarray(img.convert('RGBA'),dtype=np.float32)/255
    master = np.zeros((32*64,16*64,4),np.float32)
    for t in range(512):
        y,x = divmod(t,16)
        detail = molds[y*32:y*32+32,x*32:x*32+32]
        if 358 <= t <= 365:
            master[y*64:y*64+64,x*64:x*64+64] = frontier(t)
            continue
        if not detail[...,3].any():
            continue
        hi = base[y*64:y*64+64,x*64:x*64+64]
        if not hi.size or not hi[...,3].any() or 173<=t<=182:
            hi = detail.repeat(2,0).repeat(2,1)
        master[y*64:y*64+64,x*64:x*64+64] = egg(t) if t in SHELLS else polish(t,style(t,hi))
    # Uma única quantização de origem para permitir reproduzir qualquer redução.
    return np.rint(master*255)/255


def main():
    master = complete_atlas()
    os.makedirs(os.path.join(ROOT, 'assets', 'textures'), exist_ok=True)
    data = 'extends RefCounted\n## Gerado por tools/gen_assets.py. Grade 16 × 16, três densidades.\n'
    mask = io.BytesIO()
    Image.fromarray(canopy_mask()).save(mask,'PNG',optimize=True)
    data += 'const CANOPY_MASK := "%s"\n' % base64.b64encode(mask.getvalue()).decode('ascii')
    for size, key in [(64,'PNG_64'),(32,'PNG_B64'),(16,'PNG_16')]:
        img = reduce_art(master[:1024], size)
        strip = io.BytesIO()
        extras = reduce_art(master[1024:],size)
        extras.save(strip,'PNG',optimize=True)
        # Faixa 358..365 independente para o compacto WebGL.
        living = io.BytesIO()
        extras.crop((6*size,6*size,14*size,7*size)).save(living,'PNG',optimize=True)
        data += 'const BRISA_%d := "%s"\n' % (size,base64.b64encode(living.getvalue()).decode('ascii'))
        data += 'const EXTRA_%d := "%s"\n' % (size,base64.b64encode(strip.getvalue()).decode('ascii'))
        buf = io.BytesIO()
        img.save(buf, 'PNG', optimize=True)
        if size == 32:
            with open(os.path.join(ROOT, 'assets', 'textures', 'atlas.png'), 'wb') as f:
                f.write(buf.getvalue())
        b64 = base64.b64encode(buf.getvalue()).decode('ascii')
        data += 'const %s := "%s"\n' % (key, b64)
        print(size, 'px:',len(buf.getvalue()), 'bytes PNG')
    write_gd(os.path.join(ROOT, 'scripts', 'voxel', 'atlas_data.gd'),data)
    if '--atlas-only' in sys.argv:
        return
    clips = build_sfx()
    lines = ['extends RefCounted', '## Efeitos sonoros sintetizados por tools/gen_assets.py (PCM 8 bits com sinal, mono).', '',
             'const MIX_RATE := %d' % SR, '', 'const CLIPS := {']
    total = 0
    for name, x in clips.items():
        pcm = (np.clip(x, -1, 1) * 126).astype(np.int8).tobytes(); total += len(pcm)
        lines.append('    "%s": "%s",' % (name, base64.b64encode(pcm).decode('ascii')))
    lines.append('}')
    write_gd(os.path.join(ROOT, 'scripts', 'audio', 'sfx_data.gd'), '\n'.join(lines) + '\n')
    print(len(clips), 'sons;', total, 'bytes PCM')

if __name__ == '__main__':
    main()
