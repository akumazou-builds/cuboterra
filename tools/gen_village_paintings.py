"""Original Cuboterra paintings. Shapes are rasterized without antialiasing."""
from pathlib import Path
import base64
from PIL import Image, ImageDraw

base = Path(__file__).resolve().parents[1]
results = []
def art(slug, name, w, h, bg, pieces):
    # Coordinates use an inclusive virtual canvas from 0..31 × 0..23.
    px = min(8, 32 // w, 32 // h)
    image = Image.new('RGB', (w * px, h * px), '#'+bg)
    d = ImageDraw.Draw(image)
    for col, points in pieces:
        pts = [(round(x*(image.width-1)/31),round(y*(image.height-1)/23)) for x,y in points]
        d.polygon(pts,fill='#'+col)
    results.append((slug,name,w,h,image))
def rect(x,y,r,b): return [(x,y),(r,y),(r,b),(x,b)]
def diamond(x,y,w,h): return [(x-w,y),(x,y-h),(x+w,y),(x,y+h)]
def landscape(slug,name,w,h,colors,shape1,shape2,sun, detail=()):
    bg,far,near,acc=colors
    art(slug,name,w,h,bg,[(acc,diamond(*sun)),(far,shape1),(near,shape2),*detail])

art('cherry_mist','Névoa das Cerejeiras',4,3,'54455d',[
 ('d9ac9f',diamond(24,6,3,3)),
 ('886c80',[(0,12),(8,9),(15,14),(23,10),(31,13),(31,23),(0,23)]),
 ('695163',[(0,17),(6,14),(12,17),(17,15),(23,16),(28,13),(31,14),(31,23),(0,23)]),
 ('84787d',[(19,16),(21,16),(17,18),(20,19),(15,23),(8,23),(16,20),(13,19)]),
 ('453643',[(0,12),(4,12),(4,15),(6,15),(6,10),(10,10),(8,14),(7,15),(7,23),(3,23),(3,16),(0,14)]),
 ('89546d',[(0,8),(2,8),(2,6),(7,6),(7,8),(12,8),(12,10),(8,10),(8,12),(0,12)]),
 ('b47a8f',[(0,7),(3,7),(3,6),(7,6),(7,8),(5,8),(5,9),(0,9)]),
 ('b9889d',rect(12,13,13,13)),('b9889d',rect(10,16,11,16))])
landscape('long_horizon','Horizonte Comprido',6,2,('4a6672','71918a','314f4b','edc596'),
 [(0,13),(5,10),(10,11),(18,5),(26,9),(31,6),(31,23),(0,23)],
 [(0,18),(7,16),(15,18),(25,13),(31,16),(31,23),(0,23)],(11,5,3,3),
 [('849c9d',rect(24,3,29,4)),('849c9d',rect(1,6,5,7)),
  ('527369',[(0,20),(6,20),(9,18),(15,18),(13,20),(17,21),(14,23),(0,23)])])
landscape('quiet_lake','Lago Silencioso',5,2,('576075','373f55','304d5a','d3c6aa'),
 [(0,10),(6,10),(11,13),(14,9),(21,12),(31,8),(31,23),(0,23)],
 [(0,15),(21,15),(26,13),(31,13),(31,23),(0,23)],(24,5,2,3),
 [('849b96',rect(20,16,26,17)),('688480',rect(16,19,23,19)),('576d73',rect(21,21,25,21)),
  ('28383e',[(0,17),(4,17),(8,19),(7,21),(13,23),(0,23)])])
art('ness_trace','Rastro de Ness',4,2,'263845',[
 ('374d5b',[(0,8),(8,8),(15,10),(23,8),(31,6),(31,13),(0,13)]),
 ('486574',rect(0,13,31,23)),('67867c',rect(4,19,13,19)),
 ('1e292e',[(3,14),(8,14),(11,11),(16,10),(20,12),(22,11),(23,6),(25,4),(28,4),(29,6),(26,7),(26,12),(22,15),(14,16),(3,15)]),
 ('5f7770',[(10,13),(12,11),(16,10),(19,12),(17,12),(17,13)]),
 ('bfc5a2',rect(25,5,25,5)),('7d8d7c',rect(7,16,13,16)),('7d8d7c',rect(27,15,30,15)),
 ('233239',[(0,23),(1,19),(4,19),(5,21),(7,22),(7,23)])])
def tiny(slug,name,palette,rows):
    image=Image.new('RGB',(8,8))
    assert len(rows)==8 and all(len(row)==8 for row in rows)
    for y,row in enumerate(rows):
        for x,c in enumerate(row):
            image.putpixel((x,y),tuple(bytes.fromhex(palette[c])))
    results.append((slug,name,1,1,image))
tiny('bee_seal','Selo das Abelhas',
 {'_':'44373f','f':'a97655','w':'d9cbbb','l':'ad9f9a','a':'d2a465','h':'f0ca7c','s':'603f3c','d':'332930'},
 ('__ffff__',
  '_f_ll_f_',
  'f_wwld_f',
  'f_hshha_',
  'fhasaha_',
  'f_aaha_f',
  '_f____f_',
  '__ffff__'))
tiny('snow_marker','Sinal da Neve',
 {'_':'343d4b','m':'536779','w':'d2e0d9','a':'99b6bc','c':'dee5d7'},
 ('___mm___',
  '_amwwma_',
  '__awwa__',
  'mwwccwwm',
  'mwwccwwm',
  '__awwa__',
  '_amwwma_',
  '___mm___'))
art('forge','Pulso da Forja',2,2,'302734',[
 ('63393d',diamond(16,12,13,10)),('a75b45',[(9,19),(6,15),(14,5),(14,11),(22,3),(23,12),(26,15),(21,20)]),
 ('df9d67',[(11,17),(15,11),(16,15),(21,10),(22,17),(19,20),(14,20)])])
art('copper_wind','Vento de Cobre',2,3,'243d42',[
 ('49635c',diamond(16,12,13,11)),('a87860',[(14,21),(15,8),(17,8),(19,21)]),
 ('e2aa77',[(6,5),(13,4),(17,8),(25,5),(27,7),(19,11),(25,17),(21,18),(16,12),(7,15),(5,12),(14,9)])])
art('village_bread','Pão da Vila',2,1,'5d4142',[
 ('b98158',[(4,17),(6,10),(12,6),(22,6),(27,10),(28,16),(23,19),(8,19)]),
 ('e5bf87',[(8,14),(11,10),(21,9),(24,13),(22,15),(11,17)]),('875542',rect(16,10,17,14))])
art('cider','Cidra de Outono',1,2,'392d3a',[
 ('57725a',[(16,8),(19,3),(24,3),(23,6),(18,9)]),('ad5c53',[(6,10),(10,7),(16,9),(21,7),(26,10),(26,16),(22,20),(17,21),(13,20),(9,20),(6,15)]),
 ('dd9674',[(9,11),(14,10),(14,13),(10,15)])])
art('deer','Galhos do Cervo',3,3,'283c3b',[
 ('354841',[(0,12),(3,8),(5,11),(5,7),(8,11),(8,17),(0,20)]),
 ('4d5949',[(0,17),(6,16),(8,17),(14,15),(20,16),(25,13),(31,14),(31,23),(0,23)]),
 ('725847',[(2,18),(5,15),(12,15),(15,14),(17,11),(18,8),(22,8),(22,11),(26,12),(26,14),(23,15),(20,14),(19,19),(17,22),(15,22),(15,19),(8,19),(7,22),(5,22),(5,20)]),
 ('ae8767',[(3,17),(7,15),(13,15),(16,14),(18,11),(20,9),(22,9),(22,12),(20,13),(18,15),(17,18),(10,18),(8,17)]),
 ('d5b38b',[(18,9),(17,7),(17,4),(14,2),(15,1),(19,3),(19,6),(21,5),(23,1),(24,2),(23,6),(21,9)]),
 ('2c2d33',rect(22,12,22,12)),('ae8767',[(26,12),(29,13),(28,14),(25,14)]),
 ('778261',rect(1,21,4,21)),('778261',rect(23,20,29,20))])
art('squirrel','A Noz Guardada',2,2,'36413c',[
 ('4b5949',[(0,16),(8,15),(12,18),(22,16),(31,14),(31,23),(0,23)]),
 ('795346',[(1,22),(0,19),(14,19),(18,17),(31,18),(31,21),(21,21),(18,23),(8,23)]),
 ('743e43',[(11,18),(6,17),(4,14),(5,11),(2,9),(3,5),(8,3),(13,4),(16,7),(15,11),(13,11),(12,8),(9,8),(9,12),(11,14),(14,14),(17,11),(19,9),(19,6),(22,8),(25,7),(25,10),(29,12),(27,14),(24,14),(23,16),(25,18),(22,20),(14,20)]),
 ('a96253',[(3,5),(6,3),(12,3),(15,6),(14,9),(12,7),(8,7),(7,10),(9,13),(7,14),(4,12),(4,9),(2,8)]),
 ('b98267',[(17,13),(20,11),(24,10),(27,12),(24,14),(22,14),(22,17),(19,18),(16,16)]),
 ('342d31',rect(24,11,24,11)),('d5a164',diamond(28,17,2,2)),('a37c56',rect(27,18,29,18))])
art('arrow_guard','Marca da Vigia',2,3,'3a3342',[
 ('7d5360',diamond(16,12,14,10)),('dab480',[(13,20),(13,9),(8,10),(16,2),(23,10),(18,9),(18,20)]),
 ('615050',rect(14,15,17,19))])
art('vitral','Prisma de Vitral',3,4,'292635',[
 ('634f77',diamond(16,11,13,10)),('a57696',diamond(16,11,10,8)),
 ('414b74',[(16,3),(26,11),(16,19),(16,11)]),('a8bdc6',[(16,4),(22,11),(16,15),(11,11)]),
 ('dfc2bd',diamond(16,10,2,2))])
art('cleric','Luz do Claustro',1,3,'433a4b',[
 ('82705c',[(3,23),(3,10),(7,6),(11,4),(16,3),(21,4),(25,6),(28,10),(28,23)]),
 ('c9a778',[(7,23),(7,11),(11,7),(16,5),(21,7),(24,11),(24,23)]),
 ('ead7a0',diamond(16,12,4,4)),('76546c',rect(14,16,18,22))])
art('mage','Sino do Zênite',3,2,'2c334a',[
 ('594865',diamond(15,12,13,10)),('a37a92',[(8,16),(11,14),(12,9),(15,6),(18,6),(20,9),(21,14),(24,16),(24,17),(8,17)]),
 ('dec39a',diamond(16,19,2,2)),('dec39a',diamond(23,5,2,2)),('869bb0',diamond(6,8,1,2))])
art('swamp','Sal da Bruxa do Brejo',2,2,'303a37',[
 ('5c6653',[(0,20),(7,16),(11,20),(23,15),(31,18),(31,23),(0,23)]),
 ('8e6478',[(9,18),(10,13),(14,12),(14,7),(13,6),(13,4),(18,4),(18,6),(17,7),(17,12),(21,13),(23,18)]),
 ('bd8a80',rect(13,15,19,16)),('9a9a68',diamond(25,7,3,3))])
art('philosopher','Troca Equivalente',4,4,'403045',[
 ('8f5d62',diamond(16,12,14,9)),('cd8d71',diamond(16,12,10,6)),('402d44',diamond(16,12,8,4)),
 ('dbb184',diamond(8,12,4,3)),('bd7b74',diamond(24,12,4,3)),('e8c9a1',diamond(16,12,3,3))])
art('odran','Jardim de Odran',4,3,'282c37',[
 ('53634e',[(4,23),(4,11),(8,7),(14,4),(19,4),(25,8),(27,13),(27,23)]),
 ('303b36',[(9,23),(9,12),(13,9),(18,8),(22,11),(23,23)]),
 ('b7a076',[(13,17),(11,10),(15,13),(17,8),(19,13),(23,11),(21,17)]),('927684',rect(14,19,20,20))])
art('wheat','Terra e Trigo',3,1,'70554e',[
 ('9a7057',[(0,9),(8,8),(17,10),(26,7),(31,7),(31,23),(0,23)]),
 ('b68c52',[(0,16),(7,10),(13,11),(21,7),(31,9),(31,23),(0,23)]),
 ('8a663f',[(0,21),(11,15),(18,15),(26,10),(31,10),(31,12),(19,17),(12,17),(3,23),(0,23)]),
 ('deb768',[(0,17),(4,14),(6,14),(5,10),(8,10),(9,14),(15,13),(19,9),(23,8),(23,11),(18,15),(12,15),(4,19),(0,19)])])
APPROVED = [('raw_deborite', 'Deborita Bruta', 'h3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3BfYVBNYVBNYVBNYVBNh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3BfYVBNYVBNYVBNYVBNYVBNYVBNh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3BfYVBNYVBNYVBNYVBNYVBNYVBNRzlCh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3BfYVBNYVBNYVBNYVBNRzlCYVBNh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3BfYVBNYVBNYVBNYVBNYVBNYVBNRzlCRzlCRzlCh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3BfYVBNYVBNRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCYVBNh3BfYVBNYVBNYVBNYVBNYVBNRzlCRzlCRzlCRzlCRzlCh3Bfh3Bfh3Bfh3Bfh3Bfh3Bfh3BfYVBNRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCLyc2RzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCh3Bfh3Bfh3Bfh3Bfh3BfRzlCRzlCRzlCRzlCRzlCRzlCLyc2Lyc2Lyc2Lyc2Lyc2Lyc2qoOuTzldLyc2Lyc2RzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCh3Bfh3Bfh3BfRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCLyc2Lyc2Lyc2TzldTzldqoOuqoOud1WFLyc2Lyc2Lyc2RzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCRzlCYVBNYVBNYVBNYVBNRzlCRzlCLyc2Lyc2Lyc2Lyc2yq29yq29qoOuqoOuqoOuTzldLyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2RzlCRzlCRzlCRzlCRzlCYVBNYVBNYVBNYVBNYVBNRzlCRzlCRzlCLyc2Lyc2Lyc2TzldqoOuqoOuqoOud1WFd1WFd1WFLyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2RzlCRzlCRzlCYVBNYVBNYVBNYVBNYVBNRzlCRzlCRzlCRzlCLyc2Lyc2Lyc2Lyc2d1WFqoOuqoOuqoOud1WFd1WFTzldTzldIR8rLyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2RzlCRzlCRzlCYVBNYVBNYVBNYVBNRzlCRzlCRzlCRzlCRzlCLyc2Lyc2Lyc2Lyc2d1WFqoOuqoOuqoOud1WFTzldTzldTzldIR8rLyc2Lyc2Lyc2rImrLyc2Lyc2Lyc2Lyc2RzlCRzlCYVBNRzlCRzlCRzlCLyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Tzldd1WFd1WFd1WFd1WFd1WFTzldTzldIR8rIR8rLyc2TzldrImrrImrrImrrImrTzldLyc2RzlCRzlCRzlCRzlCRzlCLyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Tzldd1WFd1WFd1WFd1WFd1WFTzldTzldIR8rTzldimKUrImrrImrrImrTzldTzldTzldRzlCRzlCRzlCRzlCRzlCLyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Tzldd1WFd1WFd1WFd1WFd1WFTzldTzldTzldimKUimKUimKUimKUTzldTzldTzldRzlCRzlCRzlCYVBNRzlCLyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2IR8rd1WFd1WFd1WFd1WFd1WFTzldTzldimKUimKUimKUimKUTzldTzldTzldTzldRzlCRzlCYVBNYVBNLyc2Lyc2Lyc2jXWHLyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2IR8rIR8rd1WFd1WFd1WFd1WFTzldTzldTzldimKUimKUimKUimKUTzldTzldTzldTzldYVBNYVBNYVBNYVBNLyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2IR8rIR8rIR8rIR8rIR8rTzldd1WFd1WFd1WFTzldTzldimKUimKUimKUimKUTzldTzldTzldRzlCYVBNYVBNjXWHYVBNZ1RXLyc2Lyc2Lyc2Lyc2Lyc2Lyc2Lyc2IR8rTzldTzldd1WFTzldTzldTzldTzldd1WFTzldTzldimKUimKUimKUimKUTzldTzldTzldLyc2Lyc2Z1RXZ1RXZ1RXZ1RXZ1RXLyc2Lyc2Lyc2Lyc2Lyc2Lyc2IR8rTzldd1WFd1WFd1WFd1WFd1WFd1WFTzldTzldTzldTzldTzldTzldTzldTzldTzldLyc2Lyc2YVBNZ1RXZ1RXZ1RXZ1RXZ1RXZ1RXLyc2Lyc2Lyc2Lyc2IR8rIR8rIR8rd1WFd1WFd1WFd1WFd1WFTzldTzldTzldTzldTzldTzldTzldTzldTzldLyc2Lyc2Lyc2RzlCYVBNZ1RXZ1RXZ1RXZ1RXZ1RXZ1RXLyc2Lyc2Lyc2IR8rIR8rIR8rTzldd1WFd1WFd1WFd1WFTzldTzldTzldTzldTzldTzldTzldTzldLyc2Lyc2Lyc2RzlCRzlCYVBNZ1RXZ1RXZ1RXZ1RXZ1RXZ1RXZ1RXLyc2Lyc2IR8rIR8rIR8rIR8rd1WFTzldTzldTzldTzldTzldTzldTzldTzldTzldTzldTzldRzlCRzlCLyc2RzlCRzlCRzlCZ1RXZ1RXZ1RXZ1RXZ1RXZ1RXZ1RXZ1RXLyc2Lyc2Lyc2Lyc2Lyc2TzldTzldTzldTzldTzldTzldTzldTzldTzldTzldTzldTzldRzlCRzlCRzlCRzlCRzlCRzlCZ1RXZ1RXZ1RXZ1RXZ1RXZ1RXZ1RXZ1RXZ1RX'), ('miners_crest', 'Brasão dos Mineiros', 'NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5gl1Qq4Bkq4Bkgl1Qgl1Qq4Bkq4Bkgl1Qgl1Qq4Bkq4Bkgl1Qgl1Qq4Bkq4Bkgl1Qgl1Qq4Bkq4Bkgl1Qgl1Qq4Bkq4Bkgl1Qgl1Qq4Bkq4Bkgl1QNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5WUJSNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5WUJSWUJSWUJSNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5q4BkNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5WUJSWUJSm25fWUJSWUJSNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5q4BkNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5WUJSWUJSm25fOCc4m25fWUJSWUJSNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5mG5tNCo5NCo5NCo5NCo5WUJSWUJSm25fOCc4OCc4OCc4m25fWUJSWUJSNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5X0dQNCo5NCo5mG5twKCLmG5tNCo5NCo5WUJSWUJSm25fOCc4OCc4roanOCc4OCc4m25fWUJSWUJSNCo5NCo5NCo5mG5tNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5mG5tNCo5NCo5WUJSWUJSm25fOCc4OCc4roanroanroanOCc4OCc4m25fWUJSWUJSNCo5mG5tmG5tmG5tNCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5q4BkNCo5NCo5NCo5NCo5NCo5WUJSWUJSm25fOCc4OCc4roanroanroanroanroanOCc4OCc4m25fWUJSWUJSNCo5mG5tNCo5NCo5NCo5NCo5q4BkNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5WUJSWUJSm25fOCc4OCc4roanroanxau8xau8roanelmGelmGOCc4OCc4m25fWUJSWUJSNCo5NCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5WUJSWUJSm25fOCc4OCc4roanroanroanxau8xau8VT1pVT1pVT1pVT1pOCc4OCc4m25fWUJSWUJSNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5WUJSWUJSm25fOCc4OCc4elmGelmGelmGVT1pVT1pVT1pVT1pOCc4OCc4m25fWUJSWUJSNCo5NCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5NCo5WUJSWUJSm25fOCc4OCc4elmGelmGVT1pVT1pVT1pOCc4OCc4m25fWUJSWUJSNCo5mG5tNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5q4BkNCo5NCo5NCo5NCo5NCo5NCo5WUJSWUJSm25fOCc4OCc4elmGVT1pVT1pOCc4OCc4m25fWUJSWUJSNCo5mG5twKCLmG5tNCo5NCo5NCo5q4BkNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5NCo5NCo5NCo5WUJSWUJSm25fOCc4OCc4VT1pOCc4OCc4m25fWUJSWUJSNCo5NCo5NCo5mG5tNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5WUJSWUJSm25fOCc4OCc4OCc4m25fWUJSWUJSNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5WUJSWUJSm25fOCc4m25fWUJSWUJSNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5q4BkNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5WUJSWUJSm25fWUJSWUJSNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5q4BkNCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5WUJSWUJSWUJSNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5X0dQNCo5NCo5NCo5NCo5gl1Qq4Bkq4Bkgl1Qgl1Qq4Bkq4Bkgl1Qgl1Qq4Bkq4Bkgl1Qgl1QWUJSq4Bkgl1Qgl1Qq4Bkq4Bkgl1Qgl1Qq4Bkq4Bkgl1Qgl1Qq4Bkq4Bkgl1QNCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5NCo5')]

# Pequenos contrastes de movimento, luz e clima. Aplicados na grade real,
# não por filtro global: os dois murais aprovados não entram neste passe.
LIFE = {
    "cherry_mist": [("d8a1b4",[(0,7),(4,6),(7,7),(4,8)]), ("db9bb0",rect(11,11,12,11)),
        ("e2acbb",rect(14,15,15,15)), ("a3abad",[(18,17),(21,17),(17,18),(17,19)]),
        ("cbb1a1",rect(23,7,24,8))],
    "long_horizon": [("bbab8f",rect(14,7,16,8)), ("a3aaa3",rect(23,4,28,4)),
        ("a4b098",[(0,15),(5,13),(8,14),(5,15)]), ("779680",rect(20,17,24,17))],
    "quiet_lake": [("98a297",rect(23,15,26,15)), ("b7ba9d",rect(23,17,27,17)),
        ("8da6a2",rect(21,19,25,19)), ("6b8688",rect(6,16,10,16))],
    "ness_trace": [("8aab9c",rect(1,16,6,16)), ("9caf96",rect(9,17,15,17)),
        ("80a395",rect(18,18,21,18)), ("769897",rect(26,16,30,16)),
        ("bed0a9",rect(26,5,26,5))],
    "forge": [("774540",rect(1,19,30,22)), ("67413e",rect(1,21,8,22)),
        ("f1c27f",[(13,17),(16,14),(17,16),(20,13),(19,18),(15,19)]),
        ("dc8457",rect(5,6,6,7)), ("f2bf7b",rect(25,5,26,6)), ("a75e4d",rect(28,10,29,11))],
    "copper_wind": [("b7b485",rect(1,4,5,4)), ("72958a",rect(23,3,29,3)),
        ("7f9a87",rect(2,18,8,18)), ("789b8d",rect(24,19,30,19)),
        ("f5c490",rect(14,8,18,10))],
    "village_bread": [("7e5144",rect(2,19,28,21)), ("d49a63",rect(6,16,11,17)),
        ("f1cd8e",rect(11,10,14,11)), ("f1cd8e",rect(19,10,21,11))],
    "cider": [("e5a17e",rect(8,11,12,12)), ("758967",rect(20,5,24,6)), ("6f4e54",rect(5,21,26,22))],
    "deer": [("738267",[(4,8),(5,6),(6,8),(6,12),(4,11)]),
        ("75836a",rect(25,17,28,17)), ("d1a17a",rect(9,16,13,16)),
        ("e5c397",rect(21,11,21,11)), ("805a4c",rect(23,13,26,13))],
    "squirrel": [("ba7760",[(4,6),(6,4),(11,4),(13,5),(13,7),(10,6),(6,7)]),
        ("cba883",[(18,14),(22,12),(22,15),(19,15)]),
        ("eed195",rect(27,16,28,16)), ("8c9b6a",rect(3,16,6,16)),
        ("9fa275",rect(1,3,2,4)), ("ab9d74",rect(29,7,30,8))],
    "arrow_guard": [("554251",rect(2,3,4,20)), ("554251",rect(27,3,29,20)),
        ("e6c397",rect(15,7,17,13)), ("a88170",rect(8,19,10,20))],
    "vitral": [("6a636e",rect(4,3,5,6)), ("7b6977",rect(26,17,27,20)),
        ("c38da5",diamond(11,9,3,2)), ("788caf",diamond(19,12,3,3)),
        ("e9d2c3",diamond(16,10,2,2)), ("afa29e",rect(15,20,17,21))],
    "cleric": [("a69279",rect(1,11,3,15)), ("aa987b",rect(28,11,30,15)),
        ("f1d29a",rect(11,8,13,10)), ("ece2b1",diamond(16,12,3,3)),
        ("93758a",rect(15,17,16,20))],
    "mage": [("b3a0b3",diamond(11,5,1,1)), ("8fa3b4",diamond(27,11,1,1)),
        ("d3a79d",rect(15,8,17,13)), ("ad8599",rect(13,16,20,16))],
    "swamp": [("769178",rect(3,20,7,20)), ("9ea581",rect(25,20,29,20)),
        ("dfab88",rect(15,13,16,16)), ("546e62",rect(5,13,6,17)),
        ("9ca575",diamond(26,7,2,2))],
    "philosopher": [("e6b78b",diamond(9,11,2,1)), ("e6b78b",diamond(23,11,2,1)),
        ("a67072",rect(14,2,17,2)), ("d4a190",diamond(16,11,2,2))],
    "odran": [("788762",rect(7,8,9,10)), ("79886b",rect(23,11,25,13)),
        ("cb9e92",rect(5,14,6,15)), ("c49b91",rect(24,16,25,17)),
        ("dbc294",rect(15,14,19,15))],
    "wheat": [("e6bb76",rect(7,8,8,11)), ("e6bb76",rect(17,8,18,12)),
        ("d9b07c",rect(22,6,23,9)), ("947451",rect(0,21,6,22))]
}
for slug,_,_,_,img in results:
    d=ImageDraw.Draw(img)
    for color, shape in LIFE.get(slug,()):
        pts=[(round(x*(img.width-1)/31),round(y*(img.height-1)/23)) for x,y in shape]
        d.polygon(pts,fill="#"+color)

# Two approved masters: stored as original bytes, enforced by the check script.
for slug,name,encoded in APPROVED:
    results.append((slug,name,8,6,Image.frombytes('RGB',(32,24),base64.b64decode(encoded))))

assert len(results)==22 and len({p[0] for p in results})==22
target = base/'scripts/systems/village_painting_catalog.gd'
def literal(s): return '"'+s.replace('"','\\"')+'"'
lines = ['extends RefCounted','## Original Cuboterra art. Rebuild with tools/gen_village_paintings.py.','', 'const ORIGINAL_WORKS := {']
for slug,name,w,h,img in results:
    raw=img.tobytes()
    pixels=list(zip(raw[::3],raw[1::3],raw[2::3]))
    colors=sorted(set(pixels))
    packed=bytes(c for rgb in colors for c in rgb)+bytes(colors.index(p) for p in pixels)
    fields=[literal(name),f'Vector2i({w}, {h})',f'Vector2i({img.width}, {img.height})',str(len(colors)),literal(base64.b64encode(packed).decode())]
    lines.append(f'    "{slug}": [{", ".join(fields)}],')
lines+=['}', '', 'static var WORKS: Dictionary = _all_works()', '', '',
        'static func _all_works() -> Dictionary:',
        '    var out := ORIGINAL_WORKS.duplicate()',
        '    out.merge(preload("res://scripts/systems/painting_expansion/paintings_biomas.gd").WORKS)',
        '    out.merge(preload("res://scripts/systems/painting_expansion/paintings_vila.gd").WORKS)',
        '    out.merge(preload("res://scripts/systems/painting_expansion/paintings_aventura.gd").WORKS)',
        '    return out', '', '', 'static func image(id: String) -> Image:', '    if not WORKS.has(id):', '        return null', '    var entry: Array = WORKS[id]', '    var dims: Vector2i = entry[2]', '    var palette_bytes: int = entry[3] * 3', '    var packed := Marshalls.base64_to_raw(entry[4])', '    if palette_bytes == 0:',
        '        var raster := Image.new()',
        '        return raster if raster.load_png_from_buffer(packed) == OK else null',
        '    var rgb := PackedByteArray()', '    rgb.resize(dims.x * dims.y * 3)', '    for i in dims.x * dims.y:', '        var from: int = packed[palette_bytes + i] * 3', '        rgb[i*3] = packed[from]', '        rgb[i*3+1] = packed[from+1]', '        rgb[i*3+2] = packed[from+2]', '    return Image.create_from_data(dims.x, dims.y, false, Image.FORMAT_RGB8, rgb)', '']
target.write_text('\n'.join(lines))
if '--sheet' in __import__('sys').argv:
    from PIL import ImageFont
    chosen=Path(__import__('sys').argv[-1])
    board=Image.new('RGB',(940,1276),'#242027')
    d=ImageDraw.Draw(board)
    fontdir='/usr/share/fonts/truetype/dejavu/DejaVu'
    title=ImageFont.truetype(fontdir+'Serif.ttf',40)
    label=ImageFont.truetype(fontdir+'Sans.ttf',15)
    small=ImageFont.truetype(fontdir+'Sans.ttf',13)
    d.text((31,20),'CUBOTERRA  /  COLEÇÃO DE PAREDE',font=label,fill='#BF9B80')
    d.text((29,45),'22 quadros originais',font=title,fill='#F1E6D4')
    d.text((32,100),'Arte em baixa resolução · dimensões em largura × altura',font=label,fill='#CDB9B1')
    for i,(_,name,w,h,img) in enumerate(results[-2:]+results[:-2]):
        x=30+(i%4)*220; y=145+(i//4)*185
        d.rectangle((x,y,x+207,y+135),fill='#302833')
        zoom=min(180//img.width,114//img.height)
        thumb=img.resize((img.width*zoom,img.height*zoom),Image.Resampling.NEAREST)
        px=x+(208-thumb.width)//2; py=y+(136-thumb.height)//2
        d.rectangle((px-3,py-3,px+thumb.width+2,py+thumb.height+2),fill='#7B5646')
        board.paste(thumb,(px,py))
        d.text((x,y+143),name,font=label,fill='#F0DFCF')
        d.text((x,y+163),f'{w} × {h} blocos',font=small,fill='#CEB7AA')
    board.save(chosen,optimize=True)
