# 在本目錄執行：python3 key_battle_face.py
# 洋紅底去背：依「紅藍同時高於綠」的程度算透明度，再把背景色從邊緣扣掉
import numpy as np
from PIL import Image
for n in ['goblin_chief','bear_dire','shadow_demon']:
    a=np.asarray(Image.open(f'{n}/battle_face_{n}_raw.png').convert('RGB')).astype(float)
    ex=np.minimum(a[...,0],a[...,2])-a[...,1]
    al=1-np.clip((ex-130)/(240-130),0,1)
    bg=np.array([254,1,252.])
    c=np.clip((a-bg*(1-al[...,None]))/np.maximum(al[...,None],.05),0,255)
    edge=(al<.999)
    k=np.minimum(c[...,0],c[...,2])-c[...,1]
    for ch in (0,2): c[...,ch]=np.where(edge,c[...,ch]-np.clip(k,0,None)*.8,c[...,ch])
    o=np.dstack([np.clip(c,0,255),al*255]).astype('uint8')
    Image.fromarray(o).resize((640,640),Image.LANCZOS).save(f'../../../godot-project/assets/ui/portrait_{n}.png',optimize=True)
