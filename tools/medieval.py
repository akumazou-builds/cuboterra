"""Matrizes autorais 64 px. Cor local em quatro planos + fio, sempre luz do alto à esquerda."""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

INK = "211c22"
BRASS = "543021 94562e d49a4a f9de8c".split()
HIDE = "391e20 6a3421 985526 d49249".split()
RUBY = "62182b ad3036 ed6043 ffe2a0".split()
METALS = [r.split() for r in (
    "201936 40355d 706687 a298bc e3deff",   # carvão
    "283455 536589 98b1d9 d7edff fffff1",   # aço
    "893720 cf6816 ffad10 ffe24c ffffd3",
    "104776 077fab 0cd4d2 71ffed efffff",
    "411864 7723b0 b450f2 ef94ff fff4ff",
    "753247 ab5262 f18e82 ffc49a fff0d5",
    "532230 9d4823 e78130 ffc060 fff1a7",   # madeira
    "312c42 645768 918088 bbad9e fff3d6",   # pedra
    "702032 b44224 f56920 ffab50 ffe79b",
    "163d40 14826f 52cc87 b2ffb8 f1ffe4",
    "231631 452568 8642bc cb92ff f3e4ff",   # transmutada
)]


class Panel:
    def __init__(self):
        self.im = Image.new("RGBA", (64,64))
        self.d = ImageDraw.Draw(self.im)

    def p(self, ink, *xy):
        self.d.polygon(xy, "#" + ink)

    def l(self, ink, w, *xy):
        self.d.line(xy, "#" + ink, width=w, joint="curve")

    def jewel(self, x, y, r, gem=RUBY):
        r = max(3,r-1)
        self.p(INK,x-r-2,y,x,y-r-3,x+r+2,y,x,y+r+3)
        self.p(gem[0],x-r,y,x,y-r-1,x+r,y,x,y+r+1)
        self.p(gem[1],x-r,y,x,y-r,x+r,y,x,y+2)
        self.l(gem[-1],2,x-2,y,x,y-2)

    def result(self):
        alpha = self.im.getchannel("A").filter(ImageFilter.MaxFilter(5))
        rim = Image.new("RGBA",self.im.size,"#"+INK)
        rim.putalpha(alpha)
        rim.alpha_composite(self.im)
        return np.asarray(rim,dtype=np.float32)/255


def tool(kind, metal):
    a = Panel()
    p,l = a.p,a.l
    d,s,m,h,f = METALS[metal]
    g,b,y,w = BRASS
    wood, stone = metal == 6, metal == 7
    if wood:
        # Madeira entalhada, sem o reflexo de um gume de ouro.
        d,s,m,h,f = "4c2330 803825 c36432 e59149 fbc269".split()
    elif stone:
        d,s,m,h,f = "282638 534954 83767a b5a798 e3d5bc".split()

    def rivet(x,y,r):
        if wood or stone or metal == 1:
            a.d.ellipse((x-r-1,y-r-1,x+r+1,y+r+1),"#"+INK)
            a.d.ellipse((x-r+1,y-r+1,x+r-1,y+r-1),"#"+(b if wood else m))
            l(w if wood else f,2,x-r+2,y,x,y-r+2)
        else:
            gem = {2:METALS[4], 4:METALS[3], 5:METALS[9]}.get(metal,RUBY)
            a.jewel(x,y,r,gem)

    # Os quatro perfis também diferem pelo ângulo do cabo e pelo centro de massa.
    start,end = [((9,55),(43,14)),((24,56),(42,6)),((23,40),(43,20)),((8,55),(22,41))][kind]
    x0,y0 = start
    x1,y1 = end
    for width,ink,off in [(10,HIDE[0],0),(7,HIDE[1],-1),(3,HIDE[3],-3)]:
        l(ink,width,x0+off,y0,x1+off,y1)
    for i in range(3 if kind != 2 else 0):
        x,y0i = x0+(x1-x0)*(i+1)//9,y0+(y1-y0)*(i+1)//9
        l(HIDE[0],3,x-5,y0i,x+4,y0i+3)
        l(HIDE[2],1,x-4,y0i-1,x,y0i)
    if kind == 0:
        # Arco largo, duas pontas e encaixe de bronze.
        p(d,6,10,18,5,31,5,44,11,53,20,58,31,59,44,55,55,51,40,45,31,33,21,21,15)
        p(m,6,10,18,5,31,5,44,11,53,20,58,31,59,44,55,53,53,33,43,22,29,14,16,11)
        l(h,4,8,10,19,6,30,6,42,11,52,21,57,32,57,44)
        l(f,2,12,8,21,6,30,6)
        l(s,3,27,14,38,18,48,28,52,38)
        p(g,27,21,40,5,49,12,36,28)
        p(y,28,18,39,5,47,10,34,24)
        l(w,3,28,17,39,5)
        if wood:
            l(s,2,16,10,21,9,27,10,29,12)
            l(s,2,47,18,52,26,53,31)
        elif stone:
            l(d,3,20,6,22,10,26,11,25,14)
            l(d,3,52,28,55,30,58,28)
        rivet(38,15,4)
    elif kind == 1:
        # Gume largo com barba, recorte até o cabo e contrapeso achatado.
        p(d,6,5,21,10,39,10,54,13,51,27,37,23,26,25,19,32,18,42,9,36,4,27,3,16)
        p(m,6,5,21,10,35,10,31,20,23,23,16,33,8,28,4,20)
        p(s,11,12,23,15,33,14,30,19,20,23,15,29,11,21)
        p(h,6,5,11,13,10,22,13,31,18,41,9,35,4,27,3,16)
        l(f,3,6,9,5,19,7,27,11,32)
        l(h,3,15,9,23,11,34,11)
        p(m,43,10,56,13,53,25,39,21)
        l(h,3,44,11,55,14)
        l(s,3,55,14,52,25)
        if wood:
            l(d,2,14,16,21,19,26,17,30,17)
            l(h,2,15,24,19,21,24,21)
        elif stone:
            l(d,3,19,11,18,15,22,18,19,22)
            l(d,3,5,24,9,23,10,19)
        p(b,35,7,46,9,40,27,29,23)
        l(w,3,36,9,44,11)
        rivet(37,17,5)
        l(y,4,19,54,28,58)
    elif kind == 2:
        # Ombros retos, bojo arredondado, pega D vazada e cabo aparente.
        p(d,26,16,38,6,46,4,56,5,59,8,59,19,55,26,45,37,26,18)
        p(m,26,16,38,6,46,4,56,5,58,9,55,19,44,32)
        p(h,26,16,38,6,46,4,56,5,42,12,31,21)
        l(f,3,28,15,38,7,46,5,54,6)
        p(s,35,21,44,12,54,9,49,20,42,27)
        l(h,3,40,27,51,16)
        l(d,4,26,16,46,36)
        l(y,3,30,26,37,33)
        if wood:
            l(d,2,33,18,42,10,47,9)
            l(d,2,42,22,45,17,49,14)
        elif stone:
            l(d,3,39,7,40,12,37,14,39,18)
        for ink,width in ((g,6),(y,3)):
            l(ink,width,5,41,12,34,17,34,28,45,28,51,21,58)
        l(b,7,5,42,21,58)
        l(w,3,5,40,23,58)
        a.d.polygon((8,41,14,35,17,36,26,45,26,49,20,55),fill=(0,0,0,0))
    else:
        p(d,15,36,41,9,60,3,54,22,28,49)
        p(h,15,36,42,9,60,3,45,19,23,43)
        p(m,22,42,60,3,53,20,28,45)
        l(f,3,18,35,43,10,57,5)
        l(s,3,25,39,48,16)
        l(h,2,31,42,52,21)
        if wood:
            l(s,2,26,30,35,21,39,20,43,15)
            l(m,3,34,36,41,28,46,23)
        elif stone:
            l(d,3,27,24,32,25,33,31,38,32)
            l(d,3,49,26,46,22)
        else:
            l(f,3,27,27,33,29)
        p(g,7,31,14,30,34,50,33,57,28,54,10,36)
        p(y,6,29,15,30,34,49,34,55,30,51,11,33)
        l(w,3,6,29,14,30,21,37)
        rivet(21,42,6)
    if kind in (0,3):
        l(b,7,5,51,12,58)
        l(w,3,6,49,13,56)
    return temper(a.result())


def temper(cell):
    # Acabamento martelado em manchas curtas, sem ruído fotográfico.
    rgb = cell[...,:3]
    v = rgb @ [.24,.62,.14]
    y,x = np.indices(v.shape)
    stroke = (x//3 + (y-x//4)//2*5 + x//8*7)%11
    wear = np.select([stroke==0,stroke==3],[.062,-.055],0.)
    bevel = np.where((v-np.roll(v,1,0))>.16,.075,
                     np.where((v-np.roll(v,-1,0))>.16,-.105,0.))
    shade = v[...,None]*[1.035,1.,.94]
    rgb[:] = ((rgb*.71+shade*.29)*.94 + ((wear+bevel)*(v>.16))[...,None]).clip(0,1)
    return cell


def _leather(piece):
    """Couro fervido com costuras de linho, abas dobradas e fivelas no lugar das joias."""
    a = Panel()
    p,l = a.p,a.l
    d,s,m,h,t = "381f23 653323 995029 cc7839 f1ac59".split()
    _,b,y,w = BRASS

    def buckle(x,z,r=5):
        a.d.rectangle((x-r-2,z-r-1,x+r+2,z+r+1),"#"+d)
        l(y,3,x-r,z-r+1,x+r,z-r+1,x+r,z+r-1,x-r,z+r-1,x-r,z-r+1)
        l(w,2,x-r,z+1,x-r,z-r+1,x+1,z-r+1)
        l(w,2,x+1,z,x+r,z)

    if piece == 0:
        # Coifa, presilhas abaixo das orelhas e pena de caçador.
        p("374136",30,20,19,17,5,4,17,5,27,10)
        l("8da34b",4,25,15,16,9,7,6)
        l("dbbf69",2,13,8,25,15)
        p(d,9,50,9,26,13,17,22,11,38,10,48,16,54,26,53,51,42,57,39,38,24,37,21,58)
        p(m,10,29,15,18,24,12,37,11,47,16,53,29,32,33)
        p(s,35,12,46,17,52,28,42,28)
        l(h,5,13,25,19,17,28,13)
        l(t,2,15,23,20,17,25,15)
        l(s,6,32,11,32,28)
        for x in (28,36):
            for z in range(14,28,5):
                l(t,1,x,z,x,z+2)
        p(m,10,33,21,35,20,54,10,49)
        p(s,43,35,53,33,52,50,44,54)
        l(h,3,11,35,11,47,18,52)
        l(d,8,10,28,31,32,53,28)
        l(h,2,10,25,31,29,53,25)
        buckle(31,31)
        for x in (14,47):
            l(y,3,x,43,x+2,43)
    elif piece == 1:
        p(d,13,15,21,6,43,6,52,15,49,55,31,59,13,55)
        p(m,12,20,20,11,31,22,44,11,51,22,47,47,16,47)
        p(s,31,21,44,10,51,22,48,44,31,51)
        p(h,13,22,24,16,31,24,20,32,13,30)
        l(t,3,20,11,31,22,44,11)
        for x in (3,38):
            p(s,x,20,x+5,10,x+15,6,x+22,15,x+18,27,x+3,28)
            p(m,x,18,x+7,9,x+15,7,x+21,16,x+12,22,x+1,23)
            l(h,4,x+2,17,x+8,10,x+14,8)
            for k in range(4):
                l(t,2,x+3+k*4,24-k,x+5+k*4,24-k)
        l(d,9,16,42,45,16)
        l(h,2,14,39,42,14)
        buckle(32,28)
        l(d,9,14,49,31,52,49,49)
        l(h,2,15,45,31,48,48,45)
        buckle(31,52)
    elif piece == 2:
        p(d,12,7,51,7,54,28,51,56,35,56,32,30,28,56,11,56,9,27)
        l(m,6,12,10,51,10)
        l(h,2,12,7,51,7)
        buckle(31,10)
        for x in (11,35):
            p(m,x,17,x+17,17,x+14,54,x+2,54)
            p(s,x+10,17,x+17,17,x+14,54,x+9,54)
            l(h,3,x+2,18,x+4,51)
            p(d,x,30,x+17,30,x+16,41,x+8,46,x,41)
            p(h,x+1,32,x+14,32,x+13,39,x+8,43,x+2,40)
            p(m,x+5,33,x+13,33,x+12,39,x+8,42)
            for z in (20,25,49):
                l(t,2,x+4,z,x+4,z+2)
    else:
        for x,z in ((30,49),(3,56)):
            p(d,x,z,x,z-10,x+11,z-17,x+8,z-39,x+26,z-39,x+26,z)
            p(m,x+2,z-11,x+12,z-16,x+11,z-36,x+24,z-36,x+22,z-9,x+18,z-5,x+3,z-5)
            l(h,4,x+2,z-10,x+9,z-13,x+16,z-10)
            p(s,x+7,z-41,x+28,z-41,x+26,z-30,x+8,z-27)
            l(h,4,x+8,z-40,x+28,z-40)
            l(t,2,x+8,z-41,x+18,z-41)
            l(d,6,x+10,z-17,x+25,z-20)
            buckle(x+17,z-18,4)
            l(b,2,x+1,z-3,x+25,z-3)
    return temper(a.result())


def armor(piece, metal):
    if metal == 0:
        return _leather(piece)
    a = Panel()
    p,l = a.p,a.l
    d,s,m,h,f = METALS[metal]
    g,b,y,w = BRASS
    # A pluma e as incrustações acompanham a gema do próprio conjunto.
    gem = {2:METALS[4], 4:METALS[3], 5:METALS[9], 10:METALS[2]}.get(metal,RUBY)
    if metal == 10:
        d,s,m,h,f = "201228 40234e 73349c c87cea ffe1ff".split()
    if piece == 0:
        # Pluma curvada de torneio, viseira em T e abas de proteção.
        p(gem[0],22,19,15,11,7,10,3,14,7,6,14,3,27,3,36,8,39,18)
        p(gem[1] if gem == RUBY else gem[2],6,9,14,3,24,3,33,7,36,15,24,11,16,7)
        l(gem[-2],3,11,5,21,4,28,6)
        p(d,10,48,9,28,14,19,23,14,39,13,49,19,54,28,53,49,36,58,31,52,26,58)
        p(m,10,30,15,20,24,14,39,14,48,20,51,28,31,32)
        p(h,11,29,16,20,26,15,31,15,23,21,20,29)
        l(f,3,14,26,18,20,24,17)
        p(s,36,14,45,19,51,28,41,29)
        p(INK,10,29,31,32,53,28,52,46,36,57,30,52,25,57,11,48)
        for k in (0,1):
            def side(x):
                return 63-x if k else x
            p(s if k else m,side(11),36,side(26),40,side(27),56,side(10),48)
            l(h if not k else m,3,side(11),37,side(25),41,side(25),54)
            for x in (15,20):
                l(d,2,side(x),41,side(x),46+(x-15)//2)
            l(y,2,side(11),48,side(26),56)
            if metal == 10:
                p(y,side(10),29,side(4),15,side(11),20,side(15),27)
                l(w,2,side(5),17,side(10),29)
        l(y,4,10,29,31,33,54,28)
        l(w,2,10,28,29,31)
        p(b,27,13,35,13,33,42,31,47,28,43)
        l(w,3,29,14,30,37)
        a.jewel(31,31,5,gem)
    elif piece == 1:
        p(d,12,12,20,7,43,7,52,14,49,55,31,59,14,54)
        p(INK,18,7,45,7,40,17,31,23,22,16)
        for k in (0,1):
            def panel(c,*coords):
                p(c,*[63-u if k and i%2==0 else u for i,u in enumerate(coords)])
            panel(s if k else m,11,21,20,14,32,24,32,42,17,36)
            panel(m if k else h,14,24,19,18,31,25,30,30,19,27)
            panel(d,3,17,10,8,19,5,25,14,14,26,4,29)
            panel(m if k else h,3,17,10,8,18,5,23,12,13,20,3,24)
            panel(s if k else m,4,19,15,13,21,12,13,20,4,24)
            panel(y,3,23,12,19,21,12,22,16,13,23,3,27)
            panel(w,7,13,12,8,18,7,17,10)
            for row in (35,43):
                panel(s if k else m,16,row,32,row+6,32,row+11,16,row+6)
                panel(m if k else h,16,row,32,row+6,32,row+8,16,row+3)
            if metal == 10:
                panel(y,4,18,5,6,14,12,9,14)
                panel(y,16,33,31,39,32,43,16,37)
        l(y,3,20,12,31,23,43,12)
        l(HIDE[1],6,15,51,31,54,48,51)
        l(y,3,26,52,36,52,36,57,26,57,26,52)
        a.jewel(31,29,7,gem)
    elif piece == 2:
        p(d,12,6,51,6,54,25,51,56,35,56,32,30,28,56,11,56,9,25)
        p(HIDE[1],12,6,51,6,51,14,12,14)
        l(HIDE[3],2,13,7,49,7)
        l(y,3,26,6,37,6,37,14,26,14,26,6)
        for x in (10,35):
            for row in (17,25,40,48):
                p(s,x,row,x+17,row,x+16,row+7,x+8,row+9,x,row+6)
                p(m,x,row,x+11,row,x+8,row+8,x+1,row+5)
                l(h,2,x+1,row+1,x+9,row+1)
            a.jewel(x+8,36,6,gem if metal == 10 else [d,m,h,f])
            l(y,3,x+1,53,x+15,53)
    else:
        for x,base in [(30,49),(3,56)]:
            p(d,x,base,x,base-9,x+9,base-17,x+8,base-40,x+27,base-40,x+26,base)
            p(m,x+11,base-16,x+9,base-37,x+24,base-37,x+20,base-18)
            l(h,4,x+13,base-35,x+14,base-20)
            l(y,5,x+7,base-39,x+28,base-39)
            l(w,2,x+8,base-41,x+19,base-41)
            l(HIDE[1],5,x+10,base-17,x+26,base-20)
            a.jewel(x+17,base-18,4,BRASS)
            p(m,x+1,base-10,x+9,base-14,x+17,base-6,x+24,base-6,x+24,base-4,x+1,base-4)
            l(h,3,x+2,base-9,x+8,base-12,x+13,base-8)
            l(b,2,x,base-2,x+25,base-2)
            if metal == 10:
                l(y,3,x+2,base-9,x+8,base-12,x+13,base-8)
    return temper(a.result())


def equipment(tile):
    if 59 <= tile <= 70:
        kind, mat = divmod(tile-59,3)
        return tool(kind,(6,7,1)[mat])
    if 128 <= tile <= 151:
        return armor((tile-128)%4,(tile-128)//4)
    if 152 <= tile <= 167:
        return tool((tile-152)%4,(2,3,5,4)[(tile-152)//4])
    if 321 <= tile <= 324:
        return armor(tile-321,10)
    if tile not in (191,205,206):
        return None
    a = Panel()
    p,l = a.p,a.l
    if tile == 191:
        p("623031",6,12,31,4,57,12,55,36,46,49,31,59,16,49,8,36)
        p("722932",10,15,31,9,53,15,50,35,42,46,31,53,20,46,12,35)
        p("a64a2e",11,15,30,9,30,51,17,39)
        l("ffca51",4,6,12,31,4,57,12,55,36,46,49,31,59,16,49,8,36,6,12)
        l("fff488",2,7,33,6,12,31,4)
        p("ffe282",15,20,30,26,48,20,42,31,31,45,20,31)
        a.jewel(31,29,8,METALS[3])
    if tile == 205:
        l("fff2c4",3,5,13,51,59)
        for c,width in ((HIDE[0],10),(HIDE[2],7),(HIDE[3],3)):
            l(c,width,7,12,14,9,24,9,32,13,50,31,54,39,54,49,51,56)
        l(HIDE[0],10,31,12,51,32)
        for i in range(4):
            l(HIDE[2],3,34+5*i,10+5*i,29+5*i,16+5*i)
        for x,z in ((29,11),(51,33)):
            l(BRASS[1],6,x+4,z-4,x-4,z+4)
            l(BRASS[3],3,x+2,z-5,x-5,z+2)
        l(BRASS[2],5,5,13,10,10)
        l(BRASS[2],5,51,58,54,53)
    if tile == 206:
        l(HIDE[2],5,7,56,47,16)
        p("d3302f",4,56,4,45,15,34,15,48,29,48,18,59,6,59)
        l("ffe698",2,4,59,23,40)
        p("607090",34,13,59,4,51,29,43,20)
        p("dcffff",34,13,59,4,43,20)
        l("fff490",4,36,20,43,27)
    return temper(a.result())
