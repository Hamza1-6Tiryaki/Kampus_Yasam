import sys,json,re,collections; sys.path.insert(0,'.'); sys.stdout.reconfigure(encoding='utf8')
from indir import *
A=cached('.','agac',agac); say=collections.Counter(); dersler={}
def dene(a):
    p=plan(a['id']) or []
    if p: return a,158,p
    if a['yol'][0].startswith('Açık ve') or '(İ.Ö.)' in a['yol'][-1]: return a,None,[]
    p=cached('plan25',a['id'],lambda:get('islem/eobs/getirProgramMufredat',{'ay_id':150,'program_id':a['id']})) or []
    return a,(150 if p else None),p
with cf.ThreadPoolExecutor(3) as ex: R=list(ex.map(dene,A))
for a,y,p in R:
    say[y]+=1
    if y==150: print('25-26:',a['yol'][0][:30],'|',a['yol'][-1],len(p))
    if y is None and not(a['yol'][0].startswith('Açık ve') or '(İ.Ö.)' in a['yol'][-1]): print('BOŞ:',a['yol'][0][:30],'|',a['yol'][-1])
    for d in p: dersler.setdefault(d['DersID'],set()).add(a['id'])
print(say,'tekil ders',len(dersler),'satır',sum(len(p) for _,_,p in R),'DersID 0/None:',[k for k in dersler if not k or k=='0'][:3])
print(collections.Counter(d['DersTipi'] for _,_,p in R for d in p).most_common(8))
print(collections.Counter(d['Donem'] for _,_,p in R for d in p).most_common(20))
