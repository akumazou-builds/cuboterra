"""Cut three original painting atlases into 30 stable game textures."""
import argparse, base64, io
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageOps
import numpy as np
from itertools import groupby

WORKS={
"biomas":[("cherry_stream","Riacho das Cerejeiras",4,4),("moon_ness","Ness ao Luar",4,5),("lavender_mill","Moinho da Lavanda",4,4),
 ("snow_pass","Farol do Passo Nevado",3,5),("firefly_walk","Vaga-lumes do Brejo",2,2),("oak_gale","Vento nos Carvalhos",3,5),
 ("mushroom_chamber","Gruta dos Cogumelos",3,4),("spruce_morning","Manhã dos Pinheiros",3,5),
 ("tide_cliffs","Falésias da Maré",4,4),("thunder_terraces","Tormenta no Vale",6,4)],
"vila":[("watchtower_dusk","Vigia ao Entardecer",3,4),("cleric_home","Casa do Clérigo",3,4),
 ("mage_observatory","Observatório do Mago",3,5),("hammer_sparks","Faíscas da Ferraria",2,2),
 ("waterwheel_harvest","Colheita da Roda-d’Água",6,4),("oak_squirrel","Salto do Esquilo",2,2),
 ("forest_deer","Cervo e Filhote",4,4),("meadow_horses","Cavalos do Prado",4,4),
 ("orchard_apiary","O Apiário em Flor",2,2),("harbor_lamplight","Porto à Luz de Lamparina",3,5)],
"aventura":[("deborite_gallery","Galeria de Deborita",6,4),("flooded_gate","Portão Afundado",4,3),
 ("minecart_turn","Curva da Mina",5,3),("alchemist_desk","Bancada do Alquimista",2,2),
 ("prism_nave","Nave dos Prismas",4,6),("sleeping_digger","O Sono de Brocaço",5,3),
 ("root_bridge","Ponte das Raízes",4,4),("furnace_depths","Profundezas da Fornalha",5,3),
 ("fallen_crown_garden","Jardim da Coroa Caída",6,4),("path_three_lanterns","Trilha das Três Luzes",8,6)]}

def find_spans(values,n):
    bands=[]
    for ink,g in groupby(enumerate(values>.32),lambda x:x[1]):
        rows=list(g)
        if ink and len(rows) > len(values)/(4*n):
            bands.append((rows[0][0],rows[-1][0]+1))
    return bands

def split(im, grid=None):
    white=(np.asarray(im).min(axis=2)>228)
    if grid is None:
        x=find_spans((~white).mean(axis=0),5)
        y=find_spans((~white).mean(axis=1),2)
        if len(x)!=5 or len(y)!=2:
            raise ValueError(f"Calibrate atlas grid explicitly: x={x}, y={y}")
    else:
        x,y=grid
    for top,down in y:
        for left,right in x:
            crop=im.crop((left+2,top+2,right-2,down-2))
            assert min(crop.size)>72
            yield crop

def render(art,w,h):
    # Crisp textures: 16–20 pixels per wall block. Biggest canvas is 128×96.
    px=min(20,128//max(w,h))
    size=(w*px,h*px)
    art=ImageOps.fit(art,size,Image.Resampling.LANCZOS,centering=(0.5,0.54))
    return art.quantize(colors=72,dither=Image.Dither.NONE)

def write(group,images,out):
    def quote(x): return '"'+x.replace('"','\\"')+'"'
    lines=['extends RefCounted','## Cuboterra original art. Runtime loads only the textures a world uses.','','const WORKS := {']
    for entry,img in zip(WORKS[group],images,strict=True):
        key,name,w,h=entry
        b=io.BytesIO(); img.save(b,format='PNG',optimize=True)
        payload=quote(base64.b64encode(b.getvalue()).decode())
        lines.append(f'    "{key}": [{quote(name)}, Vector2i({w}, {h}), Vector2i({img.width}, {img.height}), 0, {payload}],')
    lines.extend(['}', ''])
    (out/f"paintings_{group}.gd").write_text('\n'.join(lines))

def sheet(art,file):
    im=Image.new('RGB',(1240,1420),'#211e24'); d=ImageDraw.Draw(im)
    path='/usr/share/fonts/truetype/dejavu/DejaVu'
    fonts=[ImageFont.truetype(path+x+'.ttf',size) for x,size in [('Serif',42),('Sans',20),('Sans',14)]]
    d.text((25,20),'30 novos quadros do Cuboterra',font=fonts[0],fill='#F0DAC4')
    d.text((27,80),'Biomas · Vida nas vilas · Exploração',font=fonts[1],fill='#CCAAA0')
    for i,(entry,pic) in enumerate(art):
        x=27+i%5*239; y=126+i//5*210
        d.rectangle((x,y,x+220,y+174),fill='#302831')
        factor=min(205/pic.width,153/pic.height)
        disp=pic.convert('RGB').resize((int(pic.width*factor),int(pic.height*factor)),Image.Resampling.NEAREST)
        midx=x+110-disp.width//2; midy=y+87-disp.height//2
        d.rectangle((midx-2,midy-2,midx+disp.width+1,midy+disp.height+1),fill='#a88469')
        im.paste(disp,(midx,midy))
        d.text((x,y+180),entry[1],font=fonts[2],fill='#F2DED2')
        d.text((x,y+195),f'{pic.width} × {pic.height} px',font=fonts[2],fill='#C2AAA4')
    im.save(file,optimize=True)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('biomas', type=Path)
    parser.add_argument('vila', type=Path)
    parser.add_argument('aventura', type=Path)
    parser.add_argument('--grid',type=Path)
    parser.add_argument('--sheet',type=Path)
    args=parser.parse_args()
    import json
    grids=json.loads(args.grid.read_text()) if args.grid else {}
    output=Path(__file__).resolve().parents[1]/'scripts'/'systems'/'painting_expansion'
    output.mkdir(exist_ok=True)
    collection=[]
    for group in WORKS:
        original=Image.open(getattr(args,group)).convert('RGB')
        images=[render(crop,row[2],row[3]) for crop,row in zip(split(original,grids.get(group)),WORKS[group],strict=True)]
        write(group,images,output)
        collection.extend(zip(WORKS[group],images,strict=True))
    if args.sheet:
        sheet(collection,args.sheet)

if __name__=='__main__': main()
