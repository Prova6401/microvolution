#!/usr/bin/env python3
"""Supabase vero, senza gioco: che cosa può fare chi ha solo la chiave pubblica. Tabelle chiuse, dati inventati, tentativi
ripetuti, cinque "Gioca" nello stesso istante, chi ospita sparito. Non crea account; le stanze di prova hanno una versione
a parte, quindi nessun giocatore ci finisce, e scadono in 12 s. Durata: circa 20 s."""
import json, os, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
r = json.load(open(os.path.join(os.path.dirname(__file__), "..", "data", "rooms.json"), encoding="utf-8"))
url, key = r["url"], r["key"]
def call(path,body=None,h={},base=url):
    q=urllib.request.Request(base+path,data=None if body is None else json.dumps(body).encode(),headers={'apikey':key,'Content-Type':'application/json','User-Agent':'game-test',**h})
    try:
        with urllib.request.urlopen(q,timeout=15) as a: return a.status,json.loads(a.read() or b'null')
    except urllib.error.HTTPError as e: return e.code,e.read()[:160].decode('utf8','replace')
bad=0
def ck(n,ok,d=''):
    global bad; bad+=not ok; print('PASS' if ok else 'FAIL',n,'|',str(d)[:170])
rest=url.replace('rpc/','')
for t in ('accounts','tokens','rooms','friends'):
    a=call(t+'?select=*',base=rest); b=call(t+'?select=*',h={'Accept-Profile':'mv'},base=rest)
    ck('tabella %s irraggiungibile'%t,a[0]>=400 and b[0]>=400,(a,b[0]))
for f in ('new_token','hit','verify','new_recovery','session','random_code'):
    a=call(f,{},{'Content-Profile':'mv'}); ck('funzione interna %s chiusa'%f,a[0]>=400,a[0])
P='0'*64; doc={'name':'x','xp':0,'dna':2000,'ledger':[{'amount':2000,'type':'grant'}],'creatures':[],'owned':[],'stats':{}}
R=lambda n,p=P,d=doc:call('mv_acc_register',{'p_name':n,'p_pass':p,'p_doc':d})[1]
ck('nome con simboli rifiutato',R("a'; drop--")['error']=='ERR_USERNAME')
ck('password non impronta rifiutata',R('ProvaAbuso','ciao')['error']=='ERR_PASSWORD')
rate=R('ProvaAbuso',P,{**doc,'dna':999999})['error']
if rate=='ERR_RATE': sys.exit('LIMITE: 12 registrazioni in un\'ora da questa rete già fatte (di solito da altre prove). Riprovare più tardi.')
ck('DNA inventato alla creazione',rate=='ERR_CLOUD_DATA',rate)
ck('esperienza impossibile',R('ProvaAbuso',P,{**doc,'xp':10**9})['error']=='ERR_CLOUD_DATA')
ck('dati di tipo sbagliato',R('ProvaAbuso',P,[1])['error']=='ERR_CLOUD_DATA')
ck('sessione inventata',call('mv_acc_load',{'p_token':'x','p_rev':0})[1]['error']=='ERR_SESSION')
for f,b in (('mv_friends',{'p_place':{}}),('mv_friend_add',{'p_code':'ABCDEFGH'}),('mv_friend_set',{'p_name':'x','p_yes':True})):
    a=call(f,{'p_token':'x',**b}); ck('%s: sessione inventata'%f,a[0]==200 and a[1]['error']=='ERR_SESSION',a)
ck('classifica: voce non prevista',call('mv_board',{'p_stat':'pass'})[1]['error']=='ERR_STAT')
u='nessuno%d'%(time.time()%1e6)
e=[call('mv_acc_login',{'p_name':u,'p_pass':'1'*64})[1]['error'] for _ in range(12)]
ck('troppi tentativi di password: bloccato',e[0]=='ERR_LOGIN' and e[-1]=='ERR_RATE' and e.count('ERR_LOGIN')==10,e.count('ERR_LOGIN'))
V='prova-%d'%(time.time()%1e6); peers=[os.urandom(16).hex() for _ in range(6)]
def play(p,info={'n':1,'max':8},pub='1.2.3.4:5',new=False,skip=[],v=V): return call('mv_play',{'p_peer':p,'p_name':'P','p_version':v,'p_addr':{'pub':pub,'lan':['192.168.1.2:5']},'p_info':info,'p_skip':skip,'p_new':new})[1]
ck('mv_play: identità non valida',play('x')['error']=='ERR_INPUT')
with ThreadPoolExecutor(5) as ex: rs=list(ex.map(play,peers[:5]))
ck('cinque nello stesso istante: una sola partita',sum(x['role']=='host' for x in rs)==1 and len({x['code'] for x in rs})==1,[x['role'] for x in rs])
g=play(peers[5],pub='9.9.9.9:1')
ck('altra casa: niente indirizzi interni',g['role']=='guest' and 'lan' not in g['host']['addr'],g['host']['addr'])
ck('altra versione: partita diversa',play(os.urandom(16).hex(),v=V+'b')['role']=='host')
time.sleep(13)
x=play(peers[1]); ck('chi ospitava è sparito: se ne apre una nuova',x['role']=='host',x)
print('CLOUD ABUSE:', 'OK' if not bad else 'FALLITO %d'%bad)
sys.exit(1 if bad else 0)
