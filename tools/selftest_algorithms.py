#!/usr/bin/env python3
"""Testes numéricos (em Python) das mesmas fórmulas usadas no GDScript:
indexação do array acolchoado do mesher, culling de faces, tabelas de AO e colisão AABB.
Não substituem o teste na Godot, mas validam a matemática independentemente do motor."""
import math, random
import numpy as np

# ---------------------------------------------------------------- 1) array acolchoado + culling
def build_padded(own, xm, xp, zm, zp):
    pad = bytearray()
    zero_row = bytes(18)
    for _ in range(18): pad += zero_row
    for y in range(128):
        yo = y << 8
        pad.append(0); pad += bytes(zm[yo+240:yo+256]); pad.append(0)
        for z in range(16):
            o = (z << 4) + yo
            pad.append(xm[o+15]); pad += bytes(own[o:o+16]); pad.append(xp[o])
        pad.append(0); pad += bytes(zp[yo:yo+16]); pad.append(0)
    for _ in range(18): pad += zero_row
    return np.frombuffer(bytes(pad), dtype=np.uint8)

rng = np.random.default_rng(7)
W = 48
world = (rng.random((W, 128, W)) < 0.25).astype(np.uint8)       # [x][y][z]
def chunk_of(cx, cz):
    arr = np.zeros(32768, np.uint8)
    for z in range(16):
        for x in range(16):
            for y in range(128):
                arr[x + (z << 4) + (y << 8)] = world[cx*16+x, y, cz*16+z]
    return arr
own, xm, xp, zm, zp = chunk_of(1,1), chunk_of(0,1), chunk_of(2,1), chunk_of(1,0), chunk_of(1,2)
pad = build_padded(own, xm, xp, zm, zp)
assert pad.size == 18*130*18, pad.size
bad = 0
for _ in range(20000):
    x = random.randint(-1, 16); z = random.randint(-1, 16); y = random.randint(0, 127)
    if (x in (-1, 16)) and (z in (-1, 16)): continue      # cantos nao sao usados nas faces
    p = pad[(x+1) + (z+1)*18 + (y+1)*324]
    wv = world[16 + x, y, 16 + z]
    if p != wv: bad += 1
assert bad == 0, "indices do array acolchoado incorretos: %d" % bad
# y = -1 e y = 128 sao ar
assert pad[(5+1) + (5+1)*18 + 0] == 0 and pad[(5+1) + (5+1)*18 + 129*324] == 0
print("OK  array acolchoado 18x130x18 (indices e bordas dos vizinhos)")

FACE_OFF = [1, -1, 324, -324, 18, -18]
DIRS = [(1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)]
faces_pad = 0
for y in range(128):
    for z in range(16):
        for x in range(16):
            idx = (x+1) + (z+1)*18 + (y+1)*324
            if pad[idx] == 0: continue
            for f in range(6):
                if pad[idx + FACE_OFF[f]] == 0: faces_pad += 1
faces_ref = 0
for y in range(128):
    for z in range(16):
        for x in range(16):
            if world[16+x, y, 16+z] == 0: continue
            for (dx,dy,dz) in DIRS:
                yy = y+dy
                nb = 0 if (yy < 0 or yy >= 128) else world[16+x+dx, yy, 16+z+dz]
                if nb == 0: faces_ref += 1
assert faces_pad == faces_ref, (faces_pad, faces_ref)
print("OK  culling de faces identico ao calculo direto no mundo (%d faces)" % faces_pad)

# ---------------------------------------------------------------- 2) tabelas de AO
import re, os
src = open(os.path.join(os.path.dirname(__file__), "..", "scripts", "voxel", "voxel_geometry.gd"), encoding="utf-8").read()
def arr(name):
    m = re.search(r"const %s: Array = \[([^\]]*)\]" % name, src)
    return [int(v) for v in m.group(1).split(",")]
AO_S1, AO_S2, AO_C = arr("AO_S1"), arr("AO_S2"), arr("AO_C")
verts = re.findall(r"\[(Vector3\([^\]]*)\]", src)
V = [[tuple(int(c) for c in v.split(",")) for v in re.findall(r"Vector3\(([^)]*)\)", row)] for row in verts[:6]]
def decode(off):
    for dy in (-1,0,1):
        for dz in (-1,0,1):
            for dx in (-1,0,1):
                if dx + dz*18 + dy*324 == off: return (dx,dy,dz)
    raise AssertionError(off)
for f in range(6):
    n = DIRS[f]
    for k in range(4):
        p = V[f][k]; i = f*4 + k
        cells = [decode(AO_S1[i]), decode(AO_S2[i]), decode(AO_C[i])]
        assert len(set(cells)) == 3
        for c in cells:
            # a celula vizinha precisa estar do lado de fora da face e tocar o vertice
            assert sum(a*b for a,b in zip(c, n)) == 1, (f,k,c)
            for ax in range(3):
                assert p[ax] in (c[ax], c[ax]+1), (f,k,c,p)
print("OK  tabelas de AO: celulas laterais/canto tocam o vertice e ficam fora da face")

# ---------------------------------------------------------------- 3) colisao AABB
EPS = 0.001
class Body:
    def __init__(s, solid, pos, half_w=0.3, height=1.8):
        s.solid = solid; s.pos = list(pos); s.hw = half_w; s.h = height
        s.on_floor = False; s.bx = s.by = s.bz = False
    def move(s, m):
        s.bx = s.by = s.bz = False; s.on_floor = False
        mm = max(abs(m[0]), abs(m[1]), abs(m[2]))
        steps = max(1, math.ceil(mm / 0.4))
        st = [v/steps for v in m]
        for _ in range(steps):
            s.axis(1, st[1]); s.axis(0, st[0]); s.axis(2, st[2])
    def axis(s, ax, amount):
        if amount == 0.0: return
        p = list(s.pos); p[ax] += amount
        lo, hi = -s.hw, s.hw
        if ax == 1: lo, hi = 0.0, s.h
        x0 = math.floor(p[0]-s.hw); x1 = math.ceil(p[0]+s.hw)-1
        y0 = math.floor(p[1]);      y1 = math.ceil(p[1]+s.h)-1
        z0 = math.floor(p[2]-s.hw); z1 = math.ceil(p[2]+s.hw)-1
        hit = False; limit = 0.0; cur = s.pos[ax]
        for by in range(y0, y1+1):
            for bz in range(z0, z1+1):
                for bx in range(x0, x1+1):
                    if not s.solid(bx, by, bz): continue
                    coord = (bx, by, bz)[ax]
                    if amount > 0:
                        if coord < cur + hi - 0.02: continue
                        lim = coord - hi - EPS
                        if not hit or lim < limit: limit = lim
                        hit = True
                    else:
                        if coord + 1 > cur + lo + 0.02: continue
                        lim = coord + 1 - lo + EPS
                        if not hit or lim > limit: limit = lim
                        hit = True
        if hit:
            p[ax] = max(limit, cur) if amount > 0 else min(limit, cur)
            if ax == 0: s.bx = True
            elif ax == 1:
                s.by = True
                if amount < 0: s.on_floor = True
            else: s.bz = True
        s.pos = p

floor_ = lambda x, y, z: y <= 4                                   # chao: topo em y = 5
b = Body(floor_, (0.5, 10.0, 0.5)); vy = 0.0
for _ in range(120):
    vy = max(vy - 28*(1/60), -55); b.move((0, vy/60, 0))
    if b.on_floor: vy = 0
assert abs(b.pos[1] - 5.001) < 1e-6 and b.on_floor, b.pos
print("OK  queda e pouso no chao (y = %.3f)" % b.pos[1])

wall = lambda x, y, z: y <= 4 or (x == 3 and 5 <= y <= 7)
b = Body(wall, (0.5, 5.001, 0.5))
for _ in range(120):
    b.move((4.3/60, -0.0075, 0))
assert abs(b.pos[0] - (3 - 0.3 - EPS)) < 1e-6 and b.on_floor, b.pos
print("OK  parada contra parede (x = %.3f), continua no chao" % b.pos[0])

b = Body(wall, (0.5, 5.001, 0.5)); z0 = b.pos[2]
for _ in range(120): b.move((4.3/60, -0.0075, 2.0/60))
assert b.pos[2] > z0 + 1.5 and abs(b.pos[0] - 2.699) < 1e-6, b.pos
print("OK  desliza ao longo da parede (z avancou %.2f)" % (b.pos[2]-z0))

ceil_ = lambda x, y, z: y <= 4 or y == 8
b = Body(ceil_, (0.5, 5.001, 0.5))
b.move((0, 3.0, 0))
assert abs(b.pos[1] - (8 - 1.8 - EPS)) < 1e-6 and b.by, b.pos
print("OK  batida no teto (y = %.3f)" % b.pos[1])

thin = lambda x, y, z: y == 0
b = Body(thin, (0.5, 3.0, 0.5)); b.move((0, -80*0.05, 0))
assert b.pos[1] >= 1.0 - 1e-6 and b.on_floor, b.pos
print("OK  sem tunelamento em queda rapida (y = %.3f)" % b.pos[1])

# repouso: 600 quadros com gravidade minima, sempre no chao e sem deriva
b = Body(floor_, (0.5, 5.001, 0.5)); flips = 0
for _ in range(600):
    b.move((0, -28*(1/60)*(1/60), 0))
    if not b.on_floor: flips += 1
assert flips == 0 and abs(b.pos[1] - 5.001) < 1e-9
print("OK  repouso estavel (600 quadros, on_floor sempre verdadeiro)")
print("TUDO OK")
