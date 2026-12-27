"""Arte procedural original do Cuboterra. Coordenadas periódicas por face, em blocos."""
import numpy as np
from PIL import Image
from medieval import METALS, equipment, temper
from geodes import VEINS, seam, treasure

# Cada rampa combina sombra fria, cor local e luz quente.
CANOPY = {
    20: "193f32 235935 34763b 489341 67aa47 8bc654 bfdd74",
    21: "123a38 164d42 22604a 307653 419161 62ad6a 8dca7c",
    74: "773626 9b4826 c15a27 da782e f39941 ffb64e ffda75",
    75: "682336 8a2934 a73530 c64232 df5533 f37647 f8a35a",
    185: "823e5a a5506b c66380 df7798 f592ac ffb2c1 ffd2d0",
}

BARK = {
    15: "39261f 523324 693e28 7b4c30 8d5a36 9e7046 b58858",
    17: "2d2123 402724 523225 63402d 784e34 885d41 a5754d",
    184: "341f2c 492435 602f3e 763a42 904d4d a96159 c27c68",
}


def palette(text):
    return np.array([list(bytes.fromhex(word)) for word in text.split()], np.float32) / 255


def bands(x, y):
    """Formas amplas compatíveis entre as quatro bordas, sem grão aleatório por pixel."""
    u, v = x*np.pi/32, y*np.pi/32
    return np.sin(3*u+1.4*np.cos(2*v)) + .65*np.cos(4*v+np.sin(u)) + .41*np.sin(8*u+5*v)


def stamp(surface, pattern, colors, px, py, mirror=False):
    n = len(surface)
    for y, row in enumerate(pattern):
        for x, tone in enumerate(row[::-1] if mirror else row):
            if tone != '.':
                surface[(py+y)%n, (px+x)%n] = colors[int(tone)]


def canopy_mask():
    """Cada canal acompanha um tipo de ramo. A mesma pintura guia os dois motores."""
    # A parte escura é o vão. As pontas se fecham antes do miolo à distância.
    broad = ("..54..", ".4321.", "42123.", "321.45", ".43...", ".5....")
    needle = ("..5..", "..3..", ".42..", ".31.5", "42.43", "3.32.", "..3..", "..5..")
    blossom = ("..43..", ".3214.", "431235", ".412..", "..35..")
    slots = [(1,1),(11,0),(21,3),(27,9),(5,10),(15,8),(10,16),
             (21,16),(0,20),(5,26),(16,24),(25,25)]
    layers = []
    for k,shape in enumerate((broad,needle,blossom)):
        grid = np.full((32,32),255,np.uint8)
        for i,(x,y) in enumerate(slots):
            stamp(grid,shape,[0,25,60,103,147,193],x+3*k,y+5*k,(i+k)%2)
        layers.append(grid.repeat(2,0).repeat(2,1))
    return np.stack(layers,axis=-1)


def foliage(tile, n, field, rng):
    colors = palette(CANOPY[tile])
    image = colors[np.clip(np.floor(2.7 + field).astype(int), 0, 5)]
    # Raminhos em camadas. A luz bate no topo de cada folha.
    broad = ("..54.", ".6543", "54321", ".321.", "..1..")
    needles = ("..5..", ".452.", "45342", ".431.", "32132", "..1..")
    sakura = ("..65..", ".6554.", "654543", ".4423.", ".3211.")
    for j in range(n*n//14):
        x, y = rng.integers(0, n, 2)
        shape = needles if tile == 21 else sakura if tile == 185 else broad
        offset = int(np.round(field[y,x]*.8)) - 1
        stamp(image, shape, colors[np.clip(np.arange(7)+offset, 0, 6)], x, y, j%2)
    if tile == 185:
        bloom = palette("ab4b6d ed7293 fba1af ffc9c8 ffe3d9 ffd378")
        flower = ("..43..", ".4333.", "332223", ".3253.", ".23220", "..110.")
        for x, y in [(6,4),(12,33),(32,14),(24,48),(46,34),(53,53),(52,6)][:max(1, n//8)]:
            stamp(image, flower if n >= 32 else (".4.","353",".2."), bloom, x*n//64, y*n//64)
    gap = canopy_mask()[...,{21:1,185:2}.get(tile,0)]
    # Escavar a sombra entre pares de folhas e iluminar a borda superior.
    # A copa permanece completa em ícones e com a transparência desligada.
    rim = (gap == 255) & (np.roll(gap,-1,axis=0) < 194)
    image[rim] = image[rim]*.56 + colors[5]*.44
    image[gap<194] = image[gap<194]*.29 + colors[0]*.71
    return image


def ground(tile, n, x, y, f, rng):
    colors = palette("633327 814125 99502d ad6235 c87f42 d69754 eaae6d")
    # Misturar áreas largas e manchas quebradas evita o tabuleiro em encostas.
    variation = rng.random((n//2,n//2)).repeat(2,0).repeat(2,1)-.5
    earth = colors[np.clip((3+f*.44+variation*1.48+rng.normal(0,.37,f.shape)).astype(int), 0, 6)]
    for i in range(n*n//49):
        stamp(earth, ("54","21") if i%3 else (".55.","4332",".11."), colors,
              *rng.integers(0,n,2))
    # Pequenas lascas de argila em meio a grumos maiores de terra.
    for j in range(12):
        stamp(earth, ("..44.",".5321","321..") if j%3 else (".54.","4332",".21."),
              colors,*rng.integers(0,n,2), j%2)
    if tile == 2:
        return earth
    snow = tile in (6,7)
    colors = palette("9fb5c9 b8cbda cddde5 e1ebee edf5f4 fbfcf6 fffffc" if snow else
                     "326332 417f34 51973b 62ab3c 7cbc43 9bd155 bce770")
    grass = colors[np.clip((3.55+f*.36+variation*1.23+rng.normal(0,.24,f.shape)).astype(int), 1, 5)]
    for i in range(n*n//(91 if snow else 30)):
        pattern = (".6.","564",".4.") if snow else (("5..4",".53.",".21.") if i%2 else ("..6","45.",".3."))
        stamp(grass, pattern, colors, *rng.integers(0,n,2), i%3==0)
    if not snow:
        for j in range(18):
            stamp(grass, ("...5.",".4.4.","..324","..12."),colors,*rng.integers(0,n,2),j%2)
    if tile in (0,6):
        return grass
    # Bordas irregulares e raízes em degraus. O topo é contínuo com a face superior.
    edge = (9 if snow else 14) + (2 if snow else 4)*np.sin(x*np.pi/16) + 2*np.cos(x*np.pi/4)
    edge += rng.integers(-2,4,n)
    if not snow:
        edge += np.where((x%13<3)&(np.sin(x*.8)>0),4.,0.)
    grass[y < edge-4] *= .99
    grass[(y >= edge-4) & (y < edge)] *= .77
    earth[y < edge+3] *= .75
    return np.where((y<edge)[...,None], grass, earth)


def rock(tile, n, x, y, f, rng):
    # Plaquetas de basalto e rocha natural com bolsões de minério facetado.
    colors = palette("45414a 57535a 66636a 737176 817e80 908c89 a29b91 b2aaa0")
    level = (4.35 + f*.71 + .52*np.sin(y*.56+np.sin(x*.31)) + rng.normal(0,.24,f.shape)).astype(int)
    stone = colors[np.clip(level, 1, 7)]
    if tile == 35:
        stone *= .55
    return seam(tile,stone) if tile in VEINS else stone


def wood(tile, n, x, y, f, rng):
    if tile in (16,18):
        ramp = palette("673d29 895432 a57146 ba8553 d49e66 deb47b f0c58c")
        radius = np.hypot(x-31, y-33) + .83*f
        rings = (radius+1.2*np.sin(np.arctan2(y-33,x-31)*3))%7
        level = np.select([np.maximum(abs(x-32),abs(y-32))>28, radius<3,
                           rings<1.8, rings<3, rings<5],[0,1,2,5,4],3)
        return ramp[level] * (.84 if tile==18 else 1.)
    planks = tile in (19,25)
    colors = palette("593525 784b2c 945e37 ab7342 c18b50 d69f60 e3b879" if planks else BARK[tile])
    u,v = (y,x) if planks else (x,y)
    curve = u+1.7*np.sin(np.pi*v/16+np.sin(u*.68))+.6*f
    level = 3.4+1.05*np.sin(curve*.7854)+.78*np.cos(curve*1.57)+.43*f
    # Um nó desvia os veios. Não marcar uma moldura na junção entre dois blocos.
    for px,py in [(10,17),(41,45)]:
        d = np.hypot(u-px,(v-py)*.56)
        level = np.where(d<6, np.where(d<2,1.,3.1+1.2*np.sin(d*2)),level)
    if planks:
        level = np.where(u%16<2, .85, np.where(u%16<4,5.3,level+.6))
    else:
        level -= (np.sin(curve*.49+f*.22)<-.8)*1.3
    result = colors[np.clip(level.astype(int),0,6)]
    if tile == 184:
        for _ in range(n//2):
            stamp(result, ("..55..","210012"), colors, *rng.integers(0,n,2))
    return result


def surface(tile, n):
    rng = np.random.default_rng(3721+tile)
    y,x = (np.indices((n,n))+.5)*(64/n)
    field = bands(x,y)
    if tile in CANOPY:
        return foliage(tile,n,field,rng)
    if tile in (0,1,2,6,7):
        return ground(tile,n,x,y,field,rng)
    if tile in VEINS or tile in (3,35):
        return rock(tile,n,x,y,field,rng)
    if tile in BARK or tile in (16,18,19,25):
        return wood(tile,n,x,y,field,rng)
    if tile in (4,8,9,26):
        colors = palette("bb8858 c99d65 d9ae77 e5bf85 edcf96 f3dda7 f9e6b4")
        level = 4.4 + .58*field + .49*np.sin(y*.589+np.sin(x*.196)*1.7)
        if tile==9:
            level -= (y%16<2)*1.8
        return colors[np.clip((level+rng.normal(0,.36,x.shape)).astype(int),0,6)]
    if tile in (43,46,47):
        if tile == 43:
            ramp = palette("183738 22514b 316755 418760 67a864 98c971")
            return ramp[np.clip((2.8+field*.85+np.sin(x*.52+y*.72)*.42).astype(int),0,5)]
        if tile == 46:
            ramp = palette("775343 946748 bf895a d7b078 edd397 ffeab7")
            return ramp[np.clip((3.15+field*.46+np.sin(x*.69+field)*.97).astype(int),0,5)]
        ramp = palette("591e31 782335 963035 c44835 e57938 fdbf5d ffeaba")
        cap = ramp[np.clip((2.85+field*.58).astype(int),0,4)]
        for cx,cy,r in [(11,19,4),(47,13,3),(24,38,7),(37,34,2),(49,49,4),(14,56,2)]:
            dist = np.maximum(abs(x-cx),abs(y-cy))+.53*np.minimum(abs(x-cx),abs(y-cy)) + field*.71
            cap[dist<r+2] = ramp[4]
            cap[dist<r] = ramp[5]
            cap[dist<r-2] = ramp[6 if r>=6 else 5]
        return cap
    if 209 <= tile <= 215:
        ramp = palette(" ".join(METALS[(6,7,1,2,3,5,4)[tile-209]]))
        # O fio acompanha a lâmina inteira. Sem listras transversais por segmento.
        bevel = np.select([x<5,x<11,x<33,x<55,x<61],[3,2,2,2,3],3)
        shade = np.select([x<5,x<11,x<33,x<55,x<61],[.95,1.18,1.04,.83,1.10],.91)
        metal = ramp[bevel] * (shade+.035*np.sign(field))[...,None]
        return np.clip(metal,0,1)
    if tile==27:
        colors = palette("24648e 287baa 358ab7 439bc7 61b4d0 91d4de")
        waves = np.sin(y*np.pi/4+.91*np.sin(x*np.pi/8))
        light = np.where((waves>.78)&(field>.24),1.6,0)
        return colors[np.clip((2.34 + field*.45 + .32*waves + light).astype(int),0,5)]
    return None


def meadow(tile, n):
    """Flores e touceiras recortadas, com um caule visível mesmo a 16 px."""
    y,x = (np.indices((n,n))+.5)*(64/n)
    out = np.zeros((n,n,4))
    leaves = palette("205034 327535 459333 6fba36 9bce48 c6e664")
    def paint(mask, ink):
        out[mask,:3] = ink[mask] if ink.ndim==3 else ink
        out[mask,3] = 1.
    if tile==38:
        for i,(base,height,lean) in enumerate([(9,25,-6),(18,42,-9),(27,35,8),(50,40,10),
                                               (43,52,-6),(15,32,6),(29,51,-5),(48,29,-8),(36,27,9)]):
            t = (64-y)/height
            d = x-(base + lean*t*t)
            edge = 3.8-t*2.45
            paint((t<1)&(abs(d)<edge), leaves[np.clip((t*3+(d<0)+(i%2)).astype(int),0,5)])
        return out
    red = tile==36
    mid = 31 - 3*np.sin((y-18)*.095)
    paint((y>=19)&(abs(x-mid)<2.6), leaves[np.where(x<mid,3,1)])
    for side,level in [(-1,39),(1,50)]:
        t = (x-mid)*side/17
        line = y-level + 12*t
        paint((t>=0)&(t<1)&(abs(line)<6*np.sin(t*np.pi)+1.5),
              leaves[np.where(line<0,4,np.where(line<2,2,1))])
    petals = palette("872039 ae243e d72e45 f64343 ff6c56 ffa06e" if red else
                     "b05c20 d88926 f5af27 ffd84d fff386 fff6c1")
    for i in range(5 if red else 8):
        a = i*np.pi*2/(5 if red else 8) + .36
        dx,dy = x-33,y-19
        u,v = dx*np.cos(a)+dy*np.sin(a),dy*np.cos(a)-dx*np.sin(a)
        oval = ((u-8)/8)**2+(v/(7.5 if red else 4.5))**2
        tone = 2 + (u>8).astype(int) + (dy<0) + (v<-1) - (oval>.77) - (dy>8)
        paint(oval<=1, petals[np.clip(tone,0,5)])
    core = np.hypot(x-33,y-19)
    paint(core<=5.8,palette("713039 984820")[int(not red)])
    paint(core<=3.5,palette("ffdf72 ffa82e")[int(not red)])
    return out


def relief(tile, source):
    result = source.repeat(2,0).repeat(2,1)
    rgb = result[...,:3]
    value = rgb @ [.26,.60,.14]
    # Filetes de luz em recortes de metal, costuras, alvenaria e ferramentas.
    upper = np.roll(value,1,axis=0)
    lower = np.roll(value,-1,axis=0)
    raised = np.where(value>upper+.09,.09,np.where(value>lower+.08,-.085,0.))
    y,x = np.indices(value.shape)
    if 192<=tile<=201 or 219<=tile<=224 or tile in (73,97,98,99,101,114,115,116):
        raised += .057*np.sign(np.sin(x*1.57 + .9*np.sin(y*.47+x*.25)))
    elif tile in (23,29,30,32,33,34,235,236,237,238,239,240,243,253):
        raised += .032*np.sign(bands(x,y))
    rgb *= 1 + raised[...,None]
    return result


def master_atlas(base):
    # Todas as variações partem desta única pintura. Os moldes legados recebem
    # relevo no mesmo espaço de 64 px que as novas silhuetas.
    result = np.zeros((1024,1024,4),np.float32)
    for tile in range(256):
        j,i = divmod(tile,16)
        original = base[j*32:j*32+32,i*32:i*32+32]
        cell = equipment(tile)
        if cell is None:
            cell = treasure(tile)
            if cell is not None:
                cell = temper(cell)
        if cell is None:
            if not original[...,3].any():
                continue
            cell = meadow(tile,64) if tile in (36,37,38) else relief(tile,original)
            material = surface(tile,64)
            if material is not None:
                cell[...,:3] = material
            elif tile in (48,55,56,57,58,170,171,172,202,203,204,230,231,232,233) or 87<=tile<=94 or 102<=tile<=109:
                cell = temper(cell)
        result[j*64:j*64+64,i*64:i*64+64] = cell
    return np.clip(result,0,1)


def reduce_art(master, n):
    # Média por área em alfa pré-multiplicado. O limiar mantém fios e barbantes.
    h,w,_ = master.shape
    k = 64//n
    if k == 1:
        pix = master
    else:
        box = master.reshape(h//k,k,w//k,k,4)
        weight = box[...,3:4]
        total = weight.sum((1,3))
        rgb = (box[...,:3]*weight).sum((1,3))/np.maximum(total,.001)
        binary = np.all((weight==0)|(weight==1),axis=(1,3))
        a = total/(k*k)
        pix = np.concatenate([rgb,np.where(binary,a>=.25,a)],axis=2)
    return Image.fromarray((np.clip(pix,0,1)*255+.5).astype(np.uint8))
