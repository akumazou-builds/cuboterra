"""Acabamento da oficina, unificado antes da redução e da criação dos mipmaps."""
import numpy as np
from PIL import Image, ImageFilter
from medieval import Panel, METALS, BRASS, HIDE, equipment, temper
from geodes import VEINS

def timber(tile):
    a = Panel()
    p,l = a.p,a.l
    iron = METALS[1]
    a.d.rectangle((0,0,63,63),"#43272a")
    for y in range(0,64,16):
        p(HIDE[1],0,y,63,y,63,y+14,0,y+14)
        l(HIDE[2],4,0,y+3,63,y+3)
        l("bc7b43",2,0,y,63,y)
        for i in (4,10):
            j = (i*13+y*7)%45
            l("794224",2,j,y+i,j+7,y+i+2,j+19,y+i+2)
    if tile in (33,34,122,123,124):
        for x in [3,55]:
            p(iron[0],x-2,0,x+7,0,x+7,63,x-2,63)
            l(iron[1],5,x+2,0,x+2,63)
            l(iron[2],1,x,0,x,63)
            for y in (8,38,55):
                l(BRASS[2],3,x+1,y,x+3,y)
        if tile==34:
            l(HIDE[0],5,0,24,63,24)
            p(BRASS[0],21,18,42,18,42,35,32,45,21,35)
            p(BRASS[2],24,20,39,20,39,33,32,41,24,33)
            l(BRASS[3],3,25,22,38,22)
            l("351e27",5,31,28,31,35)
    else:
        for x in (1,21,41,62) if tile==29 else (5,57):
            l("4f2a21",5,x,0,x,63)
            l("ca8c4f",2,x+3,0,x+3,63)
        for y in (1,21,41,62) if tile==29 else (4,58):
            l("492128",4,0,y,63,y)
            l("d18d48",2,0,y+2,63,y+2)
            for x in (5,57):
                l(iron[2],3,x-1,y,x+1,y)
    return np.asarray(a.im)/255.


def masonry(tile):
    a = Panel()
    p,l = a.p,a.l
    stone = ("312937","494553","5f5a62","817b78","b2a599")
    brick = ("582f30","7f3f33","9c4a36","b4613f","ce8957")
    d,s,m,h,f = brick if tile in (23,239) else stone
    a.d.rectangle((0,0,63,63),"#"+d)
    rng = np.random.default_rng(tile*913)
    for y in range(0,64,16):
        for x in range(-(y%32),64,32):
            c = (s,m,m,h)[rng.integers(4)]
            p(c,x,y+4,x+4,y,x+26,y,x+30,y+3,x+30,y+12,x+26,y+14,x+3,y+14,x,y+11)
            l(h,2,x+1,y+8,x+2,y+3,x+5,y+1,x+25,y+1)
            l(f,1,x+4,y+1,x+13,y+1)
            l(s,2,x+18,y+13,x+27,y+13,x+29,y+10)
            if rng.random()<.52:
                l(s,2,x+22,y+1,x+19,y+5,x+16,y+6)
    if tile in (31,32):
        p(d,8,58,8,30,19,16,44,16,55,30,55,58)
        l(h,4,6,58,6,29,18,14,45,14,57,29,57,57)
        p("211c27",13,56,13,32,22,21,41,21,50,32,50,56)
        if tile==32:
            for x,hgt in [(19,14),(27,22),(38,17),(44,10)]:
                p("de4926",x-6,55,x,55-hgt,x+6,55)
                p("ffbf41",x-5,55,x,60-hgt,x+5,55)
            for x in range(17,49,10):
                l(d,3,x,40,x,56)
            l(m,3,11,40,52,40)
    return np.asarray(a.im)/255.


def style(tile, cell):
    # Valores quantizados em pinceladas, repetíveis nas duas bordas.
    if tile in (23,31,32,238,239):
        cell = masonry(tile)
    if tile in (29,30,33,34):
        cell = timber(tile)
    if 321 <= tile <= 324:
        return equipment(tile)
    if tile in (44,45):
        # Esporos no chão, com haste delgada e borda no tom das lamelas.
        mini = np.zeros_like(cell)
        sample = np.asarray(Image.fromarray((cell*255+.5).astype(np.uint8)).resize(
            (38,39) if tile==44 else (28,29),Image.Resampling.NEAREST))/255.
        h,w = sample.shape[:2]
        mini[64-h:,32-w//2:32+w//2] = sample
        shadow = (mini[...,3]>.5)&(mini[...,:3].max(axis=2)<.23)
        mini[shadow,:3] = [.38,.18,.15]
        return mini
    if tile in VEINS or 59<=tile<=70 or 128<=tile<=167 or tile in (191,205,206):
        return cell
    part = cell.copy()
    rgb,alpha = part[...,:3],part[...,3]
    y,x = np.indices((64,64))
    v = rgb @ [.25,.62,.13]
    grain = ((x//4 + 7*(y//3) + (x//8)*(y//8)*5)%13)
    stroke = np.select([grain<2,grain>10],[.034,-.032],0.)
    if tile in (0,1,2,3,4,5,6,7,8,9,15,16,17,18,19,20,21,22,25,26,35,40,43,46,47,74,75,184,185):
        # Superfícies calmas. Agrupar o grão evita que o tronco pareça uma foto.
        avg = rgb.reshape(32,2,32,2,3).mean((1,3)).repeat(2,0).repeat(2,1)
        rgb[:] = np.rint((avg*.52+rgb*.48)*23)/23
        if tile in (15,17,184):
            stripe = (x//2+np.rint(np.sin(y*.196+x//8)))%8
            stroke += np.where(stripe==0,-.064,np.where(stripe==1,.048,0.))
        if tile in (3,35):
            vein = np.sin((y + 2*np.sin(x*.196)+2*np.cos(x*.098))*.3927)
            stroke += np.where(vein<-.92,-.071,np.where(vein>.91,.041,0.))
    elif 192<=tile<=201 or 219<=tile<=225 or tile in (73,96,97,98,99,100,101,112,113,114,115,116,117,118):
        # Tufos em V nos pelos e pontos de tapeçaria nas roupas.
        tuft = (y+abs((x+y//8*4)%10-5)//2)%8
        stroke += np.where(tuft<2,-.065,np.where(tuft==2,.047,0.))
        if tile in (192,193,194,195,197,198,219,222,223,224,225):
            patch = np.sin(x*.0982+1.2*np.sin(y*.19635))+.52*np.cos(y*.19635+.55*x*.19635)
            stroke += np.where(patch>.81,.082,np.where(patch<-.63,-.11,0.))
        if tile in (99,101,114,115,116,117):
            stroke += np.where(((x-4)%55<2)&(y%7<4),.17,0.)
    elif np.all(alpha==1):
        # Juntas de marcenaria e metais em relevo.
        stroke += np.where(v>np.roll(v,2,0)+.055,.074,
                           np.where(v>np.roll(v,-2,0)+.055,-.09,0.))
    else:
        solid = alpha>.5
        if np.all((alpha==0)|(alpha==1)) and tile not in (36,37,38,39,76,119,120,244):
            mask = Image.fromarray(solid.astype(np.uint8)*255)
            rim = (np.asarray(mask.filter(ImageFilter.MaxFilter(5)))>0)&~solid
            rgb[rim] = [.137,.102,.135]
            alpha[rim] = 1
        stroke += np.where(solid&(np.roll(v,1,0)<v-.15),.085,0)
        stroke += np.where(solid&(np.roll(v,-1,0)<v-.15),-.08,0)
    # Pátina quente e sombras frias comuns. Manter a transparência de vidro e água.
    mid = (v>.14)&(v<.94)
    paint = rgb*[1.02,.996,.975]+np.array([-.012,-.005,.022])*(1.-v[...,None])
    rgb[:] = np.where(alpha[...,None]>0,paint+(mid*stroke)[...,None],0)
    return part.clip(0,1)
