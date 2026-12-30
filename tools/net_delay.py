"""Imitates a long line between two PCs: UDP proxy with delay, jitter and loss. net_delay.py <listen> <target> <ms one way> <jitter ms> <loss 0..1> <seconds>"""
import socket,select,heapq,random,sys,time
lp,tp,ms,ji,lo,sec=int(sys.argv[1]),int(sys.argv[2]),*map(float,sys.argv[3:7]); a=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); a.bind(('127.0.0.1',lp)); up={}; q=[]; n=0; end=time.time()+sec
while time.time()<end:
    w=max(0,min(.01,q[0][0]-time.time())) if q else .01
    for s in select.select([a]+[x for x in up.values()],[],[],w)[0]:
        try: d,f=s.recvfrom(65536)
        except OSError: continue
        if s is a:
            if f not in up: up[f]=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); up[f].bind(('127.0.0.1',0))
            o=(up[f],('127.0.0.1',tp))
        else: o=(a,next(k for k,v in up.items() if v is s))
        if random.random()<lo: continue
        n+=1; heapq.heappush(q,(time.time()+(ms+random.random()*ji)/1000,n,o,d))
    while q and q[0][0]<=time.time():
        _,_,(s,to),d=heapq.heappop(q)
        try: s.sendto(d,to)
        except OSError: pass
