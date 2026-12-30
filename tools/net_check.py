"""Compares what every copy of the game saw at the same moment: net_check.py log1 log2 ..."""
import sys,json,math
from collections import defaultdict
L=2671.0; V=defaultdict(dict)
for f in sys.argv[1:]:
    for l in open(f,encoding='utf8',errors='replace'):
        if l.startswith('SEE '): d=json.loads(l[4:]); V[d['race'],d['t']][d['me']]=d
P=defaultdict(list); foot=[]; state=[0,0]; C=[];W=[];K=[];walk=[0,0]
gap=lambda a,b:abs((a-b+L/2)%L-L/2)
host=None
for (race,t),m in sorted(V.items()):
    truth={me:next(r for r in d['r'] if r[0]==me) for me,d in m.items()}
    for me,d in m.items():
        for r in d['r']:
            if r[0]!=me and r[0] in truth:
                q=truth[r[0]]; P[race].append(math.hypot(r[1]-q[1],r[2]-q[2])); state[1]+=1; state[0]+=r[3]==q[3]
                if r[4] and q[4]: foot.append(math.hypot(r[5]-q[5],r[6]-q[6]))
    ks=list(m)
    for a in ks[1:]:
        x,y=m[ks[0]],m[a]
        if t>2:
            C+=[gap(p,q) for p,q in zip(x['c'],y['c'])]; W+=[abs(p-q) for p,q in zip(x['v'],y['v'])] if x['c'] else []
            for p,q in zip(x['w'],y['w']): K.append(gap(p[0],q[0])); on=abs(p[1])<5.6 or abs(q[1])<5.6; walk[1]+=on; walk[0]+=on and abs(p[1]-q[1])<1.0 and gap(p[0],q[0])<1.0
def show(n,a):
    a=sorted(a)
    if a: print('%-34s %6d values, half below %.2f m, 95%% below %.2f m, worst %.2f m'%(n,len(a),a[len(a)//2],a[int(len(a)*.95)],a[-1]))
for r in P: show('other racers, race %d'%(r+1),P[r])
print('crashed or riding agrees: %d of %d'%tuple(state)); show('riders on foot',foot); show('cars on the race road',C); show('cars on the second road',W); show('pedestrians along the road',K); print('people on the road at the same place: %d of %d'%tuple(walk))
