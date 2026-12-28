"""Ders Bilgi Paketi: agac -> plan -> ders. Her cevap diske yazılır, yeniden çalışınca kaldığı yerden sürer."""
import json,sys,time,pathlib,threading,urllib.request,urllib.parse,concurrent.futures as cf
B='https://obs.atauni.edu.tr/moduller/'
D=pathlib.Path(__file__).parent; H={'User-Agent':'Mozilla/5.0'}
lock=threading.Lock(); last=[0.0]; GAP=0.12   # saniyede en çok ~8 istek
def get(url,data=None):
    for k in range(4):
        with lock:
            w=last[0]+GAP-time.time()
            if w>0: time.sleep(w)
            last[0]=time.time()
        try:
            r=urllib.request.Request(B+url,urllib.parse.urlencode(data).encode() if data else None,H)
            return json.loads(urllib.request.urlopen(r,timeout=30).read().decode('utf8').strip() or 'null')
        except Exception as e:
            err=e; time.sleep(3*(k+1))
    raise err
def cached(kind,key,f):
    p=D/kind/f'{key}.json'
    if p.exists(): return json.loads(p.read_text(encoding='utf8'))
    v=f(); p.parent.mkdir(exist_ok=True); p.write_text(json.dumps(v,ensure_ascii=False),encoding='utf8'); return v
def agac():
    out=[]
    def walk(id,path):
        for n in get('islem/eobs/getirBirimlerByBtId/2/'+id) or []:
            p=path+[n['label']]
            if str(n.get('inode')).lower()=='true': walk(n['id'],p)
            else: out.append({'id':n['id'].split('/')[-1],'yol':p,'bt':n['bt_id']})
    walk('',[]); return out
def plan(pid): return cached('plan',pid,lambda:get('islem/eobs/getirProgramMufredat',{'ay_id':158,'program_id':pid}))
if __name__=='__main__':
    sys.stdout.reconfigure(encoding='utf8')
    A=cached('.','agac',agac); print(len(A),'program')
    with cf.ThreadPoolExecutor(3) as ex: P=dict(zip([a['id'] for a in A],ex.map(plan,[a['id'] for a in A])))
    for a in A: print(a['id'],a['bt'],' > '.join(a['yol'])[:120],len(P[a['id']] or []))
