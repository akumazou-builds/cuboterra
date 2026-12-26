"""Verifica o conteúdo embarcado, sem Godot, arquivos importados ou saves."""
from base64 import b64decode
from io import BytesIO
from pathlib import Path
import re
import numpy as np
from PIL import Image
from materials import reduce_art
from geodes import VEINS


def decode(text, key):
    raw = b64decode(re.search(r'const '+key+r' := "([^"]+)"',text).group(1))
    with Image.open(BytesIO(raw)) as data:
        return np.asarray(data.convert('RGBA'))


def main():
    base = Path(__file__).resolve().parents[1]
    source = (base/'scripts/voxel/atlas_data.gd').read_text(encoding='utf-8')
    for page in ['PNG','EXTRA']:
        master = decode(source,page+'_64')
        assert master.shape == (1024,1024,4)
        for n in [32,16]:
            key = 'PNG_B64' if (page,n)==('PNG',32) else page+'_'+str(n)
            got = decode(source,key)
            expected = np.asarray(reduce_art(master.astype(np.float32)/255,n))
            delta = np.abs(got.astype(int)-expected)
            assert delta.max() <= 1 and not delta[...,3].any(), (key,delta.max())
            print(key,'redução da matriz 64 px confirmada')
            if page=='PNG':
                if n==32:
                    assert np.array_equal(got, np.asarray(Image.open(base/'assets/textures/atlas.png')))
                faces=[]
                for tile in VEINS:
                    y,x = divmod(tile,16)
                    patch=got[y*n:(y+1)*n,x*n:(x+1)*n,:3]
                    faces.append(patch.astype(float) @ [.25,.62,.13])
                # Impedir que os sete desenhos voltem a ser uma recoloração.
                correlation = np.corrcoef(np.array(faces).reshape(7,-1))
                peak = abs(correlation-np.eye(7)).max()
                print(n,'px, correlação máxima dos veios em escala de cinza',round(peak,3))
                assert peak<.85


if __name__ == '__main__':
    main()
