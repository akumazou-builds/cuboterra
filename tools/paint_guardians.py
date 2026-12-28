"""Tecidos e metais dos guardiões. Luz do alto à esquerda, grade base 64 por face."""
import base64
import io
import json
from pathlib import Path

from PIL import Image, ImageDraw


def panel(index):
    image = Image.new("RGB", (64,64), "#ffffff")
    if not index:
        return image
    d = ImageDraw.Draw(image)
    ramp = ["#65536a","#86788a","#aaa1b1","#c7c3cc","#dddce2","#eeeef3","#fff7da","#ffffff"]

    def rect(x,y,w,h,v):
        d.rectangle((x,y,x+w-1,y+h-1),ramp[v])

    def path(v,width,*points):
        d.line(points,fill=ramp[v],width=width)

    def gem(x,y,r,v):
        d.polygon([(x,y-r),(x+r,y),(x,y+r),(x-r,y)],ramp[v])

    def frame():
        for t,v in enumerate([1,2,5,6,4]):
            path(v,1,(t,63-t),(t,t),(63-t,t))
            path(max(0,v-2),1,(63-t,t),(63-t,63-t),(t,63-t))

    rect(0,0,64,64,4)
    if index in (1,2,3):  # Chapa de metal, cobre rebitado, filete de ouro.
        for y,v in [(0,5),(8,4),(27,3),(44,4),(55,3),(60,2)]:
            rect(0,y,64,64-y,v)
        for a,b,v in [(0,4,5),(6,8,6),(15,3,5),(42,4,5),(50,2,5)]:
            for y in range(0,64,4):
                rect(a+17-y//3,y,b,4,v)
        for x,y,w in [(8,31,8),(13,29,9),(32,46,8),(35,44,11),(38,42,13),(22,12,7),(46,52,6)]:
            rect(x,y,w,2,2)
            rect(x+1,y+2,w-1,1,5)
        if index==2:
            frame()
            for x in (10,53):
                for y in (10,53):
                    gem(x,y,6,1);gem(x,y-1,4,4);rect(x-2,y-3,4,3,6)
        if index==3:
            for y in [6,52]:
                rect(0,y,64,6,2);rect(0,y,64,3,6)
            for x in [0,32,64]:
                gem(x,32,15,2);gem(x,31,12,6);gem(x,30,7,3)
    elif index==4:  # Vidro com chumbo
        for x in (0,32,64):
            for y in (0,32,64):
                gem(x,y,20,1);gem(x,y,17,3);gem(x-1,y-2,14,5)
                d.polygon([(x-14,y),(x,y-15),(x,y+12)],ramp[4])
                rect(x-6,y-6,5,4,7)
        for y in range(0,64,4):
            rect(53-y,y,4,4,7);rect(62-y,y,2,4,6)
    elif index==5:  # Casca
        for x in range(-4,68,13):
            path(2,5,(x,0),(x,15),(x+6,22),(x+6,43),(x,50),(x,64))
            path(5,3,(x-3,0),(x-3,17),(x+2,22),(x+2,41),(x-3,48),(x-3,64))
            rect(x+7,28,4,12,3)
        gem(24,30,11,2);gem(24,30,7,4);gem(24,30,4,1)
    elif index in (6,7):  # Folhas e pétalas
        for y in range(-12,74,15):
            for side in (-1,1):
                path(3,5,(32,y+15),(32+side*25,y))
                path(5,3,(32,y+13),(32+side*25,y-2))
        rect(29,0,6,64,3);rect(29,0,3,64,6)
        if index==7:
            for x,y,r in [(13,14,6),(22,24,3),(50,11,5),(46,26,4),(8,35,3),(51,42,5)]:
                gem(x,y,r,6)
    elif index in (8,9):  # Quitina da margem e escamas da fornalha
        for row in range(6):
            for x in range(-10+row%2*10,78,20):
                y=row*13-8
                path(2,4,(x-10,y),(x,y+8),(x+10,y))
                path(5,3,(x-9,y-3),(x,y+4),(x+8,y-3))
                rect(x-4,y-3,5,3,6)
                if index==9:
                    rect(x-2,y+7,4,3,1)
    elif index==10:  # Seda com losangos de brocado
        for x in range(0,64,8):
            rect(x,0,4,64,3 if x%16 else 5)
        for x in (0,32,64):
            for y in (0,32,64):
                gem(x,y,14,2);gem(x,y,11,5);gem(x,y,8,3);gem(x,y,4,6)
    elif index==11:  # Basalto fissurado
        for points in [[(7,-2),(16,12),(12,21),(27,38),(18,52),(20,64)],
                       [(27,38),(46,20),(59,23),(66,18)],[(46,20),(44,10),(55,0)]]:
            path(3,10,*points);path(1,5,*points);path(6,2,*points)
        rect(35,38,10,5,3);rect(42,43,9,5,2)
    elif index==12:  # Couro escamado e costura
        for y in range(-20,84,16):
            path(2,6,(0,y),(64,y+20));path(5,3,(0,y-3),(64,y+17))
            rect(7,y+8,4,8,6);rect(53,y+6,4,8,6)
    elif index==13:  # Bronze naval com placa gravada
        frame()
        for x in range(6,57,4):
            y=28+abs(x%24-12)
            rect(x,y,4,10,2);rect(x,y,4,4,6)
        for x in (13,32,51):
            gem(x,13,5,3);gem(x,12,3,6)
    elif index==14:  # Marca do trono
        frame()
        for r,v in [(22,2),(18,5),(14,3),(9,6),(5,1)]:
            gem(32,32,r,v)
    else:
        for j in range(5):
            rect(0,8*j,64,3,5)
        path(6,4,(6,42),(16,32),(29,32),(42,17))
    return image


def build():
    out={}
    for size in (64,32,16):
        a=Image.new("RGB",(size*4,size*4))
        for i in range(16):
            tile=panel(i).resize((size,size),Image.Resampling.BOX)
            a.paste(tile,(i%4*size,i//4*size))
        b=io.BytesIO()
        a.save(b,'PNG')
        out[size]=base64.b64encode(b.getvalue()).decode('ascii')
    path=Path(__file__).resolve().parents[1]/'assets/living/guardian_textures.json'
    path.write_text(json.dumps(out,separators=(',',':'))+'\n',encoding='utf8')


if __name__ == "__main__":
    build()
