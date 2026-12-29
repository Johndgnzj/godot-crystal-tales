# 戰鬥介面的寶石、金線、框與圖示：python3 gen_ui.py && node render.js，成品複製到 godot-project/assets/ui/battle/
import math
S={}
GOLD='''<linearGradient id="g" x1="0" y1="0" x2=".35" y2="1"><stop offset="0" stop-color="#fff3c4"/><stop offset=".28" stop-color="#e2b660"/><stop offset=".5" stop-color="#8a5a24"/><stop offset=".68" stop-color="#f0cf86"/><stop offset="1" stop-color="#6e451c"/></linearGradient>'''
def svg(n,w,h,body,vb=None): S[n]=(w,h,f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="{vb or f"0 0 {w} {h}"}"><defs>{GOLD}</defs>{body}</svg>')
def P(pts): return ' '.join(f'{x:.1f},{y:.1f}' for x,y in pts)
def mix(c,t,k): return '#'+''.join('%02x'%round(int(c[i:i+2],16)*(1-k)+int(t[i:i+2],16)*k) for i in (1,3,5))
# 刻面水晶：外框六角、桌面、八個斜面各自受左上光
def gem(c,glyph):
    out=[(0,-124),(74,-72),(84,36),(0,124),(-84,36),(-74,-72)]
    inn=[(0,-78),(44,-46),(50,22),(0,74),(-50,22),(-44,-46)]
    lum=[.18,-.30,-.55,-.38,.05,.55]
    s='<g>'
    s+=f'<polygon points="{P([(x*1.09,y*1.08) for x,y in out])}" fill="#0b0d1a" opacity=".75"/>'
    for i in range(6):
        j=(i+1)%6; k=lum[i]
        col=mix(c,'#ffffff',k) if k>0 else mix(c,'#070818',-k)
        s+=f'<polygon points="{P([out[i],out[j],inn[j],inn[i]])}" fill="{col}"/>'
        m=((out[i][0]+out[j][0])/2,(out[i][1]+out[j][1])/2)
        s+=f'<polygon points="{P([m,inn[j],inn[i]])}" fill="#fff" opacity="{.16 if k>-.35 else .07}"/>'
    s+=f'<radialGradient id="t" cx=".5" cy=".82" r=".95"><stop offset="0" stop-color="{mix(c,"#ffffff",.42)}"/><stop offset=".45" stop-color="{c}"/><stop offset="1" stop-color="{mix(c,"#060716",.72)}"/></radialGradient>'
    s+=f'<polygon points="{P(inn)}" fill="url(#t)"/>'
    s+=f'<polygon points="{P([inn[5],inn[0],(8,-70),(-50,8),inn[4]])}" fill="#fff" opacity=".20"/>'
    s+=f'<polyline points="{P(inn+[inn[0]])}" fill="none" stroke="#fff" stroke-opacity=".45" stroke-width="2"/>'
    s+=f'<g transform="translate(0,2)"><g transform="translate(2,4)" opacity=".6" style="filter:brightness(0) blur(2px)">{glyph}</g>{glyph}</g>'
    s+=f'<polygon points="{P(out)}" fill="none" stroke="#2a1808" stroke-width="13" stroke-linejoin="miter"/><polygon points="{P(out)}" fill="none" stroke="url(#g)" stroke-width="8"/>'
    # 金爪
    for (x,y),r in zip(out,[0,60,115,180,245,300]):
        s+=f'<g transform="translate({x},{y}) rotate({r})"><path d="M0,-17 C7,-7 12,0 9,9 L0,20 L-9,9 C-12,0 -7,-7 0,-17Z" fill="url(#g)" stroke="#2a1808" stroke-width="3"/><circle cy="0" r="3" fill="#fff6d2"/></g>'
    s+='<path d="M-60,-70 L-16,-101" stroke="#fff" stroke-width="5" stroke-linecap="round" opacity=".85"/><circle cx="-66" cy="-58" r="3" fill="#fff" opacity=".9"/></g>'
    return s
W='fill="#fff8e4"'
sword=f'<g transform="rotate(38)"><path {W} d="M0,-62 L8,-48 L6,16 L-6,16 L-8,-48Z"/><path fill="#b9c4dc" d="M0,-62 L8,-48 L6,16 L0,16Z"/><path {W} d="M-22,14 Q0,22 22,14 L20,24 Q0,30 -20,24Z"/><rect {W} x="-4" y="26" width="8" height="20"/><circle {W} cy="51" r="7"/></g>'
star=f'<g><path {W} d="M0,-52 Q5,-7 40,0 Q5,7 0,52 Q-5,7 -40,0 Q-5,-7 0,-52Z"/><path {W} opacity=".75" d="M24,-34 Q26,-22 36,-20 Q26,-18 24,-6 Q22,-18 12,-20 Q22,-22 24,-34Z" transform="translate(6,-6)"/><path {W} opacity=".75" d="M-22,10 Q-20,22 -10,24 Q-20,26 -22,38 Q-24,26 -34,24 Q-24,22 -22,10Z" transform="translate(-4,6)"/></g>'
potion=f'<g><path {W} fill-rule="evenodd" d="M-12,-46 H12 V-37 H8 V-16 C30,-8 38,12 32,28 C26,44 12,48 0,48 C-12,48 -26,44 -32,28 C-38,12 -30,-8 -8,-16 V-37 H-12Z M-3,-34 V-11 C-22,-6 -30,8 -27,20 C-10,12 8,30 27,20 C30,8 22,-6 3,-11 V-34Z"/><circle {W} cx="-8" cy="3" r="4"/><circle {W} cx="8" cy="8" r="3"/></g>'
boot=f'<g transform="translate(2,2)"><path {W} d="M-14,-46 H14 L12,-6 C18,6 36,8 40,22 V34 H-18 V8Z"/><path {W} d="M-18,38 H40 V44 H-18Z"/><path {W} opacity=".8" d="M-22,-30 H-40 L-36,-24 H-22Z M-22,-14 H-46 L-42,-8 H-22Z M-24,2 H-42 L-38,8 H-24Z"/><path d="M-10,-34 H12 M-11,-24 H12" stroke="#7a6a48" stroke-width="3"/></g>'
for n,c,g in [('atk','#c8323c',sword),('skill','#2f6fdc',star),('item','#1f9a62',potion),('run','#7a45c4',boot)]:
    svg('gem_'+n,440,560,gem(c,g),'-110 -140 220 280')
# 選取時背後的光
rays=''.join(f'<path d="M0,0 L{-3-i%3*2},-190 L{3+i%3*2},-190Z" transform="rotate({i*22.5+7})" fill="#ffe7a0" opacity="{.10+.08*(i%2)}"/>' for i in range(16))
svg('glow',512,512,f'<radialGradient id="r"><stop offset="0" stop-color="#ffe9ae" stop-opacity=".85"/><stop offset=".45" stop-color="#ffb54a" stop-opacity=".32"/><stop offset="1" stop-color="#ff9a30" stop-opacity="0"/></radialGradient><mask id="m"><radialGradient id="mm"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#000"/></radialGradient><circle r="190" fill="url(#mm)"/></mask><circle r="190" fill="url(#r)"/><g mask="url(#m)">{rays}</g>','-200 -200 400 400')
# 金線分隔飾：中央菱晶、捲草、兩端漸細
def scroll(s): return f'<g transform="scale({s},1)" fill="none" stroke="url(#l)" stroke-linecap="round"><path stroke-width="3" d="M16,0 C30,-16 54,-17 60,-6 C64,3 52,9 47,2"/><path stroke-width="3" d="M16,0 C30,16 54,17 60,6"/><path stroke-width="2.5" d="M58,-8 C76,-13 92,-6 104,0 C92,6 76,13 58,8"/></g><path transform="scale({s},1)" d="M100,-2.2 L500,-.4 V.4 L100,2.2Z" fill="url(#f)"/>'
L='<linearGradient id="l" gradientUnits="userSpaceOnUse" x1="0" y1="-16" x2="0" y2="16"><stop offset="0" stop-color="#fff0ba"/><stop offset=".55" stop-color="#d9a850"/><stop offset="1" stop-color="#8d5f28"/></linearGradient><linearGradient id="f"><stop offset="0" stop-color="#f1cf84"/><stop offset="1" stop-color="#f1cf84" stop-opacity="0"/></linearGradient>'
D='<path d="M0,-17 L11,0 L0,17 L-11,0Z" fill="#7fd6f2" stroke="url(#g)" stroke-width="4"/><path d="M0,-12 L-7,0 L0,2Z" fill="#fff" opacity=".85"/>'
svg('line',2000,96,L+scroll(1)+scroll(-1)+D,'-500 -24 1000 48')
# 左起的飾線（標題下、名牌下）
svg('line_l',1200,80,L+f'<g transform="translate(14,0)">{scroll(1)}{D}</g>','0 -20 600 40')
# 頭像菱框
def token(rim,back): return f'<path d="M0,-94 L94,0 L0,94 L-94,0Z" fill="none" stroke="#14100c" stroke-width="16"/><path d="M0,-94 L94,0 L0,94 L-94,0Z" fill="none" stroke="{rim}" stroke-width="9"/><path d="M0,-84 L84,0 L0,84 L-84,0Z" fill="none" stroke="#fff" stroke-opacity=".35" stroke-width="2"/>'+''.join(f'<path transform="rotate({r}) translate(0,-94)" d="M0,-11 L8,0 L0,11 L-8,0Z" fill="{back}" stroke="#14100c" stroke-width="3"/>' for r in (0,90,180,270))
RED='<linearGradient id="q" x2=".3" y2="1"><stop offset="0" stop-color="#ffb09a"/><stop offset=".5" stop-color="#b3322a"/><stop offset="1" stop-color="#5c1212"/></linearGradient>'
svg('token_hero',256,256,token('url(#g)','#8fe0f8'),'-112 -112 224 224')
svg('token_foe',256,256,RED+token('url(#q)','#ff7a5c'),'-112 -112 224 224')
# 指標：倒懸水晶
svg('pointer',160,240,'<g stroke="#2a1808" stroke-width="3"><path d="M0,52 L-26,-8 L0,-2Z" fill="#fff2b8"/><path d="M0,52 L26,-8 L0,-2Z" fill="#d08a24"/><path d="M-26,-8 L0,-34 L0,-2Z" fill="#fffbe6"/><path d="M26,-8 L0,-34 L0,-2Z" fill="#f2c25a"/></g><path d="M-14,-8 L-2,-20" stroke="#fff" stroke-width="4" stroke-linecap="round"/>','-40 -60 80 120')
# 地面法陣（白，程式上色）
tick=''.join(f'<path transform="rotate({i*10})" d="M0,-{214 if i%3 else 218} V-{204 if i%3 else 196}" stroke="#fff" stroke-width="{3 if i%3 else 5}"/>' for i in range(36))
tri=''.join(f'<path transform="rotate({i*90})" d="M0,-252 L15,-226 L0,-196 L-15,-226Z" fill="#fff"/>' for i in range(4))
sq=''.join(f'<rect transform="rotate({r})" x="-124" y="-124" width="248" height="248" fill="none" stroke="#fff" stroke-width="3.5" opacity=".7"/>' for r in (0,45))
svg('ring',512,512,f'<radialGradient id="c"><stop offset=".25" stop-color="#fff" stop-opacity=".05"/><stop offset=".84" stop-color="#fff" stop-opacity=".32"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient><circle r="250" fill="url(#c)"/><circle r="224" fill="none" stroke="#fff" stroke-width="6"/><circle r="188" fill="none" stroke="#fff" stroke-width="3"/>{tick}{sq}{tri}','-256 -256 512 512')
# 圓章（自動、訊息、返回）
def seal(g): return f'<circle r="92" fill="#0d1124" fill-opacity=".86" stroke="#14100c" stroke-width="12"/><circle r="90" fill="none" stroke="url(#g)" stroke-width="7"/><circle r="78" fill="none" stroke="#f1cf84" stroke-opacity=".45" stroke-width="2"/>'+''.join(f'<path transform="rotate({r}) translate(0,-90)" d="M0,-12 L8,0 L0,12 L-8,0Z" fill="url(#g)" stroke="#14100c" stroke-width="2"/>' for r in (0,90,180,270))+g
G='fill="none" stroke="#ffeec2" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"'
svg('seal_auto',224,224,seal(f'<path {G} d="M-38,-10 A40,40 0 0 1 30,-26 M38,10 A40,40 0 0 1 -30,26"/><path fill="#ffeec2" d="M40,-44 L40,-12 L10,-20Z M-40,44 L-40,12 L-10,20Z"/>'),'-112 -112 224 224')
svg('seal_log',224,224,seal(f'<path {G} d="M-34,-36 H34 V36 H-34Z M-18,-16 H18 M-18,2 H18 M-18,20 H6"/>'),'-112 -112 224 224')
svg('seal_back',224,224,seal(f'<path {G} stroke-width="11" d="M-8,-34 L-36,-8 L-8,18 M-34,-8 H14 A24,24 0 0 1 14,40 H-6"/>'),'-112 -112 224 224')
# 頭目特寫與血條一體的外框（老闆 2026-12-29 手繪的輪廓）：上緣齊平，特寫垂在左下，右側用弧線收進血條
T='M26,62 H598 L610,74 L598,86 H222 C184,87 170,104 158,138 C150,162 146,178 128,186 H26Z'
def gemd(x,y,c='#ff6a4c',k=1): return f'<path transform="translate({x},{y}) scale({k})" d="M0,-10 L7,0 L0,10 L-7,0Z" fill="{c}" stroke="#14100c" stroke-width="2.5"/>'
svg('boss_frame',1896,528,L+'<linearGradient id="gb" gradientUnits="userSpaceOnUse" x1="0" y1="60" x2="60" y2="190"><stop offset="0" stop-color="#fff3c4"/><stop offset=".3" stop-color="#e2b660"/><stop offset=".55" stop-color="#8a5a24"/><stop offset=".75" stop-color="#f0cf86"/><stop offset="1" stop-color="#8d5f28"/></linearGradient>'
 +f'<path d="{T}" fill="none" stroke="#120b08" stroke-width="10"/><path d="M186,62 L173,101" stroke="#120b08" stroke-width="7"/><path d="M186,62 L173,101" stroke="url(#gb)" stroke-width="3.5"/><path d="{T}" fill="none" stroke="url(#gb)" stroke-width="5.5"/>'
 +'<path d="M126,180 H32 V68 H176" fill="none" stroke="#fff1c4" stroke-opacity=".45" stroke-width="1.2"/>'
 +'<g fill="none" stroke="url(#gb)" stroke-width="2.6" stroke-linecap="round"><path d="M170,120 C184,112 200,112 204,104 C206,97 196,95 194,101"/><path d="M78,188 C66,200 48,198 50,190 M78,188 C90,200 108,198 106,190"/></g>'
 +gemd(26,62)+gemd(26,186,'#ffd98a',.85)+gemd(128,186,'#ffd98a',.85)+gemd(186,62,'#ffd98a',.8)+gemd(610,74,'#ff6a4c',.9)+gemd(78,190,'#ff6a4c',1.1),'2 38 632 176')
import json; json.dump(S,open('svg.json','w'))
