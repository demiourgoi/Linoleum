# Coherence of the reduction, state by state: for each state s of the model with
# rules and each successor s', nf(s') is nf(s) or a successor of nf(s) in the
# reduction (nf: normal form with the equations of the reduction).
#   coherence_check.py DIR MIN|MINMAX TERM [SECONDS [PREFIX]]
# DIR has pubsub_timed/ and json/. With COIN=1, the scenarios are those of
# coincidences.maude (only MIN). With WALK=1, random walks instead of all the
# states in order. Needs the Python package maude.
import maude,os,random,re,sys,time
ST=lambda t: re.sub(r'\x1b\[[0-9;]*m','',str(t))
maude.init(); coin='COIN-' if os.environ.get('COIN') else ''
maude.load(sys.argv[1]+'/pubsub_timed/'+('coincidences' if coin else 'pubsub_timed_reduced')+'.maude')
D,t0s=sys.argv[2:4]; lim=float(sys.argv[4]) if len(sys.argv)>4 else 60; red=sys.argv[5] if len(sys.argv)>5 else coin+'REDUCED-'
A=maude.getModule(coin+'RULES-'+D); B=maude.getModule(red+D)
t=A.parseTerm(t0s); t.reduce(); g=maude.StateTransitionGraph(t) if hasattr(maude,'StateTransitionGraph') else maude.RewriteGraph(t)
nfc={}; ids={}; sc={}; rep={}
def nf(i):
    if i not in nfc:
        x=B.parseTerm(ST(g.getStateTerm(i))); x.reduce(); k=ST(x); nfc[i]=ids.setdefault(k,len(ids)); rep.setdefault(nfc[i],x)
    return nfc[i]
G=maude.StateTransitionGraph if hasattr(maude,'StateTransitionGraph') else maude.RewriteGraph
def succ(n):
    if n not in sc:
        h=G(rep[n]); r=set(); k=0
        while (j:=h.getNextState(0,k))!=-1: r.add(ids.setdefault(ST(h.getStateTerm(j)),len(ids))); k+=1
        sc[n]=r
    return sc[n]
def lab(i,j):
    try: return g.getRule(i,j).getLabel()
    except Exception: return str(g.getTransition(i,j))[:60]
T=time.time(); i=bad=e=0; ex=[]
if os.environ.get('WALK'):
    random.seed(1); seen=set()
    while time.time()-T<lim:
        c=0
        for _ in range(1500):
            if time.time()-T>=lim: break
            a=nf(c); ns=[]; k=0
            while (j:=g.getNextState(c,k))!=-1: ns.append(j); k+=1
            if not ns: break
            if c not in seen:
                seen.add(c); i+=1
                for j in ns:
                    e+=1; b=nf(j)
                    if b!=a and b not in succ(a): bad+=1; ex.append(lab(c,j))
            c=random.choice(ns)
while not os.environ.get('WALK') and i<g.getNrStates() and time.time()-T<lim:
    n=0; a=nf(i)
    while (j:=g.getNextState(i,n))!=-1:
        n+=1; e+=1; b=nf(j)
        if b!=a and b not in succ(a):
            bad+=1; ex.append(lab(i,j))
            if bad==1 and '-v' in sys.argv: print(rep[a],'\n --',lab(i,j),'->\n',rep[b])
    i+=1
from collections import Counter
print('walk: 7/8 in',sum(', 7] ' in ST(rep[n]) or ', 8] ' in ST(rep[n]) for n in rep),'reduced states;' ) if os.environ.get('WALK') else None
print(D,t0s,'states',i,'complete' if i==g.getNrStates() else 'partial of %d'%g.getNrStates(),'edges',e,'reduced',len(rep),'violations',bad,Counter(ex).most_common(6),'%.0fs'%(time.time()-T),flush=True)
