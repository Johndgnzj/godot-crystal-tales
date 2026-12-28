"""芳蕾鎮 HD-2D 試驗場景的資料產生器（需 Pillow）。

用法：python3 tools/hd2d_town_data.py [world.json 輸出資料夾]
讀 map-def.json 的藍圖與 props，產出場景用的 town_map.json 與 tex/mask.png；
圍籬與石牆模型（buildings/fences.glb、stonework.glb）依 town_map.json 建模，改版面後要重建；
有給資料夾時，另輸出 hd2d-world-builder 可檢查的 world.json／routes.json。
"""
import json,sys
from pathlib import Path
from PIL import Image
R=str(Path(__file__).resolve().parent.parent)+'/';T=R+'godot-project/scenes/world/hd2d_trial/'
m=json.load(open(R+'assets-source/map/map-def.json'))['regions']['M1']['maps']['town'];G=m['terrain']
# --- 地面遮罩 ---
mask=Image.new('RGB',(40,40))
for y in range(40):
    for x in range(40):
        c=G[y][x]; mask.putpixel((x,y),(255 if c in'dB' else 0,255 if c=='f' else 0,255 if c in '^#' else 0))
mask.save(T+'tex/mask.png')
# --- world.json (tool format, metres; 1 cell = 1 m) ---
H=1.2
floors=[dict(name='北坡平台',x=0,z=0,X=40,Z=7,y=H,thickness=1.9),dict(name='礦坑石階',x=22,z=7,X=25,Z=9,y=H,type='stairs',axis='z',end=0),
 dict(name='鎮內平地',x=0,z=9,X=40,Z=40,y=0),dict(name='階旁平地左',x=0,z=7,X=22,Z=9,y=0),dict(name='階旁平地右',x=25,z=7,X=40,Z=9,y=0)]
solids=[]
def walk(x,y):
    if y<9: return x in(22,23,24) and y>=3
    return G[y][x] in 'gdB'
for y in range(40):
    x=0
    while x<40:
        if walk(x,y): x+=1;continue
        s=x;k=G[y][x]
        while x<40 and not walk(x,y) and G[y][x]==k:x+=1
        b=H if y<7 else 0
        if x>s: solids.append(dict(kind='box',x=s,z=y,X=x,Z=y+1,y=b,top=b+{'f':3.2,'^':2.6,'#':1.0}.get(k,1.0),tint={'f':'4c7a34','^':'77727f','#':'8d8578'}.get(k,'7a7a7a')))
D={'house_cottage':2.2,'building_shrine':2.8}
FP={'house_cottage_floret_a':(2,1),'building_shrine_floret_a':(3,2),'building_mayor_floret_a':(5,2),'building_shop_floret_a':(5,2),'building_smithy_floret_a':(5,2),'building_guild_floret_a':(6,2),'building_inn_floret_a':(6,2)}
WIDTH={'house_cottage_floret_a':69,'building_shrine_floret_a':91,'building_mayor_floret_a':146,'building_shop_floret_a':148,'building_smithy_floret_a':163,'building_guild_floret_a':195,'building_inn_floret_a':154}
props=[];lights=[]
for p in m['props']:
    i=p['id'];x,z=p['cell'];fw,fh=FP.get(i,(4,4) if 'crop' in i else (1,1))
    q=dict(id=i,x=x+fw/2,z=z+fh-(0 if i in FP else .25));
    if 'crop' in i or 'fence' in i: q=dict(id=i,x=x,z=z)
    if i in FP:
        w=WIDTH[i]/32;dep=2.2 if 'cottage' in i else 2.8 if 'shrine' in i else 3.0
        q.update(z=z+fh-.05,w=w,depth=dep);solids.append(dict(kind='house',name=i,roof='gable',facing='S',x=round(q['x']-w/2,3),z=round(q['z']-dep,3),X=round(q['x']+w/2,3),Z=round(q['z'],3),y=0,top=4.2))
    elif 'lamp' in i:
        q['y']=0; lights.append(dict(x=q['x'],z=q['z'],y=2.6))
    elif 'tree' in i: solids.append(dict(kind='tree',x=q['x']-.3,z=q['z']-.3,X=q['x']+.3,Z=q['z']+.3,y=H if z<7 else 0,top=(H if z<7 else 0)+4.5,crown='conifer' if 'pine' in i else 'round',spread=2.4)) if z>=9 else None
    elif 'fence' in i:
        k=i.split('tile_')[1]
        s=(x,z+.35,x+1,z+.65) if '_h' in k else (x+.35,z,x+.65,z+1)
        if 'corner' in k: s=(x+.2,z+.2,x+.8,z+.8)
        if 'open' not in k: solids.append(dict(kind='box',x=s[0],z=s[1],X=s[2],Z=s[3],y=0,top=.9,tint='8a5a2b'))
    elif 'crop' not in i: solids.append(dict(kind='box',x=q['x']-.4,z=q['z']-.4,X=q['x']+.4,Z=q['z']+.2,y=0,top=1.4,tint='b0904a'))
    props.append(q)
solids.sort(key=lambda s:(s['z'],s['x']))
npc=dict(gray=(592,592),mira=(176,592),rossel=(656,496),hank=(528,720),martha=(720,720),warden=(752,304))
spots=[['南側住家',18.2,29.5,0],['中央廣場',23.5,22.5,0],['旅店門前',14.2,22,0],['教會門前',28.2,16.8,0],['礦坑口',23.5,4,H],['東出口',38.5,18.8,0],['西出口',1,18,0],['南門',19,38.5,0]]
OUT=sys.argv[1]+'/' if len(sys.argv)>1 else None
cam=dict(pitch=35,distance=19,fov=26,lift=1.0,ahead=0)
if OUT: json.dump(dict(version=1,name='芳蕾鎮',player=dict(height=1.45,radius=.26,step=.35),floors=floors,solids=solids,lights=lights,spots=spots,camera=cam),open(OUT+'world.json','w'),ensure_ascii=False,indent=1)
r=[[[18.2,29.5,0],[23.5,29.5,0],[23.5,22.5,0],[23.5,9.2,0],[23.5,6.8,H],[23.5,4,H],[23.5,6.8,H],[23.5,9.2,0],[23.5,20.6,0],[32.5,20.6,0],[32.5,19,0],[38.5,19,0]],
 [[23.5,22.5,0],[21.5,23.6,0],[19,23.6,0],[17,22.5,0],[14.2,22.5,0],[4.8,22.5,0],[4.8,18.2,0],[1,18,0]],[[18.2,29.5,0],[18.5,31,0],[18.5,35.5,0],[19,38.5,0]],[[23.5,19.5,0],[27.5,19.5,0],[27.6,16.8,0],[28.2,16.8,0]],
 [[14.2,22,0],[14.2,18,0,False]],[[23.5,4,H],[28,4,H,False]],[[1,18,0],[1,14,0,False]]]
if OUT: json.dump(r,open(OUT+'routes.json','w'))
json.dump(dict(floors=floors,solids=solids,lights=lights,props=props,spots=spots,terrain=G,npc={k:[v[0]/32,v[1]/32] for k,v in npc.items()}),open(T+'town_map.json','w'),ensure_ascii=False)
