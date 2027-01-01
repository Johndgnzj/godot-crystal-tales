# 由各角色的圖層位置與動作設定產生 living_portrait_data.gd
import json,os,re
HERE=os.path.dirname(os.path.abspath(__file__)); G=HERE+"/../../godot-project/scenes/ui/living_portrait_data.gd"
FACE={"face":0,"white_l":.9,"iris_l":1,"white_r":.9,"iris_r":1,"lid_l":.9,"lash_l":.9,"lid_r":.9,"lash_r":.9,"shut_l":.9,"shut_r":.9,"brow_l":1.2,"brow_r":1.2,"mouth_open":1.1,"mouth_shut":1.1}
# 名稱: (群組, 支點, 擺角, 週期, 相位, 深度, 拖尾)
RIG={
"tina":dict(neck=(540,392),breath=6,lid=14,glance=1,mouth="open",L={
 "hair_back":("head",(520,200),.5,4.1,.6,-1.4,.12),"legs":("hip",(545,1380),0,1,0,0,0),"skirt":("hip",(560,1000),.35,5.0,.3,0,0),"arm_l":("arm_l",(400,960),0,1,0,0,0),"arm_r":("arm_r",(740,900),0,1,0,0,0),
 "body":("chest",(560,900),0,1,0,0,0),"tie":("chest",(562,440),1.2,3.3,.5,0,.3),"strap":("chest",(560,700),0,1,0,0,0),"medal":("chest",(668,535),1.6,2.9,1.1,0,.4),"hem":("hip",(560,920),.4,4.4,1.7,0,0),"belt":("hip",(560,920),0,1,0,0,0),
 "hand_l":("arm_l",(400,960),0,1,0,0,0),"folder":("arm_r",(740,900),0,1,0,0,0),"hand_r":("arm_r",(740,900),0,1,0,0,0),"bangs_l":("head",(497,60),.6,3.8,0,1.5,.25),"bangs_r":("head",(505,60),.6,4.3,1.4,1.5,.25)}),
"shea":dict(neck=(552,390),breath=5,lid=5,glance=.35,mouth="shut",L={
 "cape_back":("chest",(550,300),.3,5.4,.4,0,0),"hair_l":("hood",(320,560),.9,4.2,.2,0,.2),"hair_r":("hood",(830,560),.9,4.6,1.5,0,.2),"dress":("hip",(540,830),.3,5.4,.9,0,0),"rosary":("hip",(690,900),1.0,3.4,0,0,0),
 "body":("chest",(540,840),0,1,0,0,0),"arm_l":("chest",(400,500),0,1,0,0,0),"cape_l":("chest",(550,300),.3,5.4,.4,0,0),"cape_r":("chest",(550,300),.3,5.4,.4,0,0),"sleeve_l":("hem",(460,660),.5,4.1,.6,0,0),"sleeve_r":("hem",(520,660),.5,4.5,2.0,0,0),
 "shawl":("chest",(540,540),0,1,0,0,0),"brooch":("chest",(552,445),1.4,2.9,.7,0,.3),"hands":("hem",(480,600),0,1,0,0,0),"band":("head",(520,390),0,1,0,.3,0),"lock_l":("head",(440,210),.8,3.9,.3,1.0,.5),"lock_r":("head",(610,240),.8,4.3,1.7,1.0,.5),"bangs":("head",(520,175),.4,3.6,1.0,1.2,.1),"veil":("hood",(550,200),0,1,0,0,0)}),
"barton":dict(neck=(535,360),breath=5,lid=7,glance=.7,mouth="shut",L={
 "arm_l":("arm_l",(270,900),0,1,0,0,0),"arm_r":("arm_r",(850,1050),0,1,0,0,0),"robe":("chest",(500,450),.15,5.0,1.0,0,0),"lining_l":("chest",(420,320),.25,5.2,.2,0,0),"lining_r":("chest",(640,320),.25,5.6,1.6,0,0),"belt":("hip",(460,880),0,1,0,0,0),"tassel":("hip",(543,985),1.3,3.3,.5,0,0),
 "coat_l":("chest",(420,320),.25,5.2,.2,0,0),"coat_r":("chest",(640,320),.25,5.6,1.6,0,0),"medal":("chest",(640,320),.25,5.6,1.6,0,0),"hair_l":("head",(440,80),.9,3.8,.2,-.6,.3),"hair_r":("head",(620,70),.8,4.2,1.3,-.6,.3),"beard":("head",(530,270),.8,4.0,.7,.6,.45),"moustache":("head",(520,255),0,1,0,1.2,0)}),
"don":dict(neck=(480,330),breath=6,lid=7,glance=.7,mouth="shut",L={
 "pants":("hip",(540,900),0,1,0,0,0),"hammer_l":("arm_l",(320,430),0,1,0,0,0),"arm_l":("arm_l",(320,430),0,1,0,0,0),"arm_r":("hem",(790,860),0,1,0,0,0),"body":("chest",(530,900),0,1,0,0,0),
 "apron_bot":("hip",(540,900),.3,5.2,.6,0,0),"apron_top":("chest",(530,900),0,1,0,0,0),"belt":("hip",(530,910),0,1,0,0,0),"pouch_l":("hip",(300,910),.6,3.9,.4,0,0),"pouch_r":("hip",(780,930),.5,4.2,1.5,0,0),
 "pliers":("hip",(715,960),.9,3.3,1.1,0,0),"hammer_s":("hip",(630,930),.7,3.6,.2,0,0),"hand_r":("hip",(790,860),0,1,0,0,0),
 "hair_l":("head",(470,60),.7,3.8,.2,.9,.25),"hair_r":("head",(500,60),.7,4.2,1.3,.9,.25),"beard":("head",(480,300),.8,4.0,.7,.6,.4),"moustache":("head",(475,285),0,1,0,1.2,0)}),
"gid":dict(neck=(545,300),breath=6,lid=8,glance=1,mouth="shut",L={
 "hair_back":("head",(545,150),.6,4.1,.6,-1.2,.15),"arm_l":("arm_l",(400,380),0,1,0,0,0),"arm_r":("arm_r",(750,350),0,1,0,0,0),"legs":("hip",(560,1440),0,1,0,0,0),"shirt":("chest",(580,690),0,1,0,0,0),"belt":("hip",(600,700),0,1,0,0,0),
 "waistcoat":("chest",(600,690),0,1,0,0,0),"purse":("hip",(468,705),1.0,3.5,.4,0,0),"vest_l":("chest",(420,280),.35,4.6,.2,0,0),"vest_r":("chest",(690,300),.35,5.0,1.6,0,0),"scarf":("chest",(590,322),1.0,3.1,.9,0,.3),"collar":("chest",(580,690),0,1,0,0,0),
 "goatee":("head",(550,225),0,1,0,1.1,0),"hair_l":("head",(530,60),.6,3.8,.2,1.1,.2),"hair_r":("head",(550,60),.6,4.2,1.3,1.1,.2)}),
"ludo":dict(neck=(590,430),breath=6,lid=17,glance=1,mouth="open",L={
 "hair_back":("head",(590,180),.5,4.1,.6,-1.3,.12),"sword":("chest",(780,560),.25,5.2,.8,0,0),"cape":("chest",(600,460),.25,5.4,.4,0,0),"legs":("hip",(480,1440),0,1,0,0,0),"torso":("chest",(500,950),0,1,0,0,0),
 "flap_l":("hip",(360,990),.5,4.4,.3,0,0),"flap_r":("hip",(570,1000),.4,4.8,1.6,0,0),"pouch_r":("hip",(675,1070),.5,4.0,.9,0,0),"pouch_s":("hip",(680,850),.9,3.4,.2,0,0),"belt":("hip",(480,970),0,1,0,0,0),
 "arm_l":("arm_l",(380,560),0,1,0,0,0),"arm_r":("arm_r",(640,1050),0,1,0,0,0),"mantle_l":("chest",(440,480),.3,4.9,.2,0,0),"mantle_r":("chest",(690,460),.3,5.4,1.4,0,0),
 "hair_l":("head",(590,80),.6,3.8,.2,1.3,.25),"hair_r":("head",(600,80),.6,4.3,1.3,1.3,.25)}),
"marin":dict(neck=(570,500),breath=5.5,lid=17,glance=1,mouth="shut",L={
 "hair_back":("head",(560,180),.3,4.1,.6,-1.3,.1),"tail":("head",(630,110),1.0,4.3,.4,-.8,.5),"skirt":("hip",(565,930),.35,5.0,.3,0,0),"torso":("chest",(565,930),0,1,0,0,0),"belt":("hip",(565,950),0,1,0,0,0),"arms":("hem",(565,700),0,1,0,0,0),
 "cape_l":("chest",(510,560),.45,4.6,.2,0,0),"cape_r":("chest",(640,560),.45,5.1,1.5,0,0),"clasp":("chest",(575,636),0,1,0,0,0),
 "lock_l":("head",(415,380),1.2,3.6,.3,1.0,.6),"lock_r":("head",(640,270),.9,4.0,1.6,1.0,.5),"bangs_l":("head",(478,120),.5,3.8,.2,1.4,.2),"bangs_r":("head",(490,120),.5,4.3,1.3,1.4,.2)}),
}
s=open(G).read(); s=re.sub(r'\n\t"(?!dora)\w+": \{\n.*?\n\t\},(?=\n)','',s,flags=re.S)
if '"lid"' not in s: s=s.replace('''"breath": 6.0,               # 吸氣時上半身整塊上移幾像素
''','''"breath": 6.0,               # 吸氣時上半身整塊上移幾像素
		"lid": 9.0,                  # 眨眼時上眼皮落下幾像素
		"glance": 1.0,               # 眼珠看向旁邊的幅度（0＝不看）
		"mouth": "open",             # 沒說話時用哪張嘴
''')
out=""
for i,r in RIG.items():
    if not os.path.exists(f"{HERE}/pos/{i}.json"): continue
    pos=json.load(open(f"{HERE}/pos/{i}.json")); ls=""
    for n,(x,y) in pos.items():
        g,p,a,t,ph,d,lag=r["L"].get(n) or ("head",r["neck"],0,1,0,FACE[n],0)
        ls+='\t\t\t["%s", Vector2(%d, %d), "%s", Vector2(%d, %d), %s, %s, %s, %s, %s],\n'%(n,x,y,g,*p,*map(float,(a,t,ph,d,lag)))
    out+='\t"%s": {\n\t\t"size": Vector2(1086, 1448),\n\t\t"neck": Vector2(%d, %d),\n\t\t"breath": %s,\n\t\t"lid": %s,\n\t\t"glance": %s,\n\t\t"mouth": "%s",\n\t\t"layers": [\n%s\t\t],\n\t},\n'%(i,*r["neck"],float(r["breath"]),float(r["lid"]),float(r["glance"]),r["mouth"],ls)
s=s.rstrip(); assert s.endswith("}"); s=s[:-1]+out+"}\n"; open(G,"w").write(s)
