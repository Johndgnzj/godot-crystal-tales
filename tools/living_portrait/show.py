from kit import *
def show(c,O,PAD,hb,rest="open"):
    other="shut" if rest=="open" else "open"
    O=[n for n in O if n in c.L]; r=[n for n in O if n not in("shut_l","shut_r","mouth_"+other)]; R=c.comp(r); f=c.ref(); d=np.clip(np.abs(R-f)*3,0,255)
    cv2.imwrite(TMP+"/st.png",np.hstack([f,R,d])); x0,y0,x1,y1=hb; b=(slice(y0,y1),slice(x0,x1))
    sh=[n for n in O if n.split("_")[0] not in("white","iris","lid","lash") and n!="mouth_"+rest]
    nh=[n for n in r if n.split("_")[0] not in("bangs","hair","beard","veil","moustache")]
    s=1000/(y1-y0)
    cv2.imwrite(TMP+"/st2.png",cv2.resize(np.vstack([np.hstack([f[b],R[b]]),np.hstack([c.comp(sh)[b],c.comp(nh)[b]])]),None,fx=s,fy=s,interpolation=2))
    # 每層單獨
    T=[]
    for n in O:
        l=c.L[n]; ys,xs=np.where(l[...,3]>8); q=l[ys.min():ys.max()+1,xs.min():xs.max()+1]; k=min(300/q.shape[1],270/q.shape[0],2); q=cv2.resize(q,None,fx=k,fy=k,interpolation=3); t=np.full((300,310,3),(150,140,90),np.float32); a=np.clip(q[...,3:]/255,0,1); t[25:25+q.shape[0],5:5+q.shape[1]]=t[25:25+q.shape[0],5:5+q.shape[1]]*(1-a)+q[...,:3]*a; t=t.astype(np.uint8).copy(); cv2.putText(t,n,(4,18),0,.6,(255,255,255),1); T.append(t)
    while len(T)%6: T.append(T[0]*0)
    cv2.imwrite(TMP+"/st3.png",np.vstack([np.hstack(T[i:i+6]) for i in range(0,len(T),6)])); c.save(O,PAD)
