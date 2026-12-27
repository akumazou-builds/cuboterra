"""Ovos de invocação. Casca arredondada, olhos de vidro e traços da espécie."""
from medieval import Panel, INK, temper

SHELLS = {
    173: ("87615b","d4bd9c","fff2ce"), 174: ("562f28","985433","fff3d8"),
    175: ("392834","684744","ae7957"), 176: ("622a25","a44426","ea8d49"),
    177: ("637897","accfe3","fff9e9"), 178: ("6e4339","ad6940","eeb777"),
    179: ("6a4743","c69885","f6d5b4"), 180: ("623826","b66032","f4ac62"),
    181: ("9a4c1b","ef9718","ffe26b"), 182: ("1c4755","2a8b80","73caae"),
    183: ("7b3423","c6632d","fca74b"), 207: ("315139","6f9950","a7c870"),
    359: ("325639","85b449","d9ea80"), 360: ("963f23","f5811e","ffd164"),
    361: ("6e3949","ca6a63","ffb185"), 362: ("aa5524","ffd999","fffaca"),
    363: ("3e235e","4f64c5","83dafa"),
    208: ("726970","b9b6b3","f2eed2"),
}


def egg(tile):
    a = Panel()
    p,l = a.p,a.l
    d,m,h = SHELLS[tile]
    # Um único contorno ao redor das orelhas e da casca.
    for k in (-1,1):
        x = 31+k*17
        if 360 <= tile <= 363:
            fin = ["e56a26","902e3a","e24515","d82a5a"][tile-360]
            p(fin,x,34,x+k*12,28,x+k*12,43,x,49)
            l(h,3,x,39,x+k*9,35)
        if tile == 179:
            p(m,x-6,28,x-4,3,x+3,3,x+6,28)
            l("ec8c84",5,x,7,x,23)
        elif tile in (174,175,180):
            l("ffde9d",5,x,19,x+k*5,11,x+k*5,5)
            if tile == 180:
                l("ffde9d",4,x+k*5,12,x+k*10,10,x+k*10,7)
        elif tile in (176,178,183):
            p(m,x-6,23,x,6,x+6,23)
            l(d,3,x,11,x,19)
        elif tile == 181:
            a.d.ellipse((x-11,18,x+11,41),"#addfea")
            l("f5ffff",3,x-3,20,x+3,20)
        if tile in (173,174,175,180):
            a.d.ellipse((x-10,21,x+10,33),"#"+d)
            a.d.ellipse((x-8,22,x+7,29),"#da9b7a")
    top = 17 if tile==179 else 8
    def shell(ink,x,y,w,r):
        a.d.ellipse((x-w,y-r,x+w,y+r),"#"+ink)
    p(d,8,37,16,top+8,24,top,38,top,47,top+8,54,37,52,49,45,57,37,60,24,60,16,56,10,48)
    p(m,10,37,17,top+8,24,top,37,top,45,top+8,50,37,47,48,39,55,19,55,11,47)
    l(h,4,13,34,19,top+9,25,top+2,35,top+2)
    if tile==359:
        shell("d7ed83",31,45,16,9)
        for x,y in ((19,21),(29,16),(39,19)):
            shell(d,x,y,4,3)
    elif tile==360:
        l(INK,10,15,22,30,18,46,22)
        l("fffdec",6,15,22,30,18,46,22)
        l("fffdec",5,17,50,30,54,46,49)
    elif tile==361:
        l("44706a",8,17,20,25,13,37,13,44,20)
        for x in (20,30,38,45):
            shell(d,x,22+x%3,2,2)
    elif tile==362:
        for x,y,r in ((25,15,8),(40,21,6),(16,46,5)):
            shell("df4b21",x,y,r,r-1)
        l("975739",2,29,46,22,51,16,51)
        l("975739",2,33,46,40,51,46,51)
    elif tile==363:
        p("c54267",21,12,36,3,46,5,42,16,31,23)
        l("91e8f7",3,22,17,31,23,44,14)
    if tile==173:
        shell("935d4e",31,38,16,14)
        for x in (17,25,34,43):
            shell(h,x,23-abs(x-30)//4,7,6)
    if tile==174:
        shell(h,20,31,9,12)
        shell(h,40,13,5,4)
    if tile in (176,178):
        l(h if tile==176 else d,8,31,10,27,19,30,26)
    if tile==180:
        for x,y in ((22,20),(29,15),(35,23),(41,19)):
            shell("ffefa4",x,y,2,2)
    if tile==181:
        for y in (21,48):
            l("532d24",6,14,y,48,y)
        for x in [22,40]:
            l(INK,4,x,15,x,7)
            shell(INK,x,6,3,3)
    if tile in (182,183):
        shell("a6e7c9" if tile==182 else "fff2c1",31,47,16,8)
        if tile==182:
            for x,y in ((25,10),(34,8),(42,14)):
                p("dbb058",x-5,y+6,x+1,y-5,x+4,y+6)
    if tile==207:
        l(d,5,18,17,28,12,44,16)
        l(d,3,32,14,28,21,33,24)
    for x in (21,41):
        r = 6 if tile==208 else 4
        shell(INK,x,34,r,r+1)
        if tile!=208:
            shell("fffbe4",x-1,32,1,1)
        if tile not in (207,208):
            l("e48c71",3,x-3,41,x+1,41)
    if tile in (174,175,176,178):
        shell("f2b187" if tile==174 else h,31,46,11,6)
        for x in (27,35):
            l(d,3,x,45,x,47)
    elif tile==177:
        p("ed722a",28,38,44,42,28,46)
    elif tile==208:
        for x in (25,31,37):
            l(INK,3,x,47,x,52)
    else:
        l(INK,3,26,44,31,47,36,44)
        shell(INK,31,42,3,2)
    return temper(a.result())
