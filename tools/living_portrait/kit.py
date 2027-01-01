# 分層立繪共用工具。座標一律用 1086×1448（各角色原立繪放大後）。
import cv2,numpy as np,json,os,tempfile
from collections import OrderedDict
W,H,S=1086,1448,2
HERE=os.path.dirname(os.path.abspath(__file__)); REPO=os.path.abspath(HERE+"/../..")
TMP=os.path.join(tempfile.gettempdir(),"living_portrait"); os.makedirs(TMP,exist_ok=True)   # 檢查用的對照圖放這裡
Y,X=np.mgrid[0:H,0:W].astype(np.float32)
CY=np.array([255,255,0.])
blur=lambda m,s: cv2.GaussianBlur(np.asarray(m,np.float32),(0,0),s)
mix=lambda a,b,m: a*(1-m[...,None])+b*m[...,None]
def poly(p,f=.8):
    m=np.zeros((H*S,W*S),np.uint8); cv2.fillPoly(m,[np.round(np.array(p,float)*S).astype(np.int32)],255); m=cv2.resize(m,(W,H),interpolation=cv2.INTER_AREA).astype(np.float32)/255
    return blur(m,f) if f else m
def key(c): return blur(1-np.clip((np.minimum(c[...,0],c[...,1])-c[...,2]-60)/90,0,1),.5)
def despill(c):
    c=c.copy(); m=np.maximum(c[...,2],25); e=np.minimum(c[...,0],c[...,1])-c[...,2]; k=np.clip((e-25)/25,0,1)   # 只處理明顯偏青的邊緣
    for i in (0,1): c[...,i]=c[...,i]*(1-k)+np.minimum(c[...,i],m*1.05)*k
    return c
def matte(fg,bg,lo=10,hi=36): return blur(np.clip((np.abs(fg-bg).max(2)-lo)/(hi-lo),0,1),.6)
def grow(m,n): return cv2.dilate(np.asarray(m,np.float32),cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(2*n+1,)*2))
def shrink(m,n): return cv2.erode(np.asarray(m,np.float32),cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(2*n+1,)*2))
def close(m,n): return shrink(grow(m,n),n)
def inpaint(c,m,r=5): return cv2.inpaint(np.clip(c,0,255).astype(np.uint8),(m>.02).astype(np.uint8)*255,r,cv2.INPAINT_TELEA).astype(np.float32)
def grid(i,b,s,st=20):
    x0,y0,x1,y1=b; c=cv2.resize(np.clip(i[y0:y1,x0:x1,:3],0,255).astype(np.uint8),None,fx=s,fy=s,interpolation=2)
    for x in range(-(-x0//st)*st,x1,st): cv2.line(c,(int((x-x0)*s),0),(int((x-x0)*s),9999),(0,0,255) if x%(st*5)==0 else (255,255,255),1);cv2.putText(c,str(x),(int((x-x0)*s),10),0,.38,(0,0,255))
    for y in range(-(-y0//st)*st,y1,st): cv2.line(c,(0,int((y-y0)*s)),(9999,int((y-y0)*s)),(0,0,255) if y%(st*5)==0 else (255,255,255),1);cv2.putText(c,str(y),(0,int((y-y0)*s)),0,.38,(0,0,255))
    return c
MAIN=("ludo","marin","alan"); src=lambda id: f"{REPO}/assets-source/role/{'main' if id in MAIN else 'enemies' if id=='necro' else 'npc'}/{id}/live/codex"
class Char:
    def __init__(s,id):
        s.id=id; o=cv2.imread(f"{REPO}/godot-project/assets/ui/portrait_{id}.png",-1).astype(np.float32); o[...,:3]*=o[...,3:]/255
        O=np.clip(cv2.resize(o,(W,H),interpolation=cv2.INTER_CUBIC),0,255); a=O[...,3:]/255; s.A=a[...,0]; s.col=np.where(a>.02,np.clip(O[...,:3]/np.maximum(a,.02),0,255),0)
        s.G=s.col*a+CY*(1-a); s.C={}; s.L=OrderedDict()
    def load(s,name,box,move=True):
        """讀 Codex 底圖，用 box 內（兩張都沒改的地方）對齊位移；底圖長寬比不同時 move="affine"。"""
        c=cv2.imread(f"{src(s.id)}/{name}.png").astype(np.float32); x0,y0,x1,y1=box; w=np.eye(2,3,dtype=np.float32)
        if c.shape[:2]!=(H,W): c=cv2.resize(c,(W,H),interpolation=cv2.INTER_CUBIC)
        g=lambda i: cv2.cvtColor(np.clip(i,0,255).astype(np.uint8),cv2.COLOR_BGR2GRAY).astype(np.float32)[y0:y1,x0:x1]
        try:
            _,w=cv2.findTransformECC(g(s.G),g(c),w,cv2.MOTION_TRANSLATION,(3,200,1e-6),None,5)
            if move=="affine": _,w=cv2.findTransformECC(g(s.G),g(c),w,cv2.MOTION_AFFINE,(3,300,1e-6),None,5)
        except cv2.error: print("ECC 失敗",name)
        w[:,2]+=np.float32([x0,y0])-w[:,:2]@np.float32([x0,y0])
        if move: c=cv2.warpAffine(c,w,(W,H),flags=cv2.INTER_LINEAR|cv2.WARP_INVERSE_MAP,borderMode=cv2.BORDER_REPLICATE)
        print(name,w.round(3).tolist(),"差",np.abs(c-s.G)[y0:y1,x0:x1].mean().round(1)); s.C[name]=c; return c
    def match(s,c,known,sig=30):
        """補畫的顏色對齊原圖：只在 known 量色差，再平滑推開。"""
        k=np.clip(known,0,1)[...,None]; d=(s.col-c)*k; n=cv2.GaussianBlur(k[...,0],(0,0),sig)[...,None]+1e-4
        return np.clip(c+(cv2.GaussianBlur(d,(0,0),sig)+1e-4*d.sum((0,1))/k.sum())/n*key(c)[...,None],0,255)
    def put(s,n,c,a): s.L[n]=np.dstack([np.clip(c,0,255),np.clip(a,0,1)*255]).astype(np.float32)
    def comp(s,ns,bg=(215,205,200),tf={}):
        o=np.full((H,W,3),bg,np.float32)
        for n in ns:
            l=s.L[n]
            if n in tf: l=cv2.warpAffine(l,np.float32(tf[n]),(W,H))
            a=l[...,3:]/255; o=o*(1-a)+l[...,:3]*a
        return o
    def ref(s,bg=(215,205,200)): return np.float32(bg)*(1-s.A[...,None])+s.col*s.A[...,None]
    def eye(s,k,op,c,rad,zone,base,shut,ink=92,white=(214,226,232.),drop=9):
        """op＝眼睛開口、c＝眼珠中心、rad＝眼珠半徑（可給 (rx,ry)）、zone＝整隻眼睛（含睫毛）範圍。"""
        rx,ry=(rad,rad) if np.isscalar(rad) else rad; cx,cy=c; op=np.array(op,float); y0=op[:,1].min(); hh=np.ptp(op[:,1])
        R=np.hypot((X-cx)/rx,(Y-cy)/ry); disc=np.clip((1-R)*min(rx,ry),0,1); known=(poly(op,0)>.8)&(R<1.05)
        hole=((R<1.2)&~known).astype(np.float32); iris=inpaint(s.col,hole,4); s.put("iris_"+k,iris,disc)
        w=inpaint(s.col,((R<1.12)|(poly(op,0)<.9)).astype(np.float32)*(blur(poly(op,0),6)>.001),3); s.put('white_'+k,w,poly(op,.8))   # 眼珠後面的眼白補滿
        l=op[op[:,0].argmin()]; r=op[op[:,0].argmax()]; line=np.interp(X,[l[0],r[0]],[l[1],r[1]]); top=[p for p in op if p[1]<=np.interp(p[0],[l[0],r[0]],[l[1],r[1]])+.1]; top=sorted(map(tuple,top))
        s.put("lid_"+k,base,poly([(x,y-drop*1.5) for x,y in top]+[(x,y+.7) for x,y in reversed(top)],1))
        z=poly(zone,1.2); m=op.mean(0); a=matte(s.col,base,9,34)*z*(1-poly((op-m)*[.97,.94]+m+[0,.7],.8)); a=np.maximum(a,blur((s.col.max(2)<ink)&(R>1.05),.7)*z)
        s.put("lash_"+k,s.col,a); s.put("shut_"+k,shut,matte(shut,base,9,30)*z)
    def feature(s,n,src,p,base,lo=9,hi=30): s.put(n,src,matte(src,base,lo,hi)*poly(p,1.2))
    def extend(s,p,side,rows,n=34):
        """看得到的部分用原圖，被身體遮住的內側往 side 方向補 n 像素。回傳 顏色, 透明度。"""
        a=s.A*poly(p,.8); c=s.col.copy(); vis=a>.6; add=np.zeros((H,W),bool)
        for y in range(*rows):
            xs=np.where(vis[y])[0]
            if len(xs)<6: continue
            e=xs.max() if side>0 else xs.min()
            for i in range(1,n):
                x=e+i*side
                if 0<=x<W: c[y,x]=s.col[y,e-side*min(4+i,len(xs)-1)]; add[y,x]=True
        return np.where(add[...,None],cv2.GaussianBlur(c,(0,0),1.4),c),np.where(add,1,a)
    def save(s,order,pad=(),out=None):
        out=out or f"{REPO}/godot-project/assets/ui/portrait_live/{s.id}"; os.makedirs(out,exist_ok=True); pos={}
        for f in os.listdir(out):
            if f.endswith(".png") and f[:-4] not in order: os.remove(f"{out}/{f}")
        for n in order:
            l=np.clip(s.L[n],0,255).astype(np.uint8); ys,xs=np.where(l[...,3]>4); x0,y0,x1,y1=max(xs.min()-2,0),max(ys.min()-2,0),min(xs.max()+3,W),min(ys.max()+3,H); c=l[y0:y1,x0:x1]
            if n in pad: c=np.vstack([c,c[-2:-26:-1]])   # 底部多留一段，擺動時不會露出下緣
            cv2.imwrite(f"{out}/{n}.png",c); pos[n]=[int(x0),int(y0)]
        json.dump(pos,open(f"{HERE}/pos/{s.id}.json","w"))
    # ---- 通用拆法
    def lay(s,n,p,hid=(),fill=None,f=.8,hf=1.2,alpha=None,r=5,extra=None):
        """p＝整層的完整範圍；hid＝其中被別層遮住的地方，用 fill（補畫圖，None＝就近推補）填滿。"""
        P=p if isinstance(p,np.ndarray) else poly(p,f); m=np.zeros((H,W),np.float32)
        for q in hid: m=np.maximum(m,q if isinstance(q,np.ndarray) else poly(q,hf))
        if fill is None:
            need=(m>.02)&(P>0); src=inpaint(np.where((s.A>.9)[...,None],s.col,0),np.maximum(need,(s.A<.9)&(blur(need,3)>.02)).astype(np.float32),r) if need.any() else s.col; src=np.where(need[...,None],cv2.GaussianBlur(src,(0,0),1.5),src); fa=1.0
        else: src=fill; fa=key(fill)
        q=mix(s.col,src,m); q=mix(q,despill(q),np.maximum(grow((s.A<.98).astype(np.float32),3),np.minimum(m*20,1)))   # 只清邊緣和補畫處的青色
        s.put(n,q,(s.A*(1-m)+fa*m)*P*(1 if extra is None else extra))
    def head(s,bald,shut,back,hairs,skin,facep,feats,inner=(),lo=30,hi=80,known=None,hairfull=None,backp=None,backclip=1,auto=True):
        """bald/shut/back＝補畫圖；hairs＝{層名: 範圍}；skin＝確定是皮膚、不會有頭髮的範圍；feats＝五官範圍。"""
        sk=np.maximum.reduce([poly(p,1.2) for p in skin]); ft=np.maximum.reduce([poly(p,2) for p in feats.values()]) if feats else 0*Y
        fp=poly(facep,1.2); kb=key(bald); d0=np.abs(s.col-bald).max(2)
        k=blur(shrink(((d0<70)&(s.A>.95)&(kb>.95)).astype(np.float32),2),1)*(poly(known,1) if known else fp)*(1-ft); bald=s.match(bald,k); shut=s.match(shut,k*(np.abs(s.col-shut).max(2)<70)); s.bald=bald; s.shut=shut
        d=np.abs(s.col-bald).max(2); hair=np.where(kb>.5,matte(s.col,bald,lo,hi),1)*s.A*(1-sk); hair=np.maximum(hair,blur(close((hair>.35).astype(np.float32),5),.6)*(1-sk)*s.A) if hairfull is None else np.maximum(hair,poly(hairfull,1)*s.A*(1-sk)); s.hair=hair
        vis=blur(shrink(((hair<.05)&(s.A>.95)&((d<48)|(sk>.5))).astype(np.float32),1),1)*(1-ft); s.face=mix(bald,s.col,vis)
        s.put("face",despill(s.face),np.maximum(kb,s.A*sk)*fp)
        inn=np.maximum.reduce([poly(p,1) for p in inner]) if inner else 0*Y
        for n,p in hairs.items(): s.put(n,s.col,hair*poly(p,.7)*(1-inn))
        if back is not None: s.put("hair_back",despill(mix(back,s.col,inn)),np.maximum(key(back)*blur(shrink((s.A>.6).astype(np.float32),backclip),.8),inn*s.A)*(poly(backp,1) if backp else 1))

    def white(s,dark=115,sat=85,n=3):
        """白髮、白鬍子：夠亮又不帶顏色的筆觸，連同旁邊的描線。"""
        m=((s.col.min(2)>dark)&(np.ptp(s.col,axis=2)<sat)).astype(np.float32); return blur(grow(close(shrink(m,1),2),n),.8)
