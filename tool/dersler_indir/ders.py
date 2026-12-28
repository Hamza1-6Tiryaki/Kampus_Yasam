import sys,json,re,random; sys.path.insert(0,'.'); sys.stdout.reconfigure(encoding='utf8')
import indir; from indir import *
indir.GAP=0.2
hata=[0]; dur=threading.Event()
def sayfa(url):
    for k in range(4):
        with lock:
            w=last[0]+indir.GAP-time.time()
            if w>0: time.sleep(w)
            last[0]=time.time()
        try: return urllib.request.urlopen(urllib.request.Request(B+url,None,H),timeout=30).read().decode('utf8','replace')
        except Exception as e: err=e; time.sleep(4*(k+1))
    raise err
def ders(did,pid):
    # Yalnızca yıl ve kimlik okunur; hoca adları alınmaz.
    h=sayfa(f'dbp/eobs/dersDetay/{did}/{pid}'); i=h.find('id="ap_id"'); h=h[i:h.find('</select>',i)]
    aps=[]
    for y,blok in re.findall(r'<optgroup label="(\d+)">(.*?)</optgroup>',h,re.S): aps+=[(int(y),v) for v in re.findall(r'<option value="(\d+)"',blok)]
    aps.sort(key=lambda a:-a[0]); out={'yil':None,'konu':[],'olcme':[],'onkosul':None}
    for y,ap in aps[:2]:
        d=get('islem/eobs/getirDersBilgiler',{'ap_id':ap,'program_id':pid}) or {}
        k=[x.get('Icerik') for x in sorted(d.get('ders_icerik') or [],key=lambda x:int(x.get('Sira') or 0))]
        if any(k):
            return {'yil':y,'konu':k,'olcme':[[x.get('Sinav'),x.get('EtkiOrani')] for x in d.get('ders_degerlendirme') or []],'onkosul':(d.get('ders_tanim') or {}).get('OnkosulDersler')}
    return out
def is_(t):
    if dur.is_set(): return
    try: cached('ders',t[0],lambda:ders(*t)); hata[0]=0
    except Exception as e:
        hata[0]+=1; print('hata',t,repr(e)[:90],flush=True)
        if hata[0]>15: dur.set(); print('ÇOK HATA, DURDUM',flush=True)
L={}
for a in cached('.','agac',agac):
    for kind in ('plan','plan25'):
        p=D/kind/f"{a['id']}.json"
        for d in (json.loads(p.read_text(encoding='utf8')) or []) if p.exists() else []:
            if d['DersID']: L.setdefault(d['DersID'],a['id'])
L=sorted(L.items()); random.Random(1).shuffle(L)
if len(sys.argv)>1: L=L[:int(sys.argv[1])]
t=time.time()
with cf.ThreadPoolExecutor(4) as ex:
    for n,_ in enumerate(ex.map(is_,L),1):
        if n%500==0: print(n,'/',len(L),round(time.time()-t),'sn',flush=True)
print('bitti',len(list((D/'ders').glob('*.json'))),'ders',round(time.time()-t),'sn')
