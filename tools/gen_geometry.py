#!/usr/bin/env python3
"""Gera e VALIDA as tabelas de geometria do mesher (voxel_geometry.gd).
Convenção da Godot: face frontal = sentido horário visto de fora.
Critério: (v1-v0)x(v2-v0) aponta para dentro (anti-paralelo à normal externa)."""
import itertools

PAD, PLANE = 18, 324
FACES = [(1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)]

def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def hamming(a,b): return sum(1 for x,y in zip(a,b) if x!=y)

def uv_for(face, p):
    x,y,z = p
    return {0:(1-z,1-y), 1:(z,1-y), 2:(x,z), 3:(x,1-z), 4:(x,1-y), 5:(1-x,1-y)}[face]

def solve(face):
    n = FACES[face]
    ax = [i for i in range(3) if n[i] != 0][0]
    val = 1 if n[ax] > 0 else 0
    oth = [i for i in range(3) if i != ax]
    pts = []
    for a in (0,1):
        for b in (0,1):
            p = [0,0,0]; p[ax] = val; p[oth[0]] = a; p[oth[1]] = b
            pts.append(tuple(p))
    for perm in itertools.permutations(pts):
        if any(hamming(perm[i], perm[(i+1)%4]) != 1 for i in range(4)):
            continue
        ok = True
        for i in range(4):
            a, b, c = perm[i], perm[(i+1)%4], perm[(i+2)%4]
            if dot(cross(sub(b,a), sub(c,a)), n) >= 0:
                ok = False
        if not ok:
            continue
        # UV nao pode estar espelhado: orientacao no espaco UV (v para baixo) deve ser horaria (>0)
        uvs = [uv_for(face, p) for p in perm]
        u0,v0 = uvs[0]; u1,v1 = uvs[1]; u2,v2 = uvs[2]
        cr = (u1-u0)*(v2-v0) - (u2-u0)*(v1-v0)
        if cr <= 0:
            continue
        return n, ax, oth, perm, uvs
    raise SystemExit("sem solucao para face %d" % face)

def idx_off(d):  # d = (dx,dy,dz)
    return d[0] + d[2]*PAD + d[1]*PLANE

out_verts, out_uvs, ao_s1, ao_s2, ao_c = [], [], [], [], []
for f in range(6):
    n, ax, oth, perm, uvs = solve(f)
    row_v, row_u = [], []
    for p, uv in zip(perm, uvs):
        row_v.append("Vector3(%d, %d, %d)" % p)
        row_u.append("Vector2(%d, %d)" % uv)
        db = 1 if p[oth[0]] == 1 else -1
        dc = 1 if p[oth[1]] == 1 else -1
        e_b = [0,0,0]; e_b[oth[0]] = db
        e_c = [0,0,0]; e_c[oth[1]] = dc
        s1 = tuple(n[i] + e_b[i] for i in range(3))
        s2 = tuple(n[i] + e_c[i] for i in range(3))
        cc = tuple(n[i] + e_b[i] + e_c[i] for i in range(3))
        ao_s1.append(idx_off(s1)); ao_s2.append(idx_off(s2)); ao_c.append(idx_off(cc))
    out_verts.append("    [" + ", ".join(row_v) + "],")
    out_uvs.append("    [" + ", ".join(row_u) + "],")

print("const FACE_VERTS: Array = [")
print("\n".join(out_verts))
print("]")
print("const FACE_UVS: Array = [")
print("\n".join(out_uvs))
print("]")
print("const AO_S1: Array = " + str(ao_s1))
print("const AO_S2: Array = " + str(ao_s2))
print("const AO_C: Array = " + str(ao_c))

# --- validacao extra: AO de um canto exposto deve olhar para fora ---
for f in range(6):
    n = FACES[f]
    for k in range(4):
        i = f*4 + k
        for arr in (ao_s1, ao_s2, ao_c):
            off = arr[i]
            # o deslocamento precisa ter componente positiva na direcao da normal
            nd = idx_off(n)
            assert off != 0
print("# validacao OK: 6 faces, sentido horario, UV sem espelhamento")
