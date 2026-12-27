"""Kaldırımı OSM'de kayıtlı olmayan sokakları numaralı haritaya çizer.

    python tool/kaldirim_kontrol.py osm.json docs/kaldirim_kontrol.png tool/kaldirim_sokaklari.json
"""
import json,math,sys
from collections import defaultdict
from PIL import Image,ImageDraw,ImageFont
E=json.load(open(sys.argv[1],encoding='utf-8'))['elements']
KX,KY=111320*math.cos(math.radians(39.899)),110540
P=lambda p:(p['lon']*KX,p['lat']*KY)
W=[e for e in E if e['type']=='way' and e.get('geometry')]
ring=[P(p) for p in next(w for w in W if w['id']==500762438)['geometry']]
def ic(p,r):
    s=False
    for (ax,ay),(bx,by) in zip(r,r[1:]+r[:1]):
        if (ay>p[1])!=(by>p[1]) and p[0]<(bx-ax)*(p[1]-ay)/(by-ay)+ax: s=not s
    return s
def dseg(p,a,b):
    dx,dy=b[0]-a[0],b[1]-a[1]; l=dx*dx+dy*dy; t=0 if l==0 else max(0,min(1,((p[0]-a[0])*dx+(p[1]-a[1])*dy)/l)); return math.hypot(p[0]-a[0]-t*dx,p[1]-a[1]-t*dy)
foot=[(P(a),P(b)) for w in W if w['tags'].get('highway') in('footway','path','pedestrian','cycleway') for a,b in zip(w['geometry'],w['geometry'][1:])]
def yanda(p,a,b):
    ang=math.atan2(b[1]-a[1],b[0]-a[0])
    for u,v in foot:
        if dseg(p,u,v)<20 and abs(math.sin(math.atan2(v[1]-u[1],v[0]-u[0])-ang))<.35: return True
    return False
B=(39.8935,41.2285,39.9048,41.2560)   # cekirdek kampus
S=95000; c=KX/KY
X=lambda q:((q[0]/KX-B[1])*c*S,(B[2]-q[1]/KY)*S)
im=Image.new('RGB',(int((B[3]-B[1])*c*S),int((B[2]-B[0])*S)),'#eef3f7'); d=ImageDraw.Draw(im)
f=ImageFont.truetype('arial.ttf',15); fb=ImageFont.truetype('arialbd.ttf',22)
for w in W:
    if 'building' in w['tags']: d.polygon([X(P(p)) for p in w['geometry']],fill='#e3d9cf',outline='#a89a8a')
streets=[]
for w in W:
    t=w['tags']; h=t.get('highway')
    if h not in('residential','service','tertiary','secondary','unclassified','living_street') : continue
    g=[P(p) for p in w['geometry']]; d.line([X(p) for p in g],fill='white',width=9)
    if t.get('service') in('parking_aisle','driveway'): continue
    L=sum(math.dist(a,b) for a,b in zip(g,g[1:])); m=g[len(g)//2]
    if not ic(m,ring) or not(B[0]<m[1]/KY<B[2] and B[1]<m[0]/KX<B[3]): continue
    var=0
    for a,b in zip(g,g[1:]):
        n=max(1,int(math.dist(a,b)//10))
        for k in range(n):
            q=(a[0]+(b[0]-a[0])*(k+.5)/n,a[1]+(b[1]-a[1])*(k+.5)/n); var+=yanda(q,a,b)*math.dist(a,b)/n
    streets.append([w['id'],h,g,L,var/max(L,1),w['nodes'],t.get('oneway')])
eksik=[s for s in streets if s[4]<.5]
# uc uca devam eden ayni turden yollar tek numara
par={s[0]:s[0] for s in eksik}
def bul(x):
    while par[x]!=x: x=par[x]
    return x
uc=defaultdict(list)
for s in eksik:
    g=s[2]; uc[s[5][0]].append((s,math.atan2(g[1][1]-g[0][1],g[1][0]-g[0][0]))); uc[s[5][-1]].append((s,math.atan2(g[-2][1]-g[-1][1],g[-2][0]-g[-1][0])))
for l in uc.values():
    for i,(s,a) in enumerate(l):
        for (t,b) in l[i+1:]:
            if s[1]==t[1] and s[0]!=t[0] and math.cos(a-b)<-.8: par[bul(s[0])]=bul(t[0])
gr=defaultdict(list)
for s in eksik: gr[bul(s[0])].append(s)
G=[g for g in gr.values() if sum(s[3] for s in g)>=(110 if g[0][1]=='service' else 60)]
# bolunmus yolun iki yonu tek numara
rep=lambda g:max(g,key=lambda s:s[3])
out=[]
for g in sorted(G,key=lambda g:-sum(s[3] for s in g)):
    m=rep(g)[2][len(rep(g)[2])//2]
    for o in out:
        if rep(g)[6]=='yes' and rep(o)[6]=='yes' and min(dseg(m,a,b) for s in o for a,b in zip(s[2],s[2][1:]))<28: o+=g; break
    else: out.append(list(g))
for s in streets:
    if s[4]>=.5: d.line([X(p) for p in s[2]],fill='#b9d8b0',width=9)
for u,v in foot: d.line([X(u),X(v)],fill='#15803d',width=3)
isim=[]
for w in W:
    t=w['tags']
    if 'building' in t and t.get('name') and not t['name'].rstrip().endswith('Blok'):
        g=[X(P(p)) for p in w['geometry']]; x,y=sum(p[0] for p in g)/len(g),sum(p[1] for p in g)/len(g)
        n=t['name'].replace('Atatürk Üniversitesi ','').replace('Uygulama ve Araştırma ','')[:26]
        if 0<x<im.width and 0<y<im.height and all(abs(x-a)>150 or abs(y-b)>18 for a,b in isim):
            isim.append((x,y)); d.text((x,y),n,fill='#334155',font=f,anchor='mm')
out.sort(key=lambda g:(round(-rep(g)[2][len(rep(g)[2])//2][1]/200),rep(g)[2][0][0])); liste={}
for i,g in enumerate(out,1):
    liste[i]=[s[0] for s in g]
    for s in g: d.line([X(p) for p in s[2]],fill='#dc2626',width=5)
for i,g in enumerate(out,1):
    q=rep(g)[2]; L=0; H=sum(math.dist(a,b) for a,b in zip(q,q[1:]))/2
    for a,b in zip(q,q[1:]):
        l=math.dist(a,b)
        if L+l>=H: m=(a[0]+(b[0]-a[0])*(H-L)/l,a[1]+(b[1]-a[1])*(H-L)/l); break
        L+=l
    x,y=X(m); d.ellipse((x-17,y-17,x+17,y+17),fill='#7f1d1d',outline='white',width=2); d.text((x,y),str(i),fill='white',font=fb,anchor='mm')
d.rectangle((8,im.height-72,640,im.height-8),fill='white',outline='#334155')
d.line((20,im.height-52,60,im.height-52),fill='#15803d',width=5); d.text((70,im.height-60),'Kaldırım / yaya yolu haritada var',fill='black',font=f)
d.line((20,im.height-26,60,im.height-26),fill='#dc2626',width=5); d.text((70,im.height-34),'Yanında kaldırım kayıtlı değil. © OpenStreetMap katkıcıları',fill='black',font=f)
im.save(sys.argv[2]); json.dump(liste,open(sys.argv[3],'w')); print(im.size,{i:round(sum(s[3] for s in g)) for i,g in enumerate(out,1)})
