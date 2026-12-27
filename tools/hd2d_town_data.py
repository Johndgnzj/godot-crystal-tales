"""芳蕾鎮 HD-2D 試驗場景的資料產生器（需 Pillow）。

用法：python3 tools/hd2d_town_data.py [world.json 輸出資料夾]
讀 map-def.json 的藍圖與 props，產出場景用的 town_map.json 與 tex/*.png；
有給資料夾時，另輸出 hd2d-world-builder 可檢查的 world.json／routes.json。
"""
import json,random,math,sys
from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter
R=str(Path(__file__).resolve().parent.parent)+'/';T=R+'godot-project/scenes/world/hd2d_trial/'
random.seed(7)
m=json.load(open(R+'assets-source/map/map-def.json'))['regions']['M1']['maps']['town'];G=m['terrain']
# --- textures cut from the approved painting, plus small procedural pixel swatches ---
src=Image.open(R+'godot-project/assets/map/floret/floret_town.png').convert('RGB')
def tile(box,out):
    a=src.crop(box);w,h=a.size;b=Image.new('RGB',(w,h))
    for x in(0,1):
        for y in(0,1): b.paste(a,(x*w-w//2,y*h-h//2))
    k=Image.new('L',(w,h),0);ImageDraw.Draw(k).ellipse((w*.12,h*.12,w*.88,h*.88),fill=255)
    k=k.filter(ImageFilter.GaussianBlur(w*.07));Image.composite(a,b,k).save(T+'tex/'+out)
tile((830,300,1060,500),'grass.png')
tile((680,660,840,820),'path.png')
def noise(im,a):
    p=im.load()
    for y in range(im.height):
        for x in range(im.width):
            c=p[x,y]
            if len(c)==4 and c[3]==0: continue
            n=random.randint(-a,a);p[x,y]=tuple(max(0,min(255,v+n)) for v in c[:3])+c[3:]
def stones(w,h,out,base):
    im=Image.new('RGB',(w,h),tuple(int(v*.45) for v in base));d=ImageDraw.Draw(im);y=0;row=0
    while y<h:
        x=-(row%2)*6
        while x<w:
            k=random.choice((10,12,14));s=random.uniform(.82,1.12);c=tuple(int(v*s) for v in base)
            d.rectangle((x+1,y+1,x+k-1,y+7),fill=c);d.line((x+1,y+1,x+k-1,y+1),fill=tuple(min(255,int(v*1.22)) for v in c));x+=k
        y+=8;row+=1
    noise(im,6);im.save(T+'tex/'+out)
stones(96,64,'stone.png',(150,140,124))
im=Image.new('RGB',(32,96));d=ImageDraw.Draw(im)
for x in range(32):
    s=.72+.3*abs(math.sin(x*.55));d.line((x,0,x,96),fill=(int(118*s),int(110*s),int(128*s)))
for i in range(14):
    x,y=random.randrange(32),random.randrange(96);d.line((x,y,x+random.randint(3,9),y+1),fill=(66,60,76))
noise(im,7);im.save(T+'tex/rock.png')
im=Image.new('RGB',(32,32));d=ImageDraw.Draw(im)
for y in range(32):
    s=.8+.25*abs(math.sin(y*.8));d.line((0,y,32,y),fill=(int(128*s),int(82*s),int(38*s)))
noise(im,8);im.save(T+'tex/wood.png')
# timber side wall, 1 px = 1/32 m, top part covers the gable
im=Image.new('RGB',(96,128),(205,184,142));noise(im,6);d=ImageDraw.Draw(im);W=(122,76,34);L=(156,102,50)
def beam(p,w=6): d.line(p,fill=(74,44,20),width=w+2);d.line(p,fill=W,width=w);d.line([(x,y-1) for x,y in p],fill=L,width=1)
for x in(3,48,92): beam([(x,0),(x,128)])
beam([(0,62),(96,62)]);beam([(3,64),(48,104)],4);beam([(92,64),(48,104)],4);beam([(20,62),(48,20)],4);beam([(76,62),(48,20)],4)
st=Image.open(T+'tex/stone.png').crop((0,0,96,24));im.paste(st,(0,104));im.save(T+'tex/side.png')
# grass / flower clumps
for i,(cs,fl) in enumerate([(((96,140,30),(130,172,44),(70,108,24)),None),(((84,126,34),(150,182,60),(62,98,24)),(244,226,120)),(((90,132,34),(126,166,50),(64,100,26)),(236,240,246))]):
    im=Image.new('RGBA',(32,24));d=ImageDraw.Draw(im)
    for k in range(22):
        x=random.randint(5,27);h=random.randint(5,15);d.line((x,23,x+random.randint(-4,4),23-h),fill=random.choice(cs)+(255,))
    if fl:
        for k in range(5): x,y=random.randint(5,26),random.randint(5,13);d.rectangle((x,y,x+1,y+1),fill=fl+(255,))
    im.save(T+f'tex/tuft{i}.png')
im=Image.new('RGBA',(32,40));d=ImageDraw.Draw(im)
for k in range(20):
    x=random.randint(3,28);h=random.randint(20,34);c=random.choice(((198,158,52),(226,188,78),(164,126,40)))+(255,)
    d.line((x,39,x+random.randint(-2,2),39-h),fill=c);d.line((x-1,39-h,x+1,45-h),fill=(238,208,110,255),width=2)
im.save(T+'tex/wheat.png')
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
