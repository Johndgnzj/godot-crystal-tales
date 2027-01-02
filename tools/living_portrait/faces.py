"""表情圖層：python3 tools/living_portrait/faces.py <id> --input 產生輸入圖；不加 --input 由 live/faces/ 拆出各表情的臉部圖層。
頭部特寫與全身圖的換算：全身圖座標 = BOX 左上角 + 特寫座標 × N / 1080（BOX＝左, 上, 邊長 N）。"""
import sys
from kit import *
BOX={"ludo":(385,70,360),"marin":(355,118,380),"alan":(387,52,260),"hank":(395,58,340),"martha":(382,137,310),"necro":(391,140,290),"goblin_chief":(340,650,560),"tina":(315,10,400)}
# 每種表情：mouth＝沒說話的嘴、lid＝眨眼時上眼皮落下幾像素；eye＝{l/r: (開口, 眼珠中心, 半徑, 整眼範圍)}；brow＝眉毛範圍。座標用 1086×1448。
MOUTH={"ludo":[(522,326),(628,322),(628,372),(600,394),(545,394),(522,380)]}
FACES={"ludo":{
"serious":dict(mouth="shut",lid=12,eye={
 "l":([(477,283),(485,281),(492,279.5),(505,279),(517,280),(524,281.5),(528,285),(530,290),(530,297),(526,303),(520,306),(510,308),(500,308),(491,307),(485,303),(480,296)],(509,289),(18,19),[(460,274),(470,266),(500,265),(520,269),(534,271),(540,276),(538,292),(532,306),(515,311),(485,310),(470,297),(460,286)]),
 "r":([(596,285),(600,280),(606,276),(615,273),(625,271.5),(638,271.5),(647,275),(647,282),(645,290),(641,296),(634,299.5),(625,301.5),(612,301.5),(604,299),(598,293)],(618,283),(18,18.5),[(584,276),(590,267),(605,262),(625,258),(650,259),(662,264),(662,275),(655,290),(645,301),(625,305),(600,304),(588,292)])},brow={
 "l":[(458,248),(475,249),(500,253),(525,260),(542,260),(548,262),(547,268),(541,271),(533,270),(520,268),(500,263.5),(480,258),(458,256)],
 "r":[(572,257),(580,257),(600,251),(620,245),(640,241),(656,240),(656,249),(640,252),(620,256),(605,260.5),(590,265.5),(582,268),(574,266)]}),
"worry":dict(mouth="shut",lid=19,eye={
 "l":([(476,293),(479,285),(485,278),(493,273),(503,271),(513,272.5),(521,277),(527,283),(529,291),(528,300),(523,307),(515,311),(505,313),(492,313),(484,308),(478,301)],(509,292.5),(14,16.5),[(460,296),(464,280),(478,265),(500,256),(515,256),(530,264),(535,275),(534,300),(524,314),(500,319),(480,314),(464,300)]),
 "r":([(595,283),(596,276),(601,267),(608,262),(618,259.5),(629,261),(639,267),(645,273),(647,278),(645,286),(640,292),(633,297.5),(622,300),(610,300),(602,297),(597,291)],(615.5,282),(14,16),[(584,262),(592,252),(605,246.5),(620,246.5),(640,251.5),(656,263),(662,271),(652,290),(636,302),(615,305),(598,302),(588,285)])},brow={
 "l":[(460,260),(480,251),(500,243),(520,232),(532,226),(537,230),(533,240),(522,245),(500,253),(480,260),(462,267)],
 "r":[(572,220),(580,222),(600,232),(620,239),(640,245),(655,249),(655,253),(640,251.5),(620,246),(605,243),(588,241),(577,236)]}),
"sad":dict(mouth="shut",lid=12,eye={
 "l":([(477,295),(485,293),(492,291),(505,288),(517,285.5),(524,285),(527,288),(528,295),(526,303),(521,307),(513,309.5),(505,310.5),(498,311),(490,310),(484,305),(480,300)],(507.5,294),(17,16),[(458,292),(470,281),(490,273),(510,267),(525,267),(534,277),(538,287),(534,304),(522,313),(495,318),(478,312),(462,300)]),
 "r":([(594,281),(600,279),(612,278.5),(625,278),(637,277.5),(648,278),(647,283),(644,289),(640,294),(633,297.5),(622,299),(610,299),(602,297),(597,291)],(617,283),(18,16),[(580,262),(595,258),(620,259),(650,262),(664,268),(662,275),(652,290),(640,300),(620,303),(600,303),(588,290),(580,280)])},brow={
 "l":[(460,261),(480,255),(500,247),(520,237),(531,234),(533,240),(526,249),(510,254),(490,261),(462,268)],
 "r":[(568,229),(580,231),(600,238),(620,243),(650,247),(650,253),(620,250),(600,249),(585,246),(574,240)]}),
"pain":dict(mouth="shut",lid=6,eye={
 "l":([(480,297),(487,294.5),(493,292.5),(505,291),(518,291),(526,292.5),(532,296),(531,298),(520,299.5),(508,301),(498,303),(490,304.5),(485,302)],(510,290),(16.5,17),[(460,296),(464,288),(480,279),(500,274.5),(520,275.5),(535,277),(542,282),(540,296),(530,302),(510,306),(488,309),(474,303)]),
 "r":([(593,288),(599,284),(607,280.5),(617,278),(630,276.5),(640,276),(648,277),(645,282),(641,287.5),(632,288.5),(618,289),(603,290),(596,289.5)],(616.5,277),(16.5,17),[(583,282),(586,276),(596,266),(610,262),(625,260.5),(645,262),(662,268),(660,275),(650,285),(642,293),(620,293),(595,295),(585,291)])},brow={
 "l":[(458,258),(475,256),(500,259),(520,264),(535,262),(544,260),(544,267),(538,274),(527,276),(510,273),(490,267),(475,265),(458,268)],
 "r":[(567,258),(580,259),(600,251),(620,243),(640,238),(652,238),(652,246),(640,247),(625,252),(610,258),(596,265),(584,270),(574,268)]}),
}}
LAYERS=["face","white_l","iris_l","white_r","iris_r","lid_l","lash_l","lid_r","lash_r","shut_l","shut_r","brow_l","brow_r","mouth_open","mouth_shut"]


def full(c,name):
    """讀一張表情底圖，換成全身圖座標並對齊 07_eyes；頭部特寫以外沿用 07_eyes。"""
    e=c.__dict__.setdefault("e7",None)
    if e is None: e=c.e7=c.gem("07_eyes")
    i=cv2.imread(f"{os.path.dirname(src(c.id))}/faces/{name}.png").astype(np.float32); x,y,N=BOX[c.id]; k=i.shape[0]/N
    if k>2: i=cv2.resize(i,(N*2,N*2),interpolation=cv2.INTER_AREA); k=2   # 底圖大小不一，先統一
    i=cv2.warpAffine(i,np.float32([[1/k,0,x-.5+.5/k],[0,1/k,y-.5+.5/k]]),(W,H),flags=cv2.INTER_AREA,borderMode=cv2.BORDER_REPLICATE); w=np.eye(2,3,dtype=np.float32)
    g=lambda q: cv2.cvtColor(np.clip(q,0,255).astype(np.uint8),cv2.COLOR_BGR2GRAY)
    m=np.zeros((H,W),np.uint8); m[y+6:y+N-6,x+6:x+N-6]=255; m[int(y+N*.42):int(y+N*.88),int(x+N*.2):int(x+N*.78)]=0   # 五官不參與對齊
    _,w=cv2.findTransformECC(g(e),g(i),w,cv2.MOTION_AFFINE,(3,300,1e-6),m,3)
    o=cv2.warpAffine(i,w,(W,H),flags=cv2.INTER_CUBIC|cv2.WARP_INVERSE_MAP,borderMode=cv2.BORDER_REPLICATE)
    b=np.zeros((H,W),np.float32); b[y+8:y+N-8,x+8:x+N-8]=1
    print(name,"差",np.abs(o-e).mean(2)[m>0].mean().round(1)); return mix(e,o,blur(b,2))


def build(c,name,bald):
    """一種表情的臉部圖層；做法同 kit.face7，臉直接用表情圖，五官的位置換成沒有五官的皮膚。"""
    f=FACES[c.id][name]; e,t=full(c,name),full(c,name+"_talk"); keep=c.L,c.col; c.L=OrderedDict(); c.col=e
    zone=np.maximum.reduce([poly(q[3],1) for q in f["eye"].values()]+[poly(q,1) for q in f["brow"].values()]+[poly(MOUTH[c.id],1)])
    near=lambda i: blur(shrink(((np.abs(e-i).max(2)<45)&(key(e)>.95)).astype(np.float32),2),1)*(1-np.clip(zone*9,0,1))
    bald=c.match(bald,near(bald),12); t=c.match(t,near(t),12); a=keep[0]["face"][...,3]/255
    c.put("face",mix(e,bald,blur(grow(zone,1),1)),a)
    for k,(op,ce,ra,zo) in f["eye"].items():
        c.eye(k,op,ce,ra,zo,bald,t); op=np.array(op,float); l,q=op[op[:,0].argmin()],op[op[:,0].argmax()]
        low=np.clip((Y-np.interp(X,[l[0],q[0]],[l[1],q[1]])-4)/3,0,1); s=c.L["lash_"+k][...,3]/255   # 下眼線、淚光留在臉上
        c.L["face"][...,:3]=mix(c.L["face"][...,:3],e,s*low); c.L["lash_"+k][...,3]*=1-low; c.put("shut_"+k,t,poly(zo,1.5))
    for k,q in f["brow"].items(): c.feature("brow_"+k,e,q,bald)
    m=poly(MOUTH[c.id],1.5); o,s=(e,t) if f["mouth"]=="open" else (t,e)
    for n,i in (("mouth_open",o),("mouth_shut",s)): c.put(n,i,matte(i,bald,8,26)*m)
    L=c.L; c.L,c.col=keep; return L


def main():
    cid=sys.argv[1]; x,y,N=BOX[cid]; out=os.path.dirname(src(cid))+"/faces"; os.makedirs(out,exist_ok=True)
    if "--input" in sys.argv:   # 沒有 07_eyes 的角色（緹娜）先裁有頭髮的原圖，再由 Codex 改成光頭的 00_head
        f=f"{os.path.dirname(src(cid))}/gemini/07_eyes.png"; n="00_head" if os.path.exists(f) else "00_hair"; i=cv2.imread(f if n=="00_head" else src(cid)+"/00_input.png"); k=i.shape[1]/W; s=N/1080
        cv2.imwrite(f"{out}/{n}.png",cv2.warpAffine(i,np.float32([[k*s,0,(x+s/2)*k],[0,k*s,(y+s/2)*k]]),(1080,1080),flags=cv2.INTER_CUBIC|cv2.WARP_INVERSE_MAP,borderMode=cv2.BORDER_REPLICATE))
        return
    mod=__import__(cid); c=mod.c; out=f"{REPO}/godot-project/assets/ui/portrait_live/{cid}/faces"; info={}; base=c.L; sheet=[c.comp([n for n in mod.ORDER if n not in ("shut_l","shut_r","mouth_shut")])]
    for name,f in FACES[cid].items():
        c.L=build(c,name,c.gem("01_bald")); pos=c.save(LAYERS,out=f"{out}/{name}",index=False); info[name]=dict(mouth=f["mouth"],lid=f["lid"],layers=pos)
        c.L={**base,**c.L}
        for hide in (("shut_l","shut_r","mouth_open"),("white_l","white_r","iris_l","iris_r","lid_l","lid_r","lash_l","lash_r","mouth_shut")): sheet.append(c.comp([n for n in mod.ORDER if n not in hide]))
        c.L=base
    json.dump(info,open(f"{HERE}/pos/{cid}_faces.json","w"))
    s=[cv2.resize(i[max(y-50,0):y+N+10,x-20:x+N+20],None,fx=1.2,fy=1.2,interpolation=cv2.INTER_CUBIC) for i in sheet]
    cv2.imwrite(f"{TMP}/{cid}_faces.png",np.vstack([np.hstack([s[0]]+s[1::2]),np.hstack([s[0]]+s[2::2])])); print(f"{TMP}/{cid}_faces.png")


if __name__=="__main__": main()
