"""Gera a planta compartilhada das salas a partir da saída da mina."""
from pathlib import Path
import json

ROOMS = [
    ("roots", "Gruta das Raízes", "Dona Brota", -64, 28, 13, 48),
    ("crystal", "Catedral de Cristal", "Vitral", -112, 24, 18, 7),
    ("lake", "Lago do Silêncio", "Barão", -160, 20, 64, 7),
    ("rust", "Galerias Ferruginosas", "Ferrúm", -208, 16, 19, 3),
    ("furnace", "Fornalhas da Terra", "Ardelume", -240, 12, 65, 3),
    ("garden", "Jardim Petrificado", "Odran", -288, 8, 18, 3),
]
X = -112
boxes = []
halls = []


def box(x, y, z, u, v, w, material):
    boxes.append([min(x,u), min(y,v), min(z,w), max(x,u), max(y,v), max(z,w), material])


def post(x, y, z, h, material):
    box(x,y,z,x,y+h-1,z,material)


def lantern(x, y, z, material):
    post(x,y,z,1,material)
    post(x,y+1,z,1,24)


def passage(z0, y0, z1, y1):
    # Sempre quatro degraus entre as alas e cinco blocos de folga.
    for i,z in enumerate(range(z0,z1-1,-1)):
        y = y0 - ((y0-y1)*i + (z0-z1)//2)//(z0-z1)
        box(X-3,y-2,z,X+3,y+5,z,3)
        box(X-2,y,z,X+2,y+4,z,0)
        if i%6==1:
            box(X-2,y-1,z,X+2,y-1,z,15)
            box(X-2,y+4,z,X+2,y+4,z,64)
            for sign in [-1,1]:
                post(X+sign*2,y,z,4,64)
        if i%6==3:
            lantern(X+2,y,z,65)
            post(X-2,y,z,1,15)


# Saída na parede do túnel do tesouro. A galeria de volta continua intacta.
box(-115,30,-30,-100,37,-24,3)
box(-102,30,-30,-96,37,-23,3)
box(-100,32,-28,-98,36,-22,0)
box(X-2,32,-28,-98,36,-26,0)
box(X-2,31,-28,-98,31,-26,15)
box(-100,31,-25,-98,31,-22,15)
for x in [-101,-105,-109]:
    box(x,36,-28,x,36,-26,64)
    lantern(x,32,-26,65)
lantern(-100,32,-23,19)
passage(-29,32,ROOMS[0][3]+13,ROOMS[0][4])

for i,(theme,name,boss,z,y,trim,path) in enumerate(ROOMS):
    halls.append(dict(theme=theme,name=name,boss=boss,at=[X,y,z]))
    # Octógono escalonado com piso firme para os resolvedores originais.
    box(X-14,y-4,z-14,X+14,y+12,z+14,3)
    for depth in range(-12,13):
        width=min(12,20-abs(depth))
        box(X-width,y,z+depth,X+width,y+9,z+depth,0)
        if width>=10:
            box(X-7,y+10,z+depth,X+7,y+11,z+depth,0)
    for s in [-1,1]:
        # Peças de cor no perímetro e arcos da entrada indicam a próxima descida.
        box(X-8,y-1,z+9*s,X+8,y-1,z+9*s,path)
        box(X+9*s,y-1,z-8,X+9*s,y-1,z+8,path)
        for t in [-1,1]:
            post(X+s*3,y,z+t*12,7,trim)
            post(X+s*2,y+5,z+t*12,2,trim)
            lantern(X+s*4,y,z+t*11,trim)
            post(X+s*9,y,z+t*9,10,trim)
            post(X+s*8,y+7,z+t*9,3,trim)
            post(X+s*9,y+7,z+t*8,3,trim)
            lantern(X+s*7,y,z+t*7,trim)
        box(X-3,y+7,z+12*s,X+3,y+7,z+12*s,trim)
        for off in [-6,0,6]:
            post(X+s*12,y,z+off,10,trim)
            box(X+s*11,y+8,z+off,X+s*8,y+9,z+off,trim)
        for off in [-5,5]:
            lantern(X+s*11,y,z+off,trim)
    # As peças suspensas e o contorno deixam o centro livre para os avisos de chão.
    if theme=="roots":
        for s in [-1,1]:
            for a,h in [(-6,5),(-3,3),(1,6),(4,4),(7,6)]:
                x=X+10*s
                post(x,y,z+a,h,13)
                box(x-1,y+h,z+a-1,x+1,y+h+1,z+a+1,16)
                post(x-s,y+h+2,z+a,1,16)
                post(x-2*s,y,z+a,1,49 if a%2 else 50)
            for off in [-5,4]:
                box(X+8*s,y+8,z+off,X+3*s,y+9,z+off,13)
                post(X+4*s,y+5,z+off,3,13)
                post(X+5*s,y+6,z+off,2,16)
    elif theme=="crystal":
        for a in [-7,-3,3,7]:
            box(X-10,y+9,z+a,X+10,y+9,z+a,20)
            for s in [-1,1]:
                for u,h in [(10,7),(9,4),(8,2)]:
                    post(X+u*s,y,z+a,h,20)
                    post(X+u*s,y+h,z+a,1,6)
                post(X+5*s,y+6,z+a,3,20)
        for s in [-1,1]:
            post(X+s*10,y+2,z,1,11)
    elif theme=="lake":
        # Mesmo recorte de duas camadas usado pelo Barão, com quatro saídas secas.
        for a in range(-3,4):
            width=1 if abs(a)==3 else 2
            box(X-width,y-2,z+a,X+width,y-1,z+a,23)
        for s in [-1,1]:
            box(X+s*10,y-2,z-6,X+s*8,y-1,z+6,23)
            box(X+s*9,y-1,z-2,X+s*8,y-1,z+2,15)
            for off in [-4,4]:
                post(X+s*7,y,z+off,6,64)
                box(X+s*7,y+6,z+off,X+s*10,y+6,z+off,15)
    elif theme=="rust":
        for off in [-7,-2,2,7]:
            box(X-9,y+8,z+off,X+9,y+8,z+off,64)
            for s in [-1,1]:
                post(X+s*8,y,z+off,8,64)
                post(X+s*8,y+3,z+off,1,12)
                post(X+s*7,y+7,z+off,1,19)
                box(X+s*9,y+1,z+off,X+s*10,y+1,z+off,65)
        for s in [-1,1]:
            box(X+6*s,y-1,z-8,X+6*s,y-1,z+8,3)
            post(X+s*12,y+3,z,1,9)
    elif theme=="furnace":
        for s in [-1,1]:
            box(X-6,y-1,z+8*s,X+6,y-1,z+8*s,45)
            box(X-2,y-1,z+8*s,X+2,y-1,z+8*s,19)
            for off in [-6,6]:
                box(X+s*10,y,z+off-1,X+s*8,y+7,z+off+1,19)
                post(X+s*8,y+1,z+off,3,45)
                post(X+s*8,y+4,z+off,1,65)
                box(X+s*10,y+8,z+off,X+s*6,y+8,z+off,65)
    else:
        for s in [-1,1]:
            for off,h in [(-7,6),(-3,4),(3,7),(7,5)]:
                x=X+s*10
                post(x,y,z+off,h,18)
                box(x-s,y+h-2,z+off,x+s,y+h-2,z+off,18)
                post(x-s,y+h-1,z+off,1,18)
                box(x-1,y+h,z+off-1,x+1,y+h,z+off+1,56)
                post(x,y+h+1,z+off,1,56)
            post(X+3*s,y,z-11,7,65)
            post(X+2*s,y+6,z-11,2,7)
        box(X-2,y+8,z-11,X+2,y+8,z-11,7)
        box(X-2,y,z-12,X+2,y+5,z-12,18)
    if i:
        prev=ROOMS[i-1]
        passage(prev[3]-13,prev[4],z+13,y)
    if not i:
        box(X-2,y,z+13,X+2,y+4,z+14,0)
        box(X-2,y-1,z+13,X+2,y-1,z+14,3)

dest=Path(__file__).resolve().parents[1]/'assets/living/realms.json'
with dest.open('w',encoding='utf8',newline='\n') as out:
    out.write('{"halls":'+json.dumps(halls,ensure_ascii=False,indent=2)+',"boxes":[\n')
    out.write(',\n'.join(json.dumps(row,separators=(',',':')) for row in boxes)+'\n]}\n')
