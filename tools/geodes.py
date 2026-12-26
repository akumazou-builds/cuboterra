"""Estratos da Forja. Não depender de matiz para saber o que se pode cavar."""
import numpy as np
from medieval import Panel, METALS, INK, HIDE

# Carvão em lascas, ferro em placas, ouro em pepitas, diamante em losangos,
# cobre oxidado, deborita concêntrica e platina verde em agulhas.
VEINS = {
    10: (0, [(14,18,11,13),(36,11,8,7),(50,29,9,13),(27,44,11,14),(9,51,5,6)]),
    11: (1, [(19,12,14,7),(44,28,15,8),(18,44,13,7),(46,54,10,5)]),
    12: (2, [(10,35,6,7),(20,24,9,9),(28,37,7,7),(42,13,9,9),(54,9,4,5),(48,45,10,10),(36,56,5,4)]),
    13: (3, [(33,30,14,19),(10,13,6,9),(53,13,6,9),(12,49,7,10),(52,50,6,9)]),
    14: (8, [(9,53,7,6),(15,42,7,8),(29,32,11,8),(46,25,8,6),(53,12,6,9),(12,12,6,7),(47,50,8,6)]),
    41: (4, [(23,26,20,19),(50,48,10,11),(9,52,5,6),(51,10,6,6)]),
    42: (9, [(10,27,6,15),(24,21,6,17),(38,40,6,19),(53,31,6,16),(19,51,5,8)]),
}


def seam(tile, rock):
    a = Panel()
    p,l = a.p,a.l
    mat, fragments = VEINS[tile]
    d,s,m,h,f = METALS[mat]
    if tile == 10:
        d,s,m,h,f = "0d0c18 151322 282436 544c6a 867fac".split()
    if tile == 14:
        for c,width in [("14313c",14),("00978c",9),("79e4b2",4)]:
            l(c,width,3,57,19,39,47,24,60,4)
            l(c,width-2,9,10,18,14,30,34,48,51,58,54)
    for x,y,w,r in fragments:
        def facet(c, *uv):
            p(c,*[round((x if i%2==0 else y)+u*(w if i%2==0 else r)) for i,u in enumerate(uv)])
        if tile in (13,42):
            k = .42 if tile == 42 else 0
            facet(INK,k,-1.25,1.25,-.04,-k,1.25,-1.25,-.04)
            facet(s,k,-1,1,0,-k,1,-1,0)
            facet(m,k,-1,.18,0,-k,1,-1,0)
            facet(h,k,-1,1,0,-1,0)
            facet(f,k,-1,-.25,0,-1,0)
            if tile == 42:
                l(f,2,x+1,y-3,x-3,y+7)
        elif tile == 11:
            facet(INK,-1.15,-.32,-.7,-1.35,1.22,-1.22,1.04,.35,.45,1.2,-1.21,1.3)
            facet(s,-1,-.4,-.59,-1,1,-.9,.8,.27,.39,.8,-1,.95)
            facet(m,-1,-.4,-.59,-1,1,-.9,.46,.2,-1,.24)
            facet(h,-1,-.4,-.59,-1,.22,-.96,-.4,.17,-1,.24)
            l(f,3,x-w+4,y-r+1,x+w-3,y-r+1)
        else:
            for t,ink in [(1.23,INK),(1.02,s)]:
                facet(ink,-t,-.32*t,-.5*t,-t,.42*t,-t,t,-.31*t,.83*t,.64*t,-.18*t,t,-t,.56*t)
            facet(m,-.95,-.3,-.48,-1,.39,-1,.91,-.24,.12,.53,-.79,.46)
            facet(h,-.92,-.32,-.5,-.95,.41,-.95,.59,-.58,-.25,-.13)
            l(f,3,x-w//2,y-r+2,x+1,y-r+2)
            if tile == 41:
                facet(d,-.68,.09,-.22,-.57,.49,-.37,.52,.19,.0,.63,-.45,.48)
                facet(h,-.36,.12,0,-.38,.28,.16,-.14,.41)
            if tile == 10:
                facet(d,-.91,.49,.73,-.38,.41,.06,.64,.56,-.22,.9)
    layer = np.asarray(a.im)/255.
    # Incrustar as faces na rocha. A deformação é local e determinística.
    y,x = np.indices((64,64))
    u = x + np.rint(1.42*np.sin(.44*y+tile)+.63*np.sin(.72*x+.52*y)).astype(int)
    v = y + np.rint(1.22*np.cos(.48*x+tile)+.75*np.cos(.81*y-.75*x)).astype(int)
    chipped = layer[v.clip(0,63),u.clip(0,63)]
    gem = chipped[...,:3]
    edge = np.max(gem,axis=2)<.17
    if tile == 10:
        edge = np.all(np.abs(gem - np.array([33,28,34])/255.)<.001,axis=2)
    # Fissuras, matriz aparente e inclusões de quartzo. Evitar contorno de ícone.
    strata = np.sin(y*.85+.38*x+.75*np.sin(.26*x))
    fracture = (strata>.88)&(np.cos(.32*x-.51*y)>.48)
    ore = (gem*.83+rock*.17)*(1.+.08*np.sign(strata)[...,None])
    ore = np.where(edge[...,None],rock*.57,ore)
    ore[fracture] *= .67
    stone = rock*np.where(fracture,.75,.96)[...,None]
    return np.where(chipped[...,3:4]>0,ore,stone)


def treasure(tile):
    a = Panel()
    p,l = a.p,a.l
    bars = {50:1,51:2,52:8,72:9,121:5,168:4,54:7}
    if tile in bars:
        d,s,m,h,f = METALS[bars[tile]] if tile!=54 else ("703039","983031","d34a2c","ff8653","ffb478")
        p(d,4,34,22,15,53,15,60,31,40,50,4,50)
        p(s,8,31,38,31,39,46,4,46)
        p(m,8,31,25,15,53,15,37,32,37,45,28,45,25,33,7,33)
        p(h,8,30,24,15,50,15,35,30)
        p(m,38,32,53,17,57,29,40,43)
        l(f,3,8,30,36,30,51,16)
        p(f,13,27,25,16,32,16,20,27)
        l(h,3,11,34,10,43)
        if tile != 54:
            a.jewel(23,39,4,[d,s,m,f])
    elif tile == 169:
        a.jewel(31,31,24,METALS[1])
        l("ffdb79",4,27,42,27,20,39,26,27,32)
    elif tile in (49,53,71):
        mat = {49:0,53:3,71:4}[tile]
        d,s,m,h,f = METALS[mat]
        if tile == 53:
            p(s,4,24,16,10,47,10,59,24,31,55)
            p(m,4,24,31,55,19,24,31,10,46,24,59,24,47,10,16,10)
            p(h,4,24,16,10,31,10,19,24,46,24,31,55,24,26)
            l(f,3,5,24,58,24)
            l(f,3,8,20,17,11,26,11)
        else:
            for x,y,w,r in [(20,36,16,16),(44,33,14,18),(32,23,14,16)]:
                p(d,x-w,y-3,x-6,y-r,x+9,y-r,x+w,y,x+7,y+r,x-w,y+9)
                p(s,x-w,y-3,x-6,y-r,x+9,y-r,x+w,y,x+5,y+9,x-w,y+6)
                p(m,x-w,y-3,x-6,y-r,x+9,y-r,x+2,y-1)
                l(h,3,x-w+1,y-4,x-5,y-r+1,x+3,y-r+1)
    elif tile in (44,45):
        p("8b3d36",18,60,25,35,36,28,44,57,40,62)
        p("ffe79e",22,59,27,34,35,34,37,59)
        c = ("741637","c3294b","fa4837","ff9651") if tile==44 else HIDE
        p(c[0],3,33,10,16,24,6,40,6,53,15,60,34,53,41,12,41)
        p(c[2],3,33,10,16,24,6,40,6,53,15,60,33,36,29,17,31)
        l(c[3],5,10,24,16,15,25,9,36,9)
        l("ffb43d",4,9,35,30,31,55,35)
        for x,y in [(19,21),(34,13),(45,23)]:
            p("fff3a1",x-4,y,x,y-4,x+4,y,x,y+4)
    else:
        return None
    return a.result()
